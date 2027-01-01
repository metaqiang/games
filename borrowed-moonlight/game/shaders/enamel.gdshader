shader_type spatial;
render_mode unshaded, cull_back;

global uniform float wsf_moon_time;
uniform bool water = false;
uniform float quench_t : hint_range(0.0, 1.0) = 0.0;
varying vec3 local_point;
varying float breath;

void vertex() {
	local_point = VERTEX;
	float offset = dot(MODEL_MATRIX[3].xz, vec2(2.41, 3.73));
	float time = 3.28 * wsf_moon_time + offset;
	breath = 0.65 * sin(time) + 0.35 * sin(1.73 * time + 0.51);
	if (!water && UV2.x > 3.5) {
		// Only the tips bend. The height of the receiving point stays fixed.
		float bend = smoothstep(0.43, 1.0, VERTEX.y);
		// Give a high camera a view between the tongues. Foot and tip
		// stay close to the true shaft, even while turning the deck.
		vec2 across = vec2(MODELVIEW_MATRIX[0].x, MODELVIEW_MATRIX[2].x);
		across /= max(length(across), 0.0001);
		vec2 away = vec2(across.y, -across.x);
		mat2 flame_basis = mat2(across, -away);
		VERTEX.xz = flame_basis * VERTEX.xz;
		NORMAL.xz = flame_basis * NORMAL.xz;
		VERTEX.xz += away * 0.118 * bend;
		float flicker = time*2.7 + local_point.x*10.0 - local_point.y*5.3;
		VERTEX.xz += across * bend * (0.062*breath + 0.069*sin(flicker));
		VERTEX.y += bend * (0.077*sin(flicker*1.3) + 0.052*breath);
		VERTEX.y = mix(VERTEX.y, 0.31, smoothstep(0.0, 0.47, quench_t));
		if (UV2.x > 6.5) {
			float seed = UV2.x - 7.0;
			float life = fract(0.31*seed + time*(0.32+0.032*seed));
			float spread = sin(seed*4.1 + 2.0*life + offset);
			VERTEX *= sin(life*3.14159)*(1.0-smoothstep(0.0,0.24,quench_t));
			VERTEX.xz += across*(0.27*spread + 0.08*cos(time+seed));
			VERTEX.y += 0.51 + 0.59*life;
		}
	}
}

void fragment() {
	float finish = UV2.x;
	float cut = UV2.y;
	// Quantise pigment in model space rather than at screen resolution.
	// Silhouettes retain full coverage, even on a moving staircase.
	vec3 chip = (floor(local_point*30.0)+0.5)/30.0;
	float h = chip.y;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float key = clamp(dot(NORMAL, vec3(-0.63, 0.59, 0.50)), 0.0, 1.0);
	vec3 ink;
	if (finish < 2.5) {
		// Blue-black iron, tarnished brass, then the thin polished lip.
		float polish = floor(key*4.9)*.25;
		vec3 bronze = mix(vec3(0.19,0.104,0.087),vec3(.94,.61,.28),polish);
		ink = mix(vec3(.055,.078,.115),vec3(.233,.256,.285),polish);
		if (finish > .5) {
			ink = bronze * (finish > 1.5 ? 1.10 : .76);
		}
		float reflected = smoothstep(water ? .076 : .19, water ? .21 : .37, local_point.y);
		float patina = smoothstep(.76,.87,sin(chip.x*15.0+chip.z*7.0+cut));
		ink *= 1.0 - .23*patina;
		ink += (water ? vec3(.018,.27,.28) : vec3(.33,.089,.014)) * reflected;
		ink += vec3(.32,.365,.39)*step(.79,edge) * (1.0-.68*reflected);
		ink += vec3(.39,.37,.27)*step(.76,key)*step(1.5,finish);
		ink *= .71+.29*smoothstep(.018,.115,h);
	} else if (water) {
		float depth = length(chip.xz);
		float flash = smoothstep(0.75, 0.97, key + 0.13 * cut);
		float top = smoothstep(0.64, 1.0, h);
		float facet = 0.10 + floor(key * 5.0)*0.11 + cut * 0.28 + 0.32 * top;
		ink = mix(vec3(0.015, 0.156, 0.279), vec3(0.17, 0.948, 0.895), facet);
		// An inner, inverted cut travels up from the dark seat to the crown.
		float heart = 1.0 - smoothstep(0.049, 0.078, abs(h - 0.47 - 0.47 * depth));
		float silver = smoothstep(0.67, 0.91, edge) + top + flash * 0.61;
		ink += vec3(0.21, 0.30, 0.36) * heart * (0.43 + cut);
		ink += vec3(0.51, 0.33, 0.29) * silver;
		float caustic = sin(27.0*h + 4.0*wsf_moon_time + 1.9*sin(13.0*chip.x+7.0*chip.z));
		ink += vec3(0.18,0.34,0.31) * smoothstep(0.71,1.0,caustic) * (1.0-top);
		ink += vec3(0.48, 0.68, 0.60) * smoothstep(0.16, 0.27, h) * (1.0 - smoothstep(0.20, 0.34, h));
	} else {
		// Hot core, translucent-looking amber mantle and cooler vermilion rim.
		float fold = sin(16.0*chip.x + 2.7*sin(6.5*h-3.7*wsf_moon_time) - 7.3*wsf_moon_time);
		float hot = 0.97 - 0.69*smoothstep(0.36,1.0,h) - 0.47*edge;
		hot += 0.098*fold + 0.06*breath - 0.41*length(chip.xz);
		if (finish < 3.5) {
			hot = 0.62 - 1.3*length(local_point.xz) + 0.21*cut + 0.14*fold;
		}
		if (finish > 6.5) {
			hot = 0.59 + 0.13*breath;
		}
		// Vermilion shell, amber tongues and a narrow ivory wick.
		hot = floor(hot * 8.0 + 0.34*cut) * 0.125;
		ink = mix(vec3(.73,.108,.044),vec3(.995,.284,.042),step(.12,hot));
		ink = mix(ink,vec3(1.0,.54,.071),step(.36,hot));
		ink = mix(ink,vec3(1.0,.78,.244),step(.49,hot));
		ink = mix(ink,vec3(1.0,.951,.63),step(.62,hot));
		ink += vec3(.35,.23,.13)*step(.74,hot);
	}
	// These pigments are specified in display space. Compatibility writes
	// them directly, while Forward+ and Mobile use a linear framebuffer.
	if (quench_t > 0.0) {
		float cool = smoothstep(0.03, 0.49, quench_t);
		vec3 quenched = vec3(0.22, 0.43, 0.49) + vec3(0.36, 0.46, 0.46) * (0.55*key + 0.45*edge);
		ink = mix(ink, quenched, cool * (finish < 2.5 ? 0.46 : 1.0));
	}
	ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink, vec3(2.2));
}
