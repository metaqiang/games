// Artist colours (textures and source_color uniforms) arrive in display
// space in Compatibility. Keep all the lighting arithmetic in linear RGB.
vec3 moon_linear(vec3 supplied, bool srgb) {
	if (!srgb) { return supplied; }
	return mix(supplied / 12.92, pow((supplied + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), supplied));
}

vec3 moon_display(vec3 radiance) {
	vec3 positive = max(vec3(0.0), radiance);
	return mix(12.92 * positive, 1.055 * pow(positive, vec3(1.0 / 2.4)) - 0.055,
		step(vec3(0.0031308), positive));
}
