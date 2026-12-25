#[compute]
#version 450

// Smoke of the three working funnels, marched through at low resolution for one camera.
// All values are weighted by cover: x sunlight (at night: warm light from the uptake),
// y skylight, z cover, w distance along the camera's axis (m).
// assets/materials/funnel_smoke.gdshader colours it and puts it in the picture.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D smoke_map;
layout(set = 0, binding = 1) uniform sampler3D shape_noise;
layout(set = 0, binding = 2) uniform sampler3D detail_noise;

layout(rgba16f, set = 0, binding = 3) uniform restrict writeonly image2D tile_map;

// One group of 8 x 8 is one tile of the sheet that shows the smoke.
shared vec2 cells[64];

layout(push_constant, std430) uniform Params {
	vec4 eye;     // w: how far the smoke has drifted (m), wrapped at 96
	vec4 right;   // w: most steps
	vec4 up;      // w: night
	vec4 ahead;   // w: clock (s) for the firemen's work
	vec4 to_sun;  // w: speed of the wind over the ship (m/s)
	vec4 rims[3]; // xyz: middle of each rim
} p;

const float END = 1100.0;
const float RIM = 2.95;

// Height of the trail above the rim, and its slope, at s metres aft.
vec2 rise(float s) {
	float a = 1.0 + s / 26.0;
	float far = s / 1000.0;
	return vec2(1.55 * s / a - 24.0 * far * far, 1.55 / (a * a) - 0.048 * far);
}

float width(float s) {
	return RIM + 0.20 * s / (1.0 + s / 210.0);
}

struct Smoke {
	float inside;  // 1 on the axis of a trail, 0 at its edge, below 0 outside
	float away;    // m to the nearest trail
	float strength;
	float s;
	float r;
	vec2 across;   // from the axis, in radii: x to starboard, y up
	vec3 noise_at;
};

Smoke look(vec3 at) {
	Smoke o;
	o.away = 1e5;
	o.inside = -1e5;
	o.strength = 0.0;
	float sum = 0.0;
	vec4 mean = vec4(0.0);
	vec4 grain = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		vec3 q = at - p.rims[i].xyz;
		// The nearest point of the bent axis.
		float s = clamp(q.z, 0.0, END);
		for (int k = 0; k < 2; k++) {
			vec2 h = rise(s);
			s = max(s + ((q.z - s) + (q.y - h.x) * h.y) / (1.0 + h.y * h.y), 0.0);
		}
		vec2 h = rise(s);
		float born = p.ahead.w - s / p.to_sun.w;
		float id = float(i) * 2.4;
		float loose = s / (s + 60.0);
		vec2 sway = loose * vec2(7.0 * sin(born * 0.11 + id) + 3.0 * sin(born * 0.29 + id * 3.0), 3.5 * sin(born * 0.19 + id * 2.0));
		float r = width(s) * (1.0 + 0.22 * loose * sin(born * 0.37 + id));
		float lean = sqrt(1.0 + h.y * h.y);
		float up = q.y - h.x - sway.y;
		float along = q.z - s;
		// Signed distance off the axis within the plane of the trail.
		float off = s > 0.0 ? (up - along * h.y) / lean : up;
		vec2 across = vec2(q.x - sway.x, off);
		float d = s > 0.0 ? length(across) : length(vec3(across.x, up, along * 0.8));
		o.away = min(o.away, d - r * 1.12);
		float e = 1.0 - d / r;
		// Firemen stoke one furnace after another: each funnel has its own slow rhythm.
		float stoke = 0.78 + 0.30 * sin(born * 0.083 + id) + 0.17 * sin(born * 0.21 + id * 2.0);
		float w = max(e + 0.35, 0.0);
		w = w * w * (RIM / r) + 1e-6;
		o.inside = max(o.inside, e);
		o.strength += max(e + 0.35, 0.0) * stoke * pow(RIM / r, 1.35) * exp(-s / 170.0) * (1.0 - smoothstep(0.35 * END, END, s)); // it mixes with the air, or it would seem to gather to a point far astern
		sum += max(e + 0.35, 0.0);
		mean += w * vec4(s, r, across / r);
		float scale = 1.0 / sqrt(r / RIM);
		grain += w * vec4(across.x * scale, off * scale, at.z + 8.0 * (1.0 - exp(-s / 9.0)), 1.0);
	}
	o.strength /= max(sum, 1e-4);
	mean /= grain.w;
	grain /= grain.w;
	o.s = mean.x;
	o.r = mean.y;
	o.across = mean.zw;
	o.noise_at = grain.xyz - vec3(0.0, 0.0, p.eye.w);
	return o;
}

// Thickness of smoke, 0 to 1, and the noise that shapes it.
float body(Smoke o, vec3 at, float footprint, bool fine) {
	float lod = max(log2(footprint / sqrt(o.r / RIM)), 0.0);
	// Small rolls at the rim, broad ones where the trail has spread.
	float near = exp(-o.s / 45.0);
	float broad = textureLod(shape_noise, at / 48.0, lod + 1.0).r;
	float small = textureLod(shape_noise, at.yxz / 24.0 + 0.37, lod + 2.0).r;
	float n = mix(broad, small, 0.35 + 0.4 * near);
	// Far away this is too fine to be seen.
	if (fine)
		n = mix(n, textureLod(detail_noise, at / 8.0, lod + 2.0).r, (0.16 + 0.24 * near) * (1.0 - smoothstep(90.0, 140.0, o.s)));
	float edge = o.inside + (n - 0.55) * mix(2.5, 2.0, near) + 0.10;
	return smoothstep(0.0, mix(0.8, 0.3, near), edge);
}

