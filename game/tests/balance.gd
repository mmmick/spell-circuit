extends SceneTree
## Balance report from bots playing whole runs.
## godot --headless --path game --script res://tests/balance.gd -- players=1 seeds=6 class=-1 first=1
## class -1 plays every class in turn as player 1; other players take random classes.

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")
const Bot := preload("res://tests/bot.gd")


func _init() -> void:
	var o := {"players": 1, "seeds": 6, "class": -1, "first": 1}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and o.has(kv[0]):
			o[kv[0]] = int(kv[1])
	var classes := range(Data.CLASSES.size()) if o["class"] < 0 else [o["class"]]
	for cls: int in classes:
		var wins := 0
		var waves: Array[int] = []
		var minutes := 0.0
		var fight := 0.0
		var blends := 0
		var late := 0.0
		var step_ms := 0.0
		var spent := PackedFloat32Array()
		var played := PackedFloat32Array()
		spent.resize(Data.LAST_WAVE + 1)
		played.resize(Data.LAST_WAVE + 1)
		for s in o.seeds:
			var r := run(o.players, cls, o.first + s)
			wins += int(r.won)
			waves.append(r.wave)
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
		var times := PackedStringArray()
		for w in range(1, Data.LAST_WAVE + 1):
			times.append("%.0f" % (spent[w] / played[w]) if played[w] > 0 else "-")
		print("      seconds per wave: ", " ".join(times))
	quit()


static func run(players: int, cls: int, seed_: int) -> Dictionary:
	var sim := Sim.new(seed_)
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
	var times := PackedFloat32Array()
	times.resize(Data.LAST_WAVE + 1)
	while sim.phase != Data.Phase.WON and sim.phase != Data.Phase.LOST and steps < 30 * 60 * 40:
		for b in bots:
			b.think(sim)
		var t := Time.get_ticks_usec()
		sim.step()
		usec += Time.get_ticks_usec() - t
		sim.clear_events()
		steps += 1
		if sim.phase == Data.Phase.FIGHT:
			fight += 1
			times[sim.wave] += Sim.DT
			if sim.wave >= 4:
				if late_from < 0:
					late_from = sim.blends
				late_steps += 1
	return {"won": sim.phase == Data.Phase.WON, "wave": sim.wave, "minutes": steps * Sim.DT / 60.0,
		"fight": fight * Sim.DT / 60.0, "blends": sim.blends, "kills": sim.kills, "ms": usec / 1000.0 / steps,
		"times": times, "mid_rate": (sim.blends - late_from) / (late_steps * Sim.DT / 60.0) if late_steps > 90 else 0.0}
