shader_type spatial;
// One-pixel danger outline. Drawn before the foe itself, which then covers the inside.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, skip_vertex_transform;

uniform vec4 danger : source_color = vec4(1.0, 0.08, 0.12, 1.0);
uniform float width = 0.055;
varying flat float gone;

void vertex() {
	gone = INSTANCE_CUSTOM.w;
	vec3 n = (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * NORMAL, 0.0)).xyz;
	VERTEX = (VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.xy += normalize(n.xy + vec2(0.0001)) * width;
}

void fragment() {
	if (gone > 0.0) discard;
	ALBEDO = danger.rgb * 0.75;
	ALPHA = 1.0;
}
