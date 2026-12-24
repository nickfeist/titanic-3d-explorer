shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Every star is a small square that faces the screen, at the depth of the sky. Its size is in
// pixels, so it is a point at any resolution and never falls between them.

uniform float amount = 1.0;
uniform float twinkle = 1.0; // 0 with reduced motion

varying flat vec3 light;
varying flat vec3 shape; // half width of the square, of the point, and share of the glow

void vertex() {
	float flux = UV2.x;       // brightness after the air, 1 for magnitude 0
	float seed = UV2.y;       // below 0 for a planet
	float pixel = max(VIEWPORT_SIZE.y / 1000.0, 1.0);
	float bright = pow(flux, 0.57);
	// Flicker comes from the air, so it is strong near the horizon. Planets are too wide for it.
	float air = 1.0 / (max(VERTEX.y, 0.0) + 0.12);
	float depth = twinkle * step(0.0, seed) * clamp(0.035 * air, 0.0, 0.30);
	float t = TIME * (0.8 + 0.5 * fract(seed * 7.13));
	float phase = seed * 628.0;
	float flicker = sin(t * 9.1 + phase) * 0.45 + sin(t * 14.7 + phase * 1.7) * 0.35 + sin(t * 5.3 + phase * 2.9) * 0.40;
	vec3 hue = vec3(sin(t * 7.0 + phase), sin(t * 7.0 + phase + 2.1), sin(t * 7.0 + phase + 4.2));
	light = COLOR.rgb * bright * 5.0 * (1.0 + depth * flicker) * (1.0 + depth * 0.45 * hue) * amount;
	float point = pixel * (0.60 + 0.55 * smoothstep(0.10, 1.3, bright));
	float halo = smoothstep(0.22, 1.2, bright);
	shape = vec3(pixel * mix(2.6, 10.0, halo), point, halo * 0.035);
	vec4 at = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	at.xy += UV * shape.x * 2.0 / VIEWPORT_SIZE * at.w;
	at.z = 0.0; // as far as can be
	POSITION = at;
}

void fragment() {
	vec2 away = UV * shape.x;
	float r2 = dot(away, away);
	float edge = max(0.0, 1.0 - r2 / (shape.x * shape.x));
	float point = exp(-r2 / (2.0 * shape.y * shape.y));
	float glow = shape.z / (1.0 + r2 / (4.0 * shape.y * shape.y));
	ALBEDO = light * (point + glow) * edge;
}
