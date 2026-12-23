extends SceneTree
## Renders contact sheets with the game camera. Run through preview.sh.
## Arguments after "--": output folder, then sheets to render (default all).

const DIR := "res://assets/models/"
const PX := 21.0
const PITCH := 55.0
const CASTERS := ["sorceress", "warlock", "druid", "archer", "alchemist", "chronomancer"]
const FOES := ["rusher", "shooter", "shield", "bomber", "splitter"]
const BOSSES := ["warden", "bell_king"]
const PROPS := ["pillar", "brazier", "bell", "rubble", "coffin", "banner", "prism"]
const DUNGEON_FOES := ["lancer", "hexer", "furnace"]
const DUNGEON_PROPS := ["chest", "fountain", "stairs", "gate", "portcullis", "anvil", "bookpile"]
const TURNS := [0.0, 40.0, 90.0, 180.0, 270.0]
const CLIPS := {
	"cast": [0.0, 0.1, 0.135, 0.167, 0.267, 0.33], "throw": [0.0, 0.133, 0.2, 0.267, 0.333, 0.4],
	"slam": [0.0, 0.1, 0.233, 0.3, 0.4, 0.467], "channel": [0.0, 0.133, 0.2, 0.333, 0.433, 0.533],
}

var out: String
var failed := false


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var only := args.slice(1)
	_check()
	var sheets := {
		"casters": func() -> Array: return _turntable("caster_", CASTERS, 1.7, 2.5),
		"foes": func() -> Array: return _turntable("foe_", FOES, 2.0, 2.4),
		"bosses": func() -> Array: return _turntable("foe_", BOSSES, 4.6, 4.6),
		"props": func() -> Array: return _turntable("prop_", PROPS, 2.4, 3.6),
		"party": _party,
		"dungeon": _dungeon,
		"dungeon_foes": func() -> Array: return _turntable("foe_", DUNGEON_FOES, 4.0, 4.4),
		"dungeon_props": func() -> Array: return _turntable("prop_", DUNGEON_PROPS, 3.9, 3.9),
	}
	for cls: String in CASTERS:
		sheets["clips_" + cls] = _clips.bind(cls)
	for sheet: String in sheets:
		if only.is_empty() or sheet in only:
			await _render(sheet, sheets[sheet].call())
	quit(1 if failed else 0)


## Fails when a file breaks the asset contract.
func _check() -> void:
	for file in DirAccess.get_files_at(DIR):
		if not file.ends_with(".glb"):
			continue
		var node: Node3D = load(DIR + file).instantiate()
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		var skeletons := node.find_children("*", "Skeleton3D", true, false)
		var players := node.find_children("*", "AnimationPlayer", true, false)
		var mesh: Mesh = meshes[0].mesh
		var mat: BaseMaterial3D = mesh.surface_get_material(0)
		var box: AABB = meshes[0].get_aabb()
		var ok := meshes.size() == 1 and mesh.get_surface_count() == 1 and absf(box.position.y) < 0.04 \
			and mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST and mat.albedo_texture != null and mat.emission_enabled
		var info := ""
		if file.begins_with("caster_"):
			ok = ok and skeletons.size() == 1 and players.size() == 1
			for clip: String in CLIPS:
				ok = ok and players[0].has_animation(clip)
			for clip: String in players[0].get_animation_list():
				info += " %s %.2fs" % [clip, players[0].get_animation(clip).length]
			var names := []
			for i: int in skeletons[0].get_bone_count():
				names.append(skeletons[0].get_bone_name(i))
			info += " bones " + ",".join(names)
		else:
			ok = ok and skeletons.is_empty() and players.is_empty()
		failed = failed or not ok
		if not ok:
			info += " filter %d glow %s texture %s" % [mat.texture_filter, mat.emission_enabled, mat.albedo_texture]
		print("CHECK %s %s size %.2v from %.2v%s" % ["ok  " if ok else "FAIL", file, box.size, box.position, info])
		node.free()


func _spawn(model: String, at: Vector2, turn: float) -> Node3D:
	var node: Node3D = load(DIR + model + ".glb").instantiate()
	node.position = Vector3(at.x, 0, at.y)
	node.rotation_degrees.y = turn
	return node


func _turntable(prefix: String, names: Array, dx: float, dz: float) -> Array:
	var nodes := []
	for i in names.size():
		for j in TURNS.size():
			nodes.append(_spawn(prefix + names[i], Vector2(i * dx, j * dz), TURNS[j]))
	return nodes


