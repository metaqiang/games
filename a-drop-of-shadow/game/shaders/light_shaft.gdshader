shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled;

// A unit box encloses a diffuse shaft. Local Y runs from source to receiver.
// Integrate along the orthographic camera ray so an end-on view stays soft.
uniform vec4 tint : source_color = vec4(0.38, 0.92, 0.89, 0.26);
varying vec3 entry;
varying vec3 ray;

void vertex() {
	entry = VERTEX;
	vec3 x = MODELVIEW_MATRIX[0].xyz;
	vec3 y = MODELVIEW_MATRIX[1].xyz;
	vec3 z = MODELVIEW_MATRIX[2].xyz;
	ray = normalize(-vec3(x.z, y.z, z.z) / vec3(dot(x, x), dot(y, y), dot(z, z)));
}

void fragment() {
	vec3 exits = (0.5 - sign(ray) * entry) / max(abs(ray), vec3(0.0001));
	float span = clamp(min(exits.x, min(exits.y, exits.z)), 0.0, 1.74);
	float scatter = 0.0;
	for (int i = 0; i < 5; i++) {
		vec3 p = entry + ray * span * ((float(i) + 0.5) * 0.2);
		float axial = smoothstep(-0.5, -0.24, p.y) * (1.0 - smoothstep(0.22, 0.5, p.y));
		float radius = length(p.xz) * (1.12 - p.y * 0.24);
		scatter += axial * (1.0 - smoothstep(0.03, 0.5, radius));
	}
	float density = clamp(scatter * span * 0.34, 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.11 * density);
	ALPHA = tint.a * density;
}
