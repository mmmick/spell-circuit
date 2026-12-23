extends "res://sim/foes.gd"
## Host-side simulation: players, picks and the flow of a run. The layers below hold the fighting.

const Cards := preload("res://sim/cards.gd")

const INPUT_TIMEOUT := 0.5
const DASH_TIME := 0.18
const DASH_SPEED := 19.0
const DASH_COOLDOWN := 2.5
const REVIVE_TIME := 2.5
const REVIVE_REACH := 1.3
const SELF_REVIVE_TIME := 3.0
const PICK_TIME := 30.0
## After one pick has run out of time, the player is taken to be away and stops holding up the others.
const AWAY_PICK_TIME := 3.0
const START_DELAY := 3.0
## Nobody waits longer than this for the others to choose; after it, picks take themselves.
const PICK_PHASE_TIME := 90.0
## Once the host is ready, the run starts after this long even if a guest is not.
const LOBBY_TIME := 30.0
const MAX_PARKED := 8

var builds_dirty := true
var picks_given := 0
var start_timer := 0.0
var phase_left := 0.0
var lobby_left := LOBBY_TIME
var parked := {}  # token -> Player that left during this run


func step() -> void:
	tick += 1
	_explosions = 0
	match phase:
		Data.Phase.LOBBY:
			_step_lobby()
		Data.Phase.PICK:
			_step_picks()
		Data.Phase.FIGHT:
			_step_spawns()
	for slot: int in players:
		_step_player(players[slot])
	if stress:
		fill_to_caps()
	_step_echoes()
	for i in range(beams.size() - 1, -1, -1):
		beams[i].life -= DT
		if beams[i].life <= 0.0:
			beams.remove_at(i)
	_mark_foes()
	_step_zones()
	_step_shots()
	_step_foes()
	_step_enemy_shots()
	if phase == Data.Phase.FIGHT:
		_check_fight()


# Players --------------------------------------------------------------------------------------

## A token identifies a returning player. Zero means none.
func add_player(slot: int, cls: int, token: int = 0) -> void:
	var p: Player = parked.get(token) if token != 0 else null
	parked.erase(token)
	if p:
		p.slot = slot
		p.picks += picks_given - p.given
		p.held = 0
		p.latch = 0
		if p.downed:
			# The fight has moved on. Coming back on the floor could even end it at once.
			p.downed = false
			p.revive = 0.0
			p.hp = p.max_hp * 0.25
			p.safe = 1.5
	else:
		p = Player.new()
		p.slot = slot
		p.token = token
		p.picks = picks_given
		p.pos = Vector2(slot * 1.5 - 2.25, 1.0)
		_set_class(p, clampi(cls, 0, Data.CLASSES.size() - 1))
	players[slot] = p
	refresh_tables()
	if phase == Data.Phase.PICK:
		p.rerolls = 1 + p.stacks(Data.Passive.LUCKY)
		_next_offer(p)
	builds_dirty = true


func remove_player(slot: int) -> void:
	if not players.has(slot):
		return
	var p: Player = players[slot]
	players.erase(slot)
	if p.token != 0 and phase in [Data.Phase.PICK, Data.Phase.FIGHT]:
		if parked.size() >= MAX_PARKED:
			parked.erase(parked.keys()[0])
		p.given = picks_given
		p.offer.clear()
		parked[p.token] = p
	refresh_tables()
	builds_dirty = true
	if phase == Data.Phase.LOBBY:
		_check_ready()


func set_input(slot: int, move: Vector2, aim: Vector2, cursor: Vector2, buttons: int) -> void:
	if not players.has(slot):
		return
	var p: Player = players[slot]
	if move.is_finite():
		p.move = move.limit_length(1.0)
	if aim.is_finite() and aim.length_squared() > 0.01:
		p.aim = aim.normalized()
	if cursor.is_finite():
		p.cursor = inside(cursor, 0.0)
	p.held = buttons & 31
	p.latch |= p.held
	p.idle = 0.0


func _set_class(p: Player, cls: int) -> void:
	p.cls = cls
	p.slots.clear()
	for i in Data.SLOTS:
		p.slots.append(Cards.empty_slot())
	Cards.apply({"kind": Data.Card.SKILL, "id": Data.CLASSES[cls].skill, "slot": -1}, p.slots, p.passives)
	p.passives.clear()
	p.max_hp = Data.CLASSES[cls].hp
	p.hp = p.max_hp


