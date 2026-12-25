shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The soft glare round a bright lamp in the eye. One quad for each lamp, just before its
// glass, so whatever passes before the lamp hides the glare too. (Reading the depth picture to
// dim it as a whole cost 0.6 ms.) Colour alpha 1 marks a navigation light: it stays a clear
// point from afar and shows only over its arc.

uniform float lit = 0.0;

varying flat vec4 strength;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 way = CAMERA_POSITION_WORLD - at;
	float far = length(way);
	float turned = acos(clamp(dot(normalize(way.xz + vec2(1e-5)), INSTANCE_CUSTOM.xy), -1.0, 1.0));
	float shown = 1.0 - smoothstep(INSTANCE_CUSTOM.z - INSTANCE_CUSTOM.w, INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.w, turned);
	bool nav = COLOR.a > 0.5;
	vec3 seen = (VIEW_MATRIX * vec4(at + way / far * min(0.4, far * 0.4), 1.0)).xyz;
	float pixel = 2.0 * -seen.z / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // m at the lamp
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
	float r = length(UV - 0.5) * 2.0;
	float edge = max(1.0 - r, 0.0);
	float veil = edge * edge * (0.35 + 0.65 * exp(-r * 5.0));
	float point = exp(-r * r * 14.0);
	ALBEDO = strength.rgb * (veil + point * strength.a * 1.6);
}
