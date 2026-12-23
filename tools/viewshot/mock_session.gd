extends RefCounted
## Fake session for building the view: same API as session.gd, made-up numbers.

const Data := preload("res://data.gd")

var js: JavaScriptObject = null
var is_host := true
var my_slot := 0
var status := ""
var snap := {}
var snap_age := 0.0
var builds := {}
var map := {"mode": 0, "floor": 0, "serial": 0, "here": -1, "half": Vector2(12, 8), "thing": 0, "used": false, "cleared": true,
	"tiles": preload("res://sim/layout.gd").new().tiles, "rooms": []}
var layout := preload("res://sim/layout.gd").new()
var stress := false
var bots := 3
var frozen_picks := false
var _events: Array = []
var _acc := 0.0
var _t := 0.0
var _seq := 0
var _phase := Data.Phase.LOBBY
var _wave := 0
var _timer := 0.0
var _players := {}
var _foes: Array[Dictionary] = []
var _zones: Array[Dictionary] = []
var _beams: Array[Dictionary] = []
var _shots: Array[Dictionary] = []
var _eshots: Array[Dictionary] = []
var _next_id := 1
var _kills := 0
var _blends := 0
var _last := 0
var _boss := -1.0
var _input := {"move": Vector2.ZERO, "aim": Vector2.DOWN, "cursor": Vector2.ZERO, "buttons": 0}


func connect_browser() -> void:
	pass


func start(cls: int) -> bool:
	for i in bots + 1:
		add_player(i, [cls, 1, 2, 5][i])
	return true


func add_player(i: int, cls: int) -> void:
	_players[i] = {"cls": cls, "pos": Vector2(i * 1.5 - 2.25, 0), "aim": Vector2.DOWN, "hp": 90.0, "max_hp": 100.0,
		"downed": false, "revive": 0.0, "ready": i == 1, "dash": 0.0, "cds": [0.0, 0.0, 0.0, 0.0]}
	var slots := []
	for k in 4:
		slots.append({"skill": -1, "level": 0, "runes": []})
	slots[0] = {"skill": Data.CLASSES[cls].skill, "level": 1, "runes": []}
	builds[i] = {"slots": slots, "passives": {}, "offer": [], "picks": 0, "rerolls": 1}


func link() -> String:
	return "https://example.invalid/?room=mock"


func stats() -> Dictionary:
	return {"host": true, "slot": 0, "rtt": -1, "seq": _seq, "players": _players.size(), "projectiles": _shots.size(),
		"blends": _blends, "kills": _kills, "stepMs": 0.0, "snapBytes": 0, "bad": 0, "status": status}


func take_events() -> Array:
	var e := _events
	_events = []
	return e


func choose_class(cls: int) -> void:
	if _phase == Data.Phase.LOBBY:
		add_player(0, cls)


func set_mode(_mode: int) -> void:
	pass


func set_ready(v: bool) -> void:
	_players[0].ready = v
	if v:
		set_phase(Data.Phase.PICK)


func restart() -> void:
	set_phase(Data.Phase.LOBBY)


func pick(i: int) -> void:
	var b: Dictionary = builds[0]
	var c: Dictionary = b.offer[i]
	match int(c.kind):
		Data.Card.SKILL:
			for s: Dictionary in b.slots:
				if s.skill < 0:
					s.skill = c.id
					s.level = 1
					break
		Data.Card.LEVEL:
			b.slots[c.slot].level += 1
		Data.Card.RUNE:
			b.slots[c.slot].runes.append(c.id)
		Data.Card.PASSIVE:
			b.passives[c.id] = b.passives.get(c.id, 0) + 1
	b.picks -= 1
	emit(Data.Ev.PICKED, Vector2.ZERO, 0)
	_offer(0)


func reroll() -> void:
	builds[0].rerolls -= 1
	_offer(0)


func set_phase(p: int) -> void:
	_phase = p as Data.Phase
	match p:
		Data.Phase.PICK:
			_timer = 30.0
			for i: int in builds:
				builds[i].picks = 2
				builds[i].rerolls = 1
				_offer(i)
			clear_field()
		Data.Phase.FIGHT:
			_wave += 1
			_boss = -1.0
			emit(Data.Ev.WAVE, Vector2.ZERO, _wave)
			for i in 14:
				_spawn(i % 5)
		Data.Phase.LOBBY:
			_wave = 0
			_kills = 0
			_blends = 0
			clear_field()


func clear_field() -> void:
	_zones.clear()
	_beams.clear()
	_shots.clear()
	_eshots.clear()
	_foes.clear()


