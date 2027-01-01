shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;

// A little scattered light from opal glass. The quad is depth-tested,
// so a hand, card or monitor between the player and lamp occludes it.
void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	POSITION = PROJECTION_MATRIX * vec4(center + VERTEX * length(MODEL_MATRIX[0].xyz),1.);
}
void fragment() {
	vec2 p = abs(UV-.5)*2.;
	vec2 h = vec2(max(0.,p.x-.16),p.y);
	float spill = exp(-5.8*length(h))*(1.-smoothstep(.71,.97,max(p.x,p.y)));
	float core = exp(-38.*length(h));
	ALBEDO = vec3(1.,.56,.15)*spill*.44 + vec3(1.,.81,.48)*core*.41;
	ALPHA = 1.;
}
