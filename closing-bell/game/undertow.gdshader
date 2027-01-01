shader_type canvas_item;
render_mode unshaded;

// Closing light through the arched exchange window. The framing also drives
// the bell's hit test, keeping the engraved bell in place at every aspect.
uniform sampler2D hall : source_color, filter_linear, repeat_disable;
uniform vec4 crop = vec4(0., 0., 1., 1.);
uniform float phase = 0.;
uniform float impulse = 0.;

void fragment() {
	vec2 p = crop.xy + UV * crop.zw;
	vec3 base = texture(hall, p).rgb;
	vec2 v = vec2((p.x - .778) * 1.778, p.y - .24);
	float light = (1. - smoothstep(.04, .51, length(v))) * (.085 + .05*sin(phase * 1.13));
	float shaft = p.x + .29*p.y - .77 - .01*sin(.52*phase);
	light += .052*(1.-smoothstep(.03, .14, abs(shaft)));
	float glint = exp(-abs(p.x + .12*p.y - .78 - .22*sin(.44*phase)) * 100.);
	float brass = max(0., base.r - base.b) * smoothstep(.35, .51, p.y);
	light += brass*(.41*glint+.54*impulse);
	float shade = 1. - smoothstep(.33,.49,UV.x);
	base = mix(base, vec3(.016,.043,.103), shade * .38);
	COLOR = vec4(base+vec3(1.,.67,.3)*light,1.);
}
