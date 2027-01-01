shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

global uniform float wsf_moon_time;
global uniform vec4 wsf_moon_field;
varying float heat;

void vertex() {
	// Keep the orbit inside this stone's bevel. The particles emerge
	// from the broken ring rather than travelling up the incoming ray.
	float id = INSTANCE_CUSTOM.x;
	float seed = dot(MODEL_MATRIX[3].xz, vec2(0.29, 0.41));
	float age = fract(wsf_moon_time * 0.94 + id + seed);
	float angle = 6.28318*id + seed + age * 0.54;
	float radius = 0.31 + 0.026 * sin(7.0 * age);
	vec3 spark = vec3(radius*cos(angle), 0.035 + age*(0.22+0.29*id), radius*sin(angle));
	vec2 corner = VERTEX.xy;
	float scale = sin(3.14159*age) * INSTANCE_CUSTOM.y * wsf_moon_field.w;
	VERTEX = spark + (transpose(mat3(MODELVIEW_MATRIX))*vec3(corner*vec2(0.035,0.063),0.0))*scale;
	heat = 1.0-age;
}

void fragment() {
	vec3 tint = mix(vec3(1.0,0.24,0.06),vec3(1.0,0.96,0.50), heat);
	ALBEDO = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2)) * 1.36;
}
