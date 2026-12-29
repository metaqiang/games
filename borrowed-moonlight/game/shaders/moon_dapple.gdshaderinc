// The pool, quay and paving share one canopy, measured in puzzle cells.
// The projected openings slip across stepped surfaces with the moon, never
// with the camera. The clock is held still when ambient motion is disabled.
global uniform vec2 wsf_moon_ray;
global uniform float wsf_moon_time;
// half-extents in cells, arrival of the new moonlight, motion enabled
global uniform vec4 wsf_moon_field;

// Four corners at once. No screen texture, extra render target or per-tile
// time updates. Smooth the lattice before cutting silhouettes out of it.
float moon_canopy(vec2 p) {
	vec2 canopy_grid = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract((canopy_grid.x + vec4(0.0, 1.0, 0.0, 1.0)) * 0.1031
		+ (canopy_grid.y + vec4(0.0, 0.0, 1.0, 1.0)) * 0.1277);
	h = h * (h + 33.33);
	h = fract(h * (h + h));
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// x = open sky, y = thin broken reflections, z = slow, uneven breath.
vec3 moon_dapple(vec3 p) {
	float t = wsf_moon_time;
	vec2 surface = p.xz;
	vec2 ray = wsf_moon_ray;
	vec2 path = surface - ray * (1.86 - p.y * 0.57);
	// Broad, squared-off penumbrae from the overhead service decks.
	// Project the opening onto each terrace at its real elevation.
	vec2 cross_ray = vec2(-ray.y, ray.x);
	vec2 q = vec2(dot(path, cross_ray), dot(path, ray));
	float swell = sin(dot(q, vec2(1.47, 0.86)) + 0.49 * t);
	float cloud = moon_canopy(q * vec2(0.30, 0.37) + vec2(0.039, -0.026) * t);
	float break_up = moon_canopy(q * vec2(0.79, 0.66) + vec2(2.9, 8.1 + 0.084 * t));
	float lintel = q.x - 0.28 * q.y + 0.032 * swell;
	float step_cut = 0.94 * smoothstep(-2.02, -1.86, q.y);
	float well = smoothstep(-2.72, -2.12, lintel)
		* (1.0 - smoothstep(1.58 + step_cut, 1.87 + step_cut, lintel));
	float reveal = smoothstep(-4.62, -4.44, lintel) * (1.0 - smoothstep(-4.18,-3.88,lintel));
	float canopy_gap = 0.10 + (0.76 * well + 0.38 * reveal) * (0.72 + 0.28 * cloud)
		+ 0.11 * break_up;
	float wave = sin(dot(path, vec2(2.2, -5.5)) + 1.61 * swell - 0.76 * t);
	float lace = (1.0 - smoothstep(0.04, 0.32, abs(wave + break_up - 0.5)))
		* smoothstep(0.43, 0.82, break_up) * canopy_gap;
	float breath = 0.985 + 0.053 * sin(t * 0.48) + 0.024 * sin(t * 0.337 + 1.3);
	return vec3(canopy_gap, lace, breath);
}

// The upstream opening is broad and bright. Light narrows and softens as
// it enters the courtyard. Both the tide and its shadow follow the same
// physical bearing, unaffected by camera yaw, zoom or the HUD.
vec2 moon_window(vec3 point) {
	vec2 dir = wsf_moon_ray;
	vec2 axis = vec2(-dir.y, dir.x);
	float half_span = max(1.0, dot(abs(dir), wsf_moon_field.xy));
	float run = dot(point.xz, dir) / half_span;
	float side = dot(point.xz, axis);
	float taper = clamp(1.0 - 0.24 * run, 0.68, 1.32);
	float broad = 1.0 - smoothstep(0.58, 1.50 * taper, abs(side + 0.21));
	float narrow = 1.0 - smoothstep(0.04, 0.34 * taper, abs(side - 1.22 * taper));
	float upstream = smoothstep(-1.96, -1.10, run) * (1.0 - smoothstep(-1.0, 0.44, run));
	float path_light = upstream * (broad + 0.48 * narrow);
	// One soft front travels downstream on a quarter-turn, then disappears.
	float arrival = wsf_moon_field.z;
	float front = abs(run - mix(-1.35, 1.35, arrival));
	float spill = (1.0 - smoothstep(0.02, 0.39, front))
		* sin(3.14159265 * arrival) * wsf_moon_field.w;
	return vec2(path_light, spill);
}
