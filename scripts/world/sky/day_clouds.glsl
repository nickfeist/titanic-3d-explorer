#[compute]
#version 450

// Fair-weather cumulus. mode 0 draws rows of a map of the whole sky: x sunlight and y skylight
// sent to the eye, z cover, w distance (km, times cover). mode 1 draws their shade on the sea.
// day_sky.gdshaderinc has the same map projection: change both.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2DArray sky_map;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D shade_map;
layout(set = 0, binding = 2) uniform sampler3D shape_noise;
layout(set = 0, binding = 3) uniform sampler3D detail_noise;

layout(push_constant, std430) uniform Params {
	vec4 sun;     // towards the sun; w: age of the clouds in s
	vec4 drift;   // xz: how far they have moved in m; w: width of the shade map in m
	int mode;
	int first_row;
	int layer;
	int steps;
} params;

const float EARTH = 6371000.0;
const float BASE = 950.0;
const float TOP = 2250.0;
const float FAR = 75000.0;

float reach(float y, float height) {
	return 2.0 * height / (y + sqrt(y * y + 2.0 * height / EARTH));
}

vec3 map_direction(vec2 uv) {
	vec2 q = uv * 2.0 - 1.0;
	float m = max(max(abs(q.x), abs(q.y)), 1e-5);
	q *= (1.0 - pow(1.0 - min(m, 1.0), 1.0 / 0.7)) / m;
	vec2 p = vec2(q.x + q.y, q.x - q.y) * 0.5;
	return normalize(vec3(p.x, max(1.0 - abs(p.x) - abs(p.y), 0.0), p.y));
}

// Density from 0 to about 1. `p` is in ship coordinates with y the height above the sea,
// `blur` the size in m of what can be seen there.
float density(vec3 p, float blur, bool fine) {
	float h = (p.y - BASE) / (TOP - BASE);
	if (h <= 0.0 || h >= 1.0) {
		return 0.0;
	}
	vec2 at = p.xz - params.drift.xz;
	// Some areas hold tall clouds and others only scraps.
	float groups = textureLod(shape_noise, vec3(at.x / 47000.0, 0.37, at.y / 47000.0), 2.0).r * 0.6
		+ textureLod(shape_noise, vec3(at.y / 19300.0, 0.81, at.x / 19300.0), 2.0).r * 0.4;
	float cover = mix(0.14, 0.48, smoothstep(0.25, 0.75, groups));
	// Clouds melt as they cross the sun, because the deck and the rooms stay sunlit.
	vec2 beside = p.xz - params.sun.xz / params.sun.y * p.y;
	cover -= 0.20 * exp(-dot(beside, beside) / 1.1e6);
	float age = params.sun.w;
	float lod = log2(max(blur, 1.0) / 46.0);
	float shape = textureLod(shape_noise, vec3(at.x, p.y * 1.15 - age * 1.1, at.y) / 5900.0, lod).r;
	float d = shape - (1.0 - cover) - 0.27 * h * sqrt(h);
	d *= smoothstep(0.0, 0.05, h);
	if (d <= 0.0 || !fine) {
		return clamp(d * 5.0, 0.0, 1.0);
	}
	float lod2 = log2(max(blur, 1.0) / 13.6);
	float edge = textureLod(detail_noise, vec3(at.x, p.y - age * 2.2, at.y) / 870.0, lod2).r * 0.65;
	edge += textureLod(detail_noise, vec3(at.y, p.y - age * 3.0, at.x) / 263.0, lod2 + 1.73).r * 0.35;
	d -= (1.0 - edge) * 0.23 * mix(0.6, 1.0, h);
	return clamp(d * 7.0, 0.0, 1.0);
}

const float LOSS = 0.042; // per m in the thick of a cloud

float lobe(float c, float g) {
	return (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5);
}

vec3 place(vec3 dir, float t) {
	return dir * t + vec3(0.0, t * t * (1.0 - dir.y * dir.y) / (2.0 * EARTH), 0.0);
}

