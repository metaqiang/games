shader_type canvas_item;
render_mode unshaded;
uniform sampler2D desk : hint_screen_texture, repeat_disable, filter_linear_mipmap;
void fragment() {
	// Four slightly displaced samples of the low-pass pyramid produce a soft
	// lens blur with the same apparent diameter at 720p, Retina and 4K.
	vec2 step_uv=SCREEN_PIXEL_SIZE * (6.0/810.0/SCREEN_PIXEL_SIZE.y);
	float lod=clamp(log2(step_uv.y/SCREEN_PIXEL_SIZE.y)+.53,1.,6.);
	vec3 b=textureLod(desk,SCREEN_UV+step_uv*vec2(-.42,.94),lod).rgb;
	b+=textureLod(desk,SCREEN_UV+step_uv*vec2(.94,.42),lod).rgb;
	b+=textureLod(desk,SCREEN_UV+step_uv*vec2(.42,-.94),lod).rgb;
	b+=textureLod(desk,SCREEN_UV+step_uv*vec2(-.94,-.42),lod).rgb;
	COLOR=vec4(b*.25,1.);
}
