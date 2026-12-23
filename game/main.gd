extends Control
## Connects the session to the view: input in, snapshots, builds and events out.

const Data := preload("res://data.gd")
const Session := preload("res://session.gd")
const Sim := preload("res://sim.gd")
const Dungeon := preload("res://sim/dungeon.gd")
const PixelView := preload("res://view/pixel_view.gd")
const Room := preload("res://view/room.gd")
const Figures := preload("res://view/figures.gd")
const Foes := preload("res://view/foes.gd")
const Spells := preload("res://view/spells.gd")
const Predict := preload("res://view/predict.gd")
const Controls := preload("res://view/controls.gd")
const Sounds := preload("res://view/audio.gd")
const Kit := preload("res://view/ui_kit.gd")
const Lobby := preload("res://view/lobby.gd")
const Picks := preload("res://view/picks.gd")
const Hud := preload("res://view/hud.gd")
const Ending := preload("res://view/ending.gd")
const Settings := preload("res://view/settings.gd")

const LOBBY_ZOOM := 2.0

var session: RefCounted
var world := PixelView.new()
var room := Room.new()
var figures := Figures.new()
var foes := Foes.new()
var spells := Spells.new()
var predict := Predict.new()
var controls := Controls.new()
var sounds := Sounds.new()
var hud := Hud.new()
var lobby := Lobby.new()
var picks := Picks.new()
var ending := Ending.new()
var settings := Settings.new()
var notice := Kit.outlined("", 26, Kit.TEXT, true)
var menu := Kit.button("Menu", settings.toggle, 13)
var new_room := Kit.button("Start a new room", func() -> void: session.js.newRoom(), 18)

