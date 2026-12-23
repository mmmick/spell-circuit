extends SceneTree
## Balance report from bots playing whole runs.
## godot --headless --path game --script res://tests/balance.gd -- players=1 seeds=6 class=-1 first=1 mode=0
## mode 1 plays the dungeon; "wave" then means rooms cleared.
## class -1 plays every class in turn as player 1; other players take random classes.

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")
const Bot := preload("res://tests/bot.gd")
const MOST := 40


func _init() -> void:
	var o := {"players": 1, "seeds": 6, "class": -1, "first": 1, "mode": 0}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and o.has(kv[0]):
			o[kv[0]] = int(kv[1])
	var classes := range(Data.CLASSES.size()) if o["class"] < 0 else [o["class"]]
	for cls: int in classes:
		var wins := 0
		var waves: Array[int] = []
		var died := PackedStringArray()
		var minutes := 0.0
		var fight := 0.0
		var blends := 0
		var late := 0.0
		var step_ms := 0.0
		var spent := PackedFloat32Array()
		var played := PackedFloat32Array()
		spent.resize(MOST + 1)
		played.resize(MOST + 1)
		for s in o.seeds:
			var r := run(o.players, cls, o.first + s, o.mode)
			wins += int(r.won)
			waves.append(r.wave)
			died.append(r.died if not r.stuck else "STUCK")
			minutes += r.minutes
			fight += r.fight
			blends += r.blends
			late += r.mid_rate
			step_ms = maxf(step_ms, r.ms)
			for w in range(1, r.wave + 1):
				played[w] += 1.0
				spent[w] += r.times[w]
		waves.sort()
		var sum := 0
		for w in waves:
			sum += w
		print("%dp %-13s win %d/%d  wave avg %.1f median %d %s  run %.1f min  wave time %.0f s  blends/min %.0f (wave 4+: %.0f)  step %.2f ms" % [
			o.players, Data.CLASSES[cls].name, wins, o.seeds, float(sum) / waves.size(), waves[waves.size() / 2], waves,
			minutes / o.seeds, fight * 60.0 / sum, blends / maxf(fight, 0.01), late / o.seeds, step_ms])
		if o.mode == 1:
			print("      ended on floor and room kind: ", " ".join(died))
		var times := PackedStringArray()
		for w in range(1, MOST + 1):
			times.append("%.0f" % (spent[w] / played[w]) if played[w] > 0 else "-")
		print("      seconds per wave: ", " ".join(times))
	quit()


static func run(players: int, cls: int, seed_: int, mode: int = 0) -> Dictionary:
	var sim := Sim.new(seed_)
	sim.set_mode(0, mode)
	var bots: Array[Bot] = []
	for i in players:
		var c := cls if i == 0 else (cls + seed_ + i * 2 + 1) % Data.CLASSES.size()
		sim.add_player(i, c)
		bots.append(Bot.new(i, seed_))
	var steps := 0
	var fight := 0
	var late_steps := 0
	var late_from := -1
	var usec := 0
	var cleared := 0
	var last_floor := 0
	var deaths := ""
	var times := PackedFloat32Array()
	times.resize(MOST + 1)
	while sim.phase != Data.Phase.WON and sim.phase != Data.Phase.LOST and steps < 30 * 60 * 40:
		for b in bots:
			b.think(sim)
		var t := Time.get_ticks_usec()
		sim.step()
		usec += Time.get_ticks_usec() - t
		steps += 1
		if sim.phase == Data.Phase.PICK and mode == Data.Mode.DUNGEON and sim.events.any(func(e: Array) -> bool: return e[0] == Data.Ev.CLEAR):
			cleared += 1
		if sim.phase == Data.Phase.FIGHT:
			fight += 1
			var at := sim.wave
			if mode == Data.Mode.DUNGEON:
				at = mini(cleared + 1, MOST)
				if sim.events.any(func(e: Array) -> bool: return e[0] == Data.Ev.CLEAR):
					cleared += 1
				last_floor = sim.wave
			times[at] += Sim.DT
			if at >= 4:
				if late_from < 0:
					late_from = sim.blends
				late_steps += 1
		sim.clear_events()
	if mode == Data.Mode.DUNGEON and sim.phase == Data.Phase.LOST:
		deaths = "%d%s" % [last_floor, "SFETHB"[sim.rooms[sim.here].kind]]
	return {"won": sim.phase == Data.Phase.WON, "floor": sim.wave, "died": deaths, "stuck": sim.phase == Data.Phase.FIGHT, "wave": cleared + 1 if mode == Data.Mode.DUNGEON else sim.wave, "minutes": steps * Sim.DT / 60.0,
		"fight": fight * Sim.DT / 60.0, "blends": sim.blends, "kills": sim.kills, "ms": usec / 1000.0 / steps,
		"times": times, "mid_rate": (sim.blends - late_from) / (late_steps * Sim.DT / 60.0) if late_steps > 90 else 0.0}