func _party() -> Array:
	var nodes := []
	for i in 6:
		nodes.append(_spawn("caster_" + CASTERS[i], Vector2(-4 + i * 1.5, 2.2 + 0.6 * (i % 2)), 180 - 25 * i))
	for i in 9:
		nodes.append(_spawn("foe_" + FOES[i % 5], Vector2(-6 + i * 1.5, -1.8 + 0.9 * (i % 2)), 30 * (i % 3) - 30))
	nodes.append(_spawn("foe_bell_king", Vector2(2.5, -4.5), -15))
	nodes.append(_spawn("foe_warden", Vector2(-3, -4.5), 15))
	for i in PROPS.size():
		nodes.append(_spawn("prop_" + PROPS[i], Vector2(-8.5, -3.5 + i * 2.6) if i % 2 else Vector2(8.5, -3.5 + i * 1.8), 0))
	return nodes


## Everything of the dungeon mode together, with an old foe, an old prop and a caster for scale.
func _dungeon() -> Array:
	var nodes := [_spawn("prop_gate", Vector2(-3, -4), 0), _spawn("prop_portcullis", Vector2(-3, -4), 0),
		_spawn("prop_gate", Vector2(3, -4), 0), _spawn("foe_furnace", Vector2(0, -0.6), 0), _spawn("prop_stairs", Vector2(-4, 0), 0),
		_spawn("prop_fountain", Vector2(4, 0), 0), _spawn("prop_brazier", Vector2(6, -3.5), 0), _spawn("caster_sorceress", Vector2(3, -2.6), 0),
		_spawn("foe_lancer", Vector2(-3.4, 2.8), 0), _spawn("foe_lancer", Vector2(-1.6, 2.8), 50), _spawn("foe_hexer", Vector2(0.2, 2.8), 0),
		_spawn("foe_hexer", Vector2(1.8, 2.8), 50), _spawn("foe_shooter", Vector2(3.2, 2.8), 0), _spawn("prop_chest", Vector2(5, 2.8), 0),
		_spawn("prop_anvil", Vector2(-6, -3.5), 0), _spawn("prop_bookpile", Vector2(-6, 2.6), 0)]
	return nodes


func _clips(cls: String) -> Array:
	var nodes := []
	for row in CLIPS.size():
		var clip: String = CLIPS.keys()[row]
		for col in 6:
			var node := _spawn("caster_" + cls, Vector2(col * 2.2, row * 2.9), 30)
			node.set_meta("clip", clip)
			node.set_meta("time", CLIPS[clip][col])
			nodes.append(node)
	return nodes


func _render(sheet: String, nodes: Array) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1a1922")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.9)
	env.ambient_light_energy = 0.45
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_color = Color(1, 0.94, 0.85)
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	view.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(80, 80)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("2b2936")
	stone.roughness = 1.0
	floor_mesh.mesh.material = stone
	view.add_child(floor_mesh)
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for node: Node3D in nodes:
		view.add_child(node)
		if node.has_meta("clip"):
			var player: AnimationPlayer = node.find_children("*", "AnimationPlayer", true, false)[0]
			player.play(node.get_meta("clip"))
			player.seek(node.get_meta("time"), true)
			player.pause()
		var at := Vector2(node.position.x, node.position.z)
		lo = lo.min(at)
		hi = hi.max(at)
	var pitch := deg_to_rad(PITCH)
	var tall := 3.6 if sheet in ["bosses", "party", "dungeon", "dungeon_foes", "dungeon_props"] else 3.2 if sheet == "props" else 2.0
	var size := Vector2(hi.x - lo.x + (4.8 if sheet.begins_with("dungeon") else 3.6 if tall > 3.5 else 2.0), (hi.y - lo.y + (4.0 if sheet.begins_with("dungeon") else 1.6)) * sin(pitch) + tall * cos(pitch))
	var middle := Vector3((lo.x + hi.x) / 2, 0, (lo.y + hi.y) / 2)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees.x = -PITCH
	cam.position = middle + cam.basis * Vector3(0, tall * cos(pitch) / 2, 40)
	cam.size = size.y
	view.add_child(cam)
	for big: bool in [false, true]:
		view.size = Vector2i(size * PX * (4.0 if big else 1.0))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		if big:
			image.save_png("%s/%s_large.png" % [out, sheet])
		else:
			image.save_png("%s/%s_true.png" % [out, sheet])
			image.resize(image.get_width() * 4, image.get_height() * 4, Image.INTERPOLATE_NEAREST)
			image.save_png("%s/%s_true_x4.png" % [out, sheet])
	view.free()
