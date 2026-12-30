shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;

#include "res://shaders/moon_dapple.gdshaderinc"

// The concrete, conduit and opal glass are built into the same indexed surface.
// Our vertex RGB is sRGB and the fourth channel carries the lamp wattage.
uniform vec2 edge;
uniform vec4 concrete : source_color;
uniform vec4 conduit : source_color;
uniform vec4 window : source_color;
uniform int lamp_count;
uniform vec4 lanterns[24];
varying float amber;
uniform float phase = 0.0;
uniform float relit = 0.0;
uniform bool outer_quay = false;
varying vec3 stone_pos;
varying vec3 pigment;

void vertex() {
	// At 0.95 the fourth channel marks the wired blossom. Bend the
	// crown and pendant lamps together, anchored at the ceramic foot.
	if (abs(COLOR.a - 0.95) < 0.006) {
		float bend = smoothstep(1.58, 2.52, VERTEX.y);
		float wind = dot(VERTEX.xz, vec2(0.40, 0.63)) + phase * 1.86;
		VERTEX.xz += vec2(0.047, 0.017) * bend * (sin(wind) + 0.32 * sin(wind * 2.31));
		COLOR.a = COLOR.r > 0.96 ? 0.89 : (COLOR.r > COLOR.g * 1.36 ? 0.245 : 0.037);
	}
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
	// Preserve the value hierarchy of the original architectural casts.
	float value = dot(pigment, vec3(0.24, 0.65, 0.11));
	vec3 tint = concrete.rgb / max(0.11, dot(concrete.rgb, vec3(0.24, 0.65, 0.11)));
	pigment = mix(pigment, tint * value, (1.0 - step(0.18, COLOR.a)) * 0.78);
}

