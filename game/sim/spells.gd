extends "res://sim/state.gd"
## Casting, player shots, zones, beams and the blending between them.

const SPLIT := 1 << Data.Rune.SPLIT
const BOUNCE := 1 << Data.Rune.BOUNCE
const CHAIN := 1 << Data.Rune.CHAIN
const EXPLODE := 1 << Data.Rune.EXPLODE
const LINGER := 1 << Data.Rune.LINGER
const ECHO := 1 << Data.Rune.ECHO

const BLEND_DIST_SQ := 0.5 * 0.5
const FORWARD: Array[int] = [1, GRID_W - 1, GRID_W, GRID_W + 1]
const ZONE_TICK := 0.5
const ERUPT_TIME := 1.3
const ORB_PULSE := 0.3
const SMALL_ZONES := 4  # per player
const EXPLOSIONS_PER_STEP := 10
const BEAM_BLENDS := 10

var _born: Array[Array] = []  # volleys that start after dead shots have been removed
var _echoes: Array[Array] = []  # [time, player, slot, damage factor]
var _dead := PackedByteArray()
var _next := PackedInt32Array()
var _head := PackedInt32Array()
var _cells := PackedInt32Array()
var _ready_shots := PackedInt32Array()
var _bigs := PackedInt32Array()
var _voids := PackedInt32Array()
var _explosions := 0


func _on_foe_killed(_f: Foe) -> void:
	pass  # overridden by the next layer


func hurt_foe(f: Foe, amount: float, mask: int, el: int) -> void:
	if f.hp <= 0.0:
		return
	if f.cursed:
		amount *= 1.3
	f.hp -= amount
	if el == Data.El.FIRE:
		f.burn = maxf(f.burn, amount * 0.15)
		f.burn_time = 2.0
		f.burn_mask = mask
	if f.hp <= 0.0:
		kills += 1
		heal_mask(mask, -1, Data.Cls.WARLOCK)
		emit(Data.Ev.FOE_DIE, f.pos, f.kind)
		_on_foe_killed(f)


func explode(at: Vector2, radius: float, damage: float, mask: int, el: int) -> void:
	if _explosions >= EXPLOSIONS_PER_STEP:
		return
	_explosions += 1
	emit(Data.Ev.EXPLODE, at, el, mini(roundi(radius * 10.0), 255))
	for f in foes:
		var r := radius + f.radius
		if at.distance_squared_to(f.pos) < r * r:
			hurt_foe(f, damage, mask, el)


## Lightning-like jump from one foe to others.
func arc(from: Foe, damage: float, mask: int, el: int, jumps: int) -> void:
	var skip := from.id
	var at := from.pos
	for i in jumps:
		var f := nearest_foe(at, 4.0, skip)
		if f == null:
			return
		if beams.size() < MAX_BEAMS - 2:
			add_beam(at, f.pos, el, 0.15)
		skip = f.id
		at = f.pos
		hurt_foe(f, damage, mask, el)


func add_zone(shape: int, el: int, at: Vector2, angle: float, radius: float, lifetime: float, damage: float,
		mask: int, rune_bits: int, skill: int, count: int = 0, spread: float = 0.0) -> Zone:
	var z := Zone.new()
	z.shape = shape
	z.el = el
	z.pos = inside(at)
	z.angle = angle
	z.radius = radius
	z.life = lifetime
	z.max_life = lifetime
	z.dmg = damage
	z.mask = mask
	z.runes = rune_bits
	z.skill = skill
	z.count = count
	z.spread = spread
	z.tick = 0.1
	z.erupt = 0.5
	place_zone(z)
	return z


func _linger(at: Vector2, el: int, damage: float, mask: int) -> void:
	var oldest := -1
	var n := 0
	for i in MAX_ZONES:
		var z := zones[i]
		if z and z.small and z.mask == mask:
			n += 1
			if oldest < 0 or z.life < zones[oldest].life:
				oldest = i
	if n >= SMALL_ZONES:
		remove_zone(oldest)
	add_zone(Data.Shape.ZONE, el, at, 0.0, 1.1, 2.5, maxf(damage * 0.35, 2.0), mask, 0, 255).small = true


