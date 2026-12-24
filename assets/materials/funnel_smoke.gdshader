shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Puts the smoke that scripts/world/air/funnel_smoke.glsl has drawn into the picture, at its
// own distance, so masts and ropes stand before it or behind it.

uniform sampler2D smoke_map : filter_linear, repeat_disable, hint_default_transparent;
uniform vec3 sunlight = vec3(1.0);
uniform vec3 skylight = vec3(1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.5, 1.0);
	// Reflection probes look out through square pictures, and the map is not drawn for them.
	if (VIEWPORT_SIZE.x == VIEWPORT_SIZE.y) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

// A soft enlargement (cubic B-spline) that also takes out the dither of the march.
vec4 soft(vec2 uv) {
	vec2 size = vec2(textureSize(smoke_map, 0));
	vec2 at = uv * size - 0.5;
	vec2 f = fract(at);
	at -= f;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 g0 = w0 + w1;
	vec2 g1 = 1.0 - g0;
	vec2 a = (at - 0.5 + w1 / g0) / size;
	vec2 b = (at + 1.5 + w3 / g1) / size;
	return g0.y * (g0.x * textureLod(smoke_map, a, 0.0) + g1.x * textureLod(smoke_map, vec2(b.x, a.y), 0.0))
		+ g1.y * (g0.x * textureLod(smoke_map, vec2(a.x, b.y), 0.0) + g1.x * textureLod(smoke_map, b, 0.0));
}

void fragment() {
	vec4 smoke = soft(SCREEN_UV);
	if (smoke.z < 0.002) {
		discard;
	}
	vec3 light = smoke.xyw / smoke.z;
	vec4 clip = PROJECTION_MATRIX * vec4(0.0, 0.0, -light.z, 1.0);
	DEPTH = clip.z / clip.w;
	ALBEDO = sunlight * light.x + skylight * light.y;
	ALPHA = min(smoke.z, 1.0);
}
