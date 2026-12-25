shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;

// Still water in the swimming bath: small moving waves that bend the view of the tiles,
// reflect the lamps and throw a net of light on the bottom. It takes its brightness from
// the tiles behind it, so it follows the room's day and night without lights of its own.

uniform sampler2D picture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform float clock = 0.0;
// Share of each colour lost in a metre of water.
uniform vec3 loss = vec3(0.34, 0.075, 0.095);
uniform vec3 haze = vec3(0.23, 0.52, 0.50);
uniform float murk = 0.13;
uniform float swell = 0.62;
uniform float net = 0.55;

varying vec3 at;

// Slope of the surface: waves that cross at odd angles, so that no pattern repeats in view.
vec2 slope(vec2 p) {
	vec2 way[7] = vec2[](vec2(0.31, 0.95), vec2(-0.72, 0.69), vec2(0.93, -0.37), vec2(-0.18, -0.98), vec2(0.61, 0.79), vec2(-0.97, -0.22), vec2(0.47, -0.88));
	float size[7] = float[](5.1, 7.7, 11.9, 17.3, 24.1, 33.7, 46.3);
	float steep[7] = float[](0.014, 0.013, 0.012, 0.011, 0.009, 0.007, 0.005);
	vec2 sum = vec2(0.0);
	p += 0.09 * vec2(sin(p.y * 2.3 + clock * 0.31), sin(p.x * 2.9 - clock * 0.27));
	for (int i = 0; i < 7; i++) {
		// Deep-water waves: speed follows from length.
		float turn = dot(p, way[i]) * size[i] - clock * sqrt(9.81 * size[i]) * 0.55 + float(i) * 1.7;
		sum += way[i] * steep[i] * cos(turn);
	}
	return sum * swell;
}

// Bright lines where the waves gather the light on the bottom.
float lines(vec2 p) {
	p *= 2.6;
	float glow = 0.0;
	vec2 q = p;
	for (int i = 0; i < 4; i++) {
		float t = clock * 0.42 * (1.0 + 0.25 * float(i));
		q = p + vec2(cos(t - q.x) + sin(t + q.y), sin(t - q.y) + cos(t + q.x * 1.1));
		glow += 1.0 / max(length(vec2(sin(q.x + t), cos(q.y - t))), 0.10);
	}
	return clamp(pow(glow / 4.0 * 0.42, 2.2), 0.0, 3.0);
}

vec3 seen_at(vec2 uv, mat4 back) {
	vec4 v = back * vec4(uv * 2.0 - 1.0, textureLod(depths, uv, 0.0).r, 1.0);
	return v.xyz / v.w;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tilt = slope(at.xz);
	vec3 up = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	vec3 flat_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float deep = max(VERTEX.z - seen_at(SCREEN_UV, INV_PROJECTION_MATRIX).z, 0.0);
	vec2 shift = (NORMAL - flat_up).xy * min(deep, 1.6) * 0.9 / max(-VERTEX.z, 1.0);
	vec2 uv = clamp(SCREEN_UV + shift, vec2(0.001), vec2(0.999));
	vec3 hit = seen_at(uv, INV_PROJECTION_MATRIX);
	if (hit.z > VERTEX.z) {
		// Something that stands before the water must not smear into it.
		uv = SCREEN_UV;
		hit = seen_at(uv, INV_PROJECTION_MATRIX);
	}
	vec3 ground = (INV_VIEW_MATRIX * vec4(hit, 1.0)).xyz;
	vec3 behind = textureLod(picture, uv, 0.0).rgb;
	float under = max(at.y - ground.y, 0.0);
	// Water bends a low line of sight steeply down, so the way through it stays short.
	float across = length(cross(NORMAL, VIEW)) / 1.33;
	float path = min(under / sqrt(1.0 - across * across), 5.0);
	behind *= mix(1.0, 0.72 + net * lines(ground.xz + ground.y * vec2(0.5, 0.31)), smoothstep(0.02, 0.5, under));
	// The light also came down through the water to reach the tiles.
	vec3 through = exp(-loss * (path + under * 0.6));
	float bright = dot(textureLod(picture, uv, 4.0).rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 colour = behind * through + haze * bright * (1.0 - exp(-murk * path));
	float glance = 0.02 + 0.98 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = vec3(0.0);
	EMISSION = colour * (1.0 - glance);
	ROUGHNESS = 0.045;
	SPECULAR = 0.25;
	METALLIC = 0.0;
}
