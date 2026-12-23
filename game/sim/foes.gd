extends "res://sim/spells.gd"
## Enemies, their attacks, and damage to players. Every attack has a windup that shows where it will land.

enum { MOVE, WINDUP, ACT, REST }
enum { SLAM, CHARGE, FAN, TOLL, SPIRAL }

const FOE_SHOT_LIFE := 6.0
const FOE_SHOT_RADIUS := 0.2
const HIT_SAFE_TIME := 0.45
const CHARGE_SPEED := 11.0
const CHARGE_LENGTH := 12.0
const FAN_STEP := 0.24

var _queue: Array[int] = []  # foes still to come in this wave
var _spawn_time := 0.0
var _spawn_gap := 1.0
var _pack := 1


func _on_player_down(_p: Player) -> void:
	pass  # overridden by the next layer


func hurt_player(p: Player, amount: float) -> void:
	if stress or phase != Data.Phase.FIGHT or p.downed or p.safe > 0.0 or p.dash_time > 0.0:
		return
	p.hp -= amount * (1.0 - p.bonus(Data.Passive.WARD))
	p.safe = HIT_SAFE_TIME
	emit(Data.Ev.HURT, p.pos, p.slot)
	if p.hp <= 0.0:
		p.hp = 0.0
		p.downed = true
		p.down_time = 0.0
		p.revive = 0.0
		emit(Data.Ev.DOWN, p.pos, p.slot)
		_on_player_down(p)


func start_wave() -> void:
	_queue.clear()
	var boss: int = Data.BOSS_WAVES.get(wave, -1)
	var crowd := 1.0 + Data.FOE_COUNT_PLAYER * maxi(players.size() - 1, 0)
	var n := roundi((Data.FOE_COUNT_BASE + Data.FOE_COUNT_WAVE * wave) * crowd * (0.5 if boss >= 0 else 1.0))
	var total := 0.0
	for k: int in Data.FOE_MIX:
		if wave >= Data.FOE_MIX[k][0]:
			total += Data.FOE_MIX[k][1]
	for i in n:
		var roll := rng.randf() * total
		var pick := Data.Foe.RUSHER
		for k: int in Data.FOE_MIX:
			if wave >= Data.FOE_MIX[k][0]:
				roll -= Data.FOE_MIX[k][1]
				if roll <= 0.0:
					pick = k
					break
		_queue.append(pick)
	_pack = maxi(1, roundi(n / 10.0))
	_spawn_gap = Data.SPAWN_TIME / ceilf(float(n) / _pack)
	_spawn_time = 0.0
	if boss >= 0:
		_spawn_time = 6.0
		spawn_foe(boss, Vector2(0, -HALF_Z + 2.0))
		emit(Data.Ev.BOSS, Vector2(0, -HALF_Z + 2.0), boss)


func _step_spawns() -> void:
	if _queue.is_empty():
		return
	_spawn_time -= DT
	if _spawn_time > 0.0 and not foes.is_empty():
		return
	_spawn_time = _spawn_gap
	var at := _edge_point()
	for i in _pack:
		# Room is kept for the young of splitters.
		if _queue.is_empty() or foes.size() >= MAX_FOES - 6:
			return
		spawn_foe(_queue.pop_back(), at + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)))


func _edge_point() -> Vector2:
	var best := Vector2.ZERO
	var best_d := -1.0
	for i in 4:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var at := Vector2(side * (HALF_X - 0.7), rng.randf_range(-HALF_Z + 1, HALF_Z - 1))
		if rng.randf() < 0.5:
			at = Vector2(rng.randf_range(-HALF_X + 1, HALF_X - 1), side * (HALF_Z - 0.7))
		var p := nearest_player(at)
		var d := at.distance_to(p.pos) if p else 99.0
		if d > 5.0:
			return at
		if d > best_d:
			best_d = d
			best = at
	return best


