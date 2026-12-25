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
	vec2 drift = path + vec2(0.061, -0.037) * t;
	float swell = sin(dot(path, vec2(1.47, 0.86)) + 0.49 * t);
	vec2 q = drift + vec2(0.16, -0.09) * swell;
	float gap = moon_canopy(q * vec2(0.42, 0.54) + vec2(7.1, 3.7));
	// A second, closer screen of broken leaves moves at a different speed.
	vec2 leaf = vec2(q.x - q.y, q.y + q.x) * 0.83 + vec2(0.0, 0.10 * t);
	float break_up = moon_canopy(leaf + vec2(2.9, 8.1));
	float canopy_gap = smoothstep(0.23, 0.72, 0.80 * gap + 0.20 * break_up);
	float wave = sin(dot(path, vec2(2.2, -5.5)) + 1.61 * swell - 0.76 * t);
	float lace = (1.0 - smoothstep(0.04, 0.32, abs(wave + break_up - 0.5)))
		* smoothstep(0.43, 0.82, break_up) * canopy_gap;
	float breath = 0.985 + 0.098 * sin(t * 0.82) + 0.047 * sin(t * 0.337 + 1.3);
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
	float broad = 1.0 - smoothstep(0.12, 1.54 * taper, abs(side + 0.18));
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
