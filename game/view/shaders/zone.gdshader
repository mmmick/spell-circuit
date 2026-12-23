shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix, shadows_disabled;
#include "res://view/shaders/fx.gdshaderinc"
// Ground areas. COLOR = element, kind (0 zone, 1 meteor marker, 2 wall base, 3 prism base), life, radius.

varying flat vec4 info;
varying vec2 p;
varying vec3 w;
varying flat vec2 mid;

void vertex() {
	info = COLOR;
	p = VERTEX.xz;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mid = MODEL_MATRIX[3].xz;
}

void fragment() {
	int el = clamp(int(info.x + 0.5), 0, 5);
	vec3 c = palette[el].rgb;
	float life = info.z, rad = info.w;
	vec2 g = snap_ground(w.xz) - mid; // world units from the middle, on the pixel grid
	float r = length(g) / rad;
	float a = atan(g.y, g.x);
	float px = 0.055 / rad;
	float v = 0.0;
	float bright = 0.75;
	if (info.y > 2.5) {
		v = step(abs(r - 0.92), px) * 0.6 + step(r, 0.9) * 0.14;
	} else if (info.y > 1.5) {
		// Wall base: a scorched strip in the local frame.
		float edge = max(abs(p.x), abs(p.y));
		v = (0.35 + 0.35 * noise(g * 5.0 + t)) * step(edge, 0.9 + 0.1 * noise(g * 9.0));
		bright = 0.45;
	} else if (info.y > 0.5) {
		// Meteor: dashed rim and a ring that closes on the impact moment.
		float dash = step(0.35, fract(a * 1.5915 + t * 0.6));
		v = step(abs(r - 0.96), px * 1.3) * dash;
		v = max(v, step(abs(r - 0.95 * life), px * 1.3));
		v = max(v, step(r, 1.0) * (0.12 + 0.28 * (1.0 - life)));
		bright = 0.9;
	} else {
		if (r > 1.0) discard;
		float fill;
		if (el == 0) { // blizzard: snow streaks on a spiral
			vec2 s = vec2(a * 2.5465 + r * 1.5 - t * 1.4, r * 5.0 + t * 0.4);
			fill = step(0.8, hash(floor(s * vec2(2.0, 2.0)))) * 0.75;
			fill = max(fill, 0.16);
		} else if (el == 1) { // arcane: rotating polygon seal
			vec2 q = turn(g / rad, t * 0.4);
			float tri = max(abs(q.x) * 0.866 + q.y * 0.5, -q.y);
			float tri2 = max(abs(q.x) * 0.866 - q.y * 0.5, q.y);
			fill = max(step(abs(tri - 0.45), px), step(abs(tri2 - 0.45), px)) * 0.8;
			fill = max(fill, 0.12);
		} else if (el == 2) { // fire: patches of flame
			float n = noise(g * 3.0 + vec2(0.0, t * 2.2)) * 0.6 + noise(g * 7.0 + vec2(t, t * 3.0)) * 0.4;
			fill = floor(smoothstep(0.35, 0.85, n + 0.25 * (1.0 - r)) * 4.0) / 5.0 + 0.1;
		} else if (el == 3) { // shadow: slow dark whirl
			float n = sin(a * 3.0 + r * 9.0 + t * 1.6);
			fill = n > 0.55 ? 0.6 : 0.42;
			c = n > 0.55 ? c : c * 0.14;
		} else if (el == 4) { // nature: cells that breathe
			float n = noise(g * 2.6 + sin(t * 0.7 + g.yx * 2.0) * 0.3);
			fill = step(0.62, n) * 0.55 + step(abs(n - 0.45), 0.05) * 0.3 + 0.12;
		} else { // lightning: arcs that jump in steps
			float s = floor(t * 12.0);
			float q = abs(noise(g * 2.2 + hash(vec2(s, 3.0)) * 40.0) - 0.5);
			fill = step(q, 0.025) * 0.95 + 0.1;
		}
		float rim = step(1.0 - px * 2.0, r) * step(0.2, fract(a * 1.9099 + t * 0.15));
		v = max(fill, rim * 0.85);
	}
	// Blink while running out.
	if (info.y < 0.5 && life < 0.15 && fract(t * 6.0) < 0.4) v *= 0.4;
	if (v < 0.01) discard;
	ALBEDO = c * bright;
	ALPHA = clamp(v, 0.0, 1.0) * 0.8;
}
