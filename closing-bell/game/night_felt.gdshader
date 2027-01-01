shader_type spatial;
render_mode cull_disabled;
varying vec3 local_p;
void vertex() { local_p = VERTEX; }

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float mottling(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
			mix(hash21(i+vec2(0,1)),hash21(i+1.),f.x),f.y);
}

void fragment() {
	vec2 p = local_p.xz;
	float nap = sin(p.x*208.+p.y*3.)*sin(p.y*240.);
	float thread = hash21(floor(p*414.))-.5;
	float patches = mottling(p*vec2(3.9,5.5))*.72 + mottling(p*19.)*.28;
	// Polished tracks in front of the terminal, and dust trapped in the binding.
	float worn = 1.-smoothstep(.31,1.42,length((p-vec2(0.,.71))*vec2(.59,1.32))+.6*patches);
	float edge = min(2.265-abs(p.x),1.26-abs(p.y));
	float dust = (1.-smoothstep(.0,.29,edge))*(.16+.74*patches);
	// A broken cup ring between the bell and the slips.
	float radius = length(p-vec2(1.06,.305))+.007*(patches+thread*.25);
	float ring = (1.-smoothstep(.001,.011,abs(radius-.154)))*smoothstep(.25,.68,patches);
	float oil = smoothstep(.55,.83,patches)*worn;
	vec3 wool = vec3(.077,.173,.131)*(.81+.35*patches+.12*nap+.27*thread);
	wool *= 1.-.24*worn-.25*oil-.34*ring;
	wool += vec3(.063,.053,.041)*dust;
	ALBEDO = wool;
	EMISSION = wool*.018;
	ROUGHNESS = clamp(.94-.28*worn-.16*oil-.13*ring+.07*thread,.42,1.);
	SPECULAR = .16+.08*worn;
}
