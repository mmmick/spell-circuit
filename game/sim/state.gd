extends RefCounted
## State of the host simulation and the helpers every other layer uses.
## Layers: state <- spells <- foes <- sim.gd. No nodes and no rendering, so all of it runs headless.

const Data := preload("res://data.gd")
const Layout := preload("res://sim/layout.gd")

const DT := 1.0 / 30.0
const HALF_X := 12.0
const HALF_Z := 8.0
const MAX_PLAYERS := 4
const MAX_PROJECTILES := 400
const MAX_ENEMY_SHOTS := 120
const MAX_ZONES := 24
const MAX_FOES := 60
const MAX_BEAMS := 8
const MAX_BIG := 32
const MAX_GEN := 3
const PLAYER_SPEED := 6.0
const PLAYER_RADIUS := 0.35
const PLAYER_MARGIN := 0.5  # distance kept from walls
const WALL_HALF := 0.5
## Blend results may not use the last shots under the cap, so fresh casts always appear.
const CAST_RESERVE := 60
const MAX_COSMETIC_EVENTS := 40

## Lookup grid of half-unit cells with a border, so neighbour lookups never leave it.
const GRID_W := 52
const GRID_H := 36

enum { SHOT, ORB, WISP }
## Warning shapes. NONE; CIRCLE: size is the radius; LINE: size is the length; FAN: size is the full spread.
enum { TELL_NONE, TELL_CIRCLE, TELL_LINE, TELL_FAN }

class Player:
	var slot := 0
	var cls := 0
	var pos := Vector2.ZERO
	var aim := Vector2.DOWN
	var cursor := Vector2.ZERO
	var move := Vector2.ZERO
	var held := 0
	var latch := 0  # buttons pressed since the last step, so a quick tap is never lost
	var idle := 0.0
	var hp := 100.0
	var max_hp := 100.0
	var downed := false
	var down_time := 0.0
	var self_revive := true
	var revive := 0.0
	var ready := false
	var dash_cd := 0.0
	var dash_time := 0.0
	var dash_dir := Vector2.ZERO
	var safe := 0.0
	var cd := PackedFloat32Array([0, 0, 0, 0])
	var cd_max := PackedFloat32Array([1, 1, 1, 1])
	var slots: Array[Dictionary] = []
	var passives := {}
	var offer: Array[Dictionary] = []
	var picks := 0
	var rerolls := 0
	var serial := 0  # changes with every offer, so an old click cannot take a new card
	var pick_time := 0.0
	var away := false
	var may_leave := false  # set once outside every exit, so nobody leaves without wanting to
	var first_offer := true
	var token := 0
	var given := 0  # picks handed out in this run when the player left

	func stacks(passive: int) -> int:
		return passives.get(passive, 0)

	func bonus(passive: int) -> float:
		return passives.get(passive, 0) * Data.PASSIVES[passive].value

class Foe:
	var id := 0
	var kind := 0
	var pos := Vector2.ZERO
	var angle := 0.0
	var hp := 1.0
	var max_hp := 1.0
	var radius := 0.4
	var speed := 1.0
	var dmg := 1.0
	var state := 0
	var time := 0.0  # until the next change of state
	var wind := 1.0
	var attack := 0
	var shots_left := 0
	var turn := 0.0
	var cooldown := 0.0
	var cursed := false
	var burn := 0.0
	var burn_time := 0.0
	var burn_mask := 0
	var boss := false
	var elite := false
	var called := false
	# Refreshed now and then: whether the target can be shot at, and reached in a straight line.
	var sight := true
	var direct := true
	# What the attack being wound up will hit. The attack itself uses the same numbers.
	var tell := 0
	var tell_size := 0.0

class Zone:
	var id := 0
	var el := 0
	var shape := 0
	var skill := 0
	var pos := Vector2.ZERO
	var angle := 0.0  # a wall runs along this direction
	var radius := 1.0
	var life := 1.0
	var max_life := 1.0
	var dmg := 0.0
	var mask := 0
	var runes := 0
	var count := 0
	var spread := 0.0
	var tick := 0.0
	var erupt := 0.0
	var small := false  # left behind by the Linger rune
	var cells := PackedInt32Array()

