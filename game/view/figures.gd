extends Node3D
## The players' casters. Skeleton clips play only for skills; all other motion is procedural.

const Data := preload("res://data.gd")
const Assets := preload("res://view/assets.gd")
const Track := preload("res://view/track.gd")

const COUNT := 4


class Figure:
	var root := Node3D.new()
	var body := Node3D.new()
	var lamp := OmniLight3D.new()
	var model: Node3D
	var player: AnimationPlayer
	var skeleton: Skeleton3D
	var materials: Array[ShaderMaterial] = []
	var track := Track.new(Vector2.ZERO)
	var cls := -1
	var hp := 0.0
	var hurt := 0.0
	var dash := 0.0
	var fall := 0.0
	var settle := 0.0
	var yaw := 0.0
	var lean := Vector2.ZERO
	var stride := 0.0
	var last_dash := 0.0
	var legs := [-1, -1]


var figures: Array[Figure] = []
var _clock := 0.0


func _ready() -> void:
	for i in COUNT:
		var f := Figure.new()
		f.root.add_child(f.body)
		f.lamp.omni_range = 6.0
		f.lamp.light_energy = 1.1
		f.lamp.light_color = Color(1.0, 0.88, 0.74)
		f.lamp.position = Vector3(0, 2.6, 0.9)
		f.root.add_child(f.lamp)
		f.root.visible = false
		add_child(f.root)
		figures.append(f)


func shown(slot: int) -> bool:
	return slot >= 0 and slot < COUNT and figures[slot].root.visible


func at(slot: int) -> Vector2:
	return figures[slot].track.now


## Called once per new snapshot. Returns slots that dashed since the last one.
func accept(players: Dictionary, interval: float) -> Array[int]:
	var dashed: Array[int] = []
	for slot in COUNT:
		var f := figures[slot]
		if not players.has(slot):
			f.root.visible = false
			continue
		var p: Dictionary = players[slot]
		if f.cls != p.cls:
			_dress(f, p.cls)
		if not f.root.visible:
			f.root.visible = true
			f.track.jump(p.pos)
			f.hp = p.hp
			f.fall = 1.0 if p.downed else 0.0
		f.track.aim_for(p.pos, interval)
		if p.hp < f.hp - 0.5:
			f.hurt = 1.0
		f.hp = p.hp
		if p.dash > f.last_dash + 0.3:
			dashed.append(slot)
			f.dash = 1.0
		f.last_dash = p.dash
	return dashed


func animate(delta: float, k: float, players: Dictionary, own: int, own_pos: Vector2, own_aim: Vector2) -> void:
	_clock += delta
	for slot in COUNT:
		var f := figures[slot]
		if not f.root.visible or not players.has(slot):
			continue
		var p: Dictionary = players[slot]
		var before := f.track.now
		var aim: Vector2 = p.aim
		if slot == own:
			f.track.now = own_pos
			aim = own_aim
		else:
			f.track.advance(k)
		var step := f.track.now - before
		if step.length() > 1.5:
			step = Vector2.ZERO
		var v := (step / maxf(delta, 0.001)).limit_length(8.0) / 6.0
		f.lean = f.lean.lerp(v, 1.0 - exp(-14.0 * delta))
		var run := minf(f.lean.length(), 1.0)
		f.stride += delta * (4.0 + 9.0 * run)
		f.hurt = maxf(0.0, f.hurt - delta * 5.0)
		f.dash = maxf(0.0, f.dash - delta * 5.0)
		f.fall = move_toward(f.fall, 1.0 if p.downed else 0.0, delta * (4.0 if p.downed else 2.5))
		f.yaw = lerp_angle(f.yaw, atan2(aim.x, aim.y), 1.0 - exp(-22.0 * delta))
		var up := 1.0 - f.fall
		var hop := absf(sin(f.stride)) * 0.15 * run * up
		var breath := sin(_clock * 2.4 + slot * 1.7) * 0.018 * (1.0 - run)
		var squash := breath - 0.14 * f.hurt - 0.2 * f.dash + (hop - 0.07) * 0.5 * run
		var axis := Vector3(f.lean.y, 0, -f.lean.x)
		var tilt := Basis.IDENTITY
		if axis.length() > 0.02:
			tilt = Basis(axis.normalized(), minf(axis.length(), 1.4) * (0.22 + 0.45 * f.dash) * up)
		# Fall over backwards with a small bounce at the end.
		var drop := f.fall * f.fall * 1.5 - sin(clampf(f.fall * 3.0 - 2.0, 0.0, 1.0) * PI) * 0.18
		f.body.basis = tilt * Basis(Vector3.UP, f.yaw) * Basis(Vector3.RIGHT, -drop - 0.3 * f.hurt * up) \
			* Basis.from_scale(Vector3(1.0 - squash * 0.5, 1.0 + squash, 1.0 - squash * 0.5))
		f.body.position.y = hop + 0.34 * f.fall
		f.root.position = Vector3(f.track.now.x, 0, f.track.now.y)
		f.lamp.light_energy = 1.1 - 0.7 * f.fall
		var flash := Color(1.0, 0.85, 0.8, f.hurt * 0.8)
		if f.dash > 0.0:
			flash = Color(0.8, 0.9, 1.0, f.dash * 0.55)
		for m in f.materials:
			m.set_shader_parameter("flash", flash)
			m.set_shader_parameter("grey", f.fall * 0.8)
		_settle(f, delta)
		for side in 2:
			if f.legs[side] >= 0:  # no clip moves the legs
				var swing := sin(f.stride + side * PI) * 0.7 * run * up
				var rest := f.skeleton.get_bone_rest(f.legs[side]).basis.get_rotation_quaternion()
				f.skeleton.set_bone_pose_rotation(f.legs[side], Quaternion(Vector3.RIGHT, swing) * rest)


