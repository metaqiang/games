shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled;

uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec2 span;
uniform vec3 opening = vec3(0.0);
uniform vec2 sun_path;
uniform vec4 deep : source_color;
uniform vec4 shallows : source_color;
uniform vec4 crest : source_color;
uniform float phase = 0.0;
varying vec2 plane_pos;

void vertex() {
	plane_pos = VERTEX.xz;
}

float distance_to_rocks(vec2 p) {
	return texture(shore, p / span + vec2(0.5)).r * 1.70 - 0.08;
}

void fragment() {
	// Projected direction is continuous throughout a camera turn. The
	// footprint, including each negative space, stays fixed to the tiles.
	float d = distance_to_rocks(plane_pos);
	float under = 1.0 - smoothstep(-0.015, 0.16, distance_to_rocks(plane_pos - sun_path * 0.36));
	float contact = 1.0 - smoothstep(0.01, 0.20, d);
	vec2 uv = SCREEN_UV;
	float column = 1.0 - smoothstep(0.035, 0.42, abs(uv.x - 0.52 + 0.09 * (uv.y - 0.5)));
	float skylight = column * (1.0 - smoothstep(0.13, 0.82, uv.y));
	// Small, broken horizontal reflections share the pixel scale of the cave.
	vec2 p = floor(uv * vec2(480.0, 270.0));
	float row = fract(sin(p.y * 17.14 + 0.3) * 4375.5);
	float ripple = sin(p.x * 0.088 + row * 47.0 + phase * (0.32 + row * 0.42));
	float fleck = smoothstep(0.94, 1.0, ripple) * smoothstep(0.68, 0.985, row);
	// The water colour belongs to the cave. The board can only occlude
	// reflected light, never brighten its own outline.
	vec3 pool = mix(deep.rgb, shallows.rgb, 0.045 + 0.24 * skylight);
	pool += crest.rgb * fleck * (0.024 + 0.075 * skylight);
	float shadow = (1.0 - under * 0.48) * (1.0 - contact * 0.23);
	float veil = smoothstep(0.14, 0.54, uv.y) * (1.0 - smoothstep(0.77, 1.03, uv.y));
	float edges = 1.0 - smoothstep(0.32, 0.54, abs(uv.x - 0.5));
	float water_alpha = veil * edges * 0.72;
	// Composite contact shadow over the water and the underlying sky.
	// Separate alpha prevents the dark mask from producing a pale fringe.
	float alpha = 1.0 - (1.0 - water_alpha) * shadow;
	ALBEDO = pool * water_alpha * shadow / max(alpha, 0.0001);
	float radius = length(plane_pos - opening.xy);
	float lip = opening.z * 0.96;
	ALPHA = alpha * smoothstep(lip - 0.18, lip, radius);
}
