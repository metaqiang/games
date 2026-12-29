shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, fog_disabled;

global uniform vec2 wsf_moon_ray;
global uniform vec4 wsf_moon_field;
global uniform float wsf_moon_time;
uniform bool memory_window = false;
uniform float imprint : hint_range(0.0, 1.0) = 0.0;

#include "res://shaders/beam_volume.gdshaderinc"

uniform float visibility = 1.0;
uniform vec4 moon_color : source_color;

// Integrate a slotted roof opening over the visible part of the tilted
// beam. Sample in roof coordinates so the ribs stay put under free look.
void fragment() {
	float span = lit_path(SCREEN_UV, VERTEX.z, INV_PROJECTION_MATRIX);
	float step_size = span / 7.0;
	float column = 0.0;
	for (int i = 0; i < 7; i++) {
		vec3 p = entry + ray * (step_size * (float(i) + 0.5));
		float height = 0.5 - p.y;
		float soft = 0.026 + height * 0.095;
		float slot = p.x / (0.87 + height * 0.13);
		float width = abs(slot - 0.052);
		float main_gap = 1.0 - smoothstep(0.115 - soft * 0.45, 0.115 + soft, width);
		float left_gap = 1.0 - smoothstep(0.008, 0.074, abs(slot + 0.233));
		float right_gap = 1.0 - smoothstep(0.008, 0.049, abs(slot - 0.285));
		float fog = 1.0 - smoothstep(0.20, 0.50, abs(slot));
		float bands = main_gap + 0.42 * left_gap + 0.18 * right_gap + fog * 0.16;
		float depth_profile = 1.0 - smoothstep(0.08, 0.5, abs(p.z));
		float drift = 0.96 + 0.04 * sin(37.0 * slot + height * 5.0 + wsf_moon_time * 0.68);
		float fade = smoothstep(0.0, 0.32, height) * (1.0 - smoothstep(0.39, 1.0, height));
		column += bands * depth_profile * drift * fade;
	}
	vec3 center = entry + ray * (span * 0.5);
	float across = 0.5 - center.x;
	float along = 0.5 - center.y;
	float swell = 0.94 + 0.06 * sin(wsf_moon_time * 0.45 + across * 3.0);
	float reveal = 1.0 + 0.43 * sin(3.141593 * wsf_moon_field.z) * wsf_moon_field.w;
	float air = 1.0 - exp(-0.35 * column * step_size / local_speed);
	ALBEDO = moon_color.rgb;
	ALPHA = air * swell * reveal * visibility;
	if (memory_window) {
		// A pair of silk edges in the upper mist. The paler one follows the
		// first with a delay. Neither reaches the puzzle's receiving plane.
		float hold = smoothstep(0.0, 1.0, imprint);
		float phase = wsf_moon_time * 0.49 - 4.0 * along;
		float ribbon = across - 0.44 - 0.029 * sin(phase);
		float wake = across - 0.57 - 0.029 * sin(phase - 0.82);
		float veil = 1.0 - smoothstep(0.56, 0.91, along);
		float silver = 1.0 - smoothstep(0.005, 0.032, abs(ribbon));
		float lilac = 1.0 - smoothstep(0.008, 0.065, abs(wake));
		// Thin, incomplete echoes of the lunar rim, bowed toward the quay.
		float x = (across - 0.49) * 3.3;
		float bow = along - 0.57 + x * x * 0.135 + 0.012 * sin(phase);
		float rim = 1.0 - smoothstep(0.002, 0.014, abs(bow));
		float echo = 1.0 - smoothstep(0.003, 0.018, abs(bow - 0.054));
		float arcs = (rim + (0.25 + hold * 0.6) * echo) * (1.0 - smoothstep(0.3, 1.0, abs(x)));
		vec3 mist = mix(vec3(0.29, 0.97, 0.91), vec3(0.68, 0.56, 1.0), smoothstep(0.43, 0.73, across));
		vec3 pearl = vec3(0.80, 1.0, 0.99) * (silver * 0.49 + arcs * 0.93);
		vec3 trail = vec3(0.66, 0.66, 1.0) * lilac * (0.35 + hold * 0.61);
		ALBEDO = mix(moon_color.rgb, mist, veil) +
			(pearl + trail) * veil * (1.0 + 0.35 * hold);
		float trim = (1.0 - smoothstep(0.39, 0.96, along)) * smoothstep(0.0, 0.3, along);
		ALPHA = max(air * 0.76, trim * min(span, 1.0) * 0.14) * swell * reveal * visibility;
	}
}
