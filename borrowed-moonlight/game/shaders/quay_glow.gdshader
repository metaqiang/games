shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, skip_vertex_transform;

uniform float relit = 0.0;
uniform bool outer_quay = false;

// All panes share one batch of small, camera-facing glows. The haze sits
// a little in front of the panes, so a wall can still hide a distant lamp.
void vertex() {
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX,1.0)).xyz;
	VERTEX += vec3(UV, 0.6) * COLOR.a * 2.0;
}

void fragment() {
	float falloff = clamp(1.0 - length(UV), 0.0, 1.0);
	float fade = smoothstep(0.02,0.20,SCREEN_UV.y) * (1.0 - smoothstep(0.74,0.98,SCREEN_UV.y));
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float answer = smoothstep(SCREEN_UV.x * 0.54, SCREEN_UV.x * 0.54 + 0.46, relit);
	float radiance = outer_quay ? mix(0.10, 0.60, answer) : 0.24 + 0.36 * answer;
	ALPHA = falloff * falloff * falloff * radiance * fade;
}
