// The faint natural glow of the night air, for the sky and for the sea that mirrors it.

const float NIGHT_MILKY_WAY = 0.022;

vec3 night_air(vec3 dir) {
	float altitude = max(dir.y, 0.0);
	vec3 above = vec3(0.0013, 0.0021, 0.0040);
	vec3 low = vec3(0.0110, 0.0155, 0.0200);
	return above + low * (0.55 * exp(-altitude * 5.0) + 0.45 * exp(-altitude * 22.0));
}
