extends Node3D
## Everything magical: shots, zones, walls, prisms, beams, meteors, bursts and ground marks.
## Draw order: marks and zones, uprights, beams, shots, bursts, then telegraphs, foes, enemy shots.

const Data := preload("res://data.gd")
const Assets := preload("res://view/assets.gd")
const Batch := preload("res://view/batch.gd")
const MODEL := preload("res://view/shaders/model.gdshader")

const SHOTS := 400
const BURSTS := 56
const LIGHTS := 3
const ENEMY := 6
enum Burst { BLEND, EXPLODE, PUFF }

var marks := Batch.new()  # under everything
var dangers := Batch.new()  # above allied effects
var _shots := Batch.new()
var _glows := Batch.new()
var _enemy_shots := Batch.new()
var _zones := Batch.new()
var _uprights := Batch.new()
var _prisms := Batch.new()
var _beams := Batch.new()
var _bursts := Batch.new()
var _enemy_bursts := Batch.new()
var _materials: Array[ShaderMaterial] = []
var _lights: Array[OmniLight3D] = []
var _live: Array[PackedFloat32Array] = []  # x, z, element, kind, age, duration, radius, seed
var _clock := 0.0


func _ready() -> void:
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	var strip := PlaneMesh.new()
	strip.size = Vector2(1, 2)
	var quad := QuadMesh.new()
	_effect(marks, flat, 96, preload("res://view/shaders/mark.gdshader"), 0)
	_effect(_zones, flat, 24, preload("res://view/shaders/zone.gdshader"), 1)
	_effect(_glows, flat, SHOTS, preload("res://view/shaders/glow.gdshader"), 2)
	_effect(_uprights, quad, 24 * 11, preload("res://view/shaders/upright.gdshader"), 3)
	_effect(_beams, strip, 8, preload("res://view/shaders/beam.gdshader"), 4)
	_effect(_shots, quad, SHOTS, preload("res://view/shaders/shot.gdshader"), 5)
	_effect(_bursts, quad, BURSTS, preload("res://view/shaders/burst.gdshader"), 6)
	_effect(dangers, flat, 64, preload("res://view/shaders/mark.gdshader"), 8)
	_effect(_enemy_bursts, quad, 16, preload("res://view/shaders/burst.gdshader"), 12)
	_effect(_enemy_shots, quad, 120, preload("res://view/shaders/enemy_shot.gdshader"), 20)
	var prism := Assets.mesh("prop_prism")
	var look: ShaderMaterial
	if prism:
		look = Assets.shaded(prism.surface_get_material(0))
	else:
		prism = Assets.lathe([Vector2(0, 0.1), Vector2(0.42, 0.8), Vector2(0.3, 1.2), Vector2(0, 1.7)], 6)
		look = Assets.plain(Data.COLORS[Data.El.ARCANE])
	look.set_shader_parameter("lift", 0.8)
	_prisms.setup(prism, 24, look, 0)
	add_child(_prisms)
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.omni_range = 5.0
		l.light_energy = 0.0
		add_child(l)
		_lights.append(l)


func _effect(b: Batch, mesh: Mesh, cap: int, shader: Shader, priority: int) -> void:
	var m := Assets.effect(shader)
	b.setup(mesh, cap, m, priority)
	_materials.append(m)
	add_child(b)


func burst(at: Vector2, element: int, kind: Burst, radius: float) -> void:
	if _live.size() >= BURSTS:
		_live.pop_front()
	var length: float = [0.28, 0.38, 0.32][kind]
	_live.append(PackedFloat32Array([at.x, at.y, element, kind, 0.0, length, radius, randf()]))


func clear() -> void:
	_live.clear()


## Call before anything adds to marks or dangers.
func begin() -> void:
	marks.begin()
	dangers.begin()


func animate(delta: float, snap: Dictionary, snap_age: float) -> void:
	_clock += delta
	for m in _materials:
		m.set_shader_parameter("t", _clock)
	_draw_shots(snap, snap_age)
	_draw_zones(snap.get("zones", []))
	_draw_beams(snap.get("beams", []))
	_draw_bursts(delta)
	marks.flush()
	dangers.flush()


