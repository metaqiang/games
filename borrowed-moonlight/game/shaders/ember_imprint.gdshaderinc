// The warm landing is a copper seal with a broken rim and molten veins.
// Use the same cut on slate, ice and the special receivers. Units are tiles.
vec4 ember_imprint(vec2 p, vec2 direction, float clock) {
	vec2 a = abs(p);
	float octagon = max(max(a.x, a.y), (a.x+a.y)*0.707107);
	float inside = 1.0 - smoothstep(0.364,0.395,octagon);
	float rim = 1.0 - smoothstep(0.009,0.026,abs(octagon-0.368));
	float breaks = smoothstep(0.018, 0.045, min(a.x,a.y));
	float pins = 1.0-smoothstep(0.027,0.052,abs(max(a.x,a.y)-0.374)+min(a.x,a.y));
	vec2 texel = (floor(p*35.0)+0.5)/35.0;
	float axial = dot(texel,direction);
	float side = dot(texel,vec2(-direction.y,direction.x));
	float wave = sin(13.0*axial - 2.4*clock + 1.9*sin(12.0*side+1.7*clock));
	float caustic = sin(16.0*side + 1.1*wave - 3.8*axial + 0.83*clock);
	float vein = 1.0-smoothstep(0.06,0.31,abs(caustic+0.48*wave));
	float center = 1.0 - smoothstep(0.05,0.31,octagon);
	vec3 pool = mix(vec3(0.43,0.022,0.005),vec3(0.98,0.207,0.012),center+0.12*wave);
	pool += vec3(0.41,0.216,0.045)*vein*inside;
	pool *= 1.0-0.56*(1.0-smoothstep(0.009,0.029,abs(octagon-0.316)));
	vec3 gold = vec3(1.12,0.48,0.083);
	vec3 glow = pool*inside + gold*(rim*breaks + pins*1.32);
	return vec4(glow, max(inside,max(rim*breaks,pins)));
}
