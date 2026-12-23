extends "res://tests/check.gd"
## Round trips, and nothing malformed gets through.

const Bot := preload("res://tests/bot.gd")


func run() -> void:
	var sim := Sim.new(2)
	for slot in 4:
		sim.add_player(slot, slot + 1)
	var bots: Array[Bot] = []
	for slot in 4:
		bots.append(Bot.new(slot, 3))
	var biggest := 0
	var sum := 0
	var n := 0
	while sim.wave < 4 and sim.phase != Data.Phase.LOST:
		for b in bots:
			b.think(sim)
		sim.step()
		if sim.tick % 2:
			continue
		var s := Protocol.snapshot(sim, sim.tick)
		biggest = maxi(biggest, s.size())
		sum += s.size()
		n += 1
		if Protocol.decode_snapshot(s).is_empty() or Protocol.decode_builds(Protocol.builds(sim)).is_empty():
			check(false, "packets of a real run decode (step %d)" % sim.tick)
			break
		if not sim.events.is_empty() and Protocol.decode_events(Protocol.events(sim.events)).size() != mini(sim.events.size(), Protocol.MAX_EVENTS):
			check(false, "events of a real run decode")
			break
		sim.clear_events()
	print("snapshots with 4 bots: average %d, largest %d bytes; largest possible %d" % [sum / n, biggest, Protocol.MAX_SNAPSHOT])
	check(biggest < 5000 and Protocol.MAX_SNAPSHOT < 5000, "snapshots stay under 5 KB")
	var net := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../web/net.js"))
	if net != "":
		var limit := RegEx.create_from_string("MAX_PACKET = (\\d+)").search(net)
		check(limit and int(limit.get_string(1)) >= Protocol.MAX_SNAPSHOT, "net.js accepts the largest snapshot")
		check(net.contains("INPUT = %d, SNAP = %d, AWAY = %d, EVENTS = %d, BUILDS = %d, MAP = %d" % [Protocol.INPUT, Protocol.SNAP,
			Protocol.AWAY, Protocol.EVENTS, Protocol.BUILDS, Protocol.MAP]), "net.js uses the same type numbers")
	_round_trip()
	_garbage(sim)


func _round_trip() -> void:
	var sim := arena([0, 5])
	sim.players[1].hp = 33.3
	sim.players[1].downed = true
	sim.players[1].revive = 0.5
	sim.players[0].cd[0] = 0.2
	sim.players[0].cd_max[0] = 0.4
	var f := sim.spawn_foe(Data.Foe.WARDEN, Vector2(3, -2))
	f.state = Sim.WINDUP
	f.wind = 1.0
	f.time = 0.25
	f.angle = -1.0
	f.tell = Sim.TELL_LINE
	f.tell_size = 11.5
	sim.add_zone(Data.Shape.WALL, Data.El.FIRE, Vector2(1, 1), 1.0, 3.0, 5.0, 1.0, 1, 0, 7)
	sim.add_beam(Vector2(-12, -8), Vector2(12, 8), 4, 0.25)
	sim.add_shot(Vector2(-1.5, 2.5), Vector2(14, -3), 5, Sim.ORB, 17, 0, 0, 0, 0, 1, 2, 2, 0.6, 2)
	sim.add_enemy_shot(Vector2(7, 7), Vector2(-4, 1), 1)
	var d := Protocol.decode_snapshot(Protocol.snapshot(sim, 9), 0)
	check(d.seq == 9 and d.phase == Data.Phase.FIGHT and d.wave == 1 and d.foes_left == 1 and d.boss_hp == 1.0, "header")
	var p: Dictionary = d.players[1]
	check(absf(p.hp - 33.3) < 0.11 and p.downed and p.max_hp == Data.CLASSES[5].hp and absf(p.revive - 0.5) < 0.01 and p.cls == 5, "player")
	check(absf(d.players[0].cds[0] - 0.5) < 0.01 and d.players[0].cds[1] == 0.0, "cooldowns")
	check(d.foes[0].id == f.id and absf(d.foes[0].windup - 0.75) < 0.01 and absf(angle_difference(d.foes[0].angle, -1.0)) < 0.02, "foe")
	check(d.foes[0].tell.shape == Sim.TELL_LINE and absf(d.foes[0].tell.size - 11.5) < 0.001 and d.foes[0].tell.angle == d.foes[0].angle, "tell")
	var foe_at := Protocol.SNAP_HEADER + 2 * Protocol.PLAYER_SIZE
	for value: int in [0, 5, Sim.TELL_LINE << 14 | 16383, Sim.TELL_FAN << 14 | 6400]:
		var bad := Protocol.snapshot(sim, 9)
		bad.encode_u16(foe_at + 10, value)
		check(Protocol.decode_snapshot(bad).is_empty(), "bad tell refused")
	f.state = Sim.MOVE
	check(Protocol.decode_snapshot(Protocol.snapshot(sim, 9)).foes[0].tell.shape == Sim.TELL_NONE, "no tell without windup")
	check(absf(d.zones[0].radius - 3.0) < 0.03 and d.zones[0].shape == Data.Shape.WALL and absf(d.zones[0].angle - 1.0) < 0.02, "zone")
	check(d.beams[0].to == Vector2(12, 8), "beam")
	check(d.pos[0].distance_to(Vector2(-1.5, 2.5)) < 0.02 and d.vel[0].distance_to(Vector2(14, -3)) < 0.2 and d.element[0] == 5
		and d.size[0] == 2, "shot")
	check(d.epos[0].distance_to(Vector2(7, 7)) < 0.02 and d.evel[0].distance_to(Vector2(-4, 1)) < 0.2, "enemy shot")
	for key: String in ["seq", "phase", "wave", "timer", "blends", "kills", "last_blend", "boss_hp", "foes_left", "players",
			"foes", "zones", "beams", "pos", "vel", "element", "size", "epos", "evel"]:
		check(d.has(key), "snapshot has " + key)
	var pick := Sim.new(8)
	pick.add_player(0, 0)
	pick.set_ready(0, true)
	pick.players[0].slots[0].runes = [4]
	var b: Dictionary = Protocol.decode_builds(Protocol.builds(pick))[0]
	check(b.offer == pick.players[0].offer and b.picks == 2 and b.rerolls == 1 and b.slots[0].runes == [4] and b.slots[1].skill == -1
		and b.serial == pick.players[0].serial, "builds")
	check(Protocol.decode_snapshot(Protocol.snapshot(pick, 1), 0).timer == 30.0, "own pick timer")
	var i := Protocol.decode_input(Protocol.input(Vector2(1, -1), Vector2(0, 1), Vector2(3.5, -99), 31))
	check(i.move == Vector2(1, -1) and i.buttons == 31 and i.cursor == Vector2(3.5, -8), "input")
	check(not Protocol.decode_input(Protocol.input(Vector2(NAN, INF), Vector2(NAN, 0), Vector2(INF, NAN), 0)).is_empty(), "broken numbers become zero")
	var c := Protocol.decode_command(Protocol.command(Protocol.CMD_PICK, 2, 65535))
	check(c.kind == Protocol.CMD_PICK and c.value == 2 and c.serial == 65535, "command")
	var many: Array[Array] = []
	for k in 450:
		many.append([Data.Ev.CAST, Vector2.ZERO, 0, k % 18])
	check(Protocol.decode_events(Protocol.events(many, 400)).size() == 50, "long event lists are split")


