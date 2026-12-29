shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/moon_dapple.gdshaderinc"
#include "res://shaders/stone_contact.gdshaderinc"

uniform sampler2D slate : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec4 rock : source_color;
uniform vec3 cell;
uniform bool wet = false;
uniform bool brass = false;
uniform bool miniature = false;
varying vec3 position_on_board;

void vertex() {
	stone_xz = VERTEX.xz;
	// Keep this space stable during nested courtyard zooms.
	// Follow the turning stone through a fixed field of moonlight.
	position_on_board = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (brass) {
		// Express both scales in the local courtyard's unscaled cell space.
		mat3 basis = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
		position_on_board = basis * (cell + VERTEX);
	}
}

void fragment() {
	vec3 stone = texture(slate, UV).rgb * rock.rgb;
	// Pores are cut into the tile, so they turn with it. Fade them below
	// a pixel instead of letting the grain shimmer in the distance.
	vec2 grit_cell = floor(stone_xz * 96.0 + cell.xz * 29.0);
	vec3 bits = fract(grit_cell.xyx * vec3(0.107, 0.113, 0.137));
	bits += dot(bits, bits.yzx + 19.13);
	float grain = fract((bits.x + bits.y) * bits.z);
	float resolve = 1.0 - smoothstep(0.67, 1.5, length(fwidth(stone_xz)) * 96.0);
	stone *= 1.0 + resolve * (0.075 * (grain - 0.45) - 0.13 * step(0.974, grain));
	// The cooled stone retains its stratum and mineral texture. A film
	// of water absorbs warm light and catches the returning wave instead.
	if (wet) {
		stone *= vec3(0.82, 0.93, 0.97);
	}
	float polish = wet ? 0.45 : (brass ? 0.53 : 0.76);
	if (!miniature || brass) {
		vec3 pools = moon_dapple(position_on_board);
		vec2 source = moon_window(position_on_board);
		// Colour identifies a step. Keep the pale upper courses
		// and the gold courtyard readable even in a deep penumbra.
		float relief = (1.0 - 0.10 * clamp(cell.y, 0.0, 2.0))
			* (brass ? 0.88 : 1.0);
		vec3 shade = vec3(0.68, 0.79, 0.96);
		vec3 moon = vec3(1.21, 1.29, 1.39) * pools.z;
		// Leave headroom on pale upper terraces for the white cat.
		float altitude = 1.0 - 0.072 * clamp(cell.y, 0.0, 2.0);
		stone *= mix(vec3(1.0), mix(shade, moon, pools.x), relief) * altitude;
		// Let only a few silver facets catch the water's returning light.
		// Diffuse shading and actual object shadows still cover the slab.
		// The glassy lip follows the exposed top edge of the stone. Each
		// tier catches a different slice of moving light, never a full grid.
		float rim = 1.0 - smoothstep(0.0, 0.046, min(UV.x, UV.y));
		float cut = sin(4.8 * position_on_board.x + 3.7 * position_on_board.z + 0.38 * wsf_moon_time);
		float glint = rim * smoothstep(0.37, 0.92, cut) * pools.x * relief;
		stone += vec3(0.046, 0.066, 0.074) * glint;
		float fleck = pools.y * pools.z * relief * (wet ? 0.65 : 0.08);
		stone += vec3(0.025, 0.048, 0.059) * fleck;
		polish -= 0.19 * fleck;
		if (wet) {
			// A thin, fragmented silver reflection takes the place of fire.
			// Avoid cyan ground markers, which belong to the puzzle only.
			vec2 grain = floor(position_on_board.xz * 21.0) / 21.0;
			float tide = dot(grain, wsf_moon_ray) + .064 * sin(16.0 * grain.x + wsf_moon_time);
			float sheen = smoothstep(.93, .994, sin(12.1 * tide + wsf_moon_time * 1.12));
			stone += vec3(.045,.065,.078) * sheen * pools.x * relief;
		}
		EMISSION = vec3(0.052, 0.094, 0.146) * (source.x * 0.54 + source.y);
	}
	ALBEDO = settle_light(stone, stone_xz);
	ROUGHNESS = polish;
}
