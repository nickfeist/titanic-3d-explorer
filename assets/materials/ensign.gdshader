shader_type spatial;
render_mode cull_disabled;

// The Blue Ensign and its halyard, in ship space. scripts/world/ensign.gd builds the mesh and
// repeats point() for the tests: change both. UV is 0..1 from the hoist and from the head.
// COLOR.r marks the halyard, COLOR.g is the height along it and COLOR.ba the side of the rope.
// Every speed has at most two decimals, so nothing jumps when "phase" wraps.

uniform float wind = 1.0;
uniform float phase = 0.0;
uniform sampler2D bunting : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

const float FLY = 4.57;
const float HOIST = 2.29;
const float HEAD = 20.40;
const float STAFF = 133.775;


vec3 point(float u, float v) {
	float s = u * FLY;
	float calm = 1.0 - wind;
	float swing = 0.30 * wind * u * (0.35 + 0.65 * u);
	float x = swing * (sin(2.8 * s + 0.7 * v - 7.0 * phase)
		+ 0.34 * sin(5.1 * s - 2.1 * v - 11.5 * phase + 1.0)
		+ 0.28 * sin(0.9 * s - 2.4 * phase));
	x += 0.09 * calm * u * sin(9.0 * v + 2.0 * s);
	float droop = mix(0.55, 2.0, calm) * u * u * (1.0 + 0.08 * v)
		+ 0.04 * wind * u * sin(2.8 * s - 7.0 * phase + 1.6);
	float along = s * (1.0 - (0.07 * wind + 0.2 * calm) * u);
	return vec3(x, HEAD - v * HOIST - droop, STAFF + along);
}


void vertex() {
	if (COLOR.r > 0.5) {
		// The rope bows a little aft and to the side, and is still where it is made fast.
		float bow = sin(PI * COLOR.g) * wind;
		VERTEX.x += 0.025 * bow * sin(3.3 * phase + 4.0 * COLOR.g);
		VERTEX.z += 0.02 * bow * (1.0 + sin(2.6 * phase));
	} else {
		vec3 here = point(UV.x, UV.y);
		vec3 aft = point(UV.x + 0.004, UV.y) - here;
		vec3 down = point(UV.x, UV.y + 0.008) - here;
		VERTEX = here;
		NORMAL = normalize(cross(aft, down));
	}
}


void fragment() {
	vec3 colour = COLOR.r > 0.5 ? vec3(0.19, 0.14, 0.08) : texture(bunting, UV).rgb;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = colour;
	// Thin wool: the sun shows through it.
	BACKLIGHT = COLOR.r > 0.5 ? vec3(0.0) : colour * 0.6;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
