extends SceneTree
## Base of every test file: override run(), call check().

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")
const Protocol := preload("res://protocol.gd")
const Cards := preload("res://sim/cards.gd")

## A fight in which no wave comes or ends, so that a test decides what is in the room.
class Arena extends "res://sim.gd":
	func _step_spawns() -> void:
		pass

	func _check_fight() -> void:
		_check_lost()


var failed := 0
var passed := 0


func _init() -> void:
	run()
	print("%s: %d passed, %d failed" % [get_script().resource_path.get_file(), passed, failed])
	quit(1 if failed else 0)


func run() -> void:
	pass


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", what)


func arena(classes: Array = [0], seed_: int = 1) -> Sim:
	var sim := Arena.new(seed_)
	for i in classes.size():
		sim.add_player(i, classes[i])
	sim.phase = Data.Phase.FIGHT
	sim.wave = 1
	return sim


## Foe that does nothing and does not die.
func dummy(sim: Sim, at: Vector2, kind: int = Data.Foe.RUSHER) -> Sim.Foe:
	var f := sim.spawn_foe(kind, at)
	f.hp = 1e6
	f.max_hp = 1e6
	f.speed = 0.0
	f.cooldown = 1e6
	return f


func give(sim: Sim, slot: int, index: int, skill: int, runes: Array = [], level: int = 1) -> void:
	sim.players[slot].slots[index] = {"skill": skill, "level": level, "runes": runes}


func steps(sim: Sim, n: int) -> void:
	for i in n:
		sim.step()


func shot(sim: Sim, at: Vector2, v: Vector2, el: int, generation: int = 0, mask: int = 1) -> int:
	return sim.add_shot(at, v, el, Sim.SHOT, 255, generation, 0, 0, 0, mask, 2.0, 10.0, 0.3, 0)
