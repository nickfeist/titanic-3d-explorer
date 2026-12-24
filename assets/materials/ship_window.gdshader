shader_type spatial;
// Windows, portholes, skylights and the dome from outside. Each pane shows a room that is not
// there: the line of sight is followed into a box behind the glass. Every pane finds its room in
// a table (tools/windows/build_window_table.gd) by its place on the ship, so panes of one window
// share a room and nothing changes with the view. Driven by scripts/world/finishes/windows.gd.

const int WINDOW = 0;
const int PORTHOLE = 1;
const int SKYLIGHT = 2;
const int DOME = 3;

// Kinds of room, as in the table.
const int CABIN = 0;
const int PUBLIC = 1;
const int CORRIDOR = 2;
const int WHEELHOUSE = 3;
const int PROMENADE = 4;

uniform int glass = 0;
uniform bool simple = false;    // LOW quality: one flat colour a pane
uniform float lamps = 0.0;      // 0 by day, 1 at night
uniform float daylight = 1.0;
uniform sampler2D window_map : filter_nearest, repeat_disable;
uniform sampler2D window_rooms : filter_nearest, repeat_disable;

// Added when a piece of the ship is drawn in a room's own coordinates.
instance uniform vec3 ship_origin = vec3(0.0);

// How bright things are at night. Walls stay well under 1, where the picture burns out.
const float WALL_LIGHT = 0.95;
const float WALL_CAP = 0.95;     // nothing but the lamp is ever brighter
const float LAMP_LIGHT = 2.6;
const float FAR_LIGHT = 3.4;    // the whole pane, when it is only a point
const vec3 WARM = vec3(1.0, 0.67, 0.36);
const vec3 SKYLIT = vec3(0.80, 0.93, 1.0);

const float CELL = 0.15;
const float ROWS = 134.0;
const float BOTTOM = 1.4;

varying vec3 ship;
varying vec3 facing;
varying flat vec4 room;         // middle along the ship, floor, half width, light
varying flat vec4 nature;       // kind, seed, depth, which way is out
varying flat vec4 pane;         // middle along and up, half width, half height
varying flat float on_side;

float hash(float n) {
	return fract(sin(n * 91.3458 + 1.7) * 47453.5453);
}

