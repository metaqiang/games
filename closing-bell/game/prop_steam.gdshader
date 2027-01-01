shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform float clock = 0.0;
void vertex() {
	float phase = UV.y*6.8 - clock*1.85;
	VERTEX.x += (sin(phase)*0.045 + sin(phase*2.41)*0.012)*UV.y;
	VERTEX.z += 0.037*cos(phase*0.79)*UV.y;
}
void fragment() {
	ALBEDO = vec3(0.59,0.78,0.86);
	ALPHA = 0.65 * (1.0-smoothstep(0.45,1.0,UV.y)) * (0.8+0.19*sin(UV.y*8.-clock*1.9));
}
