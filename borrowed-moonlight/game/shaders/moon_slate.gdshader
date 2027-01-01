shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/moon_palette.gdshaderinc"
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
	EMISSION = vec3(0.0);
	vec3 stone = moon_linear(texture(slate, UV).rgb, OUTPUT_IS_SRGB) * moon_linear(rock.rgb, OUTPUT_IS_SRGB);
	// Stable mineral variation, kept below one step's value contrast.
	float seed = fract(dot(cell.xz,vec2(0.397,0.731)) + 0.43);
	float lower = 1.0 - smoothstep(0.0,1.85,cell.y);
	stone *= mix(vec3(.93,1.02,1.055),vec3(1.08,.984,.932),seed);
	stone *= mix(vec3(1.0), vec3(.54,.69,.78), lower);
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
	// Keep pools attached to the rock; only the sky reflected in them
	// moves when the player turns the island.
	vec2 local_uv = (floor(stone_xz*48.0)+.5)/48.0;
	vec2 rock_uv = local_uv+cell.xz;
	float water = moon_canopy(rock_uv*vec2(2.8,4.1)+vec2(seed*6.7,2.3));
	water += .29*moon_canopy(rock_uv*vec2(6.7,13.8));
	float puddle = smoothstep(.71,.88,water+.09*lower + (wet ? .35 : .0));
	float damp = clamp(.12+.19*lower+.66*puddle+(wet ? .16 : .0),0.,1.);
	float polish = mix(.77,.25,damp);
	stone *= mix(vec3(1.0),vec3(.72,.84,.91),damp);
	vec3 sheen = vec3(0.0);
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
		float glint = rim * smoothstep(0.31, 0.83, cut) * pools.x * relief;
		stone += vec3(0.075, 0.102, 0.114) * glint;
		// A handful of bright, broken facets catch the sky at the edge.
		vec2 cut_px = floor(UV * 32.0);
		float step_edge = min(min(cut_px.x, cut_px.y), min(31.0-cut_px.x, 31.0-cut_px.y));
		float slice = sin(dot(cut_px, vec2(0.46, 0.31)) + cell.x * 3.0 + cell.z);
		float sparkle = step(0.81, slice) * (1.0 - step(0.5, abs(step_edge - 2.0)));
		stone += vec3(0.064,0.094,0.108) * sparkle * pools.x * relief;
		float fleck = pools.y * pools.z * relief * (wet ? 0.65 : 0.08);
		stone += vec3(0.025, 0.048, 0.059) * fleck;
		polish -= 0.19 * fleck;
		vec2 sky = (floor(position_on_board.xz * 36.0)+.5)/36.0;
		float drift = dot(sky,wsf_moon_ray)*12.1 + 0.69*sin(sky.x*5.3+wsf_moon_time*.8);
		float reflection = sin(drift+wsf_moon_time*.83);
		float flash = smoothstep(.77,.99,reflection+0.128*sin(sky.y*37.+1.8*wsf_moon_time));
		float foil = 1.0 - smoothstep(.004,.032,abs(water+.09*lower-.80));
		float bevel = smoothstep(.416,.455,max(abs(stone_xz.x),abs(stone_xz.y)));
		float broken = smoothstep(.14,.87,cut+.33*grain);
		sheen = vec3(.046,.096,.139)*(.59*puddle*flash + .32*foil*broken) * (.21+.79*pools.x);
		sheen += vec3(.103,.173,.202)*bevel*broken*(1.-.59*lower);
		polish = max(.19,polish-.11*bevel);
		EMISSION = vec3(0.052, 0.094, 0.146) * (source.x * 0.54 + source.y);
	}
	// Cool, desaturated limestone. Reserve the brightest notes for
	// the traveller's hood and the moving edge of a lit prism.
	stone = mix(stone, vec3(dot(stone, vec3(0.25, 0.64, 0.11))), brass ? 0.045 : 0.22);
	ALBEDO = settle_light(stone * (brass ? 0.87 : 0.70), stone_xz);
	vec3 reflected = reflected_light(stone_xz) + edge_glow(stone_xz,damp,position_on_board.xz) + sheen;
	EMISSION += reflected;
	if (OUTPUT_IS_SRGB) {
		EMISSION += moon_display(ALBEDO + reflected) - moon_display(ALBEDO) - reflected;
		ALBEDO = moon_display(ALBEDO) * vec3(0.825, 0.78, 0.738);
	}
	ROUGHNESS = polish;
	SPECULAR = .36;
}
