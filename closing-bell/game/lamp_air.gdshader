shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform float seconds=0.;
uniform float power=1.;
varying vec3 local;
void vertex() { local=VERTEX; }
float hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}
float fog(vec2 p) {
	vec2 cell=floor(p);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(cell),hash(cell+vec2(1,0)),f.x),
		mix(hash(cell+vec2(0,1)),hash(cell+vec2(1,1)),f.x),f.y);
}
void fragment() {
	// Fade the grazing silhouettes of the cone, including the seam at the lip.
	float facing=clamp(dot(NORMAL,VIEW),0.,1.);
	float h=clamp(local.y+.5,0.,1.);
	vec2 flow=vec2(local.x+.42*local.z,local.y)*4.+seconds*vec2(.046,-.078);
	float haze=.41+fog(flow)*.42+fog(flow*2.53)*.17;
	ALBEDO=vec3(1.,.63,.26);
	ALPHA=.068*power*haze*facing*smoothstep(.0,.56,h)*(1.-smoothstep(.945,1.,h));
}
