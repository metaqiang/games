shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// One static surface for the interior framing, buildings and backdrop. UV2.x
// selects a facade type, UV2.y carries its seed. UV counts bays and floors.
uniform float morning = 0.;
uniform float pre_dawn = 0.;
uniform float storm = 0.;
uniform float seconds = 0.;
uniform float lightning = 0.;
uniform vec3 luna;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float haze(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash21(c),hash21(c+vec2(1,0)),f.x),
			mix(hash21(c+vec2(0,1)),hash21(c+1.),f.x),f.y);
}

vec3 atmosphere(vec3 ray, vec3 to_moon) {
	vec3 axis = normalize(to_moon);
	vec3 tangent = normalize(cross(axis,vec3(0,1,0)));
	// The moon and its interactive hotspot share a centre in world space.
	vec2 sky = vec2(dot(ray,tangent), dot(ray,cross(tangent,axis)));
	vec2 p = sky * (length(to_moon)/.68);
	float r = length(p);
	vec2 wind = (sky + vec2(.32 + seconds*.0018,.29)) * vec2(11.,53.);
	wind.y += wind.x*.46 + .61*haze(wind*.51);
	float cloud = .56*haze(wind)+.29*haze(wind*2.12)+.15*haze(wind*4.9);
	float filament = smoothstep(.36,.87,cloud);
	float horizon = exp(-pow(abs(ray.y+.12)*5.1,2.));
	vec3 tint = mix(vec3(.009,.014,.023),vec3(.062,.086,.113),horizon);
	tint += vec3(.021,.028,.039)*filament*(1.+.35*storm);
	tint += vec3(.058,.082,.118)*lightning*(.36+.64*filament);
	vec3 indigo = mix(vec3(.16,.12,.26),vec3(.42,.24,.34),horizon);
	tint = mix(tint, indigo + filament*vec3(.07,.04,.09), pre_dawn*(.45+.55*horizon));
	float mist = exp(-.19*r);
	tint += vec3(.069,.087,.111)*mist*(.72+filament*.86);
	tint += vec3(.087,.083,.072)*exp(-max(r-.78,0.)*1.52);
	if (r<1.08) {
		vec2 land = p*(1.+r*r*.27)+vec2(8.2,1.43);
		float sea = haze(land*2.25)*.57+haze(land*6.95)*.31+haze(land*18.)*.12;
		float umbra = smoothstep(.3,.71,sea);
		vec3 moon = mix(vec3(.64,.647,.61),vec3(.428,.465,.47),umbra);
		moon *= .997-.12*r*r-.061*p.x;
		// A low cloud bank catches the lower half of the disc. Leave
		// the upper crescent visible for the title's eclipse interaction.
		float bank = 1.-smoothstep(-.39,.19,p.y+.17*p.x+.71*(cloud-.5));
		moon = mix(moon,tint,.76*bank+.19*filament);
		tint = mix(tint,moon,1.-smoothstep(.968,1.035,r));
	}
	vec3 rose = mix(vec3(1.,.67,.34),vec3(.27,.31,.49),smoothstep(-.1,.19,ray.y));
	return mix(tint,rose + filament*vec3(.098,.066,.052),morning);
}

void fragment() {
	vec3 ink = COLOR.rgb;
	float kind = UV2.x;
	vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
	if (kind > 3.5) {
		ink = atmosphere(ray,luna-CAMERA_POSITION_WORLD);
	} else if (kind > .5) {
		float seed = UV2.y;
		if (kind < 1.5) {
			vec2 bay = floor(UV);
			vec2 uv = fract(UV);
			float rows = hash21(vec2(bay.y,seed));
			// Light groups of offices, leaving several entirely empty floors.
			float zone = hash21(vec2(floor(bay.x/3.),bay.y)+seed);
			float lamp = hash21(bay + seed + 5.);
			vec2 pix = max(fwidth(UV)*.57,vec2(.001));
			// Soften the emitting pane before resolving it through the glass.
			// Shallow foreshortened walls remain anti-aliased under parallax.
			float aperture = length((uv-.5)*vec2(.91,1.33));
			float penumbra = min(.23,max(.103,length(pix)*.72));
			float panes = 1.-smoothstep(.295-penumbra,.295+penumbra,aperture);
			ink *= .87 + step(.14,uv.x)*.13;
			ink += vec3(.004,.008,.012)*panes;
			if (lamp*.58 + zone*.42 > .733 && rows > .32) {
				vec3 teal = vec3(.24,.322,.397);
				vec3 warm = vec3(.51,.374,.251);
				vec3 lamp_tint = mix(teal,warm,smoothstep(.44,.86,rows + lamp*.27));
				float bloom=exp(-6.8*aperture);
				float hdr_boost = OUTPUT_IS_SRGB ? 1.0 : 1.32;
				ink += lamp_tint * hdr_boost * (panes + .24*bloom)*(.74 + .71 * hash21(bay+273.));
			}
		} else if (kind < 2.5) {
			// Vertical ribs catching the uplights on the spire's stone crown.
			float form = mix(.53,1.,smoothstep(.05,.73,UV.y));
			float rib = .8 + .2 * step(.33,fract(UV.x));
			ink = .65*(ink*form*rib + vec3(.03,.035,.041)*UV.y);
		}
		float depth = -world_pos.z;
		float fog = smoothstep(.0,69.,depth)*.54;
		float ground = clamp((-world_pos.y - .8)/(.38 * depth + .75),0.,1.);
		fog += ground*ground * (1.0-fog)*.84;
		vec3 air = mix(vec3(.072,.099,.133), vec3(.15,.204,.242), ground);
		air += vec3(.14,.08,.16)*pre_dawn;
		air += vec3(.055,.076,.107)*lightning;
		if (kind>1.5 && kind<2.5) fog *= .53;
		ink = mix(ink,air,fog);
	}
	if (kind<=3.5) {
		ink *= kind>1.5 && kind<2.5 ? vec3(.89,.81,.66) : vec3(.63,.72,.81);
	}
	if (kind>.5 && kind<=3.5) {
		ink=mix(ink,ink*vec3(.89,.64,.56)+vec3(.25,.116,.073),morning*.8);
	}
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink,vec3(2.2));
}
