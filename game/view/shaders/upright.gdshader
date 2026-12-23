shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, skip_vertex_transform, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// Standing pieces of walls, brazier flames and falling meteors.
// COLOR = element, height, half width, seed. Element 7 is a meteor.

varying flat vec4 info;
varying vec2 p;

void vertex() {
	info = COLOR;
	p = vec2(VERTEX.x * 2.0, VERTEX.y + 0.5);
	vec3 at = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * p.x * info.z;
	at += mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.5) * p.y * info.y;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	int el = int(info.x + 0.5);
	float s = info.w;
	float x = p.x, y = p.y;
	vec3 c = palette[clamp(el, 0, 5)].rgb;
	float v = 0.0;
	if (el == 7) {
		c = palette[2].rgb;
		float d = length(vec2(x, (y - 0.14) * info.y / info.z));
		float tail = abs(x) / max((1.0 - y) * 0.85 + 0.25 * (noise(vec2(x * 3.0, y * 9.0 + t * 16.0)) - 0.5), 0.001);
		v = d < 0.7 ? (d < 0.4 ? 3.0 : 2.0) : (tail < 1.0 && y > 0.14 ? (tail < 0.45 ? 2.0 : 1.0) : 0.0);
		if (d < 0.75 && noise(vec2(x, y * 8.0) * 3.0) > 0.62) c *= 0.35;
	} else if (el == 0) {
		float d = abs(x + (s - 0.5) * 0.6 * y) * 1.4 + y * 0.95;
		v = step(d, 0.95) * (x > 0.0 ? 1.0 : 2.0);
	} else if (el == 1) {
		float d = abs(x) + abs(y - 0.5) * 1.8;
		v = step(d, 0.9) + step(d, 0.45);
	} else if (el == 2 || el == 3) {
		float n = noise(vec2(x * 2.0 + s * 30.0, y * 3.0 - t * 4.5));
		float d = abs(x + (n - 0.5) * 0.7 * y) + y * 0.85 + (n - 0.5) * 0.5;
		v = step(d, 0.85) + step(d, 0.55) + step(d, 0.28);
		if (el == 3 && v > 1.5) c *= 0.12;
	} else if (el == 4) {
		// Thorn stem with side spikes.
		float bend = sin(y * 5.0 + s * 9.0) * 0.28;
		float stem = abs(x - bend) - 0.2 * (1.0 - y * 0.8);
		float spike = abs(x - bend) * 0.55 + abs(fract(y * 3.5 + s) - 0.5) * 1.3;
		v = step(min(stem, spike - 0.36), 0.0) * step(y, 0.95);
		v += step(stem, -0.08) * v;
		c *= 0.7;
	} else {
		float z = zigzag(y * 2.2 + floor(t * 14.0) * 0.37 + s * 3.0) * 0.5;
		v = step(abs(x - z), 0.34) + step(abs(x - z), 0.14);
	}
	if (v < 0.5) discard;
	ALBEDO = v > 2.5 ? mix(c, vec3(1.0), 0.6) : (v > 1.5 ? mix(c, vec3(1.0, 0.95, 0.7), 0.25) : c * 0.7);
	ALPHA = v > 1.5 ? 0.95 : 0.8;
}