func _on_foe_killed(f: Foe) -> void:
	if f.kind == Data.Foe.SPLITTER:
		for i in 3:
			spawn_foe(Data.Foe.RUSHER, f.pos + Vector2.from_angle(TAU * i / 3) * 0.6, 0.6)


func _mark_foes() -> void:
	foe_bits.fill(0)
	for i in foes.size():
		var f := foes[i]
		var r := f.radius + 0.45
		var bit := 1 << i
		var x0 := maxi(int((f.pos.x - r + 13.0) * 2.0), 0)
		var x1 := mini(int((f.pos.x + r + 13.0) * 2.0), GRID_W - 1) + 1
		for y in range(maxi(int((f.pos.y - r + 9.0) * 2.0), 0), mini(int((f.pos.y + r + 9.0) * 2.0), GRID_H - 1) + 1):
			for c in range(y * GRID_W + x0, y * GRID_W + x1):
				foe_bits[c] |= bit


func _step_foes() -> void:
	for f in foes:
		if f.hp <= 0.0:
			continue
		var here := zone_bits[cell(f.pos)]
		f.cursed = here & shadow_bits != 0
		var pace := 1.0
		if here & frost_bits:
			pace = 0.5
		elif here & bramble_bits:
			pace = 0.6
		if f.boss:
			pace = 0.5 + pace * 0.5
		if f.burn_time > 0.0:
			f.burn_time -= DT
			hurt_foe(f, f.burn * DT, f.burn_mask, -1)
			if f.burn_time <= 0.0:
				f.burn = 0.0
			if f.hp <= 0.0:
				continue
		var target := nearest_player(f.pos)
		if target == null:
			f.state = MOVE
			continue
		if f.boss:
			_step_boss(f, target, pace)
		else:
			_step_minion(f, target, pace)
	for i in range(foes.size() - 1, -1, -1):
		if foes[i].hp <= 0.0:
			foes.remove_at(i)


func _face(f: Foe, at: Vector2, rate: float) -> void:
	f.angle = rotate_toward(f.angle, (at - f.pos).angle(), rate * DT)


func _walk(f: Foe, step: Vector2) -> void:
	# Push apart, using the cells this foe already shares with others.
	var near := foe_bits[cell(f.pos)]
	while near:
		var bit := near & -near
		near ^= bit
		var o: Foe = foes[_bit_index[bit]] if _bit_index[bit] < foes.size() else f
		if o != f:
			var gap := f.pos - o.pos
			var want := f.radius + o.radius
			var d := gap.length()
			if d < want and d > 0.001:
				step += gap / d * minf((want - d) * 0.3, 0.08)
	var to := inside(f.pos + step, f.radius)
	if bramble_bits and not f.boss and zone_bits[cell(f.pos)] & bramble_bits == 0 and zone_bits[cell(to)] & bramble_bits:
		# Slide along the thorns.
		var x_only := Vector2(to.x, f.pos.y)
		var y_only := Vector2(f.pos.x, to.y)
		if zone_bits[cell(x_only)] & bramble_bits == 0:
			to = x_only
		elif zone_bits[cell(y_only)] & bramble_bits == 0:
			to = y_only
		else:
			to = f.pos
	f.pos = to


func _step_minion(f: Foe, target: Player, pace: float) -> void:
	var d := f.pos.distance_to(target.pos)
	var dir := (target.pos - f.pos) / maxf(d, 0.001)
	var data: Dictionary = Data.FOES[f.kind]
	f.cooldown -= DT
	if f.state == WINDUP:
		if f.kind == Data.Foe.SHOOTER:
			_face(f, target.pos, 6.0)
		f.time -= DT * (0.7 + 0.3 * pace)
		if f.time <= 0.0:
			f.state = MOVE
			_minion_attack(f)
		return
	_face(f, target.pos, 2.2 if f.kind == Data.Foe.SHIELD else 8.0)
	var speed := f.speed * pace
	var ready := f.cooldown <= 0.0
	if f.kind == Data.Foe.SHOOTER:
		if ready and d < data.reach:
			_wind(f, data.windup)
			return
		if d < 4.0:
			dir = -dir
		elif d < 6.5:
			dir = dir.orthogonal() * (1.0 if f.id % 2 else -1.0) * 0.6
	elif ready and d < float(data.reach) * (0.7 if f.kind == Data.Foe.BOMBER else 0.9) + PLAYER_RADIUS:
		_wind(f, data.windup)
		return
	elif d < 0.8:
		dir = Vector2.ZERO
	_walk(f, dir * speed * DT)


