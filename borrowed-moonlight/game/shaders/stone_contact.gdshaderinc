// All distances are in the receiving stone's own XZ plane, even inside a
// miniature. No decal can hang over a step, hole or the front of a riser.
#include "res://shaders/ember_imprint.gdshaderinc"
varying vec2 stone_xz;
uniform vec4 heat_edges = vec4(0.0); // incoming light from -x, -z, +x, +z

uniform vec4 paw_contact = vec4(0.0);
uniform float source_tint = 0.0; // water +1, flame -1, solid 0
uniform vec4 box_contact = vec4(0.0);
uniform vec4 contact_edges = vec4(0.0);
uniform vec4 pool_light = vec4(0.0); // xy direction, z signed intensity, w ripple

// Light under the vessel is confined to the foot. Only a solved ray
// lights the centre of another stone. Both survive occlusion by a riser.
// Every emitter can contribute, but edge glints always stop short of
// the receiver centre. A warm reflection can never impersonate a fire ray.
vec3 edge_glow(vec2 p, float wetness, vec2 position_xz) {
	vec4 d = max(vec4(0.0),vec4(0.5) + vec4(p,-p));
	vec4 sides = vec4(1.0) - smoothstep(vec4(0.02),vec4(0.56),d);
	float light = dot(sides*sides, heat_edges);
	float lip = dot(vec4(1.0)-smoothstep(vec4(.046),vec4(.082),d),heat_edges);
	float t = dot(position_xz,vec2(3.2,5.7));
	float flicker = 0.95 + .10*sin(6.2*wsf_moon_time + t) + .05*sin(9.3*wsf_moon_time-t*2.0);
	float streak = sin(dot(floor(position_xz*32.0),vec2(0.12,1.18)) + 2.2*wsf_moon_time);
	float reflection = light * (.116 + wetness*(.148+.177*smoothstep(.22,.93,streak)));
	return (vec3(1.0,.258,.032)*reflection + vec3(.22,.093,.025)*lip)*flicker;
}

vec3 reflected_light(vec2 p) {
	vec3 glow = vec3(0.0);
	if (abs(source_tint) > 0.5 && box_contact.w > 0.0) {
		float r = length(p - box_contact.xy) / max(0.02, box_contact.z);
		float skirt = smoothstep(0.65,0.98,r) * (1.0 - smoothstep(0.97, 1.28, r)) * box_contact.w;
		if (source_tint > 0.0) {
			float ripple = sin(21.0*r - 3.9*wsf_moon_time);
			glow = vec3(0.012, 0.26, 0.31) * (0.36 + 0.81 * smoothstep(0.62, 1.0, ripple)) * skirt;
		} else {
			glow = vec3(0.46, 0.089, 0.012) * skirt * (0.76 + 0.11*sin(wsf_moon_time*8.2+p.x*4.0));
		}
	}
	if (abs(pool_light.z) > 0.001) {
		float r = length(p);
		float pool = (1.0 - smoothstep(0.24, 0.54, r)) * abs(pool_light.z);
		float phase = dot(p, pool_light.xy);
		if (pool_light.z > 0.0) {
			float wave = sin(29.0 * r - 3.3 * wsf_moon_time * pool_light.w - 1.7*phase);
			glow += vec3(0.035, 0.54, 0.51) * pool * (0.45 + 0.88*smoothstep(0.80, 1.0, wave));
		} else {
			vec4 imprint = ember_imprint(p,pool_light.xy,wsf_moon_time);
			glow += (imprint.rgb + vec3(.14,.023,.003)*pool)*abs(pool_light.z);
		}
	}
	return glow;
}

vec3 settle_light(vec3 base_color, vec2 local_p) {
	vec4 dist_to_edge = max(vec4(0.0), vec4(0.5) + vec4(local_p, -local_p));
	vec4 side_shade = (vec4(1.0) - smoothstep(vec4(0.0), vec4(0.28), dist_to_edge)) * contact_edges;
	float occlusion = min(0.43, dot(side_shade, vec4(0.35)));
	if (box_contact.w > 0.0) {
		vec2 outside = abs(local_p - box_contact.xy) - vec2(box_contact.z * 0.80);
		float block_dist = length(max(outside, vec2(0.0))) - box_contact.z * 0.20;
		if (abs(source_tint) > 0.5) {
			block_dist = length(local_p - box_contact.xy) - box_contact.z * 0.78;
		}
		occlusion += (1.0 - smoothstep(-0.012, 0.155, block_dist)) * (0.51 + 0.25 * abs(source_tint)) * box_contact.w;
	}
	if (paw_contact.w > 0.0) {
		vec2 k = (local_p - paw_contact.xy) / max(0.02, paw_contact.z);
		float spread = length((k - vec2(0.0,0.045)) * vec2(0.91,1.21));
		float soles = length((vec2(abs(k.x),k.y) - vec2(0.137,0.1)) * vec2(1.0,0.82));
		occlusion += (0.61 * (1.0 - smoothstep(0.09,0.48,spread))
				+ 0.52 * (1.0 - smoothstep(0.04,0.19,soles)) * paw_contact.w) * paw_contact.w;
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
		if (pool_light.z < 0.0) {
			// Absorb the cool base under the seal; the veins are emissive.
			pigment = vec3(0.048,0.003,0.001);
			beam_power = abs(pool_light.z) * (1.0-smoothstep(0.34,0.46,length(local_p)));
		}
		result *= mix(vec3(1.0), 0.24 + 0.62*pigment, beam_power);
		result += (pigment * (0.56 + 0.14*facing_ray) + vec3(0.12*glimmer)) * beam_power;
	}
	return result * (vec3(1.0) - vec3(1.0,0.93,0.79) * min(occlusion,0.89));
}
