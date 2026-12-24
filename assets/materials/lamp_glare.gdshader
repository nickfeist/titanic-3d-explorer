shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

// The soft glare round a bright lamp in the eye. One quad for each lamp, which reads how much
// of the glass is in view, so it dims as something passes before it. Colour alpha 1 marks a
// navigation light: it stays a clear point from afar and shows only over its arc.

uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float lit = 0.0;

const float GLASS = 0.075; // m, half the width of a glass
const vec2 SPOTS[7] = { vec2(0.0), vec2(0.0, 1.0), vec2(0.87, 0.5), vec2(0.87, -0.5), vec2(0.0, -1.0), vec2(-0.87, -0.5), vec2(-0.87, 0.5) };

varying flat vec3 middle; // on the screen, and depth
varying flat vec2 spread;
varying flat vec4 strength;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 way = CAMERA_POSITION_WORLD - at;
	float far = length(way);
	float turned = acos(clamp(dot(normalize(way.xz + vec2(1e-5)), INSTANCE_CUSTOM.xy), -1.0, 1.0));
	float shown = 1.0 - smoothstep(INSTANCE_CUSTOM.z - INSTANCE_CUSTOM.w, INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.w, turned);
	bool nav = COLOR.a > 0.5;
	vec3 seen = (VIEW_MATRIX * vec4(at + way / far * min(0.2, far * 0.5), 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * vec4(seen, 1.0);
	middle = vec3(clip.xy / clip.w * 0.5 + 0.5, clip.z / clip.w);
	vec2 screen = vec2(PROJECTION_MATRIX[0][0], abs(PROJECTION_MATRIX[1][1])) / max(-seen.z, 0.01) * 0.5;
	spread = max(screen * GLASS, 0.6 / VIEWPORT_SIZE);
	float pixel = 1.0 / (screen.y * VIEWPORT_SIZE.y); // m at the lamp
	float size = nav ? max(0.30, pixel * 5.0) : max(0.34, pixel * 2.2);
	float gain = nav ? 2.8 : 0.34 * pow(0.34 / size, 1.5);
	// Close to, the glass itself is what one sees.
	gain *= smoothstep(0.35, 2.5, far) * 0.75 + 0.25;
	strength = vec4(COLOR.rgb * gain * shown * lit, float(nav));
	VERTEX = seen + vec3(VERTEX.xy * 2.0 * size, 0.0);
	if (shown * lit <= 0.0 || seen.z > -0.1) {
		VERTEX = vec3(0.0);
	}
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	float open = 0.0;
	for (int i = 0; i < 7; i++) {
		// Depth is 1 at the eye and 0 far away.
		open += step(textureLod(depth, middle.xy + SPOTS[i] * spread, 0.0).r, middle.z);
	}
	open /= 7.0;
	float r = length(UV - 0.5) * 2.0;
	float edge = max(1.0 - r, 0.0);
	float veil = edge * edge * (0.35 + 0.65 * exp(-r * 5.0));
	float point = exp(-r * r * 14.0);
	ALBEDO = strength.rgb * (veil + point * strength.a * 1.6) * open;
}
