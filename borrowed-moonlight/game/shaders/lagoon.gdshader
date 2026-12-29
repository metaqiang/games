shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, blend_mix, depth_draw_never, cull_back, fog_disabled;

#include "res://shaders/moon_dapple.gdshaderinc"

uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec2 span;
uniform vec2 deck_center = vec2(0.0);
uniform vec2 deck_axis = vec2(1.0, 0.0);
uniform vec3 opening = vec3(0.0);
uniform vec4 deep : source_color;
uniform vec4 bus : source_color;
uniform vec4 relay : source_color;
uniform vec4 shallows : source_color;
uniform vec4 crest : source_color;
uniform float phase = 0.0;
uniform float quay_radius = 0.0;
uniform vec4 gates = vec4(0.0);
uniform vec3 tide_lamps[4];
uniform float homecoming = 0.0;
varying vec2 plane_pos;

void vertex() {
	plane_pos = VERTEX.xz;
}

float distance_to_rocks(vec2 p) {
	// Inverse of the deck yaw. The water and its moon reflections stay put.
	vec2 local = vec2(dot(p, vec2(deck_axis.x, -deck_axis.y)), dot(p, deck_axis.yx));
	return texture(shore, (local + deck_center) / span + vec2(0.5)).r * 1.70 - 0.08;
}

// The open water carries widely spaced impacts from the roof. Limit
// their maximum radius to the empty margin of each patch, so no tile
// boundaries show. Keep this grid anchored to the world during play.
float returning_drops(vec2 world, float t) {
	vec2 patch_uv = world * 0.45;
	vec2 patch_id = floor(patch_uv);
	vec3 seed = fract(vec3(patch_id.xyx) * vec3(.137, .145, .179));
	seed += dot(seed, seed.yzx + 19.13);
	vec3 h = fract((seed.xxy + seed.yzz) * seed.zyx);
	vec2 q = (fract(patch_uv) - .5) - (h.xy - .5) * .33;
	float cycle = fract(t * (.21 + .14 * h.x) + h.z);
	float age = min(1.0, cycle * 3.7);
	float reach = length(q);
	float line = abs(reach - .295 * age);
	float glint = 1.0 - smoothstep(.005, .023, line);
	float trail = 1.0 - smoothstep(.002, .016, abs(reach - .195 * age));
	float fade = smoothstep(0.0, .06, age) * (1.0 - smoothstep(.26, 1.0, age));
	return (glint + .42 * trail) * fade * (.4 + .6 * abs(q.y) / max(.01, reach));
}

