// All distances are in the receiving stone's own XZ plane, even inside a
// miniature. No decal can hang over a step, hole or the front of a riser.
varying vec2 stone_xz;
uniform vec4 paw_contact = vec4(0.0);
uniform vec4 box_contact = vec4(0.0);
uniform vec4 contact_edges = vec4(0.0);
uniform vec4 pool_light = vec4(0.0); // xy direction, z signed intensity, w ripple

vec3 settle_light(vec3 base_color, vec2 local_p) {
	vec4 dist_to_edge = max(vec4(0.0), vec4(0.5) + vec4(local_p, -local_p));
	vec4 side_shade = (vec4(1.0) - smoothstep(vec4(0.0), vec4(0.28), dist_to_edge)) * contact_edges;
	float occlusion = min(0.43, dot(side_shade, vec4(0.35)));
	if (box_contact.w > 0.0) {
		vec2 outside = abs(local_p - box_contact.xy) - vec2(box_contact.z * 0.80);
		float block_dist = length(max(outside, vec2(0.0))) - box_contact.z * 0.20;
		occlusion += (1.0 - smoothstep(-0.012, 0.155, block_dist)) * 0.51 * box_contact.w;
	}
	if (paw_contact.w > 0.0) {
		vec2 k = (local_p - paw_contact.xy) / max(0.02, paw_contact.z);
		float spread = length((k - vec2(0.0,0.045)) * vec2(0.91,1.21));
		float soles = length((vec2(abs(k.x),k.y) - vec2(0.137,0.1)) * vec2(1.0,0.82));
		occlusion += (0.38 * (1.0 - smoothstep(0.04,0.50,spread))
				+ 0.41 * (1.0 - smoothstep(0.04,0.18,soles)) * paw_contact.w) * paw_contact.w;
	}
	// Light belongs to this stone. Retain the underlying mineral veins,
	// bevel, moonlight and cast shadows instead of outlining a square.
	vec3 result = base_color;
	if (abs(pool_light.z) > 0.001) {
		vec2 offset = local_p * 2.0;
		float facing_ray = dot(offset,pool_light.xy);
		float lateral = dot(offset,vec2(-pool_light.y,pool_light.x));
		float radial = dot(offset,offset) * 0.58 + pow(abs(lateral),3.0) * 0.24;
		float pool = (1.0 - smoothstep(0.25,1.15,radial)) * (0.85 + 0.14 * facing_ray);
		float ripple = sin(9.0*facing_ray + 2.2*lateral*lateral - wsf_moon_time * 2.0);
		float glimmer = smoothstep(0.77,1.0,ripple) * pool_light.w;
		vec3 pigment = pool_light.z > 0.0 ? vec3(0.008,0.86,0.80) : vec3(1.0,0.26,0.045);
		float beam_power = abs(pool_light.z) * pool;
		result *= mix(vec3(1.0), 0.24 + 0.62*pigment, beam_power);
		result += (pigment * (0.56 + 0.14*facing_ray) + vec3(0.12*glimmer)) * beam_power;
	}
	return result * (vec3(1.0) - vec3(1.0,0.93,0.79) * min(occlusion,0.76));
}