void main() {
	ivec2 size = imageSize(smoke_map);
	ivec2 cell = ivec2(gl_GlobalInvocationID.xy);
	vec2 ndc = (vec2(cell) + 0.5) / vec2(size) * 2.0 - 1.0;
	// One unit along `ray` is 1 m along the camera's axis.
	vec3 ray = p.ahead.xyz + p.right.xyz * ndc.x - p.up.xyz * ndc.y;
	float stretch = length(ray);
	vec3 dir = ray / stretch;
	vec3 inv = 1.0 / (dir + vec3(equal(dir, vec3(0.0))) * 1e-6);
	vec3 a = (vec3(-62.0, 38.0, -66.0) - p.eye.xyz) * inv;
	vec3 b = (vec3(62.0, 124.0, END) - p.eye.xyz) * inv;
	vec3 lo = min(a, b);
	vec3 hi = max(a, b);
	float t = max(max(lo.x, max(lo.y, lo.z)), 0.0);
	float end = min(hi.x, min(hi.y, hi.z));
	if (dir.y < 0.0)
		end = min(end, -p.eye.y / dir.y); // the sea
	// Smoke this near is thinned. An eye as high as the trail looks along it, so more is cleared.
	vec2 clear = mix(vec2(6.0, 130.0), vec2(60.0, 380.0), smoothstep(32.0, 55.0, p.eye.y));
	// So far aft, all smoke within the first distance is cleared away.
	if (p.eye.z > 210.0)
		t = max(t, clear.x);
	vec4 total = vec4(0.0);
	if (t < end) {
		float dither = (float((cell.x & 1) * 2 + ((cell.x + cell.y) & 1)) + 0.5) / 4.0;
		float pixel = length(p.right.xyz) * 2.0 / float(size.x);
		float through = 1.0;
		int steps = int(p.right.w);
		float mu = dot(dir, p.to_sun.xyz);
		// Mostly forward, and a little back.
		float phase = mix(0.55, 0.42 * 0.75 / pow(1.5625 - 1.5 * mu * 0.75, 1.5) + 0.42, 0.7);
		bool first = true;
		for (int i = 0; i < steps && t < end && through > 0.04; i++) {
			vec3 at = p.eye.xyz + dir * t;
			Smoke o = look(at);
			if (o.away > 0.3) {
				// Rays that skim along a trail must not use up their steps on it.
				t += max(o.away * 0.85, 0.22 * o.r + 0.006 * t);
				first = true;
				continue;
			}
			// All rays stop at the same distances, a whole power of two apart for each size of
			// trail. Stops that began at the smoke's edge would draw its outline again inside.
			float ratio = exp2(floor(log2(max(mix(0.42, 0.6, smoothstep(60.0, 160.0, o.s)) * o.r, 1.0) * (1.0 + t * 0.002) / max(t, 4.0))));
			float len = t * ratio;
			if (first) {
				first = false;
				t = max(t, 0.5);
				t = exp((floor(log(t) / ratio - dither) + 1.0 + dither) * ratio);
				continue;
			}
			float dens = body(o, o.noise_at, max(pixel * t, len * 0.35) * 2.0, o.s < 140.0);
			// Nothing below the rim.
			dens *= smoothstep(-0.5, 0.4, at.y - p.rims[0].y + 0.3 + 1e3 * step(12.0, o.s));
			if (dens > 0.003) {
				// The trail thins around an eye that is in it, or it would only be a fog.
				float sigma = 0.95 * o.strength * dens * mix(1.0, smoothstep(clear.x, clear.y, t), smoothstep(60.0, 130.0, o.s));
				float gone = 1.0 - exp(-sigma * len);
				// Way out to the light: what is left of the round trail, and the next billow.
				vec2 l = p.to_sun.xy;
				float l2 = max(dot(l, l), 0.05);
				float ql = dot(o.across, l);
				float out_ = (sqrt(max(ql * ql + l2 * (1.0 - min(dot(o.across, o.across), 1.0)), 0.0)) - ql) / l2;
								float next = body(o, o.noise_at + p.to_sun.xyz * mix(1.3, 3.0, clamp(o.s / 150.0, 0.0, 1.0)), 1.0, false);
				float shade = 0.95 * o.strength * o.r * (0.2 * out_ + 0.8 * next * mix(0.4, 1.0, dens));
				float sun = 0.75 * exp(-shade) * phase + 0.25 * exp(-0.25 * shade);
				float sky = (0.62 + 0.38 * clamp(o.across.y, -1.0, 1.0)) * mix(1.0, 0.55, clamp(o.inside, 0.0, 1.0) * min(o.strength * 1.5, 1.0));
				float warm = exp(-o.s / 2.2) * exp(-max(at.y - p.rims[0].y, 0.0) / 2.5) * (0.4 + 0.6 * dens);
				float weight = through * gone;
				total += weight * vec4(mix(sun, warm, p.up.w), sky, 1.0, t / stretch);
				through *= 1.0 - gone;
			}
			t = exp((floor(log(t) / ratio - dither + 0.01) + 1.0 + dither) * ratio);
		}
		// Thin distant smoke melts into the air.
		total *= exp(-total.w / max(total.z, 1e-4) / 2200.0);
	}
	imageStore(smoke_map, cell, total);
	// For each tile: x most cover, y cover, z distance times cover.
	cells[gl_LocalInvocationIndex] = total.zw;
	barrier();
	if (gl_LocalInvocationIndex == 0) {
		vec3 tile = vec3(0.0);
		for (int i = 0; i < 64; i++)
			tile = vec3(max(tile.x, cells[i].x), tile.yz + cells[i] / 64.0);
		imageStore(tile_map, ivec2(gl_WorkGroupID.xy), vec4(tile, 0.0));
	}
}
