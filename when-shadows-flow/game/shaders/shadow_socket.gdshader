shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform bool is_water = true;
uniform bool is_live = false;
uniform bool is_relay = false;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float box_edge = max(abs(p.x), abs(p.y));
	float pulse = is_live ? 1.0 : (0.85 + 0.15 * sin(TIME * 4.0));

	// Translucent dark-tinted shadow footprint
	vec3 shadow_fill = is_water ? vec3(0.05, 0.38, 0.46) : vec3(0.50, 0.18, 0.26);
	vec3 border_col = is_relay ? vec3(0.84, 0.76, 1.0) : (is_water ? vec3(0.36, 0.95, 0.89) : vec3(1.0, 0.64, 0.45));

	float outer_box = 1.0 - smoothstep(0.90, 0.96, box_edge);
	float frame = smoothstep(0.76, 0.86, box_edge) * outer_box;

	// Crisp central droplet (water) or diamond-flame (fire) rune seal
	float rune = 0.0;
	if (is_water) {
		vec2 q = p * 2.2;
		float d_circle = length(q - vec2(0.0, 0.14)) - 0.42;
		float d_tip = max(abs(q.x) * 1.45 + (q.y + 0.42) * 0.72, -q.y - 0.58) - 0.25;
		float d = min(d_circle, max(d_tip, q.y - 0.15));
		rune = 1.0 - smoothstep(-0.04, 0.05, d);
	} else {
		vec2 q = p * 2.2;
		float d1 = length(q - vec2(0.0, 0.12)) - 0.40;
		float d2 = abs(q.x) * 1.2 + abs(q.y + 0.15) * 0.9 - 0.48;
		float d = min(d1, d2);
		rune = 1.0 - smoothstep(-0.04, 0.05, d);
	}

	vec3 col = mix(shadow_fill, border_col, clamp(frame * (is_relay ? 0.95 : 0.75) + rune * 0.95, 0.0, 1.0));
	if (is_live) {
		col = mix(col, vec3(1.0, 0.98, 0.86), rune * 0.45 + frame * 0.35);
	}
	float alpha = (outer_box * 0.44 + frame * (is_relay ? 0.50 : 0.35) + rune * 0.72) * pulse * fade;
	ALBEDO = col * (is_live ? 1.35 : 1.05);
	ALPHA = clamp(alpha, 0.0, 0.94);
}
