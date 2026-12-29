shader_type canvas_item;
render_mode unshaded;

// Quantize the entire scene before drawing any lettering. Keep a single
// bilinear sample on low settings, without generating a screen mip chain.
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_linear;
uniform bool high_quality = true;

void fragment() {
	vec2 pitch = SCREEN_PIXEL_SIZE * max(2.0, 2.0 * round(3.0 / (720.0 * SCREEN_PIXEL_SIZE.y)));
	vec2 tile = (floor(SCREEN_UV / pitch) + 0.5) * pitch;
	vec3 soft = texture(backdrop, tile).rgb;
	if (high_quality) {
		vec2 d = pitch * 0.55;
		soft = soft * 0.32 + 0.17 * (
			texture(backdrop, tile + d).rgb + texture(backdrop, tile - d).rgb
			+ texture(backdrop, tile + vec2(d.x, -d.y)).rgb
			+ texture(backdrop, tile + vec2(-d.x, d.y)).rgb);
	}
	// A missing screen copy must not replace the underlying world with black.
	float coverage = smoothstep(0.0, 0.005, dot(soft, vec3(1.0)));
	COLOR = vec4(soft, COLOR.a * coverage);
}