func _garbage(sim: Sim) -> void:
	for bad: Array in [[4, 200], [4], [4, 0, 0, 0, 0, 0, 0, 0, 0, 32], [4, 0, 0, 0, 0, 0xff, 0x7f, 0, 0, 0]]:
		check(Protocol.decode_input(PackedByteArray(bad)).is_empty(), "bad input refused")
	for bad: Array in [[11, 0, 6, 0, 0], [11, 5, 0, 0, 0], [11, 4, 2, 0, 0], [11, 2, 3, 0, 0], [11, 1, 2, 0, 0], [11, 2, 0], [10, 0, 0, 0, 0]]:
		check(Protocol.decode_command(PackedByteArray(bad)).is_empty(), "bad command refused")
	var s := Protocol.snapshot(sim, 9)
	check(Protocol.decode_snapshot(s.slice(0, s.size() - 1)).is_empty(), "truncated snapshot refused")
	var long := s.duplicate()
	long.append(0)
	check(Protocol.decode_snapshot(long).is_empty(), "too long snapshot refused")
	for at: Array in [[5, 9], [6, 99], [15, 7], [19, 5], [20, 61], [21, 25], [22, 9], [25, 121], [27, 6], [29, 4], [30, 6], [32, 99], [41, 4]]:
		var b := s.duplicate()
		b[at[0]] = at[1]
		check(Protocol.decode_snapshot(b).is_empty(), "snapshot byte %d = %d refused" % at)
	var builds := Protocol.builds(sim)
	for at: Array in [[1, 5], [2, 4], [3, 19], [4, 6], [5, 7]]:
		var b := builds.duplicate()
		b[at[0]] = at[1]
		check(Protocol.decode_builds(b).is_empty(), "builds byte %d = %d refused" % at)
	check(Protocol.decode_builds(builds.slice(0, builds.size() - 1)).is_empty(), "truncated builds refused")
	for bad: Array in [[9, 1], [9, 1, 14, 0, 0, 0, 0, 0, 0], [9, 1, 0, 0, 0, 0, 0, 4, 0], [9, 1, 1, 0, 0, 0, 0, 0, 0], [9, 201]]:
		check(Protocol.decode_events(PackedByteArray(bad)).is_empty(), "bad event refused")
	var map := Protocol.map(sim)
	# Random damage must never raise an error or produce values outside the room.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for k in 3000:
		var source: PackedByteArray = [s, builds, map, Protocol.events([[1, Vector2.ZERO, 1, 1]] as Array[Array])][k % 4]
		var b := source.duplicate()
		for j in rng.randi_range(1, 4):
			b[rng.randi() % b.size()] = rng.randi() % 256
		if k % 5 == 0:
			b.resize(rng.randi() % b.size() + 1)
		var d := Protocol.decode_snapshot(b)
		Protocol.decode_builds(b)
		Protocol.decode_map(b)
		Protocol.decode_events(b)
		Protocol.decode_input(b)
		Protocol.decode_command(b)
		if not d.is_empty():
			for p: Vector2 in d.pos:
				if absf(p.x) > 13.0 or absf(p.y) > 9.0:
					check(false, "position outside the room accepted")
					return
	check(true, "random damage survived")
