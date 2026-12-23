extends RefCounted
## Shared look of all screens.

const Data := preload("res://data.gd")
const Assets := preload("res://view/assets.gd")

const INK := Color(0.045, 0.035, 0.07, 0.94)
const INK_SOFT := Color(0.045, 0.035, 0.07, 0.72)
const RAISED := Color(0.11, 0.09, 0.16, 0.97)
const EDGE := Color(0.36, 0.29, 0.42)
const GOLD := Color(0.93, 0.76, 0.45)
const TEXT := Color(0.93, 0.9, 0.86)
const DIM := Color(0.66, 0.62, 0.7)
const GOOD := Color(0.45, 0.95, 0.55)
const KEYS := ["LMB", "RMB", "Q", "E"]


static func theme() -> Theme:
	var t := Theme.new()
	var font := FontVariation.new()
	var base := ThemeDB.fallback_font as FontFile
	if base:  # even letter spacing at every window size
		base.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER
		base.hinting = TextServer.HINTING_NONE
		base.keep_rounding_remainders = false
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.35
	t.default_font = font
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	for state: Array in [["normal", RAISED, EDGE], ["hover", Color(0.19, 0.15, 0.26), GOLD], ["pressed", Color(0.07, 0.05, 0.1), GOLD], ["disabled", Color(0.07, 0.06, 0.09, 0.8), Color(0.2, 0.18, 0.24)]]:
		var b := box(state[1], state[2], 2)
		b.content_margin_left = 14
		b.content_margin_right = 14
		b.content_margin_top = 7
		b.content_margin_bottom = 7
		t.set_stylebox(state[0], "Button", b)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.42, 0.48))
	var groove := box(Color(0.02, 0.015, 0.03), EDGE, 1)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", box(GOLD.darkened(0.45), EDGE, 1))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD.darkened(0.25), EDGE, 1))
	return t


static func box(fill: Color, edge: Color, width: int, margin := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_content_margin_all(margin)
	s.anti_aliasing = false
	return s


static func panel(fill := INK, edge := EDGE, margin := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(fill, edge, 2, margin))
	return p


static func label(text: String, size := 15, color := TEXT, center := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func outlined(text: String, size: int, color := TEXT, center := false) -> Label:
	var l := label(text, size, color, center)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.03))
	l.add_theme_constant_override("outline_size", maxi(5, size / 4))
	return l


static func wrap(text: String, size: int, color: Color, width: float) -> Label:
	var l := label(text, size, color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l


static func column(gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func row(gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func button(text: String, action: Callable, size := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(action)
	return b


## Icon, or a coloured tile with a letter while the file is missing.
static func icon(name: String, letter: String, color: Color, size: float) -> Control:
	var texture := Assets.icon(name)
	if texture:
		var t := TextureRect.new()
		t.texture = texture
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		t.custom_minimum_size = Vector2(size, size)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return t
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color.darkened(0.65), color, 2))
	p.custom_minimum_size = Vector2(size, size)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(letter, int(size * 0.5), color.lightened(0.3), true)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func skill_icon(skill: int, size: float) -> Control:
	var s: Dictionary = Data.SKILLS[skill]
	return icon("skill_" + s.id, s.name.left(1), Data.COLORS[s.el], size)


static func rune_icon(rune: int, size: float) -> Control:
	var r: Dictionary = Data.RUNES[rune]
	return icon("rune_" + r.id, r.name.left(1), GOLD, size)


static func passive_icon(id: int, size: float) -> Control:
	var p: Dictionary = Data.PASSIVES[id]
	return icon("passive_" + p.id, p.name.left(1), Color(0.6, 0.75, 0.8), size)


static func class_icon(cls: int, size: float) -> Control:
	var c: Dictionary = Data.CLASSES[cls]
	return icon("class_" + c.id, c.name.left(1), c.color.lightened(0.2), size)


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func fill(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Skills that every player owns, drawn small with level and runes.
static func build_row(build: Dictionary, size: float) -> HBoxContainer:
	var r := row(6)
	for i in Data.SLOTS:
		var s: Dictionary = build.slots[i]
		var cell := column(2)
		if s.skill < 0:
			var empty := PanelContainer.new()
			empty.add_theme_stylebox_override("panel", box(Color(0.03, 0.025, 0.05, 0.8), Color(0.2, 0.17, 0.24), 1))
			empty.custom_minimum_size = Vector2(size, size)
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(empty)
		else:
			cell.add_child(skill_icon(s.skill, size))
			var info := row(2)
			info.alignment = BoxContainer.ALIGNMENT_CENTER
			info.add_child(label("Lv %d" % s.level, 11, DIM))
			for rune: int in s.runes:
				info.add_child(rune_icon(rune, 16))
			cell.add_child(info)
		r.add_child(cell)
	return r
