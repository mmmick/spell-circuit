extends RefCounted
## Walls and pits of one room, on tiles of one unit. Everything outside the room counts as wall.
## Host and guests share this code, so predicted movement agrees with the simulation.

const W := 24
const H := 16
## The fine grid has the same half-unit cells and border as the lookup grid in state.gd.
const FINE_W := 52
const FINE_H := 36
const MAX_HALF := Vector2(12, 8)
const SKIN := 0.001
const FAR := 9999

enum { FREE, WALL, PIT }  # a pit stops walking, but not shots

var half := MAX_HALF
var tiles := PackedByteArray()
var open := true  # a plain rectangle, which has much cheaper rules
var walls := PackedByteArray()  # fine grid, 1 where shots stop
var hit_x := false  # whether the last ray ended at a wall that faces along x
var _dist := PackedInt32Array()  # tiles to walk to the nearest goal
var _wide := PackedInt32Array()  # the same from the upper left corner of each tile, for wide bodies
var _passable := PackedByteArray()
var _roomy := PackedByteArray()  # 1 where all four tiles around that corner are free


func _init() -> void:
	var empty := PackedByteArray()
	empty.resize(W * H)
	setup(MAX_HALF, empty)


## Tiles outside "half_" become wall, whatever the list says.
func setup(half_: Vector2, tiles_: PackedByteArray) -> void:
	half = half_
	tiles = tiles_.duplicate()
	open = true
	walls.resize(FINE_W * FINE_H)
	walls.fill(1)
	for y in H:
		for x in W:
			var i := y * W + x
			if absf(x - 11.5) > half.x or absf(y - 7.5) > half.y:
				tiles[i] = WALL
			elif tiles[i] != FREE:
				open = false
			if tiles[i] != WALL:
				var c := (y * 2 + 2) * FINE_W + x * 2 + 2
				walls[c] = 0
				walls[c + 1] = 0
				walls[c + FINE_W] = 0
				walls[c + FINE_W + 1] = 0
	_dist.resize(W * H)
	_dist.fill(FAR)
	_wide.resize(W * H)
	_wide.fill(FAR)
	_passable.resize(W * H)
	_roomy.resize(W * H)
	for y in H:
		for x in W:
			var i := y * W + x
			_passable[i] = int(tiles[i] == FREE)
			_roomy[i] = int(tile(x, y) + tile(x - 1, y) + tile(x, y - 1) + tile(x - 1, y - 1) == 0)


func tile(x: int, y: int) -> int:
	return WALL if x < 0 or y < 0 or x >= W or y >= H else tiles[y * W + x]


func box_free(at: Vector2, r: float) -> bool:
	for y in range(floori(at.y - r + SKIN) + 8, floori(at.y + r - SKIN) + 9):
		for x in range(floori(at.x - r + SKIN) + 12, floori(at.x + r - SKIN) + 13):
			if tile(x, y) != FREE:
				return false
	return true


func bounded(at: Vector2, margin: float) -> Vector2:
	var most := half - Vector2(margin, margin)
	return at.clamp(-most, most)


## Moves a square body and lets it slide along whatever it meets.
func slide(from: Vector2, to: Vector2, r: float) -> Vector2:
	if open:
		return bounded(to, r)
	var p := from
	var gap := to - from
	var n := ceili(maxf(absf(gap.x), absf(gap.y)) / 0.4)
	if n == 0:
		return from
	var step := gap / n
	for i in n:
		if step.x != 0.0:
			var x := p.x + step.x
			if box_free(Vector2(x, p.y), r):
				p.x = x
			elif step.x > 0.0:
				p.x = maxf(p.x, _checked(floorf(x + r) - r, p.x, p.y, r, true))
			else:
				p.x = minf(p.x, _checked(ceilf(x - r) + r, p.x, p.y, r, true))
		if step.y != 0.0:
			var y := p.y + step.y
			if box_free(Vector2(p.x, y), r):
				p.y = y
			elif step.y > 0.0:
				p.y = maxf(p.y, _checked(floorf(y + r) - r, p.y, p.x, r, false))
			else:
				p.y = minf(p.y, _checked(ceilf(y - r) + r, p.y, p.x, r, false))
	return p


## The place right at the wall if the body fits there, else where it already was.
func _checked(edge: float, now: float, other: float, r: float, along_x: bool) -> float:
	return edge if box_free(Vector2(edge, other) if along_x else Vector2(other, edge), r) else now


## Nearest place where a body of this size fits.
func free_spot(at: Vector2, r: float) -> Vector2:
	var p := bounded(at, r)
	if open or box_free(p, r):
		return p
	var best := Vector2.ZERO
	var best_d := INF
	for y in H:
		for x in W:
			var c := Vector2(x - 11.5, y - 7.5)
			var d := c.distance_squared_to(p)
			if tiles[y * W + x] == FREE and d < best_d and box_free(c, r):
				best_d = d
				best = c
	return best


