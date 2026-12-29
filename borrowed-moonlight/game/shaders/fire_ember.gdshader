shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 enamel_color : source_color = vec4(0.84, 0.20, 0.17, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.62, 0.22, 1.0);
uniform float quench_t : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.8);
	float flicker = 0.5 + 0.5 * sin(TIME * 4.4 + VERTEX.x * 6.0 + VERTEX.z * 5.0);
	// Keep top face slightly deeper ruby so sculpted gold flame seal pops with crisp contrast!
	float top_mask = smoothstep(0.55, 0.92, NORMAL.y);
	vec3 rich_red = mix(enamel_color.rgb, enamel_color.rgb * 0.72, top_mask);
	vec3 quenched_col = vec3(0.24, 0.78, 0.74);
	vec3 col = mix(rich_red, quenched_col, quench_t);
	ALBEDO = col;
	ROUGHNESS = mix(0.36, 0.20, quench_t);
	METALLIC = 0.06;
	SPECULAR = 0.45;
	vec3 glow = mix(rich_red * 0.16, core_color.rgb * 0.42, fresnel * 0.55 + flicker * 0.22) * (1.0 - top_mask * 0.55);
	EMISSION = mix(glow, vec3(0.42, 0.96, 0.90) * 0.85, quench_t);
}
