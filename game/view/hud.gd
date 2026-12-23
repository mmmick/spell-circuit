extends Control
## Everything on screen during a fight.

const Data := preload("res://data.gd")
const Kit := preload("res://view/ui_kit.gd")
const Slot := preload("res://view/skill_slot.gd")
const PixelView := preload("res://view/pixel_view.gd")
const Minimap := preload("res://view/minimap.gd")

const POPUPS := 7
const BAR := Vector2(284, 22)

var _slots: Array[Slot] = []
var _hp := Kit.outlined("", 15, Kit.TEXT, true)
var _bars := Control.new()
var _wave := Kit.outlined("", 22, Kit.GOLD, true)
var _left := Kit.outlined("", 15, Kit.TEXT, true)
var _boss := Kit.outlined("", 20, Kit.TEXT, true)
var _allies := Kit.column(6)
var _banner := Kit.outlined("", 50, Kit.GOLD, true)
var _banner_sub := Kit.outlined("", 20, Kit.TEXT, true)
var _banner_left := 0.0
var _down := Kit.outlined("", 26, Kit.TEXT, true)
var _popups: Array[Label] = []
var _popup_data: Array[Array] = []  # world position, age
var _popup_gap := 0.0
var _popup_seen := {}
var _over := Control.new()
var _hurt := 0.0
var _health := 1.0
var _ghost := 1.0
var _dash := 0.0
var _boss_hp := -1.0
var _boss_ghost := 1.0
var _ally_key := ""
var _ally_bars := {}
var _arrows: Array[Array] = []
var _clock := 0.0
var _me := Vector2.INF
var _minimap := Minimap.new()


func _ready() -> void:
	Kit.fill(self)
	Kit.fill(_over)
	_over.draw.connect(_draw_over)
	add_child(_over)
	for i in POPUPS:
		var l := Kit.outlined("", 16, Kit.TEXT, true)
		l.visible = false
		add_child(l)
		_popups.append(l)
		_popup_data.append([Vector3.ZERO, 1.0])

	var bottom := Kit.column(8)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -8
	_bars.custom_minimum_size = BAR + Vector2(0, 8)
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.draw.connect(_draw_bars)
	_hp.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_bars.add_child(_hp)
	bottom.add_child(_bars)
	var row := Kit.row(9)
	for i in Data.SLOTS:
		var s := Slot.new(Kit.KEYS[i])
		_slots.append(s)
		row.add_child(s)
	bottom.add_child(row)
	add_child(bottom)

	var top := Kit.column(0)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 8
	top.add_child(_wave)
	top.add_child(_left)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	top.add_child(_boss)
	add_child(top)

	add_child(_minimap)
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap.offset_top = 56
	_minimap.offset_right = -10
	_allies.position = Vector2(14, 12)
	add_child(_allies)

	var mid := Kit.column(0)
	mid.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	mid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mid.offset_top = -222
	mid.add_child(_banner)
	mid.add_child(_banner_sub)
	add_child(mid)
	_down.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_down.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_down.offset_top = 120
	add_child(_down)


func banner(text: String, sub := "", color := Kit.GOLD) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_sub.text = sub
	_banner_left = 2.2


func hurt(amount := 1.0) -> void:
	_hurt = maxf(_hurt, amount)


## Name of a blend where it happened. Skipped when too many happen at once.
func popup(key: int, at: Vector2) -> void:
	if _popup_gap > 0.0 or not Data.BLENDS.has(key) or _clock - _popup_seen.get(key, -9.0) < 1.6:
		return
	for i in POPUPS:
		if _popup_data[i][1] >= 1.0:
			_popup_gap = 0.22
			_popup_seen[key] = _clock
			var l := _popups[i]
			l.text = Data.BLENDS[key][0]
			l.add_theme_color_override("font_color", Data.COLORS[Data.BLENDS[key][1]].lightened(0.35))
			l.reset_size()
			_popup_data[i] = [Vector3(at.x, 1.2, at.y), 0.0]
			return


func _hint(snap: Dictionary, map: Dictionary) -> String:
	if not map.cleared:
		return "%d foes left" % snap.foes_left if snap.foes_left != 1 else "1 foe left"
	if snap.exit >= 0:
		return "Leaving in %d s" % ceili(snap.exit_left)
	match int(map.thing):
		Data.Thing.CHEST:
			if not map.used:
				return "Touch the chest: 2 upgrades for everyone"
		Data.Thing.FONT:
			if not map.used:
				return "Touch the font: full health for everyone, once"
		Data.Thing.STAIRS:
			return "Take the stairs down"
	return "Go through a door"


