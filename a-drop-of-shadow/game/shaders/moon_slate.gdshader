shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/moon_dapple.gdshaderinc"

uniform sampler2D slate : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec4 rock : source_color;
uniform vec3 cell;
uniform bool wet = false;
uniform bool brass = false;
uniform bool miniature = false;
varying vec3 position_on_board;

void vertex() {
	// Keep this space stable during nested courtyard zooms.
	// Follow the turning stone through a fixed field of moonlight.
	position_on_board = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 stone = texture(slate, UV).rgb * rock.rgb;
	// The cooled stone retains its stratum and mineral texture. A film
	// of water absorbs warm light and catches the returning wave instead.
	if (wet) {
		stone *= vec3(0.82, 0.93, 0.97);
	}
	float polish = wet ? 0.45 : (brass ? 0.53 : 0.76);
	if (!miniature) {
		vec3 pools = moon_dapple(position_on_board);
		vec2 source = moon_window(position_on_board);
		// Colour identifies a step. Keep the pale upper courses
		// and the gold courtyard readable even in a deep penumbra.
		float relief = (1.0 - 0.10 * clamp(cell.y, 0.0, 2.0))
			* (brass ? 0.53 : 1.0);
		vec3 shade = vec3(0.57, 0.67, 0.85);
		vec3 moon = vec3(1.11, 1.24, 1.38) * pools.z;
		// Leave headroom on pale upper terraces for the white cat.
		float altitude = 1.0 - 0.072 * clamp(cell.y, 0.0, 2.0);
		stone *= mix(vec3(1.0), mix(shade, moon, pools.x), relief) * altitude;
		// Let only a few silver facets catch the water's returning light.
		// Diffuse shading and actual object shadows still cover the slab.
		float fleck = pools.y * pools.z * relief * (wet ? 0.65 : 0.08);
		stone += vec3(0.025, 0.048, 0.059) * fleck;
		polish -= 0.19 * fleck;
		EMISSION = vec3(0.052, 0.108, 0.158) * (source.x * 0.54 + source.y);
	}
	ALBEDO = stone;
	ROUGHNESS = polish;
}
