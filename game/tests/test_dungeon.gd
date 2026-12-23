extends "res://tests/check.gd"
## Floors, walls and the way through a dungeon run.

const Dungeon := preload("res://sim/dungeon.gd")
const Layout := preload("res://sim/layout.gd")


func run() -> void:
	_floors()
	_walls()
	_foes_find_the_way()
	_corner()
	_champions()
	_no_accidents()
	_boss_distance()
	_modes()
	_flow()
	_leaving()
	_map()


func _floors() -> void:
	var rng := RandomNumberGenerator.new()
	var bad := ""
	var shapes := {}
	var kinds_seen := {}
	for seed_ in 400:
		rng.seed = seed_ + 1
		var rooms := Dungeon.generate(rng, 8 + seed_ % 4)
		var kinds := PackedByteArray()
		var spots := {}
		for i in rooms.size():
			var r := rooms[i]
			kinds.append(r.kind)
			if spots.has(r.at) or maxi(absi(r.at.x), absi(r.at.y)) > 7:
				bad = "place %s" % r.at
			spots[r.at] = r
			var l := Layout.new()
			l.setup(r.half, r.tiles)
			if not l.open:
				shapes[r.tiles] = true
			if not Dungeon._wide_enough(r):
				bad = "narrow gap in seed %d room %d" % [seed_, i]
			l.flood(PackedVector2Array([Vector2.ZERO]))
			for d in 4:
				if r.links & (1 << d):
					for at: Vector2 in [Dungeon.door_spot(r.half, d), Dungeon.entry_spot(r.half, d)]:
						if not l.box_free(at, 0.5) or l.steps_at(at) == Layout.FAR:
							bad = "door %d blocked in seed %d room %d" % [d, seed_, i]
			for w in r.wells:
				if not l.box_free(w[1], 0.5) or w[0] > 5:
					bad = "well in a wall"
		for r in rooms:
			for d in 4:
				if r.links & (1 << d) and (not spots.has(r.at + Dungeon.DIRS[d]) or spots[r.at + Dungeon.DIRS[d]].links & (1 << (d + 2) % 4) == 0):
					bad = "one-way door"
		for kind: int in [Data.Room.START, Data.Room.TREASURE, Data.Room.SHRINE, Data.Room.BOSS, Data.Room.ELITE]:
			if kinds.count(kind) != 1:
				bad = "%d rooms of kind %d" % [kinds.count(kind), kind]
		for k in kinds:
			kinds_seen[k] = true
	check(bad == "", "400 floors are sound: " + bad)
	check(shapes.size() > 500, "rooms differ (%d shapes)" % shapes.size())
	check(kinds_seen.size() == Data.Room.size(), "every kind of room appears")


## A block of wall at x 2..4, y -1..1 and a pit at x -4..-2, y -1..1.
func _blocks() -> Layout:
	var tiles := PackedByteArray()
	tiles.resize(Layout.W * Layout.H)
	for y in [7, 8]:
		for x in [14, 15]:
			tiles[y * Layout.W + x] = Layout.WALL
		for x in [8, 9]:
			tiles[y * Layout.W + x] = Layout.PIT
	var l := Layout.new()
	l.setup(Vector2(10, 7), tiles)
	return l


