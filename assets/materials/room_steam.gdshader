shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// A wisp from the drain cock of a water gauge, on one upright quad that turns to the eye.

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float clock = 0.0;
uniform vec3 light = vec3(0.30, 0.235, 0.16);

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 to = normalize(CAMERA_POSITION_WORLD.xz - origin.xz + vec2(1e-5));
	vec3 side = vec3(to.y, 0.0, -to.x);
	vec3 at = origin + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float bend = 0.10 * up * sin(clock * 0.8 + up * 4.0) + 0.06 * up * sin(clock * 1.7 - up * 9.0);
	float width = mix(0.05, 0.40, pow(up, 0.8));
	float across = (UV.x - 0.5 - bend) / width;
	float a = texture(noise, vec2(across * 0.16 + 0.3, up * 0.35 - clock * 0.23)).r;
	float b = texture(noise, vec2(across * 0.3 + 0.7, up * 0.8 - clock * 0.41)).r;
	float body = smoothstep(0.34, 0.75, a * 0.6 + b * 0.4);
	ALBEDO = light;
	ALPHA = exp(-across * across * 3.0) * body * smoothstep(0.0, 0.05, up) * pow(1.0 - up, 1.4) * 0.34;
}
