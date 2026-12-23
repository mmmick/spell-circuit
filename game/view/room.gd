extends Node3D
## The dungeon hall. The play area is x -12..12, z -8..8; scenery stands on a raised ledge around it.

const Assets := preload("res://view/assets.gd")
const Batch := preload("res://view/batch.gd")
const STONE := preload("res://view/shaders/stone.gdshader")
const UPRIGHT := preload("res://view/shaders/upright.gdshader")

const HALF := Vector2(12.0, 8.0)
const LEDGE := 0.35
const DEPTH := 1.7  # width of the ledge
const WALL := 3.6
const FIRES: Array[Vector3] = [
	Vector3(-7.0, LEDGE, -8.8), Vector3(7.0, LEDGE, -8.8), Vector3(-12.8, LEDGE, 2.5), Vector3(12.8, LEDGE, 2.5)]

var flames := Batch.new()
var flame_material: ShaderMaterial
var lights: Array[OmniLight3D] = []
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 11
	_environment()
	var floor_mat := _stone(_flagstones(128, 21, 0.29), Color(0.92, 0.9, 1.0), 8.0)
	var brick := _stone(_bricks(64, 7, 0.27), Color(0.85, 0.82, 1.0), 4.0)
	var trim := _stone(_bricks(64, 16, 0.4), Color(0.9, 0.86, 0.95), 4.0)
	# Tiles, because the renderer lights each object with at most eight lamps.
	for x in 6:
		for z in 4:
			_box(Vector3(4, 1, 4), Vector3(-10 + x * 4, -0.5, -6 + z * 4), floor_mat)
	var w := HALF.x
	var d := HALF.y
	for i in 4:
		var x := -12.0 + 3.0 + i * 6.0
		_box(Vector3(6, LEDGE + 1, DEPTH), Vector3(x, LEDGE / 2 - 0.5, -d - DEPTH / 2), trim)
		_box(Vector3(6, WALL, 1), Vector3(x, LEDGE + WALL / 2, -d - DEPTH - 0.5), brick)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var z := -d + 2.7 + i * 5.34
			_box(Vector3(DEPTH, LEDGE + 1, 5.34), Vector3(side * (w + DEPTH / 2), LEDGE / 2 - 0.5, z), trim)
			_box(Vector3(1, WALL, 5.34), Vector3(side * (w + DEPTH + 0.5), LEDGE + WALL / 2, z), brick)
		_box(Vector3(DEPTH + 1, WALL + LEDGE, DEPTH + 1), Vector3(side * (w + DEPTH / 2 + 0.5), (WALL + LEDGE) / 2, -d - DEPTH / 2 - 0.5), brick)
	for i in 4:
		_box(Vector3(6, 0.5, 0.7), Vector3(-9.0 + i * 6.0, 0.05, d + 0.35), trim)
	_windows()
	_seal()
	_props()
	flame_material = Assets.effect(UPRIGHT)
	flames.setup(QuadMesh.new(), 24, flame_material, 0)
	add_child(flames)
	flames.begin()
	for at in FIRES:
		var lamp := OmniLight3D.new()
		lamp.omni_range = 7.5
		lamp.omni_attenuation = 0.8
		lamp.light_color = Color(1.0, 0.62, 0.3)
		lamp.position = at + Vector3(0, 2.2, 0.4 if at.z < -8.0 else 0.0)
		add_child(lamp)
		lights.append(lamp)
		for k in 4:
			flames.add(at + Vector3((k - 1.5) * 0.12, 1.0, 0.05 * (k % 2)), Vector3.ONE, 0.0, 2.0, 0.95 - absf(k - 1.5) * 0.2, 0.26, k * 0.23 + at.x)
	flames.flush()
	animate(0.0)


## Slow uneven flicker in steps, so it reads as pixel art rather than as noise.
func animate(t: float) -> void:
	flame_material.set_shader_parameter("t", t)
	for i in lights.size():
		var s := floorf(t * 9.0) + i * 31.0
		lights[i].light_energy = 2.1 + 0.25 * sin(s * 1.7) + 0.15 * sin(s * 4.3)


