shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The signs that trace a path through a funnel. UV.x is 1 on the dark rim.
uniform vec3 fill : source_color = vec3(1.0);
uniform float strength = 1.0;

void fragment() {
	ALBEDO = mix(mix(vec3(0.12), fill, strength), vec3(0.006, 0.010, 0.02), UV.x);
}
