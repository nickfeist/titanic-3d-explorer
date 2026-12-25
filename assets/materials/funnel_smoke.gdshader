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
	if (cover < 0.005 || VIEWPORT_SIZE.x == VIEWPORT_SIZE.y) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

// A soft enlargement. These four points together cancel the 2 x 2 dither of the march.
vec4 soft(vec2 uv) {
	vec2 half_ = 0.5 / vec2(textureSize(smoke_map, 0));
	return 0.25 * (textureLod(smoke_map, uv - half_, 0.0) + textureLod(smoke_map, uv + half_, 0.0)
		+ textureLod(smoke_map, uv + vec2(half_.x, -half_.y), 0.0) + textureLod(smoke_map, uv + vec2(-half_.x, half_.y), 0.0));
}

void fragment() {
	vec4 smoke = soft(SCREEN_UV);
	vec2 light = smoke.xy / max(smoke.z, 1e-4);
	ALBEDO = sunlight * light.x + skylight * light.y;
	ALPHA = min(smoke.z, 1.0);
}
