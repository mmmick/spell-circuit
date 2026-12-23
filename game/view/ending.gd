extends Control
## Win and loss screen with the numbers of the run.

signal restarted

const Data := preload("res://data.gd")
const Kit := preload("res://view/ui_kit.gd")

var _col := Kit.column(12)
var _seen := ""


func _ready() -> void:
	Kit.fill(self)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.005, 0.02, 0.6)
	Kit.fill(shade)
	add_child(shade)
	var center := CenterContainer.new()
	Kit.fill(center)
	add_child(center)
	var p := Kit.panel(Kit.INK, Kit.EDGE, 28)
	p.custom_minimum_size.x = 620
	p.add_child(_col)
	center.add_child(p)


## The next result is a new one, even if it looks alike.
func forget() -> void:
	_seen = ""


## seconds: fight and pick time seen by this player.
func refresh(snap: Dictionary, map: Dictionary, builds: Dictionary, own: int, is_host: bool, seconds: float) -> void:
	var key := "%s %s %s %s" % [snap.phase, is_host, snap.players.keys(), builds.keys()]
	if key == _seen:
		return
	_seen = key
	var won: bool = snap.phase == Data.Phase.WON
	Kit.clear(_col)
	_col.add_child(Kit.outlined("THE BELL IS SILENT" if won else "THE DARK TAKES YOU", 42, Kit.GOLD if won else Color(0.72, 0.68, 0.86), true))
	var how := "All %d waves beaten" % Data.LAST_WAVE if won else "You fell on wave %d of %d" % [snap.wave, Data.LAST_WAVE]
	if map.get("mode", 0) == Data.Mode.DUNGEON:
		how = "All %d floors cleared" % Data.FLOORS.size() if won else "You fell on floor %d of %d, %s" % [map.floor + 1, Data.FLOORS.size(), Data.FLOORS[map.floor].name]
	_col.add_child(Kit.label(how, 18, Kit.TEXT, true))
	var numbers := Kit.row(44)
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	for n: Array in [[str(snap.kills), "Kills"], [str(snap.blends), "Blends"], ["%d:%02d" % [int(seconds) / 60, int(seconds) % 60], "Time"]]:
		var c := Kit.column(0)
		c.add_child(Kit.label(n[0], 34, Kit.GOLD, true))
		c.add_child(Kit.label(n[1], 14, Kit.DIM, true))
		numbers.add_child(c)
	_col.add_child(numbers)
	var slots: Array = snap.players.keys()
	slots.sort()
	for slot: int in slots:
		var line := Kit.row(12)
		line.add_child(Kit.class_icon(snap.players[slot].cls, 40))
		var n := Kit.label(Data.CLASSES[snap.players[slot].cls].name + (" (you)" if slot == own else ""), 16)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(n)
		if builds.has(slot):
			line.add_child(Kit.build_row(builds[slot], 38))
		_col.add_child(line)
	if is_host:
		var b := Kit.button("Back to the lobby", func() -> void: restarted.emit(), 20)
		b.custom_minimum_size.y = 46
		_col.add_child(b)
	else:
		_col.add_child(Kit.label("Waiting for the host to start again", 15, Kit.DIM, true))