class Beam:
	var el := 0
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var life := 0.0
	var max_life := 0.25

var players := {}  # slot -> Player
var foes: Array[Foe] = []
var zones: Array[Zone] = []  # fixed slots, null when free
var beams: Array[Beam] = []
var events: Array[Array] = []  # [type, pos, a, b]
var rng := RandomNumberGenerator.new()
var tick := 0
var stress := false  # load test: caps stay full, nobody is hurt and the wave never ends
var phase := Data.Phase.LOBBY
var wave := 0  # in the dungeon: the floor, from 1
var mode := Data.Mode.ARENA
var layout := Layout.new()
var entry := Vector2(0, 1)  # where the party comes in
var room_threat := 1.0
var blends := 0
var kills := 0
var last_blend := 0

# Player shots, one entry per shot in every array.
var pos := PackedVector2Array()
var vel := PackedVector2Array()
var element := PackedByteArray()
var size := PackedByteArray()
var kind := PackedByteArray()
var src := PackedByteArray()  # skill id, 255 for blend results
var gen := PackedByteArray()
var bounces := PackedByteArray()
var chain := PackedByteArray()
var runes := PackedByteArray()
var owners := PackedByteArray()  # bit per player involved
var age := PackedFloat32Array()
var life := PackedFloat32Array()
var arm := PackedFloat32Array()  # age from which the shot can blend
var dmg := PackedFloat32Array()
var rad := PackedFloat32Array()
var pulse := PackedFloat32Array()  # next hit of an orb or wisp
var aux := PackedFloat32Array()  # wisp: orbit angle, orb: unused
var last_hit := PackedInt32Array()  # foe id, or the owner's slot for wisps
var seen := PackedInt64Array()  # zones already passed, bit per zone slot

var epos := PackedVector2Array()
var evel := PackedVector2Array()
var eage := PackedFloat32Array()
var edmg := PackedFloat32Array()

# Bit per zone or foe in each grid cell.
var zone_bits := PackedInt64Array()
var foe_bits := PackedInt64Array()
var frost_bits := 0
var shadow_bits := 0
var bramble_bits := 0

# Passives of the players in an owner mask, indexed by that mask.
var gen_limit := PackedByteArray()
var blend_power := PackedFloat32Array()
var blend_extra := PackedByteArray()

var _next_id := 1
var _cosmetic := 0
static var _bit_index := {}


