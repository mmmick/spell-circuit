extends Control
## Class choice, players and ready state.

signal class_chosen(cls: int)
signal ready_toggled
signal copy_link
signal mode_chosen(mode: int)

const Data := preload("res://data.gd")
const Kit := preload("res://view/ui_kit.gd")

var _cards: Array[PanelContainer] = []
var _players := Kit.column(6)
var _hint := Kit.label("", 14, Kit.DIM, true)
var _ready_button: Button
var _copy: Button
var _modes: Array[Button] = []
var _about := Kit.wrap("", 13, Kit.DIM, 240)
var _seen := ""


func _ready() -> void:
	Kit.fill(self)
	var title := Kit.column(0)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.offset_top = 22
	title.add_child(Kit.outlined("SPELL CIRCUIT", 52, Kit.GOLD, true))
	title.add_child(Kit.outlined("When two spells touch, they become something new", 16, Kit.TEXT, true))
	add_child(title)

	var help := Kit.panel(Kit.INK_SOFT)
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	help.grow_vertical = Control.GROW_DIRECTION_BOTH
	help.offset_left = 20
	help.offset_top = -70
	help.offset_bottom = -70
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 5)
	for h: Array in [["WASD", "Move"], ["Mouse", "Aim"], ["LMB, RMB, Q, E", "Cast, hold to repeat"], ["Space", "Dash through danger"], ["Stand near", "Revive a fallen ally"], ["Esc", "Settings"]]:
		grid.add_child(Kit.label(h[0], 14, Kit.GOLD))
		grid.add_child(Kit.label(h[1], 14))
	help.add_child(grid)
	add_child(help)

	var side := Kit.panel(Kit.INK_SOFT)
	side.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.grow_vertical = Control.GROW_DIRECTION_BOTH
	side.offset_right = -20
	side.offset_top = -70
	side.offset_bottom = -70
	side.custom_minimum_size.x = 270
	var col := Kit.column(10)
	var modes := Kit.row(8)
	for m: Array in [[Data.Mode.DUNGEON, "Dungeon"], [Data.Mode.ARENA, "Arena"]]:
		var b := Kit.button(m[1], func() -> void: mode_chosen.emit(m[0]), 16)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("mode", m[0])
		modes.add_child(b)
		_modes.append(b)
	col.add_child(modes)
	col.add_child(_about)
	col.add_child(_players)
	_copy = Kit.button("Copy invite link", func() -> void:
		copy_link.emit()
		_copy.text = "Link copied")
	col.add_child(_copy)
	_ready_button = Kit.button("Ready", func() -> void: ready_toggled.emit(), 20)
	_ready_button.custom_minimum_size.y = 46
	col.add_child(_ready_button)
	col.add_child(_hint)
	side.add_child(col)
	add_child(side)

	var cards := Kit.row(10)
	cards.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	cards.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cards.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cards.offset_bottom = -20
	for i in Data.CLASSES.size():
		cards.add_child(_card(i))
	add_child(cards)


func _card(i: int) -> PanelContainer:
	var c: Dictionary = Data.CLASSES[i]
	var p := Kit.panel(Kit.INK, Kit.EDGE, 10)
	p.custom_minimum_size = Vector2(196, 0)
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var col := Kit.column(5)
	var head := Kit.row(8)
	head.add_child(Kit.class_icon(i, 44))
	var names := Kit.column(0)
	names.add_child(Kit.label(c.name, 17))
	names.add_child(Kit.label("%d health" % c.hp, 13, Kit.DIM))
	head.add_child(names)
	col.add_child(head)
	var perk := Kit.wrap(c.perk, 13, Kit.TEXT, 172)
	perk.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	perk.custom_minimum_size.y = 38
	col.add_child(perk)
	var s: Dictionary = Data.SKILLS[c.skill]
	var starter := Kit.row(6)
	starter.add_child(Kit.skill_icon(c.skill, 28))
	var what := Kit.column(0)
	what.add_child(Kit.label(s.name, 13, Data.COLORS[s.el].lightened(0.15)))
	what.add_child(Kit.label("Starts with", 11, Kit.DIM))
	what.move_child(what.get_child(1), 0)
	starter.add_child(what)
	col.add_child(starter)
	p.add_child(col)
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			class_chosen.emit(i))
	p.mouse_entered.connect(func() -> void: p.modulate = Color(1.2, 1.2, 1.25))
	p.mouse_exited.connect(func() -> void: p.modulate = Color.WHITE)
	_cards.append(p)
	return p


func refresh(players: Dictionary, own: int, online: bool, cls: int, timer: int, mode: int, is_host: bool) -> void:
	_copy.visible = online
	var key := "%s %d %d %d %d %s" % [online, own, cls, timer, mode, is_host]
	for slot: int in players:
		key += " %d:%d:%s" % [slot, players[slot].cls, players[slot].ready]
	if key == _seen:
		return
	_seen = key
	for i in _cards.size():
		var on := i == cls
		_cards[i].add_theme_stylebox_override("panel", Kit.box(Kit.RAISED if on else Kit.INK, Kit.GOLD if on else Kit.EDGE, 3 if on else 2, 9 if on else 10))
	for b in _modes:
		var on: bool = b.get_meta("mode") == mode
		b.disabled = not is_host and not on
		b.add_theme_color_override("font_color", Kit.GOLD if on else Kit.DIM)
		b.add_theme_stylebox_override("normal", Kit.box(Kit.RAISED, Kit.GOLD if on else Kit.EDGE, 2, 7))
	_about.text = ("%d random floors, a boss on each. 20 to 30 minutes" % Data.FLOORS.size() if mode == Data.Mode.DUNGEON
		else "%d waves in one hall. About 15 minutes" % Data.LAST_WAVE) + ("" if is_host else ". The host chooses")
	Kit.clear(_players)
	_players.add_child(Kit.label("Players %d of 4" % players.size(), 16, Kit.GOLD))
	var waiting := 0
	var me_ready := false
	for slot in 4:
		var line := Kit.row(8)
		if players.has(slot):
			var p: Dictionary = players[slot]
			line.add_child(Kit.class_icon(p.cls, 26))
			var n := Kit.label("%s%s" % [Data.CLASSES[p.cls].name, " (you)" if slot == own else ""], 15)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(n)
			line.add_child(Kit.label("Ready" if p.ready else "...", 14, Kit.GOOD if p.ready else Kit.DIM))
			waiting += int(not p.ready)
			if slot == own:
				me_ready = p.ready
		else:
			var empty := Kit.label("Empty", 14, Color(0.4, 0.37, 0.45))
			empty.custom_minimum_size.y = 26
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(empty)
		_players.add_child(line)
	_ready_button.text = "Not ready" if me_ready else "Ready"
	_ready_button.disabled = own < 0
	if timer > 0 and waiting > 0:
		_hint.text = "Starts in %d s, ready or not" % timer
	elif me_ready and waiting > 0:
		_hint.text = "Waiting for %d more" % waiting
	else:
		_hint.text = "The run starts when everyone is ready"
