shader_type spatial;

// One mesh per assembly. The finish channel selects a response to the
// same desk lights. The only luminous parts are glass, bulb and pilot.
uniform float voltage = 1.;
uniform vec3 lamp_position = vec3(1.65,1.065,-.55);
uniform float indicator : hint_range(0.0,1.0) = .85;
varying vec3 local_p;
varying vec3 world_p;

void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

float hash(vec3 p) {
	p = fract(p * vec3(.1031,.11369,.13787));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

float grain(vec3 p) {
	vec3 i=floor(p), f=fract(p);
	f = f*f*(3.-2.*f);
	vec4 a = vec4(hash(i),hash(i+vec3(1,0,0)),hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)));
	i.z+=1.;
	vec4 b = vec4(hash(i),hash(i+vec3(1,0,0)),hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)));
	vec4 c = mix(a,b,f.z);
	return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

void fragment() {
	vec3 c = COLOR.rgb;
	float noise = hash(floor(local_p*652.))-.5;
	float type = floor(UV.x+.5);
	ROUGHNESS = .5;
	SPECULAR = .22;
	if (type==1.) {
		// Tarnish eats through the spun finish. Fine tool marks break up
		// the reflected filament without painting a highlight on the dome.
		float spot = grain(local_p*17.);
		float pits = grain(local_p*73.);
		float patina = smoothstep(.50,.81,.58*spot+.42*pits+.11*noise);
		float lathe = hash(vec3(floor(local_p.y*537.),.4,.7))-.5;
		vec3 grooves = local_p*vec3(38.,489.,38.);
		grooves.y += local_p.x*31. + local_p.z*20.;
		float scratch = smoothstep(.82,.96,grain(grooves));
		vec3 brass = vec3(.64,.411,.163)*(.94+.12*lathe+.09*noise);
		vec3 oxide = mix(vec3(.241,.122,.044),vec3(.09,.177,.139),smoothstep(.63,.86,spot));
		ALBEDO = mix(brass,oxide,patina*.74) + vec3(.08,.07,.051)*scratch;
		METALLIC = .64-.39*patina;
		ROUGHNESS = .27+.33*patina+.12*lathe+.18*scratch;
		SPECULAR = .42;
		vec3 burr = vec3(noise,lathe+scratch,pits-.5);
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX)*burr)*.025);
	} else if (type==2.) {
		// Pale enamel insert. Preserve the dark engraved action label even
		// when the nameplate faces away from the lamp.
		vec3 enamel = c*(.88+.14*grain(local_p*123.)+.04*noise);
		ALBEDO = enamel*.81;
		EMISSION = enamel*.38;
		ROUGHNESS = .53;
	} else if (type==3.) {
		ALBEDO = vec3(0.);
		float hot = 1.-smoothstep(.09,.286,abs(local_p.x));
		EMISSION = voltage*c*mix(vec3(.88,.58,.26),vec3(1.,.94,.79),hot);
	} else if (type==4.) {
		// Cased green glass. Only the thinner lip transmits the opal liner.
		float swirl = grain(local_p*38.)*.73+grain(local_p*135.)*.27;
		float lip = 1.-smoothstep(.0,.232,world_p.y-lamp_position.y);
		lip *= 1.-smoothstep(.19,.46,abs(local_p.x))*.68;
		ALBEDO = vec3(.014,.106,.068);
		EMISSION = vec3(.008,.059,.036)+voltage*vec3(.029,.305,.109)*lip*lip*(.71+.51*swirl);
		ROUGHNESS = .25+.09*swirl;
		SPECULAR = .33;
	} else if (type==5.) {
		float streak = grain(local_p*vec3(18.,332.,18.) + grain(local_p*18.)*.27);
		float pores = grain(local_p*vec3(97.,19.,97.));
		ALBEDO = c*(.41+.39*streak+.24*pores+.12*noise);
		ROUGHNESS = .32+.19*pores+.09*streak;
		SPECULAR = .31;
	} else if (type==6.) {
		// Moulded resin wears smooth on the receiver and the order keys.
		float polish = grain(local_p*vec3(21.,46.,37.));
		float scuff = smoothstep(.73,.97,grain(local_p*158.)+.17*noise);
		ALBEDO = c*(.93+.11*noise) + vec3(.055,.049,.042)*scuff;
		SPECULAR = .56;
		ROUGHNESS = .37-.18*polish+.26*scuff;
	} else if (type==7.) {
		ALBEDO = vec3(0.);
		EMISSION = c*indicator;
	} else {
		ALBEDO = c*.88;
	}
}
