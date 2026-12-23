shader_type spatial;
render_mode specular_disabled;
#include "res://view/shaders/lit.gdshaderinc"
// Casters and props. Keeps the colours of the imported material.

uniform sampler2D tex : source_color, filter_nearest, hint_default_white;
uniform sampler2D glow : source_color, filter_nearest, hint_default_black;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float use_vertex_colour = 1.0;
uniform float lift = 0.0;
uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float grey = 0.0;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(tex, UV).rgb * albedo.rgb * mix(vec3(1.0), COLOR.rgb, use_vertex_colour);
	c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * 0.6, grey);
	ALBEDO = c * (1.0 - flash.a);
	EMISSION = c * lift + texture(glow, UV).rgb * (1.0 - grey) + flash.rgb * flash.a;
}

void light() {
	DIFFUSE_LIGHT += banded(clamp(dot(NORMAL, LIGHT) * 0.75 + 0.25, 0.0, 1.0) * ATTENUATION, LIGHT_COLOR, wpos);
}
