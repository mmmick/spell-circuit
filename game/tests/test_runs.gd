extends "res://tests/check.gd"
## Bots play whole runs.

const Balance := preload("res://tests/balance.gd")


func run() -> void:
	var waves := 0
	for cls in 6:
		var r: Dictionary = Balance.run(1, cls, 100 + cls)
		waves += r.wave
		check(r.wave >= 2, "solo %s reaches wave %d" % [Data.CLASSES[cls].name, r.wave])
		check(r.kills > 20, "%s kills" % Data.CLASSES[cls].name)
	check(waves / 6.0 >= 5.0, "solo bots get well into the run (%.1f waves)" % (waves / 6.0))
	for players: int in [2, 4]:
		var r: Dictionary = Balance.run(players, players, 7)
		check(r.wave >= 4, "%d players reach wave %d, won: %s" % [players, r.wave, r.won])
		check(r.mid_rate > 60.0, "blends happen all the time (%d per minute)" % r.mid_rate)