void draw_sky(ivec2 cell) {
	vec3 dir = map_direction((vec2(cell) + 0.5) / vec2(imageSize(sky_map).xy));
	float t0 = reach(dir.y, BASE);
	float t1 = min(reach(dir.y, TOP), FAR);
	vec4 seen = vec4(0.0);
	if (t0 < t1) {
		float along = dot(dir, params.sun.xyz);
		vec3 phase;
		float k = 1.0;
		for (int i = 0; i < 3; i++) {
			phase[i] = mix(lobe(along, 0.80 * k), lobe(along, -0.25 * k), 0.45);
			k *= 0.5;
		}
		phase = min(phase, vec3(7.0));
		float ds = (t1 - t0) / float(params.steps);
		float left = 1.0;
		float dither = fract(52.9829189 * fract(dot(vec2(cell), vec2(0.06711056, 0.00583715))));
		float t = t0 + dither * ds;
		float pace_in = ds;
		bool inside = false;
		for (int i = 0; i < params.steps * 2 && t < t1 && left > 0.01; i++, t += pace_in) {
			float blur = max(t * 0.0012, ds * 0.2);
			vec3 p = place(dir, t);
			float d = density(p, blur, true);
			if (d <= 0.0) {
				inside = false;
				pace_in = ds;
				continue;
			}
			if (!inside) {
				// Find the surface itself, or the dither would show on it.
				inside = true;
				float empty = max(t - ds, t0);
				for (int j = 0; j < 4; j++) {
					float middle = (empty + t) * 0.5;
					if (density(place(dir, middle), blur, true) > 0.0) {
						t = middle;
					} else {
						empty = middle;
					}
				}
				p = place(dir, t);
				d = density(p, blur, true);
				pace_in = ds * 0.5;
			}
			float deep = 0.0;
			float walked = 0.0;
			float pace = 28.0;
			for (int j = 0; j < 6; j++) {
				deep += density(p + params.sun.xyz * (walked + pace * 0.5), max(blur, pace * 0.4), j < 3) * pace;
				walked += pace;
				pace *= 1.75;
			}
			deep *= LOSS;
			// Light scattered many times goes deeper, and less straight ahead.
			float sun = phase.x * exp(-deep) + 0.6 * phase.y * exp(-deep * 0.28) + 0.42 * phase.z * exp(-deep * 0.085);
			float h = clamp((p.y - BASE) / (TOP - BASE), 0.0, 1.0);
			float sky = mix(0.50, 1.0, smoothstep(0.0, 0.55, h)) * mix(1.0, 0.72, d);
			float part = left * (1.0 - exp(-d * LOSS * pace_in));
			seen += vec4(sun, sky, 1.0, t * 0.001) * part;
			left -= part;
		}
		if (left <= 0.01) {
			seen /= seen.z;
		}
	}
	imageStore(sky_map, ivec3(cell, params.layer), seen);
}

void draw_shade(ivec2 cell) {
	vec2 at = ((vec2(cell) + 0.5) / vec2(imageSize(shade_map)) - 0.5) * params.drift.w;
	float deep = 0.0;
	for (int i = 0; i < 12; i++) {
		float height = mix(BASE, TOP, (float(i) + 0.5) / 12.0);
		vec3 p = vec3(at.x, 0.0, at.y) + params.sun.xyz / params.sun.y * height;
		deep += density(p, 130.0, false);
	}
	float light = exp(-deep * (TOP - BASE) / 12.0 / params.sun.y * LOSS * 0.25);
	// Full sun around the ship, and an even mean beyond the map.
	float away = length(at);
	light = mix(1.0, light, smoothstep(450.0, 1300.0, away));
	light = mix(light, 0.85, smoothstep(0.36, 0.49, away / params.drift.w));
	imageStore(shade_map, cell, vec4(light));
}

void main() {
	ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
	if (params.mode == 0) {
		draw_sky(cell + ivec2(0, params.first_row));
	} else {
		draw_shade(cell + ivec2(0, params.first_row));
	}
}
