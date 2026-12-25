shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Inlaid porcelain and cut sea glass. Bands are separate rings on the solid.
// Keep the mark upright under the camera, while reflections follow the object.
uniform bool water = false;
uniform float quench_t : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D sigil : source_color, filter_nearest, repeat_disable;
varying vec3 solid_pos;
varying vec2 mark;
varying float band;
varying vec3 facet;

void vertex() {
	solid_pos = VERTEX;
	facet = NORMAL;
	band = UV2.x;
	float x = normalize(MODELVIEW_MATRIX[0].xyz).x;
	float z = normalize(MODELVIEW_MATRIX[2].xyz).x;
	mark = mat2(vec2(x,-z),vec2(z,x)) * VERTEX.xz;
}

float streak(float x, float width) {
	return 1.0 - smoothstep(0.0, width, abs(x));
}

void fragment() {
	vec3 base = water ? vec3(0.006,0.075,0.19) : vec3(0.20,0.011,0.043);
	vec3 middle = water ? vec3(0.004,0.46,0.49) : vec3(0.85,0.041,0.056);
	vec3 crown = water ? vec3(0.022,0.73,0.66) : vec3(0.97,0.112,0.046);
	vec3 milk = water ? vec3(0.50,1.0,0.96) : vec3(1.0,0.63,0.25);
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
		color = base * 0.73;
		metal = 0.22;
	} else if (band < 2.5) {
		color = mix(base, milk, water ? 0.36 : 0.19);
		glaze_light = milk * 0.08;
	} else if (band < 5.5) {
		// Facets around the water core refract a second, deeper band.
		if (water) {
			float ray = u + y*0.41 + reflected.x*0.15;
			float core = smoothstep(0.32,0.95,1.0-abs(ray-0.23));
			color = mix(color,crown,core * 0.30);
			color *= 0.85 + 0.16 * smoothstep(-0.025,0.025,ray-0.27);
			glaze_light += milk * (0.13 * streak(ray-0.067,0.037) + 0.19 * streak(ray-0.4,0.015));
		} else {
			// Warm reflected bounce where the glaze rolls over the shoulder.
			color = mix(color,crown,smoothstep(0.72,0.96,y)*0.59);
			glaze_light += vec3(0.085,0.008,0.003) * smoothstep(0.1,0.75,y);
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
		color = mix(middle,crown,t);
		color = mix(color,milk,0.115*t*t);
		// A restrained reflection from the softbox, clear of the inset.
		float diagonal = mark.x + 0.57 * mark.y;
		color += milk * (0.12*streak(diagonal+0.32,0.105) + 0.09*streak(diagonal+0.22,0.012));
		glaze_light = crown * (0.095 + 0.055 * smoothstep(0.26,0.36,edge));
		vec2 uv_mark = mark / vec2(water ? 0.43 : 0.47,0.52) + vec2(0.5);
		if (all(greaterThanEqual(uv_mark,vec2(0.0))) && all(lessThan(uv_mark,vec2(1.0)))) {
			vec4 pixel = texture(sigil,uv_mark);
			float inset = texture(sigil,uv_mark-vec2(0.0,0.040)).a;
			color *= 1.0-0.42*inset;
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
