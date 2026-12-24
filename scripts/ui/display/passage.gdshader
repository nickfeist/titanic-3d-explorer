shader_type canvas_item;
render_mode unshaded;

// Between two places the picture sinks into lamplight, not into black: warm by day, the blue
// of the night with one lamp in it after dark. The middle fills first and clears last.

uniform float night = 0.0;

void fragment() {
	vec2 at = UV - vec2(0.62, 0.40);
	at.x *= 1.5;
	float far = length(at);
	vec3 day = mix(vec3(0.60, 0.49, 0.33), vec3(0.23, 0.185, 0.135), smoothstep(0.0, 1.05, far));
	vec3 dark = mix(vec3(0.27, 0.21, 0.15), vec3(0.035, 0.055, 0.095), smoothstep(0.0, 0.80, far));
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	COLOR = vec4(mix(day, dark, night) + grain / 200.0, clamp(COLOR.a * (1.35 - 0.35 * far) , 0.0, 1.0));
	COLOR.a = mix(COLOR.a, 1.0, step(0.999, COLOR.a));
}
