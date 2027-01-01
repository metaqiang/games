shader_type spatial;
uniform sampler2D face : source_color, filter_linear, repeat_disable;

float fleck(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	// The fibres run with the sheet, even while it turns over.
	vec2 fibre_uv = UV*vec2(204.,124.) + vec2(7.1*UV.y,-3.4*UV.x);
	float fibre = fleck(floor(fibre_uv))-.5;
	float tooth = fleck(floor(UV*vec2(296.,405.)))-.5;
	vec2 margin = min(UV,1.-UV)*vec2(1.,1.45);
	float edge = min(margin.x,margin.y);
	float tide = .034 + .010*sin(16.*UV.x + 22.*UV.y) + .009*fibre;
	float tea = 1.-smoothstep(.0,.058+tide,edge);
	float stain = 1.-smoothstep(.001,.014,abs(edge-tide));
	// Integrate fine engraved strokes over the projected pixel footprint.
	vec2 dx=dFdx(UV)*.26,dy=dFdy(UV)*.26;
	vec3 stock = (texture(face,UV+dx+dy).rgb + texture(face,UV+dx-dy).rgb
		+ texture(face,UV-dx+dy).rgb + texture(face,UV-dx-dy).rgb)*.25;
	stock *= 1.+.042*fibre+.035*tooth;
	stock *= mix(vec3(1.),vec3(.68,.47,.30),tea*.84+stain*.11);
	ALBEDO = stock*.92;
	EMISSION = stock*.12;
	ROUGHNESS = .83 + fibre*.16 + tooth*.08;
	SPECULAR = .16;
	NORMAL_MAP = vec3(.5+.022*fibre,.5+.016*tooth,1.);
}
