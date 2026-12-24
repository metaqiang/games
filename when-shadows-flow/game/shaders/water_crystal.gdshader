shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.08, 0.78, 0.76, 0.90);
uniform vec4 rim_color : source_color = vec4(0.62, 1.0, 0.96, 1.0);
uniform float pulse_boost : hint_range(0.0, 2.0) = 0.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float shimmer = 0.5 + 0.5 * sin(TIME * 2.6 + VERTEX.y * 5.0 + VERTEX.x * 3.0);
	ALBEDO = mix(base_color.rgb, rim_color.rgb, fresnel * 0.55);
	ROUGHNESS = 0.12;
	METALLIC = 0.08;
	SPECULAR = 0.85;
	EMISSION = mix(base_color.rgb * 0.32, rim_color.rgb * 0.85, fresnel) * (0.85 + 0.22 * shimmer + pulse_boost);
	ALPHA = clamp(base_color.a + fresnel * 0.10, 0.0, 1.0);
}
