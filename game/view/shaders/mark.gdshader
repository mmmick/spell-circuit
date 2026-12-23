shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// Flat marks. COLOR = kind, amount, radius, colour index (0..5 element, 6 danger, 7 white, 8 green).
// Kinds: 0 blob shadow, 1 player ring, 2 progress ring, 3 attack telegraph,
// 4 charge lane, 5 shot cone (these two are always danger red; the cone keeps its spread in the last value).

varying flat vec4 info;
varying vec3 w;
varying flat vec2 mid;
varying vec2 local;

void vertex() {
	info = COLOR;
	local = VERTEX.xz;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mid = MODEL_MATRIX[3].xz;
}

void fragment() {
	vec2 g = snap_ground(w.xz) - mid;
	float r = length(g) / info.z;
	float px = 0.06 / info.z;
	int ci = info.x > 3.5 ? 6 : int(info.w + 0.5);
	vec3 c = ci == 7 ? vec3(1.0, 0.95, 0.85) : (ci == 8 ? vec3(0.25, 1.0, 0.5) : palette[clamp(ci, 0, 6)].rgb);
	float turnpos = fract(atan(g.x, -g.y) / 6.2831853);
	float v = 0.0;
	if (info.x < 0.5) {
		c = vec3(0.0);
		v = step(r, 0.95) * 0.5;
	} else if (info.x < 1.5) {
		v = step(abs(r - 0.9), px) * info.y;
	} else if (info.x < 2.5) {
		float on = step(abs(r - 0.88), px * 1.8);
		v = on * (turnpos < info.y ? 1.0 : 0.25);
	} else if (info.x > 4.5) {
		float lr = length(local);
		float turn = atan(local.x, local.y);
		float off = info.w * 0.5 - abs(turn);
		if (info.w > 6.0) {  // shots all around: sixteen spokes
			off = abs(fract(turn * 2.5464791 + 0.5) - 0.5) * 0.3926991;
		}
		if (lr < 1.0 && off > 0.0) {
			v = max(step(off * lr * info.z, 0.1), step(lr, info.y) * 0.35) * (1.0 - lr * 0.5);
		}
	} else if (info.x > 3.5) {
		vec2 edge = 1.0 - abs(local);
		v = max(step(min(edge.x * info.w, edge.y * info.z), 0.1), step(local.y * 0.5 + 0.5, info.y) * 0.4);
	} else {
		v = step(abs(r - 0.95), px * 1.2);
		v = max(v, step(r, info.y * 0.95) * 0.45);
	}
	if (v < 0.01) discard;
	ALBEDO = c;
	ALPHA = v;
}
