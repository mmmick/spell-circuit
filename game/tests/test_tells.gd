extends "res://tests/check.gd"
## The warning a player sees must be exactly what the attack hits.


func run() -> void:
	for kind: int in [Data.Foe.RUSHER, Data.Foe.SHIELD, Data.Foe.BOMBER, Data.Foe.SPLITTER]:
		_circle(kind, -1)
	_circle(Data.Foe.WARDEN, Sim.SLAM)
	_circle(Data.Foe.BELL_KING, Sim.SLAM)
	for angle: float in [0.0, 0.05, 0.6, 1.5, 2.5, -2.0, 3.1]:
		_charge(angle)
	_shots(Data.Foe.SHOOTER, -1, 1)
	_shots(Data.Foe.WARDEN, Sim.FAN, 5)
	_shots(Data.Foe.BELL_KING, Sim.FAN, 7)
	_shots(Data.Foe.BELL_KING, Sim.TOLL, 16)
	_shots(Data.Foe.BELL_KING, Sim.SPIRAL, 3)


func _wound(sim: Sim, kind: int, attack: int, at: Vector2, angle: float) -> Sim.Foe:
	var f := dummy(sim, at, kind)
	f.attack = attack
	f.angle = angle
	sim._wind(f, 0.3)
	return f


func _told(sim: Sim) -> Dictionary:
	sim.step()
	return Protocol.decode_snapshot(Protocol.snapshot(sim, 1)).foes[0].tell


func _circle(kind: int, attack: int) -> void:
	for outside: bool in [false, true]:
		var sim := arena()
		var p: Sim.Player = sim.players[0]
		_wound(sim, kind, attack, Vector2.ZERO, 0.0)
		var tell: Dictionary = _told(sim)
		check(tell.shape == Sim.TELL_CIRCLE, "%s warns with a circle" % Data.FOES[kind].name)
		p.pos = Vector2.from_angle(1.0) * (tell.size + (0.02 if outside else -0.02))
		for i in 12:
			sim.step()
			sim.clear_enemy_shots()
		check((p.hp < p.max_hp) != outside, "%s circle is the true radius (outside: %s)" % [Data.FOES[kind].name, outside])


func _charge(angle: float) -> void:
	var sim := arena()
	var p: Sim.Player = sim.players[0]
	var from := Vector2(-3, 1)
	p.pos = Vector2(11, 7)
	var f := _wound(sim, Data.Foe.WARDEN, Sim.CHARGE, from, angle)
	var tell: Dictionary = _told(sim)
	check(tell.shape == Sim.TELL_LINE and tell.size > 1.0, "charge warns with a line")
	p.pos = from + Vector2(0, 0.6)  # moves during the warning: the line must not follow
	steps(sim, 6)
	var end: Vector2 = from + Vector2.from_angle(tell.angle) * tell.size
	var side := Vector2.from_angle(float(tell.angle)).orthogonal()
	var middle := (from + end) / 2.0
	p.pos = middle + side * (f.radius + 0.1)
	while f.state != Sim.REST:
		sim.step()
	check(p.hp == p.max_hp, "beside the line is safe (%.2f)" % angle)
	check(f.pos.distance_to(end) < 0.2, "charge at angle %.2f ends where the line ends (%.2f off)" % [angle, f.pos.distance_to(end)])


func _shots(kind: int, attack: int, count: int) -> void:
	var sim := arena()
	sim.players[0].pos = Vector2(5, 3)
	var f := _wound(sim, kind, attack, Vector2.ZERO, 0.0)
	var tell := {}
	while f.state == Sim.WINDUP:
		var now := _told(sim)
		if now.shape != Sim.TELL_NONE:
			tell = now
	while sim.epos.is_empty():
		sim.step()
	var widest := 0.0
	for v in sim.evel:
		widest = maxf(widest, absf(angle_difference(tell.angle, v.angle())))
	var name_: String = Data.FOES[kind].name
	check(tell.shape == Sim.TELL_FAN and sim.evel.size() == count, "%s warns with a fan and fires %d" % [name_, sim.evel.size()])
	if tell.size > 6.0:
		check(absf(tell.size - TAU) < 0.001, "%s full ring" % name_)
	else:
		# One step of turning and the rounding of the angle are allowed.
		check(absf(widest - tell.size / 2.0) < 0.22, "%s fan matches its shots (%.2f, told %.2f)" % [name_, widest, tell.size / 2.0])
