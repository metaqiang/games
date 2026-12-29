shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float seconds;
varying vec2 sea;

void vertex() {
	sea = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Short, broken streaks of moonlight between the boat and the quay.
	vec2 tile = floor(sea * vec2(20.0, 8.0));
	float lane = tile.y * 23.16;
	float eddy = sin(lane + seconds * 1.4) * 0.14 + sin(lane * 0.72 + seconds) * 0.09;
	float glint = smoothstep(0.77, 0.99, sin(tile.x * 0.36 + lane + seconds * 1.09));
	float path = 1.0 - smoothstep(0.12, 1.24, abs(sea.x + sea.y * 0.22 + eddy));
	float pier = smoothstep(2.55, 3.85, sea.x + eddy);
	float depth_fade = smoothstep(-23.0, -17.0, sea.y) * (1.0 - smoothstep(-9.0, -7.0, sea.y));
	float glimmer = glint * path * (1.0 - pier);
	ALBEDO = mix(vec3(0.002, 0.011, 0.04), vec3(0.57, 0.86, 0.83), glimmer);
	ALPHA = depth_fade * (0.33 * pier + 0.16 * glimmer);
}