func _draw_shots(snap: Dictionary, snap_age: float) -> void:
	var ahead := minf(snap_age, 0.15)
	var pos: PackedVector2Array = snap.get("pos", PackedVector2Array())
	var n := mini(pos.size(), SHOTS)
	if n > 0:
		var vel: PackedVector2Array = snap.vel
		var element: PackedByteArray = snap.element
		var sizes: PackedByteArray = snap.size
		var buffer := _shots.buffer
		_shots.buffer = PackedFloat32Array()  # sole owner while writing, so no copy is made
		var o := 0
		for i in n:
			var v := vel[i]
			var at := pos[i] + v * ahead
			var a := v.angle()
			buffer[o + 3] = at.x
			buffer[o + 7] = 0.6
			buffer[o + 11] = at.y
			buffer[o + 12] = element[i]
			buffer[o + 13] = sizes[i]
			buffer[o + 14] = a
			buffer[o + 15] = absf(a) * 0.318
			o += 16
		_shots.buffer = buffer
		_shots.multimesh.buffer = buffer
		_glows.multimesh.buffer = buffer
	_shots.multimesh.visible_instance_count = n
	_glows.multimesh.visible_instance_count = n
	var epos: PackedVector2Array = snap.get("epos", PackedVector2Array())
	var evel: PackedVector2Array = snap.get("evel", PackedVector2Array())
	_enemy_shots.begin()
	for i in epos.size():
		var at := epos[i] + evel[i] * ahead
		_enemy_shots.add(Vector3(at.x, 0.6, at.y), Vector3.ONE, 0.0, ENEMY, 0.0, 0.0, fposmod(i * 0.37, 1.0))
	_enemy_shots.flush()


func _draw_zones(zones: Array) -> void:
	_zones.begin()
	_uprights.begin()
	_prisms.begin()
	for i in zones.size():
		var z: Dictionary = zones[i]
		var at := Vector3(z.pos.x, 0.022 + 0.001 * i, z.pos.y)
		var r: float = z.radius
		match int(z.shape):
			Data.Shape.WALL:
				var along := Vector2.from_angle(z.angle)
				var ease_ := minf(z.life * 6.0, 1.0)
				_zones.add(at, Vector3(r, 1, 0.5), -z.angle, z.el, 2.0, z.life, r)
				var n := clampi(int(r * 3.2), 5, 11)
				for k in n:
					var u := (k + 0.5) / n * 2.0 - 1.0
					var s := fposmod(k * 0.618 + z.id * 0.31, 1.0)
					var p: Vector2 = z.pos + along * u * r + along.orthogonal() * (s - 0.5) * 0.3
					if absf(p.x) > 12.2 or absf(p.y) > 8.2:
						continue
					_uprights.add(Vector3(p.x, 0, p.y), Vector3.ONE, 0.0, z.el, (1.15 + 0.45 * s) * ease_, 0.36, s)
			Data.Shape.PRISM:
				_zones.add(at, Vector3(r, 1, r), 0.0, z.el, 3.0, z.life, r)
				var fade := minf(z.life * 10.0, 1.0)
				var hover := Vector3(z.pos.x, 0.12 + 0.08 * sin(_clock * 2.5 + i), z.pos.y)
				_prisms.add(hover, Vector3.ONE * fade, _clock * 1.4, 1.0, 1.0, 1.0, 1.0)
			Data.Shape.METEOR:
				_zones.add(at, Vector3(r, 1, r), 0.0, Data.El.FIRE, 1.0, z.life, r)
				var h: float = z.life * 11.0
				_uprights.add(Vector3(z.pos.x + z.life * 3.0, h, z.pos.y - 0.1), Vector3.ONE, 0.0, 7.0, 3.0, 0.62, i * 0.3)
			_:
				_zones.add(at, Vector3(r, 1, r), 0.0, z.el, 0.0, z.life, r)
	_zones.flush()
	_uprights.flush()
	_prisms.flush()


func _draw_beams(beams: Array) -> void:
	_beams.begin()
	for i in beams.size():
		var b: Dictionary = beams[i]
		var d: Vector2 = b.to - b.from
		var mid: Vector2 = (b.to + b.from) * 0.5
		_beams.add(Vector3(mid.x, 0.7, mid.y), Vector3(maxf(d.length(), 0.1), 1, 0.36), -d.angle(), b.el, d.length(), b.life, i * 0.3)
	_beams.flush()


func _draw_bursts(delta: float) -> void:
	_bursts.begin()
	_enemy_bursts.begin()
	for i in range(_live.size() - 1, -1, -1):
		_live[i][4] += delta / _live[i][5]
		if _live[i][4] >= 1.0:
			_live.remove_at(i)
	for f in _live:
		var b := _enemy_bursts if f[2] == ENEMY else _bursts
		b.add(Vector3(f[0], 0.1 if f[3] == Burst.EXPLODE else 0.7, f[1]), Vector3.ONE, 0.0, f[2], f[3] + f[4] * 0.99, f[6], f[7])
	_bursts.flush()
	_enemy_bursts.flush()
	# The newest flashes get the few real lights.
	for i in LIGHTS:
		var j := _live.size() - 1 - i
		if j < 0:
			_lights[i].light_energy = 0.0
			continue
		var f := _live[j]
		_lights[i].position = Vector3(f[0], 1.2, f[1])
		_lights[i].light_color = Data.DANGER if f[2] == ENEMY else Data.COLORS[int(f[2])]
		_lights[i].light_energy = 1.8 * (1.0 - f[4])
