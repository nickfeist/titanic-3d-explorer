shader_type spatial;
render_mode cull_disabled;
// The sea without a RenderingDevice: the strongest waves of the same spectrum.

#include "ocean_common.gdshaderinc"
#include "ocean_wash.gdshaderinc"

uniform vec4 waves[24]; // wave number x and z, height, phase now
uniform sampler2D sea : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night_mix = 0.0;
uniform bool wake_enabled = true;
uniform vec4 hollow = vec4(0.0);
varying vec2 rest;
varying vec2 swell;

void vertex() {
	float r = 7.0 * (exp(5.8 * UV.x) - 1.0);
	rest = CAMERA_POSITION_WORLD.xz + VERTEX.xz * r;
	float keep = 1.0 - smoothstep(200.0, 600.0, r);
	vec3 d = vec3(0.0);
	swell = vec2(0.0);
	for (int i = 0; i < 24; i++) {
		float phase = dot(waves[i].xy, rest) + waves[i].w;
		d.y += waves[i].z * cos(phase);
		d.xz -= normalize(waves[i].xy + 1e-6) * waves[i].z * sin(phase);
		swell -= waves[i].xy * waves[i].z * sin(phase);
	}
	swell *= keep;
	if (wake_enabled) d.y += ship_height(rest, 0.1 * r + 0.3, night_mix);
	vec2 aside = abs(rest - MODEL_MATRIX[3].xz - hollow.xy);
	if (aside.x < hollow.z && aside.y < hollow.w) d.y -= 8.0 / max(keep, 0.01);
	VERTEX = vec3(rest.x, 0.0, rest.y) + d * keep - vec3(MODEL_MATRIX[3].x, 0.0, MODEL_MATRIX[3].z);
}

void fragment() {
	if (wake_enabled && abs(rest.y) < 134.0 && abs(rest.x) < ocean_hull_beam(rest.y) - 0.45) {
		discard;
	}
	vec2 p = rest - vec2(0.0, ocean_drift);
	float far = smoothstep(80.0, 900.0, length(rest - CAMERA_POSITION_WORLD.xz));
	vec2 chop = texture(sea, p.yx / 17.0).gr + texture(sea, p / 4.5).rg * 0.6 - 0.8;
	vec2 slope = swell + chop * mix(0.5, 0.1, far) * mix(1.0, 0.1, night_mix);
	ShipWater ship = no_ship_water();
	if (wake_enabled) ship = ship_water(sea, rest, slope, ocean_drift, night_mix);
	slope = slope * (1.0 - 0.6 * ship.calm) + ship.slope;
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-slope.x, 1.0, -slope.y));
	float foam = ship.foam;
	EMISSION = ship.lamplight * foam * night_mix;
	ALBEDO = mix(mix(vec3(0.006, 0.030, 0.043), vec3(0.0012, 0.005, 0.010), night_mix), vec3(0.74, 0.80, 0.82), foam);
	ROUGHNESS = mix(mix(mix(0.2, 0.42, far), 0.12, night_mix), 0.85, foam);
	SPECULAR = 0.36;
}
