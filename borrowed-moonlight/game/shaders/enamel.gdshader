shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Inlaid porcelain and cut sea glass. Bands are separate rings on the solid.
// Keep the mark upright under the camera, while reflections follow the object.
global uniform float wsf_moon_time;
uniform bool water = false;
uniform float quench_t : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D sigil : source_color, filter_nearest, repeat_disable;
varying vec3 solid_pos;
varying vec2 mark;
varying float band;
varying vec3 facet;
varying float polish;

void vertex() {
	solid_pos = VERTEX;
	facet = NORMAL;
	band = UV2.x;
	polish = UV2.y;
	float x = normalize(MODELVIEW_MATRIX[0].xyz).x;
	float z = normalize(MODELVIEW_MATRIX[2].xyz).x;
	mark = mat2(vec2(x,-z),vec2(z,x)) * VERTEX.xz;
}

float streak(float x, float width) {
	return 1.0 - smoothstep(0.0, width, abs(x));
}

// Emissive cells are quantised in the local coordinates of the firebox.
// Only the brightness changes, keeping each ember attached through a push.
vec3 coals(vec2 p, float detail) {
	vec2 cell = floor(p * vec2(13.0, 12.0));
	vec2 q = (cell + vec2(0.5)) / vec2(13.0, 12.0);
	float column = fract((cell.x + 11.0) * 0.7489);
	float ridge = 0.38 + 0.29 * column - 0.54 * abs(q.x);
	float hot = 1.0 - smoothstep(ridge, ridge + 0.075, q.y);
	float core = 1.0 - smoothstep(0.04, 0.29, abs(q.x) + abs(q.y - 0.34) * 0.59);
	float coal = fract(dot(cell, vec2(0.618, 0.363)));
	float spark = step(0.88, coal) * step(q.y, 0.70);
	float pulse = 0.89 + 0.11 * sin(2.48 * wsf_moon_time + column * 6.28);
	float energy = hot * (0.37 + 0.51 * core) + 0.26 * spark;
	vec3 glow = mix(vec3(1.0,0.085,0.006), vec3(1.0,0.46,0.043), core);
	return glow * (0.04 + 0.52 * energy) * pulse * detail;
}