func _step_player(p: Player) -> void:
	p.idle += DT
	if p.idle > INPUT_TIMEOUT:
		p.move = Vector2.ZERO
		p.held = 0
	var buttons := p.held | p.latch
	p.latch = 0
	p.safe = maxf(p.safe - DT, 0.0)
	p.dash_cd = maxf(p.dash_cd - DT, 0.0)
	for i in Data.SLOTS:
		p.cd[i] = maxf(p.cd[i] - DT, 0.0)
	if p.downed:
		if phase == Data.Phase.FIGHT:
			_step_downed(p)
		return
	if p.cls == Data.Cls.DRUID:
		heal(p, 0.8 * DT)
	if buttons & 16 and p.dash_cd <= 0.0:
		p.dash_cd = DASH_COOLDOWN
		p.dash_time = DASH_TIME
		p.dash_dir = p.move.normalized() if p.move.length_squared() > 0.01 else p.aim
	if p.dash_time > 0.0:
		p.dash_time -= DT
		p.pos = inside(p.pos + p.dash_dir * DASH_SPEED * DT)
	else:
		p.pos = inside(p.pos + p.move * PLAYER_SPEED * (1.0 + p.bonus(Data.Passive.SWIFT)) * DT)
	if phase == Data.Phase.FIGHT:
		for i in Data.SLOTS:
			if buttons & (1 << i) and p.cd[i] <= 0.0 and p.slots[i].skill >= 0:
				cast(p, i)


func _step_downed(p: Player) -> void:
	p.down_time += DT
	if players.size() == 1:
		p.revive = minf(p.down_time / SELF_REVIVE_TIME, 1.0)
		if p.down_time >= SELF_REVIVE_TIME:
			p.self_revive = false
			_revive(p, 0.4)
		return
	var rate := 0.0
	for slot: int in players:
		var o: Player = players[slot]
		if not o.downed and o.pos.distance_to(p.pos) <= REVIVE_REACH:
			rate = maxf(rate, 1.0 + o.bonus(Data.Passive.MEDIC))
	p.revive = maxf(p.revive + (rate if rate > 0.0 else -0.5) * DT / REVIVE_TIME, 0.0)
	if p.revive >= 1.0:
		_revive(p, 0.4)


func _revive(p: Player, part: float) -> void:
	p.downed = false
	p.revive = 0.0
	p.hp = p.max_hp * part
	p.safe = 1.5
	emit(Data.Ev.REVIVE, p.pos, p.slot)


func _on_player_down(p: Player) -> void:
	# The free self-revive only exists while playing alone.
	if players.size() == 1 and p.self_revive:
		return
	_check_lost()


func _check_lost() -> void:
	if players.is_empty() or phase != Data.Phase.FIGHT:
		return
	for slot: int in players:
		if not players[slot].downed:
			return
	if players.size() == 1 and players.values()[0].self_revive:
		return
	phase = Data.Phase.LOST
	_queue.clear()
	emit(Data.Ev.LOST, Vector2.ZERO)


# Flow -----------------------------------------------------------------------------------------

func choose_class(slot: int, cls: int) -> bool:
	if phase != Data.Phase.LOBBY or not players.has(slot) or cls < 0 or cls >= Data.CLASSES.size():
		return false
	players[slot].ready = false
	_set_class(players[slot], cls)
	builds_dirty = true
	return true


func set_ready(slot: int, ready: bool) -> bool:
	if phase != Data.Phase.LOBBY or not players.has(slot):
		return false
	players[slot].ready = ready
	_check_ready()
	return true


func _step_lobby() -> void:
	if players.has(0) and players[0].ready:
		lobby_left -= DT
		if lobby_left <= 0.0:
			_enter_pick(2)
	else:
		lobby_left = LOBBY_TIME


func _check_ready() -> void:
	if players.is_empty():
		return
	for slot: int in players:
		if not players[slot].ready:
			return
	_enter_pick(2)


func _enter_pick(picks: int) -> void:
	phase = Data.Phase.PICK
	picks_given += picks
	start_timer = START_DELAY
	phase_left = PICK_PHASE_TIME
	lobby_left = LOBBY_TIME
	_echoes.clear()
	for slot: int in players:
		var p: Player = players[slot]
		p.picks += picks
		p.rerolls = 1 + p.stacks(Data.Passive.LUCKY)
		p.away = false
		_next_offer(p)


func _next_offer(p: Player) -> void:
	builds_dirty = true
	p.serial = (p.serial + 1) & 0xffff
	p.ready = p.picks <= 0
	if p.ready:
		p.offer.clear()
		return
	p.pick_time = AWAY_PICK_TIME if p.away else PICK_TIME
	p.offer = Cards.offer(p.slots, p.passives, p.cls, p.first_offer, rng, players.size() < 2)
	if p.offer.is_empty():
		p.picks = 0
		p.ready = true


func pick(slot: int, index: int, serial: int) -> bool:
	if phase != Data.Phase.PICK or not players.has(slot):
		return false
	var p: Player = players[slot]
	if p.picks <= 0 or serial != p.serial or index < 0 or index >= p.offer.size():
		return false
	p.away = false
	_take(p, index)
	return true


func _take(p: Player, index: int) -> void:
	var card := p.offer[index]
	Cards.apply(card, p.slots, p.passives)
	if card.kind == Data.Card.PASSIVE and card.id == Data.Passive.VITALITY:
		var gain: float = Data.PASSIVES[Data.Passive.VITALITY].value
		p.max_hp += gain
		heal(p, gain)
	refresh_tables()
	p.picks -= 1
	p.first_offer = false
	emit(Data.Ev.PICKED, p.pos, p.slot)
	_next_offer(p)


