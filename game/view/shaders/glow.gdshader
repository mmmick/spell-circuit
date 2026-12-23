shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_add, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
#include "res://view/shaders/lit.gdshaderinc"
// Light pool on the floor under a shot. Uses the same instance data as shot.gdshader.

varying flat vec4 info;
varying vec2 p;

void vertex() {
	info = COLOR;
	float s = info.y > 1.5 ? 1.5 : (info.y > 0.5 ? 0.8 : 0.6);
	p = VERTEX.xz;
	vec3 w = vec3(MODEL_MATRIX[3].x + p.x * s, 0.03, MODEL_MATRIX[3].z + p.y * s);
	wpos = w;
	VERTEX = w; // instances carry no rotation or scale
	VERTEX -= MODEL_MATRIX[3].xyz;
}

void fragment() {
	float v = clamp(1.0 - length(p), 0.0, 1.0);
	v = floor(v * v * 4.0 + pattern(wpos)) / 4.0;
	ALBEDO = palette[clamp(int(info.x + 0.5), 0, 5)].rgb * v * 0.16;
}
