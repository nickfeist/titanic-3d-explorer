// The moonless night of April 14, 1912.

vec3 hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Place stars on a spherical shell. Sample in 3D to avoid pinching at the poles.
vec3 stars(vec3 dir, float density) {
	vec3 p = dir * density;
	vec3 h = hash(floor(p));
	vec3 d = fract(p) - (0.22 + h * 0.56);
	float intensity = exp(-dot(d, d) * 39.0) * pow(h.x, 48.0);
	return mix(vec3(0.58, 0.75, 1.0), vec3(1.0, 0.86, 0.68), h.y) * intensity;
}

vec3 night_sky(vec3 dir, bool for_radiance) {
	float altitude = max(dir.y, 0.0);
	vec3 night = mix(vec3(0.001, 0.003, 0.012), vec3(0.026, 0.059, 0.123), exp(-altitude * 5.8));
	if (!for_radiance) {
		night += (stars(dir, 98.0) * 1.8 + stars(dir, 171.0) * 0.67) * smoothstep(0.014, 0.22, altitude);
	}
	return mix(vec3(0.003, 0.007, 0.017), night, smoothstep(-0.08, 0.0, dir.y));
}
