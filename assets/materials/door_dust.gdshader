shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The coal dust that the watertight door throws up from the plates as it lands.
// scripts/interactions/mini_interactions/watertight_door.gd makes one quad for each puff.
// INSTANCE_CUSTOM: which way it goes across the sill (-1 to 1), its share of the speed, its
// size and its place in the turn.

uniform float age = 9.0;                       // Seconds since the door landed.
uniform vec3 tint : source_color = vec3(0.30, 0.25, 0.21);
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;

const float LIFE = 2.4;

varying float seen;
varying float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float t = clamp(age / LIFE, 0.0, 1.0);
	// Air is squeezed out fast from under the leaf, then stops, spreads and hangs.
	float out_by = (1.0 - exp(-age * 4.5)) * mix(0.18, 0.75, INSTANCE_CUSTOM.y);
	float size = INSTANCE_CUSTOM.z * mix(0.35, 1.5, sqrt(t));
	vec3 middle = MODEL_MATRIX[3].xyz + vec3(INSTANCE_CUSTOM.x * 0.16 * t, 0.05 + size * 0.32 + 0.16 * t * INSTANCE_CUSTOM.y, -out_by);
	float turn = INSTANCE_CUSTOM.w * 6.283 + t * 0.7;
	vec2 at = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec3 world = middle + INV_VIEW_MATRIX[0].xyz * at.x + INV_VIEW_MATRIX[1].xyz * at.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	seen = smoothstep(0.0, 0.06, age) * pow(1.0 - t, 1.6);
	seed = INSTANCE_CUSTOM.w * 37.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float soft = smoothstep(1.0, 0.1, length(p));
	float cloud = noise(UV * 3.0 + seed) * 0.65 + noise(UV * 7.0 - seed) * 0.35;
	// It thins out where it meets the plates and the leaf, so that no edge shows.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_map, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALBEDO = tint;
	ALPHA = 0.34 * seen * soft * smoothstep(0.25, 0.75, cloud) * smoothstep(0.0, 0.16, gap);
}
