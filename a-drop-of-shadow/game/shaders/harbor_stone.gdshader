shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

#include "res://shaders/moon_dapple.gdshaderinc"

// The ashlar, brass and lantern panes are built into the same indexed surface.
// Our vertex RGB is sRGB and the fourth channel carries the lamp wattage.
uniform vec2 edge;
uniform int lamp_count;
uniform vec4 lanterns[24];
varying float amber;
uniform float phase = 0.0;
uniform float relit = 0.0;
varying vec3 stone_pos;
varying vec3 pigment;

void vertex() {
	stone_pos = VERTEX;
	// Pool the lanterns' light on the faces nearest the glass. Do this on
	// the coarse voxel mesh rather than adding dozens of per-pixel lights.
	float warm = 0.0;
	for (int i = 0; i < lamp_count; i++) {
		vec3 to_lamp = lanterns[i].xyz - VERTEX;
		float d2 = dot(to_lamp, to_lamp);
		float falloff = max(0.0, 1.0 - d2 * lanterns[i].w);
		float facing = max(dot(NORMAL, to_lamp), 0.0) * inversesqrt(d2 + 0.08);
		warm = max(warm, facing * falloff * falloff);
	}
	amber = warm;
	pigment = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	// A stone chip is fixed to the masonry, even during an orbit or a dive.
	vec3 chip = floor(stone_pos * 12.0 + 0.025);
	float grit = fract(dot(fract(chip * vec3(0.138,0.227,0.317)), chip.yzx + 2.77));
	float salt = 0.966 + 0.068 * grit + 0.065 * step(0.976, grit);
	// Keep the high corners and foot of the screen clear behind the HUD.
	vec2 uv = SCREEN_UV;
	float edges = smoothstep(0.31,0.58,abs(uv.x-0.5));
	float aperture = smoothstep(0.01,0.24,uv.y) * (1.0-smoothstep(0.71,0.98,uv.y));
	float light = (0.11 + 0.89 * aperture) * (1.0-0.70 * edges);
	vec3 paint = pigment;
	if (COLOR.a > 0.05 && COLOR.a < 0.08) {
		// The channel runs from the grille to the pool on all sides.
		vec2 quay = abs(stone_pos.xz) - edge;
		float stream = max(quay.x,quay.y) + stone_pos.y;
		float row = floor((quay.x > quay.y ? stone_pos.z : stone_pos.x) * 12.0);
		float pulse = sin(floor(stream * 14.0) * 0.79 + phase * 2.24 + sin(row * 6.81) * 2.1);
		paint = mix(paint, vec3(0.28,0.76,0.80), 0.34 * smoothstep(0.84,1.0,pulse));
	}
	// Relight the glazed lantern panes along the quay, leaving water and
	// tiles untouched. The shared direction echoes the jetty in the intro.
	float answer = smoothstep(uv.x * 0.54, uv.x * 0.54 + 0.46, relit);
	float lamp = step(0.78, COLOR.a);
	// The same openings in the canopy cross the quay and the playing
	// surface. Lantern glass keeps its own warm signal through the shade.
	vec3 pools = moon_dapple(stone_pos);
	vec3 moon = mix(vec3(0.46, 0.53, 0.75), vec3(1.29, 1.51, 1.62) * pools.z, pools.x);
	paint *= mix(moon, vec3(1.0), lamp);
	paint += vec3(0.017, 0.039, 0.053) * pools.y * (1.0 - lamp);
	ALBEDO = paint * salt * light;
	EMISSION = pigment * COLOR.a * light * mix(1.15, 0.75 + 2.5 * answer, lamp);
	vec3 bounce = vec3(0.98, 0.42, 0.105) * (paint * 0.78 + 0.065);
	EMISSION += bounce * amber * (0.74 + 1.1 * answer) * (0.4 + 0.6 * light) * (1.0 - lamp);
	// The active arch receives a pool of silver light, even at the
	// bottom of the screen. Windows retain their warm glass colour.
	vec2 source = moon_window(stone_pos);
	float reveal = (0.33 + 0.67 * aperture) * (1.0 - lamp);
	EMISSION += vec3(0.072, 0.183, 0.272) * source.x * reveal * pools.z;
	ROUGHNESS = 0.96;
}
