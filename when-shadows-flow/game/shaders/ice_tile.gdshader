shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 ice_light : source_color = vec4(0.54, 0.82, 0.98, 1.0);
uniform vec4 ice_deep : source_color = vec4(0.24, 0.47, 0.78, 1.0);
uniform vec4 dyed_tint : source_color = vec4(0.26, 0.78, 0.76, 1.0);
uniform float is_dyed : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	float edge = max(abs(uv.x - 0.5), abs(uv.y - 0.5)) * 2.0;
	float bevel = smoothstep(0.84, 0.94, edge) * (1.0 - smoothstep(0.95, 0.99, edge));
	float outer_grout = smoothstep(0.94, 1.0, edge);
	float diag = uv.x * 0.72 + uv.y * 0.72;
	float streak1 = 1.0 - smoothstep(0.0, 0.055, abs(fract(diag * 1.5 - TIME * 0.045) - 0.5));
	float streak2 = (1.0 - smoothstep(0.0, 0.032, abs(fract(diag * 2.4 + 0.28) - 0.5))) * 0.5;
	vec3 base = mix(ice_deep.rgb, ice_light.rgb, clamp(0.85 - uv.y * 0.55, 0.0, 1.0));
	base = mix(base, dyed_tint.rgb, is_dyed * 0.52);
	base = mix(base, vec3(0.84, 0.97, 1.0), bevel * 0.55 + streak1 * 0.22 + streak2 * 0.16);
	base = mix(base, vec3(0.14, 0.28, 0.52), outer_grout * 0.65);
	ALBEDO = base;
	ROUGHNESS = 0.32;
	METALLIC = 0.05;
	SPECULAR = 0.30;
	EMISSION = base * (0.06 + bevel * 0.10 + streak1 * 0.12);
}
