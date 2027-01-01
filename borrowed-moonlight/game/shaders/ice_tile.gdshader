shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

#include "res://shaders/moon_palette.gdshaderinc"
#include "res://shaders/moon_dapple.gdshaderinc"
#include "res://shaders/stone_contact.gdshaderinc"
uniform vec3 cell;
uniform bool miniature;
varying vec3 position_on_board;

void vertex() {
	stone_xz = VERTEX.xz;
	// Follow the turning stone through a fixed field of moonlight.
	position_on_board = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

uniform vec4 ice_light : source_color = vec4(0.54, 0.82, 0.98, 1.0);
uniform vec4 ice_deep : source_color = vec4(0.24, 0.47, 0.78, 1.0);
uniform vec4 dyed_tint : source_color = vec4(0.26, 0.78, 0.76, 1.0);
uniform float is_dyed : hint_range(0.0, 1.0) = 0.0;
// 0 plain ice, 1 moonlit, 2 shaded. Also distinguish the states by texture.
uniform float moon_phase = 0.0;

void fragment() {
	vec2 uv = UV;
	float edge = max(abs(uv.x - 0.5), abs(uv.y - 0.5)) * 2.0;
	float bevel = smoothstep(0.84, 0.94, edge) * (1.0 - smoothstep(0.95, 0.99, edge));
	float outer_grout = smoothstep(0.94, 1.0, edge);
	float diag = uv.x * 0.72 + uv.y * 0.72;
	float streak1 = 1.0 - smoothstep(0.0, 0.055, abs(fract(diag * 1.5 - wsf_moon_time * 0.045) - 0.5));
	float streak2 = (1.0 - smoothstep(0.0, 0.032, abs(fract(diag * 2.4 + 0.28) - 0.5))) * 0.5;
	vec3 base = mix(moon_linear(ice_deep.rgb, OUTPUT_IS_SRGB), moon_linear(ice_light.rgb, OUTPUT_IS_SRGB), clamp(0.85 - uv.y * 0.55, 0.0, 1.0));
	base = mix(base, moon_linear(dyed_tint.rgb, OUTPUT_IS_SRGB), is_dyed * 0.12);
	base = mix(base, vec3(0.84, 0.97, 1.0), bevel * 0.55 + streak1 * 0.22 + streak2 * 0.16);
	base = mix(base, vec3(0.14, 0.28, 0.52), outer_grout * 0.65);
	float dark = step(1.5, moon_phase);
	float sigil = 0.0;
	if (moon_phase > 0.5) {
		vec2 p = floor(uv * 24.0) - vec2(11.5);
		float groove = step(0.8, fract((p.y + 0.5) * 0.2)) * (1.0 - smoothstep(0.76, 0.9, edge));
		vec3 basalt = mix(vec3(0.085, 0.075, 0.20), vec3(0.025, 0.17, 0.20), is_dyed * 0.12);
		base = mix(base, basalt + vec3(0.08, 0.10, 0.16) * (bevel + 0.58 * groove), dark);
		float disc = 1.0 - step(6.7, length(p));
		float eclipse = step(5.65, length(p - vec2(2.5, -2.5)));
		sigil = disc * eclipse;
		base = mix(base, vec3(0.04, 0.12, 0.3), disc * 0.66 * (1.0 - dark));
		base = mix(base, mix(vec3(1.0, 0.94, 0.68), vec3(0.96, 0.60, 0.24), dark), sigil);
	}
	// Preserve the phase symbol and the contrast of dormant lunar ice.
	if (!miniature) {
		vec3 moon = moon_dapple(position_on_board);
		vec3 lit = mix(vec3(0.58, 0.72, 0.91), vec3(1.08, 1.14, 1.19) * moon.z, moon.x);
		base *= mix(lit, vec3(1.0), max(sigil, dark * 0.64));
	}
	ALBEDO = settle_light(base, stone_xz);
	ROUGHNESS = mix(0.32, 0.88, dark);
	METALLIC = 0.05;
	SPECULAR = 0.30;
	EMISSION = base * (0.06 + bevel * 0.10 + streak1 * 0.12 * (1.0 - dark) + sigil * 0.28);
	if (!miniature) {
		vec2 source = moon_window(position_on_board);
		EMISSION += vec3(0.034, 0.081, 0.135) * (0.55 * source.x + source.y) * (1.0 - sigil);
	}
	EMISSION += reflected_light(stone_xz);
	EMISSION += edge_glow(stone_xz,0.68,position_on_board.xz) * (1.0 - 0.75*sigil);
	if (OUTPUT_IS_SRGB) {
		// Convert the sum once to keep low-level reflected light visible
		// without doubling highlights where paint and glass overlap.
		vec3 lit = moon_display(ALBEDO + EMISSION);
		ALBEDO = moon_display(ALBEDO);
		EMISSION = lit - ALBEDO;
	}
}