## Distance to the first wall along a direction, at most "reach". With pits, those stop it too.
func ray(from: Vector2, dir: Vector2, reach: float, pits := false) -> float:
	var tx := INF
	var ty := INF
	if open:
		if absf(dir.x) > 0.0001:
			tx = (signf(dir.x) * half.x - from.x) / dir.x
		if absf(dir.y) > 0.0001:
			ty = (signf(dir.y) * half.y - from.y) / dir.y
		hit_x = tx < ty
		return clampf(minf(tx, ty), 0.0, reach)
	var x := floori(from.x)
	var y := floori(from.y)
	var sx := 1 if dir.x > 0.0 else -1
	var sy := 1 if dir.y > 0.0 else -1
	var dx := INF
	var dy := INF
	if absf(dir.x) > 0.0001:
		dx = absf(1.0 / dir.x)
		tx = (x + 1 - from.x if sx > 0 else from.x - x) * dx
	if absf(dir.y) > 0.0001:
		dy = absf(1.0 / dir.y)
		ty = (y + 1 - from.y if sy > 0 else from.y - y) * dy
	while true:
		var t := minf(tx, ty)
		if t >= reach:
			break
		hit_x = tx < ty
		if hit_x:
			x += sx
			tx += dx
		else:
			y += sy
			ty += dy
		var here := tile(x + 12, y + 8)
		if here == WALL or (pits and here == PIT):
			return t
	return reach


func sees(from: Vector2, to: Vector2) -> bool:
	if open:
		return true
	var d := from.distance_to(to)
	return d < 0.01 or ray(from, (to - from) / d, d) >= d


## Whether a body can walk straight from one point to the other.
func walks(from: Vector2, to: Vector2, r: float) -> bool:
	if open:
		return true
	var d := from.distance_to(to)
	if d < 0.01:
		return true
	var dir := (to - from) / d
	var side := dir.orthogonal() * r
	return ray(from + side, dir, d, true) >= d and ray(from - side, dir, d, true) >= d


## Spreads walking distances from the goals over the room. Foes then follow downhill().
func flood(goals: PackedVector2Array, wide := true) -> void:
	var seeds := PackedInt32Array()
	var wide_seeds := PackedInt32Array()
	for g in goals:
		var x := clampi(floori(g.x) + 12, 0, W - 1)
		var y := clampi(floori(g.y) + 8, 0, H - 1)
		seeds.append(y * W + x)
		for c: int in [y * W + x, y * W + x + 1, (y + 1) * W + x, (y + 1) * W + x + 1]:
			if c < W * H and _roomy[c]:
				wide_seeds.append(c)
	_spread(_dist, _passable, seeds)
	if wide:
		_spread(_wide, _roomy, wide_seeds)


func _spread(dist: PackedInt32Array, passable: PackedByteArray, seeds: PackedInt32Array) -> void:
	dist.fill(FAR)
	var queue := PackedInt32Array()
	for i in seeds:
		if dist[i] == FAR:
			dist[i] = 0
			queue.append(i)
	var at := 0
	while at < queue.size():
		var i := queue[at]
		at += 1
		var x := i % W
		var d := dist[i] + 1
		if x > 0 and dist[i - 1] == FAR and passable[i - 1]:
			dist[i - 1] = d
			queue.append(i - 1)
		if x < W - 1 and dist[i + 1] == FAR and passable[i + 1]:
			dist[i + 1] = d
			queue.append(i + 1)
		if i >= W and dist[i - W] == FAR and passable[i - W]:
			dist[i - W] = d
			queue.append(i - W)
		if i < W * (H - 1) and dist[i + W] == FAR and passable[i + W]:
			dist[i + W] = d
			queue.append(i + W)


func steps_at(at: Vector2) -> int:
	var x := floori(at.x) + 12
	var y := floori(at.y) + 8
	return FAR if x < 0 or y < 0 or x >= W or y >= H else _dist[y * W + x]


## Direction of the next step on the way to the nearest goal, zero if there is none.
func downhill(at: Vector2, r: float) -> Vector2:
	if r > 0.5:
		return _downhill_wide(at, r)
	var x := floori(at.x) + 12
	var y := floori(at.y) + 8
	var best := steps_at(at)
	var goal := at
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if tile(x + dx, y + dy) != FREE or (dx != 0 and dy != 0 and (tile(x + dx, y) != FREE or tile(x, y + dy) != FREE)):
				continue
			var d := _dist[(y + dy) * W + x + dx]
			if d < best:
				best = d
				goal = Vector2(x + dx - 11.5, y + dy - 7.5)
	return (goal - at).normalized()


## Bodies wider than a tile walk over the corners between four free tiles, where up to two units fit through.
## The generator makes sure that all of those connect.
func _downhill_wide(at: Vector2, r: float) -> Vector2:
	var near := Vector2i(-1, -1)
	var near_d := INF
	var mid := Vector2i(roundi(at.x) + 12, roundi(at.y) + 8)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c := mid + Vector2i(dx, dy)
			if c.x > 0 and c.y > 0 and c.x < W and c.y < H and _roomy[c.y * W + c.x]:
				var d := at.distance_squared_to(Vector2(c.x - 12, c.y - 8))
				if d < near_d:
					near_d = d
					near = c
	if near.x < 0:
		return Vector2.ZERO
	var i := near.y * W + near.x
	var here := Vector2(near.x - 12, near.y - 8)
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := near + step
		if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H or _wide[n.y * W + n.x] >= _wide[i]:
			continue
		# Line up with the gap before going through it.
		var off := absf((at - here).dot(Vector2(step.y, step.x)))
		return ((here if off > 1.0 - r else here + Vector2(step)) - at).normalized()
	return (here - at).normalized() if near_d > 0.01 else Vector2.ZERO
