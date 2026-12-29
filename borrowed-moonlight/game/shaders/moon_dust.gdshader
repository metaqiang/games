shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

#include "res://shaders/moon_dapple.gdshaderinc"

uniform vec4 dust_color : source_color;
uniform vec4 rain_color : source_color;
uniform float storm = 1.0;
uniform float fall = 1.0;
uniform float room_scale = 1.0;
varying float intensity;
varying float cool;

void vertex() {
	// Custom data stores independent phases, speed and a rare silver glint.
	float angle = INSTANCE_CUSTOM.r * 6.283185;
	float time = wsf_moon_time * (0.52 + INSTANCE_CUSTOM.g * 0.43);
	float age = fract(time * 0.124 + INSTANCE_CUSTOM.b);
	vec3 center = MODEL_MATRIX[3].xyz * room_scale;
	center.y += fall * (age - 0.5) * room_scale * 1.24;
	center.xz += room_scale * vec2(0.17 * sin(angle + time), 0.11 * cos(angle + 0.68 * time));
	cool = INSTANCE_CUSTOM.a;
	if (cool > .99) {
		// Rain belongs to the outer streets. Neither the miniature nor
		// the inner board has an independent layer of falling water.
		float life = fract(wsf_moon_time * (1.02 + .54 * INSTANCE_CUSTOM.g) + INSTANCE_CUSTOM.b);
		center.y = mix(5.8, -.40, life);
		center.x -= life * .68;
		intensity = storm * step(.99, room_scale) * smoothstep(0., .13, life) * (.46 + .54 * INSTANCE_CUSTOM.r);
		vec2 streak = vec2(VERTEX.x * .15 + VERTEX.y * .24, VERTEX.y * 1.64);
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(center, 1.) + vec4(streak, 0., 0.));
	} else {
		float sun = moon_dapple(center).x;
		float pulse = 0.58 + 0.42 * sin(time * 2.17 + angle);
		float fade = smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(0.68, 1.0, age));
		intensity = fade * (0.38 + sun * 0.54) * (0.55 + pulse * 0.45);
		// Face the camera in view space. The normal depth test hides motes
		// behind real walls, instead of laying a sparkle on top of every tile.
		vec2 span = VERTEX.xy * room_scale * (0.8 + 0.31 * pulse + 0.18 * cool);
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(center, 1.0) + vec4(span, 0.0, 0.0));
	}
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.12, 0.22, max(p.x, p.y));
	float air = 1.0 - smoothstep(0.0, 1.0, length(p));
	ALBEDO = mix(dust_color.rgb, vec3(0.56, 0.87, 1.0), smoothstep(0.62, 1.0, cool));
	ALPHA = (0.76 * core + 0.21 * air * air) * intensity;
	if (cool > .99) {
		ALBEDO = rain_color.rgb;
		ALPHA = .16 * intensity * (1. - smoothstep(.34, 1., p.x)) * UV.y;
	}
}
