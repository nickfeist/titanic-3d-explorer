shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D sea : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night_mix = 0.0;
uniform bool wake_enabled = true;
varying vec3 world_pos;
varying vec2 swell_slope;

void vertex() {
	// Concentrate tessellation near the hull, keeping a continuous far horizon.
	vec2 uv = UV * 2.0 - 1.0;
	VERTEX.xz *= 0.11 + 0.89 * pow(abs(uv), vec2(4.0));
	// Round the outer edge into a camera-centred horizon in every orbit view.
	float ring = max(abs(uv.x), abs(uv.y));
	if (ring > 0.76) {
		vec2 center = CAMERA_POSITION_WORLD.xz - MODEL_MATRIX[3].xz;
		VERTEX.xz = mix(VERTEX.xz, center + normalize(VERTEX.xz) * 2250.0, smoothstep(0.76, 1.0, ring));
	}
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float calm = mix(1.0, 0.18, night_mix);
	float fade = 1.0 - smoothstep(180.0, 520.0, length(p));
	vec3 kx = vec3(0.20, 0.35, -0.13);
	vec3 kz = vec3(0.12, -0.14, 0.29);
	vec3 phase = kx * p.x + kz * p.y - TIME * vec3(1.51, 1.92, 1.76);
	vec3 amplitude = vec3(0.16, 0.078, 0.056) * calm * fade;
	vec3 slope = cos(phase) * amplitude;
	swell_slope = vec2(dot(slope, kx), dot(slope, kz));
	VERTEX.y += dot(sin(phase), amplitude);
	VERTEX.xz -= swell_slope * 1.38;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ship_foam(vec2 p, vec2 flow, float t) {
	// Taper the wash to the stem and stern. Break the side waves into
	// irregular patches, with stronger turbulence behind the propellers.
	float aft = p.y + 134.5;
	float x = abs(p.x);
	float beam = 14.15 * (1.0 - pow(clamp(abs(p.y) / 134.5, 0.0, 1.0), p.y < 0.0 ? 2.8 : 5.5));
	float dist = x - beam + 2.0 * flow.x;
	float shoulder = exp(-abs(dist - 0.6) * 0.46);
	float breaker = exp(-abs(x - aft * 0.43 + flow.y * 4.0) * 0.54) * exp(-max(aft, 0.0) * 0.014);
	float side = (shoulder * (0.47 + 0.57 * exp(-abs(aft) * 0.019)) + breaker)
			* smoothstep(-4.0, 2.0, aft) * (1.0 - smoothstep(244.0, 270.0, aft));
	float run = max(0.0, p.y - 113.0);
	float trail = exp(-x * x / pow(8.0 + run * 0.16, 2.0)) * exp(-run * 0.007) * smoothstep(0.0, 19.0, run);
	vec2 wake_uv = (p - vec2(0.0, t * 4.6)) * vec2(0.031, 0.018) + flow * 0.045;
	vec2 bubbles = texture(sea, wake_uv).ba;
	float turbulence = (bubbles.x * 0.6 + bubbles.y * 0.4);
	return smoothstep(0.48, 0.97, turbulence + min(1.0, side + trail) * 0.36)
		* clamp(side + trail, 0.0, 1.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME * 0.85;
	float dist = length(p - CAMERA_POSITION_WORLD.xz);
	vec2 swell = texture(sea, p / 68.0 - t * vec2(0.016, 0.009)).rg - 0.5;
	vec2 chop = texture(sea, p.yx / 17.0 - t * vec2(0.016, 0.039)).gr - 0.5;
	vec2 ripple = texture(sea, p / 4.5 + t * vec2(-0.071, 0.026)).rg - 0.5;
	vec2 slope = swell_slope + (swell * 0.73 + chop * 0.56 + ripple * 0.38)
		* mix(1.0, 0.31, night_mix) * mix(1.0, 0.24, smoothstep(150.0, 1100.0, dist));
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-slope.x, 1.0, -slope.y));
	float foam = 0.0;
	if (wake_enabled) {
		foam = ship_foam(p, swell + chop, t) * mix(1.0, 0.34, night_mix);
	}
	vec3 deep = mix(vec3(0.004, 0.037, 0.066), vec3(0.002, 0.009, 0.019), night_mix);
	vec3 wash = mix(deep, vec3(0.016, 0.19, 0.20), sqrt(foam));
	// Screen-space reflections lose the windows as they leave the frame.
	// Project the promenade onto the waves and break its glints up with the swell.
	if (wake_enabled && night_mix > 0.0) {
		vec3 ray = reflect(-VIEW, NORMAL);
		ray = mat3(INV_VIEW_MATRIX) * ray;
		float toward = -ray.x * sign(p.x);
		float travel = max(abs(p.x) - 13.4, 0.0) / max(toward, 0.01);
		float z = p.y + ray.z * travel;
		float height = travel * ray.y;
		float visible = smoothstep(0.1, 0.42, toward) * (1.0 - smoothstep(73.0, 85.0, abs(z)));
		float belt = exp(-abs(height - 15.4) * 0.47);
		float streak = pow(0.5 + 0.5 * cos(0.62832 * (z + 69.0)), 3.0);
		EMISSION = vec3(0.295, 0.135, 0.044) * night_mix * visible * belt * (0.15 + streak * (0.66 + 0.34 * cos(z * 0.14)));
	}
	ALBEDO = mix(wash, vec3(0.72, 0.84, 0.85), foam);
	ROUGHNESS = mix(mix(0.21, 0.115, night_mix), 0.75, foam);
	SPECULAR = 0.42;
}