func _environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.012, 0.01, 0.022)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.36, 0.34, 0.62)
	e.ambient_light_energy = 0.5
	env.environment = e
	add_child(env)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.5, 0.6, 1.0)
	moon.light_energy = 0.42
	moon.rotation_degrees = Vector3(-58, 28, 0)
	add_child(moon)


func _stone(texture: Texture2D, tint: Color, tile: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = STONE
	m.set_shader_parameter("tex", texture)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tile", tile)
	return m


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = material
	m.position = at
	add_child(m)


## Rows of worn slabs with grout, bevels, cracks and moss.
func _flagstones(n: int, row: int, base: float) -> ImageTexture:
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var y := 0
	while y < n:
		var h := mini(row + rng.randi_range(-2, 3), n - y)
		if n - y - h < 12:
			h = n - y
		var x := 0
		while x < n:
			var w := mini(rng.randi_range(17, 26), n - x)
			if n - x - w < 12:
				w = n - x
			_slab(img, Rect2i(x, y, w, h), base + rng.randf_range(-0.035, 0.035), rng.randf() < 0.18, 0.6)
			x += w
		y += h
	return ImageTexture.create_from_image(img)


func _bricks(n: int, row: int, base: float) -> ImageTexture:
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var y := 0
	while y < n:
		var h := mini(row, n - y)
		var x := 0
		while x < n:
			var w := mini(rng.randi_range(9, 15), n - x)
			if n - x - w < 6:
				w = n - x
			_slab(img, Rect2i(x, y, w, h), base + rng.randf_range(-0.05, 0.04), false)
			x += w
		y += h
	return ImageTexture.create_from_image(img)


func _slab(img: Image, r: Rect2i, v: float, cracked: bool, grout := 0.42) -> void:
	for y in r.size.y:
		for x in r.size.x:
			var c := v + rng.randf_range(-0.015, 0.015)
			if y == 0 or x == 0:
				c = v * grout
			elif y == 1 or x == 1:
				c = v * 1.14
			elif y == r.size.y - 1 or x == r.size.x - 1:
				c = v * 0.78
			var col := Color(c, c * 0.95, c * 1.06)
			if (y <= 1 or x <= 1) and rng.randf() < 0.05:
				col = Color(c * 0.65, c * 0.95, c * 0.6)
			img.set_pixel(r.position.x + x, r.position.y + y, col)
	if cracked:
		var p := Vector2i(rng.randi_range(3, r.size.x - 4), 1)
		while p.y < r.size.y - 1 and p.x > 1 and p.x < r.size.x - 1:
			img.set_pixelv(r.position + p, Color(v, v, v) * 0.45)
			p += Vector2i(rng.randi_range(-1, 1), 1)


## Pointed windows with cold glass, the only bright thing in the back wall.
func _windows() -> void:
	var img := Image.create(24, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 24:
			var u := absf(x - 11.5)
			var half := 11.0 if y > 18 else sqrt(maxf(0.0, 20.0 * 20.0 - pow(18.0 - y, 2.0))) - 9.0 + 0.5
			if u > half:
				continue
			var c := Color(0.09, 0.08, 0.12)
			if u < half - 2.0 and y < 46:
				var lead := x == 11 or x == 12 or (y + int(u)) % 9 == 0
				var pick := (int(u) / 4 + (y + int(u)) / 9 * 2) % 4
				var glass: Color = [Color(0.2, 0.34, 0.75), Color(0.13, 0.2, 0.5), Color(0.34, 0.25, 0.7), Color(0.4, 0.62, 0.85)][pick]
				c = Color(0.05, 0.05, 0.08) if lead else glass * (0.55 + 0.45 * (1.0 - y / 48.0))
			c.a = 1.0
			img.set_pixel(x, y, c)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	for x: float in [-9.6, -4.4, 0.0, 4.4, 9.6]:
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.45, 2.9)
		q.mesh = quad
		q.material_override = m
		q.position = Vector3(x, LEDGE + 1.85, -HALF.y - DEPTH + 0.02)
		add_child(q)


## Worn ritual circle in the middle of the floor.
func _seal() -> void:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x - 63.5, y - 63.5)
			var r := p.length()
			var a := p.angle()
			var on := absf(r - 61.0) < 1.2 or absf(r - 50.0) < 0.8 or absf(r - 22.0) < 0.8
			on = on or (r > 52.0 and r < 59.0 and fposmod(a * 24.0 / TAU, 1.0) < 0.35 and rng.randf() < 0.8)
			for k in 6:
				var q := p.rotated(TAU * k / 6.0)
				if absf(q.y - 25.0) < 0.8 and absf(q.x) < 43.3:
					on = true
			if on and rng.randf() < 0.82:
				img.set_pixel(x, y, Color(0.36, 0.29, 0.42, 0.75))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var q := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.16, 6.16)
	q.mesh = plane
	q.material_override = m
	q.position.y = 0.012
	add_child(q)