func cast(slot: int, skill: int) -> void:
	if not shown(slot) or skill < 0 or skill >= Data.SKILLS.size():
		return
	var f := figures[slot]
	var clip: String = Data.SKILLS[skill].clip
	if f.player and f.player.has_animation(clip):
		# Fast skills repeat before a clip could end, so it is sped up to fit.
		var length := f.player.get_animation(clip).length
		f.settle = 0.0
		f.player.stop()
		f.player.play(clip, 0.05, clampf(length / Data.SKILLS[skill].cd, 1.0, 1.8))
	else:
		f.lean += Vector2(sin(f.yaw), cos(f.yaw)) * 0.8


## Blends the skeleton back to its rest pose after a clip.
func _settle(f: Figure, delta: float) -> void:
	if f.settle <= 0.0 or not f.skeleton:
		return
	f.settle -= delta
	if f.settle <= 0.0:
		f.skeleton.reset_bone_poses()
		return
	var k := 1.0 - exp(-22.0 * delta)
	for b in f.skeleton.get_bone_count():
		var rest := f.skeleton.get_bone_rest(b)
		f.skeleton.set_bone_pose_rotation(b, f.skeleton.get_bone_pose_rotation(b).slerp(rest.basis.get_rotation_quaternion(), k))
		f.skeleton.set_bone_pose_position(b, f.skeleton.get_bone_pose_position(b).lerp(rest.origin, k))


func _dress(f: Figure, cls: int) -> void:
	f.cls = cls
	if f.model:
		f.model.queue_free()
	f.materials.clear()
	f.player = null
	f.skeleton = null
	f.settle = 0.0
	f.legs = [-1, -1]
	f.model = Assets.model("caster_" + Data.CLASSES[cls].id)
	if f.model:
		for m in Assets.meshes(f.model):
			for s in m.mesh.get_surface_count():
				var mat := Assets.shaded(m.mesh.surface_get_material(s))
				_character(mat)
				m.set_surface_override_material(s, mat)
				f.materials.append(mat)
		f.player = f.model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var bones := f.model.find_children("*", "Skeleton3D", true, false)
		f.skeleton = bones[0] if not bones.is_empty() else null
		if f.skeleton:
			f.legs = [f.skeleton.find_bone("leg_l"), f.skeleton.find_bone("leg_r")]
		if f.player:
			f.player.stop()
			f.player.animation_finished.connect(func(_clip: StringName) -> void: f.settle = 0.2)
	else:
		f.model = _fallback(f, Data.CLASSES[cls].color)
	f.body.add_child(f.model)


func _character(m: ShaderMaterial) -> void:
	m.set_shader_parameter("lift", 0.22)
	m.set_shader_parameter("dither", 0.0)


## Robe, head and pointy hat out of simple shapes.
func _fallback(f: Figure, color: Color) -> Node3D:
	var root := Node3D.new()
	var cloth := Assets.plain(color)
	var skin := Assets.plain(Color(0.85, 0.65, 0.5))
	for part: Array in [
			[[Vector2(0.44, 0), Vector2(0.3, 0.5), Vector2(0.2, 1.02), Vector2(0, 1.08)], cloth],
			[[Vector2(0.0, 0.98), Vector2(0.2, 1.05), Vector2(0.2, 1.3), Vector2(0, 1.36)], skin],
			[[Vector2(0.38, 1.26), Vector2(0.17, 1.34), Vector2(0, 1.8)], cloth]]:
		var m := MeshInstance3D.new()
		m.mesh = Assets.lathe(part[0], 7)
		m.material_override = part[1]
		root.add_child(m)
	for mat: ShaderMaterial in [cloth, skin]:
		_character(mat)
		f.materials.append(mat)
	return root
