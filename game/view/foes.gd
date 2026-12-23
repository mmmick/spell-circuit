extends Node3D
## Foes: one MultiMesh per kind plus a danger outline. Motion between snapshots is procedural.

const Data := preload("res://data.gd")
const Sim := preload("res://sim.gd")
const Assets := preload("res://view/assets.gd")
const Batch := preload("res://view/batch.gd")
const Track := preload("res://view/track.gd")
const FOE := preload("res://view/shaders/foe.gdshader")
const OUTLINE := preload("res://view/shaders/foe_outline.gdshader")
const BAR := preload("res://view/shaders/bar.gdshader")

const CAP := 64
const DEATH := 0.45
const RISE := 0.35
const CONE := 4.5  # drawn length of a shot cone; the shots themselves fly on


class State:
	var kind := 0
	var track: Track
	var yaw := 0.0
	var goal_yaw := 0.0
	var hp := 1.0
	var flash := 0.0
	var windup := 0.0
	var shown_windup := 0.0
	var tell := {}
	var lane_from := Vector2.ZERO
	var lane_left := 0.0
	var age := 0.0
	var seed_ := 0.0
	var scale := 1.0
	var stamp := 0


var states := {}
var bars := Batch.new()
var _batches: Array[Batch] = []
var _outlines: Array[MultiMeshInstance3D] = []
var _dead: Array[Array] = []  # kind, position, yaw, age
var _stamp := 0
var _clock := 0.0


func _ready() -> void:
	for kind in Data.FOES.size():
		var mesh := Assets.mesh("foe_" + Data.FOES[kind].id)
		var mat: ShaderMaterial
		if mesh:
			mat = Assets.shaded(mesh.surface_get_material(0), FOE)
		else:
			mesh = _fallback(kind)
			mat = Assets.plain(Color(0.42, 0.13, 0.17).lerp(Color(0.3, 0.28, 0.34), (kind % 3) * 0.35), FOE)
		var b := Batch.new()
		b.setup(mesh, 4 if Data.BOSSES.has(kind) else CAP, mat, 10, false)
		add_child(b)
		_batches.append(b)
		var o := MultiMeshInstance3D.new()
		o.multimesh = b.multimesh
		o.custom_aabb = b.custom_aabb
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var om := ShaderMaterial.new()
		om.shader = OUTLINE
		om.render_priority = 9
		o.material_override = om
		add_child(o)
	var bar := ShaderMaterial.new()
	bar.shader = BAR
	bars.setup(QuadMesh.new(), CAP, bar, 21)
	add_child(bars)


func accept(foes: Array, interval: float, burial: bool) -> void:
	_stamp += 1
	for f: Dictionary in foes:
		var s: State = states.get(f.id)
		if not s or s.kind != f.kind:
			s = State.new()
			s.kind = clampi(f.kind, 0, Data.FOES.size() - 1)
			s.track = Track.new(f.pos)
			s.hp = f.hp
			s.yaw = PI / 2 - f.angle
			s.seed_ = fposmod(f.id * 0.618, 1.0)
			s.scale = Data.ELITE_SIZE if f.get("elite", false) else 1.0
			states[f.id] = s
		s.track.aim_for(f.pos, interval)
		s.goal_yaw = PI / 2 - f.angle  # models face +Z
		if f.hp < s.hp - 0.001:
			s.flash = 1.0
		s.hp = f.hp
		s.windup = f.windup
		if f.windup > 0.0:
			s.tell = f.get("tell", {})
			s.lane_from = f.pos
			s.lane_left = float(s.tell.get("size", 0.0)) / Sim.CHARGE_SPEED if s.tell.get("shape", 0) == 2 else 0.0
		s.stamp = _stamp
	for id: int in states.keys():
		var s: State = states[id]
		if s.stamp != _stamp:
			if burial and _dead.size() < CAP:
				_dead.append([s.kind, s.track.now, s.yaw, 0.0, s.scale])
			states.erase(id)


## Another room: nothing of the old one stays.
func forget() -> void:
	states.clear()
	_dead.clear()


