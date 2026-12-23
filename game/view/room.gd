extends Node3D
## The room everybody is in: floor, blocks and pits from its tiles, and scenery on a raised ledge around it.

const Assets := preload("res://view/assets.gd")
const Batch := preload("res://view/batch.gd")
const Data := preload("res://data.gd")
const Layout := preload("res://sim/layout.gd")
const STONE := preload("res://view/shaders/stone.gdshader")
const UPRIGHT := preload("res://view/shaders/upright.gdshader")

const ARENA := {"mode": 0, "floor": 0, "here": -1, "half": Vector2(12, 8), "thing": 0, "used": false, "cleared": true, "rooms": []}
const BLOCK := 1.25  # height of walls inside a room, low enough to see over
const PIT_DEPTH := 2.0
const DOOR := 2.0  # half the width of the gap in the wall
const TINTS: Array[Color] = [Color(1, 1, 1), Color(1.12, 0.86, 0.72), Color(0.86, 0.95, 1.16)]
const FIRE_COLORS: Array[Color] = [Color(1.0, 0.62, 0.3), Color(1.0, 0.5, 0.2), Color(0.95, 0.72, 0.5)]
const LEDGE := 0.35
const DEPTH := 1.7  # width of the ledge
const WALL := 3.6

var flames := Batch.new()
var flame_material: ShaderMaterial
var lights: Array[OmniLight3D] = []
var rng := RandomNumberGenerator.new()
var _set: Node3D
var _half := Vector2(12, 8)
var _looks: Array[Array] = []  # per floor: floor, brick, trim, pale edges, pit
var _look: Array = []
var _glass: Material
var _mark: Material
var _grilles: Array[Node3D] = []
var _thing: Node3D
var _art := {}  # prop id -> [mesh, material]


func _ready() -> void:
	rng.seed = 11
	_environment()
	var floor_tex := _flagstones(128, 21, 0.29)
	var brick_tex := _bricks(64, 7, 0.27)
	var trim_tex := _bricks(64, 16, 0.4)
	for tint in TINTS:
		_looks.append([_stone(floor_tex, Color(0.92, 0.9, 1.0) * tint, 8.0), _stone(brick_tex, Color(0.85, 0.82, 1.0) * tint, 4.0),
			_stone(trim_tex, Color(0.9, 0.86, 0.95) * tint, 4.0), _stone(trim_tex, Color(2.0, 1.9, 2.1) * tint, 4.0),
			_stone(brick_tex, Color(0.2, 0.17, 0.24) * tint, 4.0)])
	_glass = _window_material()
	_mark = _seal_material()
	flame_material = Assets.effect(UPRIGHT)
	flames.setup(QuadMesh.new(), 24, flame_material, 0)
	add_child(flames)
	for i in 4:
		var lamp := OmniLight3D.new()
		lamp.omni_range = 7.5
		lamp.omni_attenuation = 0.8
		add_child(lamp)
		lights.append(lamp)
	var bare := ARENA.duplicate()
	bare["tiles"] = Layout.new().tiles
	build(bare)
	animate(0.0)


## Puts up a new room. Everything in it is thrown away with the next one.
func build(map: Dictionary) -> void:
	if _set:
		_set.queue_free()
	_set = Node3D.new()
	add_child(_set)
	_grilles.clear()
	_half = map.half
	_look = _looks[map.floor]
	var links := 0
	var kind: int = Data.Room.FIGHT
	var spot := Vector2i.ZERO
	if map.here >= 0:
		links = map.rooms[map.here].links
		kind = map.rooms[map.here].kind
		spot = map.rooms[map.here].at
	# The same room looks the same on every visit and for everybody.
	rng.seed = hash([map.floor, spot, 11])
	_floor(map.tiles)
	_blocks(map.tiles)
	_edges(links)
	var w := _half.x
	var d := _half.y
	var fires: Array[Vector3] = [Vector3(-w * 0.58, LEDGE, -d - 0.8), Vector3(w * 0.58, LEDGE, -d - 0.8),
		Vector3(-w - 0.8, LEDGE, d * 0.31 + 0.6), Vector3(w + 0.8, LEDGE, d * 0.31 + 0.6)]
	if map.mode == Data.Mode.ARENA:
		_hall()
	else:
		_dress(map.floor, links)
	if map.mode == Data.Mode.ARENA or kind == Data.Room.BOSS:
		_seal()
	flames.begin()
	for i in 4:
		var at := fires[i]
		_prop("brazier", at, 0.0, 1.0)
		lights[i].position = at + Vector3(0, 2.2, 0.4 if i < 2 else 0.0)
		lights[i].light_color = FIRE_COLORS[map.floor]
		for k in 4:
			flames.add(at + Vector3((k - 1.5) * 0.12, 1.0, 0.05 * (k % 2)), Vector3.ONE, 0.0, 2.0, 0.95 - absf(k - 1.5) * 0.2, 0.26, k * 0.23 + at.x)
	flames.flush()
	_thing = null
	var id: String = ["", "chest", "fountain", "stairs"][map.thing]
	if id != "":
		_thing = _prop(id, Vector3.ZERO, 0.0, 1.0)
	update(map)


