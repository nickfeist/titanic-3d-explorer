shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The way along the floor: a thin brass line with drops of light that run towards its end,
// each with a round head and a tail, so that it shows the direction even when it stands still.
// The dark edge keeps it clear on pale planks. scripts/ui/guide_path.gd makes the mesh.
// UV.x is -1 to 1 across the path and UV.y the metres left to its end. COLOR.r = 1 marks the
// ring at the end, where UV is -1 to 1 both ways.

uniform float left = 0.0;    // Metres from the visitor to the end, along the path.
uniform float shown = 0.0;
uniform float night = 0.0;
uniform float drift = 1.0;   // 0 with reduced motion.

const float EVERY = 1.1;     // Metres from drop to drop.
const float HALF_WIDE = 0.17;
const vec3 INK = vec3(0.045, 0.026, 0.010);
const vec3 BRASS = vec3(0.62, 0.27, 0.035);
const vec3 GLEAM = vec3(1.0, 0.60, 0.16);

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// Nearer to the eye without moving on the screen, because drawn floors and steps can stand
	// a little above the colliders that the path is laid on.
	float far = length(seen.xyz);
	seen.xyz *= 1.0 - min(0.05 + far * 0.006, far * 0.5) / max(far, 0.001);
	POSITION = PROJECTION_MATRIX * seen;
	// A reflection probe looks with a square view of 90 degrees. The path is no part of the room.
	if (abs(abs(PROJECTION_MATRIX[0][0]) - 1.0) < 0.001 && abs(abs(PROJECTION_MATRIX[1][1]) - 1.0) < 0.001) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

float cover(float inside, float soft) {
	return smoothstep(-soft, soft, inside);
}

void fragment() {
	float ink;
	float brass;
	float light;
	float ahead;
	if (COLOR.r > 0.5) {
		float r = length(UV);
		float soft = max(fwidth(r), 0.02);
		ink = cover(0.15 - abs(r - 0.76), soft);
		brass = cover(0.09 - abs(r - 0.76), soft);
		light = cover(0.24 - r, soft);
		ink = max(ink, cover(0.32 - r, soft));
		ahead = 5.0 + max(left, 0.0);
	} else {
		float x = abs(UV.x) * HALF_WIDE;
		float soft = max(fwidth(x), 0.004);
		// 0 at the head of a drop, and up to EVERY behind it.
		float back = fract((UV.y + TIME * 0.4 * drift) / EVERY) * EVERY;
		float head = 0.050;
		float wide = back < head ? sqrt(max(head * head - (head - back) * (head - back), 0.0)) : head * (1.0 - smoothstep(head, 1.0, back));
		ink = max(cover(0.034 - x, soft), cover(wide + 0.022 - x, soft));
		brass = max(cover(0.014 - x, soft), cover(wide - x, soft));
		light = cover(wide - x, soft) * (1.0 - smoothstep(0.05, 0.9, back));
		ahead = left - UV.y;
	}
	float near = smoothstep(0.35, 1.2, ahead);
	float far = 1.0 - smoothstep(17.0, 27.0, ahead);
	ALBEDO = mix(INK, mix(BRASS, GLEAM, light) * mix(1.0, 0.62, night), brass);
	ALPHA = max(brass * 0.95, ink * 0.50) * near * far * shown;
}
