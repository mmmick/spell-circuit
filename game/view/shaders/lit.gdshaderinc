// Banded light with a dither pattern. The pattern is anchored to the world at exactly one
// low-res pixel per cell, so it does not crawl when the camera moves.
varying vec3 wpos;
uniform float bands = 5.0;
uniform float dither = 1.0;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float pattern(vec3 w) {
	vec2 c = floor(vec2(w.x, w.z * 0.819152 - w.y * 0.573576) * 20.769231);
	ivec2 i = ivec2(mod(c, 4.0));
	return (BAYER[i.y * 4 + i.x] + 0.5) / 16.0;
}

vec3 banded(float amount, vec3 colour, vec3 w) {
	float d = mix(0.5, pattern(w), dither);
	return floor(amount * bands + d) / bands * colour / 3.14159265;
}
