extends "res://tests/check.gd"
## Nobody may hold up a run forever, and returning players must be able to play.


func run() -> void:
	var sim := Sim.new(1)
	sim.add_player(0, 0)
	sim.add_player(1, 1)
	steps(sim, 30 * 60)
	check(sim.phase == Data.Phase.LOBBY, "lobby waits for the host")
	sim.set_ready(0, true)
	steps(sim, 30 * 29)
	check(sim.phase == Data.Phase.LOBBY and sim.pick_timer(1) > 0.0, "lobby counts down")
	steps(sim, 60)
	check(sim.phase == Data.Phase.PICK, "idle guest does not block the lobby")

	sim.players[1].picks = 26
	var time := 0.0
	while sim.phase == Data.Phase.PICK and time < 300.0:
		sim.step()
		time += Sim.DT
		# A slow player who does choose, every 25 seconds.
		if fmod(time, 25.0) < Sim.DT:
			sim.pick(1, 0, sim.players[1].serial)
	check(time < 125.0, "slow late joiner holds up the others for %d s" % time)

	for phase: int in [Data.Phase.FIGHT, Data.Phase.PICK]:
		sim = arena([0])
		sim.add_player(1, 1, 77)
		sim.players[1].downed = true
		sim.players[1].hp = 0.0
		sim.remove_player(1)
		sim.players[0].downed = true
		sim.phase = phase
		sim.add_player(1, 1, 77)
		check(not sim.players[1].downed and sim.players[1].hp > 0.0, "downed player returns standing")
		sim.step()
		check(sim.phase != Data.Phase.LOST, "the return does not end the run")

	sim = Sim.new(1)
	sim.add_player(0, 0)
	sim.stress = true
	sim.phase = Data.Phase.LOST
	sim.restart()
	check(not sim.stress, "restart ends the load test")
	for i in 200:
		for c in Cards.offer(sim.players[0].slots, {}, 0, false, sim.rng, true):
			if c.kind == Data.Card.PASSIVE and c.id == Data.Passive.MEDIC:
				check(false, "Field Medic offered to a lone player")
