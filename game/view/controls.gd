extends Node
## Player input. Presses are taken only after the UI had its chance, so clicking a button never casts.

signal menu_key(key: Key)

const HOLD := 0.08  # a short tap still lasts long enough to be sent
const KEYS := {KEY_Q: 2, KEY_E: 3, KEY_SPACE: 4}

var _down := [false, false, false, false, false]
var _until := [0.0, 0.0, 0.0, 0.0, 0.0]
var _clock := 0.0


func _process(delta: float) -> void:
	_clock += delta


func _input(event: InputEvent) -> void:
	# Releases count everywhere, also over a panel that opened while the button was held.
	if event is InputEventMouseButton and not event.pressed:
		_release(event.button_index - 1)
	elif event is InputEventKey and not event.pressed and KEYS.has(event.physical_keycode):
		_release(KEYS[event.physical_keycode])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index <= MOUSE_BUTTON_RIGHT:
		_press(event.button_index - 1)
	elif event is InputEventKey and event.pressed and not event.echo:
		if KEYS.has(event.physical_keycode):
			_press(KEYS[event.physical_keycode])
		menu_key.emit(event.physical_keycode)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()


func release_all() -> void:
	_down.fill(false)
	_until.fill(0.0)


func buttons() -> int:
	var bits := 0
	for i in 5:
		if _down[i] or _clock < _until[i]:
			bits |= 1 << i
	return bits


func move() -> Vector2:
	return Vector2(_axis(KEY_A, KEY_D), _axis(KEY_W, KEY_S)).limit_length(1.0)


func _axis(low: Key, high: Key) -> float:
	return float(Input.is_physical_key_pressed(high)) - float(Input.is_physical_key_pressed(low))


func _press(i: int) -> void:
	_down[i] = true
	_until[i] = _clock + HOLD


func _release(i: int) -> void:
	if i >= 0 and i < 5:
		_down[i] = false
