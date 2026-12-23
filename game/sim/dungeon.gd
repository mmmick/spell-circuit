extends RefCounted
## Builds a random floor: a tree of rooms with a few loops, and the walls inside each room.

const Data := preload("res://data.gd")
const Layout := preload("res://sim/layout.gd")

## North, east, south, west. The opposite of d is (d + 2) % 4.
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const MIN_BOSS_DEPTH := 4
## Nothing is built this close to the middle lines, so doors and the centre always connect.
const LANE := 2
const SIZES: Array[Vector2] = [Vector2(12, 8), Vector2(12, 8), Vector2(10, 8), Vector2(12, 6), Vector2(9, 7)]

class Room:
	var at := Vector2i.ZERO
	var kind := 0
	var links := 0  # bit per direction
	var depth := 0
	var visited := false
	var cleared := true
	var thing := 0
	var used := false
	var half := Vector2(12, 8)
	var tiles := PackedByteArray()
	var wells: Array[Array] = []  # [element, position]

	func leaf() -> bool:
		return links & (links - 1) == 0


## The first room is the start.
static func generate(rng: RandomNumberGenerator, count: int) -> Array[Room]:
	while true:
		var rooms := _grow(rng, count)
		if _assign(rng, rooms):
			for r in rooms:
				_furnish(rng, r)
			return rooms
	return []


static func _grow(rng: RandomNumberGenerator, count: int) -> Array[Room]:
	var rooms: Array[Room] = [Room.new()]
	var taken := {Vector2i.ZERO: 0}
	while rooms.size() < count:
		# Preferring the newest room makes long arms instead of a blob.
		var from := rooms.size() - 1 if rng.randf() < 0.55 else rng.randi() % rooms.size()
		var d := rng.randi() % 4
		var at := rooms[from].at + DIRS[d]
		if taken.has(at) or maxi(absi(at.x), absi(at.y)) > 6:
			continue
		var r := Room.new()
		r.at = at
		r.depth = rooms[from].depth + 1
		r.links = 1 << (d + 2) % 4
		rooms[from].links |= 1 << d
		taken[at] = rooms.size()
		rooms.append(r)
	return rooms


## Gives every room its purpose. False when the shape has too few dead ends.
static func _assign(rng: RandomNumberGenerator, rooms: Array[Room]) -> bool:
	var ends: Array[Room] = []
	var boss: Room = null
	for r in rooms.slice(1):
		r.kind = Data.Room.FIGHT
		if r.leaf():
			ends.append(r)
			if boss == null or r.depth > boss.depth:
				boss = r
	if ends.size() < 3 or boss.depth < MIN_BOSS_DEPTH:
		return false
	ends.erase(boss)
	boss.kind = Data.Room.BOSS
	for kind: int in [Data.Room.TREASURE, Data.Room.SHRINE]:
		var r := ends[rng.randi() % ends.size()]
		ends.erase(r)
		r.kind = kind
	var middle: Array[Room] = []
	for r in rooms:
		if r.kind == Data.Room.FIGHT and r.depth >= 2:
			middle.append(r)
	if middle.is_empty():
		return false
	middle[rng.randi() % middle.size()].kind = Data.Room.ELITE
	# Loops only join fighting rooms, so special rooms stay dead ends.
	for a in rooms:
		for b in rooms:
			for d in [1, 2]:
				if a.at + DIRS[d] == b.at and a.links & (1 << d) == 0 and a.kind in [Data.Room.FIGHT, Data.Room.ELITE] \
						and b.kind in [Data.Room.FIGHT, Data.Room.ELITE] and rng.randf() < 0.35:
					a.links |= 1 << d
					b.links |= 1 << (d + 2) % 4
	return true


static func _furnish(rng: RandomNumberGenerator, r: Room) -> void:
	r.tiles.resize(Layout.W * Layout.H)
	r.cleared = not r.kind in [Data.Room.FIGHT, Data.Room.ELITE, Data.Room.BOSS]
	match r.kind:
		Data.Room.START:
			r.half = Vector2(8, 6)
			_corners(r, Vector2i(2, 2))
		Data.Room.TREASURE:
			r.half = Vector2(7, 6)
			r.thing = Data.Thing.CHEST
			_corners(r, Vector2i(2, 1))
		Data.Room.SHRINE:
			r.half = Vector2(8, 6)
			r.thing = Data.Thing.FONT
			_corners(r, Vector2i(3, 2))
		Data.Room.BOSS:
			r.half = Layout.MAX_HALF
			r.thing = Data.Thing.STAIRS  # appears once the boss is dead
		_:
			r.half = SIZES[rng.randi() % SIZES.size()]
			for i in 30:
				r.tiles.fill(Layout.FREE)
				if _build(rng, r):
					break
				r.tiles.fill(Layout.FREE)
			_wells(rng, r)


