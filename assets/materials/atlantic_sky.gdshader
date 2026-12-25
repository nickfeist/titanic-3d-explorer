shader_type sky;

// Day and night are apart: each include returns the whole sky, from the zenith to below the
// horizon, for a direction. `for_radiance` is true for the map that lights and is reflected.

uniform float night_mix = 0.0;

#include "day_sky.gdshaderinc"
#include "night_sky.gdshaderinc"

void sky() {
	vec3 color = vec3(0.0);
	if (night_mix < 1.0) {
		color = day_sky(EYEDIR, AT_CUBEMAP_PASS) * (1.0 - night_mix);
	}
	if (night_mix > 0.0) {
		color += night_sky(EYEDIR, AT_CUBEMAP_PASS) * night_mix;
	}
	COLOR = color;
}
