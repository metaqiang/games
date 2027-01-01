shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
void fragment(){
	vec2 p=abs(2.*UV-1.);
	float a=1.-smoothstep(.15,1.,length(p*p));
	ALBEDO=vec3(.003,.004,.005);
	ALPHA=.89*a;
}
