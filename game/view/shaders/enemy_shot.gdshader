shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, skip_vertex_transform, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// Always on top: black edge, danger body, white centre. Nothing allied looks like this.

varying vec2 p;
varying flat float seed;

void vertex() {
	seed = COLOR.w;
	p = VERTEX.xy * 2.0;
	vec2 q = VERTEX.xy * 2.0 * 0.35;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y, 1.0)).xyz;
}

void fragment() {
	float r = length(p);
	float pulse = 0.06 * sin(t * 14.0 + seed * 20.0);
	if (r > 0.98) discard;
	ALBEDO = r > 0.78 ? vec3(0.02, 0.0, 0.0) : (r > 0.36 + pulse ? palette[6].rgb : vec3(1.0, 0.9, 0.85));
	ALPHA = 1.0;
}
