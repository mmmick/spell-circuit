extends Control
## Upgrade choice between fights.

signal picked(index: int)
signal rerolled
signal hovered

const Data := preload("res://data.gd")
const Kit := preload("res://view/ui_kit.gd")
const SHAPES := ["Bolts", "Orb", "Area", "Wall", "Prism", "Beam", "Meteor", "Orbiting"]

var _title := Kit.outlined("", 32, Kit.GOLD, true)
var _sub := Kit.outlined("", 17, Kit.TEXT, true)
var _timer := ColorRect.new()
var _timer_back := ColorRect.new()
var _cards := Kit.row(22)
var _reroll: Button
var _own := Kit.column(6)
var _others := Kit.column(6)
var _seen := ""


func _ready() -> void:
	Kit.fill(self)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.005, 0.02, 0.62)
	Kit.fill(shade)
	add_child(shade)
	var center := CenterContainer.new()
	Kit.fill(center)
	add_child(center)
	var col := Kit.column(12)
	center.add_child(col)
	col.add_child(_title)
	col.add_child(_sub)
	_timer_back.color = Color(0.12, 0.1, 0.17)
	_timer_back.custom_minimum_size = Vector2(420, 6)
	_timer_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_timer_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer.color = Kit.GOLD
	_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer.size = Vector2(420, 6)
	_timer_back.add_child(_timer)
	col.add_child(_timer_back)
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.custom_minimum_size.y = 372
	col.add_child(_cards)
	_reroll = Kit.button("", func() -> void: rerolled.emit(), 17)
	_reroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_reroll)
	var foot := Kit.row(48)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.custom_minimum_size.y = 96
	foot.add_child(_own)
	foot.add_child(_others)
	col.add_child(foot)


func arm(on: bool) -> void:
	_cards.modulate.a = 1.0 if on else 0.55


func refresh(snap: Dictionary, map: Dictionary, builds: Dictionary, own: int) -> void:
	var left: float = snap.timer
	_timer.size.x = 420.0 * clampf(left / 30.0, 0.0, 1.0)
	_timer.color = Kit.GOLD if left > 8.0 else Color(1.0, 0.95, 0.85)
	if not builds.has(own):
		return
	var b: Dictionary = builds[own]
	var waiting: Array[int] = []
	for slot: int in builds:
		if builds[slot].picks > 0 and snap.players.has(slot):
			waiting.append(slot)
	waiting.sort()
	_sub.text = "%d %s left    %d s" % [b.picks, "pick" if b.picks == 1 else "picks", ceili(left)] if b.picks > 0 else \
		("Going on in %d s" % ceili(left) if waiting.is_empty() else "Waiting for the others    %d s" % ceili(left))
	var key := var_to_str([b, waiting, snap.wave])
	if key == _seen:
		return
	_seen = key
	_title.text = "Choose your power" if b.picks > 0 else ("Onward" if map.get("mode", 0) == Data.Mode.DUNGEON else "Wave %d is next" % (snap.wave + 1))
	Kit.clear(_cards)
	if b.picks > 0:
		for i in b.offer.size():
			_cards.add_child(_card(i, b.offer[i], b))
	_reroll.visible = b.picks > 0
	_reroll.text = "[R] New cards   %d left" % b.rerolls
	_reroll.disabled = b.rerolls <= 0
	Kit.clear(_own)
	_own.add_child(Kit.label("Your spells", 13, Kit.DIM))
	var mine := Kit.row(18)
	mine.add_child(Kit.build_row(b, 44))
	if not b.passives.is_empty():
		var passives := Kit.row(8)
		for id: int in b.passives:
			var cell := Kit.column(2)
			cell.add_child(Kit.passive_icon(id, 32))
			cell.add_child(Kit.label("x%d" % b.passives[id], 11, Kit.DIM, true))
			passives.add_child(cell)
		mine.add_child(passives)
	_own.add_child(mine)
	Kit.clear(_others)
	_others.visible = snap.players.size() > 1
	_others.add_child(Kit.label("Still choosing" if not waiting.is_empty() else "Everyone is done", 13, Kit.DIM))
	var line := Kit.row(8)
	for slot in waiting:
		var cell := Kit.column(2)
		cell.add_child(Kit.class_icon(snap.players[slot].cls, 36))
		cell.add_child(Kit.label("You" if slot == own else "P%d" % (slot + 1), 11, Kit.DIM, true))
		line.add_child(cell)
	_others.add_child(line)


