shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

#include "res://shaders/moon_palette.gdshaderinc"
uniform float current = 0.0;
uniform float relit = 0.0;

void fragment() {
	// The GLB has linear paint. Amber glass and the verdigris
	// meridian are separate from the cool, low-reflectance enamel.
	float glass = smoothstep(0.83, 0.96, COLOR.r);
	float led = smoothstep(0.75, 0.925, COLOR.g) * (1.0 - glass);
	float glancing = 1.0 - max(0.0, dot(NORMAL, VIEW));
	float edge = glancing * glancing;
	float shade = mix(1.0, 0.59, smoothstep(0.32, 0.53, abs(SCREEN_UV.x - 0.5)));
	shade *= 0.29 + 0.71 * smoothstep(0.0, 0.19, SCREEN_UV.y)
		* (1.0 - smoothstep(0.79, 1.0, SCREEN_UV.y));
	vec3 silver = vec3(0.89, 1.04, 1.05) * dot(COLOR.rgb, vec3(0.24, 0.64, 0.12));
	// The brass meridian is a dormant port instrument until the puzzle
	// resolves. Restore its gold and let the glass lead the final sweep.
	vec3 paint = mix(silver, COLOR.rgb, mix(0.51 + 0.11 * glass, 0.95, relit));
	shade *= mix(0.34, 1.0, relit);
	ALBEDO = paint * shade;
	EMISSION = (paint * (0.09 + (0.69 + current + relit * 1.2) * glass
		+ led * (0.44 + current)) + vec3(0.059, 0.091, 0.103) * edge) * shade;
	ROUGHNESS = 0.76;
	if (OUTPUT_IS_SRGB) {
		// Convert the sum once to keep low-level reflected light visible
		// without doubling highlights where paint and glass overlap.
		vec3 lit = moon_display(ALBEDO + EMISSION);
		ALBEDO = moon_display(ALBEDO);
		EMISSION = lit - ALBEDO;
	}
}