void fragment() {
	// A stone chip is fixed to the masonry, even during an orbit or a dive.
	vec3 chip = floor(stone_pos * 12.0 + 0.025);
	float grit = fract(dot(fract(chip * vec3(0.138,0.227,0.317)), chip.yzx + 2.77));
	// Fine aggregate, broad rain stains and a broken waterline. These
	// follow the original cast surfaces when the camera moves.
	vec3 normal_world = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float up = smoothstep(0.76, 0.96, normal_world.y);
	vec2 form_uv = mix(vec2(stone_pos.x + stone_pos.z, stone_pos.y), stone_pos.xz, up);
	float seep = moon_canopy(form_uv * vec2(3.1, 0.7));
	float grain_noise = moon_canopy(form_uv * vec2(17.0, 15.0));
	float salt = 0.902 + 0.072 * grit + 0.094 * grain_noise + 0.05 * seep;
	float skirt = 1.0 - smoothstep(-0.19, 0.24, stone_pos.y - 0.24 * seep);
	salt *= 1.0 - skirt * 0.32 - 0.13 * (1.0 - up) * smoothstep(0.57, 0.96, seep);
	// Keep the high corners and foot of the screen clear behind the HUD.
	vec2 uv = SCREEN_UV;
	float edges = smoothstep(0.31,0.58,abs(uv.x-0.5));
	float aperture = smoothstep(0.01,0.24,uv.y) * (1.0-smoothstep(0.71,0.98,uv.y));
	float light = (0.43 + 0.57 * aperture) * (1.0 - 0.69 * edges);
	// The near wall is under the canopy. Keep the floor of the image
	// dark and quiet even when the white steps face the viewer.
	float foreground = smoothstep(0.71, 0.96, uv.y);
	light *= 1.0 - 0.59 * foreground;
	vec3 paint = pigment;
	if (COLOR.a > 0.05 && COLOR.a < 0.08) {
		// The channel runs from the grille to the pool on all sides.
		vec2 quay = abs(stone_pos.xz) - edge;
		float stream = max(quay.x,quay.y) + stone_pos.y;
		float row = floor((quay.x > quay.y ? stone_pos.z : stone_pos.x) * 12.0);
		// The same path length continues from the horizontal lip to
		// each vertical spill, with staggered rivulets and a finer wake.
		float flow = floor(stream * 24.0) * 0.48 + phase * 3.72;
		float groove = sin(row * 6.81);
		float pulse = sin(flow + groove * 2.1);
		float threads = smoothstep(.71,.97,sin(flow * 1.67 + groove * 8.5));
		paint *= .86 + .12 * groove;
		paint = mix(paint, mix(concrete.rgb, conduit.rgb, 0.41), .38 * smoothstep(.32,.99,pulse));
		paint += vec3(.08,.15,.20) * threads * smoothstep(-.2,.9,pulse);
	}
	// Relight the glazed lantern panes along the quay, leaving water and
	// tiles untouched. The shared direction echoes the jetty in the intro.
	float answer = smoothstep(uv.x * 0.54, uv.x * 0.54 + 0.46, relit);
	float lamp = step(0.78, COLOR.a);
	// The same openings in the canopy cross the quay and the playing
	// surface. Lantern glass keeps its own warm signal through the shade.
	vec3 pools = moon_dapple(stone_pos);
	vec3 moon = mix(vec3(0.52, 0.63, 0.82), vec3(1.14, 1.23, 1.37) * pools.z, pools.x);
	// Oblique gaps between the overhead decks rake across the piers, with
	// each step breaking the shaft at its own height. Never on a puzzle tile.
	vec2 deck_uv = stone_pos.xz + wsf_moon_ray * (stone_pos.y * 0.57);
	float slit = abs(fract(dot(deck_uv, vec2(0.078, -0.127)) + 0.27) - 0.5);
	float cut = (1.0 - smoothstep(0.079, 0.109, slit)) + 0.40 * (1.0 - smoothstep(0.007, 0.016, abs(slit - 0.137)));
	moon += vec3(0.41, 0.46, 0.54) * cut * pools.z;
	paint *= mix(moon, vec3(1.0), lamp);
	paint += vec3(0.045, 0.052, 0.049) * pools.y * (1.0 - lamp);
	ALBEDO = paint * salt * light;
	EMISSION = pigment * COLOR.a * light * mix(1.15, 0.75 + 2.5 * answer, lamp);
	// A low-current tracer runs inside the recessed service slits.
	float supply = step(0.65, COLOR.a) * (1.0 - step(0.765, COLOR.a));
	float pulse_pos = fract(dot(stone_pos.xz, vec2(0.145, -0.116)) - phase * 0.19);
	float flux = 1.0 - smoothstep(0.02, 0.14, abs(pulse_pos - 0.5));
	EMISSION += pigment * supply * (0.22 + 0.46 * flux + 0.54 * answer) * light;
	vec3 bounce = mix(window.rgb, vec3(1.0), 0.20) * 0.74 * (paint * 0.78 + 0.065);
	EMISSION += bounce * amber * (0.74 + 1.1 * answer) * (0.4 + 0.6 * light) * (1.0 - lamp);
	// The active arch receives a pool of silver light, even at the
	// bottom of the screen. Windows retain their warm glass colour.
	vec2 source = moon_window(stone_pos);
	float reveal = (0.43 + 0.57 * aperture) * (1.0 - lamp) * (1.0 - foreground);
	EMISSION += mix(vec3(0.13, 0.18, 0.26), 0.22 * conduit.rgb, 0.25) * source.x * reveal * pools.z;
	// Darken the tide line. The pool reflects broken moonlight on the
	// exposed sides of the lower courses without brightening the lamp glass.
	float foot = (1.0 - lamp) * (1.0 - smoothstep(-0.31, 0.21, stone_pos.y));
	float wet = 1.0 - smoothstep(-0.28, -0.06, stone_pos.y);
	vec2 grain = floor(stone_pos.xz * 19.0) / 19.0;
	float caustic = sin(dot(grain, vec2(5.8, 4.1)) + phase * 0.96);
	float trace = cos(stone_pos.y * 37.0 + caustic * 1.9 - phase * 1.58);
	ALBEDO *= 1.0 - 0.38 * wet * foot;
	EMISSION += vec3(0.054, 0.071, 0.072) * smoothstep(0.62, 0.97, trace) * foot * pools.x * light;
	// A broken silver edge on exposed, wet ledges. Restrict to the
	// horizontal stone, away from the central playing surface.
	float rain = smoothstep(0.66, 0.96, sin(dot(grain, vec2(1.74, 4.76)) + 0.96 * phase + grit));
	EMISSION += vec3(0.063, 0.071, 0.067) * rain * up * light * pools.x * (1.0 - lamp);
	EMISSION *= 1.0 - foreground * 0.65;
	// Leave the turntable and playable courtyard at full exposure. The
	// outer stone steps emerge from blue shade as the port lights up.
	if (outer_quay) {
		vec3 dusk = mix(vec3(0.34, 0.42, 0.50), vec3(0.70), step(0.65, COLOR.a));
		vec3 gain = mix(dusk, vec3(1.0), answer);
		ALBEDO *= gain;
		EMISSION *= gain;
	}
	ROUGHNESS = 0.96 - 0.17 * wet;
}
