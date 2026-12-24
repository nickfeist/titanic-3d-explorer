shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// The sheet of water that climbs the plating behind the stem, curls over and falls.
// Mesh: x and z on the plating, UV.x m aft of the stem, UV.y 0 on the plating to 1 on the sea.

#include "ocean_common.gdshaderinc"
#include "ocean_wash.gdshaderinc"

uniform float night_mix = 0.0;
varying vec2 lying; // place on the water, which moves aft
varying vec3 where;
varying float side;

void vertex() {
	float aft = UV.x;
	float v = UV.y;
	side = sign(VERTEX.x);
	vec2 q = VERTEX.xz - vec2(0.0, ocean_drift);
	// The sheet is ragged: it surges as each patch of water meets the ship.
	float surge = textureLod(wash_foam, vec2(side * 0.21, q.y / 37.0), 3.0).g * 0.6 + textureLod(wash_foam, vec2(side * 0.4, q.y / 11.0), 4.0).g * 0.4;
	float tall = (0.15 + 0.85 * smoothstep(0.0, 6.0, aft)) * exp(-pow(aft / 19.0, 2.0)) * (0.55 + 0.9 * surge) * mix(1.0, 0.6, night_mix);
	float reach = (0.5 + 0.13 * aft) * (0.75 + 0.5 * surge);
	float out_board = reach * pow(v, 1.7) - 0.12;
	vec2 at = VERTEX.xz + vec2(side * out_board, 0.25 * out_board);
	float ragged = textureLod(wash_foam, vec2(v * 0.13 + side, q.y / 9.0), 4.5).r - 0.5;
	float up = tall * (sin(PI * pow(v, 0.62)) + ragged * 0.22 * sin(PI * v));
	VERTEX = vec3(at.x, ocean_height(at) + ship_height(at, 0.3, night_mix) + up - 0.12, at.y);
	lying = vec2(v * reach * 1.6 * side + side * 3.0, q.y);
	where = VERTEX;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(where), dFdx(where)));
	n *= sign(n.y + 1e-5);
	float pixel = length(fwidth(lying)) * 0.7;
	float churn;
	float fall = smoothstep(0.12, 0.6, UV.y);
	float fade = 1.0 - smoothstep(14.0, 31.0, UV.x);
	float cover = clamp((0.30 + 0.45 * smoothstep(1.5, 7.0, UV.x) + 0.3 * fall) * mix(0.45, 1.0, fade) * mix(1.0, 0.75, night_mix), 0.0, 0.96);
	float foam = wash_lace(lying * 1.5, cover, 0.0, pixel, churn);
	n = normalize(n + vec3(side * (churn - 0.5) * 0.7, 0.0, (churn - 0.5) * 0.5) * foam);
	vec3 water = mix(vec3(0.030, 0.125, 0.125), vec3(0.002, 0.008, 0.012), night_mix);
	ALBEDO = mix(water, vec3(0.74, 0.80, 0.82), foam);
	ROUGHNESS = mix(0.12, 0.85, foam);
	SPECULAR = mix(0.36, 0.2, foam);
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	// Solid against the plating, torn where it falls, gone where it is spent.
	float body = mix(1.0, smoothstep(0.02, 0.4, foam), smoothstep(0.05, 0.4, UV.y));
	ALPHA = body * (1.0 - smoothstep(0.82, 1.0, UV.y)) * smoothstep(0.0, 0.35, fade * (0.5 + churn));
}
