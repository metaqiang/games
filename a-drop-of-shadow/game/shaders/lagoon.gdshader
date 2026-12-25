shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled;

#include "res://shaders/moon_dapple.gdshaderinc"

uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec2 span;
uniform vec2 deck_center = vec2(0.0);
uniform vec2 deck_axis = vec2(1.0, 0.0);
uniform vec3 opening = vec3(0.0);
uniform vec4 deep : source_color;
uniform vec4 shallows : source_color;
uniform vec4 crest : source_color;
uniform float phase = 0.0;
varying vec2 plane_pos;

void vertex() {
	plane_pos = VERTEX.xz;
}

float distance_to_rocks(vec2 p) {
	// Inverse of the deck yaw. The water and its moon reflections stay put.
	vec2 local = vec2(dot(p, vec2(deck_axis.x, -deck_axis.y)), dot(p, deck_axis.yx));
	return texture(shore, (local + deck_center) / span + vec2(0.5)).r * 1.70 - 0.08;
}

void fragment() {
	// Projected direction is continuous throughout a camera turn. The
	// footprint, including each negative space, stays fixed to the tiles.
	float d = distance_to_rocks(plane_pos);
	float under = 1.0 - smoothstep(-0.015, 0.16, distance_to_rocks(plane_pos - wsf_moon_ray * 0.36));
	float contact = 1.0 - smoothstep(0.01, 0.20, d);
	vec2 uv = SCREEN_UV;
	// Hits from the same gaps in the canopy as the quay. The reflection
	// follows the light source and breaks into small facets in the pool.
	vec3 moon = moon_dapple(vec3(plane_pos.x, -0.39, plane_pos.y));
	vec2 across = vec2(-wsf_moon_ray.y, wsf_moon_ray.x);
	float crosslight = dot(plane_pos, across) + 0.55 * sin(plane_pos.y * 0.67 + phase * 0.23);
	float beam = 1.0 - smoothstep(0.3, 3.6, abs(crosslight));
	float facing = 1.0 - smoothstep(-3.0, 2.0, dot(plane_pos, wsf_moon_ray));
	vec2 source = moon_window(vec3(plane_pos.x, -0.39, plane_pos.y));
	float skylight = moon.z * (moon.x * 0.49 + beam * facing * 0.51);
	// Small, broken horizontal reflections share the pixel scale of the cave.
	vec2 p = floor(uv * vec2(480.0, 270.0));
	float row = fract(sin(p.y * 17.14 + 0.3) * 4375.5);
	float ripple = sin(p.x * 0.088 + row * 47.0 + phase * (0.32 + row * 0.42));
	float fleck = smoothstep(0.94, 1.0, ripple) * smoothstep(0.68, 0.985, row);
	// The water colour belongs to the cave. The board can only occlude
	// reflected light, never brighten its own outline.
	vec2 edge = abs(plane_pos) - span * 0.5 + 2.0;
	float channel = 1.0 - smoothstep(1.5, 5.5, max(edge.x,edge.y));
	float fringe = 1.0 - smoothstep(0.21,0.8,d);
	vec3 pool = mix(deep.rgb, shallows.rgb, 0.07 + 0.52 * skylight + 0.075 * fringe);
	pool += crest.rgb * fleck * (0.025 + 0.18 * skylight);
	pool += crest.rgb * (moon.y * 0.053 + beam * facing * moon.x * 0.038);
	pool += crest.rgb * (0.085 * source.x + 0.063 * source.y) * (0.75 + 0.25 * ripple);
	// Tiled wavelets around the foot of the wharf are world-locked.
	vec2 step_pos = floor(plane_pos * 11.0);
	float lace = cos(d * 18.0 + 0.38 * sin(step_pos.x + step_pos.y) + phase * 0.7);
	pool += crest.rgb * (0.012 * smoothstep(0.92,1.0,lace)) * fringe;
	float shadow = (1.0 - under * 0.48) * (1.0 - contact * 0.23);
	float veil = smoothstep(0.14, 0.54, uv.y) * (1.0 - smoothstep(0.77, 1.03, uv.y));
	float edges = 1.0 - smoothstep(0.32, 0.54, abs(uv.x - 0.5));
	float water_alpha = mix(0.80,0.70,channel) * (0.982 + 0.018 * veil * edges);
	// Composite contact shadow over the water and the underlying sky.
	// Separate alpha prevents the dark mask from producing a pale fringe.
	float alpha = 1.0 - (1.0 - water_alpha) * shadow;
	ALBEDO = pool * water_alpha * shadow / max(alpha, 0.0001);
	float radius = length(plane_pos - opening.xy);
	float lip = opening.z * 0.96;
	ALPHA = alpha * smoothstep(lip - 0.18, lip, radius);
}