## Creates a blend: counts it, credits everybody involved and queues the resulting shots.
func blend(at: Vector2, el_a: int, el_b: int, damage: float, mask: int, generation: int) -> void:
	var key := Data.blend_key(el_a, el_b)
	var r: Array = Data.BLENDS[key]
	_count_blend(at, key, mask)
	_born.append([at, rng.randf() * TAU, r[1], r[2] + blend_extra[mask], TAU, r[3], generation, 1,
		damage * Data.BLEND_DAMAGE, mask])


func _count_blend(at: Vector2, key: int, mask: int) -> void:
	blends += 1
	last_blend = key
	emit(Data.Ev.BLEND, at, Data.BLENDS[key][1], key)
	heal_mask(mask, Data.Passive.LEECH, -1)


# Casting --------------------------------------------------------------------------------------

func cooldown(p: Player, skill: int) -> float:
	var t: float = Data.SKILLS[skill].cd * pow(1.0 - Data.PASSIVES[Data.Passive.HASTE].value, p.stacks(Data.Passive.HASTE))
	return t * 0.9 if p.cls == Data.Cls.SORCERESS else t


func cast(p: Player, i: int) -> void:
	var skill: int = p.slots[i].skill
	p.cd_max[i] = cooldown(p, skill)
	p.cd[i] = p.cd_max[i]
	_cast_once(p, i, 1.0)
	if p.cls == Data.Cls.CHRONOMANCER and rng.randf() < 0.1:
		_echoes.append([0.15, p, i, 1.0])
	if p.slots[i].runes.has(Data.Rune.ECHO):
		_echoes.append([0.5, p, i, 0.5])


func _step_echoes() -> void:
	for n in range(_echoes.size() - 1, -1, -1):
		var e := _echoes[n]
		e[0] -= DT
		if e[0] <= 0.0:
			_echoes.remove_at(n)
			var p: Player = e[1]
			if players.get(p.slot) == p and not p.downed and p.slots[e[2]].skill >= 0:
				_cast_once(p, e[2], e[3])


