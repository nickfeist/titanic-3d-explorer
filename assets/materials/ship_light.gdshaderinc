// The light around the ship, from tools/blender/bake_ship_light.py: how much sky each place
// sees and from where, and what teak, paint and lamps send back. Bound by ship_light.gd.
// Use: ship_light(place, normal, view direction, IRRADIANCE, RADIANCE) at the end of fragment(),
// all in ship coordinates. Until the map is bound nothing changes.

uniform sampler3D ship_light_sky : filter_linear, repeat_disable, hint_default_white;
uniform sampler3D ship_light_sun : filter_linear, repeat_disable, hint_default_black;
uniform sampler3D ship_light_way : filter_linear, repeat_disable, hint_default_white;
uniform float ship_light_on = 0.0;
uniform float ship_light_night = 0.0;

const float SHIP_LIGHT_SUN = 1.2;      // SUN_MOST of the bake
const float SHIP_LIGHT_LAMP = 0.5;     // LAMP_MOST
const float SHIP_LIGHT_WARMTH = 0.36;   // of the sunlit teak's colour. Eyes discount the rest, as cameras do.
const float SHIP_LIGHT_HAZE = 0.16;    // skylight that finds its way in everywhere
const float SHIP_LIGHT_GAIN = 1.3;     // Four bounces and one cell in front of a wall lose some light
const vec3 SHIP_LAMP = vec3(0.6, 0.31, 0.145); // Paler than the lamps, and part of it only: night was lit by eye before

float ship_light_sheer(float z) {
	float fore = max(-z - 30.0, 0.0) / 104.53;
	float aft = max(z - 50.0, 0.0) / 84.53;
	return 3.962 * fore * fore + 1.77 * aft * aft;
}

/// Where in the map the light on a surface is read: a whole cell in front of it, so that no
/// cell behind a wall or under a deck has a part in it.
vec3 ship_light_at(vec3 place, vec3 normal) {
	place += normal * vec3(0.45, 0.31, 0.6);
	float y = place.y - ship_light_sheer(place.z);
	float layer = y < 8.4 ? y / 1.2 : y < 21.6 ? 7.0 + (y - 8.4) / 0.3 : 51.0 + (y - 21.6);
	return vec3(place.x / 29.7 + 0.5, place.z / 271.8 + 0.5, layer / 60.0);
}

void ship_light(vec3 place, vec3 normal, vec3 view, inout vec4 irradiance, inout vec4 radiance) {
	if (ship_light_on > 0.0) {
		vec3 at = ship_light_at(place, normal);
		vec4 sky = textureLod(ship_light_sky, at, 0.0);
		vec4 sun = textureLod(ship_light_sun, at, 0.0);
		vec4 way = textureLod(ship_light_way, at, 0.0) * 2.0 - 1.0;
		vec3 from = sky.gba * 2.0 - 1.0;
		vec3 mirror = reflect(-view, normal);
		float seen = mix(pow(clamp(sky.r + dot(from, normal), 0.0, 1.0), 0.8), 1.0, mix(SHIP_LIGHT_HAZE, 0.45, ship_light_night));
		float mirrored = clamp(sky.r + dot(from, mirror) * 1.3, 0.0, 1.0);
		vec3 day = sun.rgb * sun.rgb * (SHIP_LIGHT_SUN * SHIP_LIGHT_GAIN) * (1.0 - ship_light_night);
		day = mix(vec3(dot(day, vec3(0.2126, 0.7152, 0.0722))), day, SHIP_LIGHT_WARMTH);
		vec3 lamps = SHIP_LAMP * (sun.a * sun.a * SHIP_LIGHT_LAMP * ship_light_night);
		vec3 bounce = day * max(1.0 + dot(way.xyz, normal), 0.0) + lamps * max(1.0 + way.w * normal.y, 0.0);
		vec3 glint = day * max(1.0 + dot(way.xyz, mirror), 0.0) + lamps * max(1.0 + way.w * mirror.y, 0.0);
		// The engine mixes these with the sky by their alpha: sky * seen + bounce.
		float hid = max(1.0 - seen, 0.002);
		irradiance = vec4(bounce / hid, hid);
		hid = max(1.0 - mirrored, 0.002);
		radiance = vec4(min(glint, vec3(hid * 4.0)) / hid, hid);
	}
}
