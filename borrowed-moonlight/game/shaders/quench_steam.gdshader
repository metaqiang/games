shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

varying float progress;

void vertex() {
	progress = INSTANCE_CUSTOM.x;
	// Face the camera even inside a scaled, rotating courtyard.
	float scale = length(MODELVIEW_MATRIX[0].xyz);
	MODELVIEW_MATRIX[0].xyz = vec3(scale, 0.0, 0.0);
	MODELVIEW_MATRIX[1].xyz = vec3(0.0, scale, 0.0);
	MODELVIEW_MATRIX[2].xyz = vec3(0.0, 0.0, scale);
}

void fragment() {
	float t = progress;
	vec2 p = UV * 2.0 - 1.0;
	p.x += 0.15 * sin(p.y*6.0 + t*5.0);
	float fog = 1.0 - smoothstep(0.06, 0.95, length(p));
	float curl = 1.0 - smoothstep(0.12, 0.53, length(p - vec2(0.28, -0.32)));
	ALBEDO = mix(vec3(1.0, 0.87, 0.71), vec3(0.81, 0.97, 1.0), smoothstep(0.0, 0.42, t));
	ALPHA = (0.81*fog + 0.18*curl) * smoothstep(0.0, 0.17, t) * (1.0 - smoothstep(0.38, 1.0, t));
}