func _cast_once(p: Player, i: int, factor: float) -> void:
	var skill: int = p.slots[i].skill
	var level: int = p.slots[i].level
	var s: Dictionary = Data.SKILLS[skill]
	var shape: int = s.shape
	var el: int = s.el
	var bits := 0
	for r: int in p.slots[i].runes:
		bits |= 1 << r
	var mask := 1 << p.slot
	var damage: float = s.dmg * (1.0 + Data.LEVEL_DAMAGE * (level - 1)) * (1.0 + p.bonus(Data.Passive.POWER)) * factor
	var area := (1.0 + Data.LEVEL_AREA * (level - 1)) * (1.0 + p.bonus(Data.Passive.WIDE))
	var count: int = s.count
	if shape in [Data.Shape.BOLT, Data.Shape.WISP, Data.Shape.PRISM]:
		count += int(level >= 3) + int(level >= 5)
	if shape in [Data.Shape.ZONE, Data.Shape.WALL] and p.cls == Data.Cls.ALCHEMIST:
		area *= 1.2
	var speed: float = s.speed * (1.25 if p.cls == Data.Cls.ARCHER else 1.0)
	var lifetime: float = s.life
	var radius: float = s.radius
	var angle := p.aim.angle()
	var muzzle := inside(p.pos + p.aim * 0.6, 0.1)
	if layout.walls[cell(muzzle)]:
		muzzle = p.pos
	var target := inside(p.cursor)
	var side := p.aim.orthogonal()
	var split := bits & SPLIT != 0
	var hops := 2 if bits & CHAIN else 0
	var bounce := 2 if bits & BOUNCE else 0
	if bits & BOUNCE and shape not in [Data.Shape.BEAM, Data.Shape.METEOR]:
		lifetime *= 1.5
	emit(Data.Ev.CAST, p.pos, p.slot, skill)
	match shape:
		Data.Shape.BOLT:
			if skill == Data.Skill.SPORES:
				bounce += 1
			count += 2 if split else 0
			radius *= 1.0 + p.bonus(Data.Passive.WIDE)
			for n in count:
				var t := 0.0 if count == 1 else float(n) / (count - 1) - 0.5
				# Only one shot per volley leaves a zone, otherwise the floor is nothing but zones.
				var own_bits := bits if n == count / 2 else bits & ~LINGER
				var v := Vector2.from_angle(angle + t * s.spread) * speed
				if skill == Data.Skill.SPARK_BURST or skill == Data.Skill.SPORES:
					v = v.rotated(rng.randf_range(-0.12, 0.12)) * rng.randf_range(0.8, 1.15)
				add_shot(muzzle, v, el, SHOT, skill, 0, bounce, hops, own_bits, mask, lifetime, damage, radius,
					1 if s.radius > 0.3 else 0)
		Data.Shape.ORB:
			count += int(split)
			if skill == Data.Skill.BALL_LIGHTNING:
				bounce += 2
			for n in count:
				var t := 0.0 if count == 1 else float(n) / (count - 1) - 0.5
				_make_room_for_big()
				add_shot(muzzle, Vector2.from_angle(angle + t * 0.6) * speed, el, ORB, skill, 0, bounce, hops, bits,
					mask, lifetime, damage, radius * area, 2)
		Data.Shape.WISP:
			count += 2 if split else 0
			for n in count:
				_make_room_for_big()
				var w := add_shot(p.pos, Vector2.ZERO, el, WISP, skill, 0, 0, hops, bits, mask, lifetime, damage, 0.45, 1)
				if w >= 0:
					aux[w] = float(n) / count * s.spread
					last_hit[w] = p.slot
		Data.Shape.ZONE:
			radius *= area
			add_zone(shape, el, target, angle, radius, lifetime, damage, mask, bits, skill)
			if split:
				add_zone(shape, el, target + side * radius * 1.3, angle, radius * 0.8, lifetime, damage, mask, bits, skill)
		Data.Shape.WALL:
			var along := angle + PI / 2
			add_zone(shape, el, target, along, radius * area, lifetime, damage, mask, bits, skill)
			if split:
				add_zone(shape, el, target + p.aim * 1.8, along, radius * area * 0.8, lifetime, damage, mask, bits, skill)
		Data.Shape.PRISM:
			lifetime *= 0.5 + 0.5 * factor
			var power := 10.0 * (1.0 + Data.LEVEL_DAMAGE * (level - 1)) * (1.0 + p.bonus(Data.Passive.POWER)) * factor
			add_zone(shape, el, target, angle, radius * area, lifetime, power, mask, bits, skill, count, s.spread)
			if split:
				add_zone(shape, el, target + side * 2.2, angle, radius * area, lifetime, power, mask, bits, skill, count, s.spread)
		Data.Shape.METEOR:
			add_zone(shape, el, target, angle, radius * area, lifetime, damage, mask, bits, skill, 5 + level / 2)
			if split:
				add_zone(shape, el, target + side * 2.2, angle, radius * area * 0.8, lifetime * 1.3, damage, mask, bits,
					skill, 5 + level / 2)
		Data.Shape.BEAM:
			if skill == Data.Skill.STORM_BEAM:
				hops += 2
			for n in (3 if split else 1):
				var a: float = angle + [0.0, 0.3, -0.3][n]
				_fire_beam(muzzle, a, el, damage, mask, bits, radius * area, bounce, hops, lifetime)


## Orbs and wisps never use up the shot cap: the oldest one makes room.
func _make_room_for_big() -> void:
	var n := 0
	var oldest := -1
	for i in kind.size():
		if kind[i] != SHOT:
			n += 1
			if oldest < 0 or age[i] > age[oldest]:
				oldest = i
	if n >= MAX_BIG:
		remove_shot(oldest)


