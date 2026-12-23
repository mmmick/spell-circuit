shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// A strip along local x. COLOR = element, length, life, seed.

varying flat vec4 info;
varying vec2 p;

void vertex() {
	info = COLOR;
	p = vec2(VERTEX.x * info.y, VERTEX.z);
}

void fragment() {
	int el = clamp(int(info.x + 0.5), 0, 5);
	vec3 c = palette[el].rgb;
	float life = info.z;
	float y = p.y;
	float v;
	if (el == 5) {
		float s = floor(t * 24.0) + info.w * 7.0;
		float a = (noise(vec2(p.x * 1.6 + s * 3.7, s)) - 0.5) * 1.3 + zigzag(p.x * 0.9 + s * 0.31) * 0.14;
		float b = (noise(vec2(p.x * 2.3 - s * 5.1, s + 9.0)) - 0.5) * 1.8;
		v = step(abs(y - a), 0.2 * life + 0.08) + step(abs(y - a), 0.08);
		v = max(v, step(abs(y - b), 0.07));
	} else {
		float w = 0.5 * life;
		v = step(abs(y), w) + step(abs(y), w * 0.45);
		// Two strands wound around the ray.
		v = max(v, step(abs(abs(y) - abs(sin(p.x * 3.0 - t * 22.0)) * 0.8), 0.08));
	}
	if (v < 0.5) discard;
	ALBEDO = v > 1.5 ? mix(c, vec3(1.0), 0.75) : c * 0.85;
	ALPHA = clamp(life * 2.0, 0.0, 0.95);
}
