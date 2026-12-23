extends "res://tests/check.gd"
## Players, enemies, run flow, picks, revive, joining.


func run() -> void:
	_movement()
	_passives_and_perks()
	_enemies()
	_flow()
	_picks()
	_downed()
	_joining()


func _movement() -> void:
	var sim := arena()
	var p: Sim.Player = sim.players[0]
	var x := p.pos.x
	sim.set_input(0, Vector2(100, 0), Vector2.DOWN, Vector2.ZERO, 0)
	sim.step()
	check(p.pos.x - x < 0.21, "oversized move is clamped")
	sim.set_input(0, Vector2(NAN, 0), Vector2(INF, 1), Vector2(NAN, NAN), 0)
	sim.step()
	check(p.pos.is_finite() and p.aim.is_finite() and p.cursor.is_finite(), "input that is not finite is ignored")
	sim.set_input(0, Vector2.RIGHT, Vector2.DOWN, Vector2.ZERO, 0)
	steps(sim, 400)
	check(p.pos.x < Sim.HALF_X and p.move == Vector2.ZERO, "silent player stops")
	x = p.pos.x
	sim.set_input(0, Vector2.LEFT, Vector2.DOWN, Vector2.ZERO, 16)
	sim.set_input(0, Vector2.LEFT, Vector2.DOWN, Vector2.ZERO, 0)
	sim.step()
	check(p.dash_time > 0.0, "quick tap is not lost")
	sim.hurt_player(p, 10)
	check(p.hp == p.max_hp, "dash is invulnerable")
	steps(sim, 6)
	check(x - p.pos.x > 2.5, "dash covers ground")
	sim.set_input(0, Vector2.LEFT, Vector2.DOWN, Vector2.ZERO, 16)
	sim.step()
	check(p.dash_time <= 0.0, "dash has a cooldown")


func _passives_and_perks() -> void:
	var sim := arena([0, 1, 2, 3, 4, 5])
	var sorceress: Sim.Player = sim.players[0]
	check(is_equal_approx(sim.cooldown(sorceress, 0), 0.405), "Sorceress recharges faster")
	sorceress.passives[Data.Passive.HASTE] = 5
	check(sim.cooldown(sorceress, 0) < 0.28, "Quick Hands")
	sim.players[1].hp = 50.0
	sim.hurt_foe(sim.spawn_foe(0, Vector2(5, 5)), 1e6, 2, 0)
	check(sim.players[1].hp == 51.0 and sim.kills == 1, "Warlock heals from kills")
	sim.players[2].hp = 50.0
	steps(sim, 30)
	check(sim.players[2].hp > 50.5, "Druid regrows")
	sim.resize_shots(0)
	sim.cast(sim.players[3], 0)
	check(is_equal_approx(sim.vel[0].length(), 17.5), "Archer shots fly faster")
	give(sim, 4, 0, Data.Skill.BLIZZARD)
	give(sim, 5, 0, Data.Skill.BLIZZARD)
	sim.cast(sim.players[4], 0)
	sim.cast(sim.players[5], 0)
	check(is_equal_approx(sim.zones[0].radius, sim.zones[1].radius * 1.2), "Alchemist zones are larger")
	sim._echoes.clear()
	for i in 500:
		sim.cast(sim.players[5], 0)
	check(sim._echoes.size() > 25 and sim._echoes.size() < 85, "Chronomancer sometimes casts twice")
	var p: Sim.Player = sim.players[0]
	p.passives = {Data.Passive.WARD: 3, Data.Passive.POWER: 5, Data.Passive.SWIFT: 3, Data.Passive.WIDE: 4}
	sim.hurt_player(p, 10.0)
	check(is_equal_approx(p.max_hp - p.hp, 7.6), "Ward")
	sim.resize_shots(0)
	sim.cast(p, 0)
	check(is_equal_approx(sim.dmg[0], Data.SKILLS[0].dmg * 1.6), "Raw Power")
	give(sim, 0, 0, Data.Skill.CURSE_GROUND)
	sim.clear_world()
	sim.cast(p, 0)
	check(is_equal_approx(sim.zones[0].radius, 2.2 * 1.48), "Wide Magic")
	p.pos = Vector2.ZERO
	sim.set_input(0, Vector2.RIGHT, Vector2.DOWN, Vector2.ZERO, 0)
	sim.step()
	check(is_equal_approx(p.pos.x, 6.0 * 1.24 / 30.0), "Light Feet")