func _wind(f: Foe, time: float) -> void:
	f.state = WINDUP
	f.time = time
	f.wind = time
	var reach: float = Data.FOES[f.kind].reach
	f.tell = TELL_CIRCLE
	f.tell_size = reach
	if f.boss:
		match f.attack:
			CHARGE:
				f.tell = TELL_LINE
				f.tell_size = _charge_length(f)
			FAN:
				f.tell = TELL_FAN
				f.tell_size = (_fan_count(f) - 1) * FAN_STEP
			TOLL, SPIRAL:
				f.tell = TELL_FAN
				f.tell_size = TAU
	elif f.kind == Data.Foe.SHOOTER:
		f.tell = TELL_FAN
		f.tell_size = 0.0  # one straight shot
	elif f.kind != Data.Foe.BOMBER:
		f.tell_size = reach + PLAYER_RADIUS


func _fan_count(f: Foe) -> int:
	return 5 if f.kind == Data.Foe.WARDEN else 7


## A charge ends at the wall. Neither position nor angle changes between the warning and the charge.
func _charge_length(f: Foe) -> float:
	var dir := Vector2.from_angle(f.angle)
	var length := CHARGE_LENGTH
	if absf(dir.x) > 0.0001:
		length = minf(length, (signf(dir.x) * (HALF_X - f.radius) - f.pos.x) / dir.x)
	if absf(dir.y) > 0.0001:
		length = minf(length, (signf(dir.y) * (HALF_Z - f.radius) - f.pos.y) / dir.y)
	return maxf(length, 0.0)


func _minion_attack(f: Foe) -> void:
	match f.kind:
		Data.Foe.SHOOTER:
			f.cooldown = 2.4
			add_enemy_shot(f.pos + Vector2.from_angle(f.angle) * 0.5, Vector2.from_angle(f.angle) * 5.5, f.dmg)
		Data.Foe.BOMBER:
			_blast(f.pos, f.tell_size, f.dmg)
			f.hp = 0.0
		_:
			f.cooldown = 1.2
			for slot: int in players:
				var p: Player = players[slot]
				if p.pos.distance_to(f.pos) < f.tell_size:
					hurt_player(p, f.dmg)


func _blast(at: Vector2, radius: float, damage: float) -> void:
	# Not cosmetic: players must see what hit them.
	events.append([Data.Ev.EXPLODE, at, 6, roundi(radius * 10.0)])
	for slot: int in players:
		var p: Player = players[slot]
		if p.pos.distance_to(at) < radius:
			hurt_player(p, damage)


func _ring(at: Vector2, count: int, speed: float, damage: float, offset: float, gap: int) -> void:
	for i in range(gap, count):
		add_enemy_shot(at, Vector2.from_angle(offset + TAU * i / count) * speed, damage)


func _step_boss(f: Foe, target: Player, pace: float) -> void:
	var data: Dictionary = Data.FOES[f.kind]
	var angry := f.hp < f.max_hp * 0.5
	var d := f.pos.distance_to(target.pos)
	f.time -= DT
	match f.state:
		MOVE:
			_face(f, target.pos, 4.0)
			if d > 2.0:
				_walk(f, (target.pos - f.pos) / d * f.speed * pace * DT)
			if angry and not f.called:
				f.called = true
				for i in 4 + players.size() * 2:
					_queue.append(Data.Foe.RUSHER)
			f.cooldown -= DT * (1.4 if angry else 1.0)
			if f.cooldown <= 0.0:
				_choose_attack(f, d, data)
		WINDUP:
			if f.attack == FAN:
				_face(f, target.pos, 3.0)
			if f.time <= 0.0:
				_boss_strike(f)
		ACT:
			_boss_act(f)
		REST:
			if f.time <= 0.0:
				f.state = MOVE
				f.cooldown = 1.3