func fill_builds() -> void:
	var skills := [[0, 2, 5, 4], [9, 7, 8, 10], [12, 13, 15, 16], [1, 11, 17, 14]]
	for i: int in builds:
		for k in 4:
			builds[i].slots[k] = {"skill": skills[i][k], "level": 1 + (i + k) % 5, "runes": [[], [1], [0, 3], [5, 4]][(k + i) % 4]}
		builds[i].passives = {0: 2, 4: 1, 10: 3, 6: 1}


func boss_wave(kind: int) -> void:
	_wave = 6 if kind == Data.Foe.WARDEN else 12
	_foes.clear()
	for i in 6:
		_spawn(i % 5)
	_spawn(kind)
	_foes[-1].pos = Vector2(1.5, -4)
	_foes[-1].windup = 0.7
	_boss = 0.64
	emit(Data.Ev.BOSS, Vector2(1.5, -4), kind)


func down(slot: int, revive: float) -> void:
	_players[slot].downed = true
	_players[slot].hp = 0.0
	_players[slot].revive = revive


func emit(type: int, at: Vector2, a: int, b := 0) -> void:
	_events.append({"type": type, "pos": at, "a": a, "b": b})


func _offer(i: int) -> void:
	var b: Dictionary = builds[i]
	b.offer = [
		{"kind": Data.Card.SKILL, "id": randi() % 18, "slot": -1} if b.slots[3].skill < 0 else {"kind": Data.Card.LEVEL, "id": b.slots[3].skill, "slot": 3},
		{"kind": Data.Card.LEVEL, "id": b.slots[0].skill, "slot": 0} if randf() < 0.5 else {"kind": Data.Card.RUNE, "id": randi() % 6, "slot": 0},
		{"kind": Data.Card.PASSIVE, "id": randi() % 12, "slot": -1}]


func _spawn(kind: int) -> void:
	_foes.append({"id": _next_id, "kind": kind, "pos": Vector2(randf_range(-11, 11), randf_range(-7, 7)), "angle": 0.0, "hp": 1.0, "windup": 0.0})
	_next_id += 1


func update(delta: float, input: Dictionary) -> void:
	_input = input
	snap_age += delta
	_acc += delta
	if _acc >= 0.05:
		_acc = fmod(_acc, 0.05)
		_step(0.05)
		_publish()


func _step(dt: float) -> void:
	_t += dt
	if _phase == Data.Phase.PICK and not frozen_picks:
		_timer = maxf(0.0, _timer - dt)
		for i in range(1, builds.size()):
			if randf() < 0.01 and builds[i].picks > 0:
				builds[i].picks -= 1
		if builds[0].picks <= 0:
			set_phase(Data.Phase.FIGHT)
	if _phase != Data.Phase.FIGHT:
		return
	for i: int in _players:
		_step_player(i, dt)
	_step_foes(dt)
	_step_shots(dt)
	for list: Array in [_zones, _beams]:
		for i in range(list.size() - 1, -1, -1):
			list[i].life -= dt / list[i].time
			if list[i].life <= 0.0:
				if list[i].get("shape", 0) == Data.Shape.METEOR:
					emit(Data.Ev.EXPLODE, list[i].pos, 2, int(list[i].radius * 10))
				list.remove_at(i)
	if stress:
		_fill()


func _step_player(i: int, dt: float) -> void:
	var p: Dictionary = _players[i]
	p.dash = maxf(0.0, p.dash - dt / 2.5)
	if p.downed:
		return
	var want: Vector2 = _input.move
	if i == 0:
		p.aim = _input.aim
		if _input.buttons & 16 and p.dash <= 0.0:
			p.dash = 1.0
			p.pos += want * 18.0 * 0.18
	else:
		var a := _t * 0.5 + i * 2.1
		want = (Vector2(cos(a) * 7, sin(a) * 4.5) - p.pos).limit_length(1.0) * 0.6
		p.aim = -p.pos.normalized()
	p.pos = (p.pos + want * 6.0 * dt).clamp(Vector2(-11.6, -7.6), Vector2(11.6, 7.6))
	for k in 4:
		p.cds[k] = maxf(0.0, p.cds[k] - dt * (1.6 - k * 0.35))
		var slot: Dictionary = builds[i].slots[k]
		if slot.skill >= 0 and p.cds[k] <= 0.0 and (i > 0 or _input.buttons & (1 << k)):
			p.cds[k] = 1.0
			cast(i, slot.skill, _input.cursor if i == 0 else Vector2(randf_range(-9, 9), randf_range(-6, 6)))


