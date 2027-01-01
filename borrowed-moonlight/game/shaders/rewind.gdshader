shader_type canvas_item;
render_mode unshaded;

// Runs only on the 3D viewport. Keep the pixel lettering, map and menus still.
uniform vec2 focus_uv = vec2(0.5);
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform bool rewind = true;
uniform bool edge_focus = false;

// The focal strip covers the play area. Feather only the far quay and
// near parapet, in the same draw that resizes the board for the display.
void fragment() {
	vec2 point = UV;
	float crest = 0.0;
	if (!rewind && strength > 0.0) {
		// R starts a fresh tide at the crystal.
		vec2 aspect = vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0);
		vec2 offset = (UV - focus_uv) * aspect;
		float d = length(offset);
		float radius = 0.87 * phase * (0.45 + 0.55 * phase);
		float distance_to_ring = d - radius;
		float wake = 1.0 - smoothstep(0.0, 0.105, abs(distance_to_ring));
		float line = 1.0 - smoothstep(0.0, 0.014, abs(distance_to_ring));
		float echo = 1.0 - smoothstep(0.0, 0.008, abs(distance_to_ring + 0.044));
		float pulse = strength * smoothstep(0.0, 0.11, phase) * smoothstep(0.0, 0.06, radius);
		vec2 normal_uv = offset / max(0.001, d);
		float bend = -2.0 * sin(34.0 * distance_to_ring) * wake * pulse;
		point = clamp(UV + round(normal_uv * bend) * TEXTURE_PIXEL_SIZE,
				TEXTURE_PIXEL_SIZE * 0.5, 1.0 - TEXTURE_PIXEL_SIZE * 0.5);
		crest = pulse * (0.20 * line + 0.08 * echo + 0.08 * wake);
	}
	vec4 scene = texture(TEXTURE, point);
	if (edge_focus) {
		vec2 dist = abs(point-vec2(0.5));
		float blur = smoothstep(.363,.516,dist.y + .147*dist.x*dist.x);
		float shade = smoothstep(.29,.66,length(dist*vec2(.96,1.0)));
		if (blur > .005) {
			vec2 delta = vec2(TEXTURE_PIXEL_SIZE.x/TEXTURE_PIXEL_SIZE.y,1.0) * (.00216 * blur);
			vec2 other = vec2(delta.x,-delta.y);
			vec4 corners = texture(TEXTURE,point+delta) + texture(TEXTURE,point-delta)
				+ texture(TEXTURE,point+other) + texture(TEXTURE,point-other);
			scene = mix(scene,corners*.25,blur*.71);
		}
		scene.rgb *= vec3(1.0) - vec3(.206,.153,.093)*shade;
	}
	if (rewind) {
		float grey = dot(scene.rgb, vec3(0.2126, 0.7152, 0.0722));
		COLOR = vec4(mix(scene.rgb, vec3(grey), strength), scene.a);
	} else {
		COLOR = vec4(mix(scene.rgb, vec3(.35,1.0,.88), crest), scene.a);
	}
}
