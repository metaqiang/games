shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float wsf_moon_time;
uniform float ember_heat = 0.0;
uniform vec4 ember_plane = vec4(0.0);
varying float fire_side;
varying float seam;

void vertex() {
	fire_side = dot(ember_plane, MODEL_MATRIX * vec4(VERTEX, 1.0));
	seam = smoothstep(0.18, 0.29, abs(VERTEX.x));
}

// Keep the waxed cape and canvas matte. Only the two golden slits use
// full red with this much distance between green and blue in the palette.
void fragment() {
	vec3 coat = COLOR.rgb;
	float face = smoothstep(0.18, 0.90, dot(NORMAL, VIEW));
	vec3 skylight = mix(vec3(0.18, 0.215, 0.285), vec3(0.51, 0.49, 0.47), face);
	float glint = step(0.96, coat.r) * step(0.28, coat.g - coat.b);
	// Select salt canvas and signal cloth in the model's linear palette,
	// before conversion. The lining and eye slits keep their full contrast.
	float hood = smoothstep(0.13, 0.39, min(coat.r, min(coat.g, coat.b)));
	float scarf = step(0.12, coat.r) * (1.0 - smoothstep(0.17, 0.32, coat.g / max(0.01, coat.r)));
	coat *= mix(vec3(1.0), vec3(1.29, 0.72, 0.92), scarf);
	float rim = hood * max(1.0 - face, seam * 0.65) * (0.76 + 0.24 * NORMAL.y);
	vec3 reflected = vec3(0.10, 0.19, 0.24) * rim + vec3(0.096, 0.008, 0.006) * scarf;
	if (ember_heat > 0.0) {
		float reach = smoothstep(-0.095, 0.31, fire_side);
		float cloth = smoothstep(0.03, 0.22, max(coat.b, coat.r)) * (1.0 - glint);
		float flicker = 0.92 + 0.08 * sin(wsf_moon_time * 8.2);
		float warmth = reach * cloth * ember_heat * flicker;
		coat *= vec3(1.0, 1.0 - 0.13 * warmth, 1.0 - 0.28 * warmth);
		reflected += vec3(0.39, 0.108, 0.021) * warmth;
	}
	// COLOR_0 in the GLB is linear. Compatibility shades in display space.
	if (OUTPUT_IS_SRGB) {
		float canvas = smoothstep(0.34, 0.72, min(coat.r, min(coat.g, coat.b)));
		coat = mix(coat * 12.92, 1.055 * pow(coat, vec3(1.0 / 2.4)) - 0.055,
			step(vec3(0.0031308), coat));
		coat *= 1.0 - 0.06 * canvas;
		skylight = mix(vec3(0.38, 0.42, 0.49), vec3(0.65, 0.64, 0.63), face);
		reflected *= 0.75;
	}
	ALBEDO = coat * 0.65;
	EMISSION = mix(coat * skylight, coat * vec3(1.34, 1.10, 0.81), glint) + reflected;
	ROUGHNESS = 0.88;
	SPECULAR = 0.10;
}
