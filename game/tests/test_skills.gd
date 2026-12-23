extends "res://tests/check.gd"
## Every skill with every rune at every level, alone and next to other elements.


func run() -> void:
	for skill in Data.SKILLS.size():
		var base := _damage(skill, [], 1)
		var name_: String = Data.SKILLS[skill].name
		print("%-15s %5.0f damage in 10 s, level 5: %5.0f" % [name_, base, _damage(skill, [], 5)])
		check(base > 0.0 or skill == Data.Skill.PRISM, "%s does damage" % name_)
		check(_blends(skill, []) > 0, "%s blends with other elements" % name_)
		for rune in Data.RUNES.size():
			if not Data.rune_fits(rune, Data.SKILLS[skill].shape):
				continue
			_effect(skill, rune)
			for level in range(1, Data.MAX_LEVEL + 1):
				var sim := _room(skill, [rune, (rune + 1) % 6], level)
				_play(sim, 120)
				if Protocol.decode_snapshot(Protocol.snapshot(sim, 1)).is_empty():
					check(false, "%s snapshot is valid" % name_)
	check(true, "all combinations ran")


func _room(skill: int, runes: Array, level: int) -> Sim:
	var sim := arena([0])
	sim.players[0].pos = Vector2(-5, 0)
	give(sim, 0, 0, skill, runes, level)
	return sim


func _play(sim: Sim, n: int, target: Vector2 = Vector2(0, 0)) -> void:
	for i in n:
		sim.set_input(0, Vector2.ZERO, target - sim.players[0].pos, target, 1)
		sim.step()


func _damage(skill: int, runes: Array, level: int) -> float:
	var sim := _room(skill, runes, level)
	var foes: Array[Sim.Foe] = []
	# Close enough for wisps, in a loose crowd.
	sim.players[0].pos = Vector2(-2.5, 0)
	for at: Vector2 in [Vector2(0, 0), Vector2(-0.9, 0.9), Vector2(1, -1), Vector2(1.5, 1.2)]:
		foes.append(dummy(sim, at))
	_play(sim, 300)
	var sum := 0.0
	for f in foes:
		sum += 1e6 - f.hp
	return sum


func _blends(skill: int, runes: Array) -> int:
	var sim := _room(skill, runes, 1)
	var el: int = Data.SKILLS[skill].el
	for i in 150:
		if i % 5 == 0:
			for y: float in [-0.6, 0.0, 0.6]:
				shot(sim, Vector2(4, y), Vector2(-6, 0), (el + 1 + i / 5 % 5) % 6, 0, 2)
		_play(sim, 1)
	return sim.blends


## The rune must visibly change something compared with the plain skill.
func _effect(skill: int, rune: int) -> void:
	# Bounce is judged next to a wall, the others next to foes.
	var x := 9.0 if rune == Data.Rune.BOUNCE else -5.0
	var a := _trace(skill, [], x)
	var b := _trace(skill, [rune], x)
	check(a != b, "%s changes %s" % [Data.RUNES[rune].name, Data.SKILLS[skill].name])


func _trace(skill: int, runes: Array, x: float) -> Array:
	var sim := _room(skill, runes, 1)
	sim.players[0].pos.x = x
	for at: Vector2 in [Vector2(0, 0), Vector2(2, 1.5), Vector2(-3, 0.5)]:
		dummy(sim, at)
	var out := []
	for i in 420:
		# One cast only, so that a longer life shows.
		sim.set_input(0, Vector2.ZERO, Vector2.RIGHT, Vector2.ZERO, 1 if i == 0 else 0)
		sim.step()
		if sim.players[0].pos.x > 0.0 and i % 30 == 0:
			for p in sim.pos:
				out.append(p.snapped(Vector2.ONE * 0.1))
		out.append(sim.pos.size() + sim.beams.size() * 1000 + (Sim.MAX_ZONES - sim.zones.count(null)) * 100000)
		out.append(sim.events.size())
		sim.clear_events()
	for f in sim.foes:
		out.append(roundi(f.hp))
	return out
