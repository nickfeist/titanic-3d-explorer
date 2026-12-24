shader_type spatial;
render_mode ambient_light_disabled, specular_disabled;

// A furnace's fire: coals with dark crusts and bright gaps, each breathing slowly, and the
// brickwork round them, brightest low down. `fire` follows RoomLighting.fire_strength.

uniform float fire = 1.0;
uniform float clock = 0.0;
uniform float energy = 5.0;
uniform bool coals = true;
uniform vec3 hue = vec3(1.0, 0.42, 0.12);

varying vec3 at;

vec2 spot(vec2 c) {
	return fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.012, 0.009, 0.008);
	ROUGHNESS = 1.0;
	vec3 glow;
	if (coals) {
		vec2 p = (at.xz + at.y * 0.35) * 9.0;
		vec2 cell = floor(p);
		float near = 9.0;
		float next = 9.0;
		vec2 mine = vec2(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = cell + vec2(float(x), float(y));
				float d = length(c + 0.15 + 0.7 * spot(c) - p);
				if (d < near) {
					next = near;
					near = d;
					mine = spot(c + 7.0);
				} else if (d < next) {
					next = d;
				}
			}
		}
		float blur = clamp(fwidth(p.x) + fwidth(p.y), 0.0, 1.0);
		float gap = 1.0 - smoothstep(0.02, 0.38 + blur, next - near);
		float breath = 0.5 + 0.5 * sin(clock * (0.5 + 0.9 * mine.x) + mine.y * 6.283);
		// Patches a hand wide burn hotter than their neighbours.
		float patch = 0.5 + 0.5 * sin(at.x * 5.3 + 1.7 * sin(at.z * 4.1 + clock * 0.13)) * sin(at.z * 6.1 + clock * 0.21);
		float heat = mix(0.10 + 0.34 * mine.x * breath, 1.0, gap) * mix(0.45, 1.15, patch);
		heat = mix(heat, 0.5, blur * 0.6) * fire;
		// Dull red, orange, then yellow as it gets hotter.
		glow = mix(hue * vec3(0.7, 0.22, 0.12), hue, smoothstep(0.08, 0.5, heat)) * heat;
		glow += vec3(0.5, 0.36, 0.12) * smoothstep(0.65, 1.2, heat);
	} else {
		// Firebrick, with the lower courses in the light of the coals.
		float up = at.y - (at.y > 1.64 ? 1.65 : 1.15);
		float low = 1.0 - smoothstep(0.0, 0.5, up);
		vec2 wall = vec2(at.x + at.z, up) * vec2(4.4, 13.0);
		wall.x += 0.5 * mod(floor(wall.y), 2.0);
		vec2 joint = abs(fract(wall) - 0.5);
		vec2 wide = fwidth(wall);
		float brick = 1.0 - 0.45 * max(smoothstep(0.44 - wide.x, 0.5, joint.x), smoothstep(0.38 - wide.y, 0.5, joint.y));
		brick *= 0.75 + 0.5 * spot(floor(wall)).x;
		float lick = 0.88 + 0.12 * sin(clock * 1.9 + at.x * 7.0 + sin(clock * 1.1 + at.z * 5.0) * 1.5);
		glow = mix(hue * vec3(0.62, 0.30, 0.18), hue, low) * mix(0.30, 0.95, low * low) * mix(brick, 1.0, 0.25) * lick * fire;
	}
	EMISSION = glow * energy * (coals ? 0.42 : 1.0);
}
