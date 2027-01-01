shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/moon_palette.gdshaderinc"
global uniform float wsf_moon_time;
uniform vec4 mineral : source_color;
uniform bool strata = false;
uniform bool shore = false;
uniform float tide;
varying vec3 stone;
varying float cut;
varying float course;
varying vec3 board_pos;

void vertex() {
	stone = VERTEX;
	board_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	cut = UV2.x;
	course = COLOR.r;
}

void fragment() {
	vec3 pigment = moon_linear(mineral.rgb, OUTPUT_IS_SRGB);
	// A chipped lip, flaked vertical mineral layers and a darker seam
	// between courses. Local grain is fixed to the stone through a fall.
	vec2 chip = floor(vec2(stone.x+stone.z,stone.y)*vec2(37.0,62.0));
	float rough = fract(dot(fract(chip * vec2(0.272,0.173)),vec2(7.41,11.9)));
	float vein = sin(chip.x*0.79+sin(chip.x*.23));
	float veil = 0.28*vein + 0.64*rough;
	vec3 gleam = vec3(0.0);
	float damp = 0.31;
	if (strata) {
		float seam = smoothstep(0.10,0.40,abs(stone.y));
		pigment *= (0.58+0.36*course) * (0.92 + 0.043*veil - 0.21*seam);
		pigment *= mix(vec3(0.68,0.79,0.91), vec3(1.04,1.0,1.0), smoothstep(-0.41,0.29,stone.y));
		damp += 0.06 * veil + 0.17 * seam;
		if (abs(cut-4.0)<0.4) {
			gleam = vec3(0.036,0.064,0.085) * (0.58+0.42*veil);
		}
	} else if (shore) {
		float height = board_pos.y-tide;
		float edge = height - 0.013*veil;
		float wave = sin(dot(board_pos.xz,vec2(9.1,11.7))+wsf_moon_time*1.62+0.45*veil);
		damp = 1.0-smoothstep(0.055,0.19,edge);
		pigment *= mix(vec3(0.92,0.94,1.0),vec3(0.25,0.46,0.58),damp);
		float froth = 1.0-smoothstep(0.006,0.028,abs(edge-0.023-0.012*wave));
		gleam = vec3(0.082,0.185,0.221) * froth * smoothstep(-0.56,0.77,wave);
		gleam += vec3(0.005,0.035,0.054) * (1.0-smoothstep(-0.14,0.0,height));
	}
	ALBEDO = OUTPUT_IS_SRGB ? moon_display(pigment)*vec3(.83,.79,.77) : pigment;
	EMISSION = OUTPUT_IS_SRGB ? moon_display(pigment+gleam)-moon_display(pigment) : gleam;
	ROUGHNESS = mix(0.79,0.26,damp);
	SPECULAR = 0.19;
}