func _fire_beam(from: Vector2, angle: float, el: int, damage: float, mask: int, bits: int, width: float,
		bounce: int, hops: int, lifetime: float) -> void:
	var dir := Vector2.from_angle(angle)
	var sparks := 0
	for leg in bounce + 1:
		var to := inside(from + dir * layout.ray(from, dir, 100.0), 0.0)
		var along_x := layout.hit_x
		add_beam(from, to, el, lifetime)
		var first: Foe = null
		var first_d := INF
		for f in foes:
			var r := width + f.radius
			if f.hp > 0.0 and f.pos.distance_squared_to(Geometry2D.get_closest_point_to_segment(f.pos, from, to)) < r * r:
				hurt_foe(f, damage, mask, el)
				var d := f.pos.distance_squared_to(from)
				if d < first_d:
					first_d = d
					first = f
		if first and hops > 0:
			arc(first, damage * 0.7, mask, el, hops)
		if leg == 0:
			var mark := first.pos if first else to
			if bits & EXPLODE:
				explode(mark, 1.6, damage * 0.6, mask, el)
			if bits & LINGER:
				_linger(mark, el, damage, mask)
		var reach := (width + 0.35) * (width + 0.35)
		for i in range(pos.size() - 1, -1, -1):
			if sparks >= BEAM_BLENDS:
				break
			if element[i] == el or gen[i] >= gen_limit[owners[i]] or age[i] < arm[i]:
				continue
			if pos[i].distance_squared_to(Geometry2D.get_closest_point_to_segment(pos[i], from, to)) > reach:
				continue
			sparks += 1
			blend(pos[i], el, element[i], (damage + dmg[i]) * 0.5, mask | owners[i], gen[i] + 1)
			if kind[i] == SHOT:
				remove_shot(i)
			else:
				arm[i] = age[i] + 0.25
		var crossed := {}
		for n in int(from.distance_to(to) / 0.4) + 1:
			var at := from + dir * n * 0.4
			var here := zone_bits[cell(at)]
			while here:
				var bit := here & -here
				here ^= bit
				if crossed.has(bit):
					continue
				crossed[bit] = true
				var z := zones[_bit_index[bit]]
				if z.el != el:
					blend(at, el, z.el, damage * 0.6, mask | z.mask, 1)
				elif z.shape == Data.Shape.PRISM:
					_born.append([z.pos, angle, el, z.count, z.spread, 11.0, 1, 0, damage * 0.6, mask | z.mask])
		if leg == bounce:
			break
		if along_x:
			dir.x = -dir.x
		else:
			dir.y = -dir.y
		from = to


# Zones ----------------------------------------------------------------------------------------

func _step_zones() -> void:
	for i in MAX_ZONES:
		var z := zones[i]
		if z == null:
			continue
		z.life -= DT
		if z.life <= 0.0:
			remove_zone(i)
			if z.shape == Data.Shape.METEOR:
				_impact(z)
			else:
				if z.runes & EXPLODE:
					explode(z.pos, z.radius * 1.2, maxf(z.dmg * 4.0, 10.0), z.mask, z.el)
				if z.runes & LINGER:
					_linger(z.pos, z.el, z.dmg * 2.0, z.mask)
			continue
		if z.shape == Data.Shape.METEOR:
			continue
		z.tick -= DT
		if z.tick <= 0.0 and z.shape != Data.Shape.PRISM:
			z.tick += ZONE_TICK
			var hit := 0
			for c in z.cells:
				hit |= foe_bits[c]
			var first := true
			while hit:
				var bit := hit & -hit
				hit ^= bit
				var f: Foe = foes[_bit_index[bit]]
				hurt_foe(f, z.dmg, z.mask, z.el)
				if first and z.runes & CHAIN:
					first = false
					arc(f, z.dmg, z.mask, z.el, 2)
		z.erupt -= DT
		if z.erupt <= 0.0:
			z.erupt += ERUPT_TIME
			_erupt(i, z)


## Overlapping zones of different elements keep blending where they meet.
func _erupt(i: int, z: Zone) -> void:
	var others := 0
	var above := -(1 << (i + 1))  # each pair is handled once, by its lower slot
	for c in z.cells:
		others |= zone_bits[c]
	others &= above
	while others:
		var bit := others & -others
		others ^= bit
		var o := zones[_bit_index[bit]]
		if o.el == z.el:
			continue
		var shared: Array[int] = []
		for c in z.cells:
			if zone_bits[c] & bit:
				shared.append(c)
		var c: int = shared[rng.randi() % shared.size()]
		var at := Vector2((c % GRID_W + 0.5) * 0.5 - 13.0, (c / GRID_W + 0.5) * 0.5 - 9.0)
		blend(at, z.el, o.el, z.dmg + o.dmg, z.mask | o.mask, 1)


