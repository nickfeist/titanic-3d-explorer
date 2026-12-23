shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform float night_mix;
varying float age;
varying vec2 offset;

void vertex() {
	// Stagger particles along an accelerating plume trailing aft. Expand
	// in view space so thin wisps stay visible from above the ship too.
	float seed = float(INSTANCE_ID) * 0.618034 + MODEL_MATRIX[3].z * 0.117;
	age = fract(TIME / 14.0 + float(INSTANCE_ID) / 48.0 + MODEL_MATRIX[3].z * 0.013);
	offset = vec2(seed, seed * 2.17);
	vec3 drift = vec3(3.4 * sin(seed * 72.0) * age - 11.0 * age,
		16.0 * sqrt(age) + 3.0 * sin(9.3 * seed) * age, 115.0 * age);
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + drift, 1.0)).xyz;
	VERTEX = center + VERTEX * (6.5 + 25.0 * sqrt(age));
	MODELVIEW_MATRIX = mat4(1.0);
}

void fragment() {
	vec2 p = UV - 0.5;
	vec2 flow = texture(turbulence, UV * 0.36 + offset + age * 0.3).ba;
	float shape = 1.0 - smoothstep(0.03, 0.47, length(p) + (flow.x - 0.5) * 0.36);
	float opacity = 0.147 * (1.0 - age) * (1.0 - age) * smoothstep(0.0, 0.045, age);
	ALBEDO = mix(vec3(0.043, 0.039, 0.035), vec3(0.003, 0.005, 0.011), night_mix);
	ALPHA = shape * opacity * (0.3 + 1.4 * flow.y);
}
