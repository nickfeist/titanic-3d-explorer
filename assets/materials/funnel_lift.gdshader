shader_type spatial;
render_mode cull_disabled;

// The starboard side of Funnel 4 as it lifts away, from the foot upwards.
uniform vec3 paint : source_color = vec3(0.8);
uniform float lowest = 19.6;
varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (height < lowest) {
		discard;
	}
	// A bright edge, so that the eye can follow it.
	ALBEDO = height < lowest + 0.12 ? vec3(0.8, 0.09, 0.07) : paint;
	ROUGHNESS = 0.85;
}
