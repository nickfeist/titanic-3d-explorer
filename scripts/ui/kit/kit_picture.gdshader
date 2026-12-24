shader_type canvas_item;
render_mode unshaded;

// The live scene behind a page: softly out of focus, graded towards navy, darkened, with a
// vignette. Nothing under the type is ever brighter than `ceiling`, whatever the weather.

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float ceiling = 0.34;
// A brighter window for the part of a page with no type on it: its middle, and its size (0 for none).
uniform vec2 window_at = vec2(0.5);
uniform vec2 window_size = vec2(0.0);

void fragment() {
	vec2 pixel = SCREEN_PIXEL_SIZE;
	float radius = 13.0 * amount / (1080.0 * pixel.y);
	vec3 soft = vec3(0.0);
	float total = 0.0;
	float turn = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * 6.2831;
	for (int i = 0; i < 24; i++) {
		float far = sqrt((float(i) + 0.5) / 24.0);
		float angle = float(i) * 2.399963 + turn;
		float weight = 1.2 - far;
		soft += weight * textureLod(scene, SCREEN_UV + vec2(cos(angle), sin(angle)) * far * radius * pixel, log2(1.0 + radius * 0.18)).rgb;
		total += weight;
	}
	soft /= total;
	float grey = dot(soft, vec3(0.299, 0.587, 0.114));
	vec3 graded = mix(vec3(grey), soft, 1.05) * mix(vec3(0.80, 0.94, 1.18), vec3(1.08, 0.99, 0.86), smoothstep(0.05, 0.75, grey));
	float window = 0.0;
	if (window_size.x > 0.0) {
		window = 1.0 - smoothstep(0.35, 1.0, length((SCREEN_UV - window_at) / window_size));
	}
	vec2 off = (SCREEN_UV - 0.5) * vec2(1.05, 1.15);
	float corner = 1.0 - 0.62 * smoothstep(0.22, 0.85, length(off));
	graded = max(graded, vec3(0.0)) * 0.60 * corner;
	graded *= 1.0 + 0.75 * window;
	float limit = ceiling * (1.0 + window);
	graded = limit * (1.0 - exp(-graded / limit));
	if (window_size.x > 0.0) { // the rest of the page sinks into navy, so the type sits on a calm ground
		graded = mix(graded, vec3(0.020, 0.040, 0.078), 0.50 * (1.0 - window));
	}
	graded += vec3(0.004, 0.010, 0.022);
	COLOR = vec4(mix(soft, graded, amount), 1.0);
}
