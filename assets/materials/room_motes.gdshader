shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Dust that is seen only while light falls on it. Each mote keeps to the box of its own
// transform: a shaft from room_shaft.gdshader, or the air round a lamp (COLOR.a = 1).

uniform float day = 1.0;
uniform float clock = 0.0;
uniform float gain = 1.0;

varying flat vec3 strength;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	bool lamp = COLOR.a > 0.5;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	// Metres a second, so motes in long and short boxes move alike.
	vec3 pace = vec3(sin(seed.w * 40.0), 0.5 * cos(seed.w * 91.0) - 0.25, cos(seed.w * 57.0)) * 0.016;
	vec3 sway = vec3(sin(clock * 0.31 + seed.w * 60.0), sin(clock * 0.23 + seed.w * 33.0), cos(clock * 0.27 + seed.w * 21.0)) * 0.03;
	vec3 p = fract(seed.xyz + (pace * clock + sway) / size);
	vec3 q = abs(p - 0.5) * 2.0;
	float shown;
	if (lamp) {
		float r = length(q);
		shown = (1.0 - smoothstep(0.6, 1.0, r)) / (1.0 + 9.0 * r * r);
	} else {
		shown = (1.0 - smoothstep(0.6, 0.95, q.x)) * (1.0 - smoothstep(0.6, 0.95, q.y)) * smoothstep(0.0, 0.08, p.z) * (1.0 - smoothstep(0.6, 1.0, p.z)) * day;
	}
	vec3 at = (MODEL_MATRIX * vec4(p - 0.5, 1.0)).xyz;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float far = -seen.z;
	float real = mix(0.0009, 0.0022, seed.w * seed.w);
	float pixel = 2.0 * far / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float drawn = max(real, pixel * 0.8);
	shown *= smoothstep(0.25, 0.7, far) * (1.0 - smoothstep(5.0, 9.0, far)) * min(real * real / (drawn * drawn) * 4.0, 1.0);
	strength = COLOR.rgb * shown * gain;
	VERTEX = shown > 0.002 && far > 0.0 ? seen + vec3(VERTEX.xy * 2.0 * drawn, 0.0) : vec3(0.0);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = strength * (1.0 - smoothstep(0.2, 1.0, r));
}