func _enemies() -> void:
	for kind in 5:
		var sim := arena()
		var p: Sim.Player = sim.players[0]
		p.pos = Vector2.ZERO
		var f := sim.spawn_foe(kind, Vector2(3, 0))
		f.hp = 1e6
		var warned := 0
		var hurt_after := -1
		for i in 300:
			if f.state == Sim.WINDUP:
				warned += 1
			sim.step()
			if p.hp < p.max_hp:
				hurt_after = warned
				break
		check(hurt_after >= int(Data.FOES[kind].windup * 30) - 1, "%s warns, then hits a player who stands still (%d)" % [
			Data.FOES[kind].name, hurt_after])
	var guard := arena()
	var f := dummy(guard, Vector2(2, 0), Data.Foe.SHIELD)
	guard.players[0].pos = Vector2(-6, 0)
	f.angle = PI
	shot(guard, Vector2(0, 0), Vector2(8, 0), 0)
	steps(guard, 10)
	check(f.hp == 1e6 and guard.pos.is_empty(), "shield blocks from the front")
	shot(guard, Vector2(4, 0), Vector2(-8, 0), 0)
	steps(guard, 10)
	check(f.hp < 1e6, "shield does not block from behind")
	var split := arena()
	split.hurt_foe(split.spawn_foe(Data.Foe.SPLITTER, Vector2(5, 0)), 1e9, 1, 0)
	steps(split, 1)
	check(split.foes.size() == 3, "splitter splits")
	for kind: int in [Data.Foe.WARDEN, Data.Foe.BELL_KING]:
		var sim := arena()
		var boss := sim.spawn_foe(kind, Vector2(0, -5))
		boss.hp = boss.max_hp
		sim.players[0].max_hp = 1e6
		sim.players[0].hp = 1e6
		var attacks := {}
		var unwarned := false
		var last := Sim.MOVE
		for i in 3000:
			sim.step()
			if boss.state == Sim.ACT:
				attacks[boss.attack] = true
				unwarned = unwarned or last == Sim.MOVE
			last = boss.state
		check(attacks.size() >= (3 if kind == Data.Foe.BELL_KING else 2), "%s uses %d attacks" % [Data.FOES[kind].name, attacks.size()])
		check(not unwarned, "%s always warns" % Data.FOES[kind].name)
	var thorns := arena()
	thorns.players[0].pos = Vector2(-6, 0)
	var runner := thorns.spawn_foe(Data.Foe.RUSHER, Vector2(6, 0))
	runner.hp = 1e6
	runner.cooldown = 0.0
	thorns.add_zone(Data.Shape.WALL, Data.El.NATURE, Vector2.ZERO, PI / 2, 8.0, 99.0, 0.0, 1, 0, Data.Skill.BRAMBLE_WALL)
	steps(thorns, 200)
	check(runner.pos.x > 0.0, "bramble wall blocks foes")