func _walls() -> void:
	var l := _blocks()
	check(l.slide(Vector2(0, 0), Vector2(3, 0), 0.5).distance_to(Vector2(1.5, 0)) < 0.01, "wall stops a body")
	check(l.slide(Vector2(0, 0), Vector2(-3, 0), 0.5).distance_to(Vector2(-1.5, 0)) < 0.01, "pit stops a body")
	check(l.slide(Vector2(1.4, 0.8), Vector2(2.2, 1.9), 0.5).y > 1.6, "bodies slide along a wall")
	check(l.slide(Vector2(9, 0), Vector2(12, 0), 0.5).distance_to(Vector2(9.5, 0)) < 0.01, "smaller rooms end sooner")
	check(absf(l.ray(Vector2.ZERO, Vector2.RIGHT, 50.0) - 2.0) < 0.001 and l.hit_x, "ray meets the wall")
	check(absf(l.ray(Vector2.ZERO, Vector2.LEFT, 50.0) - 10.0) < 0.001, "ray flies over the pit")
	check(absf(l.ray(Vector2.ZERO, Vector2.LEFT, 50.0, true) - 2.0) < 0.001, "unless it asks for pits")
	check(not l.sees(Vector2.ZERO, Vector2(6, 0)) and l.sees(Vector2.ZERO, Vector2(-6, 0)) and not l.walks(Vector2.ZERO, Vector2(-6, 0), 0.4), "sight and way")
	check(l.box_free(l.free_spot(Vector2(3, 0), 0.5), 0.5), "nothing appears inside a wall")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var bad := 0
	for k in 40:
		var room := Dungeon.generate(rng, 8)[1 + k % 7]
		l.setup(room.half, room.tiles)
		var p := l.free_spot(Vector2.ZERO, 0.5)
		for n in 300:
			p = l.slide(p, p + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 0.7, 0.5)
			bad += int(not l.box_free(p, 0.49))
	check(bad == 0, "random walks never enter a wall (%d)" % bad)

	var sim := arena([0])
	sim.layout = _blocks()
	sim.players[0].pos = Vector2(-8, 5)
	shot(sim, Vector2(0, 0), Vector2(9, 0), 0)
	shot(sim, Vector2(0, 0.5), Vector2(-9, 0), 0)
	var b := shot(sim, Vector2(0, -0.5), Vector2(9, 0), 0)
	sim.bounces[b] = 1
	steps(sim, 12)
	check(sim.pos.size() == 2, "a wall ends one shot, a pit ends none, a bounce saves one (%d)" % sim.pos.size())
	var back := false
	for i in sim.vel.size():
		back = back or (sim.vel[i].x < 0 and sim.pos[i].y < 0)
	check(back, "the bounced shot comes back")
	sim.resize_shots(0)
	sim.add_enemy_shot(Vector2.ZERO, Vector2(6, 0), 1.0)
	steps(sim, 15)
	check(sim.epos.is_empty(), "walls stop enemy shots")
	var f := dummy(sim, Vector2(6, 0))
	sim._fire_beam(Vector2.ZERO, 0.0, 1, 10.0, 1, 0, 0.3, 0, 0, 0.2)
	check(f.hp == f.max_hp and absf(sim.beams[-1].to.x - 2.0) < 0.01, "walls stop beams")


func _foes_find_the_way() -> void:
	for kind: int in [Data.Foe.RUSHER, Data.Foe.SHOOTER, Data.Foe.LANCER, Data.Foe.HEXER, Data.Foe.SPLITTER]:
		var sim := arena([0])
		sim.layout = _blocks()
		var p: Sim.Player = sim.players[0]
		p.pos = Vector2(0.5, 0)
		p.max_hp = 1e6
		p.hp = 1e6
		sim.spawn_foe(kind, Vector2(6, 0), 1.0, kind == Data.Foe.SPLITTER)
		var hurt := false
		for i in 450:
			sim.step()
			hurt = hurt or p.hp < p.max_hp
		check(hurt, "%s gets around a wall" % Data.FOES[kind].name)


## In a corner no straight way is free on both sides of the body, but a foe in reach must still strike.
func _corner() -> void:
	for elite in [false, true]:
		var sim := arena([0])
		sim.layout = _blocks()
		var p: Sim.Player = sim.players[0]
		p.pos = Vector2(-9.5, 6.5)
		p.max_hp = 1e6
		p.hp = 1e6
		sim.spawn_foe(Data.Foe.SHIELD, Vector2(-8, 5), 1.0, elite)
		steps(sim, 240)
		check(p.hp < p.max_hp, "no corner is safe")


## Champions reach the player from everywhere in many random rooms.
func _champions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var lost := 0
	for k in 240:
		var size_: float = [0.4, 0.5, 0.6, 0.78][k % 4]
		var r: Dungeon.Room = Dungeon.generate(rng, 8)[1 + k / 4 % 7]
		var l := Layout.new()
		l.setup(r.half, r.tiles)
		var size := func() -> Vector2: return Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * r.half
		var goal := l.free_spot(size.call(), 0.5)
		var p := l.free_spot(size.call(), size_)
		l.flood(PackedVector2Array([goal]))
		for i in 1200:
			if p.distance_to(goal) < 1.6:
				break
			p = l.slide(p, p + l.downhill(p, size_) * 0.06, size_)
		lost += int(p.distance_to(goal) >= 1.6)
	check(lost == 0, "foes of every size get everywhere (%d of 240 stuck)" % lost)


func _dungeon(players: int = 1, seed_: int = 5) -> Sim:
	var sim := Sim.new(seed_)
	for i in players:
		sim.add_player(i, i)
	check(sim.set_mode(0, Data.Mode.DUNGEON) and not sim.set_mode(1, Data.Mode.ARENA), "only the host sets the mode")
	for i in players:
		sim.set_ready(i, true)
	_picks(sim)
	return sim


## Takes first cards until the picks are over.
func _picks(sim: Sim) -> void:
	for i in 900:
		if sim.phase != Data.Phase.PICK:
			return
		for slot: int in sim.players:
			var p: Sim.Player = sim.players[slot]
			if p.picks > 0:
				sim.pick(slot, 0, p.serial)
		sim.step()


func _kill_all(sim: Sim) -> void:
	for i in 60 * 30:
		if sim.phase != Data.Phase.FIGHT or sim.rooms[sim.here].cleared:
			return
		for slot: int in sim.players:
			sim.players[slot].safe = 9.0
		for f in sim.foes:
			sim.hurt_foe(f, 1e9, 1, -1)
		sim.step()


