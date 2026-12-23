// Shared by all spell effects. Index 6 of the palette is the enemy colour.
uniform vec4 palette[7] : source_color;
uniform float t = 0.0; // set from script, so a paused view is a still image

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec2 turn(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float zigzag(float x) {
	return abs(fract(x) * 2.0 - 1.0) * 2.0 - 1.0;
}

// Low-res pixel grid on the ground.
vec2 snap_ground(vec2 xz) {
	return (floor(xz * vec2(20.769231, 17.0)) + 0.5) / vec2(20.769231, 17.0);
}