func _init(seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	if _bit_index.is_empty():
		for i in 64:
			_bit_index[1 << i] = i
	zones.resize(MAX_ZONES)
	zone_bits.resize(GRID_W * GRID_H)
	foe_bits.resize(GRID_W * GRID_H)
	refresh_tables()


func emit(type: int, at: Vector2, a: int = 0, b: int = 0) -> void:
	if type in [Data.Ev.BLEND, Data.Ev.EXPLODE, Data.Ev.FOE_DIE, Data.Ev.FOE_BLOCK]:
		if _cosmetic >= MAX_COSMETIC_EVENTS:
			return
		_cosmetic += 1
	events.append([type, at, a, b])


func clear_events() -> void:
	events.clear()
	_cosmetic = 0


func refresh_tables() -> void:
	gen_limit.resize(16)
	blend_power.resize(16)
	blend_extra.resize(16)
	for mask in 16:
		var deep := 0
		var power := 1.0
		var extra := 0
		for slot: int in players:
			if mask & (1 << slot):
				var p: Player = players[slot]
				deep = maxi(deep, p.stacks(Data.Passive.DEEP_CHAOS))
				power += p.bonus(Data.Passive.CATALYST)
				extra += p.stacks(Data.Passive.OVERFLOW)
		gen_limit[mask] = MAX_GEN + deep
		blend_power[mask] = power
		blend_extra[mask] = extra


func cell(p: Vector2) -> int:
	return int((p.y + 9.0) * 2.0) * GRID_W + int((p.x + 13.0) * 2.0)


## Keeps a point within the outline of the room. Walls inside it do not count.
func inside(p: Vector2, margin: float = 0.5) -> Vector2:
	return layout.bounded(p, margin)


## How strong foes are, in arena waves.
func threat() -> float:
	return room_threat if mode == Data.Mode.DUNGEON else float(wave)


func heal(p: Player, amount: float) -> void:
	if not p.downed:
		p.hp = minf(p.hp + amount, p.max_hp)


func heal_mask(mask: int, passive: int, cls: int) -> void:
	if mode == Data.Mode.DUNGEON and foes.is_empty():
		return  # no farming health in an empty room
	for slot: int in players:
		var p: Player = players[slot]
		if mask & (1 << slot):
			if cls >= 0 and p.cls == cls:
				heal(p, 1.0)
			if passive >= 0 and p.stacks(passive) > 0 and rng.randf() < p.bonus(passive):
				heal(p, 1.0)


func nearest_foe(at: Vector2, reach: float, skip_id: int = -1) -> Foe:
	var best := reach * reach
	var found: Foe = null
	for f in foes:
		if f.id != skip_id and f.hp > 0.0:
			var d := at.distance_squared_to(f.pos)
			if d < best:
				best = d
				found = f
	return found


func nearest_player(at: Vector2) -> Player:
	var best := INF
	var found: Player = null
	for slot: int in players:
		var p: Player = players[slot]
		if not p.downed:
			var d := at.distance_squared_to(p.pos)
			if d < best:
				best = d
				found = p
	return found


func spawn_foe(foe_kind: int, at: Vector2, hp_scale: float = 1.0, elite: bool = false) -> Foe:
	if foes.size() >= MAX_FOES:
		return null
	var d: Dictionary = Data.FOES[foe_kind]
	var f := Foe.new()
	f.id = _next_id
	_next_id = _next_id % 65535 + 1
	f.kind = foe_kind
	f.boss = Data.BOSSES.has(foe_kind)
	f.elite = elite
	f.radius = d.radius * (Data.ELITE_SIZE if elite else 1.0)
	f.pos = layout.free_spot(at, maxf(f.radius, 0.5))
	var extra := maxi(players.size() - 1, 0)
	if f.boss:
		f.max_hp = d.hp * (1.0 + Data.BOSS_HP_PLAYER * extra) * hp_scale
	else:
		f.max_hp = d.hp * pow(Data.FOE_HP_WAVE, maxf(threat() - 1.0, 0.0)) * (1.0 + Data.FOE_HP_PLAYER * extra) * hp_scale
	if elite:
		f.max_hp *= Data.ELITE_HP
	f.hp = f.max_hp
	f.speed = d.speed
	f.dmg = d.dmg * (1.0 + Data.FOE_DMG_WAVE * maxf(threat() - 1.0, 0.0)) * (Data.ELITE_DAMAGE if elite else 1.0)
	f.cooldown = rng.randf_range(0.5, 1.5)
	foes.append(f)
	return f


func add_shot(at: Vector2, velocity: Vector2, el: int, shot_kind: int, skill: int, generation: int, bounce: int,
		jumps: int, rune_bits: int, mask: int, lifetime: float, damage: float, radius: float, size_: int,
		armed: float = 0.18) -> int:
	var i := pos.size()
	if i >= MAX_PROJECTILES:
		return -1
	pos.append(at)
	vel.append(velocity)
	element.append(el)
	size.append(size_)
	kind.append(shot_kind)
	src.append(skill)
	gen.append(generation)
	bounces.append(bounce)
	chain.append(jumps)
	runes.append(rune_bits)
	owners.append(mask)
	age.append(0.0)
	life.append(lifetime)
	arm.append(armed)
	dmg.append(damage)
	rad.append(radius)
	pulse.append(0.1)
	aux.append(0.0)
	last_hit.append(-1)
	seen.append(0)
	return i


func remove_shot(i: int) -> void:
	var last := pos.size() - 1
	if i != last:
		pos[i] = pos[last]
		vel[i] = vel[last]
		element[i] = element[last]
		size[i] = size[last]
		kind[i] = kind[last]
		src[i] = src[last]
		gen[i] = gen[last]
		bounces[i] = bounces[last]
		chain[i] = chain[last]
		runes[i] = runes[last]
		owners[i] = owners[last]
		age[i] = age[last]
		life[i] = life[last]
		arm[i] = arm[last]
		dmg[i] = dmg[last]
		rad[i] = rad[last]
		pulse[i] = pulse[last]
		aux[i] = aux[last]
		last_hit[i] = last_hit[last]
		seen[i] = seen[last]
	resize_shots(last)


func resize_shots(n: int) -> void:
	for a: Variant in [pos, vel, element, size, kind, src, gen, bounces, chain, runes, owners, age, life, arm,
			dmg, rad, pulse, aux, last_hit, seen]:
		a.resize(n)


func add_enemy_shot(at: Vector2, velocity: Vector2, damage: float) -> void:
	if epos.size() < MAX_ENEMY_SHOTS:
		epos.append(at)
		evel.append(velocity)
		eage.append(0.0)
		edmg.append(damage)


func add_beam(from: Vector2, to: Vector2, el: int, lifetime: float) -> void:
	# A beam does its work at once; what stays is only the picture, so the oldest can go.
	if beams.size() >= MAX_BEAMS:
		beams.remove_at(0)
	var b := Beam.new()
	b.from = from
	b.to = to
	b.el = el
	b.life = lifetime
	b.max_life = lifetime
	beams.append(b)


## Takes a free slot, or that of the oldest small zone, or of the oldest zone.
func place_zone(z: Zone) -> void:
	var at := zones.find(null)
	if at < 0:
		var best := INF
		for i in MAX_ZONES:
			var score := zones[i].life + (0.0 if zones[i].small else 1000.0)
			if zones[i].shape == Data.Shape.METEOR:
				score += 2000.0
			if score < best:
				best = score
				at = i
		remove_zone(at)
	z.id = _next_id
	_next_id = _next_id % 65535 + 1
	zones[at] = z
	var bit := 1 << at
	for i in seen.size():
		seen[i] &= ~bit
	if z.shape == Data.Shape.METEOR:
		return
	z.cells = _covered(z)
	for c in z.cells:
		zone_bits[c] |= bit
	_refresh_zone_bits()


func remove_zone(at: int) -> void:
	var bit := 1 << at
	for c in zones[at].cells:
		zone_bits[c] &= ~bit
	zones[at] = null
	_refresh_zone_bits()


func _covered(z: Zone) -> PackedInt32Array:
	var out := PackedInt32Array()
	var along := Vector2.from_angle(z.angle) * z.radius
	var wall := z.shape == Data.Shape.WALL
	var reach := z.radius + WALL_HALF if wall else z.radius
	for y in range(maxi(int((z.pos.y - reach + 9.0) * 2.0), 2), mini(int((z.pos.y + reach + 9.0) * 2.0), GRID_H - 2) + 1):
		for x in range(maxi(int((z.pos.x - reach + 13.0) * 2.0), 2), mini(int((z.pos.x + reach + 13.0) * 2.0), GRID_W - 2) + 1):
			var p := Vector2((x + 0.5) * 0.5 - 13.0, (y + 0.5) * 0.5 - 9.0)
			var d := p.distance_to(z.pos)
			if wall:
				d = p.distance_to(Geometry2D.get_closest_point_to_segment(p, z.pos - along, z.pos + along))
				if d <= WALL_HALF:
					out.append(y * GRID_W + x)
			elif d <= z.radius:
				out.append(y * GRID_W + x)
	return out


func _refresh_zone_bits() -> void:
	frost_bits = 0
	shadow_bits = 0
	bramble_bits = 0
	for i in MAX_ZONES:
		var z := zones[i]
		if z == null or z.shape == Data.Shape.METEOR or z.shape == Data.Shape.PRISM:
			continue
		if z.el == Data.El.FROST:
			frost_bits |= 1 << i
		elif z.el == Data.El.SHADOW:
			shadow_bits |= 1 << i
		if z.shape == Data.Shape.WALL and z.el == Data.El.NATURE:
			bramble_bits |= 1 << i


func clear_world() -> void:
	resize_shots(0)
	foes.clear()
	beams.clear()
	clear_enemy_shots()
	for i in MAX_ZONES:
		if zones[i]:
			remove_zone(i)


func clear_enemy_shots() -> void:
	epos.clear()
	evel.clear()
	eage.clear()
	edmg.clear()
