extends RefCounted
## Smooth position between snapshots: glides from where the thing was shown to where it is now.

var from := Vector2.ZERO
var to := Vector2.ZERO
var now := Vector2.ZERO
var speed := 0.0  # units per second, from the last two snapshots


func _init(at: Vector2) -> void:
	jump(at)


func jump(at: Vector2) -> void:
	from = at
	to = at
	now = at
	speed = 0.0


func aim_for(at: Vector2, interval: float) -> void:
	if at.distance_squared_to(now) > 9.0:
		jump(at)
		return
	speed = to.distance_to(at) / interval
	from = now
	to = at


func advance(k: float) -> void:
	now = from.lerp(to, minf(k, 1.0))