func refresh(delta: float, snap: Dictionary, map: Dictionary, builds: Dictionary, own: int, world: PixelView, positions: Dictionary) -> void:
	_clock += delta
	_popup_gap -= delta
	for i in POPUPS:
		var age: float = minf(_popup_data[i][1] + delta / 0.8, 1.0)
		_popup_data[i][1] = age
		var l := _popups[i]
		l.visible = age < 1.0
		if l.visible:
			l.position = (world.to_canvas(_popup_data[i][0]) - Vector2(l.size.x / 2, 14 + 34 * (1.0 - pow(1.0 - age, 3.0)))).round()
			l.position.y = maxf(l.position.y, 116.0)  # clear of the wave and boss text
			l.modulate.a = minf(1.0, (1.0 - age) * 3.0)
	_hurt = maxf(0.0, _hurt - delta * 2.6)
	_banner_left -= delta
	for l: Label in [_banner, _banner_sub]:
		l.visible = _banner_left > 0.0
		l.modulate.a = clampf(_banner_left * 2.0, 0.0, 1.0)
	_minimap.show_map(map)
	if map.get("mode", 0) == Data.Mode.DUNGEON:
		_wave.text = "Floor %d: %s" % [map.floor + 1, Data.FLOORS[map.floor].name]
		_left.text = _hint(snap, map)
	else:
		_wave.text = "Wave %d of %d" % [snap.wave, Data.LAST_WAVE]
		_left.text = "%d foes left" % snap.foes_left if snap.foes_left != 1 else "1 foe left"
	_boss_hp = snap.boss_hp
	_boss.visible = _boss_hp >= 0.0
	if _boss.visible:
		for f: Dictionary in snap.foes:
			if Data.BOSSES.has(f.kind):
				_boss.text = Data.FOES[f.kind].name
		_boss_ghost = maxf(_boss_hp, move_toward(_boss_ghost, _boss_hp, delta * 0.25))
	else:
		_boss_ghost = 1.0
	if snap.players.has(own):
		_refresh_own(delta, snap.players[own], builds.get(own, {}), snap.players.size() == 1)
	_refresh_allies(snap, own, world, positions)
	_me = world.to_canvas(Vector3(positions[own].x, 2.35, positions[own].y)).round() if positions.has(own) else Vector2.INF
	_bars.queue_redraw()
	_over.queue_redraw()


