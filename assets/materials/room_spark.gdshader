shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// The spark behind the pane of the silent cabin, while the Morse key is down.

uniform float level = 0.0;

void fragment() {
	vec2 q = (UV - vec2(0.42, 0.62)) * vec2(1.0, 1.35);
	float r = length(q);
	vec2 rim = smoothstep(vec2(0.0), vec2(0.06), UV) * smoothstep(vec2(0.0), vec2(0.06), 1.0 - UV);
	ALBEDO = (vec3(0.20, 0.32, 0.62) * exp(-r * 3.2) * 0.5 + vec3(0.7, 0.82, 1.0) * exp(-r * r * 160.0) * 1.6) * level * rim.x * rim.y;
}
