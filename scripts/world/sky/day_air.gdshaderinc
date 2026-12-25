// Clear air by day, for the sky and for the haze over the sea.

uniform sampler2D air : filter_linear, repeat_disable;
uniform vec3 to_sun = vec3(0.668, 0.407, 0.623);

const float AIR_GAIN = 1.55;

float sky_reach(float y, float height) {
	return 2.0 * height / (y + sqrt(y * y + 2.0 * height / 6371000.0));
}

vec3 clear_air(vec3 dir) {
	vec2 flat_dir = normalize(dir.xz + vec2(1e-6));
	float turn = acos(clamp(dot(flat_dir, normalize(to_sun.xz)), -1.0, 1.0)) / PI;
	float lift = asin(clamp(dir.y, 0.0, 1.0)) / (0.5 * PI);
	vec2 uv = vec2(turn, 1.0 - sqrt(lift));
	return textureLod(air, (uv * 255.0 + 0.5) / 256.0, 0.0).rgb * AIR_GAIN;
}

// Haze has the colour of the air at the horizon, a little evened out.
vec3 haze_color(vec3 dir) {
	return clear_air(normalize(vec3(dir.x, 0.022 * length(dir.xz), dir.z))) * vec3(0.93, 0.87, 0.87);
}
