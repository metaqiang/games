shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform float seconds=0.;
uniform float power=1.;
uniform bool forward_plus=false;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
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
	// Fade the path through the air to zero where the bell or bezel
	// intersects the cone. Forward+ uses [0,1] Reverse-Z; Compatibility uses [-1,1].
	float z=texture(scene_depth,SCREEN_UV).r;
	vec4 clip=forward_plus ? vec4(SCREEN_UV*2.-1.,z,1.) : vec4(vec3(SCREEN_UV,z)*2.-1.,1.);
	vec4 hit=INV_PROJECTION_MATRIX*clip;
	float span=smoothstep(0.,.24,VERTEX.z-hit.z/hit.w);
	// Two rising layers shear past each other. Bend the thin wisps into
	// the slower eddies, staying in lamp space during a camera move.
	vec2 flow=vec2(local.x+.42*local.z,local.y);
	float curl=fog(flow*vec2(4.,3.)+vec2(.041,-.105)*seconds)-.5;
	flow.x+=.105*curl+.028*sin(8.*flow.y-.43*seconds);
	float smoke=fog(flow*vec2(12.,5.)+vec2(-.095,-.20)*seconds);
	flow.x+=.037*(smoke-.5);
	float wisp=fog(flow*vec2(27.,10.)+vec2(.132,-.51)*seconds);
	float haze=.62+.42*smoke+.28*wisp+.21*curl;
	ALBEDO=vec3(1.,.63,.26);
	ALPHA=.165*power*haze*pow(facing,1.7)*span*smoothstep(0.,.56,h)*(1.-smoothstep(.91,1.,h));
}
