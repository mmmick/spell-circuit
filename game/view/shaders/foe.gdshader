shader_type spatial;
// In the transparent queue on purpose: with a high priority, foes draw over allied effects.
render_mode specular_disabled, depth_draw_always, blend_mix;
#include "res://view/shaders/lit.gdshaderinc"

uniform sampler2D tex : source_color, filter_nearest, hint_default_white;
uniform sampler2D glow : source_color, filter_nearest, hint_default_black;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float use_vertex_colour = 1.0;
uniform vec4 danger : source_color = vec4(1.0, 0.08, 0.12, 1.0);
varying flat vec4 info; // hit flash, windup, seed, dissolve

void vertex() {
	info = INSTANCE_CUSTOM;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (info.w > 0.0 && pattern(wpos) < info.w) discard;
	vec3 c = texture(tex, UV).rgb * albedo.rgb * mix(vec3(1.0), COLOR.rgb, use_vertex_colour);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = c * (1.0 - info.x);
	EMISSION = c * 0.3 + texture(glow, UV).rgb + danger.rgb * (rim * 0.35 + info.y * 0.28) + vec3(info.x);
	ALPHA = 1.0;
}

void light() {
	DIFFUSE_LIGHT += banded(clamp(dot(NORMAL, LIGHT) * 0.75 + 0.25, 0.0, 1.0) * ATTENUATION, LIGHT_COLOR, wpos);
}
