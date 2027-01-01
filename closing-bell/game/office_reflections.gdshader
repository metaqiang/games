shader_type sky;
// Off-camera reflections for polished surfaces only. The scene background
// comes from the actual rain glass, and the ambient light remains separate.
void sky() {
	vec3 r=EYEDIR;
	vec2 p=r.zy/max(.01,-r.x);
	float pane=(1.-smoothstep(.64,.76,abs(p.x-.23)))*(1.-smoothstep(.41,.52,abs(p.y-.42)));
	float sash=smoothstep(.017,.046,abs(fract(p.x*2.)-.5))*smoothstep(.012,.034,abs(p.y-.51));
	vec3 blue=vec3(.34,.60,.94)*pane*mix(.18,1.,sash);
	float hood=pow(max(0.,dot(r,normalize(vec3(.28,.86,.53)))),13.);
	float edge=pow(max(0.,dot(r,normalize(vec3(.77,.32,.45)))),56.);
	vec3 warm=vec3(1.,.69,.33)*(.56*hood+.28*edge);
	vec3 leather=vec3(.076,.081,.085)*(1.-smoothstep(-.25,.8,r.y));
	COLOR=AT_CUBEMAP_PASS ? blue+warm+leather : vec3(.003,.006,.009);
}
