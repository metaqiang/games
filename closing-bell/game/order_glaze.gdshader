shader_type spatial;

uniform sampler2D letters : filter_linear, repeat_disable;
uniform vec2 tile;
uniform float touch = 0.;

void fragment() {
	vec2 q=UV*2.-1.;
	vec2 uv=(tile+UV)/vec2(3.,2.);
	// Integrate the recessed ivory inlay at the projected pixel footprint.
	vec2 dx=dFdx(uv)*.24,dy=dFdy(uv)*.24;
	float glyph=texture(letters,uv).r*.5;
	glyph+=.125*(texture(letters,uv+dx+dy).r+texture(letters,uv+dx-dy).r
		+texture(letters,uv-dx+dy).r+texture(letters,uv-dx-dy).r);
	glyph=smoothstep(.018,.64,glyph);
	float cut=texture(letters,uv-vec2(.0008,.0025)).r;

	// A shallow finger dish turns the reflections of the actual desk
	// lights. The central contact patch is burnished, the rim still dry.
	float wear=fract(52.982*fract(dot(floor(UV*165.),vec2(.06711,.00584))))-.5;
	float polish=1.-smoothstep(.14,1.1,length(q));
	vec3 resin=vec3(.078,.074,.068)*(1.+.13*wear+.26*touch-.15*polish);
	ALBEDO=mix(resin*(1.-.46*cut),vec3(.99,.94,.803),glyph);
	ROUGHNESS=mix(.57-.30*polish+.054*wear-.045*touch,.82,glyph);
	SPECULAR=mix(.43,.14,glyph);
	vec2 slope=vec2(-q.x,q.y)*vec2(.073,.088);
	NORMAL_MAP=vec3(.5+.5*slope,.998);
}
