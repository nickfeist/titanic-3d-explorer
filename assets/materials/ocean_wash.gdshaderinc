// The ship's marks on the sea: raised water, foam and wake. The maps are in ship coordinates
// and stand still. The foam's own texture lies on the water and moves aft with it.
// Mip levels are chosen from the mean size of a pixel. Anisotropic filtering cost 1 ms more
// and foam does not show the difference.
// tools/sea/build_wash_textures.py makes the maps, and scripts/world/ship_wash.gd sets them.

uniform sampler2D wash_near : filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform sampler2D wash_far : filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform sampler2D wash_foam : filter_linear_mipmap, repeat_enable, hint_default_black;

struct ShipWater {
	vec2 slope;
	float foam;
	float milk; // air bubbles mixed into the water
	float calm; // 1 where the propellers have smoothed the ripples
	vec3 lamplight; // from decks and windows, by night
};

ShipWater no_ship_water() {
	return ShipWater(vec2(0.0), 0.0, 0.0, 0.0, vec3(0.0));
}

vec2 wash_near_uv(vec2 p) {
	return vec2(abs(p.x) / 40.0, (p.y + 146.0) / 320.0);
}

vec2 wash_far_uv(vec2 p) {
	return vec2(abs(p.x) / 384.0, sqrt(max(p.y + 150.0, 0.0) / 2600.0));
}

/// How much of the near map to use.
float wash_nearness(vec2 p) {
	return (1.0 - smoothstep(33.0, 39.0, abs(p.x))) * (1.0 - smoothstep(158.0, 173.0, p.y)) * step(-145.8, p.y);
}

/// How far the ship raises the water at `p`, in m. `spacing` is the size of the mesh there.
float ship_height(vec2 p, float spacing, float night) {
	if (abs(p.x) > 383.0 || p.y < -149.0 || p.y > 2440.0) return 0.0;
	float near = wash_nearness(p);
	float h = 0.0;
	if (near > 0.0) h += near * textureLod(wash_near, wash_near_uv(p), log2(max(spacing * 5.0, 1.0))).r;
	if (near < 1.0) h += (1.0 - near) * textureLod(wash_far, wash_far_uv(p), log2(max(spacing, 1.0))).r;
	return h * mix(1.0, 0.72, night);
}

/// One channel of foam.png, `tile` metres wide.
float wash_tile(vec2 q, float tile, float pixel, int channel) {
	return textureLod(wash_foam, q / tile, log2(max(pixel * 1024.0 / tile, 1.0)))[channel];
}

/// Bubbles and lace over a share `cover` of the water. `q` moves with it, `pixel` is in m.
float wash_lace(vec2 q, float cover, float old, float pixel, out float churn) {
	churn = wash_tile(q, 15.7, pixel, 1);
	// Heaps some metres across, so that a wide wash is no even sheet.
	float heaps = wash_tile(q.yx + 7.0, 53.0, pixel, 1);
	cover = clamp(cover * (0.62 + 0.76 * heaps), 0.0, 0.96);
	float young = 0.5;
	float worn = 0.5;
	if (old < 0.98) young = churn * 0.5 + wash_tile(q.yx, 6.1, pixel, 0) * 0.5;
	if (old > 0.02) worn = wash_tile(q, 27.0, pixel, 2) * 0.55 + wash_tile(q + 4.2, 11.3, pixel, 0) * 0.45;
	float v = 0.5 + (mix(young, worn, old) - 0.5) * 1.4;
	float foam = smoothstep(1.0 - cover - 0.10, 1.0 - cover + 0.58, v);
	foam *= 0.62 + 0.38 * mix(churn, heaps, 0.4);
	return mix(foam, cover * 0.62, smoothstep(0.35, 2.6, pixel));
}

ShipWater ship_water(sampler2D sea_map, vec2 at, vec2 flow, float drift, float night) {
	ShipWater w = no_ship_water();
	vec2 dx = dFdx(at);
	vec2 dy = dFdy(at);
	float x = abs(at.x);
	// Outside the wedge that the ship's waves fill, the sea is its own.
	float wedge = x - 24.0 - 0.5 * max(at.y + 134.5, 0.0);
	if (x > 383.0 || at.y < -149.0 || at.y > 2440.0 || wedge > 0.0) return w;
	float pixel = sqrt(length(dx) * length(dy));
	vec2 q = at - vec2(0.0, drift);
	float aft = max(at.y + 134.5, 0.0);
	float run = at.y - 118.0;
	// Edges wander more the longer the water has been stirred.
	vec2 stray = textureLod(sea_map, q / 47.0, 1.0).ba + textureLod(sea_map, q.yx / 171.0, 0.0).ba - 1.0;
	vec2 p = at + stray * clamp(aft * 0.022, 0.4, 7.0) + flow * 1.2;

	vec4 map = vec4(0.0);
	float near = wash_nearness(p);
	if (near > 0.0) map += near * textureLod(wash_near, wash_near_uv(p), log2(max(pixel * 6.0, 1.0)));
	if (near < 1.0) map += (1.0 - near) * textureLod(wash_far, wash_far_uv(p), log2(max(pixel, 1.0)));
	// Far waves are drawn steeper than they stand, or the sea's own would hide them.
	w.slope = vec2(map.y * sign(at.x) * smoothstep(0.0, 2.0, x), map.z) * mix(1.0, 0.72, night) * mix(3.0, 1.0, near) * (1.0 - smoothstep(-20.0, 0.0, wedge));

	float wide = 8.5 + 0.55 * sqrt(max(run, 0.0));
	float lane = (1.0 - smoothstep(0.65, 1.1, abs(p.x) / wide)) * smoothstep(0.0, 25.0, run);
	float end = 1.0 - smoothstep(1500.0, 2350.0, at.y);
	w.calm = lane * end * smoothstep(20.0, 130.0, run) * 0.85;
	w.milk = lane * (0.8 * exp(-max(run, 0.0) / 120.0) + 0.05 * end);

	float cover = map.a * mix(1.0, 0.62, night);
	if (cover > 0.004) {
		// Patches as large as a room, at two sizes, so that nothing repeats.
		float patchy = wash_tile(q, 91.0, pixel, 3) * 0.55 + wash_tile(q.yx, 233.0, pixel, 3) * 0.45;
		cover = clamp(cover * (0.45 + 1.1 * patchy), 0.0, 0.97);
		float old = run > 0.0 ? smoothstep(0.0, 240.0, run) : smoothstep(25.0, 170.0, aft);
		float churn;
		w.foam = wash_lace(q, cover, old, pixel, churn);
		// Starlight shows it only faintly. Near the ship the lamps do.
		w.foam *= mix(1.0, 0.55, night);
		w.milk = max(w.milk, 0.32 * sqrt(cover) * (1.0 - old * 0.5));
		// Fresh foam is a heap of water and has lit and shaded sides.
		float heap = w.foam * (1.0 - smoothstep(0.1, 0.8, pixel));
		if (heap > 0.0) w.slope += heap * (wash_tile(q + vec2(0.19, 0.0), 15.7, pixel, 1) - churn) * vec2(-1.5, 0.9);
		float out_board = max(x - 13.0, 0.0);
		w.lamplight = vec3(0.080, 0.042, 0.017) * exp(-out_board / 9.0) * (1.0 - smoothstep(75.0, 128.0, abs(at.y)));
	}
	return w;
}
