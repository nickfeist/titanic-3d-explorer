shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// A wisp from the drain cock of a water gauge, on one upright quad that turns to the eye.

uniform float clock = 0.0;
uniform vec3 light = vec3(0.30, 0.235, 0.16);

float dot_of(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

float cloud(vec2 p) {
	vec2 c = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), p - c);
	return mix(mix(dot_of(c), dot_of(c + vec2(1.0, 0.0)), f.x), mix(dot_of(c + vec2(0.0, 1.0)), dot_of(c + 1.0), f.x), f.y);
}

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
	float a = cloud(vec2(across * 1.4 + 3.0, up * 3.5 - mod(clock, 900.0) * 1.7));
	float b = cloud(vec2(across * 2.9 + 9.0, up * 9.0 - mod(clock, 900.0) * 3.6));
	float body = smoothstep(0.2, 0.85, a * 0.65 + b * 0.35);
	ALBEDO = light;
	ALPHA = exp(-across * across * 3.0) * body * smoothstep(0.0, 0.05, up) * pow(1.0 - up, 1.4) * 0.42;
}
