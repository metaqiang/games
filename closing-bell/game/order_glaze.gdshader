shader_type spatial;
render_mode specular_disabled;
uniform vec4 gem : source_color;
uniform sampler2D letters : filter_linear,repeat_disable;
uniform vec2 tile;
uniform float lit;
uniform float touch;
void fragment() {
	vec2 q=UV*2.-1.;
	vec2 i=vec2(q.x*1.39,q.y+.72);
	float d=length(i);
	float bevel=smoothstep(.72,1.04,max(abs(q.x),abs(q.y)));
	float wear=fract(52.982*fract(dot(floor(UV*165.),vec2(.06711,.00584))));
	vec3 base=vec3(.041,.037,.029)+vec3(.11,.083,.047)*lit+vec3(.073,.055,.027)*touch;
	vec3 cast=vec3(.04,.07,.115)*bevel*max(.0,-q.y)+vec3(.24,.13,.057)*bevel*max(.0,q.x);
	vec3 cap=base*(.92+.09*wear)+cast+gem.rgb*lit*.24*exp(-3.51*d);
	cap=mix(cap,vec3(.4,.26,.083),1.-smoothstep(.149,.17,d));
	cap=mix(cap,vec3(.02,.016,.01),1.-smoothstep(.114,.137,d));
	cap=mix(cap,gem.rgb*(.15+.93*lit)+vec3(.37)*lit*(1.-smoothstep(.0,.093,d)),1.-smoothstep(.095,.111,d));
	vec2 uv=(tile+UV)/vec2(3.,2.);
	// Keep fine inlay strokes visible at oblique angles and on small windows.
	vec2 dx=dFdx(uv)*.24,dy=dFdy(uv)*.24;
	float glyph=texture(letters,uv).r*.5;
	glyph+=.125*(texture(letters,uv+dx+dy).r+texture(letters,uv+dx-dy).r
		+texture(letters,uv-dx+dy).r+texture(letters,uv-dx-dy).r);
	glyph=smoothstep(.018,.64,glyph);
	float relief=texture(letters,uv-vec2(.001,.006)).r;
	cap*=1.-.65*relief;
	EMISSION=mix(cap,mix(vec3(.99,.937,.805),vec3(1.11,.907,.58),lit),glyph);
	ALBEDO=base*.48*(1.-glyph);
}