func _refresh_own(delta: float, p: Dictionary, build: Dictionary, alone: bool) -> void:
	_health = clampf(p.hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
	_ghost = maxf(_health, move_toward(_ghost, _health, delta * 0.6))
	_dash = p.dash
	_hp.text = "%d / %d" % [ceili(p.hp), roundi(p.max_hp)]
	_down.visible = p.downed
	if p.downed:
		_down.text = "Back on your feet soon" if alone else ("An ally is reviving you" if p.revive > 0.0 else "You are down. An ally can revive you")
	if not build.is_empty():
		for i in Data.SLOTS:
			_slots[i].refresh(build.slots[i], p.cds[i], delta)


func _refresh_allies(snap: Dictionary, own: int, world: PixelView, positions: Dictionary) -> void:
	var key := ""
	for slot: int in snap.players:
		if slot != own:
			key += "%d:%d " % [slot, snap.players[slot].cls]
	if key != _ally_key:
		_ally_key = key
		Kit.clear(_allies)
		_ally_bars.clear()
		for slot: int in snap.players:
			if slot == own:
				continue
			var cls: int = snap.players[slot].cls
			var row := Kit.row(8)
			row.add_child(Kit.class_icon(cls, 34))
			var col := Kit.column(3)
			var n := Kit.outlined(Data.CLASSES[cls].name, 13)
			col.add_child(n)
			var back := ColorRect.new()
			back.color = Color(0.02, 0.015, 0.03, 0.9)
			back.custom_minimum_size = Vector2(118, 9)
			back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bar := ColorRect.new()
			bar.position = Vector2(1, 1)
			bar.size = Vector2(116, 7)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			back.add_child(bar)
			col.add_child(back)
			row.add_child(col)
			_allies.add_child(row)
			_ally_bars[slot] = [bar, n]
	_arrows.clear()
	var safe := Rect2(Vector2(30, 30), size - Vector2(60, 60))
	for slot: int in _ally_bars:
		var p: Dictionary = snap.players[slot]
		var bar: ColorRect = _ally_bars[slot][0]
		var frac := clampf(p.hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
		bar.size.x = 116.0 * (p.revive if p.downed else frac)
		bar.color = Kit.GOOD if p.downed else Color(0.3, 0.72, 0.5).lerp(Color(0.95, 0.75, 0.3), 1.0 - frac)
		_ally_bars[slot][1].text = Data.CLASSES[p.cls].name + ("  down" if p.downed else "")
		var at := world.to_canvas(Vector3(positions[slot].x, 0.8, positions[slot].y))
		if not Rect2(Vector2.ZERO, size).has_point(at):
			_arrows.append([at.clamp(safe.position, safe.end), (at - size / 2).angle(), Data.CLASSES[p.cls].color.lightened(0.3), p.downed])


func _draw_bars() -> void:
	var r := Rect2(Vector2.ZERO, BAR)
	_bars.draw_rect(r, Color(0.02, 0.015, 0.03, 0.92))
	var inner := r.grow(-3)
	_bars.draw_rect(Rect2(inner.position, Vector2(inner.size.x * _ghost, inner.size.y)), Color(0.85, 0.8, 0.7))
	# Green, because red is reserved for enemies.
	var c := Color(0.22, 0.62, 0.4) if _health > 0.3 or fmod(_clock, 0.5) < 0.25 else Color(0.85, 0.7, 0.25)
	_bars.draw_rect(Rect2(inner.position, Vector2(inner.size.x * _health, inner.size.y)), c)
	_bars.draw_rect(Rect2(inner.position, Vector2(inner.size.x * _health, 4)), c.lightened(0.25))
	_bars.draw_rect(r, Kit.EDGE, false, 2.0)
	var d := Rect2(0, BAR.y + 3, BAR.x, 5)
	_bars.draw_rect(d, Color(0.02, 0.015, 0.03, 0.92))
	_bars.draw_rect(Rect2(d.position + Vector2.ONE, Vector2((d.size.x - 2) * (1.0 - _dash), 3)), Color(0.75, 0.88, 1.0) if _dash <= 0.0 else Color(0.35, 0.42, 0.55))


func _draw_over() -> void:
	if _boss_hp >= 0.0:
		var w := minf(560.0, size.x * 0.5)
		var r := Rect2((size.x - w) / 2, 92, w, 16)
		_over.draw_rect(r, Color(0.02, 0.0, 0.01, 0.94))
		var i := r.grow(-3)
		_over.draw_rect(Rect2(i.position, Vector2(i.size.x * _boss_ghost, i.size.y)), Color(1.0, 0.75, 0.7))
		_over.draw_rect(Rect2(i.position, Vector2(i.size.x * _boss_hp, i.size.y)), Color(0.85, 0.06, 0.1))
		_over.draw_rect(r, Color(0.55, 0.3, 0.3), false, 2.0)
	if _me != Vector2.INF:  # small pointer over the own head, to find it in the chaos
		_over.draw_colored_polygon(PackedVector2Array([_me + Vector2(-9, -8), _me + Vector2(9, -8), _me + Vector2(0, 5)]), Color(0.02, 0.01, 0.03))
		_over.draw_colored_polygon(PackedVector2Array([_me + Vector2(-6, -6), _me + Vector2(6, -6), _me + Vector2(0, 2)]), Color.WHITE)
	if _hurt > 0.0:
		for i in 7:
			_over.draw_rect(Rect2(Vector2.ZERO, size).grow(-4.0 - i * 9.0), Color(Data.DANGER, _hurt * 0.5 * (1.0 - i / 7.0)), false, 9.0)
	for a in _arrows:
		var d := Vector2.from_angle(a[1])
		var side := d.orthogonal()
		var c: Color = a[2] if not a[3] or fmod(_clock, 0.6) < 0.35 else Color.WHITE
		var tip: Vector2 = a[0] + d * 14
		var base: Vector2 = a[0] - d * 8
		_over.draw_colored_polygon(PackedVector2Array([tip + d * 5, base + side * 15 - d * 3, base - side * 15 - d * 3]), Color(0.02, 0.01, 0.03))
		_over.draw_colored_polygon(PackedVector2Array([tip, base + side * 10, base - side * 10]), c)