## What can change while the party is inside: gates, chest and stairs.
func update(map: Dictionary) -> void:
	for g in _grilles:
		g.visible = not map.cleared
	if _thing:
		_thing.visible = map.cleared and not (map.used and map.thing == Data.Thing.CHEST)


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
	_set.add_child(m)


## Top faces of all tiles but pits, in pieces, because the renderer lights each object with at most eight lamps.
func _floor(tiles: PackedByteArray) -> void:
	for cy in 4:
		for cx in 6:
			var top := SurfaceTool.new()
			var side := SurfaceTool.new()
			top.begin(Mesh.PRIMITIVE_TRIANGLES)
			side.begin(Mesh.PRIMITIVE_TRIANGLES)
			var rim := SurfaceTool.new()  # pale edge, so nobody mistakes a pit for a shadow
			rim.begin(Mesh.PRIMITIVE_TRIANGLES)
			var tops := 0
			var sides := 0
			for y in range(cy * 4, cy * 4 + 4):
				for x in range(cx * 4, cx * 4 + 4):
					var p := Vector3(x - 12, 0, y - 8)
					if absf(x - 11.5) > _half.x or absf(y - 7.5) > _half.y:
						continue
					if tiles[y * Layout.W + x] != Layout.PIT:
						_quad(top, p, Vector3.RIGHT, Vector3.BACK, Vector3.UP)
						tops += 1
						continue
					var down := Vector3.DOWN * PIT_DEPTH
					if y == 0 or tiles[(y - 1) * Layout.W + x] != Layout.PIT:
						_quad(side, p, Vector3.RIGHT, down, Vector3.BACK)
						_quad(rim, p + Vector3(0, 0.01, -0.14), Vector3.RIGHT, Vector3.BACK * 0.14, Vector3.UP)
						sides += 1
					if x == 0 or tiles[y * Layout.W + x - 1] != Layout.PIT:
						_quad(side, p + Vector3.BACK, Vector3.FORWARD, down, Vector3.RIGHT)
						_quad(rim, p + Vector3(-0.14, 0.01, 0), Vector3.RIGHT * 0.14, Vector3.BACK, Vector3.UP)
						sides += 1
					if x == Layout.W - 1 or tiles[y * Layout.W + x + 1] != Layout.PIT:
						_quad(side, p + Vector3.RIGHT, Vector3.BACK, down, Vector3.LEFT)
						_quad(rim, p + Vector3(1, 0.01, 0), Vector3.RIGHT * 0.14, Vector3.BACK, Vector3.UP)
						sides += 1
					if y == Layout.H - 1 or tiles[(y + 1) * Layout.W + x] != Layout.PIT:
						# This side faces away from the viewer; only its edge shows.
						_quad(rim, p + Vector3(0, 0.01, 1), Vector3.RIGHT, Vector3.BACK * 0.14, Vector3.UP)
						sides += 1
			if tops > 0:
				_mesh(top.commit(), _look[0])
			if sides > 0:
				_mesh(side.commit(), _look[4])
				_mesh(rim.commit(), _look[3])


