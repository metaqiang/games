shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, blend_mix, depth_draw_never;

// Resolve only the view behind the actual panes. The trading desk, its
// controls and the window frames stay sharp even during the move-in.
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D distances : hint_depth_texture, filter_nearest, repeat_disable;
uniform float seconds = 0.;
uniform float morning = 0.;
uniform float voltage = 1.;
uniform float storm = 0.;
uniform bool forward_plus = false;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x+q.y)*q.z);
}

// XY is the local refraction normal. Z and W encode the bright lower
// caustic and the dark upper meniscus. Rain adheres to world-space glass.
vec4 bead(vec2 q) {
	float r2 = dot(q,q);
	float shape = 1.-smoothstep(.52,1.3,r2);
	float hot = max(0.,1.-dot(q+vec2(.23,.46),q+vec2(.23,.46))*3.1);
	float edge = smoothstep(.25,.74,r2);
	float upper = max(q.y,0.);
	return vec4(q,hot*hot+.36*edge*upper,.26+upper*.53)*shape;
}

vec4 dew(vec2 p) {
	vec2 cell = floor(p);
	float seed = hash21(cell+82.7);
	vec2 offset = vec2(hash21(cell),hash21(cell-21.));
	vec2 q = fract(p)-.18-.64*offset;
	q.y *= .70+.27*offset.x;
	vec4 body = bead(q/(.049+.098*offset.x));
	return body*smoothstep(.62,.94,seed);
}

vec4 runoff(vec2 p) {
	float track = floor(p.x);
	float rate = hash21(vec2(track,248.));
	// Gravity alternates between hanging, accelerated runs and a stall.
	float t = rate*17. + seconds*(.052+rate*rate*.277)*(1.+.48*storm);
	float y = p.y + t + .066*sin(13.*t);
	float wet = smoothstep(.19-.09*storm,.71-.14*storm,hash21(vec2(track,floor(y))));
	float x = fract(p.x) - (.19+.62*rate) + sin(7.*p.y + track)*.053 + sin(31.*p.y + track)*.011;
	float h = fract(y)-.044;
	float width = .063+.047*rate;
	vec4 head = bead(vec2(x,h*5.36)/width);
	float tail = smoothstep(-.002,.03,h)*(1.-smoothstep(.03,.54,h));
	float normal = x/(width*(.28+.32*tail));
	float film = (1.-smoothstep(.42,1.33,abs(normal))) * tail;
	return (head+vec4(normal*.71,0.,.188+normal*.141,.18)*film)*wet;
}

// Two interlaced aperture rings. Accumulate intensities rather than sRGB
// values so distant office lights spread into luminous disks. Reverse-Z
// rejection keeps bright foreground objects from smearing onto the glass.
vec3 defocus(vec2 uv, vec2 radius, float z, vec2 fallback) {
	vec3 center = texture(scene,fallback).rgb;
	vec3 sum = center*center;
	float weight = 1.;
	vec2 spoke = vec2(1.,0.);
	mat2 turn = mat2(vec2(.8660254,.5),vec2(-.5,.8660254));
	for (int i=0;i<12;i++) {
		float ring = i%2==0 ? .92 : .45;
		vec2 at = uv+spoke*radius*ring;
		vec3 c = texture(scene,at).rgb;
		float d_sample = texture(distances,at).r;
		float valid = forward_plus ? step(d_sample,z*.998) : step(z*1.002,d_sample);
		sum += c*c*valid;
		weight += valid;
		spoke = turn*spoke;
	}
	return sqrt(sum/weight);
}

void fragment() {
	vec3 ink;
	float strength = 1.;
	if (UV2.x>.5) {
		// Diffused aviation beacons are composited after the city.
		float d = length(UV-.5)*2.;
		float light = .11+.89*smoothstep(.49,.86,sin(UV2.y + seconds * 2.4));
		ink = vec3(.78,.16,.09);
		strength = light*(1.-morning*.91)*(.66*(1.-smoothstep(.09,.33,d))+.36*exp(-3.8*d));
		ALBEDO = OUTPUT_IS_SRGB ? ink : pow(ink,vec3(2.2))*1.6;
	} else {
		vec2 p = world_pos.xy;
		vec4 drops = runoff(p*vec2(5.6,.93))+.79*runoff(p*vec2(11.35,1.76)+vec2(7.3,.25));
		drops += .64*dew(p*vec2(9.3,9.3))+.33*dew(16.*p-2.36);
		drops *= 1.-morning*.91;
		vec2 scale = vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.);
		vec2 shift = drops.xy * scale * .0075;
		float radius = .0033*(1.-.28*min(length(drops.xy),1.));
		// In Forward+, hint_screen_texture is already linear HDR; do not re-apply pow(2.2).
		ink = defocus(SCREEN_UV+shift,scale*radius,FRAGCOORD.z,SCREEN_UV);
		ink *= 1.-min(.57,drops.w);
		float light = smoothstep(.015,.22,max(ink.b,ink.r));
		vec3 cool_caustic = vec3(.144,.208,.273)*drops.z*(.61+.51*light);
		vec2 delta=(p-vec2(1.74,1.08))*vec2(.77,1.12);
		float amber=voltage*smoothstep(.13,1.12,p.x)*exp(-dot(delta,delta));
		vec3 warm_caustic = vec3(.128,.057,.012)*amber*(drops.z+.36*max(drops.x,0.));
		vec3 added = cool_caustic + warm_caustic;
		ALBEDO = OUTPUT_IS_SRGB ? (ink + added) : (ink + pow(max(added, vec3(0.)), vec3(2.2)));
	}
	ALPHA = strength;
}
