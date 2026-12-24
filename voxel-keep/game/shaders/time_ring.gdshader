shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 glow: source_color;
uniform float sense = 1.0;
uniform float body = 1.0;
void fragment() {
	vec2 p = floor((UV-.5) * 56.0)/28.0;
	float r = length(p);
	float a = atan(p.y, p.x+.0001);
	float t = floor(TIME*20.)*.05*sense;
	float eddy = .5 + .5*sin(4.*a-12.*r+3.6*t);
	float ticks = step(.29, cos(12.*a+1.9*t));
	float rim = step(.71,r)*step(r,.76) + step(.82,r)*step(r,.9)*ticks;
	float inside = (1.0-smoothstep(.1,.73,r))*body;
	float wave = step(.7,eddy)*smoothstep(.1,.74,r)*step(r,.71)*body;
	ALBEDO = mix(glow,vec3(.9,1.,1.),.46*rim) * (.28 + rim + .3*eddy);
	EMISSION = glow * (rim*1.1 + .28*wave);
	ALPHA = clamp(.54*inside+.21*wave+rim+.24*exp(-12.*abs(r-.74)),0.,1.);
}
