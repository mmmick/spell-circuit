extends Control
## The known part of the floor. Unvisited rooms are hollow; the room we are in is outlined in white.

const Data := preload("res://data.gd")
const Kit := preload("res://view/ui_kit.gd")
const STEP := Vector2(38, 29)
const ROOM := Vector2(28, 19)
const DIRS: Array[Vector2] = [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]

var _map := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_map(map: Dictionary) -> void:
	visible = not map.get("rooms", []).is_empty()
	if not is_same(map, _map):
		_map = map
		queue_redraw()


func _draw() -> void:
	var low := Vector2.INF
	var high := -Vector2.INF
	for r: Dictionary in _map.rooms:
		low = low.min(Vector2(r.at))
		high = high.max(Vector2(r.at))
	# Grows to the left and down from the upper right corner.
	var area := (high - low) * STEP + ROOM
	var from := Vector2(size.x - area.x - 8, 8)
	draw_rect(Rect2(from - Vector2(8, 8), area + Vector2(16, 16)), Color(Kit.INK, 0.72))
	for r: Dictionary in _map.rooms:
		var mid := from + (Vector2(r.at) - low) * STEP + ROOM / 2
		for d in 4:
			if r.links & (1 << d):
				draw_line(mid, mid + DIRS[d] * STEP * 0.6, Kit.EDGE, 3.0)
	for i: int in _map.rooms.size():
		var r: Dictionary = _map.rooms[i]
		var box := Rect2(from + (Vector2(r.at) - low) * STEP, ROOM)
		draw_rect(box, Color(0.34, 0.29, 0.42) if r.cleared else (Color(0.2, 0.16, 0.26) if r.visited else Color(0.06, 0.05, 0.09)))
		draw_rect(box, Color.WHITE if i == _map.here else Kit.EDGE, false, 2.0 if i == _map.here else 1.0)
		draw_set_transform(box.get_center(), 0.0, Vector2.ONE * 1.35)
		_symbol(r.kind, Vector2.ZERO)
		draw_set_transform(Vector2.ZERO)


func _symbol(kind: int, at: Vector2) -> void:
	match kind:
		Data.Room.BOSS:
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(6, 0), at + Vector2(0, 5), at + Vector2(-6, 0)]), Data.DANGER)
		Data.Room.ELITE:
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -4), at + Vector2(5, 4), at + Vector2(-5, 4)]), Color(1.0, 0.55, 0.4))
		Data.Room.TREASURE:
			draw_rect(Rect2(at - Vector2(4, 3), Vector2(8, 6)), Kit.GOLD)
		Data.Room.SHRINE:
			draw_rect(Rect2(at - Vector2(4, 1), Vector2(8, 2)), Kit.GOOD)
			draw_rect(Rect2(at - Vector2(1, 4), Vector2(2, 8)), Kit.GOOD)
