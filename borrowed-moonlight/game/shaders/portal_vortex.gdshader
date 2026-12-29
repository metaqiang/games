shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float dormant : hint_range(0.0, 1.0) = 0.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float relay_glow : hint_range(0.0, 1.0) = 0.0;
uniform vec4 active_color : source_color = vec4(0.46, 0.34, 0.92, 1.0);
uniform vec4 spiral_color : source_color = vec4(0.88, 0.80, 1.0, 1.0);
uniform vec4 relay_color : source_color = vec4(0.48, 0.98, 0.92, 1.0);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 0.98) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float spin = TIME * (2.2 + flash * 4.0) * (1.0 - dormant * 0.72);
	float swirl = sin(ang * 2.0 - r * 7.5 + spin) * 0.5 + 0.5;
	float core = smoothstep(0.92, 0.15, r);
	float ring = smoothstep(0.94, 0.84, r) * smoothstep(0.68, 0.82, r);
	vec3 dormant_col = vec3(0.42, 0.38, 0.58);
	vec3 live_col = mix(active_color.rgb, spiral_color.rgb, swirl * core * 0.85);
	// Movement flashes are neutral. Only a current relay colours both mouths.
	live_col = mix(live_col, vec3(0.85, 0.94, 1.0), flash * 0.55 * (ring + 0.35));
	live_col = mix(live_col, relay_color.rgb, relay_glow * (0.65 + 0.33 * ring));
	vec3 col = mix(live_col, dormant_col, dormant * 0.78);
	ALBEDO = col * (1.15 + flash * 0.85 + relay_glow * 0.45);
	float alpha = (core * 0.78 + ring * 0.92) * mix(0.95, 0.46, dormant);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
