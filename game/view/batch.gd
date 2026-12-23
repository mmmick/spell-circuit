extends MultiMeshInstance3D
## A MultiMesh refilled every frame: begin(), add() per item, flush().

const STRIDE := 16

var buffer := PackedFloat32Array()
var count := 0
var cap := 0


## data_as_color: extra four floats arrive as COLOR, otherwise as INSTANCE_CUSTOM.
func setup(mesh: Mesh, capacity: int, material: Material, priority: int, data_as_color := true) -> void:
	cap = capacity
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = data_as_color
	multimesh.use_custom_data = not data_as_color
	multimesh.mesh = mesh
	multimesh.instance_count = cap
	multimesh.visible_instance_count = 0
	if material is ShaderMaterial:
		material.render_priority = priority
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 24, 40))
	buffer.resize(cap * STRIDE)
	for i in cap:
		buffer[i * STRIDE] = 1.0
		buffer[i * STRIDE + 5] = 1.0
		buffer[i * STRIDE + 10] = 1.0
	# One instance far below the room makes the browser compile the shader during loading.
	add(Vector3(0, -200, 0), Vector3.ONE, 0.0, 0.0, 0.0, 0.0, 0.0)
	flush()


func begin() -> void:
	count = 0


func add(at: Vector3, size: Vector3, turn: float, r: float, g: float, b: float, a: float) -> void:
	if count >= cap:
		return
	var o := count * STRIDE
	var c := cos(turn)
	var s := sin(turn)
	buffer[o] = c * size.x
	buffer[o + 1] = 0.0
	buffer[o + 2] = s * size.z
	buffer[o + 3] = at.x
	buffer[o + 4] = 0.0
	buffer[o + 5] = size.y
	buffer[o + 6] = 0.0
	buffer[o + 7] = at.y
	buffer[o + 8] = -s * size.x
	buffer[o + 9] = 0.0
	buffer[o + 10] = c * size.z
	buffer[o + 11] = at.z
	buffer[o + 12] = r
	buffer[o + 13] = g
	buffer[o + 14] = b
	buffer[o + 15] = a
	count += 1


func add_transform(x: Transform3D, r: float, g: float, b: float, a: float) -> void:
	if count >= cap:
		return
	var o := count * STRIDE
	for row in 3:
		buffer[o + row * 4] = x.basis.x[row]
		buffer[o + row * 4 + 1] = x.basis.y[row]
		buffer[o + row * 4 + 2] = x.basis.z[row]
		buffer[o + row * 4 + 3] = x.origin[row]
	buffer[o + 12] = r
	buffer[o + 13] = g
	buffer[o + 14] = b
	buffer[o + 15] = a
	count += 1


func flush() -> void:
	if count > 0:
		multimesh.buffer = buffer
	multimesh.visible_instance_count = count
