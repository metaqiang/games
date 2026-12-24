shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec4 depth_color: source_color;
uniform vec4 foam_color: source_color;
varying vec2 ground;
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}
void fragment() {
	vec2 p = floor(ground * 12.0) / 12.0;
	float ripples = sin(p.y * 8.0 + TIME + sin(p.x * 3.0 + TIME * .37)) * .5 + .5;
	float edge = abs(max(abs(p.x), abs(p.y)) - 13.2);
	float glitter = pow(max(0.0, sin(dot(floor(p * vec2(1.4, 12.0)), vec2(19.23, 9.75)) + TIME)), 12.0);
	float surf = exp(-edge * 2.6) * (.12 + ripples * .13);
	ALBEDO = depth_color.rgb + foam_color.rgb * (surf + step(.85, ripples)*glitter*.055 + .006*ripples);
}