func _choose_attack(f: Foe, d: float, data: Dictionary) -> void:
	var options: Array[int] = [TOLL, SPIRAL, FAN, SLAM]
	if f.kind == Data.Foe.WARDEN:
		options = [CHARGE, FAN, SLAM]
	if d > data.reach:
		options.erase(SLAM)
	elif rng.randf() < 0.5:
		options = [SLAM]
	if options.size() > 1:
		options.erase(f.attack)  # never the same attack twice in a row
	f.attack = options[rng.randi() % options.size()]
	_wind(f, data.windup)


func _boss_strike(f: Foe) -> void:
	f.state = ACT
	f.shots_left = 0
	f.time = 0.0
	f.turn = rng.randf() * TAU
	match f.attack:
		SLAM:
			_blast(f.pos, f.tell_size, f.dmg * 1.3)
			_ring(f.pos, 14, 4.0, f.dmg * 0.6, f.turn, 0)
			_rest(f, 0.9)
		FAN:
			f.shots_left = 3
		TOLL:
			f.shots_left = 3
		SPIRAL:
			f.shots_left = 22


func _rest(f: Foe, time: float) -> void:
	f.state = REST
	f.time = time


func _boss_act(f: Foe) -> void:
	if f.attack == CHARGE:
		var stride := minf(CHARGE_SPEED * DT, f.tell_size)
		f.tell_size -= stride
		f.pos = inside(f.pos + Vector2.from_angle(f.angle) * stride, f.radius)
		for slot: int in players:
			var p: Player = players[slot]
			if p.pos.distance_to(f.pos) < f.radius:
				hurt_player(p, f.dmg)
		if f.tell_size <= 0.0:
			_ring(f.pos, 10, 4.5, f.dmg * 0.6, f.turn, 0)
			_rest(f, 1.2)
		return
	if f.time > 0.0:
		return
	f.shots_left -= 1
	match f.attack:
		FAN:
			f.time = 0.4
			var n := _fan_count(f)
			for i in n:
				add_enemy_shot(f.pos, Vector2.from_angle(f.angle + (i - (n - 1) * 0.5) * FAN_STEP) * 6.0, f.dmg * 0.6)
		TOLL:
			f.time = 0.6
			f.turn += 1.9
			_ring(f.pos, 20, 4.2, f.dmg * 0.6, f.turn, 4)
		SPIRAL:
			f.time = 0.12
			f.turn += 0.27
			for i in 3:
				add_enemy_shot(f.pos, Vector2.from_angle(f.turn + TAU * i / 3) * 4.4, f.dmg * 0.6)
	if f.shots_left <= 0:
		_rest(f, 0.8)


func _step_enemy_shots() -> void:
	var reach := (PLAYER_RADIUS + FOE_SHOT_RADIUS) * (PLAYER_RADIUS + FOE_SHOT_RADIUS)
	for i in range(epos.size() - 1, -1, -1):
		var p := epos[i] + evel[i] * DT
		epos[i] = p
		eage[i] += DT
		var gone := eage[i] > FOE_SHOT_LIFE or absf(p.x) > HALF_X or absf(p.y) > HALF_Z
		if not gone:
			for slot: int in players:
				var q: Player = players[slot]
				if not q.downed and q.dash_time <= 0.0 and p.distance_squared_to(q.pos) < reach:
					hurt_player(q, edmg[i])
					gone = true
					break
		if gone:
			var last := epos.size() - 1
			epos[i] = epos[last]
			evel[i] = evel[last]
			eage[i] = eage[last]
			edmg[i] = edmg[last]
			epos.resize(last)
			evel.resize(last)
			eage.resize(last)
			edmg.resize(last)
