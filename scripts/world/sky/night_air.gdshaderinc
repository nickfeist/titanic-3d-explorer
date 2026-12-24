// The faint natural glow of the night air, for the sky and for the sea that mirrors it.

const float NIGHT_MILKY_WAY = 0.017;

vec3 night_air(vec3 dir) {
	float altitude = max(dir.y, 0.0);
	vec3 above = vec3(0.0010, 0.0014, 0.0024);
	vec3 low = vec3(0.0085, 0.0110, 0.0135);
	return above + low * (0.55 * exp(-altitude * 5.0) + 0.45 * exp(-altitude * 22.0));
}
