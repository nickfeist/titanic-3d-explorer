shader_type canvas_item;
render_mode unshaded;

// One large sheet of cream paper: fibre, age, a softly worn edge, a thin double rule and
// the shadow it throws on the picture. `size` is in page pixels, and `room` is the border
// of the rectangle left clear for the shadow.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec2 size = vec2(1600.0, 900.0);
uniform float room = 60.0;

float inside(vec2 at, vec2 half_size) {
	vec2 far = abs(at) - half_size;
	return -(length(max(far, vec2(0.0))) + min(max(far.x, far.y), 0.0));
}

void fragment() {
	vec2 at = UV * size;
	vec2 half_size = size * 0.5 - room;
	vec4 near = texture(grain, at / 640.0);
	vec4 wide = texture(grain, at / 2300.0 + 0.37);
	float ragged = (near.g - 0.5) * 2.4 + (near.r - 0.5) * 1.4;
	float edge = inside(at - size * 0.5, half_size) + ragged - 1.5;
	float sheet = smoothstep(-0.7, 0.7, edge);

	vec3 cream = vec3(0.938, 0.900, 0.812);
	vec3 paper = cream * (1.0 + (near.r - 0.5) * 0.13);
	paper *= mix(vec3(1.0), vec3(0.975, 0.955, 0.910), smoothstep(0.42, 0.95, wide.g));
	float worn = exp(-max(edge, 0.0) / (34.0 + 60.0 * wide.g));
	paper *= mix(vec3(1.0), vec3(0.870, 0.800, 0.670), worn * 0.45);
	paper *= 1.0 - 0.18 * exp(-max(edge, 0.0) / 2.2);

	float line = inside(at - size * 0.5, half_size);
	float width = fwidth(line);
	float rule = 1.0 - smoothstep(0.9, 0.9 + width, abs(line - 26.0));
	rule = max(rule, (1.0 - smoothstep(0.35, 0.35 + width, abs(line - 32.0))) * 0.8);
	rule *= 0.62 + 0.38 * smoothstep(0.25, 0.6, near.r); // ink does not take evenly
	paper = mix(paper, vec3(0.20, 0.19, 0.21), rule * 0.72);

	float shade = inside(at - size * 0.5 - vec2(0.0, 12.0), half_size);
	float shadow = 0.55 * smoothstep(-46.0, 14.0, shade);
	COLOR = vec4(paper * sheet, mix(shadow, 1.0, sheet));
}
