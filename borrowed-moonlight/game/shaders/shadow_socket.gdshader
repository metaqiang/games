shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

#include "res://shaders/ember_imprint.gdshaderinc"
#include "res://shaders/moon_palette.gdshaderinc"
global uniform float wsf_moon_time;
uniform bool on_stone = false;
uniform bool meeting = false;
uniform float weight;
uniform float water_side = 1.0;
uniform vec3 stage;
uniform bool is_water = true;
uniform bool ripples = false;
uniform bool show_landing = false;
uniform bool is_live = false;
uniform float contact_pool = -1.0;
uniform bool is_relay = false;
uniform vec2 flow = vec2(0.0, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	// Ordinary shafts go into the actual stone or ice material.
	if (on_stone) {
		discard;
	}
	// One softly rounded cell. Transmitted light grows toward the far side
	// of the glass, while the side nearest the caster stays in partial shade.
	vec2 p = (UV - 0.5) * 2.0;
	vec2 q = abs(p) - 0.64;
	float edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	float coverage = 1.0 - smoothstep(-0.18, 0.34, edge);
	float along = dot(p, flow);
	float wash = smoothstep(-0.81, 0.69, along);
	vec3 shade = is_water ? vec3(0.008, 0.16, 0.25) : vec3(0.39, 0.048, 0.043);
	vec3 light = is_water ? vec3(0.08, 0.85, 0.73) : vec3(1.0, 0.39, 0.085);
	if (is_relay) {
		shade = mix(shade, vec3(0.38, 0.21, 0.7), 0.29);
	}
	float scattered = 0.23 + 0.59 * wash;
	ALBEDO = mix(shade, light, scattered) * (is_live ? 1.12 : 1.0);
	// Only the empty water landing shimmers. Its pixel highlights travel in
	// the projected direction and stay within this tile's feathered footprint.
	if (ripples && !is_live) {
		vec2 cell = (floor(p * 13.0) + 0.5) / 13.0;
		float across = dot(cell, vec2(-flow.y, flow.x));
		float advance = dot(cell, flow) - wsf_moon_time * 0.62;
		float ripple = cos(advance * 7.2 + 1.55 * across * across + 0.37 * sin(across * 8.0));
		float glint = smoothstep(0.77, 0.98, ripple) * smoothstep(-0.4, 0.86, cos(across * 11.0 + advance * 3.0));
		ALBEDO = mix(ALBEDO, vec3(0.43, 1.0, 0.93), 0.49 * glint);
	}
	// Make the first few landings legible even with motion disabled.
	if (show_landing) {
		ALBEDO = mix(ALBEDO, vec3(0.22, 0.97, 0.88), 0.28 * wash);
	}
	ALPHA = coverage * fade * (show_landing ? 0.78 : (is_live ? 0.68 : 0.62));
	if (!is_water && !meeting && !is_live && !is_relay) {
		vec4 seal = ember_imprint(p*0.47,flow,wsf_moon_time);
		ALBEDO = OUTPUT_IS_SRGB ? moon_display(seal.rgb) : seal.rgb;
		ALPHA = seal.a * fade;
	}
	// A very fine inner bevel separates the single receiving surface
	// from the lighter mist above it, even without motion or bloom.
	if (!is_live && show_landing) {
		float bevel = 1.0 - smoothstep(0.012, 0.065, abs(edge - 0.17));
		ALBEDO = mix(ALBEDO, light * 1.20, 0.68 * bevel);
		ALPHA = max(ALPHA, fade * (0.80 * bevel + 0.09 * coverage));
	}
	// A direct hit condenses on the enamel. The same footprint first
	// catches the light, then fills from the centre under the water ripples.
	if (contact_pool >= 0.0) {
		vec2 texel = (floor(p * 14.0) + 0.5) / 14.0;
		float radius = length(texel);
		float light_up = smoothstep(0.0, 0.15, contact_pool);
		float reach = 0.11 + 1.32 * smoothstep(0.12, 0.94, contact_pool);
		float wet = light_up * (1.0 - smoothstep(reach - 0.09, reach + 0.09, radius));
		float rim = 1.0 - smoothstep(0.0, 0.065, abs(edge - 0.13));
		vec3 shallow = mix(vec3(0.012, 0.34, 0.55), vec3(0.07, 0.92, 0.82), wash);
		ALBEDO = mix(ALBEDO, shallow, 0.85 * wet);
		ALBEDO = mix(ALBEDO, vec3(0.43, 1.0, 0.93), 0.75 * rim * light_up);
		ALPHA = max(ALPHA, fade * (coverage * (0.67 + 0.27 * wet) + rim * 0.22) * light_up);
	}

	// Overlap both soft footprints in one draw. The cool wash spreads
	// across the warm side, reflecting as a patch of broken moonlight.
	if (meeting) {
		vec2 texel = (floor(p * 14.0) + 0.5) / 14.0;
		float across = water_side * dot(texel, vec2(-flow.y, flow.x));
		float rise = dot(texel, flow);
		float shift = 0.15 * sin(5.6 * rise + stage.x * 2.5) + 0.17 * rise;
		float wet = smoothstep(-0.49, 0.48, across - shift + stage.y * 0.32 + stage.z * 1.6);
		vec3 sea = mix(vec3(0.008, 0.27, 0.39), vec3(0.045, 0.96, 0.84), wash);
		vec3 ember = mix(vec3(0.56, 0.068, 0.036), vec3(1.0, 0.52, 0.084), wash);
		float fleck = smoothstep(0.48, 0.98, sin(20.0 * rise + across * 4.0 - stage.y * 2.1))
				* smoothstep(-0.32, 0.96, cos(13.0 * across + 5.0 * rise + stage.x));
		vec3 glaze = mix(ember, sea, wet);
		float pearl = wet * (1.0 - wet) * (0.8 + 1.3 * stage.y) + 0.43 * fleck * stage.y;
		glaze = mix(glaze, vec3(0.87, 1.0, 0.95), pearl) * (1.0 + 0.31 * stage.y);
		ALBEDO = mix(ALBEDO, glaze, weight);
		ALPHA = mix(ALPHA, coverage * fade * 0.95, weight);
	}
	// Keep the halo round as a live receiver narrows to a point.
	if (is_live) {
		ALPHA *= 1.0 - smoothstep(0.27, 0.98, length(p));
	}
}
