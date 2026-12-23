shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, skip_vertex_transform, blend_mix, shadows_disabled;
// Foe health bar. COLOR = fill, half width.
varying flat vec4 info;
varying vec2 p;

void vertex() {
	info = COLOR;
	p = VERTEX.xy + 0.5;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(VERTEX.x * 2.0 * info.y, VERTEX.y * 0.17, 0.0);
}

void fragment() {
	bool inside = p.y > 0.25 && p.y < 0.75 && p.x > 0.03 && p.x < 0.97;
	ALBEDO = inside && p.x < info.x ? vec3(0.9, 0.05, 0.06) : vec3(0.01, 0.0, 0.01);
	ALPHA = 1.0;
}
