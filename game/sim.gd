extends "res://sim/foes.gd"
## Host-side simulation: players, picks and the flow of a run. The layers below hold the fighting.

const Cards := preload("res://sim/cards.gd")
const Dungeon := preload("res://sim/dungeon.gd")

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
const EXIT_REACH := 1.4
const THING_REACH := 1.3
## The party leaves when everybody stands in the same doorway, or this long after the first one does.
const EXIT_TIME := 6.0
const STAIRS_TOGETHER := 2.0  # there is no way back up
const EXIT_TOGETHER := 0.7
const STAIRS := 4  # the way out after the four doors

var builds_dirty := true
var picks_given := 0
var start_timer := 0.0
var phase_left := 0.0
var lobby_left := LOBBY_TIME
var rooms: Array[Dungeon.Room] = []
var here := 0
var room_serial := 0  # changes with every room, so guests never mix two of them up
var map_dirty := true
var exit_vote := -1
var exit_left := 0.0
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
	if not rooms.is_empty():
		_place(p)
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
	if p.cls == Data.Cls.DRUID and (mode == Data.Mode.ARENA or foes_left() > 0):
		heal(p, 0.8 * DT)
	if buttons & 16 and p.dash_cd <= 0.0:
		p.dash_cd = DASH_COOLDOWN
		p.dash_time = DASH_TIME
		p.dash_dir = p.move.normalized() if p.move.length_squared() > 0.01 else p.aim
	if p.dash_time > 0.0:
		p.dash_time -= DT
		p.pos = layout.slide(p.pos, p.pos + p.dash_dir * DASH_SPEED * DT, PLAYER_MARGIN)
	else:
		p.pos = layout.slide(p.pos, p.pos + p.move * PLAYER_SPEED * (1.0 + p.bonus(Data.Passive.SWIFT)) * DT, PLAYER_MARGIN)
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


## Only the host decides what is played.
func set_mode(slot: int, mode_: int) -> bool:
	if phase != Data.Phase.LOBBY or slot != 0 or mode_ < 0 or mode_ >= Data.Mode.size():
		return false
	if mode != mode_:
		mode = mode_ as Data.Mode
		room_serial = (room_serial + 1) & 255  # the view builds another hall
		map_dirty = true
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
	start_timer = _start_delay()
	exit_vote = -1
	phase_left = PICK_PHASE_TIME
	lobby_left = LOBBY_TIME
	_echoes.clear()
	for slot: int in players:
		var p: Player = players[slot]
		p.picks += picks
		p.rerolls = 1 + p.stacks(Data.Passive.LUCKY)
		p.away = false
		_next_offer(p)


## Only a fight needs a moment to get ready for; between dungeon rooms nothing waits.
func _start_delay() -> float:
	return START_DELAY if rooms.is_empty() else 0.5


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
		start_timer = _start_delay()
		return
	start_timer -= DT
	if start_timer <= 0.0:
		phase = Data.Phase.FIGHT
		for slot: int in players:
			players[slot].may_leave = false  # they may have walked into an exit behind the cards
		if mode == Data.Mode.ARENA:
			wave += 1
			emit(Data.Ev.WAVE, Vector2.ZERO, wave)
			start_wave()
		elif rooms.is_empty():
			_enter_floor(1)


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
	if mode == Data.Mode.DUNGEON:
		_check_room()
		return
	if Data.BOSS_WAVES.has(wave) and boss_hp() < 0.0:
		_scatter()
	if foes_left() > 0:
		return
	clear_enemy_shots()
	_recover(0.25)
	if wave >= Data.LAST_WAVE:
		phase = Data.Phase.WON
		emit(Data.Ev.WON, Vector2.ZERO)
		return
	emit(Data.Ev.CLEAR, Vector2.ZERO, wave)
	_enter_pick(3 if Data.BOSS_WAVES.has(wave) else 2)


## The rest of the foes fall with their boss.
func _scatter() -> void:
	_queue.clear()
	for f in foes:
		emit(Data.Ev.FOE_DIE, f.pos, f.kind)
	foes.clear()


func _recover(part: float) -> void:
	for slot: int in players:
		var p: Player = players[slot]
		if p.downed:
			_revive(p, 0.25)
		else:
			heal(p, p.max_hp * part)


# Dungeon --------------------------------------------------------------------------------------

func _enter_floor(number: int) -> void:
	wave = number
	rooms = Dungeon.generate(rng, Data.FLOORS[number - 1].rooms)
	_enter_room(0, -1)


