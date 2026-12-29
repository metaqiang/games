shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Both surfaces use the same moon, bow lamp and manually stepped clock.
uniform bool water;
uniform vec3 mist : source_color;
uniform float seconds;
uniform float phase;
uniform bool frost;
uniform float aurora;
uniform vec2 lamp;
uniform float glow;
varying vec3 world;

float hash(vec2 p) {
	return fract(52.982 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float noise(vec2 p) {
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	vec2 i = floor(p);
	return mix(mix(hash(i), hash(i+vec2(1.,0.)),f.x),
		mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}

void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment(){
	vec2 uv = (SCREEN_UV - vec2(0.5,0.0)) * vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y,1.);
	float mx = frost ? 0.0 : -0.37;
	vec3 ink = vec3(0.002,0.006,0.028);
	vec3 honey = vec3(1.,0.64,0.27);
	vec3 c;
	if (water) {
		float depth = clamp(1.0 - 11.0 / (14.0 - world.z),0.,1.);
		vec2 tide = world.xz*vec2(1.8,5.);
		float ripple = noise(tide+vec2(seconds*0.36,seconds*0.93));
		float crest = noise(tide*0.55-vec2(seconds*0.73,seconds*0.53));
		float flicker = 0.5*(ripple + crest);
		c = mix(ink,mist,depth*0.62+floor(flicker*5.)*0.029);
		float wavex = uv.x + (flicker-0.50)*0.32;
		float track = 1.0 - smoothstep(0.0,0.105,abs(wavex-mx));
		c += mix(vec3(0.07,0.48,0.64),honey,0.52) * track
			* (0.14+0.59*step(.58,flicker));
		float beam = 1.0 - smoothstep(0.,0.055,abs(wavex-lamp.x));
		c += honey * beam * glow * step(lamp.y,uv.y) * (0.04+0.42*step(.57,ripple));
		c += vec3(0.13,0.41,0.48)*step(0.73,flicker)*0.6;
	} else {
		c = mix(ink,mist,smoothstep(-0.05,0.46,uv.y));
		float curl = 0.2 + 0.049*sin(9.*uv.x+seconds*0.57)+0.035*cos(13.*uv.x-seconds*0.24);
		c += vec3(0.11,0.72,0.56)*aurora*exp(-16.*abs(curl-uv.y))*(0.4+noise(vec2(uv.x*43.,seconds*.28)));
		float star = hash(floor(uv*270.));
		c += step(0.993,star)*vec3(.78,.89,1.)*(.45+.35*sin(seconds*1.7+star*2600.));
		vec2 d = uv - vec2(mx,0.215);
		float r = length(d);
		float haze = noise(vec2(uv.x*5.0-seconds*.046,uv.y*26.0));
		c += vec3(0.12,0.47,0.58)*exp(-13.*r);
		c += vec3(.056,.1,.14)*step(.62,haze)*smoothstep(.0,.32,uv.y);
		float disc = frost ? 0.0 : 1.0-step(.082,r);
		float eclipse = step(.077,length(d-vec2(0.031+phase*0.15,-.014)));
		vec3 moon = mix(honey,vec3(1.36,1.25,0.93),clamp(.58 - d.y*6.,0.,1.));
		c = mix(c, moon * (1.-.15*step(.72,haze)),disc*eclipse);
		for(int i = 0; i < 2; i++) {
			float k = float(i);
			float ridge = noise(vec2(floor(uv.x*150.)*.046,k*26.4))*0.118;
			float cut = .428 + .04*k - ridge;
			c = mix(c,mix(ink,mist,.47-.24*k),step(cut,uv.y));
		}
	}
	ALBEDO = c;
}
