shader_type canvas_item;
render_mode unshaded, blend_mul;

// The ship printed on the sheet, from the pictures made by tools/ui/build_chart.py. Lines come
// from one of three sizes, whichever is nearest to the size on the screen, so they keep their weight.

uniform sampler2D profile_far : filter_linear_mipmap, repeat_disable;
uniform sampler2D profile_mid : filter_linear_mipmap, repeat_disable;
uniform sampler2D profile_near : filter_linear_mipmap, repeat_disable;
uniform sampler2D profile_wash : filter_linear_mipmap, repeat_disable;
uniform sampler2D plan_far : filter_linear_mipmap, repeat_disable;
uniform sampler2D plan_mid : filter_linear_mipmap, repeat_disable;
uniform sampler2D plan_near : filter_linear_mipmap, repeat_disable;
uniform sampler2D plan_wash : filter_linear_mipmap, repeat_disable;
uniform vec4 window;       // metres of the sheet: left, top, width, height
uniform vec4 profile_box;  // the same, for each picture
uniform vec4 plan_box;
uniform float per_metre = 4.0;  // pixels of the real screen
uniform vec3 ink = vec3(0.10, 0.125, 0.205);  // as a share of the paper

vec4 print_of(sampler2D far, sampler2D mid, sampler2D near, sampler2D wash, vec2 at) {
	float line = mix(texture(far, at).r, texture(mid, at).r, smoothstep(6.5, 10.0, per_metre));
	line = mix(line, texture(near, at).r, smoothstep(13.0, 19.0, per_metre));
	return vec4(mix(vec3(1.0), texture(wash, at).rgb, 0.92), line);
}

void fragment() {
	vec2 at = window.xy + UV * window.zw;
	vec2 upper = (at - profile_box.xy) / profile_box.zw;
	vec2 lower = (at - plan_box.xy) / plan_box.zw;
	vec4 print = vec4(1.0, 1.0, 1.0, 0.0);
	vec4 above = print_of(profile_far, profile_mid, profile_near, profile_wash, upper);
	vec4 below = print_of(plan_far, plan_mid, plan_near, plan_wash, lower);
	if (all(greaterThan(upper, vec2(0.0))) && all(lessThan(upper, vec2(1.0)))) {
		print = above;
	} else if (all(greaterThan(lower, vec2(0.0))) && all(lessThan(lower, vec2(1.0)))) {
		print = below;
	}
	COLOR = vec4(mix(print.rgb, ink, print.a * 0.94), 1.0);
}