func _flow() -> void:
	var sim := Sim.new(3)
	sim.add_player(0, 0)
	sim.add_player(1, 1)
	check(sim.choose_class(0, 4) and sim.players[0].cls == 4 and sim.players[0].slots[0].skill == Data.Skill.EMBER_FLASK, "class can be changed")
	check(not sim.choose_class(0, 6) and not sim.choose_class(3, 1), "invalid class or player refused")
	sim.set_ready(0, true)
	check(sim.phase == Data.Phase.LOBBY, "waits for everybody")
	sim.remove_player(1)
	check(sim.phase == Data.Phase.PICK, "leaving unblocks the lobby")
	check(not sim.choose_class(0, 1) and not sim.restart(), "no class change or restart during a run")
	check(sim.players[0].picks == 2, "two picks before the first wave")
	for wave in range(1, Data.LAST_WAVE + 1):
		while sim.players[0].picks > 0:
			sim.pick(0, 0, sim.players[0].serial)
		check(sim.pick_timer(0) <= 3.0, "countdown before the fight")
		steps(sim, 92)
		check(sim.phase == Data.Phase.FIGHT and sim.wave == wave, "wave %d starts" % wave)
		check((sim.boss_hp() >= 0.0) == Data.BOSS_WAVES.has(wave), "boss only on boss waves")
		sim.players[0].hp = 10.0
		sim._queue.clear()
		sim.foes.clear()
		sim.step()
		if wave < Data.LAST_WAVE:
			check(sim.phase == Data.Phase.PICK and sim.players[0].picks == (3 if wave == 6 else 2), "picks after wave %d" % wave)
			check(is_equal_approx(sim.players[0].hp, 10.0 + sim.players[0].max_hp * 0.25), "heals a quarter")
	check(sim.phase == Data.Phase.WON, "run is won")
	check(sim.restart() and sim.phase == Data.Phase.LOBBY and sim.players[0].cls == 4 and sim.wave == 0 and sim.players[0].picks == 0
		and sim.players[0].passives.is_empty() and sim.players[0].slots[1].skill == -1, "restart resets the run")


func _picks() -> void:
	for cls in 6:
		for s in 30:
			var sim := Sim.new(s + 1)
			sim.add_player(0, cls)
			sim.set_ready(0, true)
			var skills := 0
			for c in sim.players[0].offer:
				skills += int(c.kind == Data.Card.SKILL)
			if skills < 2:
				check(false, "first offer has two skills")
	var sim := Sim.new(5)
	sim.add_player(0, 0)
	sim.add_player(1, 1)
	sim.set_ready(0, true)
	sim.set_ready(1, true)
	var p: Sim.Player = sim.players[0]
	var serial := p.serial
	check(not sim.pick(0, 3, serial) and not sim.pick(0, -1, serial) and p.picks == 2, "card that was not offered is refused")
	check(not sim.pick(0, 0, serial + 1), "wrong serial refused")
	check(sim.pick(0, 0, serial) and not sim.pick(0, 0, serial) and p.picks == 1, "one click takes one card")
	check(sim.players[1].picks == 2, "picks belong to one player")
	serial = p.serial
	check(sim.reroll(0, serial) and not sim.reroll(0, p.serial), "one reroll per phase")
	check(not sim.pick(0, 0, serial), "click on a rerolled card refused")
	sim.pick(0, 0, p.serial)
	check(not sim.pick(0, 0, p.serial) and p.offer.is_empty() and p.ready, "no picks left")
	steps(sim, 100)
	check(sim.phase == Data.Phase.PICK, "waits for the slower player")
	steps(sim, 30 * 40)
	check(sim.phase == Data.Phase.FIGHT, "absent player cannot hold up the run")
	check(not sim.pick(0, 0, p.serial), "no picks while fighting")
	# Take cards at random until nothing is left, and check that the rules hold all the way.
	for cls in 6:
		var t := Sim.new(cls + 10)
		t.add_player(0, cls)
		t.set_ready(0, true)
		var q: Sim.Player = t.players[0]
		q.passives[Data.Passive.LUCKY] = 2
		q.picks = 200
		var taken := 0
		while q.picks > 0 and not q.offer.is_empty():
			var seen := {}
			for c in q.offer:
				seen["%d %d %d" % [c.kind, c.id, c.slot]] = true
				if c.kind == Data.Card.RUNE and not Data.rune_fits(c.id, Data.SKILLS[q.slots[c.slot].skill].shape):
					check(false, "rune that does nothing offered")
			if seen.size() != q.offer.size():
				check(false, "duplicate cards")
			if q.offer.size() < 3 and taken < 27:
				check(false, "always three cards during a run")
			t.pick(0, t.rng.randi() % q.offer.size(), q.serial)
			taken += 1
		var full := true
		for s in q.slots:
			full = full and s.skill >= 0 and s.level == Data.MAX_LEVEL and s.runes.size() == Data.MAX_RUNES
		check(full and taken > 27, "a full build exists and stays legal (%d picks)" % taken)
	var v := Sim.new(1)
	v.add_player(0, 0)
	v.set_ready(0, true)
	v.players[0].hp = 40
	v.players[0].offer[0] = {"kind": Data.Card.PASSIVE, "id": Data.Passive.VITALITY, "slot": -1}
	v.pick(0, 0, v.players[0].serial)
	check(v.players[0].max_hp == Data.CLASSES[0].hp + 20 and v.players[0].hp == 60, "Thick Blood")


