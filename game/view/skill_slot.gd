extends Control
## One skill button on the HUD: icon, key, level, runes and cooldown sweep.

const Data := preload("res://data.gd")
const Kit := preload("res://view/ui_kit.gd")

const SIDE := 64.0

var _art: Control
var _level := Kit.outlined("", 13, Kit.TEXT)
var _runes := Kit.row(2)
var _cover := Control.new()
var _seen := ""
var _cooldown := 0.0
var _color := Kit.EDGE
var _ping := 0.0


func _init(key: String) -> void:
	custom_minimum_size = Vector2(SIDE, SIDE + 20)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.size = Vector2(SIDE, SIDE)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.draw.connect(_draw_cover)
	add_child(_cover)
	_level.position = Vector2(5, SIDE - 21)
	add_child(_level)
	_runes.position = Vector2(SIDE - 38, SIDE - 20)
	_runes.custom_minimum_size.x = 34
	_runes.alignment = BoxContainer.ALIGNMENT_END
	add_child(_runes)
	var k := Kit.outlined(key, 13, Kit.DIM, true)
	k.position = Vector2(0, SIDE + 1)
	k.custom_minimum_size.x = SIDE
	add_child(k)


func refresh(slot: Dictionary, cooldown: float, delta: float) -> void:
	var key := "%d %d %s" % [slot.skill, slot.level, slot.runes]
	if key != _seen:
		_seen = key
		if _art:
			_art.queue_free()
			_art = null
		_level.text = ""
		_color = Color(0.2, 0.17, 0.24)
		Kit.clear(_runes)
		if slot.skill >= 0:
			_art = Kit.skill_icon(slot.skill, SIDE)
			_art.size = Vector2(SIDE, SIDE)
			add_child(_art)
			move_child(_art, 0)
			_level.text = str(slot.level)
			_color = Data.COLORS[Data.SKILLS[slot.skill].el]
			for r: int in slot.runes:
				_runes.add_child(Kit.rune_icon(r, 16))
		queue_redraw()
		_cover.queue_redraw()
	if _cooldown > 0.0 and cooldown <= 0.0:
		_ping = 1.0
	if cooldown != _cooldown or _ping > 0.0:
		_cooldown = cooldown
		_ping = maxf(0.0, _ping - delta * 5.0)
		_cover.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, SIDE, SIDE), Color(0.03, 0.025, 0.05, 0.85))


func _draw_cover() -> void:
	var c := Vector2(SIDE, SIDE) / 2
	if _cooldown > 0.01:
		# Clockwise sweep, cut to the square.
		var points := PackedVector2Array([c])
		var steps := 24
		for i in steps + 1:
			var a := TAU * lerpf(1.0 - _cooldown, 1.0, float(i) / steps) - PI / 2
			var d := Vector2.from_angle(a)
			points.append(c + d * (SIDE / 2) / maxf(absf(d.x), absf(d.y)))
		_cover.draw_colored_polygon(points, Color(0.01, 0.005, 0.02, 0.72))
	_cover.draw_rect(Rect2(1, 1, SIDE - 2, SIDE - 2), _color.lerp(Color.WHITE, _ping) if _cooldown <= 0.01 else _color.darkened(0.5), false, 2.0)
