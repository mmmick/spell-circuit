extends TextureRect
## Renders the world at low resolution and shows it with whole-pixel scaling.
## The camera moves in whole low-res pixels; the finished image is shifted by the remainder.

const ROWS := 350.0  # wanted low-res height, so every window shows about the same area
const TEXEL := 13.0 / 270.0  # world units per low-res pixel at zoom 1
const MARGIN := 2  # spare low-res pixels on each side for the sub-pixel shift
const PITCH := -55.0

var view := SubViewport.new()
var cam := Camera3D.new()
var px := 1
var ui_scale := 1.0
var zoom := 1.0
var texel := TEXEL


func _init() -> void:
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.positional_shadow_atlas_size = 0
	add_child(view)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stretch_mode = TextureRect.STRETCH_SCALE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation_degrees.x = PITCH
	cam.near = 1.0
	cam.far = 90.0
	view.add_child(cam)


func _ready() -> void:
	texture = view.get_texture()


## window: physical pixels. scale_: UI scale that the whole canvas is drawn with.
func layout(window: Vector2, scale_: float) -> void:
	ui_scale = scale_
	px = maxi(1, roundi(window.y / ROWS))
	var w := ceili(window.x / px) + MARGIN * 2
	var h := ceili(window.y / px) + MARGIN * 2
	view.size = Vector2i(w + w % 2, h + h % 2)  # even, so pixel centres never sit on a grid line
	size = Vector2(view.size * px) / ui_scale


func set_zoom(value: float) -> void:
	zoom = value
	texel = TEXEL / zoom


func half_extent() -> Vector2:
	return Vector2(view.size) * 0.5 * texel


func place(target: Vector2, shake := Vector2.ZERO) -> void:
	cam.size = texel * view.size.y
	var t := Vector3(target.x, 0.5, target.y)
	var a := t.dot(cam.basis.x) / texel + roundf(shake.x)
	var b := t.dot(cam.basis.y) / texel + roundf(shake.y)
	cam.position = cam.basis.x * roundf(a) * texel + cam.basis.y * roundf(b) * texel + cam.basis.z * 40.0
	var rest := Vector2(-(a - roundf(a)), b - roundf(b)) * px
	position = (Vector2.ONE * -MARGIN * px + rest).round() / ui_scale


## Ground point under a canvas position, at chest height so that shots go where the pointer is.
func ground_at(at: Vector2) -> Vector2:
	var p := (at - position) * ui_scale / px
	var from := cam.project_ray_origin(p)
	var dir := cam.project_ray_normal(p)
	var hit := from + dir * ((0.5 - from.y) / dir.y)
	return Vector2(hit.x, hit.z)


func to_canvas(world: Vector3) -> Vector2:
	return cam.unproject_position(world) * px / ui_scale + position


## Moves the camera by whole low-res pixels and checks that the image shifts without changing.
func shimmer_check() -> String:
	var shift := Vector2i(7, 5)
	place(Vector2.ZERO)
	var start := cam.position
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var one := view.get_texture().get_image()
	cam.position = start + cam.basis.x * texel * shift.x + cam.basis.y * texel * shift.y
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var two := view.get_texture().get_image()
	var total := 0
	var changed := 0
	for y in range(10, one.get_height() - 10):
		for x in range(10, one.get_width() - 10):
			total += 1
			var p := one.get_pixel(x, y)
			var q := two.get_pixel(x - shift.x, y + shift.y)
			if maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b))) > 0.03:
				changed += 1
	return "%d of %d pixels changed" % [changed, total]