## Puts everybody into a doorway and waits.
func _go(sim: Sim, at: Vector2) -> void:
	var serial := sim.room_serial
	for slot: int in sim.players:
		sim.players[slot].pos = sim.entry
	sim.step()
	for i in 300:
		if sim.room_serial != serial:
			return
		for slot: int in sim.players:
			sim.players[slot].pos = at
		sim.step()


func _flow() -> void:
	var sim := _dungeon()
	check(not sim.set_mode(0, Data.Mode.ARENA), "the mode is fixed during a run")
	check(sim.phase == Data.Phase.FIGHT and sim.wave == 1 and sim.rooms.size() == Data.FLOORS[0].rooms and sim.here == 0, "the crypt opens")
	steps(sim, 60)
	check(sim.foes_left() == 0 and sim.here == 0, "nothing happens in the first room")
	var bosses := []
	var chests := 0
	var fonts := 0
	var guard := 0
	while sim.phase == Data.Phase.FIGHT and guard < 200:
		guard += 1
		var r := sim.rooms[sim.here]
		if not r.cleared:
			steps(sim, 2)
			check(sim.foes_left() > 0, "a new room has foes")
			_go_locked(sim)
			var before := sim.picks_given
			var number := sim.wave
			if r.kind == Data.Room.BOSS:
				for f in sim.foes:
					if f.boss:
						bosses.append(f.kind)
			if r.kind == Data.Room.ELITE:
				check(sim.foes.any(func(f: Sim.Foe) -> bool: return f.elite), "elite rooms have a champion")
			_kill_all(sim)
			if sim.phase == Data.Phase.WON:
				check(number == 3 and r.kind == Data.Room.BOSS, "the last boss ends the run")
				break
			check(sim.picks_given - before == {Data.Room.BOSS: 3, Data.Room.ELITE: 2}.get(r.kind, 1), "a cleared room gives picks")
			_picks(sim)
			continue
		if r.thing == Data.Thing.CHEST and not r.used:
			var before := sim.picks_given
			sim.players[0].pos = Vector2(0.5, 0)
			sim.step()
			check(sim.picks_given == before + 2 and r.used, "a chest gives two picks")
			_picks(sim)
			sim.players[0].pos = Vector2(0.5, 0)
			steps(sim, 5)
			check(sim.phase == Data.Phase.FIGHT, "but only once")
			chests += 1
			continue
		if r.thing == Data.Thing.FONT and not r.used:
			sim.players[0].hp = 5.0
			sim.players[0].pos = Vector2(0.5, 0)
			sim.step()
			check(sim.players[0].hp == sim.players[0].max_hp and r.used, "a font heals fully")
			fonts += 1
			continue
		if r.thing == Data.Thing.STAIRS:
			var number := sim.wave
			_go(sim, Vector2.ZERO)
			check(sim.wave == number + 1 and sim.here == 0, "stairs lead down")
			continue
		var bot: RefCounted = load("res://tests/bot.gd").new(0, 1)
		var d: int = bot._next_door(sim)
		var next := r.at + Dungeon.DIRS[d]
		_go(sim, Dungeon.door_spot(r.half, d))
		check(sim.rooms[sim.here].at == next, "a door leads to the room behind it")
		check(sim._exit_at(sim.rooms[sim.here], sim.players[0].pos) < 0, "nobody arrives inside a doorway")
	check(bosses == [Data.Foe.WARDEN, Data.Foe.FURNACE, Data.Foe.BELL_KING], "each floor has its boss (%s)" % [bosses])
	check(chests == 3 and fonts == 3 and sim.phase == Data.Phase.WON, "the whole dungeon can be played")
	check(sim.restart() and sim.rooms.is_empty() and sim.layout.open and sim.layout.half == Layout.MAX_HALF and sim.mode == Data.Mode.DUNGEON,
		"the next run starts clean, in the same mode")
	sim.set_mode(0, Data.Mode.ARENA)
	sim.set_ready(0, true)
	_picks(sim)
	check(sim.rooms.is_empty() and sim.wave == 1 and sim.foes_left() > 0, "the arena still works after a dungeon")


func _go_locked(sim: Sim) -> void:
	var serial := sim.room_serial
	var r := sim.rooms[sim.here]
	for d in 4:
		if r.links & (1 << d):
			sim.players[0].safe = 9.0
			sim.players[0].pos = Dungeon.door_spot(r.half, d)
			steps(sim, 40)
			break
	check(sim.room_serial == serial and sim.exit_vote == -1, "doors are locked during a fight")