func _impact(z: Zone) -> void:
	explode(z.pos, z.radius, z.dmg, z.mask, z.el)
	if z.runes & EXPLODE:
		explode(z.pos, z.radius * 1.6, z.dmg * 0.4, z.mask, z.el)
	if z.runes & LINGER:
		_linger(z.pos, z.el, z.dmg * 0.4, z.mask)
	if z.runes & CHAIN:
		var f := nearest_foe(z.pos, z.radius + 1.0)
		if f:
			arc(f, z.dmg * 0.5, z.mask, z.el, 3)
	# Embers start outside the crater, otherwise the foe that was hit swallows them all.
	var turn := rng.randf() * TAU
	for i in z.count:
		var dir := Vector2.from_angle(turn + TAU * i / z.count)
		add_shot(inside(z.pos + dir * z.radius * 0.7, 0.1), dir * (9.0 if z.runes & BOUNCE else 6.0), z.el, SHOT, 255, 0,
			2 if z.runes & BOUNCE else 0, 0, 0, z.mask, 1.5, z.dmg * 0.2, 0.3, 0)
	var here := zone_bits[cell(z.pos)]
	while here:
		var bit := here & -here
		here ^= bit
		var o := zones[_bit_index[bit]]
		if o.el != z.el:
			blend(z.pos, z.el, o.el, z.dmg * 0.4, z.mask | o.mask, 1)


# Shots ----------------------------------------------------------------------------------------

func _step_shots() -> void:
	var count := pos.size()
	var walls := layout.walls
	_dead.resize(count)
	_dead.fill(0)
	_next.resize(count)
	_cells.resize(count)
	_head.resize(GRID_W * GRID_H)
	_head.fill(-1)
	_ready_shots.clear()
	_bigs.clear()
	_voids.clear()
	for i in count:
		var a := age[i] + DT
		age[i] = a
		if a > life[i]:
			_finish(i, pos[i])
			continue
		var big := kind[i] != SHOT
		var p := pos[i] + vel[i] * DT
		if kind[i] == WISP:
			p = _orbit(i)
			if _dead[i]:
				continue
		elif walls[int((p.y + 9.0) * 2.0) * GRID_W + int((p.x + 13.0) * 2.0)]:
			p = _hit_wall(i, p)
			if _dead[i]:
				continue
		pos[i] = p
		var c := int((p.y + 9.0) * 2.0) * GRID_W + int((p.x + 13.0) * 2.0)
		_cells[i] = c
		if zone_bits[c] & ~seen[i]:
			_enter_zones(i, zone_bits[c] & ~seen[i])
			if _dead[i]:
				continue
		if big:
			_bigs.append(i)
			_step_big(i, a, p)
			continue
		if foe_bits[c] and _hit_foes(i, p, foe_bits[c]):
			continue
		if src[i] == Data.Skill.SOUL_BOLTS and (i + tick) % 6 == 0:
			var f := nearest_foe(p, 7.0)
			if f:
				vel[i] = Vector2.from_angle(rotate_toward(vel[i].angle(), (f.pos - p).angle(), 0.7)) * vel[i].length()
		elif src[i] == Data.Skill.SPORES:
			vel[i] = vel[i].rotated(sin(a * 4.0 + i) * 0.03)
		if a >= arm[i] and gen[i] < gen_limit[owners[i]]:
			_next[i] = _head[c]
			_head[c] = i
			_ready_shots.append(i)
	_blend_shots()
	if not _voids.is_empty() and tick % 2 == 0:
		_pull()
	for i in range(count - 1, -1, -1):
		if _dead[i]:
			remove_shot(i)
	_spawn_born()


## A shot has moved into a wall: it bounces, ends there or, if it is an orb, slides along.
func _hit_wall(i: int, p: Vector2) -> Vector2:
	var from := pos[i]
	var big := kind[i] != SHOT
	if not big and (bounces[i] <= 0 or layout.walls[cell(from)]):
		_finish(i, from)
		return from
	var x_free := layout.walls[cell(Vector2(p.x, from.y))] == 0
	var y_free := layout.walls[cell(Vector2(from.x, p.y))] == 0
	if bounces[i] > 0:
		bounces[i] -= 1
		var v := vel[i]
		if x_free == y_free:
			vel[i] = -v
		else:
			vel[i] = Vector2(v.x, -v.y) if x_free else Vector2(-v.x, v.y)
		return from
	if x_free:
		return Vector2(p.x, from.y)
	return Vector2(from.x, p.y) if y_free else from


func _spawn_born() -> void:
	for b in _born:
		var n: int = b[3]
		var full: bool = b[4] >= TAU - 0.01
		for k in n:
			if pos.size() >= MAX_PROJECTILES - CAST_RESERVE:
				break
			var t := float(k) / n if full else (0.0 if n == 1 else float(k) / (n - 1) - 0.5)
			var i := add_shot(b[0], Vector2.from_angle(b[1] + t * b[4]) * b[5], b[2], SHOT, 255, b[6], b[7], 0, 0, b[9],
				1.5, b[8], 0.3, 0)
			if b.size() > 10:
				seen[i] = b[10]  # born inside a zone it has already reacted with
	_born.clear()