var started := false
var checking := false
var shimmer := "not run"
var phase := -1
var cls := 0
var focus := Vector2.ZERO
var clock := 0.0
var run_time := 0.0
var shake := 0.0
var interval := 0.05
var rtt := 0.0
var view_ms := 0.0
var _seq := -1
var _since_snap := 0.0
var _stat_time := 0.0
var _offer := -1
var _map := {}
var _room := -1  # serial of the room on screen
var _floor := -1
var _told_pools := false
var _fade := ColorRect.new()
var _offer_at := 0.0  # when the cards on screen appeared


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Kit.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # text at uneven UI scales; the world view stays nearest
	add_child(world)
	for n: Node3D in [room, figures, foes, spells]:
		world.view.add_child(n)
	_fade.color = Color(0.012, 0.01, 0.022, 0.0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	add_child(controls)
	add_child(sounds)
	for c: Control in [hud, picks, ending, lobby]:
		c.visible = false
		add_child(c)
	add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(notice)
	notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	notice.offset_top = -80
	add_child(new_room)
	new_room.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	new_room.grow_horizontal = Control.GROW_DIRECTION_BOTH
	new_room.visible = false
	add_child(settings)
	_connect_ui()
	get_window().size_changed.connect(_layout)
	_layout()
	world.place(focus)
	session = _make_session()
	session.connect_browser()
	while not session.start(cls):
		await get_tree().process_frame
	started = true
	session.set_mode(Data.Mode.DUNGEON)
	if session.js and session.js.shimmer:
		checking = true
		shimmer = await world.shimmer_check()
		print("shimmer: ", shimmer)
		checking = false


## tools/viewshot adds a fake session to its private copy of the game. It is not shipped.
func _make_session() -> RefCounted:
	const MOCK := "res://view/mock_session.gd"
	if "--mock" in OS.get_cmdline_user_args() and ResourceLoader.exists(MOCK):
		return load(MOCK).new()
	return Session.new()


func _connect_ui() -> void:
	controls.menu_key.connect(_menu_key)
	lobby.class_chosen.connect(_choose)
	lobby.ready_toggled.connect(_toggle_ready)
	lobby.copy_link.connect(func() -> void:
		if session.js:
			session.js.copyLink())
	lobby.mode_chosen.connect(_choose_mode)
	picks.picked.connect(_pick)
	picks.rerolled.connect(_reroll)
	picks.hovered.connect(func() -> void: sounds.sound("hover"))
	ending.restarted.connect(func() -> void: session.restart())
	settings.changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	sounds.master = settings.values.master
	sounds.music = settings.values.music


func _choose(i: int) -> void:
	cls = i
	sounds.sound("hover")
	session.choose_class(i)


func _choose_mode(mode: int) -> void:
	if session.is_host:
		sounds.sound("hover")
		session.set_mode(mode)


func _toggle_ready() -> void:
	var me: Dictionary = session.snap.get("players", {}).get(session.my_slot, {})
	if not me.is_empty():
		sounds.sound("pick")
		session.set_ready(not me.ready)


## New cards ignore input for a moment, so that a double-click or a last shot takes nothing unseen.
func _armed() -> bool:
	return clock - _offer_at > 0.35


func _pick(i: int) -> void:
	var b: Dictionary = session.builds.get(session.my_slot, {})
	if phase == Data.Phase.PICK and b.get("picks", 0) > 0 and i < b.offer.size() and _armed():
		sounds.sound("pick")
		session.pick(i)


func _reroll() -> void:
	var b: Dictionary = session.builds.get(session.my_slot, {})
	if phase == Data.Phase.PICK and b.get("picks", 0) > 0 and b.get("rerolls", 0) > 0 and _armed():
		sounds.sound("reroll")
		session.reroll()


func _menu_key(key: Key) -> void:
	if not started:
		return
	if key == KEY_ESCAPE:
		settings.toggle()
		return
	if settings.visible:
		return
	var number := key - KEY_1
	if phase == Data.Phase.LOBBY:
		if number >= 0 and number < Data.CLASSES.size():
			_choose(number)
		elif key == KEY_ENTER:
			_toggle_ready()
		elif key == KEY_M:
			_choose_mode(1 - int(_map.get("mode", 0)))
	elif phase == Data.Phase.PICK:
		if number >= 0 and number < 3:
			_pick(number)
		elif key == KEY_R:
			_reroll()
	if key == KEY_F2 and (OS.is_debug_build() or (session.js and session.js.testing)) and session.is_host and session.get("sim") and "stress" in session.sim:
		session.sim.stress = not session.sim.stress


func _layout() -> void:
	var window := Vector2(get_window().size)
	if window.x < 1.0 or window.y < 1.0:
		return
	# Round steps keep text sharp.
	var fit := clampf(minf(window.x / 1280.0, window.y / 720.0), 0.5, 4.0)
	fit = floorf(fit * 4.0) / 4.0 if fit >= 1.0 else floorf(fit * 20.0 + 0.001) / 20.0
	get_window().content_scale_factor = fit
	world.layout(window, fit)


func _process(delta: float) -> void:
	if checking or not started:
		return
	clock += delta
	var own: int = session.my_slot
	var aim := Vector2.DOWN
	var cursor := world.ground_at(get_local_mouse_position())
	if figures.shown(own):
		aim = (cursor - figures.at(own)).normalized()
	var move := Vector2.ZERO
	var buttons := 0
	if not settings.visible:
		move = controls.move()
		if phase == Data.Phase.FIGHT:
			buttons = controls.buttons()
	session.update(delta, {"move": move, "aim": aim, "cursor": cursor, "buttons": buttons})
	var t := Time.get_ticks_usec()
	_since_snap += delta
	var snap: Dictionary = session.snap
	# A new map can arrive just before the first snapshot of its room.
	var fits: bool = not snap.is_empty() and snap.room == session.map.get("serial", -1)
	if snap.is_empty() or (_seq < 0 and not fits):
		_show_nothing()
	else:
		if snap.seq != _seq and fits:
			_accept(snap)
		_events(session.take_events())
		_animate(delta, snap, move, aim, buttons)
	notice.text = session.status
	new_room.visible = session.js != null and session.waiting > 8.0
	room.animate(clock)
	_camera(delta, snap)
	view_ms = lerpf(view_ms, (Time.get_ticks_usec() - t) / 1000.0, 0.05)
	_report(delta)


func _show_nothing() -> void:
	for c: Control in [hud, picks, ending, lobby]:
		c.visible = false
	phase = -1
	_seq = -1
	_room = -1
	_floor = -1
	_map = {}
	session.take_events()
	figures.accept({}, interval)
	foes.accept([], interval, false)
	predict.active = false
	spells.begin()
	foes.animate(0.0, 1.0, spells.marks, spells.dangers)
	spells.animate(0.0, {}, 0.0)


func _accept(snap: Dictionary) -> void:
	_seq = snap.seq
	interval = lerpf(interval, clampf(_since_snap, 0.03, 0.15), 0.1)
	_since_snap = 0.0
	if snap.phase != phase:
		_enter(snap.phase)
	if not is_same(session.map, _map):
		_take_map(session.map, snap)
	var own: int = session.my_slot
	for slot in figures.accept(_lined_up(snap.players) if phase == Data.Phase.LOBBY else snap.players, interval):
		sounds.sound("dash")
		spells.burst(figures.at(slot), Data.CLASSES[snap.players[slot].cls].favours[0], Spells.Burst.PUFF, 0.7)
	if snap.players.has(own):
		var me: Dictionary = snap.players[own]
		cls = me.cls
		if phase == Data.Phase.FIGHT and not me.downed:
			predict.correct(me.pos, session.snap_age + rtt + 0.04)
			predict.sync_dash(me.dash * Predict.DASH_COOLDOWN)
		else:
			predict.active = false
	foes.accept(snap.foes, interval, phase == Data.Phase.FIGHT or phase == Data.Phase.PICK)


## The map is repeated now and then, so most calls change nothing.
func _take_map(map: Dictionary, snap: Dictionary) -> void:
	_map = map
	if map.serial == _room:
		room.update(map)
		return
	_room = map.serial
	predict.layout = session.layout
	predict.active = false
	room.build(map)
	figures.accept({}, interval)  # they stand elsewhere now, which is no dash
	foes.forget()
	spells.clear()
	if map.here < 0:
		_floor = -1
		return
	_fade.color.a = 1.0
	if snap.players.has(session.my_slot):
		focus = snap.players[session.my_slot].pos
	if map.floor != _floor:
		_floor = map.floor
		hud.banner(Data.FLOORS[_floor].name, "Floor %d of %d" % [_floor + 1, Data.FLOORS.size()])
		sounds.sound("wave")
	elif not map.cleared:
		sounds.sound("wave")
		if map.rooms[map.here].kind == Data.Room.ELITE:
			hud.banner("Champion", "Beat it for two upgrades", Color(1.0, 0.85, 0.8))
		elif not _told_pools and not snap.zones.is_empty():
			_told_pools = true
			hud.banner("", "Pools change every spell that crosses them")
	else:
		sounds.sound("dash")


## Doors, chest, font and stairs that can be used now.
func _draw_exits(snap: Dictionary) -> void:
	if _map.get("here", -1) < 0 or not _map.cleared:
		return
	var spots := {}
	for d in 4:
		if _map.rooms[_map.here].links & (1 << d):
			spots[d] = Dungeon.door_spot(_map.half, d)
	if _map.thing == Data.Thing.STAIRS:
		spots[4] = Vector2.ZERO
	var pulse := 0.45 + 0.2 * sin(clock * 3.0)
	for e: int in spots:
		var at := Vector3(spots[e].x, 0.03, spots[e].y)
		var r := 1.4
		if snap.exit == e:
			spells.marks.add(at, Vector3.ONE * r, 0.0, 2.0, 1.0 - snap.exit_left / Sim.EXIT_TIME, r, 8.0)
		else:
			spells.marks.add(at, Vector3.ONE * r, 0.0, 1.0, pulse, r, 7.0)
	if _map.thing in [Data.Thing.CHEST, Data.Thing.FONT] and not _map.used:
		spells.marks.add(Vector3(0, 0.03, 0), Vector3.ONE * 1.3, 0.0, 1.0, pulse, 1.3, 8.0)


## In the lobby the casters stand in a row facing the viewer, wherever the last run left them.
func _lined_up(players: Dictionary) -> Dictionary:
	var out := {}
	var slots := players.keys()
	slots.sort()
	for i in slots.size():
		var p: Dictionary = players[slots[i]].duplicate()
		p.pos = Vector2((i - (slots.size() - 1) / 2.0) * 1.5, 0.0)
		p.aim = Vector2.DOWN
		p.downed = false
		out[slots[i]] = p
	return out


func _enter(next: int) -> void:
	phase = next
	ending.forget()
	lobby.visible = phase == Data.Phase.LOBBY
	picks.visible = phase == Data.Phase.PICK
	hud.visible = phase == Data.Phase.FIGHT
	ending.visible = phase == Data.Phase.WON or phase == Data.Phase.LOST
	predict.active = false
	_offer_at = clock
	if phase == Data.Phase.LOBBY:
		run_time = 0.0
		spells.clear()
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if phase == Data.Phase.FIGHT else Input.CURSOR_ARROW)


