shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/moon_palette.gdshaderinc"
#include "res://shaders/moon_dapple.gdshaderinc"

uniform vec2 edge;
uniform vec4 bus : source_color;
uniform vec4 relay : source_color;
uniform int lamp_count;
uniform vec4 lanterns[24];
uniform float phase = 0.0;
uniform float relit = 0.0;
uniform vec2 axles[4];
uniform float winding = 0.0;
varying vec3 local_point;
varying vec3 pigment;
varying float amber;

void vertex() {
	// Each quarter turn drives one tooth of the 16:8 gear pair. Use
	// the deck's exact bearing so an interrupted turn or undo stays in sync.
	if (COLOR.a > 0.60 && COLOR.a < 0.76) {
		int gear = clamp(int(round((COLOR.a - 0.62) * 25.0)), 0, 3);
		float a = winding * ((gear % 2) == 0 ? 1.0 : -2.0);
		mat2 spin = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a)));
		VERTEX.xz = axles[gear] + spin * (VERTEX.xz - axles[gear]);
		NORMAL.xz = spin * NORMAL.xz;
	}
	local_point = VERTEX;
	pigment = pow(COLOR.rgb, vec3(2.2));
	amber = 0.0;
	for (int i = 0; i < lamp_count; i++) {
		vec3 offset = lanterns[i].xyz - VERTEX;
		float dist2 = dot(offset, offset);
		float falloff = max(0.0, 1.0 - dist2 * lanterns[i].w);
		amber = max(amber, max(dot(NORMAL, offset), 0.0) * inversesqrt(dist2 + 0.08) * falloff * falloff);
	}
}

void fragment() {
	vec3 bus_ink = moon_linear(bus.rgb, OUTPUT_IS_SRGB);
	vec3 relay_ink = moon_linear(relay.rgb, OUTPUT_IS_SRGB);
	// Local coordinates keep the dial and the grain locked to the case
	// through the miniature-to-full-size handoff, including on rewind.
	vec2 p = local_point.xz;
	vec2 snapped = floor(p * 24.0) / 24.0;
	float radial = length(p);
	float wall = max(abs(p.x), abs(p.y));
	float weave = fract(dot(snapped, vec2(75.47, 219.14)));
	vec3 paint = pigment;
	vec3 pools = moon_dapple(local_point);
	float finish_id = COLOR.a;
	if (finish_id > 0.10 && finish_id < 0.16) {
		// Two concentric service tracks. Keep the recess beneath the
		// turning tray dark and unmarked, away from usable exits.
		float rim = radial - edge.x;
		float inlay = 1.0 - smoothstep(0.010, 0.020, min(abs(rim - 0.036), abs(rim - 0.21)));
		paint *= (0.80 + 0.12 * weave) * (0.44 + 0.56 * smoothstep(-0.68, 0.04, rim));
		paint = mix(paint, bus_ink, inlay * 0.30);
		paint *= 1.0 - 0.38 * smoothstep(1.22, 1.70, wall - edge.x);
	} else if (finish_id > 0.20 && finish_id < 0.29) {
		// Narrow joints in the steel, fixed in the local case coordinates.
		float seam = abs(fract(dot(snapped, vec2(0.33, 0.33))) - 0.5);
		paint *= 0.96 + 0.08 * weave - 0.14 * (1.0 - smoothstep(0.0, 0.016, seam));
	}
	// Two narrow gaps in the lid. The glint fades on the outer rim.
	// No transparent layer covers the puzzle or the exits.
	float slit = dot(p, vec2(0.88, -0.46)) + 0.07 * sin(phase * 0.37);
	float silver = 1.0 - smoothstep(0.05, 0.84, abs(abs(slit) - 2.26));
	silver *= (0.47 + 0.53 * pools.x) * (1.0 - smoothstep(edge.x + 0.4, edge.x + 2.8, wall));
	vec2 frame = abs(SCREEN_UV - vec2(0.50, 0.45));
	float shade = (1.0 - 0.56 * smoothstep(0.28, 0.56, frame.y)) * (1.0 - 0.45 * smoothstep(0.32, 0.56, frame.x));
	float lamp = step(0.78, finish_id);
	float reply = smoothstep(SCREEN_UV.x * 0.54, SCREEN_UV.x * 0.54 + 0.46, relit);
	vec3 moon = mix(vec3(0.60, 0.72, 0.92), vec3(1.14, 1.23, 1.37) * pools.z, pools.x);
	moon += vec3(0.25, 0.39, 0.52) * silver * pools.z;
	ALBEDO = paint * moon * shade;
	EMISSION = mix(vec3(0.025, 0.046, 0.095), bus_ink * 0.080, 0.61) * silver * pools.z * shade;
	if (finish_id < 0.17) {
		// Reflected colour in the recess. Keep the lip and bearings dark.
		EMISSION += paint * (0.19 + 0.13 * pools.x) * shade;
	}
	if (abs(finish_id - 0.58) < 0.012) {
		float scan = sin(dot(p, vec2(1.7, -1.7)) - phase * 1.31);
		EMISSION += bus_ink * (0.31 + 0.29 * smoothstep(0.60, 1.0, scan)) * shade;
	}
	EMISSION += relay_ink * (paint + 0.10) * amber * (0.8 + reply) * shade;
	EMISSION += lamp * pigment * (1.18 + 1.8 * reply + 0.08 * sin(phase * 0.71)) * shade;
	if (finish_id > 0.48 && finish_id < 0.53) {
		float glint = max(0.0, sin(phase * 0.97 + dot(p, vec2(3.6, 1.46))));
		EMISSION += 0.43 * pigment * shade * glint * glint * glint;
	}
	float metal = float(finish_id > 0.19 && finish_id < 0.76);
	ROUGHNESS = mix(0.84, 0.48, metal);
	METALLIC = 0.19 * metal;
	if (OUTPUT_IS_SRGB) {
		// Convert the sum once to keep low-level reflected light visible
		// without doubling highlights where paint and glass overlap.
		vec3 lit = moon_display(ALBEDO + EMISSION);
		ALBEDO = moon_display(ALBEDO);
		EMISSION = lit - ALBEDO;
	}
}
