shader_type canvas_item;
render_mode unshaded;

// The live scene behind the title: as sharp and bright as it is, but out of focus and
// darkened towards navy behind the type on the left. `reach` and `soft` are shares of the
// width. KitPage.hardest_ground() repeats these sums.

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float reach = 0.4;
uniform float soft = 0.3;
uniform float ceiling = 0.28;

void fragment() {
	float shade = 1.0 - smoothstep(reach, reach + soft, SCREEN_UV.x);
	vec3 plain = textureLod(scene, SCREEN_UV, 0.0).rgb;
	if (shade * amount < 0.002) {
		COLOR = vec4(plain, 1.0);
	} else {
		vec2 pixel = SCREEN_PIXEL_SIZE;
		float radius = 11.0 * amount * smoothstep(0.35, 1.0, shade) / (1080.0 * pixel.y);
		vec3 blurred = vec3(0.0);
		float total = 0.0;
		float turn = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * 6.2831;
		for (int i = 0; i < 20; i++) {
			float far = sqrt((float(i) + 0.5) / 20.0);
			float angle = float(i) * 2.399963 + turn;
			float weight = 1.2 - far;
			blurred += weight * textureLod(scene, SCREEN_UV + vec2(cos(angle), sin(angle)) * far * radius * pixel, log2(1.0 + radius * 0.18)).rgb;
			total += weight;
		}
		blurred /= total;
		vec3 graded = blurred * vec3(0.30, 0.40, 0.56);
		graded = ceiling * (1.0 - exp(-graded / ceiling)) + vec3(0.004, 0.010, 0.022);
		COLOR = vec4(mix(blurred, graded, shade * amount), 1.0);
	}
}
