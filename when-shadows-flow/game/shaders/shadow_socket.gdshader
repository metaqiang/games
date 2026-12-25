shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform bool is_water = true;
uniform bool ripples = false;
uniform bool show_landing = false;
uniform bool is_live = false;
uniform bool is_relay = false;
uniform vec2 flow = vec2(0.0, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	// One softly rounded cell. Transmitted light grows toward the far side
	// of the glass, while the side nearest the caster stays in partial shade.
	vec2 p = (UV - 0.5) * 2.0;
	vec2 q = abs(p) - 0.64;
	float edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	float coverage = 1.0 - smoothstep(-0.07, 0.34, edge);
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
		float advance = dot(cell, flow) - TIME * 0.62;
		float ripple = cos(advance * 7.2 + 1.55 * across * across + 0.37 * sin(across * 8.0));
		float glint = smoothstep(0.77, 0.98, ripple) * smoothstep(-0.4, 0.86, cos(across * 11.0 + advance * 3.0));
		ALBEDO = mix(ALBEDO, vec3(0.43, 1.0, 0.93), 0.49 * glint);
	}
	// Make the first few landings legible even with motion disabled.
	if (show_landing) {
		ALBEDO = mix(ALBEDO, vec3(0.22, 0.97, 0.88), 0.28 * wash);
	}
	ALPHA = coverage * fade * (show_landing ? 0.78 : (is_live ? 0.68 : 0.54));
}
