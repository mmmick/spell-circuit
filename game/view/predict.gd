extends RefCounted
## Own movement, moved at once from input and pulled gently towards what the host says.
## The host's answer describes the past, so it is compared with where we were back then.

const Data := preload("res://data.gd")
const Layout := preload("res://sim/layout.gd")

const SPEED := 6.0
const DASH_SPEED := 19.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 2.5
const MARGIN := 0.5
const PULL := 0.2

var layout := Layout.new()
var pos := Vector2.ZERO
var active := false
var dash_left := 0.0
var dash_wait := 0.0
var _since_dash := 99.0
var _dash_dir := Vector2.ZERO
var _times := PackedFloat64Array()
var _path := PackedVector2Array()
var _clock := 0.0


func reset(at: Vector2) -> void:
	pos = at
	active = true
	dash_left = 0.0
	_times.clear()
	_path.clear()


func dash(dir: Vector2) -> void:
	dash_left = DASH_TIME
	dash_wait = DASH_COOLDOWN
	_since_dash = 0.0
	_dash_dir = dir


## left: cooldown according to the host. Right after a dash the host may not know of it yet.
func sync_dash(left: float) -> void:
	dash_wait = left if _since_dash > 0.5 else maxf(dash_wait, left)


func step(delta: float, move: Vector2, swift: int) -> void:
	_clock += delta
	_since_dash += delta
	dash_wait -= delta
	var v := move * SPEED * (1.0 + Data.PASSIVES[Data.Passive.SWIFT].value * swift)
	if dash_left > 0.0:
		dash_left -= delta
		v = _dash_dir * DASH_SPEED
	pos = layout.slide(pos, pos + v * delta, MARGIN)
	_times.append(_clock)
	_path.append(pos)
	if _times.size() > 120:
		_times = _times.slice(60)
		_path = _path.slice(60)


## at: host position, age: how long ago it was true.
func correct(at: Vector2, age: float) -> void:
	if not active:
		reset(at)
		return
	var then := pos
	for i in range(_times.size() - 1, -1, -1):
		then = _path[i]
		if _times[i] <= _clock - age:
			break
	var error := at - then
	if error.length() > 2.5:
		reset(at)
		return
	error *= PULL
	pos = layout.slide(pos, pos + error, MARGIN)
	for i in _path.size():
		_path[i] += error