## from: side of the new room where the party comes in, -1 for its middle.
func _enter_room(index: int, from: int) -> void:
	here = index
	var r := rooms[index]
	r.visited = true
	clear_world()
	_queue.clear()
	_born.clear()
	_echoes.clear()
	layout.setup(r.half, r.tiles)
	room_serial = (room_serial + 1) & 255
	map_dirty = true
	exit_vote = -1
	entry = Vector2(0, 1.8) if from < 0 else Dungeon.entry_spot(r.half, from)
	for slot: int in players:
		_place(players[slot])
	for w in r.wells:
		add_zone(Data.Shape.ZONE, w[0], w[1], 0.0, Data.WELL_RADIUS, 1e6, Data.WELL_DAMAGE, 0, 0, 255)
	if not r.cleared:
		room_threat = Data.FLOORS[wave - 1].threat + Data.THREAT_DEPTH * maxi(r.depth - 1, 0) \
			+ (Data.THREAT_COOP if players.size() > 1 else 0.0)
		start_room(r.kind, wave - 1, (r.half.x * r.half.y) / (HALF_X * HALF_Z))


func _place(p: Player) -> void:
	p.pos = layout.free_spot(entry + Vector2(p.slot % 2 - 0.5, p.slot / 2 - 0.5) * 1.1, PLAYER_MARGIN)
	p.dash_time = 0.0
	p.safe = maxf(p.safe, 1.0)


func _check_room() -> void:
	var r := rooms[here]
	if r.cleared:
		_step_thing(r)
		if phase == Data.Phase.FIGHT:
			_step_exits(r)
		return
	if r.kind == Data.Room.BOSS and boss_hp() < 0.0:
		_scatter()
	if foes_left() > 0:
		return
	r.cleared = true
	map_dirty = true
	clear_enemy_shots()
	_recover(0.3 if r.kind == Data.Room.BOSS else Data.ROOM_HEAL)
	if r.kind == Data.Room.BOSS and wave >= Data.FLOORS.size():
		phase = Data.Phase.WON
		emit(Data.Ev.WON, Vector2.ZERO)
		return
	emit(Data.Ev.CLEAR, Vector2.ZERO, wave)
	_enter_pick({Data.Room.BOSS: 3, Data.Room.ELITE: 2}.get(r.kind, 1))


## Chest and font work once, for the whole party, when anybody touches them.
func _step_thing(r: Dungeon.Room) -> void:
	if r.used or not r.thing in [Data.Thing.CHEST, Data.Thing.FONT]:
		return
	for slot: int in players:
		if players[slot].pos.length() < THING_REACH and not players[slot].downed:
			r.used = true
			map_dirty = true
			if r.thing == Data.Thing.CHEST:
				_enter_pick(2)
			else:
				_recover(1.0)
				emit(Data.Ev.REVIVE, Vector2.ZERO, slot)
			return


## The exit a player stands in, or -1.
func _exit_at(r: Dungeon.Room, at: Vector2) -> int:
	for d in 4:
		if r.links & (1 << d) and at.distance_to(Dungeon.door_spot(r.half, d)) < EXIT_REACH:
			return d
	return STAIRS if r.thing == Data.Thing.STAIRS and at.length() < THING_REACH else -1


func _step_exits(r: Dungeon.Room) -> void:
	var votes := {}
	var up := 0
	for slot: int in players:
		if players[slot].downed:
			continue
		up += 1
		var e := _exit_at(r, players[slot].pos)
		if e < 0:
			players[slot].may_leave = true
		elif players[slot].may_leave:
			votes[e] = votes.get(e, 0) + 1
	var best := exit_vote if votes.has(exit_vote) else -1
	for e: int in votes:
		if best < 0 or votes[e] > votes[best]:
			best = e
	if best != exit_vote:
		exit_vote = best
		exit_left = EXIT_TIME
	if best < 0:
		return
	if votes[best] == up:
		exit_left = minf(exit_left, STAIRS_TOGETHER if best == STAIRS else EXIT_TOGETHER)
	exit_left -= DT
	if exit_left > 0.0:
		return
	if best == STAIRS:
		_enter_floor(wave + 1)
		return
	for i in rooms.size():
		if rooms[i].at == r.at + Dungeon.DIRS[best]:
			_enter_room(i, (best + 2) % 4)
			return


func restart() -> bool:
	if phase != Data.Phase.WON and phase != Data.Phase.LOST:
		return false
	clear_world()
	rooms.clear()
	here = 0
	exit_vote = -1
	layout = Layout.new()
	entry = Vector2(0, 1)
	room_threat = 1.0
	room_serial = (room_serial + 1) & 255
	map_dirty = true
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
		return Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (layout.half - Vector2.ONE)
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
