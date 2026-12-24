shader_type spatial;
// Painted steel outside: the hull's strakes, deckhouse plates, funnel rings and plain fittings.
// Everything is laid out in ship coordinates, so nothing breaks where meshes meet.
// Driven by scripts/world/finishes/paint.gd.

#include "ocean_common.gdshaderinc"
#include "ship_light.gdshaderinc"

const int PLAIN = 0;
const int HULL = 1;
const int WALL = 2;
const int FUNNEL = 3;

uniform int kind = 0;
uniform vec3 paint : source_color = vec3(0.8);
uniform float gloss_roughness = 0.4;
uniform float sheen = 0.5;      // SPECULAR
uniform float salt = 0.0;       // how plainly dried spray shows on this colour
uniform float soot = 0.0;
uniform sampler2D marks : filter_linear_mipmap_anisotropic, repeat_enable; // tools/paint/build_paint_texture.py
uniform sampler2D girth : filter_linear, repeat_disable; // metres along the plating, by z from -135 to 135

// The hull's lines, from the source model: height is measured before the sheer is added.
const float KEEL = 10.54;
const float SHELL_TOP = 22.58;
const float BLACK_TOP = 20.28;  // the gilt line, and the top edge of a strake
const float STRAKE = 1.62;      // plates 6 ft wide, less the lap: no lap then crosses a porthole
const float PLATE = 9.14;       // 30 ft
const vec3 HAWSE = vec3(2.5, 9.3, -127.0);

// Added when a piece of the ship is drawn in a room's own coordinates.
instance uniform vec3 ship_origin = vec3(0.0);

varying vec3 ship;
varying vec3 lie;               // hull only: metres along, metres up without the sheer, top of the wet band

float hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float sheer(float z) {
	float fore = max(-z - 30.0, 0.0) / 104.53;
	float aft = max(z - 50.0, 0.0) / 84.53;
	return 3.962 * fore * fore + 1.77 * aft * aft;
}

/// Share of a pixel `px` wide that a line `w` wide covers at distance d.
float line(float d, float w, float px) {
	return clamp((w + px) * 0.5 - abs(d), 0.0, min(w, px)) / px;
}

/// Slope of a row of rivet heads: xy is the slope, z how much of the pixel is a head.
vec3 rivets(vec2 p, float pitch, float radius) {
	p.x = (fract(p.x / pitch) - 0.5) * pitch;
	float r = length(p) / radius;
	return r < 1.0 ? vec3(p / radius * smoothstep(1.0, 0.75, r), 1.0) : vec3(0.0);
}

void vertex() {
	ship = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + ship_origin;
	lie = vec3(0.0);
	if (kind == HULL) {
		lie.x = textureLod(girth, vec2((ship.z + 135.0) / 270.0, 0.5), 0.0).r;
		lie.y = (ship.y + KEEL) / (1.0 + sheer(ship.z) / SHELL_TOP);
		if (!IN_SHADOW_PASS) {
			lie.z = ocean_height(ship.xz + vec2(sign(ship.x) * 0.6, 0.0));
		}
	}
}

