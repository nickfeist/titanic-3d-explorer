shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

// The shade that a prop casts on whatever it rests on, drawn by build_life_props.py on a
// flat patch just above that surface. Baked rooms have no lamp shadows to ground it.
uniform sampler2D shade : filter_linear_mipmap, repeat_disable;
uniform float strength = .85;

void fragment() {
	ALBEDO = vec3(0.);
	ALPHA = texture(shade, UV).r * strength;
}
