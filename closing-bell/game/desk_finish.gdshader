shader_type canvas_item;
render_mode unshaded;
uniform float pressure=0.;
uniform float quiet=0.;
uniform float near_desk=0.;
uniform float ledger=0.;
uniform float strike=0.;
uniform float terminal=0.;
uniform float seconds=0.;
uniform vec2 lamp;

// The compatibility viewport supplies display RGB. Fit the ACES shoulder
// in approximate linear light, then grade the print in display space.
vec3 film(vec3 c) {
	vec3 x = max(c-.009,vec3(0.));
	x = x*x*1.42;
	vec3 aces = x*(2.51*x+.03)/(x*(2.43*x+.59)+.14);
	vec3 rgb = mix(c,sqrt(aces),.39+.24*smoothstep(.13,.53,c));
	float l=dot(rgb,vec3(.2126,.7152,.0722));
	vec3 shadows = vec3(.90,1.,1.065);
	vec3 highlights = vec3(1.01,.975,.902);
	rgb *= mix(shadows,highlights,smoothstep(.015,.49,l));
	return rgb+vec3(.003,.009,.012)*(1.-smoothstep(0.,.18,l));
}

float bayer2(vec2 p) {
	return 2.*abs(p.x-p.y)+p.y;
}
float bayer4(vec2 px) {
	vec2 cell=mod(px,4.);
	return (4.*bayer2(mod(cell,2.))+bayer2(floor(cell*.5))+.5)/16.;
}
void fragment(){
	vec2 p=UV*2.-1.;
	float radius=dot(p,p);
	float corner=smoothstep(1.16,2.,radius)*(1.-terminal);
	vec2 split=p*.0018*corner;
	vec3 c=texture(TEXTURE,UV).rgb;
	c.r=texture(TEXTURE,UV+split).r;
	c.b=texture(TEXTURE,UV-split).b;
	// Keep halation local to the lip of the lamp. The phosphor has
	// its own glow and stays sharp even in the close-up.
	vec2 dist=(UV-lamp)*vec2(TEXTURE_PIXEL_SIZE.y/TEXTURE_PIXEL_SIZE.x,1.);
	float halo=exp(-16.*length(dist))+exp(-38.*length(dist*vec2(.32,1.)));
	c+=vec3(.132,.067,.015)*halo;
	c+=vec3(.085,.05,.014)*strike*exp(-6.*length(UV-vec2(.86,.72)));
	c=film(c);
	float edge=smoothstep(.39-.24*pressure,1.93-.43*pressure,radius);
	float left=1.-smoothstep(.08,.49,UV.x);
	c*=1.-edge*mix(.68,.19,terminal);
	c*=1.-left*.95*(1.-near_desk);
	c*=1.-ledger*(.73-.62*smoothstep(.4,.82,UV.x));
	c+=vec3(.083,.007,.003)*pressure*edge*edge;

	vec2 px=floor(FRAGCOORD.xy);
	float frame=floor(seconds*19.);
	float grain=fract(52.982*fract(dot(px+vec2(13.,7.)*frame,vec2(.06711056,.00583715))))-.5;
	float level=max(c.r,max(c.g,c.b));
	float density=smoothstep(.006,.07,level)*(1.-smoothstep(.32,.74,level));
	density*=(1.-quiet*.79)*(1.-terminal*.76);
	// A common offset in all channels avoids coloured speckles on black.
	float ordered=bayer4(px);
	c=mix(c,floor(c*44.+ordered)/44.,.62*density);
	c+=grain*.036*density;
	COLOR=vec4(c,1.);
}
