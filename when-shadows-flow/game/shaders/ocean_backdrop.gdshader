shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

uniform vec4 deep_color : source_color = vec4(0.035, 0.062, 0.156, 1.0);
uniform vec4 fog_color : source_color = vec4(0.09, 0.26, 0.35, 1.0);
uniform vec4 glint_color : source_color = vec4(0.54, 0.98, 0.84, 1.0);
uniform vec4 accent_color : source_color = vec4(0.93, 0.73, 0.44, 1.0);
uniform float anim_on : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p = rot * p * 2.03 + vec2(1.7, 9.2);
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float dist = length(p);
	float t = TIME * anim_on * 0.28;

	// Stretched painterly sea swells (anisotropic horizontal flow, zero polka-dots!)
	vec2 flow_a = vec2(p.x * 11.0 + t * 0.55, p.y * 26.0 - t * 0.22);
	vec2 flow_b = vec2(p.x * 18.0 - t * 0.35, p.y * 42.0 + t * 0.18);
	float n1 = fbm(flow_a);
	float n2 = fbm(flow_b + vec2(n1 * 1.4, -n1 * 0.9));

	// Soft elongated water sheen ribbons & delicate horizon moonlight mist
	float ribbon = smoothstep(0.60, 0.84, n2) * smoothstep(0.95, 0.12, dist);
	float fine_crest = smoothstep(0.76, 0.91, n1 * 0.55 + n2 * 0.65) * smoothstep(0.88, 0.08, dist);
	float depth_t = clamp(dist * 1.28, 0.0, 1.0);
	float horizon_mist = smoothstep(0.50, -0.45, p.y) * smoothstep(1.15, 0.10, dist);

	vec3 col = mix(fog_color.rgb * 0.72, deep_color.rgb * 0.84, depth_t);
	col = mix(col, fog_color.rgb * 1.08, horizon_mist * 0.38);
	col += glint_color.rgb * ribbon * 0.11;
	col += accent_color.rgb * fine_crest * 0.14;
	ALBEDO = col;
}