void fragment() {
	vec3 base = water ? vec3(0.003,0.042,0.135) : vec3(0.127,0.005,0.027);
	vec3 middle = water ? vec3(0.004,0.33,0.44) : vec3(0.73,0.022,0.047);
	vec3 crown = water ? vec3(0.012,0.73,0.72) : vec3(1.0,0.094,0.036);
	vec3 milk = water ? vec3(0.50,1.0,0.96) : vec3(1.0,0.63,0.25);
	// Disable fine cuts at a distance. Derivatives are taken outside
	// divergent flow so the nested board and its zoom share one finish.
	vec3 footprint = fwidth(solid_pos);
	float pixel_size = max(max(footprint.x, footprint.z), footprint.y);
	float detail = 1.0 - smoothstep(0.040, 0.090, pixel_size);
	float y = solid_pos.y;
	vec3 color = mix(base,middle,smoothstep(0.04,0.80,y));
	float rough = water ? 0.255 : 0.34;
	float spec = 0.36;
	float metal = 0.04;
	vec3 glaze_light = vec3(0.0);
	float facing = clamp(dot(NORMAL,VIEW),0.0,1.0);
	float fresnel = pow(1.0 - facing, 3.0);
	float edge = max(abs(solid_pos.x),abs(solid_pos.z));
	float u = abs(facet.x) > abs(facet.z) ? solid_pos.z : solid_pos.x;
	vec3 reflected = reflect(-VIEW, NORMAL);
	float glint = streak(reflected.x + 0.32 * reflected.y - 0.43, 0.24);
	if (band < 1.5) {
		color = base * 0.62 + vec3(0.008,0.012,0.024);
		metal = 0.55;
		rough = 0.25;
	} else if (band < 2.5) {
		color = mix(base, milk, water ? 0.36 : 0.17);
		metal = 0.44;
		rough = 0.21;
		float inlay = 1.0 - smoothstep(0.18, 0.25, abs(u));
		glaze_light = milk * (0.07 + inlay * (0.13 + 0.14 * glint));
	} else if (band < 5.5) {
		if (water) {
			// The two inner cuts are offset by view direction, with no
			// transparent pass, scene-colour read or second mesh.
			float depth = 0.16 + 0.74 * polish;
			float ray = u + y * 0.40 + reflected.x * 0.095;
			float seam = ray - 0.19 - 0.109 * depth;
			float inner = abs(u + reflected.x * 0.054) + abs(y - 0.48) * 0.53;
			float opal = 1.0 - smoothstep(0.14,0.37,inner);
			float cut = 0.68 + 0.40 * depth + 0.12 * smoothstep(-0.018,0.018,seam);
			color *= cut;
			color = mix(color,crown,(0.11 + opal * 0.29) * detail);
			float split = streak(seam + 0.22,0.044) + 0.83 * streak(seam - 0.13,0.023);
			float caustic = 0.72 + 0.19 * sin(1.34 * wsf_moon_time + 7.1 * seam);
			glaze_light += milk * split * (0.082 + 0.15 * polish) * detail * caustic;
			glaze_light += vec3(0.0,0.22,0.28) * opal * (0.38 + depth);
		} else {
			// A bed of luminous coals behind smoked red ceramic. Solid
			// corners and copper lips hold the shape in a bank of flames.
			float window = (1.0 - smoothstep(0.29,0.397,abs(u))) *
				smoothstep(0.14,0.23,y) * (1.0 - smoothstep(0.63,0.76,y));
			float rail = streak(abs(u) - 0.345,0.026) * window * detail;
			color = mix(color,crown,smoothstep(0.71,0.96,y)*0.67);
			color *= 1.0 - 0.34 * window;
			glaze_light += coals(vec2(u,y),detail) * window;
			glaze_light += vec3(0.11,0.009,0.003) * smoothstep(0.1,0.7,y);
			glaze_light += milk * (0.22 * rail);
		}
		color = mix(color,milk,0.26*fresnel);
		float gleam = 0.12 * glint + 0.14 * streak(abs(u)-0.361,0.025) * smoothstep(0.34,0.85,y);
		if (band > 3.5) {
			color = mix(color, milk, (water ? 0.34 : 0.12) + 0.16*facet.y);
			gleam += 0.18 * glint;
		}
		glaze_light += milk * gleam;
	} else if (band < 6.5) {
		color = mix(milk, crown, 0.20);
		metal = 0.23;
		glaze_light = milk * 0.17;
	} else if (band < 7.5) {
		color = middle * 0.78;
	} else if (facet.y > 0.9) {
		float t = clamp(0.48 - 1.05*mark.y + 0.51*mark.x, 0.0, 1.0);
		// Keep a saturated field behind the seal, with a cut rim on the
		// top surface rather than an unattached billboard above it.
		float seat = 1.0 - smoothstep(0.14,0.35,length(mark));
		color = mix(middle,crown,t) * (1.0 - 0.31 * seat);
		color = mix(color,milk,0.115*t*t);
		// A restrained reflection from the softbox, clear of the inset.
		float diagonal = mark.x + 0.57 * mark.y;
		color += milk * (0.12*streak(diagonal+0.32,0.105) + 0.09*streak(diagonal+0.22,0.012));
		glaze_light = crown * (0.062 + 0.078 * smoothstep(0.26,0.36,edge));
		vec2 corner = abs(solid_pos.xz);
		float notch = streak(min(corner.x,corner.y)-0.206,0.025) * smoothstep(0.285,0.319,edge);
		glaze_light += milk * notch * 0.52 * detail;
		metal = 0.083;
		vec2 uv_mark = mark / vec2(water ? 0.43 : 0.47,0.52) + vec2(0.5);
		if (all(greaterThanEqual(uv_mark,vec2(0.0))) && all(lessThan(uv_mark,vec2(1.0)))) {
			vec4 pixel = texture(sigil,uv_mark);
			float inset = texture(sigil,uv_mark-vec2(0.0,0.055)).a;
			color *= 1.0-0.54*inset;
			color = mix(color,pixel.rgb,pixel.a);
			glaze_light = mix(glaze_light,pixel.rgb*0.41,pixel.a);
			rough = mix(rough,0.44,pixel.a);
			spec *= 1.0 - 0.8*pixel.a;
		}
	} else {
		color = base;
	}
	float wet = smoothstep(0.0,0.35,quench_t);
	ALBEDO = mix(color,vec3(0.03,0.69,0.67),wet);
	EMISSION = mix(glaze_light,vec3(0.03,0.40,0.38),wet);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
}
