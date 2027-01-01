shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled;

// A unit box encloses a diffuse shaft. Local Y runs from source to receiver.
// Integrate along the orthographic camera ray so an end-on view stays soft.
uniform vec4 tint : source_color = vec4(0.38, 0.92, 0.89, 0.26);
uniform bool open_end = false;
// Board-space blocker transformed into local shaft coordinates. The
// default accepts the whole box, including mirrors and transient flashes.
uniform vec4 stop_plane = vec4(0.0, 0.0, 0.0, 1.0);
// Only the incoming shaft receives this envelope. X = crest,
// Y = pooled light, Z = intensity (+water, -fire), W = shaft opacity.
uniform vec4 meeting = vec4(0.0);
#include "res://shaders/beam_volume.gdshaderinc"
global uniform float wsf_moon_time;

void fragment() {
	float span = lit_path(SCREEN_UV, VERTEX.z, INV_PROJECTION_MATRIX);
	bool fire = tint.r > 1.5 * tint.b && meeting.z == 0.0 && !open_end;
	float scatter = 0.0;
	float spray = 0.0;
	float cooled = 0.0;
	float pair = abs(meeting.z);
	float travelling = smoothstep(0.0, 0.13, meeting.x);
	// Extra samples for the moving contact.
	int taps = pair > 0.0 ? 10 : 7;
	float step_size = span / float(taps);
	for (int i = 0; i < taps; i++) {
		vec3 p = entry + ray * ((float(i) + 0.5) * step_size);
		// Above open water, soften the whole lower half of the volume.
		float axial = smoothstep(-0.5, open_end ? -0.34 : -0.24, p.y)
				* (1.0 - smoothstep(open_end ? -0.16 : 0.39, 0.5, p.y));
		axial *= clamp(24.0 * (stop_plane.w - dot(p, stop_plane.xyz)), 0.0, 1.0);
		float radius = length(p.xz) * (1.24 + p.y * 0.18);
		float cloud = axial * (1.0 - smoothstep(0.03, 0.5, radius));
		// Fine variations run down the beam, never sideways over an edge.
		float filament = sin(dot(p.xz, vec2(28.0, 11.0)) + p.y * 4.4 - wsf_moon_time * 1.21);
		if (fire) {
			// A dim central shaft with hot filaments at the margins.
			float filament_edge = 1.0 - smoothstep(.014,.055,abs(radius-.316-.017*filament));
			cloud = .59*cloud + axial*(.22+.62*smoothstep(-.38,.87,filament))*filament_edge;
		} else {
			cloud *= 0.97 + 0.065 * filament;
		}
		scatter += cloud;
		if (pair > 0.0) {
			// Water descends the cool shaft and rises through the warm
			// one. Integrate its broad front inside the existing volume.
			float distance_from_front = 0.5 + sign(meeting.z) * p.y - meeting.x;
			float crest = 1.0 - smoothstep(0.0, 0.29, abs(distance_from_front));
			float sunken = meeting.y * smoothstep(-0.3, 0.4, p.y);
			spray += cloud * max(crest * travelling, sunken);
			cooled += cloud * travelling * (1.0 - smoothstep(-0.2, 0.12, distance_from_front));
		}
	}
	// Optical depth, compensated for foreshortening on long throws.
	float column = scatter * step_size * clamp(1.0 / local_speed, 0.78, 1.42);
	float density = 1.0 - exp(-2.5 * column);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.077 * density);
	ALPHA = tint.a * density * (open_end ? 1.0 : (fire ? 0.99 : 0.80));
	if (pair > 0.0) {
		float light = spray / max(0.001, scatter);
		float wet = meeting.z < 0.0 ? cooled / max(0.001, scatter) : 0.0;
		vec3 mist = mix(ALBEDO, vec3(0.055, 0.83, 0.79), wet);
		ALBEDO = mix(mist, vec3(0.82, 1.0, 0.97), 0.44 * light * pair);
		ALPHA *= meeting.w;
		ALPHA += density * pair * (0.094 + 0.26 * light);
	}
}