## Ends a shot, with the effects of its runes.
func _finish(i: int, at: Vector2) -> void:
	_dead[i] = 1
	_shot_effects(i, at)


func _shot_effects(i: int, at: Vector2) -> void:
	if runes[i] & EXPLODE:
		var big := kind[i] == ORB
		explode(at, 2.0 if big else 1.2, dmg[i] * (3.0 if big else 0.6), owners[i], element[i])
	if runes[i] & LINGER:
		_linger(at, element[i], dmg[i], owners[i])


func _shot_damage(i: int) -> float:
	return dmg[i] * blend_power[owners[i]] if gen[i] > 0 else dmg[i]


## Returns true when the shot is used up.
func _hit_foes(i: int, p: Vector2, bits: int) -> bool:
	while bits:
		var bit := bits & -bits
		bits ^= bit
		var f: Foe = foes[_bit_index[bit]]
		var r := f.radius + rad[i]
		if f.hp <= 0.0 or f.id == last_hit[i] or p.distance_squared_to(f.pos) > r * r:
			continue
		if f.kind == Data.Foe.SHIELD and vel[i].dot(Vector2.from_angle(f.angle)) < -0.5 * vel[i].length():
			emit(Data.Ev.FOE_BLOCK, p)
			_dead[i] = 1
			return true
		hurt_foe(f, _shot_damage(i), owners[i], element[i])
		if chain[i] > 0:
			var other := nearest_foe(p, 5.0, f.id)
			if other:
				chain[i] -= 1
				last_hit[i] = f.id
				vel[i] = (other.pos - p).normalized() * vel[i].length()
				age[i] = minf(age[i], life[i] - 0.6)
				if runes[i] & EXPLODE:
					explode(p, 1.2, dmg[i] * 0.6, owners[i], element[i])
				return false
		_finish(i, p)
		return true
	return false


func _orbit(i: int) -> Vector2:
	var p: Player = players.get(last_hit[i])
	if p == null or p.downed:
		_dead[i] = 1
		return pos[i]
	var s: Dictionary = Data.SKILLS[Data.Skill.WISPS]
	var reach: float = s.radius * (1.0 + p.bonus(Data.Passive.WIDE))
	aux[i] += s.speed / s.radius * DT
	var to := inside(p.pos + Vector2.from_angle(aux[i]) * reach, 0.0)
	vel[i] = Vector2.from_angle(aux[i] + PI / 2) * float(s.speed)
	return to


## Orbs and wisps pass through foes and hit everything they touch at intervals.
func _step_big(i: int, a: float, p: Vector2) -> void:
	if src[i] == Data.Skill.VOID_ORB:
		_voids.append(i)
	if a < pulse[i]:
		return
	pulse[i] = a + ORB_PULSE
	var first: Foe = null
	var power := _shot_damage(i)
	for f in foes:
		var r := rad[i] + f.radius
		if f.hp > 0.0 and p.distance_squared_to(f.pos) < r * r:
			hurt_foe(f, power, owners[i], element[i])
			first = f
	if first:
		if chain[i] > 0:
			arc(first, power * 0.7, owners[i], element[i], 1)
		if kind[i] == WISP and runes[i] & EXPLODE:
			explode(p, 1.0, power * 0.5, owners[i], element[i])
	if src[i] == Data.Skill.GLACIAL_ORB:
		_born.append([p, a * 5.0, element[i], 3, TAU, 6.0, gen[i], 0, dmg[i] * 0.5, owners[i]])
	elif src[i] == Data.Skill.BALL_LIGHTNING:
		var f := nearest_foe(p, 3.0)
		if f:
			if beams.size() < MAX_BEAMS - 2:
				add_beam(p, f.pos, element[i], 0.12)
			hurt_foe(f, power, owners[i], element[i])


func _pull() -> void:
	for v in _voids:
		var at := pos[v]
		for i in _dead.size():
			if kind[i] == SHOT and at.distance_squared_to(pos[i]) < 9.0:
				vel[i] = vel[i].lerp((at - pos[i]).normalized() * maxf(vel[i].length(), 4.0), 0.12)
		for f in foes:
			if not f.boss and at.distance_squared_to(f.pos) < 9.0:
				f.pos = layout.slide(f.pos, f.pos.move_toward(at, 3.0 * DT), f.radius)


