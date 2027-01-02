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
uniform vec3 mood_flash=vec3(0.);
uniform float mood_vignette=0.;
uniform bool forward_plus=false;

// The compatibility viewport supplies display RGB. Fit the ACES shoulder
// in approximate linear light, then grade the print in display space.
vec3 film(vec3 c) {
	vec3 x = max(c-.009,vec3(0.));
	x = x*x*1.42;
	vec3 aces = x*(2.51*x+.03)/(x*(2.43*x+.59)+.14);
	vec3 rgb = mix(c,sqrt(aces),.54+.24*smoothstep(.13,.53,c));
	float l=dot(rgb,vec3(.2126,.7152,.0722));
	vec3 shadows = vec3(.90,1.,1.065);
	vec3 highlights = vec3(1.01,.975,.902);
	return rgb*mix(shadows,highlights,smoothstep(.015,.49,l));
}

float peak(vec3 c) {
	return max(c.r,max(c.g,c.b));
}

// A saturated red lamp or green phosphor can be hot in just one channel.
vec3 bright(vec3 c) {
	return c*smoothstep(.65,1.,peak(c));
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
	// Keep the small lower-row key inscriptions registered when seated.
	vec2 split=p*.0018*corner*(1.-.89*near_desk);
	vec3 source=texture(TEXTURE,UV).rgb;
	vec3 c=source;
	if (corner>0.) {
		c.r=texture(TEXTURE,UV+split).r;
		c.b=texture(TEXTURE,UV-split).b;
	}

	// Match the expanding canvas with square print cells at any resolution.
	vec2 pitch=TEXTURE_PIXEL_SIZE/max(640.*TEXTURE_PIXEL_SIZE.x,360.*TEXTURE_PIXEL_SIZE.y);
	vec2 x=vec2(.68*pitch.x,0.);
	vec2 y=vec2(0.,.68*pitch.y);
	vec3 east=texture(TEXTURE,UV+x).rgb;
	vec3 west=texture(TEXTURE,UV-x).rgb;
	vec3 south=texture(TEXTURE,UV+y).rgb;
	vec3 north=texture(TEXTURE,UV-y).rgb;
	vec2 r=pitch*1.08;
	vec2 s=vec2(r.x,-r.y);
	vec3 glow=.17*(bright(east)+bright(west)+bright(south)+bright(north))
		+.08*(bright(texture(TEXTURE,UV+r).rgb)+bright(texture(TEXTURE,UV-r).rgb)
			+bright(texture(TEXTURE,UV+s).rgb)+bright(texture(TEXTURE,UV-s).rgb));
	// Keep a little of the source hue inside the amber film bleed.
	vec3 scatter=glow*vec3(.058,.048,.035)+peak(glow)*vec3(.072,.024,.007);
	vec2 dist=(UV-lamp)*vec2(TEXTURE_PIXEL_SIZE.y/TEXTURE_PIXEL_SIZE.x,1.);
	float halo=exp(-16.*length(dist))+exp(-38.*length(dist*vec2(.32,1.)));
	c+=vec3(.132,.067,.015)*halo*(forward_plus ? .65 : 1.);
	c+=vec3(.085,.05,.014)*strike*exp(-6.*length(UV-vec2(.86,.72)));
	if (forward_plus) {
		// Forward+ already applies physical HDR AgX tonemapping and multi-mip
		// bloom. Keep only a subtle noir split-tone grade and restrained halation.
		float l=dot(c,vec3(.2126,.7152,.0722));
		c*=mix(vec3(.95,.99,1.035),vec3(1.02,.99,.945),smoothstep(.04,.55,l));
		c+=scatter*.42*(1.-c)*(1.-.78*terminal);
	} else {
		c=film(c);
		c+=scatter*(1.-c)*(1.-.73*terminal);
	}
	float edge=smoothstep(.39-.24*pressure-.16*mood_vignette,1.93-.43*pressure-.28*mood_vignette,radius);
	float left=1.-smoothstep(.08,.49,UV.x);
	float ink_light=near_desk*smoothstep(.29,.78,peak(source));
	c*=1.-edge*mix(.68,.19,terminal)*(1.-.36*ink_light);
	c*=1.-left*.95*(1.-near_desk);
	c*=1.-ledger*(.73-.62*smoothstep(.4,.82,UV.x));
	c+=vec3(.083,.007,.003)*pressure*edge*edge;
	c+=mood_flash*(.22+.78*edge)*(1.-c);

	vec2 px=floor(UV/pitch);
	float frame=floor(seconds*19.);
	float grain=fract(52.982*fract(dot(px+vec2(13.,7.)*frame,vec2(.06711056,.00583715))))-.5;
	// Reuse the inner ring to protect dark strokes on paper as well as
	// bright type on the tube. The 2D overlay is drawn after this pass.
	float detail=peak(abs(source-.25*(east+west+south+north)));
	float level=peak(c);
	float density=smoothstep(.009,.072,level)*(1.-smoothstep(.32,.63,max(level,peak(source))));
	density*=(1.-smoothstep(.034,.14,detail))*(1.-quiet*.79)*(1.-terminal);
	float ordered=floor(level*31.+bayer4(px))/31.-level;
	c+=(ordered*.48+grain*.013)*density;
	COLOR=vec4(c,1.);
}
