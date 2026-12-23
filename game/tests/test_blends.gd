extends "res://tests/check.gd"
## Every kind of reaction, credit, and the limits that end a chain.


func run() -> void:
	for a in 6:
		for b in range(a + 1, 6):
			check(Data.BLENDS.has(Data.blend_key(a, b)), "blend exists %d+%d" % [a, b])
			var sim := arena()
			shot(sim, Vector2(-1, 0), Vector2(5, 0), a, 0, 1)
			shot(sim, Vector2(1, 0), Vector2(-5, 0), b, 0, 4)
			steps(sim, 8)
			var r: Array = Data.BLENDS[Data.blend_key(a, b)]
			check(sim.blends == 1 and sim.pos.size() == r[2], "%s replaces both shots" % r[0])
			if sim.pos.size() > 0:
				check(sim.gen[0] == 1 and sim.element[0] == r[1] and sim.owners[0] == 5, "%s element and credit" % r[0])
				check(absf(sim.vel[0].length() - r[3]) < 0.01, "%s speed" % r[0])
	_shots_and_zones()
	_beams()
	_limits()
	_passives()


func _shots_and_zones() -> void:
	for shape: int in [Data.Shape.ZONE, Data.Shape.WALL]:
		var sim := arena()
		sim.add_zone(shape, Data.El.FIRE, Vector2.ZERO, PI / 2, 1.5, 5.0, 5.0, 2, 0, 255)
		shot(sim, Vector2(-4, 0), Vector2(8, 0), Data.El.FROST)
		steps(sim, 16)
		check(sim.blends == 1 and sim.pos.size() == 2, "shot forks once in a zone of shape %d" % shape)
		check(sim.element[0] == Data.El.FROST and sim.gen[0] == 1 and sim.owners[0] == 3, "shot takes the blended element")
		shot(sim, Vector2(-4, 0), Vector2(8, 0), Data.El.FIRE)
		steps(sim, 16)
		check(sim.blends == 1, "same element does not react")
	var sim := arena()
	sim.add_zone(Data.Shape.PRISM, Data.El.ARCANE, Vector2.ZERO, 0, 0.8, 5.0, 5.0, 2, 0, Data.Skill.PRISM, 3, 1.0)
	shot(sim, Vector2(-4, 0), Vector2(8, 0), Data.El.ARCANE)
	steps(sim, 16)
	check(sim.pos.size() == 3 and sim.blends == 0, "prism splits its own element without a blend")
	shot(sim, Vector2(-4, 0), Vector2(8, 0), Data.El.FIRE)
	steps(sim, 16)
	check(sim.blends >= 1, "prism blends other elements")
	sim = arena()
	sim.add_zone(Data.Shape.ZONE, Data.El.FIRE, Vector2(-1, 0), 0, 2.0, 4.0, 5.0, 1, 0, 255)
	sim.add_zone(Data.Shape.WALL, Data.El.NATURE, Vector2(1, 0), 0, 2.0, 4.0, 5.0, 2, 0, 255)
	steps(sim, 115)
	check(sim.blends >= 3 and sim.blends <= 40, "overlapping zones erupt again and again (%d)" % sim.blends)
	sim = arena()
	sim.add_zone(Data.Shape.ZONE, Data.El.FIRE, Vector2(-1, 0), 0, 2.0, 4.0, 5.0, 1, 0, 255)
	sim.add_zone(Data.Shape.ZONE, Data.El.FIRE, Vector2(1, 0), 0, 2.0, 4.0, 5.0, 2, 0, 255)
	steps(sim, 100)
	check(sim.blends == 0, "zones of one element do not erupt")
	sim = arena()
	sim.add_zone(Data.Shape.ZONE, Data.El.FROST, Vector2.ZERO, 0, 2.0, 9.0, 0.0, 1, 0, 255)
	give(sim, 0, 0, Data.Skill.METEOR)
	sim.players[0].cursor = Vector2.ZERO
	sim.cast(sim.players[0], 0)
	steps(sim, 30)
	check(sim.blends >= 1, "meteor reacts with the zone it falls into")


