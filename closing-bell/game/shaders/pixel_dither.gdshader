shader_type canvas_item;

// Closing Bell: Signature Nocturne Oxblood & Nixie Amber 3D Pixel-Art Post Pass
// Runs in Godot 4.8 GL Compatibility on the 480x270 (1/3 scale) 3D SubViewport texture.
uniform vec2 tex_size = vec2(720.0, 405.0);
uniform float dither_strength : hint_range(0.0, 1.0) = 0.24;
uniform float color_steps : hint_range(6.0, 32.0) = 22.0;
uniform float edge_ink : hint_range(0.0, 1.0) = 0.16;
uniform float scanline_alpha : hint_range(0.0, 0.25) = 0.025;
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.22;
uniform float boss_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float dawn_mix : hint_range(0.0, 1.0) = 0.0;
uniform float rewind_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float eclipse_glow : hint_range(0.0, 1.0) = 0.0;
uniform float perspective_mix : hint_range(-1.0, 1.0) = 1.0;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// 4x4 ordered Bayer matrix threshold in [0, 1) without integer bit-ops (GL Compat safe).
float bayer4(vec2 p) {
	vec2 m = mod(floor(p), 4.0);
	int x = int(m.x);
	int y = int(m.y);
	int idx = y * 4 + x;
	if (idx == 0) return 0.0 / 16.0;
	if (idx == 1) return 8.0 / 16.0;
	if (idx == 2) return 2.0 / 16.0;
	if (idx == 3) return 10.0 / 16.0;
	if (idx == 4) return 12.0 / 16.0;
	if (idx == 5) return 4.0 / 16.0;
	if (idx == 6) return 14.0 / 16.0;
	if (idx == 7) return 6.0 / 16.0;
	if (idx == 8) return 3.0 / 16.0;
	if (idx == 9) return 11.0 / 16.0;
	if (idx == 10) return 1.0 / 16.0;
	if (idx == 11) return 9.0 / 16.0;
	if (idx == 12) return 15.0 / 16.0;
	if (idx == 13) return 7.0 / 16.0;
	if (idx == 14) return 13.0 / 16.0;
	return 5.0 / 16.0;
}

void fragment() {
	vec2 px = floor(UV * tex_size);
	vec2 suv = (px + 0.5) / tex_size;
	vec2 step_uv = 1.0 / tex_size;

	// Subtle Braid-inspired horizontal time-fold ripple when rewinding with Z.
	if (rewind_pulse > 0.001) {
		float wave = sin(px.y * 0.20 - rewind_pulse * 10.0) * rewind_pulse * 0.95;
		suv.x = clamp(suv.x + floor(wave) * step_uv.x, 0.0, 1.0);
	}

	vec4 raw = texture(TEXTURE, suv);
	vec3 c = raw.rgb;

	// Crisp 1-texel pixel silhouette contrast against brighter neighbors.
	vec3 cl = texture(TEXTURE, suv + vec2(-step_uv.x, 0.0)).rgb;
	vec3 cr = texture(TEXTURE, suv + vec2(step_uv.x, 0.0)).rgb;
	vec3 cu = texture(TEXTURE, suv + vec2(0.0, -step_uv.y)).rgb;
	vec3 cd = texture(TEXTURE, suv + vec2(0.0, step_uv.y)).rgb;
	float lc = luma(c);
	float neighbor_max = max(max(luma(cl), luma(cr)), max(luma(cu), luma(cd)));
	float edge = smoothstep(0.16, 0.40, neighbor_max - lc) * edge_ink;
	vec3 ink_col = mix(vec3(0.035, 0.022, 0.062), vec3(0.11, 0.04, 0.04), dawn_mix);
	c = mix(c, ink_col, edge);

	// Signature Nocturne shadow split-toning + subtle Long/Short perspective mirror temperature.
	float lum = luma(c);
	float short_amt = clamp((1.0 - perspective_mix) * 0.5, 0.0, 1.0);
	vec3 base_shadow = mix(vec3(0.045, 0.028, 0.082), vec3(0.028, 0.046, 0.095), short_amt);
	vec3 base_hi = mix(vec3(1.06, 0.99, 0.88), vec3(0.95, 1.01, 1.08), short_amt);
	vec3 shadow_tint = mix(base_shadow, vec3(0.12, 0.05, 0.07), dawn_mix);
	vec3 hi_tint = mix(base_hi, vec3(1.10, 0.96, 0.82), dawn_mix);
	c = mix(max(c, shadow_tint * 0.65), c * hi_tint, smoothstep(0.06, 0.68, lum));

	// Braid-inspired antique gold/sepia memory wash while folding time back.
	if (rewind_pulse > 0.001) {
		vec3 sepia = vec3(lum * 1.16, lum * 0.96, lum * 0.64);
		c = mix(c, sepia, rewind_pulse * 0.44);
	}

	// Witness-inspired celestial corona hush during the Title Moon Eclipse.
	if (eclipse_glow > 0.001) {
		c = mix(c, c * vec3(1.14, 1.08, 0.94) + vec3(0.05, 0.04, 0.02), eclipse_glow * 0.55);
	}

	// Subtle crimson alert tint around edges during Boss Audit nights or 2x heat.
	vec2 centered = UV - vec2(0.5);
	float dist2 = dot(centered, centered);
	if (boss_pulse > 0.001) {
		c += vec3(0.16, 0.015, 0.025) * boss_pulse * smoothstep(0.08, 0.45, dist2);
	}

	// Warm theater vignette (keeps focus tight on the board, cards, and Raven).
	float vig = 1.0 - smoothstep(0.14, 0.62, dist2) * vignette_strength;
	c *= vig;

	// 4x4 Ordered Bayer Dither + stepped retro color quantization.
	float b = (bayer4(px) - 0.5) * (dither_strength / color_steps);
	c = clamp(floor((c + b) * color_steps + 0.5) / color_steps, 0.0, 1.0);

	// Ultra-delicate pixel scanline cadence on alternate logical rows (disabled in calm mode).
	float scan = 1.0 - scanline_alpha * mod(px.y, 2.0);
	c *= scan;

	COLOR = vec4(c, raw.a);
}