func _props() -> void:
	var back := -HALF.y - 0.8
	for x: float in [-11.6, -2.2, 2.2, 11.6]:
		_prop("pillar", Vector3(x, LEDGE, back - 0.1), 0.0, 1.0)
	for at in FIRES:
		_prop("brazier", at, 0.0, 1.0)
	_prop("bell", Vector3(0, LEDGE, back), 0.0, 1.0)
	_prop("coffin", Vector3(-4.5, LEDGE, back), 0.25, 1.0)
	_prop("coffin", Vector3(4.7, LEDGE, back), -0.35, 1.0)
	_prop("coffin", Vector3(-12.85, LEDGE, -2.2), 1.45, 1.0)
	_prop("coffin", Vector3(12.85, LEDGE, -2.6), -1.6, 1.0)
	for x: float in [-7.0, 7.0]:
		_prop("banner", Vector3(x, LEDGE, -HALF.y - DEPTH + 0.15), 0.0, 1.0)
	for r: Array in [[-9.4, back, 0.4], [9.2, back, 2.0], [-12.7, 6.6, 1.0], [12.8, 6.2, 2.6], [-12.9, 0.2, 4.0], [12.7, -5.6, 5.0]]:
		_prop("rubble", Vector3(r[0], LEDGE, r[1]), r[2], 1.0)
	for x: float in [-12.8, 12.8]:
		_prop("pillar", Vector3(x, LEDGE, -5.6 if x < 0 else 5.0), 0.0, 1.0)


func _prop(id: String, at: Vector3, turn: float, scale_: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Assets.mesh("prop_" + id)
	if m.mesh:
		m.material_override = Assets.shaded(m.mesh.surface_get_material(0))
		m.material_override.set_shader_parameter("lift", 0.3)
	else:
		m.mesh = _fallback(id)
		var tint: Color = {"brazier": Color(0.2, 0.17, 0.16), "bell": Color(0.45, 0.35, 0.16), "coffin": Color(0.26, 0.17, 0.12), "banner": Color(0.26, 0.14, 0.4)}.get(id, Color(0.34, 0.32, 0.38))
		m.material_override = Assets.plain(tint)
	m.position = at
	m.rotation.y = turn
	m.scale = Vector3.ONE * scale_
	add_child(m)


func _fallback(id: String) -> Mesh:
	match id:
		"pillar":
			return Assets.lathe([Vector2(0.62, 0), Vector2(0.62, 0.3), Vector2(0.4, 0.5), Vector2(0.36, 2.9), Vector2(0.6, 3.2), Vector2(0.6, 3.5), Vector2(0, 3.5)], 8)
		"brazier":
			return Assets.lathe([Vector2(0.34, 0), Vector2(0.1, 0.15), Vector2(0.08, 0.65), Vector2(0.4, 0.9), Vector2(0.44, 1.08), Vector2(0.3, 1.04), Vector2(0, 0.98)], 8)
		"bell":
			return Assets.lathe([Vector2(0.75, 0.1), Vector2(0.62, 0.3), Vector2(0.46, 0.9), Vector2(0.3, 1.2), Vector2(0, 1.32)], 10)
		"rubble":
			return Assets.lathe([Vector2(0.5, 0), Vector2(0.38, 0.25), Vector2(0, 0.38)], 5)
	var b := BoxMesh.new()
	b.size = Vector3(0.9, 0.55, 0.9) if id == "coffin" else Vector3(1.1, 2.4, 0.08)
	var st := SurfaceTool.new()
	st.append_from(b, 0, Transform3D(Basis.IDENTITY, Vector3(0, b.size.y / 2 + (0.6 if id == "banner" else 0.0), 0)))
	return st.commit()
