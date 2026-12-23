extends "res://tests/check.gd"
## Worst case: every cap full, all the time.


func run() -> void:
	var sim := Sim.new(2)
	for slot in 4:
		sim.add_player(slot, slot)
		give(sim, slot, 1, Data.Skill.VOID_ORB, [0, 2], 5)
		give(sim, slot, 2, Data.Skill.ARCANE_RAY, [0, 1], 5)
		give(sim, slot, 3, Data.Skill.WISPS, [0, 3], 5)
	sim.phase = Data.Phase.FIGHT
	sim.wave = 11
	sim.stress = true
	var times := PackedFloat32Array()
	var pack := 0
	for i in 600:
		for slot in 4:
			sim.set_input(slot, Vector2.RIGHT, Vector2.from_angle(i * 0.1 + slot), Vector2(slot, 0), 15)
		var t := Time.get_ticks_usec()
		sim.step()
		times.append((Time.get_ticks_usec() - t) / 1000.0)
		if i % 2 == 0:
			t = Time.get_ticks_usec()
			Protocol.decode_snapshot(Protocol.snapshot(sim, i))
			pack += Time.get_ticks_usec() - t
			sim.clear_events()
	check(sim.phase == Data.Phase.FIGHT and sim.players[0].hp == sim.players[0].max_hp, "stress hurts nobody")
	sim._queue.clear()
	sim.foes.clear()
	sim._check_fight()
	check(sim.phase == Data.Phase.FIGHT, "stress never ends the wave")
	var sum := 0.0
	for t in times:
		sum += t
	times.sort()
	print("all caps full: step average %.2f ms, 95%% under %.2f ms, longest %.2f ms; snapshot packed and read in %.2f ms" % [
		sum / 600.0, times[570], times[599], pack / 300.0 / 1000.0])
	check(sum / 600.0 < 3.0, "average step under 3 ms")
