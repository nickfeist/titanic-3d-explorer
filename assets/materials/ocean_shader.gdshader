shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.015, 0.055, 0.115);
uniform vec3 shallow_color : source_color = vec3(0.035, 0.135, 0.215);
uniform vec3 night_deep_color : source_color = vec3(0.004, 0.010, 0.025);
uniform vec3 foam_color : source_color = vec3(0.84, 0.90, 0.94);
uniform float night_mix : hint_range(0.0, 1.0) = 0.0;
uniform float wave_amp : hint_range(0.0, 1.0) = 0.32;
uniform float wave_speed : hint_range(0.0, 2.0) = 0.65;
uniform float wake_enabled : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_pos;

float wave_height(vec2 p, float t) {
	float h = 0.0;
	h += sin(p.x * 0.11 + p.y * 0.07 + t * 1.15) * 0.45;
	h += sin(p.x * -0.08 + p.y * 0.15 + t * 0.92) * 0.32;
	h += sin(p.x * 0.27 + p.y * -0.21 + t * 1.65) * 0.14;
	h += cos(p.x * 0.53 + p.y * 0.47 - t * 2.10) * 0.07;
	return h;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float calm = mix(1.0, 0.18, night_mix);
	float t = TIME * wave_speed;
	float h = wave_height(wp.xz, t) * wave_amp * calm;
	VERTEX.y += h;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float calm = mix(1.0, 0.22, night_mix);
	float t = TIME * wave_speed;
	vec2 p = world_pos.xz;
	float eps = 0.35;
	float h0 = wave_height(p, t);
	float hx = wave_height(p + vec2(eps, 0.0), t);
	float hz = wave_height(p + vec2(0.0, eps), t);

	// Distance-attenuated micro-ripples (eliminates far-horizon moire banding)
	float cam_dist = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
	float detail_fade = exp(-cam_dist * 0.012);
	float r1 = sin(p.x * 0.85 + p.y * 0.62 + t * 2.1) * 0.025 * calm * detail_fade;
	float r2 = cos(p.x * -1.15 + p.y * 0.92 - t * 2.5) * 0.018 * calm * detail_fade;

	vec3 n_world = normalize(vec3((h0 - hx) * wave_amp * calm * 0.85 * (0.35 + 0.65 * detail_fade) + r1, eps, (h0 - hz) * wave_amp * calm * 0.85 * (0.35 + 0.65 * detail_fade) + r2));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	vec3 base_day = mix(deep_color, shallow_color, clamp(fresnel * 1.15 + 0.18, 0.0, 1.0));
	vec3 base_col = mix(base_day, night_deep_color, night_mix);

	// Subtle Kelvin wake & bow foam around canonical hull (-134m .. +134m along Z, stored in p.y)
	float foam = 0.0;
	if (wake_enabled > 0.5) {
		float hull_dist_x = abs(p.x) - 14.3;
		float along_hull = step(-136.0, p.y) * step(p.y, 138.0);
		float side_foam = exp(-max(0.0, hull_dist_x) * 0.45) * along_hull * smoothstep(-2.0, 0.3, hull_dist_x);
		float stern_z = max(0.0, p.y - 130.0);
		float stern_spread = 10.0 + stern_z * 0.14;
		float stern_wake = step(130.0, p.y) * exp(-stern_z * 0.012) * exp(-pow(p.x / stern_spread, 2.0));
		float foam_noise = 0.55 + 0.45 * sin(p.x * 1.2 + p.y * 0.9 - t * 3.2);
		foam = clamp((side_foam * 0.38 + stern_wake * 0.30) * foam_noise * mix(1.0, 0.32, night_mix), 0.0, 0.72);
	}

	ALBEDO = mix(base_col, foam_color, foam);
	ROUGHNESS = mix(mix(0.14, 0.045, night_mix), 0.75, foam);
	METALLIC = mix(0.08, 0.22, night_mix) * (1.0 - foam);
	SPECULAR = mix(0.65, 0.92, night_mix);
}
