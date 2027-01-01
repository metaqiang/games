shader_type canvas_item;
render_mode unshaded, blend_mul;
// A transparent phosphor mask, straight across every row. No backbuffer copy.
uniform float strength = 1.;
void fragment() {
	float lines = cos(6.2831853 * SCREEN_UV.y * min(385., floor(.35/SCREEN_PIXEL_SIZE.y)));
	float beam = .012 * (1.+lines) * strength;
	COLOR = vec4(vec3(1.-beam),1.);
}
