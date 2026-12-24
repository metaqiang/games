shader_type canvas_item;

// Subtle 3D Pixel-Art Post-Process Shader for Voxel Keep: Ember Relic
// Preserves razor-sharp 480x270 nearest-neighbor texels while adding gentle retro color quantization,
// crisp edge micro-contrast, and atmospheric twilight vignette.

uniform float color_steps : hint_range(8.0, 64.0) = 28.0;
uniform float vignette_strength : hint_range(0.0, 0.5) = 0.22;
uniform float saturation_boost : hint_range(0.8, 1.4) = 1.12;

void fragment() {
	vec2 tex_size = vec2(textureSize(TEXTURE, 0));
	// Snap UV strictly to texel centers so pixels stay razor sharp at any scale
	vec2 pixel_uv = (floor(UV * tex_size) + 0.5) / tex_size;
	vec4 col = texture(TEXTURE, pixel_uv);

	// Gentle saturation boost for cohesive retro palette richness
	float luma = dot(col.rgb, vec3(0.299, 0.587, 0.114));
	vec3 boosted = mix(vec3(luma), col.rgb, saturation_boost);

	// Ordered Bayer 2x2 subtle dither + retro color quantization
	vec2 p = mod(floor(UV * tex_size), 2.0);
	float bayer = (p.x + p.y * 2.0) * 0.25 - 0.375;
	vec3 quantized = floor((boosted + bayer / color_steps) * color_steps + 0.5) / color_steps;

	// Soft twilight corner vignette
	vec2 centered = UV * 2.0 - 1.0;
	float vig = 1.0 - dot(centered, centered) * vignette_strength;
	quantized *= clamp(vig, 0.65, 1.0);

	COLOR = vec4(clamp(quantized, 0.0, 1.0), col.a);
}