func _animate(delta: float, snap: Dictionary, move: Vector2, aim: Vector2, buttons: int) -> void:
	var own: int = session.my_slot
	var k := _since_snap / interval
	if phase == Data.Phase.FIGHT or phase == Data.Phase.PICK:
		run_time += delta
	if predict.active:
		var me: Dictionary = snap.players[own]
		if buttons & 16 and predict.dash_wait <= 0.0:
			predict.dash(move.normalized() if move != Vector2.ZERO else aim)
		if session.snap_age < 0.5:  # while the host is away the world stands still
			predict.step(delta, move, session.builds.get(own, {}).get("passives", {}).get(Data.Passive.SWIFT, 0))
	figures.animate(delta, k, _lined_up(snap.players) if phase == Data.Phase.LOBBY else snap.players, own if predict.active else -1, predict.pos, aim)
	spells.begin()
	foes.animate(delta, k, spells.marks, spells.dangers)
	var positions := {}
	for slot: int in snap.players:
		if not figures.shown(slot):
			continue
		var p: Dictionary = snap.players[slot]
		var at := figures.at(slot)
		positions[slot] = at
		var spot := Vector3(at.x, 0.017, at.y)
		spells.marks.add(spot, Vector3.ONE * 0.5, 0.0, 0.0, 0.0, 0.5, 0.0)
		var color: int = 7 if slot == own else Data.CLASSES[p.cls].favours[0]
		var rings := spells.dangers if slot == own else spells.marks  # own ring stays above effects
		rings.add(spot, Vector3.ONE * 0.62, 0.0, 1.0, 0.95 if slot == own else 0.6, 0.62, color)
		if p.downed:
			spells.dangers.add(spot + Vector3(0, 0.05, 0), Vector3.ONE * 1.3, 0.0, 2.0, p.revive, 1.3, 8.0)
	if phase == Data.Phase.FIGHT:
		_draw_exits(snap)
	_fade.color.a = move_toward(_fade.color.a, 0.0, delta * 3.0)
	spells.animate(delta, snap, session.snap_age)
	match phase:
		Data.Phase.LOBBY:
			lobby.refresh(snap.players, own, session.js != null, cls, ceili(snap.timer), _map.get("mode", 0), session.is_host)
		Data.Phase.PICK:
			var serial: int = session.builds.get(own, {}).get("serial", -1)
			if serial != _offer:
				_offer = serial
				_offer_at = clock
			picks.refresh(snap, _map, session.builds, own)
			picks.arm(_armed())
		Data.Phase.FIGHT:
			hud.refresh(delta, snap, _map, session.builds, own, world, positions)
		_:
			ending.refresh(snap, _map, session.builds, own, session.is_host, run_time)
	var danger: bool = phase == Data.Phase.FIGHT and (_map.get("here", -1) < 0 or not _map.cleared)
	sounds.play_music("music_boss" if danger and snap.boss_hp >= 0.0 else ("music_fight" if danger else "music_calm"))


