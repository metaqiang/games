shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Soft bounce from the paving keeps the white face readable in backlight.
// The light multiplies the model's paint so the black eyes stay black.
void fragment() {
	vec3 coat = COLOR.rgb;
	float face = smoothstep(0.18, 0.90, dot(NORMAL, VIEW));
	vec3 skylight = mix(vec3(0.18, 0.215, 0.285), vec3(0.51, 0.49, 0.47), face);
	ALBEDO = coat * 0.65;
	EMISSION = coat * skylight;
	ROUGHNESS = 0.75;
	SPECULAR = 0.23;
}
