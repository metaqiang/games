shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

#include "res://shaders/moon_palette.gdshaderinc"
global uniform float wsf_moon_time;
uniform vec4 petal : source_color;

// The canopy clock freezes with reduced motion or disabled ambient effects.
// Instance red carries wind phase, green selects a bloom, blue folds a tuft.
void vertex() {
	float gust = wsf_moon_time * 2.38 + INSTANCE_CUSTOM.r * 6.283185;
	float stem = clamp(VERTEX.y / 0.16, 0.0, 1.0);
	float growth = INSTANCE_CUSTOM.b * mix(1.0, INSTANCE_CUSTOM.g, UV.y);
	float wind = 0.026 * sin(gust) + 0.010 * sin(1.72 * gust + VERTEX.x * 13.0);
	VERTEX.xz += vec2(wind, 0.019 * cos(gust * 0.88)) * stem * stem;
	VERTEX *= growth;
	if (growth < 0.01) {
		VERTEX.y -= 0.028;
	}
}

void fragment() {
	vec3 pigment = pow(COLOR.rgb, vec3(2.2));
	if (UV.x > 0.75) {
		pigment = moon_linear(petal.rgb, OUTPUT_IS_SRGB);
	}
	ALBEDO = pigment;
	EMISSION = pigment * (UV.x > 0.25 ? 0.38 : 0.11);
	ROUGHNESS = 0.86;
	if (OUTPUT_IS_SRGB) {
		// Convert the sum once to keep low-level reflected light visible
		// without doubling highlights where paint and glass overlap.
		vec3 lit = moon_display(ALBEDO + EMISSION);
		ALBEDO = moon_display(ALBEDO);
		EMISSION = lit - ALBEDO;
	}
}
