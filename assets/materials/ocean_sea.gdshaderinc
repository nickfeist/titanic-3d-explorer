// The North Atlantic, from the wave maps of scripts/world/ocean/ocean_simulation.gd.

#include "ocean_common.gdshaderinc"
#include "ocean_wash.gdshaderinc"
#include "res://scripts/world/sky/night_air.gdshaderinc"

uniform sampler2DArray ocean_slopes : filter_linear_mipmap_anisotropic, repeat_enable; // xy slope, z slope squared, w foam
// The same maps for the shortest waves. Anisotropic filtering there costs 2 ms and shows little.
uniform sampler2DArray ocean_slopes_fine : filter_linear_mipmap, repeat_enable;
uniform sampler2D sea : filter_linear_mipmap, repeat_enable;
uniform float night_mix = 0.0;
#ifdef ROOM
// Middle and half size, in metres from the node, of a part of the room below the sea.
uniform vec4 hollow = vec4(0.0);
#endif
uniform bool wake_enabled = true;
uniform float ring_step = 0.02; // spacing of the mesh as a share of the distance
uniform sampler2D cloud_shade : filter_linear, repeat_disable, hint_default_white; // 18 km of sea, from day_sky.gd
uniform sampler2D star_streaks : filter_linear_mipmap, repeat_enable, hint_default_black; // from night_stars.gd
uniform float star_gain = 0.35;
uniform float reach = 2250.0; // inside every camera's far plane

const float EARTH = 6371000.0;

varying vec2 rest;        // where this water rests, ship coordinates
varying vec2 flat_offset; // how far the waves have moved it
varying float crest;
varying float lit_foam;
varying vec3 scatter;

void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 level = MODEL_MATRIX[3].xyz;
	float high = max(abs(eye.y - level.y), 2.0);
	// Rings around the camera, as dense on the screen near as far, out to the true horizon.
	float near = 0.6 * max(high, 3.0);
	float edge = 1.25 * sqrt(2.0 * EARTH * high);
	// Rings are close where waves have height, up to `rough`, and few beyond it.
	float rough = 640.0;
	float r = UV.x < 0.9 ? near * (exp(log(rough / near + 1.0) * UV.x / 0.9) - 1.0)
		: rough * exp(log(max(edge / rough, 1.5)) * (UV.x - 0.9) * 10.0);
	rest = eye.xz + VERTEX.xz * r;
	float spacing = (r + near) * ring_step;
	vec2 p = rest - vec2(0.0, ocean_drift);
	// Each cascade goes flat before the mesh is too coarse to carry it. Its slopes stay.
	vec4 keep = 1.0 - smoothstep(vec4(6.0, 1.7, 0.45, 0.1), vec4(13.0, 4.6, 1.2, 0.3), vec4(spacing));
	vec3 d = vec3(0.0);
	if (keep.x > 0.0) d += keep.x * textureLod(ocean_displacement, vec3(p / ocean_lengths.x, 0.0), 0.0).xyz;
	if (keep.y > 0.0) d += keep.y * textureLod(ocean_displacement, vec3(p / ocean_lengths.y, 1.0), 0.0).xyz;
	if (keep.z > 0.0) d += keep.z * textureLod(ocean_displacement, vec3(p / ocean_lengths.z, 2.0), 0.0).xyz;
	flat_offset = d.xz;
#ifndef ROOM
	if (wake_enabled) {
		d.y += ship_height(rest + d.xz, spacing, night_mix);
		// Push vertices strictly inside the hull below the waterline instead of using fragment discard,
		// so Early-Z / TBDR hidden-surface removal stays active for the entire ocean pass.
		float hull_margin = max(spacing * 1.5, 1.2);
		if (abs(rest.y) < 130.0 && abs(rest.x) < ocean_hull_beam(rest.y) - hull_margin) {
			d.y -= 6.0;
		}
	}
#endif
#ifdef ROOM
	// A room that reaches below the sea keeps dry: the sheet is pushed down out of its sight.
	vec2 aside = abs(rest - level.xz - hollow.xy);
	if (aside.x < hollow.z && aside.y < hollow.w) d.y -= 8.0;
#endif
	crest = d.y;
	vec3 world = vec3(rest.x, level.y, rest.y) + d;
	world.y -= r * r / (2.0 * EARTH);
	// Water beyond the far plane is drawn nearer, in the same place on the screen.
	vec3 ray = world - eye;
	world = eye + ray * min(1.0, reach / length(ray));
	VERTEX = world - level;
}