func _leaving() -> void:
	var sim := _dungeon(3)
	var r := sim.rooms[0]
	var d := 0
	while r.links & (1 << d) == 0:
		d += 1
	var spot := Dungeon.door_spot(r.half, d)
	sim.players[0].pos = spot
	steps(sim, 30)
	check(sim.here == 0 and sim.exit_vote == d and sim.exit_left > 4.0, "one player starts the countdown")
	sim.players[0].pos = Vector2.ZERO
	steps(sim, 2)
	check(sim.exit_vote == -1, "stepping back stops it")
	sim.players[0].pos = spot
	steps(sim, int(Sim.EXIT_TIME * 30) + 3)
	check(sim.here != 0, "an idle friend cannot hold up the party")
	for slot in 3:
		check(sim.layout.box_free(sim.players[slot].pos, 0.49), "everybody comes along")
	sim.remove_player(2)
	sim.add_player(2, 1, 77)
	check(sim.layout.box_free(sim.players[2].pos, 0.49) and sim.players[2].pos.distance_to(sim.entry) < 2.5, "late players appear at the entrance")
	sim.remove_player(2)
	_kill_all(sim)
	_picks(sim)
	sim.add_player(2, 1, 77)
	check(sim.players[2].picks == sim.picks_given, "and get the picks they missed")


## Nobody is taken along just because the fight or the cards ended while they stood in an exit.
func _no_accidents() -> void:
	var sim := _dungeon()
	var d := 0
	while sim.rooms[0].links & (1 << d) == 0:
		d += 1
	_go(sim, Dungeon.door_spot(sim.rooms[0].half, d))
	_kill_all(sim)
	var r := sim.rooms[sim.here]
	d = 0
	while r.links & (1 << d) == 0:
		d += 1
	var serial := sim.room_serial
	if sim.phase == Data.Phase.PICK:
		sim.players[0].pos = Dungeon.door_spot(r.half, d)
		_picks(sim)
	else:
		sim.players[0].may_leave = false
		sim.players[0].pos = Dungeon.door_spot(r.half, d)
	steps(sim, 300)
	check(sim.room_serial == serial and sim.exit_vote < 0, "standing in a doorway from before is no wish to leave")
	_go(sim, Dungeon.door_spot(r.half, d))
	check(sim.room_serial != serial, "coming back to it is")


## The boss waits across the room, whichever door the party takes.
func _boss_distance() -> void:
	for side in 4:
		var sim := _dungeon()
		var i := 0
		while sim.rooms[i].kind != Data.Room.BOSS:
			i += 1
		sim._enter_room(i, side)
		check(sim.foes[0].boss and sim.foes[0].pos.distance_to(sim.players[0].pos) > 7.0, "distance to the boss from side %d" % side)


func _modes() -> void:
	var sim := Sim.new(1)
	sim.add_player(0, 0)
	var serial := sim.room_serial
	var other := 1 - sim.mode
	check(sim.set_mode(0, other) and sim.room_serial != serial, "another mode is another room")
	serial = sim.room_serial
	check(sim.set_mode(0, other) and sim.room_serial == serial, "the same mode is not")


func _map() -> void:
	var sim := _dungeon(2)
	var m := Protocol.decode_map(Protocol.map(sim))
	check(m.mode == Data.Mode.DUNGEON and m.floor == 0 and m.serial == sim.room_serial and m.half == sim.layout.half
		and m.tiles == sim.layout.tiles and m.cleared, "map round trip")
	check(m.rooms[m.here].kind == Data.Room.START and m.rooms[m.here].links == sim.rooms[0].links, "map knows where we are")
	var doors := 0
	for d in 4:
		doors += int(sim.rooms[0].links & (1 << d) != 0)
	check(m.rooms.size() == 1 + doors, "only neighbours are revealed")
	for r: Dictionary in m.rooms:
		check(r.visited or r.links == 0, "doors of unknown rooms stay secret")
	for bad: Array in [[1, 2], [2, 3], [4, 9], [5, 17], [6, 13], [7, 4], [8, 4], [9, 2], [10, 2], [11, 255], [108, 9]]:
		var b := Protocol.map(sim)
		b[bad[0]] = bad[1]
		check(Protocol.decode_map(b).is_empty(), "map byte %d = %d refused" % bad)
	check(Protocol.decode_map(Protocol.map(sim).slice(0, 107)).is_empty(), "short map refused")
	var f := sim.spawn_foe(Data.Foe.HEXER, Vector2(2, 2), 1.0, true)
	var s := Protocol.decode_snapshot(Protocol.snapshot(sim, 3))
	check(s.foes[0].elite and s.foes[0].kind == Data.Foe.HEXER and s.room == sim.room_serial and s.exit == -1, "snapshot carries room, exit and champions")
	check(f.radius > Data.FOES[Data.Foe.HEXER].radius and f.max_hp > Data.FOES[Data.Foe.HEXER].hp * 5.0, "champions are bigger")
