shader_type spatial;
render_mode specular_disabled;
#include "res://view/shaders/lit.gdshaderinc"

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile = 8.0;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = abs(wnormal);
	vec2 at = n.y > 0.5 ? wpos.xz : (n.z > 0.5 ? vec2(wpos.x, -wpos.y) : vec2(wpos.z, -wpos.y));
	ALBEDO = texture(tex, at / tile).rgb * tint;
}

void light() {
	DIFFUSE_LIGHT += banded(clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION, LIGHT_COLOR, wpos);
}