func _beams() -> void:
	var sim := arena()
	sim.players[0].pos = Vector2(-8, 0)
	sim.players[0].aim = Vector2.RIGHT
	give(sim, 0, 0, Data.Skill.ARCANE_RAY)
	for i in 3:
		shot(sim, Vector2(i * 2, 0.1), Vector2(0, 0.1), Data.El.FIRE, 0, 2)
	steps(sim, 6)
	sim.cast(sim.players[0], 0)
	check(sim.blends == 3, "beam sets off every shot it touches")
	sim = arena()
	sim.players[0].pos = Vector2(-8, 0)
	sim.players[0].aim = Vector2.RIGHT
	give(sim, 0, 0, Data.Skill.STORM_BEAM)
	sim.add_zone(Data.Shape.ZONE, Data.El.FIRE, Vector2(0, 0), 0, 2.0, 4.0, 5.0, 1, 0, 255)
	sim.add_zone(Data.Shape.PRISM, Data.El.ARCANE, Vector2(5, 0), 0, 0.8, 4.0, 5.0, 1, 0, 4, 3, 1.0)
	sim.cast(sim.players[0], 0)
	check(sim.blends == 2, "beam sets off zones and prisms once each")


func _limits() -> void:
	var sim := arena()
	for el: int in [Data.El.FROST, Data.El.FIRE]:
		shot(sim, Vector2.ZERO, Vector2.ZERO, el, Sim.MAX_GEN)
	steps(sim, 10)
	check(sim.blends == 0, "last generation does not blend")
	sim.players[0].passives[Data.Passive.DEEP_CHAOS] = 1
	sim.refresh_tables()
	steps(sim, 2)
	check(sim.blends == 1, "Deep Chaos allows one more")
	steps(sim, 90)
	check(sim.pos.is_empty(), "shots expire")
	sim = Sim.new(2)
	for slot in 4:
		sim.add_player(slot, slot)
	sim.stress = true
	for i in 300:
		sim.step()
		if sim.pos.size() > Sim.MAX_PROJECTILES or sim.foes.size() > Sim.MAX_FOES or sim.epos.size() > Sim.MAX_ENEMY_SHOTS \
				or sim.beams.size() > Sim.MAX_BEAMS or sim.zones.size() != Sim.MAX_ZONES:
			check(false, "caps hold")
			break
	check(sim.blends > 1000, "full room keeps blending")
	var n := sim.pos.size()
	for a: Variant in [sim.vel, sim.element, sim.size, sim.kind, sim.src, sim.gen, sim.bounces, sim.chain, sim.runes,
			sim.owners, sim.age, sim.life, sim.arm, sim.dmg, sim.rad, sim.pulse, sim.aux, sim.last_hit, sim.seen]:
		check(a.size() == n, "shot arrays stay equally long")
	# Zones are looked up through grid bits; removing them all must leave the grid clean.
	sim.stress = false
	sim.clear_world()
	check(sim.zone_bits.count(0) == sim.zone_bits.size(), "zone grid is clean after removal")


func _passives() -> void:
	var sim := arena([0, 1])
	sim.players[1].passives[Data.Passive.OVERFLOW] = 2
	sim.players[1].passives[Data.Passive.LEECH] = 3
	sim.players[1].passives[Data.Passive.CATALYST] = 5
	sim.refresh_tables()
	shot(sim, Vector2(-1, 0), Vector2(5, 0), Data.El.FROST, 0, 1)
	shot(sim, Vector2(1, 0), Vector2(-5, 0), Data.El.FIRE, 0, 2)
	steps(sim, 8)
	check(sim.pos.size() == Data.BLENDS[2][2] + 2, "Overflow counts for a shared blend")
	check(is_equal_approx(sim._shot_damage(0), sim.dmg[0] * 2.0), "Catalyst strengthens a shared blend")
	sim.players[0].hp = 50.0
	sim.players[1].hp = 50.0
	for i in 200:
		sim.blend(Vector2.ZERO, 0, 2, 1.0, 3, 1)
	sim._born.clear()
	check(sim.players[1].hp > 80.0 and sim.players[0].hp == 50.0, "Blood Pact heals only its owner")