float hash2(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

/// 1 inside a box round `c`, soft over `s`.
float block(vec2 p, vec2 c, vec2 h, float s) {
	vec2 d = smoothstep(h + s, h - s, abs(p - c));
	return d.x * d.y;
}

void vertex() {
	ship = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + ship_origin;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
	room = vec4(0.0);
	nature = vec4(0.0, 0.0, 2.0, 1.0);
	pane = vec4(0.0, 0.0, 1.0, 1.0);
	on_side = 1.0;
	if (glass <= PORTHOLE) {
		on_side = glass == PORTHOLE || abs(facing.x) > abs(facing.z) ? 1.0 : 0.0;
		float layer = 6.0;
		float along = ship.x + (ship.z < 0.0 ? 15.0 : (ship.z > 120.0 && ship.z < 124.0 ? 105.0 : 60.0));
		if (on_side > 0.5) {
			along = ship.z + 135.0;
			float ring = abs(ship.x) > 11.0 || glass == PORTHOLE ? 0.0 : (abs(ship.x) > 4.5 ? 1.0 : 2.0);
			layer = ring * 2.0 + (ship.x > 0.0 ? 1.0 : 0.0);
		}
		ivec2 cell = ivec2(int(floor(along / CELL)), int(floor((ship.y - BOTTOM) / CELL) + ROWS * layer));
		vec2 found = texelFetch(window_map, cell, 0).rg * 255.0;
		int id = int(found.x + 0.5) + int(found.y + 0.5) * 256;
		room = texelFetch(window_rooms, ivec2(0, id), 0);
		nature = texelFetch(window_rooms, ivec2(1, id), 0);
		pane = texelFetch(window_rooms, ivec2(2, id), 0);
	}
}

/// Light coming out of the room towards the eye. `at` is on the pane: along, above the floor, 0.
/// `ray` goes in along its third axis. `px` is the size of a pixel in metres.
vec3 look_in(vec3 at, vec3 ray, float px) {
	int kind = int(nature.x + 0.5);
	float seed = nature.y * 100.0;
	float light = room.w * lamps;
	float high = kind == PUBLIC ? 2.9 : 2.45;
	float deep = nature.z;
	float wide = room.z;

	// Paint, by kind of room.
	vec3 wall = mix(vec3(0.72, 0.69, 0.60), vec3(0.62, 0.64, 0.58), hash(seed + 1.0));
	vec3 low_wall = wall * 0.92;
	if (kind == PUBLIC) {
		wall = mix(vec3(0.19, 0.115, 0.07), vec3(0.29, 0.19, 0.12), hash(seed + 1.0));
		low_wall = wall * 0.7;
	} else if (kind == WHEELHOUSE) {
		wall = vec3(0.30, 0.20, 0.12);
		low_wall = wall * 0.7;
	} else if (kind == CABIN && hash(seed + 2.0) > 0.7) {
		low_wall = vec3(0.26, 0.13, 0.065);     // mahogany below white
	}
	vec3 ground = kind == PROMENADE ? vec3(0.34, 0.25, 0.16) : mix(vec3(0.17, 0.08, 0.055), vec3(0.10, 0.11, 0.095), step(0.5, hash(seed + 3.0)));

	// Where the line of sight ends. The room's own middle is 0 along.
	vec3 p = vec3(at.x - room.x, at.y, 0.0);
	vec3 inv = 1.0 / (ray + vec3(equal(ray, vec3(0.0))) * 1e-5);
	float to_side = ((inv.x > 0.0 ? wide : -wide) - p.x) * inv.x;
	float to_level = ((inv.y > 0.0 ? high : 0.0) - p.y) * inv.y;
	float to_back = deep * inv.z;
	float reach = max(min(min(to_side, to_level), to_back), 0.0);
	vec3 hit = p + ray * reach;

	// Lamps under the ceiling: one, or a row in long rooms.
	float pitch = kind == PROMENADE ? 3.2 : (kind == PUBLIC ? 2.6 : 100.0);
	float rows = kind == CORRIDOR ? 2.4 : 100.0;
	vec3 lamp = vec3(kind == CABIN ? (hash(seed + 4.0) - 0.5) * wide * 0.7 : 0.0, high - (kind == PUBLIC ? 0.42 : 0.16), kind == CORRIDOR ? 1.2 : deep * 0.5);
	vec3 near_lamp = lamp;
	if (pitch < 50.0) {
		near_lamp.x = clamp(round(hit.x / pitch) * pitch, -wide + 0.5, wide - 0.5);
	}
	if (rows < 50.0) {
		near_lamp.z = max(round((hit.z - lamp.z) / rows), 0.0) * rows + lamp.z;
	}

	vec3 colour;
	vec3 normal;
	if (reach == to_back) {
		colour = hit.y < 0.95 ? low_wall : wall;
		normal = vec3(0.0, 0.0, -1.0);
		// A door, or a picture, on the far wall.
		float door = block(hit.xy, vec2((hash(seed + 5.0) - 0.5) * wide * 1.2, 0.98), vec2(0.36, 0.98), 0.02 + px);
		colour = mix(colour, kind == PUBLIC ? wall * 0.55 : vec3(0.24, 0.12, 0.06), door * 0.85);
		if (kind == PUBLIC || kind == PROMENADE) {
			// Panelling, or the windows of the inner wall.
			float bay = abs(fract(hit.x / 1.3) - 0.5) * 1.3;
			float panel = smoothstep(0.52 + px, 0.50 - px, bay) * smoothstep(1.0 - px, 1.02 + px, hit.y) * smoothstep(2.3 + px, 2.28 - px, hit.y);
			colour *= mix(1.0, kind == PUBLIC ? 1.35 : 0.45, panel);
		}
	} else if (reach == to_level) {
		colour = inv.y > 0.0 ? vec3(0.74, 0.72, 0.66) : ground;
		normal = vec3(0.0, -sign(ray.y), 0.0);
		if (kind == PROMENADE && inv.y > 0.0) {
			colour *= 0.75 + 0.25 * smoothstep(0.05, 0.09 + px, abs(fract(hit.x / 0.9) - 0.5) * 0.9);
		}
	} else {
		colour = hit.y < 0.95 ? low_wall : wall;
		normal = vec3(-sign(ray.x), 0.0, 0.0);
	}

	// Furniture: soft dark shapes standing at half depth, in front of what is behind them.
	if (kind != CORRIDOR && kind != PROMENADE) {
		float stand = deep * (0.45 + 0.25 * hash(seed + 6.0));
		float to_stand = stand * inv.z;
		if (to_stand < reach) {
			vec3 q = p + ray * to_stand;
			float spread = kind == PUBLIC ? 1.9 : 100.0;
			float slot = pitch < 50.0 ? floor(q.x / spread + 0.5) : 0.0;
			float x = kind == PUBLIC ? q.x - slot * spread : q.x;
			float shift = kind == PUBLIC ? (hash(seed + 7.0 + slot) - 0.5) * 0.3 - 0.3 : (hash(seed + 7.0) - 0.5) * wide;
			float tall = 0.75 + 0.45 * hash(seed + 8.0 + slot);
			float s = 0.03 + px;
			float shape = block(vec2(x, q.y), vec2(shift, tall * 0.5), vec2(0.34, tall * 0.5), s);
			shape = max(shape, block(vec2(x, q.y), vec2(shift + 0.62, 0.36), vec2(0.42, 0.36), s));
			if (kind == WHEELHOUSE) {
				shift = 50.0;
				// The wheel's stand and the telegraphs.
				shape = max(block(q.xy, vec2(0.0, 0.6), vec2(0.16, 0.62), s), smoothstep(0.52 + s, 0.52 - s, length(q.xy - vec2(0.0, 1.05))) * smoothstep(0.40 - s, 0.40 + s, length(q.xy - vec2(0.0, 1.05))));
				shape = max(shape, block(vec2(abs(q.x), q.y), vec2(1.3, 0.6), vec2(0.11, 0.6), s));
			}
			if (shape > 0.01) {
				vec3 cloth = kind == WHEELHOUSE ? vec3(0.07, 0.05, 0.03) : mix(vec3(0.13, 0.055, 0.035), vec3(0.075, 0.085, 0.065), hash(seed + 9.0));
				cloth *= (0.45 + 0.9 * q.y) * (0.8 + 0.4 * smoothstep(0.0, 0.05 + px, abs(fract(q.x * 2.4) - 0.5)));
				colour = mix(colour, cloth, shape);
				hit = mix(hit, q, shape);
				normal = mix(normal, vec3(0.0, 0.5, -0.6), shape);
			}
		}
	}

	// Rugs, wear and grain, seen only close to.
	if (px < 0.02) {
		vec2 on_face = normal.y > 0.5 ? hit.xz * 2.2 : vec2(hit.x + hit.z, hit.y * 0.35) * 3.0;
		colour *= 0.82 + 0.36 * noise(on_face + seed);
	}

	// Lamplight falls off from the lamp, and the walls send some back. Corners are darker.
	vec3 to_lamp = near_lamp - hit;
	float far2 = dot(to_lamp, to_lamp);
	float direct = max(dot(normal, to_lamp) / sqrt(far2 + 0.01), 0.0) / (0.25 + far2 * 0.75);
	float corner = min(min(wide - abs(hit.x), hit.y + 0.05), min(high - hit.y + 0.05, deep - hit.z + 0.05));
	float bounce = 0.17 * (0.55 + 0.45 * smoothstep(0.0, 0.5, corner + (reach == to_back ? 0.3 : 0.15)));
	vec3 seen = colour * WARM * (direct + bounce) * light * WALL_LIGHT * 2.0;

	seen = WALL_CAP * (1.0 - exp(-seen / WALL_CAP));

	// Day comes in at the window and is soon spent.
	float depth_in = max(hit.z, 0.0);
	seen += colour * SKYLIT * daylight * (kind == PROMENADE ? 0.42 : 0.17) * exp(-depth_in * (kind == PROMENADE ? 0.18 : 0.55)) * (normal.y > 0.5 ? 1.5 : 0.8);

	// The lamp itself, a shade of opal glass.
	vec3 shade = near_lamp;
	if (pitch < 50.0) {
		float through = lamp.z * inv.z;
		shade.x = clamp(round((p.x + ray.x * through) / pitch) * pitch, -wide + 0.5, wide - 0.5);
	}
	vec3 off = shade - p;
	float ahead = dot(off, ray);
	float miss = length(off - ray * ahead);
	float size = kind == PUBLIC ? 0.13 : 0.09;
	float bulb = smoothstep(size + 0.015 + px, size - 0.015, miss) * step(0.0, ahead);
	float halo = exp(-miss * miss * 14.0) * 0.16 * step(0.0, ahead);
	seen += WARM * light * (halo + bulb * LAMP_LIGHT);
	seen += vec3(0.5) * bulb * daylight * 0.05;

	// Curtains just inside the glass, blinds in a few, lit through by the lamp.
	vec2 q = (p + ray * 0.07 * inv.z).xy + vec2(room.x - pane.x, 0.0);
	float up = q.y + room.y - pane.y;
	float own = hash(seed + floor(pane.x * 3.0) * (kind == CABIN ? 0.0 : 0.17));
	if (kind == CABIN || kind == PUBLIC) {
		float drawn = own < 0.16 ? 1.02 : (own < 0.80 ? 0.16 + 0.42 * hash(own * 7.0) : 0.0);
		float open = pane.z * (1.0 - drawn);
		float wave = pow(abs(sin(q.x * 38.0 + 1.6 * sin(q.x * 17.0 + seed) + sin(up * 3.0) * 0.3)), 0.7);
		float cloth = drawn > 0.0 ? smoothstep(-0.012 - px, 0.012 + px, abs(q.x) - open - 0.02 * sin(up * 4.0 + seed)) : 0.0;
		if (kind == CABIN && own >= 0.80 && own < 0.92) {
			cloth = smoothstep(-0.01 - px, 0.01 + px, up - pane.w * (1.0 - 1.3 * hash(own * 9.0)));
			wave = 0.8;
		}
		wave = mix(wave, 0.5, smoothstep(0.01, 0.035, px));
		vec3 dye = kind == PUBLIC ? mix(vec3(0.36, 0.11, 0.07), vec3(0.36, 0.25, 0.15), step(0.5, hash(seed + 11.0))) : mix(vec3(0.60, 0.50, 0.34), vec3(0.50, 0.24, 0.15), step(0.72, hash(seed + 11.0)));
		vec3 lit = dye * (WARM * light * (0.12 + 0.40 * wave) + SKYLIT * daylight * (0.05 + 0.13 * wave));
		seen = mix(seen, lit, cloth);
	}
	return seen;
}

/// What the glass shows from the ship's side: the sea and the sky beyond it.
vec3 look_out(vec3 ray) {
	vec3 day = mix(vec3(0.10, 0.16, 0.19), mix(vec3(0.62, 0.68, 0.70), vec3(0.30, 0.46, 0.62), clamp(ray.y * 1.6, 0.0, 1.0)), smoothstep(-0.02, 0.01, ray.y));
	vec3 night = mix(vec3(0.004, 0.006, 0.009), vec3(0.012, 0.016, 0.022), smoothstep(-0.02, 0.02, ray.y));
	return day * daylight * 0.8 + night;
}

void fragment() {
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);    // from the eye to the glass
	vec3 n = normalize(facing);
	float px = length(fwidth(ship)) * 0.7;
	vec3 glow = vec3(0.0);
	vec3 body = vec3(0.0);
	float rough = 0.09;
	float shine = 0.5;
	vec3 bend = vec3(0.0);

	if (glass >= SKYLIGHT) {
		// Milky wired glass between iron ribs, lit from below.
		float rib;
		float under;
		if (glass == DOME) {
			// Its iron ribs are in the model. Fine leading runs between them.
			vec2 c = vec2(ship.x, ship.z + 45.53) / vec2(3.3, 3.8);
			float r = length(c);
			float turn = abs(fract(atan(c.y, c.x) / TAU * 48.0) - 0.5) / 48.0 * TAU * r * 3.5;
			rib = smoothstep(0.010 + px, 0.006, turn) * smoothstep(0.25, 0.35, r);
			rib = max(rib, smoothstep(0.010 + px, 0.006, abs(fract(r * 9.0) - 0.5) / 9.0 * 3.5)) * 0.55 * smoothstep(0.03, 0.01, px);
			under = mix(1.15, 0.16, smoothstep(0.05, 0.95, r)) * (0.8 + 0.4 * noise(ship.xz * 1.1));    // the chandelier hangs in the middle
		} else {
			float bar = abs(fract(ship.z / 0.6) - 0.5) * 0.6;
			rib = smoothstep(0.03 + px, 0.02 - px * 0.3, 0.3 - bar);
			under = 0.55 + 0.25 * noise(ship.xz * 0.5);
		}
		rib *= smoothstep(0.6, 0.15, px);
		float cloud = noise(ship.xz * 2.3 + ship.y) * 0.12;
		body = mix(vec3(0.27, 0.30, 0.29) + cloud, glass == DOME ? vec3(0.10) : vec3(0.58, 0.57, 0.53), rib) * mix(0.35, 1.0, daylight);
		glow = vec3(1.0, 0.62, 0.29) * lamps * (simple ? 0.24 : under * (0.55 + cloud) * (1.0 - 0.93 * rib));
		rough = mix(0.32, 0.55, rib);
	} else {
		vec3 out_dir = on_side > 0.5 ? vec3(nature.w, 0.0, 0.0) : vec3(0.0, 0.0, nature.w);
		n = normalize(vec3(n.x, 0.0, n.z));
		bool inside = dot(n, out_dir) < 0.0;
		vec3 along = on_side > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		// The glass's own direction, on the turn of the bow.
		along = normalize(along - n * dot(along, n));
		vec2 on = vec2((on_side > 0.5 ? ship.z : ship.x) - pane.x, ship.y - pane.y);
		vec2 at = on / pane.zw;
		float edge = glass == PORTHOLE ? length(at) : max(abs(at.x), abs(at.y));
		vec3 paint = nature.x > 0.5 && nature.x < 1.5 ? vec3(0.21, 0.13, 0.08) : vec3(0.42, 0.39, 0.33);
		// What a pane comes to as a whole, for when it is small or the quality is LOW.
		vec3 mean = paint * WARM * lamps * room.w * FAR_LIGHT + paint * SKYLIT * daylight * 0.05;
		float far = smoothstep(0.045, 0.17, px);
		if (simple) {
			mean *= mix(0.3, 1.0, far);
			far = 1.0;
		}
		if (inside && !simple) {
			glow = look_out(eye);
		} else if (far >= 1.0) {
			glow = mean;
		} else {
			// Old drawn glass is not quite flat.
			vec2 w = vec2(on.x * 3.1 + room.x * 7.0, on.y * 1.7);
			float still = smoothstep(0.04, 0.004, px);
			vec2 slope = (vec2(noise(w + vec2(0.35, 0.0)), noise(w + vec2(0.0, 0.35))) - noise(w)) * still;
			bend = (along * slope.x + vec3(0.0, slope.y, 0.0)) * 0.05;
			vec3 ray = normalize(vec3(dot(eye, along) + slope.x * 0.03, eye.y + slope.y * 0.03, max(dot(eye, -n), 0.03)));
			vec3 start = vec3(pane.x + on.x, ship.y - room.y, 0.0);
			if (glass == PORTHOLE) {
				// Thick glass at the end of a tube through the ship's side.
				ray = normalize(vec3(ray.xy * 0.8, ray.z));
				const float R = 0.165;
				const float TUBE = 0.26;
				vec2 end = on + ray.xy / ray.z * TUBE;
				float wall = smoothstep(R - 0.006 - px, R + 0.006 + px, length(end));
				vec3 room_light = look_in(vec3(start.xy + ray.xy / ray.z * TUBE, 0.0), ray, px);
				vec2 d = normalize(ray.xy + vec2(1e-4));
				float b = dot(on, d);
				float run = -b + sqrt(max(b * b - dot(on, on) + R * R, 0.0));
				float depth_in = clamp(run / max(length(ray.xy), 1e-3) * ray.z / TUBE, 0.0, 1.0);
				vec3 tube = vec3(0.62, 0.60, 0.54) * (WARM * lamps * room.w * (0.02 + 0.26 * depth_in * depth_in) + SKYLIT * daylight * mix(0.22, 0.06, depth_in));
				glow = mix(room_light * 0.8, tube, wall);
				// The brass ring that holds the glass, and its shadow.
				float ring = smoothstep(0.84 - px * 4.0, 0.88 + px * 4.0, edge) * still;
				glow = mix(glow * mix(1.0, 0.55, smoothstep(0.66, 0.86, edge)), glow * 0.12, ring);
				body = vec3(0.34, 0.22, 0.09) * ring;
				rough = mix(rough, 0.42, ring);
			} else {
				glow = look_in(start, ray, px);
				glow *= mix(1.0, 0.45, smoothstep(1.0 - 0.05 / pane.w, 1.0, edge) * still);
			}
			// Salt dried where the spray runs off last.
			float rim = glass == PORTHOLE ? (edge - 1.0) * pane.z : max(abs(on.x) - pane.z, abs(on.y) - pane.w);
			float crust = smoothstep(-0.07, 0.015, rim + (noise(on * 31.0 + room.x) - 0.5) * 0.05 - at.y * 0.012) * still;
			crust *= 0.35 + 0.65 * noise(on * 90.0);
			body += vec3(0.62) * crust * 0.07;
			rough += crust * 0.35;
			glow = mix(glow, mean, far);
		}
		// Light that the glass turns back does not come out.
		float grazing = 1.0 - clamp(abs(dot(eye, n)), 0.0, 1.0);
		glow *= 1.0 - 0.85 * pow(grazing, 5.0);
		shine = inside ? 0.25 : 0.5;
	}
	ALBEDO = body;
	// The eye takes in a whole lit window far off, not the walls inside it: brighter with distance.
	EMISSION = glow * mix(vec3(1.0), vec3(4.3, 3.3, 2.1), lamps * smoothstep(12.0, 95.0, length(VERTEX)));
	ROUGHNESS = rough;
	SPECULAR = shine;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bend, 0.0)).xyz);
}
