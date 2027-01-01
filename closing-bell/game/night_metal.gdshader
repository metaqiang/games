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
void fragment() {
	float grain = hash(floor(pos*423.))-.5;
	float streak = hash(floor(pos*vec3(39.,681.,49.)))-.5;
	float spot = sin(pos.x*31.+sin(pos.y*18.))*cos(pos.y*42.+pos.z*51.);
	float patina = smoothstep(.38,1.,spot+.51*grain+.27*streak);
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
		ROUGHNESS = .49+.15*patina+.17*grain;
	}
	SPECULAR = .36;
}