func reroll(slot: int, serial: int) -> bool:
	if phase != Data.Phase.PICK or not players.has(slot):
		return false
	var p: Player = players[slot]
	if p.picks <= 0 or p.rerolls <= 0 or serial != p.serial:
		return false
	p.rerolls -= 1
	p.away = false
	var left := p.pick_time
	_next_offer(p)
	p.pick_time = left  # a reroll buys no time
	return true


func _step_picks() -> void:
	var waiting := false
	phase_left -= DT
	for slot: int in players:
		var p: Player = players[slot]
		if p.picks <= 0:
			continue
		waiting = true
		p.pick_time = minf(p.pick_time, maxf(phase_left, 1.0)) - DT
		if p.pick_time <= 0.0:
			p.away = true
			_take(p, 0)
	if waiting:
		start_timer = START_DELAY
		return
	start_timer -= DT
	if start_timer <= 0.0:
		phase = Data.Phase.FIGHT
		wave += 1
		emit(Data.Ev.WAVE, Vector2.ZERO, wave)
		start_wave()


## Seconds shown to one player: the own pick, else the slowest other, else the start of the fight.
## In the lobby: seconds until the start once the host is ready, else 0.
func pick_timer(slot: int) -> float:
	if phase == Data.Phase.LOBBY and players.has(0) and players[0].ready:
		return maxf(lobby_left, 0.0)
	if phase != Data.Phase.PICK:
		return 0.0
	if players.has(slot) and players[slot].picks > 0:
		return maxf(players[slot].pick_time, 0.0)
	var worst := 0.0
	for s: int in players:
		if players[s].picks > 0:
			worst = maxf(worst, players[s].pick_time)
	return worst if worst > 0.0 else maxf(start_timer, 0.0)


func foes_left() -> int:
	return _queue.size() + foes.size()


func boss_hp() -> float:
	for f in foes:
		if f.boss:
			return clampf(f.hp / f.max_hp, 0.0, 1.0)
	return -1.0


func _check_fight() -> void:
	if stress:
		return
	_check_lost()  # also covers the last standing player leaving
	if phase != Data.Phase.FIGHT:
		return
	if Data.BOSS_WAVES.has(wave) and boss_hp() < 0.0:
		# The rest of the wave falls with its boss.
		_queue.clear()
		for f in foes:
			emit(Data.Ev.FOE_DIE, f.pos, f.kind)
		foes.clear()
	if foes_left() > 0:
		return
	clear_enemy_shots()
	for slot: int in players:
		var p: Player = players[slot]
		if p.downed:
			_revive(p, 0.25)
		else:
			heal(p, p.max_hp * 0.25)
	if wave >= Data.LAST_WAVE:
		phase = Data.Phase.WON
		emit(Data.Ev.WON, Vector2.ZERO)
		return
	emit(Data.Ev.CLEAR, Vector2.ZERO, wave)
	_enter_pick(3 if Data.BOSS_WAVES.has(wave) else 2)


func restart() -> bool:
	if phase != Data.Phase.WON and phase != Data.Phase.LOST:
		return false
	clear_world()
	stress = false
	lobby_left = LOBBY_TIME
	phase = Data.Phase.LOBBY
	wave = 0
	blends = 0
	kills = 0
	last_blend = 0
	picks_given = 0
	parked.clear()
	_queue.clear()
	_echoes.clear()
	_born.clear()
	for slot: int in players.keys():
		var old: Player = players[slot]
		var p := Player.new()
		p.slot = slot
		p.token = old.token
		p.pos = old.pos
		p.serial = old.serial
		_set_class(p, old.cls)
		players[slot] = p
	refresh_tables()
	builds_dirty = true
	return true


## Load test: keeps every cap full.
func fill_to_caps() -> void:
	var at := func() -> Vector2:
		return Vector2(rng.randf_range(-11, 11), rng.randf_range(-7, 7))
	while foes.size() < MAX_FOES:
		spawn_foe(foes.size() % 5, at.call(), 20.0)
	while zones.has(null):
		var wall := rng.randf() < 0.3
		add_zone(Data.Shape.WALL if wall else Data.Shape.ZONE, rng.randi() % 6, at.call(), rng.randf() * TAU, 2.4, 4.0, 1.0,
			1 << rng.randi() % 4, 0, 255)
	while epos.size() < MAX_ENEMY_SHOTS:
		add_enemy_shot(at.call(), Vector2.from_angle(rng.randf() * TAU) * 4.0, 0.0)
	while beams.size() < MAX_BEAMS:
		add_beam(at.call(), at.call(), rng.randi() % 6, 0.25)
	while pos.size() < MAX_PROJECTILES:
		add_shot(at.call(), Vector2.from_angle(rng.randf() * TAU) * 6.0, rng.randi() % 6, SHOT, 255, rng.randi() % 3, 3, 0, 0,
			1 << rng.randi() % 4, 2.0, 1.0, 0.3, 0)