static func _corners(r: Room, size: Vector2i) -> void:
	var h := Vector2i(r.half)
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			_mirror(r, Rect2i(h - size, size), sx, sy, Layout.WALL)


## Places a block given for the lower right quarter in one of the four quarters.
static func _mirror(r: Room, block: Rect2i, sx: int, sy: int, tile: int) -> void:
	for y in range(block.position.y, block.end.y):
		for x in range(block.position.x, block.end.x):
			var i := (8 + y if sy > 0 else 7 - y) * Layout.W + (12 + x if sx > 0 else 11 - x)
			r.tiles[i] = tile


## Blocks are mirrored, which looks built rather than scattered. False when a gap came out too narrow.
static func _build(rng: RandomNumberGenerator, r: Room) -> bool:
	var h := Vector2i(r.half)
	var both := rng.randf() < 0.55  # all four quarters alike, else only turned around the centre
	var corner := rng.randf()
	if corner < 0.3:
		_corners(r, Vector2i(rng.randi_range(2, 3), rng.randi_range(1, 2)))
	elif corner < 0.45:
		_mirror(r, Rect2i(h - Vector2i(h.x - LANE - 2, 3), Vector2i(h.x - LANE - 2, 3)), -1 if rng.randf() < 0.5 else 1,
			-1 if rng.randf() < 0.5 else 1, Layout.WALL)
	for n in rng.randi_range(1, 2 if both else 3):
		var size: Vector2i = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(3, 1), Vector2i(2, 2), Vector2i(4, 1)][rng.randi() % 6]
		var tile := Layout.PIT if size.x * size.y >= 2 and rng.randf() < 0.4 else Layout.WALL
		var room := h - size - Vector2i(LANE, LANE)
		if room.x < 0 or room.y < 0:
			continue
		var at := Vector2i(LANE + rng.randi_range(0, room.x), LANE + rng.randi_range(0, room.y))
		var flip := 1 if rng.randf() < 0.5 else -1
		for sx: int in [-1, 1]:
			for sy: int in [-1, 1]:
				if both or sx * sy == flip:
					_mirror(r, Rect2i(at, size), sx, sy, tile)
	return _wide_enough(r)


## Every free tile must belong to a free square of two by two, and all of those must connect.
## Then anything up to two units wide can reach every spot, and nobody can stand in a dead pocket.
static func _wide_enough(r: Room) -> bool:
	var l := Layout.new()
	l.setup(r.half, r.tiles)
	var good := {}
	for y in Layout.H - 1:
		for x in Layout.W - 1:
			if l.tile(x, y) + l.tile(x + 1, y) + l.tile(x, y + 1) + l.tile(x + 1, y + 1) == 0:
				good[Vector2i(x, y)] = true
	var covered := {}
	var queue: Array[Vector2i] = [Vector2i(11, 7)]
	var seen := {Vector2i(11, 7): true}
	while not queue.is_empty():
		var q: Vector2i = queue.pop_back()
		for o: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			covered[q + o] = true
		for d in DIRS:
			if good.has(q + d) and not seen.has(q + d):
				seen[q + d] = true
				queue.append(q + d)
	return covered.size() == l.tiles.count(Layout.FREE)


## Standing pools of an element that react with every spell crossing them.
static func _wells(rng: RandomNumberGenerator, r: Room) -> void:
	if rng.randf() > 0.5:
		return
	var l := Layout.new()
	l.setup(r.half, r.tiles)
	var at := l.free_spot(Vector2(rng.randf_range(3.0, r.half.x - 2.5), rng.randf_range(-1.0, 1.0) * (r.half.y - 2.5)), 1.0)
	var el := rng.randi() % Data.COLORS.size()
	r.wells.append([el, at])
	if rng.randf() < 0.6:
		r.wells.append([(el + rng.randi_range(1, 5)) % 6, l.free_spot(-at, 1.0)])


static func door_spot(half: Vector2, dir: int) -> Vector2:
	return Vector2(DIRS[dir]) * (half - Vector2(0.9, 0.9))


## Where the party arrives through a door: out of its reach, so nobody is sent straight back.
static func entry_spot(half: Vector2, dir: int) -> Vector2:
	return Vector2(DIRS[dir]) * (half - Vector2(3.4, 3.4))
