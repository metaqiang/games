shader_type canvas_item;
render_mode unshaded;

// Bounce water light into the blue midtones of the skyline and arch stones.
// Avoid remapping the skiff's amber lamps, the neon signs and the white cat.
uniform vec4 harbour_tide : source_color;

void fragment() {
	vec3 paint = COLOR.rgb;
	float value = dot(paint, vec3(0.24, 0.65, 0.11));
	float cool = smoothstep(0.05, 0.32, paint.b - paint.r);
	float mid = smoothstep(0.025, 0.35, value) * (1.0 - smoothstep(0.42, 0.88, value));
	COLOR.rgb += 0.13 * harbour_tide.rgb * cool * mid * (1.0 - paint);
}