static func _level_text(s: Dictionary, level: int) -> String:
	var lines: Array[String] = []
	if s.dmg > 0:
		var now: float = s.dmg * (1.0 + Data.LEVEL_DAMAGE * (level - 1))
		lines.append("Damage %s to %s" % [String.num(now, 1), String.num(now + s.dmg * Data.LEVEL_DAMAGE, 1)])
	if s.shape in [Data.Shape.BOLT, Data.Shape.WISP, Data.Shape.PRISM] and (level == 2 or level == 4):
		lines.append("One more projectile")
	if s.shape == Data.Shape.PRISM:
		lines.append("%d%% stronger eruptions" % roundi(Data.LEVEL_DAMAGE * 100))
	if s.shape != Data.Shape.BOLT and s.shape != Data.Shape.WISP:
		lines.append("%d%% larger" % roundi(Data.LEVEL_AREA * 100))
	return "\n".join(lines)


func _card(i: int, card: Dictionary, build: Dictionary) -> PanelContainer:
	var kind := ""
	var name_ := ""
	var change := ""
	var text := ""
	var color := Kit.GOLD
	var art: Control
	var detail := ""
	match int(card.kind):
		Data.Card.SKILL:
			var s: Dictionary = Data.SKILLS[card.id]
			kind = "NEW SPELL"
			name_ = s.name
			color = Data.COLORS[s.el]
			art = Kit.skill_icon(card.id, 112)
			var slot := 0
			while slot < Data.SLOTS - 1 and build.slots[slot].skill >= 0:
				slot += 1
			change = "Cast with %s" % Kit.KEYS[slot]
			text = s.desc
			detail = "%s, %s, every %s s" % [Data.EL_NAMES[s.el], SHAPES[s.shape].to_lower(), str(s.cd)]
		Data.Card.LEVEL:
			var s: Dictionary = Data.SKILLS[card.id]
			var level: int = build.slots[card.slot].level if card.slot >= 0 else 1
			kind = "UPGRADE"
			name_ = s.name
			color = Data.COLORS[s.el]
			art = Kit.skill_icon(card.id, 112)
			change = "Level %d to %d" % [level, level + 1]
			text = _level_text(s, level)
			detail = "%s spell on %s" % [Data.EL_NAMES[s.el], Kit.KEYS[maxi(card.slot, 0)]]
		Data.Card.RUNE:
			var r: Dictionary = Data.RUNES[card.id]
			var skill: int = build.slots[card.slot].skill if card.slot >= 0 else -1
			kind = "RUNE"
			name_ = r.name
			art = Kit.rune_icon(card.id, 112)
			if skill >= 0:
				var s: Dictionary = Data.SKILLS[skill]
				color = Data.COLORS[s.el]
				change = "Added to %s" % s.name
				detail = "Rune %d of %d on %s" % [build.slots[card.slot].runes.size() + 1, Data.MAX_RUNES, Kit.KEYS[card.slot]]
			text = r.desc
		Data.Card.PASSIVE:
			var p: Dictionary = Data.PASSIVES[card.id]
			var have: int = build.passives.get(card.id, 0)
			kind = "PASSIVE"
			name_ = p.name
			color = Color(0.72, 0.8, 0.86)
			art = Kit.passive_icon(card.id, 112)
			change = "New" if have == 0 else "%d to %d" % [have, have + 1]
			text = p.desc
			detail = "%d of %d taken" % [have, p.max]
	var p := PanelContainer.new()
	var normal := Kit.box(Kit.INK, color.darkened(0.25), 3, 16)
	var hot := Kit.box(Kit.RAISED, color.lightened(0.25), 5, 14)
	p.add_theme_stylebox_override("panel", normal)
	p.custom_minimum_size = Vector2(286, 372)
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var col := Kit.column(8)
	var head := Kit.row(8)
	head.add_child(Kit.label(kind, 14, color.lightened(0.15)))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(gap)
	head.add_child(Kit.label("[%d]" % (i + 1), 16, Kit.DIM))
	col.add_child(head)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(art)
	col.add_child(Kit.label(name_, 24, Kit.TEXT, true))
	col.add_child(Kit.wrap(change, 18, color.lightened(0.2), 248))
	var body := Kit.wrap(text, 15, Kit.TEXT, 248)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	col.add_child(Kit.wrap(detail, 13, Kit.DIM, 248))
	p.add_child(col)
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(i))
	p.mouse_entered.connect(func() -> void:
		p.add_theme_stylebox_override("panel", hot)
		hovered.emit())
	p.mouse_exited.connect(func() -> void: p.add_theme_stylebox_override("panel", normal))
	return p
