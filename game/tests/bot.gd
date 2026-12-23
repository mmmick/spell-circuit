extends RefCounted
## Plays one player: keeps its distance, dodges what it sees, casts everything, picks sensibly.
## Used for whole-run tests and as the balance harness. Reads the simulation directly.

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")

const REACT_EVERY := 4  # steps between decisions, about a human reaction

var slot := 0
var rng := RandomNumberGenerator.new()
var _move := Vector2.ZERO
var _dash := false
var _maps := {}  # room serial -> own copy of the walls, with paths to the bot's goal


func _init(slot_: int, seed_: int) -> void:
	slot = slot_
	rng.seed = seed_ * 31 + slot_ + 1


func think(sim: Sim) -> void:
	var p: Sim.Player = sim.players[slot]
	if sim.phase == Data.Phase.LOBBY:
		sim.set_ready(slot, true)
	elif sim.phase == Data.Phase.PICK:
		if p.picks > 0:
			_pick(sim, p)
	elif sim.phase == Data.Phase.FIGHT and not p.downed:
		if not sim.rooms.is_empty() and sim.rooms[sim.here].cleared:
			_explore(sim, p)
		else:
			_fight(sim, p)


## Visits everything on the floor before the boss.
func _explore(sim: Sim, p: Sim.Player) -> void:
	var r := sim.rooms[sim.here]
	var goal := Vector2.ZERO
	if r.used or not r.thing in [Data.Thing.CHEST, Data.Thing.FONT]:
		if r.thing != Data.Thing.STAIRS:
			var d := _next_door(sim)
			goal = Sim.Dungeon.door_spot(r.half, d)
	if not p.may_leave and sim._exit_at(r, p.pos) >= 0:
		goal = sim.entry
	var l: Sim.Layout = _maps.get(sim.room_serial)
	if l == null:
		_maps.clear()
		l = Sim.Layout.new()
		l.setup(r.half, r.tiles)
		_maps[sim.room_serial] = l
	l.flood(PackedVector2Array([goal]))
	var way := (goal - p.pos).limit_length(1.0) if l.walks(p.pos, goal, 0.55) else l.downhill(p.pos, 0.5)
	sim.set_input(slot, way, p.aim, p.pos, 0)


func _next_door(sim: Sim) -> int:
	var first := {sim.here: -1}
	var queue: Array[int] = [sim.here]
	var boss := -1
	while not queue.is_empty():
		var i: int = queue.pop_front()
		if not sim.rooms[i].visited:
			if sim.rooms[i].kind != Data.Room.BOSS:
				return first[i]
			boss = first[i]
			continue
		for d in 4:
			if sim.rooms[i].links & (1 << d) == 0:
				continue
			for j in sim.rooms.size():
				if sim.rooms[j].at == sim.rooms[i].at + Sim.Dungeon.DIRS[d] and not first.has(j):
					first[j] = d if first[i] < 0 else first[i]
					queue.append(j)
	return maxi(boss, 0)


func _fight(sim: Sim, p: Sim.Player) -> void:
	var target := sim.nearest_foe(p.pos, 99.0)
	if (sim.tick + slot * 2) % REACT_EVERY == 0:
		_decide(sim, p, target)
	var aim := target.pos - p.pos if target else p.aim
	# Bosses move slowly, so anything placed goes to the foe itself.
	sim.set_input(slot, _move, aim, target.pos if target else p.pos, 15 | (16 if _dash else 0))
	_dash = false


func _decide(sim: Sim, p: Sim.Player, target: Sim.Foe) -> void:
	var push := -p.pos * 0.05
	push += Vector2(_wall(p.pos.x, sim.layout.half.x), _wall(p.pos.y, sim.layout.half.y))
	for f in sim.foes:
		var gap := p.pos - f.pos
		var d := maxf(gap.length(), 0.1)
		var fear := (2.5 if f.kind == Data.Foe.BOMBER else 1.6) if not f.boss else 6.0
		if f.state == Sim.WINDUP:
			fear *= 2.0
			if d < float(Data.FOES[f.kind].reach) + 0.6 and f.time < 0.25 and not f.kind in [Data.Foe.SHOOTER, Data.Foe.HEXER]:
				_dash = true
		push += gap / d * fear / d
		if (f.kind == Data.Foe.LANCER or f.boss and f.attack == Sim.CHARGE) and f.state in [Sim.WINDUP, Sim.ACT]:
			var dir := Vector2.from_angle(f.angle)
			push += dir.orthogonal() * signf(dir.orthogonal().dot(gap)) * 4.0
	for i in sim.epos.size():
		var gap := p.pos - sim.epos[i]
		if gap.length_squared() > 9.0:
			continue
		var v := sim.evel[i]
		var t := clampf(gap.dot(v) / v.length_squared(), 0.0, 0.6)
		var miss := gap - v * t
		if miss.length() < 0.9 and t > 0.0:
			push += (miss.normalized() if miss.length() > 0.05 else v.orthogonal().normalized()) * 3.0
	if target:
		# Circle, so chasers string out behind instead of cutting the bot off.
		push += (p.pos - target.pos).normalized().orthogonal() * 0.5
	for other: int in sim.players:
		var o: Sim.Player = sim.players[other]
		if o.downed and other != slot:
			push += (o.pos - p.pos).limit_length(1.0) * 4.0
	_move = push.limit_length(1.0).rotated(rng.randf_range(-0.3, 0.3))


func _wall(x: float, half: float) -> float:
	var room := half - absf(x)
	return -signf(x) * maxf(0.0, 2.5 - room) * 0.9


func _pick(sim: Sim, p: Sim.Player) -> void:
	var best := 0
	var best_score := -INF
	for i in p.offer.size():
		var score := _score(p, p.offer[i]) + rng.randf() * 1.5
		if score > best_score:
			best_score = score
			best = i
	if best_score < 3.0 and p.rerolls > 0:
		sim.reroll(slot, p.serial)
	else:
		sim.pick(slot, best, p.serial)


func _score(p: Sim.Player, c: Dictionary) -> float:
	match c.kind:
		Data.Card.SKILL:
			for s in p.slots:
				if s.skill >= 0 and Data.SKILLS[s.skill].el == Data.SKILLS[c.id].el:
					return 5.0
			return 8.0
		Data.Card.LEVEL:
			return 5.0
		Data.Card.RUNE:
			return 4.5
	return {Data.Passive.POWER: 5.5, Data.Passive.HASTE: 5.5, Data.Passive.CATALYST: 5.0, Data.Passive.OVERFLOW: 5.0,
		Data.Passive.VITALITY: 4.5, Data.Passive.LEECH: 4.0, Data.Passive.WARD: 4.0, Data.Passive.DEEP_CHAOS: 5.0}.get(c.id, 2.0)
