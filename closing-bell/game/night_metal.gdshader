shader_type spatial;
render_mode cull_disabled;
uniform bool gilded = false;
varying vec3 pos;
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
float hash(vec3 p) {
	p=fract(p*vec3(.1031,.11369,.13787));
	p+=dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
float value_noise(vec3 p) {
	vec3 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	vec4 a=vec4(hash(i),hash(i+vec3(1,0,0)),hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)));
	i.z+=1.;
	vec4 b=vec4(hash(i),hash(i+vec3(1,0,0)),hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)));
	vec4 c=mix(a,b,f.z);
	return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}
void fragment() {
	// Follow the brush along the lip, fading the finest grooves as they
	// shrink below a pixel during the move away from the terminal.
	vec3 brush = pos*vec3(19.,492.,24.);
	brush.y += pos.x*4.7 + pos.z*131.;
	float streak = (value_noise(brush)-.5)*(1.-smoothstep(.58,1.48,fwidth(brush.y)));
	float grain = (value_noise(pos*271.)-.5)*(1.-smoothstep(.61,1.62,length(fwidth(pos))*271.));
	// Light tarnish should interrupt the brushing without obscuring it.
	float spot = value_noise(pos*vec3(22.,37.,26.));
	float patina = .4*smoothstep(.48,.96,spot+.18*grain+.14*streak);
	if (gilded) {
		vec3 trim = mix(vec3(.56,.34,.13),vec3(.16,.16,.097),patina);
		ALBEDO = trim*(.97+.14*streak+.11*grain);
		METALLIC = .65-.32*patina;
		ROUGHNESS = .33+.31*patina+.16*streak;
	} else {
		// Powder-coated steel, rubbed satin at the knobs and bezel.
		vec3 enamel = mix(vec3(.143,.137,.124),vec3(.107,.084,.059),patina);
		ALBEDO = enamel*(.97+.19*grain+.11*streak);
		METALLIC = .21;
		ROUGHNESS = .49+.15*patina+.12*grain+.09*streak;
	}
	SPECULAR = .36;
}