void fragment() {
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 step_x = dFdx(ship);
	vec3 step_y = dFdy(ship);
	vec3 up = abs(normal.y) > 0.97 ? vec3(0.0, 0.0, -1.0) : normalize(vec3(0.0, 1.0, 0.0) - normal * normal.y);
	vec3 along = cross(normal, up);
	// p: metres along and up the surface. px: how much of that a pixel covers.
	vec2 px = max(vec2(abs(dot(step_x, along)) + abs(dot(step_y, along)), abs(dot(step_x, up)) + abs(dot(step_y, up))), vec2(0.0002));
	float pixel = max(px.x, px.y);
	float handed = along.z + along.x * 0.3 < 0.0 ? -1.0 : 1.0; // keeps "along" running aft
	along *= handed;
	vec2 p;
	int form = kind;
	if (kind == HULL) {
		p = lie.xy;
	} else if (abs(normal.y) > 0.8) {
		p = ship.xz;
		form = PLAIN;
	} else {
		p = vec2(abs(normal.x) > abs(normal.z) ? ship.z : ship.x, ship.y);
	}

	vec2 slope = vec2(0.0);
	vec3 colour = paint;
	float rough = gloss_roughness;
	float shade = 0.0;     // thin shadows in laps and seams
	float grime = 0.0;
	float rust = 0.0;
	float white = 0.0;     // dried salt
	float seed = 0.5;
	float close = 1.0 - smoothstep(0.004, 0.014, pixel);
	float middle = 1.0 - smoothstep(0.03, 0.16, pixel);
	float far = 1.0 - smoothstep(0.25, 0.7, pixel);

	if (form == HULL) {
		float level = (BLACK_TOP - p.y) / STRAKE;
		float row = floor(level);
		float below = (level - row) * STRAKE;          // from the strake's top edge
		if (p.y > BLACK_TOP) {
			row = -1.0;
			below = SHELL_TOP - p.y;
		}
		float tall = row < 0.0 ? SHELL_TOP - BLACK_TOP : STRAKE;
		float outer = mod(row, 2.0);                   // in-and-out strakes
		float reach = p.x / PLATE + mod(row, 2.0) * 0.5 + mod(floor(row * 0.5), 2.0) * 0.25 + hash(vec2(row, 3.0)) * 0.08;
		float column = floor(reach);
		float butt = (reach - column - 0.5) * PLATE;
		butt = (0.5 * PLATE - abs(butt)) * sign(butt); // signed distance to the nearest butt
		seed = hash(vec2(column + (p.x > 0.0 ? 0.0 : 71.0), row + (ship.x > 0.0 ? 0.0 : 37.0)));
		float edge = min(below, tall - below);
		// The outer plate's edge catches light above and throws a thin shadow below.
		float lap_low = line(below - 0.012, 0.024, px.y) * (1.0 - outer);
		float lap_high = line(tall - below - 0.012, 0.024, px.y) * (1.0 - outer);
		shade += (lap_low * 0.75 + line(below - 0.045, 0.05, px.y) * (1.0 - outer) * 0.35 + lap_high * 0.4) * far;
		slope.y += (lap_low * 0.10 - lap_high * 0.10) * middle;
		shade += line(butt, 0.007, px.x) * 0.55 * middle;
		// Plates sag a little between the frames, 3 ft apart. It shows in glancing light only.
		float frame = p.x / 0.914 * TAU;
		float belly = sin(clamp(below / tall, 0.0, 1.0) * PI);
		slope += vec2(cos(frame) * belly * 0.0038, 0.0) * (0.35 + seed) * middle;
		slope += (vec2(seed, hash(vec2(seed * 91.0, row))) - 0.5) * vec2(0.004, 0.006) * far;
		if (close > 0.0) {
			// Laps double riveted, butts treble. The heads are nearly flush.
			vec3 heads = vec3(0.0);
			if (edge < 0.15) {
				heads = rivets(vec2(p.x, edge - 0.045), 0.092, 0.015) + rivets(vec2(p.x + 0.046, edge - 0.105), 0.092, 0.015);
			} else if (abs(butt) < 0.23) {
				float b = abs(butt) - 0.05;
				float lane = clamp(floor(b / 0.066 + 0.5), 0.0, 2.0);
				heads = rivets(vec2(p.y + lane * 0.046, b - lane * 0.066), 0.092, 0.015).yxz;
			}
			slope += heads.xy * 0.16 * close;
			rough += heads.z * 0.04 * close;
		}
	} else if (form == WALL) {
		// Plates as tall as the deck, 6 ft wide: only upright seams, with one row of small rivets.
		float reach = p.x / 1.83 + 0.37;
		float column = floor(reach);
		seed = hash(vec2(column, floor(ship.x * 0.2) + 9.0));
		float seam = (fract(reach) - 0.5) * 1.83;
		seam = (0.915 - abs(seam)) * sign(seam);
		shade += line(seam, 0.006, px.x) * 0.38 * middle;
		slope.x += line(seam - 0.004, 0.010, px.x) * 0.25 * close;
		slope += vec2((seed - 0.5) * 0.006, 0.0) * far;
		slope.x += cos(p.x / 0.61 * TAU) * 0.0025 * middle;
		if (close > 0.0 && abs(seam) < 0.06) {
			vec3 heads = rivets(vec2(p.y, abs(seam) - 0.03), 0.075, 0.009).yxz;
			slope += heads.xy * vec2(sign(seam), 1.0) * 0.30 * close;
		}
	} else if (form == FUNNEL) {
		float place = ship.z < -42.0 ? -105.60 : ship.z < -7.0 ? -70.86 : ship.z < 28.0 ? -35.20 : 0.0;
		vec2 q = vec2(ship.x, ship.z - (46.36 + place + 0.0345 * (ship.y - 20.0)));
		float t = ship.y + 0.0345 * q.y - (place < -100.0 ? 22.58 : 22.30); // up the leaning funnel
		float radius = length(q / vec2(2.92, 3.74));
		if (radius > 0.94 && radius < 1.06 && ship.y > 20.2) {
			float angle = atan(q.x / 2.92, q.y / 3.74);
			float s = angle * 3.35;
			float ring = floor(t / 2.545);
			float up_ring = t - ring * 2.545;          // from the modelled band below
			// Eight plates to a ring, set over by half a plate from ring to ring.
			float wide = TAU * 3.35 / 8.0;
			float reach = s / wide + mod(ring, 2.0) * 0.5 + 0.25;
			float seam = (fract(reach) - 0.5) * wide;
			seam = (0.5 * wide - abs(seam)) * sign(seam);
			seed = hash(vec2(mod(floor(reach), 8.0), ring + place));
			shade += line(seam, 0.012, px.x) * 0.5 * middle + line(seam - 0.03, 0.05, px.x) * 0.14 * middle;
			slope.x += line(seam - 0.006, 0.014, px.x) * 0.45 * close;
			slope += (vec2(seed, hash(vec2(seed * 57.0, ring))) - 0.5) * vec2(0.012, 0.008) * far;
			slope.x += sin(s * 3.1 + seed * 6.0) * 0.004 * middle;
			if (close > 0.0) {
				vec3 heads = vec3(0.0);
				float band = min(abs(up_ring - 0.17), abs(2.545 - up_ring - 0.13));
				if (band < 0.02) {
					heads = rivets(vec2(s, abs(up_ring - 0.17) < 0.02 ? up_ring - 0.17 : 2.545 - up_ring - 0.13), 0.085, 0.013);
				} else if (abs(seam) < 0.09) {
					heads = rivets(vec2(t, abs(seam) - 0.045), 0.085, 0.013).yxz;
				}
				slope += heads.xy * 0.4 * close;
			}
			// Soot from the rim: a breath over the black, and a few thin streaks on the buff below.
			float fall = 20.45 - t;                    // below the rim
			float streak = texture(marks, vec2(s / 9.0, t / 21.0)).a;
			float aft = 0.65 + 0.35 * q.y / 3.74;
			grime += soot * aft * (exp(-max(fall, 0.0) / 1.1) * 0.8
				+ exp(-max(fall - 4.5, 0.0) / 1.7) * smoothstep(0.62, 1.0, streak) * 0.42);
		} else {
			form = PLAIN;
		}
	}

	// The film of paint: brush marks close by, and clouds in its polish at every distance.
	vec4 film = texture(marks, p / 7.3);
	vec4 broad = texture(marks, p / vec2(47.0, 31.0) + 0.37);
	float cloud = (film.b - 0.5) * 0.6 + (broad.b - 0.5) * 0.9;
	if (close > 0.0) {
		vec4 brush = texture(marks, p / 0.62);
		slope += (brush.rg - 0.5) * 0.045 * close;
		rough += (brush.b - 0.5) * 0.05 * close;
	}
	rough += cloud * (kind == HULL ? 0.055 : 0.11);
	colour *= 1.0 + cloud * 0.07 + (seed - 0.5) * 0.05 * far;

	if (kind == WALL) {
		// Small runs where rain leaves the edges, hardly darker than the paint.
		grime += smoothstep(0.90, 1.0, texture(marks, vec2(p.x / 5.0, p.y / 13.0)).a) * 0.07 * middle;
	}
	if (kind == HULL) {
		float runs = texture(marks, vec2(p.x / 11.0, p.y / 23.0)).a;
		float fine = texture(marks, vec2(p.x / 3.1, p.y / 9.0)).a;
		// Scuppers at the deck edge and discharges low down, some 14 m apart. Places are estimates.
		for (int i = 0; i < 2; i++) {
			float spacing = i == 0 ? 14.0 : 19.0;
			float mouth = i == 0 ? BLACK_TOP - 0.35 : 14.1;
			float cell = floor(p.x / spacing);
			vec2 pick = vec2(hash(vec2(cell, float(i) + sign(ship.x))), hash(vec2(cell + 40.0, float(i) - sign(ship.x))));
			float off = p.x - (cell + 0.2 + 0.6 * pick.x) * spacing;
			float down = mouth - p.y;
			if (down > 0.0 && pick.y > 0.35) {
				float width = 0.10 + 0.05 * down;
				float trail = exp(-off * off / (width * width)) * exp(-down / (1.0 + 2.0 * pick.y)) * smoothstep(0.0, 0.1, down);
				white += trail * (0.3 + 0.7 * fine) * 0.55;
			}
		}
		// Rust and mud washed from the anchor and its hawse pipe.
		vec3 from = vec3(abs(ship.x), ship.yz) - HAWSE;
		float down = max(-from.y, 0.0);
		float trail = exp(-pow(from.z / (0.45 + 0.09 * down), 2.0)) * exp(-down / 2.6) * smoothstep(0.9, 0.0, from.y);
		rust = trail * smoothstep(0.35, 1.0, fine) * 0.5;

		// Dried spray, thicker near the water, with a ragged top.
		float above = ship.y;
		white += exp(-max(above - 0.8, 0.0) / 2.3) * (0.55 + 0.45 * smoothstep(0.35, 1.0, runs)) * (0.2 + 0.8 * broad.b) * 0.6;
		// Wet as high as the last few waves came.
		float reach = max(lie.z + 0.25, 0.55) + (film.b - 0.5) * 0.7 + (fine - 0.5) * 0.08;
		float wet = 1.0 - smoothstep(-0.45 - pixel, 0.40 + pixel, above - reach);
		white *= 1.0 - wet;
		colour *= mix(1.0, 0.68, wet);
		rough = mix(rough, 0.14, wet * 0.85);
		slope *= 1.0 - 0.4 * wet;
	}

	colour = mix(colour, vec3(0.42, 0.44, 0.45), clamp(white * salt, 0.0, 1.0));
	rough += white * salt * 0.9;
	colour = mix(colour, vec3(0.11, 0.045, 0.018), rust);
	rough += rust * 0.4;
	colour = mix(colour, vec3(0.016, 0.0145, 0.013), clamp(grime, 0.0, 0.9));
	rough = mix(rough, 0.85, clamp(grime, 0.0, 1.0));
	colour *= 1.0 - clamp(shade, 0.0, 0.85);

	vec3 bent = normalize(normal - along * slope.x - up * slope.y);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	ALBEDO = colour;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	SPECULAR = sheen * (1.0 - 0.7 * clamp(shade, 0.0, 1.0));
	METALLIC = 0.0;

	vec4 map_irradiance = vec4(0.0);
	vec4 map_radiance = vec4(0.0);
	ship_light(ship, normal, normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz), map_irradiance, map_radiance);
	IRRADIANCE = map_irradiance;
	RADIANCE = map_radiance;
}
