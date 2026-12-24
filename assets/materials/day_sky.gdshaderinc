// The April afternoon: clear air from a table (tools/sky/build_sky_textures.py), thin cirrus,
// and the cumulus map that scripts/world/sky/day_sky.gd keeps drawing a few rows at a time.
// Colours are on the scale of the ship's own sunlight.
// Avoid TIME, and set uniforms rarely: each makes the engine redo the radiance map. What
// changes in every frame comes in the texture `sky_state` instead.

uniform sampler2D air : filter_linear, repeat_disable;
uniform sampler2D cirrus : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray cloud_map : filter_linear, repeat_disable;
uniform sampler2D sky_state : filter_nearest, repeat_disable;
uniform bool clouds_ready = false;
uniform vec3 to_sun = vec3(0.668, 0.407, 0.623);
uniform float radiance_turn = 0.0; // changed to refresh the radiance map

const float AIR_GAIN = 1.55;
const vec3 SUNLIGHT = vec3(0.70, 0.575, 0.42);   // on a cloud, spread over all directions
const vec3 SKYLIGHT = vec3(0.34, 0.44, 0.58);    // on a cloud from the sky and the sea
// Keeps the ship's ambient light as it was with the photographed sky.
const vec3 AMBIENT_GRADE = vec3(1.0);

float sky_reach(float y, float height) {
	return 2.0 * height / (y + sqrt(y * y + 2.0 * height / 6371000.0));
}

vec3 clear_air(vec3 dir) {
	vec2 flat_dir = normalize(dir.xz + vec2(1e-6));
	float turn = acos(clamp(dot(flat_dir, normalize(to_sun.xz)), -1.0, 1.0)) / PI;
	float lift = asin(clamp(dir.y, 0.0, 1.0)) / (0.5 * PI);
	vec2 uv = vec2(turn, 1.0 - sqrt(lift));
	return textureLod(air, (uv * 255.0 + 0.5) / 256.0, 0.0).rgb * AIR_GAIN;
}

vec4 cumulus(vec3 dir, float layer, vec2 moved) {
	// Where this piece of cloud was, or will be, when the map was drawn.
	float far = sky_reach(dir.y, 1350.0);
	dir = normalize(vec3(dir.x * far + moved.x, max(dir.y, 0.0) * far, dir.z * far + moved.y));
	vec2 p = dir.xz / (abs(dir.x) + dir.y + abs(dir.z));
	vec2 q = vec2(p.x + p.y, p.x - p.y);
	float m = max(max(abs(q.x), abs(q.y)), 1e-5);
	q *= (1.0 - pow(max(1.0 - m, 0.0), 0.7)) / m;
	return textureLod(cloud_map, vec3(q * 0.5 + 0.5, layer), 0.0);
}

vec3 day_sky(vec3 dir, bool for_radiance) {
	vec3 up = normalize(vec3(dir.x, max(dir.y, 0.0), dir.z));
	vec3 clear = clear_air(up);
	// Haze has the colour of the air at the horizon, a little evened out.
	vec3 haze = clear_air(normalize(vec3(up.x, 0.022, up.z)));
	vec3 color = mix(clear, haze, exp(-up.y * 42.0));

	float along = clamp(dot(up, to_sun), -1.0, 1.0);
	float off = acos(along);
	// A glow around the sun from haze and thin ice.
	vec3 warm = vec3(1.0, 0.86, 0.68);
	color += warm * (0.55 * exp(-off * 13.0) + 0.16 * exp(-off * 4.2));
	vec3 disc = vec3(0.0);
	if (!for_radiance) {
		color += warm * 2.2 * exp(-off * 60.0);
		disc = vec3(40.0, 34.0, 26.0) * smoothstep(0.0056, 0.0043, off);
	}

	vec4 now = clouds_ready ? texelFetch(sky_state, ivec2(0, 0), 0) : vec4(0.0);
	vec4 ice_moved = clouds_ready ? texelFetch(sky_state, ivec2(2, 0), 0) : vec4(0.0);

	// Cirrus at 8.5 km.
	float ice_far = sky_reach(up.y, 8500.0);
	vec2 ice_at = up.xz * ice_far - ice_moved.xy;
	ice_at = vec2(dot(ice_at, vec2(0.82, 0.57)), dot(ice_at, vec2(-0.57, 0.82)));
	float ice = texture(cirrus, ice_at / 61000.0).r * 0.75;
	ice *= 0.45 + 1.1 * texture(cirrus, ice_at.yx / 23700.0 + 0.31).r;
	ice += texture(cirrus, ice_at / 17300.0 + 0.6).r * 0.13 * smoothstep(0.0, 0.3, ice);
	ice = clamp(ice, 0.0, 1.0) * 0.62 * smoothstep(0.015, 0.16, up.y);
	vec3 ice_color = vec3(0.80, 0.80, 0.80) + warm * 1.1 * exp(-off * 3.4);
	color = mix(color, ice_color, ice);
	disc *= 1.0 - 0.6 * ice;

	if (clouds_ready) {
		vec4 moved = texelFetch(sky_state, ivec2(1, 0), 0);
		vec4 cloud = mix(cumulus(up, now.x, -moved.xy), cumulus(up, now.y, moved.zw), now.z);
		if (cloud.z > 0.001) {
			float far = cloud.w / cloud.z;
			vec3 lit = SUNLIGHT * cloud.x + SKYLIGHT * cloud.y;
			// Air between us and the cloud.
			float veil = 1.0 - exp(-far / 34.0);
			vec3 between = mix(color, haze, 0.6);
			color = color * (1.0 - cloud.z) + mix(lit, between * cloud.z, veil);
			disc *= pow(1.0 - min(cloud.z, 1.0), 2.0);
		}
	}
	color += disc;
	// The last degree sinks into haze, and so does the far sea.
	color = mix(color, haze, exp(-up.y * 95.0));
	if (for_radiance) {
		color = min(color, vec3(2.5)) * AMBIENT_GRADE;
	}
	return mix(vec3(0.038, 0.076, 0.103), color, smoothstep(-0.08, 0.0, dir.y));
}