func _events(events: Array) -> void:
	var own: int = session.my_slot
	for e: Dictionary in events:
		var at: Vector2 = e.pos
		match int(e.type):
			Data.Ev.CAST:
				figures.cast(e.a, e.b)
				if e.b >= 0 and e.b < Data.SKILLS.size():
					sounds.sound("cast_%d" % Data.SKILLS[e.b].el, 1.0 if e.a == own else 0.9)
			Data.Ev.BLEND:
				var el := clampi(e.a, 0, 5)
				spells.burst(at, el, Spells.Burst.BLEND, 0.85)
				sounds.sound("blend_%d" % el)
				if phase == Data.Phase.FIGHT:
					hud.popup(e.b, at)
			Data.Ev.EXPLODE:
				var radius := maxf(e.b / 10.0, 0.5)
				spells.burst(at, clampi(e.a, 0, 6), Spells.Burst.EXPLODE, radius)
				sounds.sound("explode")
				_shake(at, minf(radius * 0.8, 2.5))
			Data.Ev.FOE_DIE:
				spells.burst(at, Spells.ENEMY, Spells.Burst.PUFF, 3.0 if Data.BOSSES.has(e.a) else 0.8)
				sounds.sound("foe_die")
				if Data.BOSSES.has(e.a):
					_shake(at, 6.0)
			Data.Ev.FOE_BLOCK:
				sounds.sound("foe_block")
			Data.Ev.HURT:
				if e.a == own:
					hud.hurt()
					shake = maxf(shake, 2.5)
					sounds.sound("hurt")
				else:
					sounds.sound("hurt", 0.8)
			Data.Ev.DOWN:
				sounds.sound("down")
				if e.a == own:
					hud.hurt(1.6)
			Data.Ev.REVIVE:
				sounds.sound("revive")
				spells.burst(at, Data.El.NATURE, Spells.Burst.EXPLODE, 1.4)
			Data.Ev.WAVE:
				hud.banner("Wave %d" % e.a)
				sounds.sound("wave")
			Data.Ev.BOSS:
				hud.banner(Data.FOES[clampi(e.a, 0, Data.FOES.size() - 1)].name, "", Color(1.0, 0.85, 0.8))
				sounds.sound("boss")
				_shake(at, 4.0)
			Data.Ev.CLEAR:
				sounds.sound("clear")
			Data.Ev.WON:
				sounds.sound("won")
			Data.Ev.LOST:
				sounds.sound("lost")