## marks_below: shadows. marks_danger: attack telegraphs.
func animate(delta: float, k: float, marks_below: Batch, marks_danger: Batch) -> void:
	_clock += delta
	for b in _batches:
		b.begin()
	bars.begin()
	var turn := 1.0 - exp(-12.0 * delta)
	for id: int in states:
		var s: State = states[id]
		s.track.advance(k)
		s.age += delta
		s.flash = maxf(0.0, s.flash - delta * 7.0)
		s.yaw = lerp_angle(s.yaw, s.goal_yaw, turn)
		s.shown_windup = lerpf(s.shown_windup, s.windup, 1.0 - exp(-20.0 * delta))
		var info: Dictionary = Data.FOES[s.kind]
		var boss := Data.BOSSES.has(s.kind)
		var radius: float = info.radius * s.scale
		var pace := clampf(s.track.speed / 2.0, 0.0, 1.0) * (1.0 - s.shown_windup)
		var beat := sin(_clock * (5.0 if boss else 9.0) + s.seed_ * TAU)
		var hop := absf(beat) * pace * (0.1 if boss else 0.2)
		var squash := (hop - 0.08) * 0.8 + 0.03 * sin(_clock * 3.0 + s.seed_ * 9.0) - 0.2 * s.shown_windup
		var rise := clampf(s.age / RISE, 0.0, 1.0)
		var shake := 0.05 * s.shown_windup * sin(_clock * 55.0)
		var basis_ := Basis(Vector3.UP, s.yaw) * Basis(Vector3.RIGHT, 0.14 * pace - 0.3 * s.shown_windup - 0.2 * s.flash) \
			* Basis(Vector3.BACK, beat * 0.08 * pace) * Basis.from_scale(Vector3(1.0 - squash * 0.5, (1.0 + squash) * rise, 1.0 - squash * 0.5) * s.scale)
		var at := Vector3(s.track.now.x + shake, hop, s.track.now.y)
		_batches[s.kind].add_transform(Transform3D(basis_, at), s.flash, s.shown_windup, s.seed_, 1.0 - rise)
		marks_below.add(Vector3(at.x, 0.016, at.z), Vector3.ONE * radius * 1.15, 0.0, 0.0, 0.0, radius * 1.15, 0.0)
		if boss or s.scale > 1.0:  # bosses are wider than what can be hit, champions should stand out
			marks_danger.add(Vector3(at.x, 0.045, at.z), Vector3.ONE * radius, 0.0, 1.0, 0.45, radius, 6.0)
		if s.shown_windup > 0.03:
			_draw_tell(s, marks_danger)
		if s.lane_left > 0.0:
			_draw_lane(s, radius, marks_danger)
			if s.windup <= 0.0:
				s.lane_left -= delta
		if s.hp < 0.999 and not boss:
			bars.add(Vector3(at.x, radius * 2.0 + 1.0, at.z), Vector3.ONE, 0.0, s.hp, radius + 0.1, 0.0, 0.0)
	for i in range(_dead.size() - 1, -1, -1):
		var d := _dead[i]
		d[3] += delta / DEATH
		if d[3] >= 1.0:
			_dead.remove_at(i)
			continue
		var a: float = d[3]
		var where: Vector2 = d[1]
		var tip := Basis(Vector3.UP, d[2]) * Basis(Vector3.RIGHT, -minf(a * 2.6, 1.5)) * Basis.from_scale(Vector3(1.0 + a * 0.3, 1.0 - a * 0.4, 1.0 + a * 0.3) * d[4])
		_batches[d[0]].add_transform(Transform3D(tip, Vector3(where.x, 0.1, where.y)), 1.0 - a * 2.0 if a < 0.5 else 0.0, 0.0, 0.0, maxf(a, 0.01))
	for b in _batches:
		b.flush()
	bars.flush()


## The lane stays where the charge began until it is over. It reaches past the end by the body's own radius.
func _draw_lane(s: State, radius: float, marks: Batch) -> void:
	var half: float = (s.tell.size + radius) * 0.5
	var angle: float = s.tell.angle
	var mid := s.lane_from + Vector2.from_angle(angle) * half
	marks.add(Vector3(mid.x, 0.05, mid.y), Vector3(radius, 1.0, half), PI / 2 - angle, 4.0,
		s.shown_windup if s.windup > 0.0 else 1.0, half, radius)


## Marks the area that the coming attack will really hit.
func _draw_tell(s: State, marks: Batch) -> void:
	var at := Vector3(s.track.now.x, 0.05, s.track.now.y)
	var size: float = s.tell.get("size", 0.0)
	var angle: float = s.tell.get("angle", 0.0)
	match int(s.tell.get("shape", 0)):
		1:
			marks.add(at, Vector3.ONE * size, 0.0, 3.0, s.shown_windup, size, 6.0)
		3:
			marks.add(at, Vector3.ONE * CONE, PI / 2 - angle, 5.0, s.shown_windup, CONE, maxf(size, 0.16))  # a single shot still needs a visible line


func boss() -> State:
	for id: int in states:
		if Data.BOSSES.has(states[id].kind):
			return states[id]
	return null


func _fallback(kind: int) -> Mesh:
	var r: float = Data.FOES[kind].radius
	var h := r * 2.0 + 0.6
	match kind:
		Data.Foe.RUSHER:
			return Assets.lathe([Vector2(r, 0), Vector2(r * 0.8, h * 0.6), Vector2(0, h)], 4)
		Data.Foe.SHOOTER:
			return Assets.lathe([Vector2(r * 0.6, 0), Vector2(r * 0.4, h * 0.6), Vector2(r, h * 0.75), Vector2(0, h)], 6)
		Data.Foe.SHIELD:
			return Assets.lathe([Vector2(r, 0), Vector2(r, h * 0.8), Vector2(0, h)], 4)
		Data.Foe.BOMBER:
			return Assets.lathe([Vector2(r * 0.4, 0), Vector2(r, h * 0.35), Vector2(r * 0.8, h * 0.7), Vector2(0, h * 0.85)], 7)
		Data.Foe.SPLITTER:
			return Assets.lathe([Vector2(r, 0), Vector2(r * 1.1, h * 0.3), Vector2(r * 0.5, h * 0.8), Vector2(0, h * 0.85)], 8)
		Data.Foe.WARDEN:
			return Assets.lathe([Vector2(r, 0), Vector2(r * 0.7, h * 0.5), Vector2(r, h * 0.75), Vector2(r * 0.3, h * 0.8), Vector2(r * 0.35, h), Vector2(0, h * 1.1)], 6)
	return Assets.lathe([Vector2(r, 0.1), Vector2(r * 0.8, h * 0.3), Vector2(r * 0.6, h * 0.75), Vector2(r * 0.3, h), Vector2(0, h * 1.1)], 9)