func _quad(st: SurfaceTool, at: Vector3, u: Vector3, v: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	for p: Vector3 in [at, at + u, at + u + v, at, at + u + v, at + v]:
		st.set_normal(normal)
		st.add_vertex(p)


func _mesh(mesh: Mesh, material: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	_set.add_child(m)


## Wall tiles inside the room, joined into boxes of up to four by three.
func _blocks(tiles: PackedByteArray) -> void:
	var left := tiles.duplicate()
	for y in Layout.H:
		for x in Layout.W:
			if left[y * Layout.W + x] != Layout.WALL or absf(x - 11.5) > _half.x or absf(y - 7.5) > _half.y:
				continue
			var w := 1
			while w < 4 and x + w < 12 + _half.x and left[y * Layout.W + x + w] == Layout.WALL:
				w += 1
			var h := 1
			while h < 3 and y + h < 8 + _half.y and range(w).all(func(k: int) -> bool: return left[(y + h) * Layout.W + x + k] == Layout.WALL):
				h += 1
			for k in w * h:
				left[(y + k / w) * Layout.W + x + k % w] = Layout.FREE
			var mid := Vector3(x - 12 + w / 2.0, 0, y - 8 + h / 2.0)
			_box(Vector3(w, BLOCK, h), mid + Vector3(0, BLOCK / 2, 0), _look[2])
			_box(Vector3(w + 0.14, 0.16, h + 0.14), mid + Vector3(0, BLOCK, 0), _look[3])


## Stretches of wall from -length to length in pieces of at most six, leaving out a doorway.
func _spans(length: float, door: bool) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for whole: Vector2 in ([Vector2(-length, -DOOR), Vector2(DOOR, length)] if door else [Vector2(-length, length)]):
		var n := ceili((whole.y - whole.x) / 6.0)
		for i in n:
			var step := (whole.y - whole.x) / n
			out.append(Vector2(whole.x + i * step, whole.x + (i + 1) * step))
	return out


func _edges(links: int) -> void:
	var w := _half.x
	var d := _half.y
	for s in _spans(w, links & 1 != 0):
		var x := (s.x + s.y) / 2
		_box(Vector3(s.y - s.x, LEDGE + 1, DEPTH), Vector3(x, LEDGE / 2 - 0.5, -d - DEPTH / 2), _look[2])
		_box(Vector3(s.y - s.x, WALL, 1), Vector3(x, LEDGE + WALL / 2, -d - DEPTH - 0.5), _look[1])
	for side: float in [-1.0, 1.0]:
		var door := links & (2 if side > 0 else 8) != 0
		for s in _spans(d, door):
			var z := (s.x + s.y) / 2
			_box(Vector3(DEPTH, LEDGE + 1, s.y - s.x), Vector3(side * (w + DEPTH / 2), LEDGE / 2 - 0.5, z), _look[2])
			_box(Vector3(1, WALL, s.y - s.x), Vector3(side * (w + DEPTH + 0.5), LEDGE + WALL / 2, z), _look[1])
		if door:
			_doorway(Vector3(side * (w + 0.35), 0, 0), side * -PI / 2, Vector3(side * (w + DEPTH / 2 + 0.5), -0.5, 0), Vector3(DEPTH + 1, 1, DOOR * 2))
		_box(Vector3(DEPTH + 1, WALL + LEDGE, DEPTH + 1), Vector3(side * (w + DEPTH / 2 + 0.5), (WALL + LEDGE) / 2, -d - DEPTH / 2 - 0.5), _look[1])
	for s in _spans(w, links & 4 != 0):
		_box(Vector3(s.y - s.x, 0.5, 0.7), Vector3((s.x + s.y) / 2, 0.05, d + 0.35), _look[2])
	if links & 1:
		_doorway(Vector3(0, 0, -d - 0.35), 0.0, Vector3(0, -0.5, -d - DEPTH / 2 - 0.5), Vector3(DOOR * 2, 1, DEPTH + 1))
	if links & 4:
		# An arch here would stand between the viewer and the room.
		_box(Vector3(DOOR * 2, 1, 2.4), Vector3(0, -0.5, d + 1.2), _look[0])
		for x: float in [-DOOR - 0.3, DOOR + 0.3]:
			_box(Vector3(0.7, 1.0, 0.9), Vector3(x, 0.5, d + 0.4), _look[1])
		var bar := Node3D.new()
		_set.add_child(bar)
		for i in 7:
			var post := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.12, 0.75, 0.12)
			post.mesh = b
			post.material_override = Assets.plain(Color(0.3, 0.33, 0.42))
			post.position = Vector3((i - 3) * 0.55, 0.37, d + 0.4)
			bar.add_child(post)
		_grilles.append(bar)


func _doorway(at: Vector3, turn: float, path: Vector3, size: Vector3) -> void:
	_box(size, path, _look[0])
	_prop("gate", at, turn, 1.0)
	_grilles.append(_prop("portcullis", at, turn, 1.0))


## Scenery of a dungeon room, kept clear of doors and fires.
func _dress(floor_: int, links: int) -> void:
	var w := _half.x
	var back := -_half.y - 0.8
	var small: Array = [["coffin", "rubble", "coffin"], ["anvil", "rubble", "anvil"], ["bookpile", "banner", "bookpile"]][floor_]
	for side: float in [-1.0, 1.0]:
		_prop("pillar", Vector3(side * (w - 0.4), LEDGE, back - 0.1), 0.0, 1.0)
		_prop("pillar", Vector3(side * 2.7, LEDGE, back - 0.1), 0.0, 1.0)
		var x := side * w * 0.8
		_ledge_prop(small[rng.randi() % 3], Vector3(x, LEDGE, back))
		_ledge_prop(small[rng.randi() % 3], Vector3(side * (w + 0.8), LEDGE, -_half.y * 0.55))
		if floor_ == 2:
			_window(side * w * 0.8)
	if links & 1 == 0:
		if floor_ == 2:
			_window(0.0)
		_ledge_prop(["coffin", "anvil", "bell"][floor_], Vector3(0, LEDGE, back))


func _ledge_prop(id: String, at: Vector3) -> void:
	var turn := rng.randf_range(-0.4, 0.4)
	if id == "banner":
		if at.z > -_half.y:
			return  # hangs on the back wall only
		at.z = -_half.y - DEPTH + 0.15
		turn = 0.0
	elif at.z > -_half.y:
		turn += -signf(at.x) * PI / 2
	_prop(id, at, turn, 1.0)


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
func _window_material() -> Material:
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
	return m


func _window(x: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.45, 2.9)
	var q := MeshInstance3D.new()
	q.mesh = quad
	q.material_override = _glass
	q.position = Vector3(x, LEDGE + 1.85, -_half.y - DEPTH + 0.02)
	_set.add_child(q)


## Worn ritual circle in the middle of the floor.
func _seal_material() -> Material:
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
	return m


func _seal() -> void:
	var q := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6.16, 6.16)
	q.mesh = plane
	q.material_override = _mark
	q.position.y = 0.012
	_set.add_child(q)


