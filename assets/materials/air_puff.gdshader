shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled, ambient_light_disabled;

// Small clouds of steam and breath. scripts/world/air/air_puffs.gd writes three numbers in
// each axis of an instance: birth, life, first size; velocity; seed, cover, last size.

uniform sampler2D puffs : filter_linear_mipmap, repeat_disable;
uniform float now;
uniform vec3 skylight = vec3(0.5);
uniform float wind = 2.0;

varying flat vec2 cell;
varying flat vec2 turn;
varying float cover;
varying float away;

void vertex() {
	vec3 times = MODEL_MATRIX[0].xyz;
	vec3 way = MODEL_MATRIX[1].xyz;
	vec3 look = MODEL_MATRIX[2].xyz;
	float age = now - times.x;
	float part = clamp(age / times.y, 0.0, 1.0);
	// The first push dies in the air, and the wind takes over.
	float slowed = (1.0 - exp(-2.2 * age)) / 2.2;
	vec3 at = MODEL_MATRIX[3].xyz + way * slowed + vec3(0.0, 0.0, wind * (age - slowed));
	at += 0.12 * age * sin(vec3(1.7, 2.3, 0.0) * age + look.x * vec3(40.0, 23.0, 0.0)) * times.z * 3.0;
	float size = mix(times.z, look.z, sqrt(part));
	float spin = look.x * 6.283 + (fract(look.x * 7.0) - 0.5) * 0.9 * age;
	turn = vec2(cos(spin), sin(spin));
	cell = floor(fract(look.x * vec2(5.0, 11.0)) * 2.0);
	cover = look.y * smoothstep(0.0, 0.12, part) * pow(1.0 - part, 1.6) * float(age >= 0.0 && age < times.y);
	vec2 corner = vec2(VERTEX.x * turn.x - VERTEX.y * turn.y, VERTEX.x * turn.y + VERTEX.y * turn.x);
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	away = -seen.z;
	VERTEX = seen + vec3(corner * size, 0.0);
	if (cover <= 0.0) {
		VERTEX = vec3(0.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

void fragment() {
	vec4 puff = texture(puffs, (clamp(UV, 0.01, 0.99) + cell) * 0.5);
	vec2 tilt = puff.xy * 2.0 - 1.0;
	tilt = vec2(tilt.x * turn.x - tilt.y * turn.y, tilt.x * turn.y + tilt.y * turn.x);
	NORMAL = normalize(vec3(tilt, sqrt(max(1.0 - dot(tilt, tilt), 0.05))));
	ALBEDO = vec3(0.86);
	EMISSION = skylight * (0.8 + 0.2 * dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz));
	ALPHA = puff.a * cover * smoothstep(0.12, 0.5, away);
}

void light() {
	// Light goes some way through and round a little cloud.
	float facing = dot(NORMAL, LIGHT) * 0.35 + 0.5;
	float behind = pow(max(dot(-VIEW, LIGHT), 0.0), 4.0) * 0.8;
	DIFFUSE_LIGHT += (facing + behind) * ATTENUATION * LIGHT_COLOR * 0.318;
}
