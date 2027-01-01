shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

global uniform float wsf_moon_time;
uniform float waterline;
uniform int gap_count;
uniform vec2 gaps[64];
varying vec2 surface;
varying vec2 deck;
varying vec2 local;
varying vec2 strength;

void vertex() {
	// Mirror the luminous face across the tide plane along the orthographic
	// sight line. The real opaque piles, stairs and deck occlude the result.
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	vec2 along = normalize(eye.xz + vec2(0.0, 0.0001));
	vec2 across = vec2(along.y, -along.x);
	vec3 emitter = MODEL_MATRIX[3].xyz;
	float height = emitter.y + 0.64 * INSTANCE_CUSTOM.g - waterline;
	vec2 center = emitter.xz + height * eye.xz / max(0.15, eye.y);
	local = (UV - 0.5) * vec2(1.86, 3.0);
	surface = center + across * local.x + along * local.y;
	deck = vec2(dot(surface, MODEL_MATRIX[0].xz), dot(surface, MODEL_MATRIX[2].xz));
	VERTEX = vec3(surface.x, waterline + 0.002, surface.y);
	// The lagoon pulls away when the inner court opens. Lose the reflection
	// with it, before it could reach the cutaway floor.
	float outer = 1.0 - smoothstep(1.0, 1.34, length(MODEL_MATRIX[0].xz));
	strength = vec2(INSTANCE_CUSTOM.r, outer * INSTANCE_CUSTOM.g * INSTANCE_CUSTOM.g / (0.65 + 0.32 * height));
}

void fragment() {
	// A reflected tongue of colour, never the square of a puzzle shadow.
	vec2 p = floor(surface * 24.0) / 24.0;
	float swell = sin(dot(p, vec2(3.4, 8.1)) + 1.46 * wsf_moon_time);
	float curl = sin(p.y * 42.0 + p.x * 7.0 + swell * 2.2 - wsf_moon_time * 2.1);
	vec2 q = vec2(local.x + 0.11 * curl, local.y + 0.13 * swell);
	float mask = 1.0 - smoothstep(0.02, 1.0, dot(q * q, vec2(2.21, 0.61)));
	// Only a real projected bridge can fill a gap, even mid-rotation.
	for (int i = 0; i < gap_count; i++) {
		vec2 offset = abs(deck - gaps[i]);
		mask *= smoothstep(0.51, 0.67, max(offset.x, offset.y));
	}
	float dash = smoothstep(0.23, 0.87, curl) * (0.66 + 0.34 * swell);
	vec3 glow = mix(vec3(1.0, 0.156, 0.026), vec3(0.025, 0.86, 1.0), strength.x);
	float shimmer = .91+.09*sin(wsf_moon_time*6.2+p.y*8.0);
	float core = 1.0-smoothstep(.02,.35,abs(q.x));
	float chop = smoothstep(.55,.96,sin(p.y*77.0+curl+2.6*wsf_moon_time));
	float gold = core * chop * (1.0-strength.x);
	ALBEDO = glow + vec3(.21,.27,.082) * gold;
	ALPHA = mask*strength.y*shimmer*(.127+.48*dash+.27*gold);
}
