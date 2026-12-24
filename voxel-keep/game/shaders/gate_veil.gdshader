shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform bool opened = false;
void fragment() {
	float x = abs(UV.x - .5) * 2.;
	float wave = .5+.5*sin(UV.x*17.+sin(UV.y*4.-TIME*1.7)+TIME);
	float motes = step(.89, sin(floor(UV.x*16.)*65.+floor(UV.y*23.+TIME*4.)*15.+TIME*1.7));
	float veil = (.17+.35*wave+.42*pow(x,3.)+.18*UV.y) * smoothstep(0.,.21,UV.y);
	ALBEDO = opened ? vec3(.12,1.,.78) * (1.24 + .42*wave) : vec3(.19,.18,.56);
	ALPHA = (veil + .32*motes) * (opened ? .91 : .36);
}