func _step_foes(dt: float) -> void:
	for f in _foes:
		var goal: Vector2 = _players[f.id % _players.size()].pos
		var d: Vector2 = goal - f.pos
		f.angle = d.angle()
		if d.length() > 2.0:
			f.pos += d.normalized() * Data.FOES[f.kind].speed * dt * 0.6
			if f.kind < 5:
				f.windup = 0.0
		elif f.kind < 5:
			f.windup = fmod(f.windup + dt * 1.5, 1.0)
		if randf() < 0.05 and f.kind < 5:
			f.hp -= 0.2
		if f.kind == 1 and randf() < 0.05:
			_eshots.append({"pos": f.pos, "vel": d.normalized() * 5.0, "life": 3.0})
	for i in range(_foes.size() - 1, -1, -1):
		if _foes[i].hp <= 0.0:
			emit(Data.Ev.FOE_DIE, _foes[i].pos, _foes[i].kind)
			_kills += 1
			_spawn(_foes[i].kind)
			_foes.remove_at(i)


func _step_shots(dt: float) -> void:
	for list: Array in [_shots, _eshots]:
		for i in range(list.size() - 1, -1, -1):
			var s: Dictionary = list[i]
			s.pos += s.vel * dt
			s.life -= dt
			if s.life <= 0.0 or absf(s.pos.x) > 12 or absf(s.pos.y) > 8:
				if s.has("el") and randf() < 0.25:
					_blend(s.pos.clamp(Vector2(-12, -8), Vector2(12, 8)))
				list.remove_at(i)


func _fill() -> void:
	while _shots.size() < 400:
		_shots.append({"pos": Vector2(randf_range(-11, 11), randf_range(-7, 7)), "vel": Vector2.from_angle(randf() * TAU) * randf_range(2, 9), "life": 2.0, "el": randi() % 6, "size": 0 if randf() < 0.8 else 1 + randi() % 2})
	while _eshots.size() < 120:
		_eshots.append({"pos": Vector2(randf_range(-11, 11), randf_range(-7, 7)), "vel": Vector2.from_angle(randf() * TAU) * 4.0, "life": 3.0})
	while _zones.size() < 24:
		_zone(randi() % 6, [Data.Shape.ZONE, Data.Shape.WALL, Data.Shape.PRISM, Data.Shape.METEOR][_zones.size() % 4], Vector2(randf_range(-10, 10), randf_range(-6, 6)), 2.0, 4.0)
	while _foes.size() < 60:
		_spawn(randi() % 5)
	for i in 5:
		_blend(Vector2(randf_range(-10, 10), randf_range(-6, 6)))


func _blend(at: Vector2) -> void:
	var key: int = Data.BLENDS.keys().pick_random()
	_blends += 1
	_last = key
	emit(Data.Ev.BLEND, at, Data.BLENDS[key][1], key)


func _zone(el: int, shape: int, at: Vector2, radius: float, time: float) -> void:
	if _zones.size() < 24:
		_zones.append({"id": _next_id, "el": el, "shape": shape, "pos": at, "angle": randf() * PI, "radius": radius, "life": 1.0, "time": time})
		_next_id += 1


func cast(i: int, skill: int, at: Vector2) -> void:
	var s: Dictionary = Data.SKILLS[skill]
	var p: Dictionary = _players[i]
	emit(Data.Ev.CAST, p.pos, i, skill)
	match int(s.shape):
		Data.Shape.BOLT, Data.Shape.ORB, Data.Shape.WISP:
			for k: int in s.count:
				var a: float = p.aim.angle() + (k - (s.count - 1) / 2.0) * s.spread / maxf(s.count - 1, 1)
				_shots.append({"pos": p.pos, "vel": Vector2.from_angle(a) * s.speed, "life": s.life, "el": s.el, "size": 2 if s.shape == Data.Shape.ORB else 0})
		Data.Shape.BEAM:
			_beams.append({"el": s.el, "from": p.pos, "to": p.pos + p.aim * 11.0, "life": 1.0, "time": 0.25})
		_:
			_zone(s.el, s.shape, at, s.radius, s.life)


func _publish() -> void:
	_seq += 1
	snap_age = 0.0
	snap = {"exit": -1, "exit_left": 0.0, "seq": _seq, "phase": _phase, "wave": _wave, "timer": _timer if _phase == Data.Phase.PICK else 0.0, "blends": _blends, "kills": _kills,
		"last_blend": _last, "boss_hp": _boss, "foes_left": _foes.size(), "players": _players.duplicate(true),
		"foes": _foes.duplicate(true), "zones": _zones.duplicate(true), "beams": _beams.duplicate(true)}
	var pos := PackedVector2Array()
	var vel := PackedVector2Array()
	var element := PackedByteArray()
	var sizes := PackedByteArray()
	for s in _shots:
		pos.append(s.pos)
		vel.append(s.vel)
		element.append(s.el)
		sizes.append(s.size)
	snap.merge({"pos": pos, "vel": vel, "element": element, "size": sizes})
	var epos := PackedVector2Array()
	var evel := PackedVector2Array()
	for s in _eshots:
		epos.append(s.pos)
		evel.append(s.vel)
	snap.merge({"epos": epos, "evel": evel})