// The night sky as calm water shows it: the glow of the air, and the bright stars drawn out.
vec3 mirrored_night(vec3 dir, float lost) {
	dir.y = max(dir.y, 0.0);
	vec2 flat_dir = dir.xz / max(length(dir.xz), 1e-4);
	// Water too far away to show its waves blurs the stars by their slopes.
	float blur = max(length(fwidth(flat_dir)), 2.0 * sqrt(lost) * dir.y) / TAU * 1024.0;
	vec2 at = vec2(atan(dir.x, -dir.z) / TAU, 1.0 - sqrt(clamp(dir.y, 0.00002, 0.99)));
	return night_air(dir) + textureLod(star_streaks, at, log2(max(blur, 1.0))).rgb * star_gain;
}

void fragment() {
	vec2 at = rest + flat_offset;
	vec2 p = rest - vec2(0.0, ocean_drift);
	vec3 to_eye = mat3(INV_VIEW_MATRIX) * VIEW;
	float dist = length(rest - CAMERA_POSITION_WORLD.xz);

	// Gusts darken some acres of water and leave others smooth, so no tile can be seen.
	float gust = textureLod(sea, p / 1130.0, 2.0).b + textureLod(sea, p.yx / 387.0, 2.0).a;
	gust = mix(1.0, clamp(0.55 + gust * 0.5, 0.6, 1.35), 0.8);

	vec4 a = texture(ocean_slopes, vec3(p / ocean_lengths.x, 0.0));
	vec4 b = texture(ocean_slopes, vec3(p / ocean_lengths.y, 1.0));
#ifdef ROOM
	vec4 c = texture(ocean_slopes_fine, vec3(p / ocean_lengths.z, 2.0), -0.7);
#else
	vec4 c = texture(ocean_slopes, vec3(p / ocean_lengths.z, 2.0));
#endif
	vec4 e = texture(ocean_slopes_fine, vec3(p / ocean_lengths.w, 3.0), -0.7);
	vec2 slope = a.xy + b.xy + (c.xy + e.xy) * gust;
	ShipWater ship = no_ship_water();
#ifndef ROOM
	if (wake_enabled) {
		ship = ship_water(sea, at, slope, ocean_drift, night_mix);
		// Water that the propellers have mixed keeps the swell and loses its ripples.
		slope = mix(slope, a.xy + b.xy * 0.7, ship.calm) + ship.slope;
	}
#endif
	// Slope lost to distance comes back as roughness.
	float lost = max(0.0, a.z - dot(a.xy, a.xy)) + max(0.0, b.z - dot(b.xy, b.xy))
		+ (max(0.0, c.z - dot(c.xy, c.xy)) + max(0.0, e.z - dot(e.xy, e.xy))) * gust * gust * (1.0 - ship.calm) * (1.0 - ship.calm);

	// Of rough water seen at a low angle, only the faces turned to the eye show.
	float low = 1.0 - clamp(to_eye.y, 0.0, 1.0);
	vec2 toward = normalize(to_eye.xz + vec2(1e-5));
	slope -= toward * sqrt(lost) * 0.75 * low * low;
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	float facing = dot(n, to_eye);
	n = normalize(n + to_eye * max(0.0, 0.03 - facing) * 1.1);
	facing = max(dot(n, to_eye), 0.0);

	// Whitecaps: young foam is dense, old foam is lace.
	vec2 down = vec2(dot(p, vec2(-0.53, 0.848)), dot(p, vec2(0.848, 0.53)));
	float lace = texture(sea, down * vec2(0.055, 0.11)).b * 0.40 + texture(sea, down.yx * vec2(0.23, 0.17)).a * 0.35
		+ texture(sea, down * vec2(0.71, 0.83)).a * 0.25;
	lace = 0.5 + (lace - 0.5) * 2.6;
	// Only some waves break, picked by a field that does not repeat with the waves.
	float some = textureLod(sea, p / 211.0, 1.0).b * 0.6 + textureLod(sea, p.yx / 83.0, 1.0).a * 0.4;
	some = smoothstep(0.52, 0.66, some + 0.05 * clamp(crest, -0.8, 1.0));
	float cap = clamp((b.w + c.w * 0.4) * some, 0.0, 1.0);
	float foam = mix(smoothstep(1.0 - cap, 1.95 - cap, lace) * 0.95, cap * 0.35, smoothstep(120.0, 700.0, dist));
	foam = max(foam * (1.0 - ship.calm), ship.foam);

	vec3 deep = mix(vec3(0.004, 0.018, 0.034), vec3(0.0012, 0.005, 0.010), night_mix);
	vec3 milky = mix(vec3(0.022, 0.105, 0.120), vec3(0.004, 0.014, 0.02), night_mix);
	// Bubbles under the foam lighten the water around it.
	vec3 body = mix(deep, milky, clamp(sqrt(foam) * 0.6 + max(crest, 0.0) * 0.05, 0.0, 1.0));
	body = mix(body, mix(vec3(0.050, 0.150, 0.155), vec3(0.004, 0.017, 0.020), night_mix), ship.milk);
	scatter = vec3(0.010, 0.062, 0.060) * max(0.0, crest + 0.25) * (1.0 - foam);
	lit_foam = foam;

	// Screen-space reflections lose the windows as they leave the frame.
	// Project the promenade onto the waves and break its glints up with the swell.
	vec3 mirror = reflect(-to_eye, n);
	vec3 glow = vec3(0.0);
	if (night_mix > 0.0) {
		float open_sky = 1.0;
		if (wake_enabled) {
			float side = -mirror.x * sign(at.x);
			float travel = max(abs(at.x) - 13.4, 0.0) / max(side, 0.01);
			float z = at.y + mirror.z * travel;
			float height = travel * mirror.y;
			// No stars where the ship stands in their way.
			open_sky = 1.0 - smoothstep(0.0, 0.05, side) * step(abs(z), 134.0) * (1.0 - smoothstep(15.0, 19.0, height));
			float visible = smoothstep(0.1, 0.42, side) * (1.0 - smoothstep(73.0, 85.0, abs(z)));
			float belt = exp(-abs(height - 15.4) * 0.47);
			float streak = pow(0.5 + 0.5 * cos(0.62832 * (z + 69.0)), 3.0);
			glow += vec3(0.295, 0.135, 0.044) * visible * belt * (0.15 + streak * (0.66 + 0.34 * cos(z * 0.14)));
		}
		// The gain makes up for what the engine takes from a dark mirror at a low angle.
		// Where the ship stands in the way, its own dark side is mirrored.
		RADIANCE = vec4(mirrored_night(mirror, lost) * mix(0.35, 1.0, open_sky) * 1.8, night_mix);
		glow *= night_mix * (1.0 - foam);
		glow += ship.lamplight * foam * night_mix;
	}
	EMISSION = glow;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	ALBEDO = mix(body, vec3(0.74, 0.80, 0.82), foam);
	float polish = mix(0.0011, 0.00004, night_mix);
	ROUGHNESS = mix(pow(polish + lost, 0.25), 0.85, foam);
	// The night sky is so dark that true reflections of it would be lost in the black.
	SPECULAR = mix(mix(0.36, 0.8, night_mix), 0.2, foam);
}

void light() {
	vec3 h = normalize(LIGHT + VIEW);
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.02);
	float nh = clamp(dot(NORMAL, h), 0.001, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	vec3 arriving = LIGHT_COLOR * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL && night_mix < 1.0) {
		arriving *= mix(textureLod(cloud_shade, rest / 18000.0 + 0.5, 0.0).r, 1.0, night_mix);
	}
	// Sea slopes are close to Gaussian, so the glitter path has an end.
	float a = ROUGHNESS * ROUGHNESS;
	float a2 = max(a * a, 1e-4);
	float d = exp((nh * nh - 1.0) / (a2 * nh * nh)) / (PI * a2 * nh * nh * nh * nh);
	float shape = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 1e-3);
	SPECULAR_LIGHT += arriving * min(d * shape * nl, 400.0) * fresnel * (1.0 - lit_foam) * SPECULAR_AMOUNT;
	DIFFUSE_LIGHT += arriving * nl / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		// Sun through a thin crest, seen from its shaded side.
		float through = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * pow(0.5 - 0.5 * dot(LIGHT, NORMAL), 2.0) * 3.0;
		SPECULAR_LIGHT += arriving * scatter * (through + 0.02) / PI;
	}
}
