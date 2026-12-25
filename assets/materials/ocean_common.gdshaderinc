// Shared by everything that must agree with the sea. See docs/milestone-4/handoffs/01-ocean.md.
// OceanSurface.bind(material) fills in these uniforms and keeps them up to date.

uniform sampler2DArray ocean_displacement : filter_linear, repeat_enable; // xyz offset in m, w Jacobian
uniform vec4 ocean_lengths = vec4(521.0, 137.0, 37.0, 9.7); // side of each cascade's tile, m
uniform float ocean_drift = 0.0; // how far the sea has moved aft, m

/// Half the ship's breadth at the waterline, a little inside the plating.
float ocean_hull_beam(float z) {
	float along = clamp(abs(z) / 134.5, 0.0, 1.0);
	return 14.15 * (1.0 - pow(along, z < 0.0 ? 2.8 : 5.5));
}

/// How far the water that rests at `rest` is moved. `rest` is in ship coordinates (x, z).
vec3 ocean_offset(vec2 rest) {
	vec2 p = rest - vec2(0.0, ocean_drift);
	return textureLod(ocean_displacement, vec3(p / ocean_lengths.x, 0.0), 0.0).xyz
		+ textureLod(ocean_displacement, vec3(p / ocean_lengths.y, 1.0), 0.0).xyz
		+ textureLod(ocean_displacement, vec3(p / ocean_lengths.z, 2.0), 0.0).xyz;
}

/// Height of the surface straight above or below `point`, in m from sea level.
float ocean_height(vec2 point) {
	vec2 rest = point;
	vec3 d = ocean_offset(rest);
	for (int i = 0; i < 3; i++) {
		rest = point - d.xz;
		d = ocean_offset(rest);
	}
	return d.y;
}
