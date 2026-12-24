shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Puts the smoke that scripts/world/air/funnel_smoke.glsl has drawn into the picture, at its
// own distance, so masts and ropes stand before it or behind it.

uniform sampler2D smoke_map : filter_linear, repeat_disable, hint_default_transparent;
uniform sampler2D tile_map : filter_nearest, repeat_disable, hint_default_transparent;
uniform vec3 sunlight = vec3(1.0);
uniform vec3 skylight = vec3(1.0);

void vertex() {
	ivec2 count = textureSize(tile_map, 0);
	// Enlarging spreads smoke a little into the tiles around it.
	float cover = 0.0;
	ivec2 tile = ivec2(UV);
	for (int i = 0; i < 9; i++) {
		cover = max(cover, texelFetch(tile_map, clamp(tile + ivec2(i % 3, i / 3) - 1, ivec2(0), count - 1), 0).x);
	}
	// Mean distance of the smoke around this corner.
	vec2 far = vec2(1e-6, 1e-3);
	ivec2 corner = ivec2(VERTEX.xy + 0.5);
	for (int i = 0; i < 16; i++) {
		ivec2 step_ = ivec2(i % 4, i / 4) - 2;
		bool close = all(lessThan(abs(vec2(step_) + 0.5), vec2(1.0)));
		far += texelFetch(tile_map, clamp(corner + step_, ivec2(0), count - 1), 0).yz * (close ? 1.0 : 0.02);
	}
	vec4 clip = PROJECTION_MATRIX * vec4(0.0, 0.0, -max(far.y / far.x, 0.3), 1.0);
	vec2 at = VERTEX.xy / vec2(count);
	// The engine has y downwards here.
	POSITION = vec4(at * 2.0 - 1.0, clip.z / clip.w, 1.0);
	// Reflection probes look out through square pictures, and the map is not drawn for them.
	if (cover < 0.002 || VIEWPORT_SIZE.x == VIEWPORT_SIZE.y) {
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
	vec2 light = smoke.xy / max(smoke.z, 1e-4);
	ALBEDO = sunlight * light.x + skylight * light.y;
	ALPHA = min(smoke.z, 1.0);
}
