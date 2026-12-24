// The air and the Milky Way of the moonless night of April 14, 1912. The stars themselves are
// points of light in scripts/world/sky/night_stars.gd. TIME would make the engine redo the
// radiance map in every frame, so nothing here moves.

#include "res://scripts/world/sky/night_air.gdshaderinc"

uniform sampler2D milky_way : filter_linear, repeat_enable, hint_default_black;

vec3 night_sky(vec3 dir, bool for_radiance) {
	float altitude = max(dir.y, 0.0);
	if (for_radiance) {
		// The light on the ship and in the rooms. Eyes used to the dark see far more than the
		// black sky would give, so it is stronger than what is drawn,
		// and nearly without colour, because white paint under stars alone is grey.
		vec3 night = mix(vec3(0.0042, 0.0044, 0.0048), vec3(0.054, 0.056, 0.060), exp(-altitude * 5.8));
		return mix(vec3(0.0070, 0.0072, 0.0076), night, smoothstep(-0.08, 0.0, dir.y));
	}
	vec3 night = night_air(dir);
	if (dir.y > 0.0) {
		vec2 at = vec2(atan(dir.x, -dir.z) / TAU, 1.0 - sqrt(dir.y));
		night += vec3(0.95, 0.97, 1.0) * NIGHT_MILKY_WAY * textureLod(milky_way, at, 0.0).r;
	}
	// Grain finer than a step of the screen's colours, against bands.
	float grain = fract(52.9829189 * fract(dot(floor(dir.xy * 2700.0) + dir.z * 311.0, vec2(0.06711056, 0.00583715))));
	return night * (0.97 + 0.06 * grain);
}
