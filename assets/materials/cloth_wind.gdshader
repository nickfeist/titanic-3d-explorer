shader_type spatial;
render_mode cull_disabled;

// Cloth and slack lines in the wind, moved by the vertices alone. AtmosphereController sets
// "phase" and "wind"; MaterialEnhancer sets the rest. There are two kinds:
// - the lifeboat covers. On the ship each repeats one mesh, centred on its boat. In the view
//   from the Grand Staircase they are one mesh in ship space, placed by BOATS.
// - "lines": the wireless aerial and its downleads, in a surface that also holds the taut
//   stays. Only places on the aerial's own curves move. They are from rigging() in
//   tools/blender/build_ship_detail.py, and AERIALS() in mast_fittings.py.
// The stern ensign has its own shader, ensign.gdshader.
// Every speed below has at most two decimals, so nothing jumps when "phase" wraps.

uniform bool lines = false;
// Hides the model's own stiff ensign.
uniform bool furled = false;
// 1 is the day's breeze. The night's calm keeps a little, from the ship's own speed.
uniform float wind = 1.0;
uniform float phase = 0.0;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth = 1.0;
uniform float roughness = 0.85;
uniform float metallic = 0.0;

// From tools/blender/lifeboats.py; tests/m3/m4_lifeboats.gd compares them. Distance from the
// centreline and ship z of each pair of boats, then the length and beam of half a hull, the
// distance from one lashing to the next, and that of the gripes from the middle.
const vec2 BOATS[7] = {
	vec2(10.99, -62.03), vec2(11.56, -53.53), vec2(12.26, -45.03),
	vec2(12.15, 33.47), vec2(12.15, 41.97), vec2(12.15, 50.47), vec2(12.15, 58.97)
};
const float HALF_LENGTH = 3.57;
const float HALF_BEAM = 1.27;
const float POST = 0.034;
const float LACE = 0.72;
const float GRIPE = 1.44;

varying vec3 cloth_position;
varying vec3 axis_weight;


// The swing of an aerial wire "x" from the centreline, "t" from its forward to its after end.
vec2 aerial_swing(float x, float t) {
	float wave = sin(2.1 * phase + 0.7 * x) + 0.3 * sin(3.4 * phase + 2.0 * x + 3.0 * t);
	return wind * sin(PI * clamp(t, 0.0, 1.0)) * vec2(0.09, 0.025 * cos(2.1 * phase)) * wave;
}


vec2 line_swing(vec3 at) {
	float x = abs(at.x);
	float t = (at.z + 88.93) / 184.69;
	float y = mix(50.08, 47.41, t) - 7.76 * t * (1.0 - t);
	if (t > 0.0 && t < 1.0 && abs(at.y - y) < 0.12 && min(abs(x - 2.9), abs(x - 0.96)) < 0.06) {
		return aerial_swing(at.x, t);
	}
	// A downlead follows the wire at its head and is still at its foot.
	float u = (at.z + 56.0) / 4.0;
	y = mix(48.47, 20.9, u) - 0.96 * u * (1.0 - u);
	if (u > -0.02 && u < 1.02 && abs(at.y - y) < 0.3) {
		float head = x > 1.3 ? mix(x, 1.3, -u / (1.0 - min(u, 0.99))) : x;
		head = abs(head - 2.9) < abs(head - 0.96) ? 2.9 : 0.96;
		if (abs(x - mix(head, 1.3, u)) < 0.06) {
			return aerial_swing(sign(at.x) * head, 0.178) * (1.0 - u);
		}
	}
	return vec2(0.0);
}


// How far a boat's cover lifts, "at" being across and along from the boat's middle. It stays
// down at the ridge, the gunwale, every lashing and the two gripes, so no rope is ever left
// behind or covered.
float cover_lift(vec2 at, vec2 boat) {
	float d = at.y;
	float half_width = 0.067 + POST + (HALF_BEAM - POST) * pow(max(1.0 - pow(min(abs(d) / HALF_LENGTH, 1.0), 2.7), 0.0), 0.7);
	float across = clamp(abs(at.x) / half_width, 0.0, 1.0);
	float held = sin(PI * across) * sin(PI * (d + 0.5 * LACE) / LACE);
	held *= held * (1.0 - smoothstep(2.3, 2.75, abs(d)));
	held *= smoothstep(0.06, 0.24, abs(abs(d) - GRIPE));
	vec2 place = at + boat;
	float ripple = sin(5.0 * place.y - 3.1 * phase) * 0.6 + sin(8.0 * place.x + 3.0 * place.y - 5.3 * phase) * 0.4;
	return 0.016 * wind * held * (0.5 + 0.5 * ripple);
}


void vertex() {
	cloth_position = VERTEX;
	axis_weight = abs(NORMAL);
	if (furled) {
		VERTEX = vec3(0.0);
	} else if (lines) {
		vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.xy += line_swing(world_pos);
		if (!IN_SHADOW_PASS) {
			// Keep thin aerials and stays ~1 px wide so 4x MSAA and MetalFX never break them into dashes.
			float eye_dist = length(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
			float pixel_world = eye_dist * 2.0 / max(VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1], 1.0);
			VERTEX += NORMAL * min(pixel_world * 0.45, 0.04);
		}
	} else {
		// Godot's own triplanar frame, as on the still canvas.
		TANGENT = normalize(vec3(axis_weight.y + axis_weight.z, 0.0, -axis_weight.x));
		BINORMAL = normalize(vec3(0.0, axis_weight.x + axis_weight.z, -axis_weight.y));
		vec2 boat = abs(MODEL_MATRIX[3].xz);
		vec2 at = VERTEX.xz;
		float side = 1.0;
		if (abs(VERTEX.x) > 5.0) {
			side = sign(VERTEX.x);
			for (int i = 0; i < 7; i++) {
				if (abs(VERTEX.z - BOATS[i].y) < 4.0) {
					boat = BOATS[i];
				}
			}
			at = vec2(abs(VERTEX.x), VERTEX.z) - boat;
		}
		float lift = cover_lift(at, boat);
		float slope_x = (cover_lift(at + vec2(0.01, 0.0), boat) - lift) / 0.01 * side;
		float slope_z = (cover_lift(at + vec2(0.0, 0.01), boat) - lift) / 0.01;
		VERTEX.y += lift;
		NORMAL = normalize(NORMAL - NORMAL.y * vec3(slope_x, 0.0, slope_z));
	}
	axis_weight /= dot(axis_weight, vec3(1.0));
}


void fragment() {
	ALBEDO = tint.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	if (!lines) {
		vec3 p = cloth_position * vec3(2.0, -2.0, 2.0);
		NORMAL_MAP = texture(relief, p.xy).rgb * axis_weight.z
			+ texture(relief, p.xz).rgb * axis_weight.y
			+ texture(relief, p.zy * vec2(-1.0, 1.0)).rgb * axis_weight.x;
		NORMAL_MAP_DEPTH = relief_depth;
	}
}
