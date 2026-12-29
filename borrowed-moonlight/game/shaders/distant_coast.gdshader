shader_type canvas_item;
render_mode unshaded;

uniform vec4 horizon : source_color;
uniform vec4 beacon : source_color;

void fragment() {
	float luma = dot(COLOR.rgb, vec3(0.24, 0.64, 0.12));
	vec3 tint = mix(horizon.rgb, beacon.rgb, smoothstep(0.18, 0.84, luma));
	vec2 q = (SCREEN_UV - vec2(0.49, 0.02)) * vec2(2.2, 1.8);
	float air = 1.0 - smoothstep(0.02, 0.88, dot(q, q));
	COLOR.rgb = mix(COLOR.rgb, luma * (0.45 + tint), 0.45) + luma * air * 0.18 * beacon.rgb;
}
