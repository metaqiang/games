shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

global uniform vec2 wsf_moon_ray;
global uniform vec4 wsf_moon_field;
global uniform float wsf_moon_time;

// A single sloping sheet of mist just inside the upstream gate. It is
// depth-tested against actual masonry, so it never paints over the puzzle.
void vertex() {
	vec2 across = vec2(-wsf_moon_ray.y, wsf_moon_ray.x);
	float extent = 1.0 / max(max(abs(wsf_moon_ray.x) / wsf_moon_field.x,
		abs(wsf_moon_ray.y) / wsf_moon_field.y), 0.001);
	float drop = UV.y * 4.65;
	vec2 place = wsf_moon_ray * (drop - extent - 2.78)
		+ across * ((UV.x - 0.5) * (4.38 + UV.y * 0.48));
	VERTEX = vec3(place.x, 4.88 - drop, place.y);
}

void fragment() {
	float across = UV.x;
	float along = UV.y;
	float core = 1.0 - smoothstep(0.036, 0.237, abs(across - 0.442));
	float outer = 1.0 - smoothstep(0.009, 0.074, abs(across - 0.764));
	float inner = 1.0 - smoothstep(0.008, 0.044, abs(across - 0.182));
	float penumbra = 1.0 - smoothstep(0.25, 0.50, abs(across - 0.5));
	float aperture = core + 0.60 * outer + 0.36 * inner + 0.21 * penumbra;
	float falloff = smoothstep(0.0, 0.33, along) * (1.0 - smoothstep(0.42, 1.0, along));
	float swell = 0.92 + 0.08 * sin(wsf_moon_time * 0.72 + across * 3.0);
	float reveal = 1.0 + 0.43 * sin(3.141593 * wsf_moon_field.z) * wsf_moon_field.w;
	ALBEDO = vec3(0.42, 0.76, 1.0);
	ALPHA = aperture * falloff * swell * reveal * 0.173;
}
