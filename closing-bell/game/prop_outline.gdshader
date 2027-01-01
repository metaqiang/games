shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

// The hull shares positions with the model but has averaged normals. Offset
// only in clip space so the line stays fine at both ends of the camera move.
void vertex() {
	vec4 p = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX,1.);
	vec2 outward = (MODELVIEW_NORMAL_MATRIX * NORMAL).xy;
	float width_px = clamp(VIEWPORT_SIZE.y*0.0040, 1.2, 4.0);
	p.xy += width_px*2.0*p.w/VIEWPORT_SIZE * outward/max(0.28,length(outward));
	p.z += 0.000002*p.w;
	POSITION = p;
}
void fragment(){
	ALBEDO = vec3(0.77,0.946,0.938);
}
