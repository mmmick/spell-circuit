shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, skip_vertex_transform, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// One quad per allied shot. COLOR = element, size (0 small, 1 medium, 2 orb), direction, seed.

varying flat vec4 info;
varying vec2 p;

void vertex() {
	info = COLOR;
	vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
	vec3 d = vec3(cos(info.z), 0.0, sin(info.z));
	vec2 a = normalize(vec2(dot(d, right), dot(d, up)));
	float s = info.y > 1.5 ? 0.62 : (info.y > 0.5 ? 0.42 : 0.33);
	p = VERTEX.xy * 2.0;
	vec2 q = VERTEX.xy * 2.0 * s;
	if (info.y < 1.5) q.x *= 1.5;
	q = a * q.x + vec2(-a.y, a.x) * q.y;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + right * q.x + up * q.y, 1.0)).xyz;
}

// Returns 0 outside, 1 body, 2 bright core. x points forward.
float silhouette(int el, vec2 q, float seed) {
	float k = t + seed * 10.0;
	if (el == 0) { // ice shard: long hard diamond
		float d = abs(q.x) + abs(q.y) * 2.6;
		return step(d, 0.95) + step(d, 0.5);
	}
	if (el == 1) { // four-pointed star with a thin trail
		vec2 s = turn(q - vec2(0.35, 0.0), k * 5.0) * vec2(1.4, 1.0);
		float d = sqrt(abs(s.x)) + sqrt(abs(s.y));
		float trail = step(abs(q.y), 0.1) * step(q.x, 0.3) * step(0.35, fract(q.x * 3.0 + k * 6.0));
		return max(step(d, 0.92) + step(d, 0.62), trail);
	}
	if (el == 2) { // flame drop with a torn tail
		float w = 0.62 * smoothstep(-1.0, 0.45, q.x) + 0.18 * (noise(vec2(q.x * 4.0 + k * 14.0, seed * 50.0)) - 0.5);
		w *= sqrt(clamp((1.0 - q.x) * 2.2, 0.0, 1.0));
		float d = abs(q.y) / max(w, 0.001);
		return step(d, 1.0) * step(-0.95, q.x) + step(d, 0.45) * step(-0.2, q.x);
	}
	if (el == 3) { // crescent, open towards the back
		float outer = length(q * vec2(1.0, 0.95) - vec2(0.1, 0.0));
		float inner = length(q - vec2(-0.32, 0.0));
		return step(outer, 0.85) * step(0.62, inner) + step(length(q - vec2(-0.25, 0.0)), 0.2) * 2.0;
	}
	if (el == 4) { // spore: a round seed with satellites
		float r = 1e3;
		for (int i = 0; i < 3; i++) {
			r = min(r, length(q - turn(vec2(0.62, 0.0), k * 3.0 + float(i) * 2.094)) - 0.2);
		}
		float c = length(q);
		return max(step(r, 0.0), step(c, 0.42) + step(c, 0.2));
	}
	// Lightning: jagged streak that changes shape in steps.
	float y = zigzag(q.x * 1.3 + floor(k * 16.0) * 0.37) * 0.5 * (1.0 - abs(q.x) * 0.5);
	float d = abs(q.y - y);
	return step(d, 0.34) * step(abs(q.x), 0.95) + step(d, 0.14);
}

void fragment() {
	int el = clamp(int(info.x + 0.5), 0, 5);
	vec3 c = palette[el].rgb;
	float v;
	if (info.y > 1.5) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float ring = step(r, 0.97) * step(0.8, r) * step(0.25, fract(a * 0.955 + t * (el == 5 ? 3.0 : 0.7)));
		float body = step(r, 0.72);
		v = silhouette(el, p * vec2(1.7, 1.7), info.w);
		if (v < 0.5 && ring < 0.5) {
			if (body < 0.5) discard;
			ALBEDO = c * 0.28;
			ALPHA = 0.8;
		} else {
			ALBEDO = v > 1.5 ? mix(c, vec3(1.0), 0.65) : c * 0.85;
			ALPHA = 0.95;
		}
	} else {
		v = silhouette(el, p, info.w);
		if (v < 0.5) discard;
		ALBEDO = v > 1.5 ? mix(c, vec3(1.0), 0.6) : c * 0.8;
		ALPHA = 0.92;
	}
}
