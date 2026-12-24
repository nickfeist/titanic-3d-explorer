shader_type spatial;
render_mode cull_disabled;

// A gull from afar. UV.x is the place along the wing, -1..1, and UV.y marks a wing.
// INSTANCE_CUSTOM.x is the beat, -1..1, of the two wing joints.

varying float span;


void vertex() {
	span = abs(UV.x);
	if (UV.y > 0.5) {
		float beat = INSTANCE_CUSTOM.x;
		float inner = 0.14 + 0.45 * beat;
		float outer = -0.12 + 0.55 * beat;
		float reach = abs(VERTEX.x);
		float side = sign(VERTEX.x);
		float near = min(reach, 0.34);
		float far = max(reach - 0.34, 0.0);
		VERTEX.x = side * (near * cos(inner) + far * cos(inner + outer));
		VERTEX.y += near * sin(inner) + far * sin(inner + outer);
		NORMAL = normalize(vec3(-side * sin(inner + outer * step(0.34, reach)), cos(inner + outer * step(0.34, reach)), 0.0));
	}
}


void fragment() {
	// Grey above with dark tips, white below and on the body.
	vec3 colour = vec3(0.78, 0.78, 0.76);
	if (UV.y > 0.5) {
		colour = FRONT_FACING == (COLOR.r > 0.5) ? vec3(0.25, 0.28, 0.31) : colour;
		colour = mix(colour, vec3(0.025), smoothstep(0.8, 0.9, span));
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = colour;
	BACKLIGHT = colour * 0.25;
	ROUGHNESS = 0.8;
}