func _enter_zones(i: int, bits: int) -> void:
	seen[i] |= bits
	if age[i] < arm[i] and kind[i] != WISP:
		seen[i] &= ~bits  # react as soon as the shot is armed
		return
	while bits:
		var bit := bits & -bits
		bits ^= bit
		if gen[i] >= gen_limit[owners[i]]:
			return
		var z := zones[_bit_index[bit]]
		var other := z.el != element[i]
		var g := gen[i] + 1
		var mask := owners[i] | z.mask
		var speed := maxf(vel[i].length(), 5.0)
		var angle := vel[i].angle()
		if z.shape == Data.Shape.PRISM:
			var el := element[i]
			if other:
				var key := Data.blend_key(el, z.el)
				_count_blend(pos[i], key, mask)
				el = Data.BLENDS[key][1]
			# Half of the splinters carry the blended element.
			_born.append([pos[i], angle, element[i], (z.count + 1) / 2, z.spread, speed, g, bounces[i],
				dmg[i] * 0.75, mask, seen[i]])
			_born.append([pos[i], angle, el, z.count / 2, z.spread * 0.6, speed, g, bounces[i], dmg[i] * 0.75, mask, seen[i]])
			if kind[i] == SHOT:
				_dead[i] = 1
				return
			arm[i] = age[i] + 0.25
		elif other:
			var key := Data.blend_key(element[i], z.el)
			var el: int = Data.BLENDS[key][1]
			_count_blend(pos[i], key, mask)
			_born.append([pos[i], angle + (0.45 if rng.randf() < 0.5 else -0.45), el, 1 + blend_extra[mask], 0.4, speed, g,
				bounces[i], dmg[i] * (0.8 if kind[i] == SHOT else 1.5), mask, seen[i]])
			if kind[i] != WISP:  # wisps keep circling as they are
				element[i] = el
				gen[i] = g
				owners[i] = mask


func _blend_shots() -> void:
	for i in _ready_shots:
		if _dead[i]:
			continue
		var e := element[i]
		var p := pos[i]
		var c := _cells[i]
		var j := _next[i]
		var k := 0
		while true:
			while j >= 0:
				if element[j] != e and _dead[j] == 0 and p.distance_squared_to(pos[j]) < BLEND_DIST_SQ:
					_fuse(i, j)
					break
				j = _next[j]
			if k == 4 or _dead[i]:
				break
			j = _head[c + FORWARD[k]]
			k += 1
	for n in _bigs.size():
		var i := _bigs[n]
		if _dead[i] or age[i] < arm[i] or gen[i] >= gen_limit[owners[i]]:
			continue
		if not _big_meets_shots(i):
			for m in range(n + 1, _bigs.size()):
				var j := _bigs[m]
				var reach := rad[i] + rad[j]
				if element[j] != element[i] and age[j] >= arm[j] and gen[j] < gen_limit[owners[j]] \
						and pos[i].distance_squared_to(pos[j]) < reach * reach:
					_fuse(i, j)
					break


func _big_meets_shots(i: int) -> bool:
	var p := pos[i]
	var reach := rad[i] + 0.3
	for y in range(int((p.y - reach + 9.0) * 2.0), int((p.y + reach + 9.0) * 2.0) + 1):
		for x in range(int((p.x - reach + 13.0) * 2.0), int((p.x + reach + 13.0) * 2.0) + 1):
			var j := _head[clampi(y * GRID_W + x, 0, GRID_W * GRID_H - 1)]
			while j >= 0:
				if element[j] != element[i] and _dead[j] == 0 and p.distance_squared_to(pos[j]) < reach * reach:
					_fuse(i, j)
					return true
				j = _next[j]
	return false


## Small shots are used up; orbs and wisps stay and can blend again a moment later.
func _fuse(a: int, b: int) -> void:
	blend((pos[a] + pos[b]) * 0.5, element[a], element[b], (dmg[a] + dmg[b]) * 0.5, owners[a] | owners[b],
		maxi(gen[a], gen[b]) + 1)
	for i: int in [a, b]:
		if kind[i] == SHOT:
			_dead[i] = 1
		else:
			arm[i] = age[i] + 0.25