// Project the four actual lower lamp panes onto the water, as seen
// from this orthographic camera. A dip into the casket changes the
// horizontal scale. Y stays in world units throughout that transition.
float reflected_glass(vec2 pixel, vec3 eye, float scale_xz, float ripple) {
	vec2 forward = eye.xz / max(0.1, eye.y);
	vec2 axis = normalize(eye.xz + vec2(0.0, 0.0001));
	float nearest = 10.0;
	for (int i = 0; i < 4; i++) {
		vec3 lamp = tide_lamps[i];
		vec2 offset = (pixel - lamp.xz) * scale_xz - (lamp.y + 0.39) * forward;
		float along = dot(offset, axis);
		float across = dot(offset, vec2(-axis.y, axis.x)) + 0.053 * ripple;
		nearest = min(nearest, across * across * 11.0 + along * along * 1.93);
	}
	float spread = 1.0 - smoothstep(0.03, 1.0, nearest);
	float streak = smoothstep(0.26, 0.91, ripple) * (1.0 - smoothstep(0.0, 0.53, nearest));
	return 0.081 * spread + 0.185 * streak;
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
	vec3 pool = mix(deep.rgb, shallows.rgb, 0.062 + 0.34 * skylight + 0.041 * fringe);
	pool += crest.rgb * fleck * (0.008 + 0.075 * skylight);
	pool += crest.rgb * (moon.y * 0.053 + beam * facing * moon.x * 0.038);
	pool += crest.rgb * (0.105 * source.x + 0.052 * source.y) * (0.75 + 0.25 * ripple);
	// Tiled wavelets around the foot of the wharf are world-locked.
	vec2 step_pos = floor(plane_pos * 11.0);
	float lace = cos(d * 18.0 + 0.38 * sin(step_pos.x + step_pos.y) + phase * 0.7);
	pool += crest.rgb * (0.012 * smoothstep(0.92,1.0,lace)) * fringe;
	// Foamy fan at each spillway. Follow the true outlet, including
	// asymmetric terraces. The foam never follows a player rotation.
	vec2 water_px = floor(plane_pos * 27.0) / 27.0;
	float sideward = min(abs(water_px.x), abs(water_px.y));
	float inward = quay_radius + .19 - max(abs(water_px.x), abs(water_px.y));
	float open_gate = abs(water_px.y) > abs(water_px.x) ?
			(water_px.y > 0.0 ? gates.x : gates.z) : (water_px.x > 0.0 ? gates.y : gates.w);
	float outflow = open_gate * smoothstep(-.17,.04,inward) * (1.0-smoothstep(.14,1.52,inward));
	float lane = (1.0 - smoothstep(.49, .79, sideward - max(inward, 0.) * .19));
	float push = inward + sideward * sideward * .41;
	float foam = sin(push * 19.0 - 3.8 * phase + 1.1 * sin(14.1 * sideward + phase));
	float froth = smoothstep(.46,.96,foam) * (.19 + .26 * sin(8.7 * push - phase) + .18);
	float space = smoothstep(.05, .36, d);
	pool += crest.rgb * space * outflow * lane * (.075 + .37 * froth);
	pool += crest.rgb * returning_drops(water_px,phase) * (.035 + .092 * skylight) * space;
	// The two service strips on each dyke differ in colour. Mirror
	// their world bearings along the water, broken up by small waves.
	float wall_sign = abs(water_px.y) > abs(water_px.x) ?
			sign(water_px.y) * water_px.x : -sign(water_px.x) * water_px.y;
	float along_wall = smoothstep(1.60, 2.36, sideward) * (1. - smoothstep(quay_radius, quay_radius + 1.0, sideward));
	float strip_fade = (1. - smoothstep(.05, 1.98, abs(inward))) * along_wall * space;
	float broken = smoothstep(.52, .97, ripple + .32 * sin(row * 13.42 + wall_sign * 3.7));
	pool += mix(bus.rgb, relay.rgb, step(0., wall_sign)) * strip_fade * (.015 + .056 * broken);
	// Broken horizontal amber dashes in the pool, never on a tile or
	// along the board border. The relief above casts its own occlusion.
	float reflection = reflected_glass(water_px, INV_VIEW_MATRIX[2].xyz, length(MODEL_MATRIX[0].xyz), ripple);
	pool += mix(relay.rgb, vec3(1.0, 0.87, 0.66), 0.31) * reflection * space * (0.62 + 0.69 * homecoming);
	// A gold path appears as the lamps relight, then fades with the clear screen.
	float wake = sin(3.14159265 * homecoming);
	float band = abs(length(water_px) - homecoming * (quay_radius + 2.0));
	pool += vec3(.48,.24,.067) * wake * (1.0 - smoothstep(0., .64, band)) * (.38 + .62 * fleck);
	float shadow = (1.0 - under * 0.48) * (1.0 - contact * 0.23);
	float veil = smoothstep(0.14, 0.54, uv.y) * (1.0 - smoothstep(0.77, 1.03, uv.y));
	float edges = 1.0 - smoothstep(0.32, 0.54, abs(uv.x - 0.5));
	float water_alpha = mix(0.92,0.85,channel) * (0.982 + 0.018 * veil * edges);
	// Composite contact shadow over the water and the underlying sky.
	// Separate alpha prevents the dark mask from producing a pale fringe.
	float alpha = 1.0 - (1.0 - water_alpha) * shadow;
	ALBEDO = pool * water_alpha * shadow / max(alpha, 0.0001);
	// Reflected skylight survives occlusion. Direct transmission is
	// shadowed by the live scene's directional shadow map.
	EMISSION = ALBEDO * 0.58;
	float radius = length(plane_pos - opening.xy);
	float lip = opening.z * 0.96;
	ALPHA = alpha * smoothstep(lip - 0.18, lip, radius);
}


void light() {
	// Ignore the shallow rim light; only the moon reaches down the well.
	if (LIGHT_IS_DIRECTIONAL && dot(NORMAL, LIGHT) > 0.54) {
		DIFFUSE_LIGHT += vec3(0.42) * ATTENUATION;
	}
}
