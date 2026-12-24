shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform bool magma = false;
uniform vec3 dark: source_color;
uniform vec3 light: source_color;
varying vec2 ground;
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}
void fragment() {
	vec2 p = floor(ground*14.0)/14.0;
	float t = floor(TIME*12.)/12.;
	float wave = .52 + .25*sin(13.*p.y+2.*sin(7.*p.x+t)+2.*t)+.17*sin(23.*p.x+11.*p.y+t);
	float shine = smoothstep(.78,.82,wave);
	ALBEDO = mix(dark,light, .06 + floor(wave*5.)*.11 + .24*shine);
	EMISSION = light * (magma ? .28 + .25*wave : .03) + vec3(.22*shine);
}
