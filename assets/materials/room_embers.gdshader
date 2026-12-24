shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Embers that fall out when a stoker works the fire. INSTANCE_CUSTOM is a seed, and COLOR.r
// the number of the furnace. Each door's age counts seconds since its fire was stirred.

uniform float ages[6];

varying flat vec3 strength;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float age = ages[int(COLOR.r * 10.0 + 0.5)] - seed.x * 0.5;
	float life = 0.55 + 0.75 * seed.y;
	float left = 1.0 - age / life;
	vec3 out_way = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * (seed.z - 0.5) * 0.36;
	at += out_way * (0.25 + 0.7 * seed.w) * age + vec3((seed.x - 0.5) * 0.3 * age, (0.3 + seed.z * 0.7) * age - 2.6 * age * age, 0.0);
	bool on = age > 0.0 && left > 0.0 && at.y > 0.01;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float pixel = 2.0 * -seen.z / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float size = max(0.0028 + 0.002 * seed.w, pixel * 0.9);
	strength = mix(vec3(0.7, 0.09, 0.01), vec3(2.6, 1.05, 0.28), clamp(left, 0.0, 1.0)) * clamp(left * 2.0, 0.0, 1.0);
	VERTEX = on && seen.z < -0.2 ? seen + vec3(VERTEX.xy * 2.0 * size, 0.0) : vec3(0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	ALBEDO = strength * (1.0 - smoothstep(0.3, 1.0, length(UV - 0.5) * 2.0));
}
