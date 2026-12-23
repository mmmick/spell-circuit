shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, skip_vertex_transform, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// Short flashes. COLOR = element (6 enemy), kind + age (0..1), radius, seed.
// Kinds: 0 blend, 1 explosion, 2 small puff.

varying flat vec4 info;
varying vec2 p;

void vertex() {
	info = COLOR;
	p = VERTEX.xy * 2.0;
	vec2 q = p * info.z;
	vec3 up = mix(vec3(0.0, 0.0, -1.0), INV_VIEW_MATRIX[1].xyz, info.y >= 1.0 && info.y < 2.0 ? 0.0 : 1.0);
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * q.x + up * q.y, 1.0)).xyz;
}

void fragment() {
	int el = clamp(int(info.x + 0.5), 0, 6);
	vec3 c = palette[el].rgb;
	float kind = floor(info.y);
	float k = fract(info.y);
	float r = length(p), a = atan(p.y, p.x);
	float grow = 1.0 - (1.0 - k) * (1.0 - k);
	float v = 0.0;
	if (kind < 0.5) {
		// Star of rays; their number differs by element.
		float rays = float[7](6.0, 4.0, 5.0, 3.0, 8.0, 7.0, 6.0)[el];
		float ray = abs(fract(a / 6.28318 * rays + info.w) - 0.5) * 2.0;
		float len = grow * mix(0.35, 1.0, pow(ray, 3.0));
		v = step(r, len) * step(grow * 0.75 - 0.25, r * 1.1);
		v += step(r, 0.45 * (1.0 - k)) * 1.0;
	} else if (kind < 1.5) {
		float edge = grow * (0.9 + 0.1 * noise(vec2(a * 4.0, info.w * 30.0)));
		v = step(r, edge) * step(edge - 0.28 * (1.0 - k) - 0.03, r);
		float smoke = noise(p * 4.0 + info.w * 20.0);
		v = max(v, step(r, edge) * step(k * 1.3, smoke) * 0.6);
		v += step(r, 0.5 * (1.0 - k * 2.0));
	} else {
		vec2 q = turn(p, info.w * 6.0);
		vec2 cell = floor(q * 4.0);
		float h = hash(cell + info.w * 17.0);
		v = step(length(fract(q * 4.0) - 0.5), 0.45 * (1.0 - k)) * step(0.45, h) * step(r, grow + 0.1) * step(grow - 0.6, r);
	}
	if (el == 6 && kind > 1.5) c *= 0.4; // remains of a foe are not a threat
	if (v < 0.3) discard;
	ALBEDO = v > 1.5 ? mix(c, vec3(1.0), 0.7) : c * 0.85;
	ALPHA = clamp(v, 0.0, 1.0) * (1.0 - k * k) * 0.85;
}
