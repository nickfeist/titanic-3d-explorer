shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Hot air rising before an open furnace door. It only moves what is behind it, by a pixel or two.

uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
uniform float clock = 0.0;

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float edge = (1.0 - smoothstep(0.35, 1.0, abs(q.x))) * (1.0 - smoothstep(0.2, 1.0, abs(q.y)));
	float close = 1.0 - smoothstep(2.0, 5.0, -VERTEX.z);
	vec2 wave = vec2(sin(UV.y * 21.0 + clock * 5.1 + sin(UV.x * 9.0 + clock * 1.3) * 1.6), 0.6 * sin(UV.y * 34.0 + UV.x * 7.0 + clock * 7.3));
	vec2 shift = wave * edge * close * 0.0011;
	ALBEDO = textureLod(picture, SCREEN_UV + shift, 0.0).rgb;
	ALPHA = edge * close;
}
