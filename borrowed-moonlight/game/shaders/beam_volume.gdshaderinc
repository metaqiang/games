// One unit box, with a local camera ray measured in units per view metre.
// Both the skylight and the small coloured shafts use the opaque depth
// buffer from their own viewport. A pillar or the cat clips the integral,
// including when a surface intersects the middle of the volume.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 entry;
varying vec3 ray;
varying float local_speed;

void vertex() {
	entry = VERTEX;
	vec3 x = MODELVIEW_MATRIX[0].xyz;
	vec3 y = MODELVIEW_MATRIX[1].xyz;
	vec3 z = MODELVIEW_MATRIX[2].xyz;
	vec3 velocity = -vec3(x.z, y.z, z.z) / max(vec3(dot(x, x), dot(y, y), dot(z, z)), vec3(1e-12));
	local_speed = max(length(velocity), 1e-6);
	ray = velocity / local_speed;
}

float lit_path(vec2 uv, float start_z, mat4 unproject) {
	vec3 exits = (0.5 - sign(ray) * entry) / max(abs(ray), vec3(0.00001));
	float far_side = min(exits.x, min(exits.y, exits.z));
	float depth = textureLod(scene_depth, uv, 0.0).r;
	// Forward+ and Mobile unproject [0, 1]. OpenGL expects [-1, 1].
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 surface = unproject * vec4(uv * 2.0 - 1.0, depth, 1.0);
	float distance_to_face = start_z - surface.z / surface.w;
	return max(0.0, min(far_side, distance_to_face * local_speed));
}
