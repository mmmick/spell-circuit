extends Control
## Small settings panel. Values are kept in user://settings.cfg.

signal changed

const Kit := preload("res://view/ui_kit.gd")
const PATH := "user://settings.cfg"

var values := {"master": 0.8, "music": 0.6, "shake": 1.0}
var _dirty := false


func _ready() -> void:
	visible = false
	Kit.fill(self)
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for k: String in values:
			var v: Variant = file.get_value("settings", k, values[k])
			if v is float or v is int:
				values[k] = clampf(v, 0.0, 1.0)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			toggle())
	add_child(shade)
	var center := CenterContainer.new()
	Kit.fill(center)
	add_child(center)
	var p := Kit.panel(Kit.INK, Kit.GOLD.darkened(0.3), 24)
	var col := Kit.column(14)
	col.add_child(Kit.label("Settings", 26, Kit.GOLD, true))
	for s: Array in [["master", "Volume"], ["music", "Music"], ["shake", "Screen shake"]]:
		var row := Kit.row(16)
		var l := Kit.label(s[1], 16)
		l.custom_minimum_size.x = 120
		row.add_child(l)
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = values[s[0]]
		slider.custom_minimum_size = Vector2(230, 26)
		slider.focus_mode = Control.FOCUS_NONE
		row.add_child(slider)
		var number := Kit.label("%d%%" % roundi(values[s[0]] * 100), 15, Kit.DIM)
		number.custom_minimum_size.x = 48
		row.add_child(number)
		slider.value_changed.connect(func(v: float) -> void:
			values[s[0]] = v
			number.text = "%d%%" % roundi(v * 100)
			_dirty = true
			changed.emit())
		col.add_child(row)
	col.add_child(Kit.label("The game keeps running while this is open", 13, Kit.DIM, true))
	col.add_child(Kit.button("Close", toggle, 17))
	p.add_child(col)
	center.add_child(p)


func toggle() -> void:
	visible = not visible
	if not visible and _dirty:
		_dirty = false
		var file := ConfigFile.new()
		for k: String in values:
			file.set_value("settings", k, values[k])
		file.save(PATH)
