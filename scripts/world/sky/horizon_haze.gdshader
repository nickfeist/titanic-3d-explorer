shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;

// A band around the camera, just in front of the farthest water that is drawn. It gives the
// sea the haze of its true distance, so that it meets the sky softly.

#include "day_air.gdshaderinc"

uniform float amount = 1.0;

const float RADIUS = 2150.0; // the far sea is drawn at 2250 m

varying vec3 ray;

void vertex() {
	ray = VERTEX;
	VERTEX = CAMERA_POSITION_WORLD + VERTEX * RADIUS;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	vec3 dir = normalize(ray);
	float high = max(CAMERA_POSITION_WORLD.y, 1.0);
	float dip = sqrt(2.0 * high / 6371000.0);
	float below = max(-dir.y, dip);
	float far = 2.0 * high / (below + sqrt(max(below * below - dip * dip, 0.0)));
	float haze = 1.0 - exp(-max(far - 700.0, 0.0) / 11000.0);
	haze *= exp(-max(dir.y + dip, 0.0) * 130.0);
	haze *= smoothstep(0.075, 0.05, abs(dir.y));
	ALBEDO = haze_color(dir);
	ALPHA = haze * amount;
}
