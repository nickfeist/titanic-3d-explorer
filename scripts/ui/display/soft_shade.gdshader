shader_type canvas_item;
render_mode unshaded;

// Ground for type that lies straight on the picture. It holds back only what is bright, so
// white paint goes down to a tone that parchment ink reads on, and the night stays as it is.

uniform sampler2D picture : hint_screen_texture, repeat_disable, filter_linear;
uniform int form = 0;              // as in soft_shade.gd
uniform vec2 size = vec2(100.0);   // of the whole patch, in page pixels
uniform vec2 reach = vec2(90.0);   // how far it takes to fade out past the type
uniform float strength = 1.0;

float eased(float x) {
	x = clamp(x, 0.0, 1.0);
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0);
}

void fragment() {
	vec3 seen = texture(picture, SCREEN_UV).rgb;
	vec3 held = 0.27 * (1.0 - exp(-seen / 0.27)) * vec3(0.94, 0.98, 1.08) + vec3(0.002, 0.004, 0.010);
	vec2 at = UV * size;
	float cover = 1.0;
	if (form == 0) {
		vec2 past = max(abs(at - size * 0.5) - (size * 0.5 - reach), vec2(0.0)) / reach;
		float far = length(past);
		cover = exp(-3.6 * far * far) * (1.0 - eased(far)); // no plateau, so no edge

	} else if (form == 1) {
		cover = eased(at.y / reach.y);
	} else if (form == 2) {
		cover = eased((size.x - at.x) / reach.x);
	} else if (form == 4) {
		cover = 1.0 - eased((length(UV) - 0.60) / 0.40);
	}
	COLOR = vec4(held, cover * strength * COLOR.a);
}