func _downed() -> void:
	var sim := arena([0, 1])
	var a: Sim.Player = sim.players[0]
	var b: Sim.Player = sim.players[1]
	a.pos = Vector2(5, 0)
	b.pos = Vector2(-5, 0)
	sim.hurt_player(a, 1e6)
	check(a.downed and a.hp == 0.0 and sim.phase == Data.Phase.FIGHT, "downed at zero health")
	sim.set_input(0, Vector2.RIGHT, Vector2.DOWN, Vector2.ZERO, 31)
	steps(sim, 90)
	check(a.pos == Vector2(5, 0) and sim.pos.is_empty() and a.downed, "downed player cannot act")
	b.pos = Vector2(5.5, 0)
	steps(sim, 60)
	check(a.downed and a.revive > 0.5, "revive takes time")
	steps(sim, 20)
	check(not a.downed and is_equal_approx(a.hp, a.max_hp * 0.4), "revived at 40%")
	b.passives[Data.Passive.MEDIC] = 2
	a.safe = 0.0
	sim.hurt_player(a, 1e6)
	steps(sim, 45)
	check(not a.downed, "Field Medic revives faster")
	a.safe = 0.0
	sim.hurt_player(a, 1e6)
	sim.hurt_player(b, 1e6)
	check(sim.phase == Data.Phase.LOST, "all down means lost, even with self-revive unused")
	sim = arena([2])
	a = sim.players[0]
	sim.hurt_player(a, 1e6)
	steps(sim, 80)
	check(a.downed and sim.phase == Data.Phase.FIGHT, "alone: down, not lost")
	steps(sim, 12)
	check(not a.downed, "alone: gets up once")
	a.safe = 0.0
	sim.hurt_player(a, 1e6)
	check(sim.phase == Data.Phase.LOST, "alone: second time is lost")
	sim = arena([0, 1])
	sim.players[0].self_revive = false
	sim.hurt_player(sim.players[0], 1e6)
	sim.remove_player(1)
	sim.step()
	check(sim.phase == Data.Phase.LOST, "last standing player leaving ends the run")


func _joining() -> void:
	var sim := Sim.new(4)
	sim.add_player(0, 0)
	sim.set_ready(0, true)
	while sim.players[0].picks > 0:
		sim.pick(0, 0, sim.players[0].serial)
	steps(sim, 95)
	sim.add_player(1, 3, 77)
	var g: Sim.Player = sim.players[1]
	check(g.slots[0].skill == Data.Skill.ARCANE_VOLLEY and g.picks == 2 and g.offer.is_empty(), "joins with starter and pending picks")
	sim._queue.clear()
	sim.foes.clear()
	sim.step()
	check(sim.phase == Data.Phase.PICK and g.picks == 4 and sim.players[0].picks == 2, "catches up in the next pick")
	sim.pick(1, 0, g.serial)
	sim.remove_player(1)
	sim.add_player(2, 0, 77)
	check(sim.players[2] == g and g.slot == 2 and g.cls == 3 and g.picks == 3 and g.offer.size() == 3, "returning player keeps the build")
	sim.add_player(1, 5, 78)
	check(sim.players[1].cls == 5 and sim.players[1].picks == 4, "another guest starts fresh")
	sim.remove_player(2)
	while sim.phase == Data.Phase.PICK:
		sim.step()
	sim.add_player(2, 0, 77)
	check(sim.players[2].picks == 3 and sim.phase == Data.Phase.FIGHT, "missed picks wait for the next phase")