func _shake(at: Vector2, strength: float) -> void:
	shake = maxf(shake, strength * clampf(1.2 - at.distance_to(focus) / 16.0, 0.2, 1.0))


func _camera(delta: float, snap: Dictionary) -> void:
	var close := phase == Data.Phase.LOBBY
	var zoom := LOBBY_ZOOM if close else 1.0
	if world.zoom != zoom:
		var next := lerpf(world.zoom, zoom, 1.0 - exp(-5.0 * delta))
		world.set_zoom(zoom if absf(next - zoom) < 0.005 else next)
	var target := focus
	if close:
		target = Vector2.ZERO
		for slot: int in snap.players:
			target += figures.at(slot) / snap.players.size()
		target.y += 0.75
	else:
		var slot: int = session.my_slot
		if figures.shown(slot):
			target = figures.at(slot)
		# Keep the empty space outside the hall off the screen where possible.
		var half := world.half_extent()
		var hall: Vector2 = _map.get("half", Vector2(12, 8))
		var reach := Vector2(maxf(0.0, hall.x + 1.9 - half.x), half.y / 0.819)
		target.x = clampf(target.x, -reach.x, reach.x)
		# Further down than needed, so the skill bar does not cover a player at the lower wall.
		target.y = clampf(target.y if target.y < 0.0 else maxf(target.y - 4.0, 0.0), minf(reach.y - hall.y - 3.6, 0.0), maxf(hall.y + 4.0 - reach.y, 0.0))
	focus = focus.lerp(target, 1.0 - exp(-9.0 * delta))
	shake = maxf(0.0, shake - delta * 14.0)
	var s: float = shake * settings.values.shake
	world.place(focus, Vector2(sin(clock * 71.0), cos(clock * 89.0)) * s)


## The browser tests read these numbers.
func _report(delta: float) -> void:
	_stat_time += delta
	if _stat_time < 0.25:
		return
	_stat_time = 0.0
	var s: Dictionary = session.stats()
	rtt = maxf(s.get("rtt", 0), 0.0) / 1000.0
	if not session.js:
		return
	var own: int = session.my_slot
	s["fps"] = Engine.get_frames_per_second()
	s["cls"] = cls
	s["shimmer"] = shimmer
	s["x"] = session.snap.get("players", {}).get(own, {}).get("pos", Vector2.ZERO).x
	s["phase"] = phase
	s["wave"] = session.snap.get("wave", 0)
	s["cleared"] = _map.get("cleared", true)
	s["doors"] = _map.rooms[_map.here].links if _map.get("here", -1) >= 0 else 0
	s["picks"] = session.builds.get(own, {}).get("picks", 0)
	s["viewMs"] = view_ms
	session.js.report(JSON.stringify(s))
