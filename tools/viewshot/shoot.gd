extends SceneTree
## Walks the game through every screen on fake data and saves pictures. Started by tools/viewshot.mjs.

const Data := preload("res://data.gd")

var main: Control
var out := ""
var only := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	_run.call_deferred()


func _run() -> void:
	seed(5)
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _wait(1.2)
	if only == "dungeon":
		await _dungeon()
		quit()
		return
	if only == "real":
		await _real()
		quit()
		return
	if only != "sizes":
		await _screens()
	if only != "screens":
		await _sizes()
	quit()


func _screens() -> void:
	var s: RefCounted = main.session
	await _shot("lobby")
	s._players[0].ready = true
	await _wait(0.2)
	s.set_phase(Data.Phase.PICK)
	s.frozen_picks = true
	s._timer = 21.0
	await _shot("pick_first")
	s.fill_builds()
	s.builds[0].offer = [{"kind": Data.Card.LEVEL, "id": 2, "slot": 1}, {"kind": Data.Card.RUNE, "id": 3, "slot": 0}, {"kind": Data.Card.PASSIVE, "id": 10, "slot": -1}]
	s.builds[2].picks = 0
	await _shot("pick_later")
	s._wave = 2
	s.frozen_picks = false
	s.set_phase(Data.Phase.FIGHT)
	await _shot("wave_banner", 0.5)
	await _wait(3.0)
	await _shot("fight")
	await _wait(0.7)
	await _shot("fight2")
	_gallery(s)
	await _shot("elements", 0.25)
	s.down(2, 0.6)
	s.emit(Data.Ev.HURT, Vector2.ZERO, 0)
	await _shot("downed", 0.35)
	s.clear_field()
	s.set_phase(Data.Phase.FIGHT)
	s._foes.clear()
	s.down(0, 0.3)
	await _wait(0.6)
	s.clear_field()
	await _shot("downed_own", 0.1)
	s._players[0].downed = false
	s._players[0].hp = 90.0
	s.stress = true
	await _wait(2.0)
	print("stress: view %.2f ms, %d fps, %d draw calls" % [main.view_ms, Engine.get_frames_per_second(),
		RenderingServer.viewport_get_render_info(main.world.view.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	await _shot("stress")
	s.stress = false
	s.clear_field()
	s._players[2].downed = false
	s.boss_wave(Data.Foe.WARDEN)
	await _shot("boss_warden", 0.7)
	s.boss_wave(Data.Foe.BELL_KING)
	await _wait(2.4)
	await _shot("boss_bell_king")
	main.settings.toggle()
	await _shot("settings")
	main.settings.toggle()
	s.set_phase(Data.Phase.WON)
	await _shot("won")
	s._wave = 7
	s.is_host = false
	s.set_phase(Data.Phase.LOST)
	await _shot("lost")
	s.is_host = true


func _sizes() -> void:
	var s: RefCounted = main.session
	s.fill_builds()
	for size: Vector2i in [Vector2i(1024, 640), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		root.size = size
		await _wait(0.5)
		var tag := "%dx%d" % [root.size.x, root.size.y]
		s.set_phase(Data.Phase.LOBBY)
		await _shot("lobby_" + tag, 1.0)
		s.set_phase(Data.Phase.PICK)
		s.frozen_picks = true
		await _shot("pick_" + tag, 1.0)
		s.frozen_picks = false
		s._wave = 3
		s.set_phase(Data.Phase.FIGHT)
		await _shot("fight_" + tag, 2.5)


## Every element as a shot, orb, zone and wall in one picture.
func _gallery(s: RefCounted) -> void:
	s.clear_field()
	for el in 6:
		var x := -10.0 + el * 4.0
		for k in 4:
			s._shots.append({"pos": Vector2(x - 1.2 + k * 0.8, 5.0), "vel": Vector2.from_angle(k * 0.7) * 0.4, "life": 3.0, "el": el, "size": 0 if k < 2 else 1})
		s._shots.append({"pos": Vector2(x, 6.3), "vel": Vector2(0.4, 0), "life": 3.0, "el": el, "size": 2})
		s._zones.append({"id": 900 + el, "el": el, "shape": Data.Shape.ZONE, "pos": Vector2(x, 1.5), "angle": 0.0, "radius": 1.8, "life": 0.8, "time": 9.0})
		s._zones.append({"id": 910 + el, "el": el, "shape": Data.Shape.WALL, "pos": Vector2(x, -2.5), "angle": 0.3, "radius": 1.7, "life": 0.8, "time": 9.0})
	s._zones.append({"id": 930, "el": 1, "shape": Data.Shape.PRISM, "pos": Vector2(-6, -6), "angle": 0.0, "radius": 0.8, "life": 0.8, "time": 9.0})
	s._zones.append({"id": 931, "el": 2, "shape": Data.Shape.METEOR, "pos": Vector2(0, -5.5), "angle": 0.0, "radius": 2.0, "life": 0.4, "time": 9.0})
	s._beams.append({"el": 1, "from": Vector2(3, -6.8), "to": Vector2(11, -6.0), "life": 1.0, "time": 2.0})
	s._beams.append({"el": 5, "from": Vector2(3, -5.6), "to": Vector2(11, -4.8), "life": 1.0, "time": 2.0})
	for i in 6:
		s._eshots.append({"pos": Vector2(-10.5 + i, 3.6), "vel": Vector2(1, 0), "life": 3.0})


## Plays the real game with real input events and checks what the view makes of it.
func _real() -> void:
	var s: RefCounted = main.session
	_key(KEY_M)
	await _wait(0.3)
	_check(s.map.mode == Data.Mode.ARENA, "M changes the mode")
	_click(main.lobby._cards[3])
	await _wait(0.3)
	_check(s.snap.players[0].cls == 3, "clicking a class card chooses the class")
	await _shot("real_lobby")
	_click(main.lobby._ready_button)
	await _wait(0.4)
	_check(main.phase == Data.Phase.PICK, "ready starts the run")
	await _shot("real_pick")
	var kinds: int = s.builds[0].rerolls
	_key(KEY_R)
	await _wait(0.6)  # new cards ignore input for 0.35 s
	_check(s.builds[0].rerolls == kinds - 1, "R rerolls")
	_click(main.picks._cards.get_child(1))
	await _wait(0.6)
	_check(s.builds[0].picks == 1, "clicking a card picks it")
	_key(KEY_1)
	await _wait(0.4)
	_check(s.builds[0].picks == 0, "key 1 picks a card")
	await _shot("real_done")
	await _until(Data.Phase.FIGHT, 5.0)
	_check(main.phase == Data.Phase.FIGHT, "fight starts")
	_check(main.controls.buttons() == 0, "clicks on the UI do not stay pressed")
	# Prediction: walk right and compare with the host afterwards.
	var x: float = s.snap.players[0].pos.x
	_key(KEY_D, true)
	await process_frame
	await process_frame
	await process_frame
	_check(main.predict.pos.x > x, "own figure moves at once")
	var worst := 0.0
	var last: float = main.predict.pos.x
	for i in 60:
		await process_frame
		worst = maxf(worst, last - main.predict.pos.x)
		last = main.predict.pos.x
	_key(KEY_D, false)
	await _wait(0.4)
	_check(worst < 0.03, "no jump back while walking (%.3f)" % worst)
	_check(main.predict.pos.distance_to(s.snap.players[0].pos) < 0.1, "prediction meets the host")
	_key(KEY_SPACE, true)
	await _wait(0.1)
	_key(KEY_SPACE, false)
	await _wait(0.6)
	_check(s.snap.players[0].dash > 0.3 and main.predict.pos.distance_to(s.snap.players[0].pos) < 0.15, "dash agrees with the host")
	main.settings.toggle()
	_mouse(main.size / 2, true)
	await _wait(0.1)
	_check(main.controls.buttons() == 0, "a click on the settings panel does not cast")
	_mouse(main.size / 2, false)
	main.settings.toggle()
	_fill_real(s)
	_mouse(main.size / 2 + Vector2(200, -60), true)
	for i in 5:
		main.controls._press(i)
	await _wait(3.0)
	await _shot("real_fight")
	_check(s.snap.kills + s.snap.blends > 0, "casting works")
	_check(main.sounds._voices.any(func(p: AudioStreamPlayer) -> bool: return p.playing), "sound effects play")
	_check(main.sounds._tracks["music_fight"].playing and not main.sounds._tracks["music_calm"].playing, "fight music replaced calm music")
	s.sim.stress = true
	await _wait(2.0)
	print("stress: real session, view %.2f ms, step %.2f ms, %d fps" % [main.view_ms, s.step_ms, Engine.get_frames_per_second()])
	await _shot("real_stress")
	s.sim.stress = false
	s.sim.clear_world()
	s.sim.wave = 5
	s.sim._queue.clear()
	await _until(Data.Phase.PICK, 3.0)
	_check(main.phase == Data.Phase.PICK, "next pick after the wave")
	for i in 3:
		_key(KEY_1)
		await _wait(0.6)
	await _until(Data.Phase.FIGHT, 5.0)
	_fill_real(s)
	await _wait(5.0)
	await _shot("real_boss")
	s.sim.players[0].self_revive = false
	s.sim.hurt_player(s.sim.players[0], 100000.0)
	await _until(Data.Phase.LOST, 8.0)
	_check(main.ending.visible, "loss screen")
	await _shot("real_lost")
	for b: Button in main.ending.find_children("*", "Button", true, false):
		_click(b)
	await _wait(0.4)
	_check(main.phase == Data.Phase.LOBBY, "restart leads to the lobby")
	await _shot("real_lobby_again", 1.0)


## Real rooms of every floor, one picture each.
func _dungeon() -> void:
	var s: RefCounted = main.session
	await _shot("d_lobby")
	s.set_ready(true)
	for i in 2:
		await _wait(0.6)
		s.pick(0)
	await _until(Data.Phase.FIGHT, 6.0)
	_check(s.map.here == 0 and s.sim.rooms.size() == Data.FLOORS[0].rooms, "dungeon starts")
	await _shot("d_start", 0.8)
	_fill_real(s)
	for number in 3:
		if number > 0:
			s.sim._enter_floor(number + 1)
			await _shot("d_floor%d" % (number + 1), 1.0)
		var seen := {}
		for i in range(1, s.sim.rooms.size()):
			var kind: int = s.sim.rooms[i].kind
			if seen.get(kind, 0) >= 2:
				continue
			seen[kind] = seen.get(kind, 0) + 1
			s.sim._enter_room(i, -1)
			s.sim.players[0].safe = 99.0
			await _wait(0.2)
			var t := Time.get_ticks_usec()
			main.room.build(s.map)
			print("stress: room built in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
			_mouse(main.size / 2 + Vector2(200, -60), true)
			await _shot("d_%d_%s_%d" % [number + 1, ["start", "fight", "elite", "chest", "font", "boss"][kind], i], 1.6)
			if kind == Data.Room.BOSS and number == 0:
				s.sim.clear_world()
				s.sim._queue.clear()
				await _until(Data.Phase.PICK, 2.0)
				for k in 3:
					await _wait(0.5)
					s.pick(0)
				await _until(Data.Phase.FIGHT, 4.0)
				await _shot("d_stairs", 0.8)
			_mouse(main.size / 2, false)


func _fill_real(s: RefCounted) -> void:
	for i in 4:
		s.sim.players[0].slots[i] = {"skill": [0, 7, 14, 16][i], "level": 3, "runes": [[], [3], [], [0, 5]][i]}
	s.sim.players[0].max_hp = 5000.0
	s.sim.players[0].hp = 4000.0
	s.sim.builds_dirty = true


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL error: ", what)


func _until(phase: int, limit: float) -> void:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while main.phase != phase and Time.get_ticks_msec() < end:
		await process_frame


func _click(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	_mouse(at, true)
	_mouse(at, false)


func _mouse(at: Vector2, down: bool) -> void:
	var where: Vector2 = root.get_final_transform() * at
	var m := InputEventMouseMotion.new()
	m.position = where
	m.global_position = where
	Input.parse_input_event(m)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = where
	e.global_position = where
	Input.parse_input_event(e)


## down: true or false for one half of a key press, null for both.
func _key(code: Key, down: Variant = null) -> void:
	for state: bool in ([true, false] if down == null else [down]):
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = state
		Input.parse_input_event(e)


func _shot(name_: String, wait := 0.45) -> void:
	await _wait(wait)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name_ + ".png"))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
