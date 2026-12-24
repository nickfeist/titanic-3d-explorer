shader_type spatial;
render_mode blend_mul, unshaded, fog_disabled, shadows_disabled, depth_draw_never;
// Laid over the watertight door's leaf while it is down. The leaf's light was baked while it
// was raised, so this multiplies it by how much more or less the lamp in the passage gives
// each point at its new height.
uniform float drop;
// The leaf's lower edge when raised, and the lamp's height and distance, in metres.
uniform float raised_foot = 2.06;
uniform float lamp_height = 2.5;
uniform float lamp_distance = 1.41;
// Light that reaches every height from elsewhere, against the lamp's own.
uniform float fill = .07;

varying float up;

void vertex() {
	up = VERTEX.y + raised_foot;
}

float lit(float height) {
	float rise = lamp_height - height;
	float squared = rise * rise + lamp_distance * lamp_distance;
	return lamp_distance / (squared * sqrt(squared)) + fill;
}

void fragment() {
	ALBEDO = vec3(lit(up - drop) / lit(up));
}
