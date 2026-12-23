shader_type sky;

uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float night_mix = 0.0;
uniform float sun_azimuth;
uniform float sun_elevation;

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

void sky() {
	vec3 dir = EYEDIR;
	float altitude = max(dir.y, 0.0);
	// Reproject the photographed sun (u = 0.600, elevation 38 degrees)
	// onto the scene's lower sun while keeping the horizon and zenith fixed.
	float v = atan(altitude * tan(radians(38.0)) / tan(sun_elevation), length(dir.xz));
	float u = (atan(dir.x, dir.z) - sun_azimuth) / TAU + 0.600;
	vec3 day = texture(panorama, vec2(u, 0.5 - v / PI)).rgb;
	day = pow(max(day, vec3(0.0)), vec3(1.16)) * vec3(1.05, 1.12, 1.20);
	day *= mix(vec3(1.26, 0.96, 0.74), vec3(0.78, 0.98, 1.13), smoothstep(0.0, 0.46, altitude));
	// The directional light supplies direct sunlight. Keep the IBL free of hot pixels.
	day = min(day, vec3(AT_CUBEMAP_PASS ? 2.5 : 16.0));
	vec3 night = mix(vec3(0.001, 0.003, 0.012), vec3(0.026, 0.059, 0.123), exp(-altitude * 5.8));
	if (!AT_CUBEMAP_PASS && night_mix > 0.0) {
		night += (stars(dir, 98.0) * 1.8 + stars(dir, 171.0) * 0.67) * smoothstep(0.014, 0.22, altitude);
	}
	vec3 sea = mix(vec3(0.038, 0.076, 0.103), vec3(0.003, 0.007, 0.017), night_mix);
	COLOR = mix(sea, mix(day, night, night_mix), smoothstep(-0.08, 0.0, dir.y));
}
