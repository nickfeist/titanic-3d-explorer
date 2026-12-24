shader_type spatial;
render_mode cull_back;

// Glass of a deck lamp or a navigation light. By day it is faint white glass. At night a hot
// core shows in it where the filament is. scripts/world/deck_lamps.gd sets the values.

uniform float lit : hint_range(0.0, 1.0) = 0.0;
uniform vec3 centre;
uniform int kind = 0; // 0: the centre is in each vertex, 1: in `centre`, 2: not known
uniform vec3 tint = vec3(0.0); // colour of a navigation light
uniform vec4 arc = vec4(0.0, 0.0, 4.0, 0.1); // middle x and z, half the arc and its edge in radians

varying flat vec3 core;
varying vec3 at;

void vertex() {
	core = kind == 0 ? CUSTOM0.xyz : centre;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	bool coloured = tint.r + tint.g + tint.b > 0.0;
	ALBEDO = coloured ? mix(vec3(0.10), tint, 0.35) * 0.5 : vec3(0.62, 0.58, 0.49);
	ROUGHNESS = 0.16;
	SPECULAR = 0.5;
	vec3 way = normalize(at - CAMERA_POSITION_WORLD);
	float off;
	if (kind == 2) {
		off = (1.0 - facing) * 0.09;
	} else {
		// How near the line of sight passes to the filament, a short upright loop.
		vec3 to = core - CAMERA_POSITION_WORLD;
		vec3 miss = to - way * dot(to, way);
		miss.y *= 0.62;
		off = length(miss);
	}
	float hot = exp(-pow(off / 0.019, 2.0));
	float body = exp(-pow(off / 0.052, 2.0));
	vec3 glow = vec3(1.0, 0.44, 0.13) * (0.42 + 0.35 * facing) + vec3(1.0, 0.56, 0.22) * body * 1.5 + vec3(1.0, 0.78, 0.48) * hot * 5.0;
	if (coloured) {
		vec2 seen = normalize(CAMERA_POSITION_WORLD.xz - at.xz);
		float turned = acos(clamp(dot(seen, arc.xy), -1.0, 1.0));
		float shown = 1.0 - smoothstep(arc.z - arc.w, arc.z + arc.w, turned);
		glow = (tint * (0.5 + 1.4 * body) + mix(tint, vec3(1.0), 0.35) * hot * 3.0) * mix(0.03, 1.0, shown);
	}
	EMISSION = glow * lit;
}
