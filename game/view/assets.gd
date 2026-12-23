extends RefCounted
## Loads optional art. Everything here returns null or a fallback when a file is missing.

const Data := preload("res://data.gd")
const MODEL := preload("res://view/shaders/model.gdshader")


static func load_or_null(path: String) -> Resource:
	return load(path) if ResourceLoader.exists(path) else null


static func icon(name: String) -> Texture2D:
	return load_or_null("res://assets/icons/%s.svg" % name) as Texture2D


static func model(name: String) -> Node3D:
	var packed := load_or_null("res://assets/models/%s.glb" % name) as PackedScene
	return packed.instantiate() as Node3D if packed else null


## First mesh of a single-mesh model, with the node's own transform baked in.
static func mesh(name: String) -> Mesh:
	var root := model(name)
	if not root:
		return null
	var found: Mesh = null
	for n: MeshInstance3D in meshes(root):
		var at := Transform3D.IDENTITY
		var step: Node = n
		while step is Node3D:
			at = (step as Node3D).transform * at
			step = step.get_parent()
		found = n.mesh
		if not at.is_equal_approx(Transform3D.IDENTITY):
			var st := SurfaceTool.new()
			st.append_from(n.mesh, 0, at)
			var material := n.mesh.surface_get_material(0)
			found = st.commit()
			found.surface_set_material(0, material)
		break
	root.free()
	return found


static func meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root)
	for c in root.get_children():
		out.append_array(meshes(c))
	return out


## Moves the look of an imported material into one of our shaders.
static func shaded(source: Material, shader: Shader = MODEL) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	var s := source as BaseMaterial3D
	if s:
		m.set_shader_parameter("albedo", s.albedo_color)
		m.set_shader_parameter("use_vertex_colour", 1.0 if s.vertex_color_use_as_albedo else 0.0)
		if s.albedo_texture:
			m.set_shader_parameter("tex", s.albedo_texture)
		if s.emission_enabled and s.emission_texture:
			m.set_shader_parameter("glow", s.emission_texture)
	return m


static func plain(color: Color, shader: Shader = MODEL) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("use_vertex_colour", 0.0)
	return m


## Effect material that knows the element palette. Collect it to receive the clock.
static func effect(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	var colors := PackedColorArray(Data.COLORS)
	colors.append(Data.DANGER)
	m.set_shader_parameter("palette", colors)
	return m


static func lathe(points: PackedVector2Array, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		for j in points.size() - 1:
			var p := points[j]
			var q := points[j + 1]
			var v := [
				Vector3(sin(a) * p.x, p.y, cos(a) * p.x), Vector3(sin(b) * p.x, p.y, cos(b) * p.x),
				Vector3(sin(b) * q.x, q.y, cos(b) * q.x), Vector3(sin(a) * q.x, q.y, cos(a) * q.x)]
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(v[k])
	st.generate_normals()
	return st.commit()