## Fixed scenery of the arena.
func _hall() -> void:
	var back := -_half.y - 0.8
	for x: float in [-9.6, -4.4, 0.0, 4.4, 9.6]:
		_window(x)
	for x: float in [-11.6, -2.2, 2.2, 11.6]:
		_prop("pillar", Vector3(x, LEDGE, back - 0.1), 0.0, 1.0)
	_prop("bell", Vector3(0, LEDGE, back), 0.0, 1.0)
	_prop("coffin", Vector3(-4.5, LEDGE, back), 0.25, 1.0)
	_prop("coffin", Vector3(4.7, LEDGE, back), -0.35, 1.0)
	_prop("coffin", Vector3(-12.85, LEDGE, -2.2), 1.45, 1.0)
	_prop("coffin", Vector3(12.85, LEDGE, -2.6), -1.6, 1.0)
	for x: float in [-7.0, 7.0]:
		_prop("banner", Vector3(x, LEDGE, -_half.y - DEPTH + 0.15), 0.0, 1.0)
	for r: Array in [[-9.4, back, 0.4], [9.2, back, 2.0], [-12.7, 6.6, 1.0], [12.8, 6.2, 2.6], [-12.9, 0.2, 4.0], [12.7, -5.6, 5.0]]:
		_prop("rubble", Vector3(r[0], LEDGE, r[1]), r[2], 1.0)
	for x: float in [-12.8, 12.8]:
		_prop("pillar", Vector3(x, LEDGE, -5.6 if x < 0 else 5.0), 0.0, 1.0)


func _prop(id: String, at: Vector3, turn: float, scale_: float) -> MeshInstance3D:
	if not _art.has(id):
		_art[id] = _load_prop(id)
	var m := MeshInstance3D.new()
	m.mesh = _art[id][0]
	m.material_override = _art[id][1]
	m.position = at
	m.rotation.y = turn
	m.scale = Vector3.ONE * scale_
	_set.add_child(m)
	return m


func _load_prop(id: String) -> Array:
	var mesh := Assets.mesh("prop_" + id)
	var material: ShaderMaterial
	if mesh:
		material = Assets.shaded(mesh.surface_get_material(0))
		material.set_shader_parameter("lift", 0.3)
	else:
		mesh = _fallback(id)
		var tint: Color = {"brazier": Color(0.2, 0.17, 0.16), "bell": Color(0.45, 0.35, 0.16), "coffin": Color(0.26, 0.17, 0.12), "banner": Color(0.26, 0.14, 0.4)}.get(id, Color(0.34, 0.32, 0.38))
		material = Assets.plain(tint)
	return [mesh, material]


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
