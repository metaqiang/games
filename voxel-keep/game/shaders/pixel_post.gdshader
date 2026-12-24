shader_type canvas_item;
render_mode unshaded;
uniform vec3 light_tint: source_color = vec3(.45,.92,1.);
void fragment() {
	vec2 tex_size = vec2(textureSize(TEXTURE, 0));
	vec2 p = (floor(UV * tex_size) + .5) / tex_size;
	vec3 scene = texture(TEXTURE, p).rgb;
	// Cool, ink-dark corners frame the telegraphs. Midtones retain the material colors.
	vec2 v = (p - vec2(.5,.5)) * vec2(1.32,1.16);
	float vignette = smoothstep(.14, .87, dot(v,v));
	float angle = p.x + .28*p.y + .007*sin(TIME*.25);
	float shaft = exp(-pow(abs(angle - .41) * 13.,2.))
	            + .58*exp(-pow(abs(angle - .52)*32.,2.))
	            + .35*exp(-pow(abs(angle - .84)*19.,2.));
	scene = mix(scene, scene * vec3(.34,.43,.61) + vec3(.008,.013,.036), vignette);
	scene += light_tint * shaft * .063 * (1.-p.y) * (1.-vignette);
	COLOR = vec4(scene,1.);
}
