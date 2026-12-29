shader_type canvas_item;
render_mode unshaded;

// Runs only on the 3D viewport. Keep the pixel lettering, map and menus still.
uniform vec2 focus_uv = vec2(0.5);
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform bool rewind = true;

void fragment() {
	if (rewind) {
		// Sample the original pixel throughout undo, including consecutive steps.
		vec4 scene = texture(TEXTURE, UV);
		float grey = dot(scene.rgb, vec3(0.2126, 0.7152, 0.0722));
		COLOR = vec4(mix(scene.rgb, vec3(grey), strength), scene.a);
	} else {
		// R starts a fresh tide at the crystal.
		vec2 aspect = vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0);
		vec2 offset = (UV - focus_uv) * aspect;
		float d = length(offset);
		float radius = 0.87 * phase * (0.45 + 0.55 * phase);
		float delta = d - radius;
		float wake = 1.0 - smoothstep(0.0, 0.105, abs(delta));
		float line = 1.0 - smoothstep(0.0, 0.008, abs(delta));
		float echo = 1.0 - smoothstep(0.0, 0.014, abs(delta + 0.044));
		float pulse = strength * smoothstep(0.0, 0.11, phase) * smoothstep(0.0, 0.06, radius);
		vec2 normal_uv = offset / max(0.001, d);
		float bend = -2.0 * sin(34.0 * delta) * wake * pulse;
		vec2 uv = UV + round(normal_uv * bend) * TEXTURE_PIXEL_SIZE;
		vec4 scene = texture(TEXTURE, clamp(uv, TEXTURE_PIXEL_SIZE * 0.5, 1.0 - TEXTURE_PIXEL_SIZE * 0.5));
		vec3 rim = vec3(0.35, 1.0, 0.88);
		COLOR = vec4(mix(scene.rgb, rim, pulse * (0.20 * line + 0.08 * echo + 0.08 * wake)), scene.a);
	}
}
