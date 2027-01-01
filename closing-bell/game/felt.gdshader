shader_type canvas_item;
render_mode unshaded;

// The city lies below the exchange. A few engraved steps in the skyline and
// reflected window lights remain visible beneath the order slips.
uniform vec2 canvas = vec2(1440.,810.);
uniform float phase = 0.;
uniform float wave = -1.;
uniform float heat = 0.;
uniform float accent = 0.;

float hash(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

vec3 skyline(vec2 pos, float layer) {
	vec2 cell = vec2(floor(pos.x),layer);
	float h = hash(cell);
	float x = abs(fract(pos.x) - .5);
	float cap = .3 * step(.32, x) + .24 * step(.39,x) - .34*(1.-step(.055, x));
	float roof = 2.45 - 2.55 * h + cap;
	float body = step(roof, pos.y)*step(x,.475);
	float lamps = step(.75, hash(floor(pos * vec2(7.,6.))+layer));
	vec2 panes = fract(pos * vec2(7.,6.));
	lamps *= step(panes.x,.43)*step(panes.y,.43)*step(roof+.27,pos.y);
	lamps *= .6+.4*sin(phase*.55+120.*h);
	return vec3(body, lamps*body, h);
}

void fragment() {
	vec2 pos = (UV - .5) * canvas;
	vec2 p = floor(pos/2.)*2. / 810.;
	float t = phase * .095;
	float light = clamp(1.-dot(p-vec2(-.17,-.07), p-vec2(-.17,-.07))*.92,0.,1.);
	vec3 base = mix(vec3(.043,.084,.176),vec3(.088,.251,.363),light);
	float dusk = exp(-abs(p.y-.252)*7.0);
	base += dusk * mix(vec3(.052,.056,.047), vec3(.21,.075,.066),heat);
	// Window mullions cast slow bands of late afternoon light across the board.
	float u = p.x + .48*p.y + .052*sin(t*.85);
	float window = abs(fract(u*2.25)-.5);
	float ray = (1.-smoothstep(.064,.082,window))*.57+(1.-smoothstep(.164,.182,window))*.43;
	float glass = 1.-smoothstep(.004,.009,abs(window-.211));
	base += (ray + .38*glass)*vec3(.036,.047,.046)*(.84-.46*p.y);
	vec3 back = skyline(vec2(p.x*17.,(p.y-.113)*16.),13.);
	vec3 near = skyline(vec2(p.x*11.+.27,(p.y-.218)*12.),3.);
	base = mix(base,vec3(.035,.095,.188),.32*back.x+.39*near.x);
	base += (.032*back.y+.088*near.y)*vec3(1.,.71,.38);
	base += (hash(floor(pos))-.5)*.024;
	float dist = length(pos-vec2(485.,300.));
	if(wave>=0. && wave<1.3) {
		float delta = dist-40.-wave*1100.;
		float ring = 1.-smoothstep(0.,62.,abs(delta));
		float after = 1.-smoothstep(0.,8.,abs(delta+60.));
		base += (ring+.5*after)*vec3(.25,.14,.05)*pow(1.-wave/1.3,2.);
	}
	base += accent*vec3(.065,.04,.017)*max(0.,1.-length(pos-vec2(-202.,36.))/480.);
	COLOR = vec4(base,1.);
}
