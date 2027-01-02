shader_type spatial;
uniform sampler2D face : source_color, filter_linear, repeat_disable;
uniform sampler2D reverse_face : source_color, filter_linear, repeat_disable;
uniform vec2 card_size = vec2(0.);
varying flat float print_side;

void vertex() {
	print_side = 1.;
	if (card_size.x > 0.) {
		// Map both impressions in sheet coordinates, mirroring the reverse.
		vec2 p = 2.*VERTEX.xy/card_size;
		print_side = round(NORMAL.z);
		UV = .5+.5*vec2(p.x*print_side,-p.y);
		// Bend the cut edges with both faces. The central type stays flat.
		vec2 curl = max(2.*abs(p)-1.,vec2(0.));
		float height = .003 + .0004*sign(p.x) - .0005*sign(p.y);
		VERTEX.z += height*curl.x*curl.x*curl.y*curl.y;
		vec2 slope = 8.*height*sign(p)*curl*curl.yx*curl.yx/card_size;
		NORMAL = normalize(vec3(NORMAL.xy-slope*NORMAL.z,NORMAL.z));
	}
}

float fleck(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Integrate fine engraved strokes over the projected pixel footprint.
vec3 impression(sampler2D sheet, vec2 uv, vec2 dx, vec2 dy) {
	return (texture(sheet,uv+dx+dy).rgb + texture(sheet,uv+dx-dy).rgb
		+ texture(sheet,uv-dx+dy).rgb + texture(sheet,uv-dx-dy).rgb)*.25;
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
	vec2 dx=dFdx(UV)*.26,dy=dFdy(UV)*.26;
	vec3 stock = print_side < 0. ? impression(reverse_face,UV,dx,dy) : impression(face,UV,dx,dy);
	// Read ink coverage before ageing the margins, so tea stains stay matte.
	float ink = 1.-smoothstep(.31,.76,dot(stock,vec3(.2126,.7152,.0722)));
	stock *= 1.+.042*fibre+.035*tooth;
	stock *= mix(vec3(1.),vec3(.68,.47,.30),tea*.84+stain*.11);
	float printed = abs(print_side);
	ink *= printed;
	ALBEDO = mix(vec3(.808,.667,.424),stock*.92,printed);
	EMISSION = stock*.12*printed;
	ROUGHNESS = mix(.92,.46,ink) + fibre*.068 + tooth*.032;
	SPECULAR = mix(.13,.24,ink);
	NORMAL_MAP = vec3(.5+.022*fibre,.5+.016*tooth,1.);
}
