shader_type spatial;
render_mode cull_disabled;

// Cloth in the wind, moved by the vertices alone. AtmosphereController sets "phase" and
// "wind"; MaterialEnhancer sets the rest. There are two kinds of cloth:
// - the ensign, a flat sheet centred on its node, with the hoist at its forward edge;
// - the lifeboat covers. On the ship each repeats one mesh, centred on its boat. In the view
//   from the Grand Staircase they are one mesh in ship space, placed by BOATS.
// Every speed below has at most two decimals, so nothing jumps when "phase" wraps.

uniform bool flag = false;
// Hides the model's own stiff ensign.
uniform bool furled = false;
// 1 is the day's breeze. The night's calm keeps a little, from the ship's own speed.
uniform float wind = 1.0;
uniform float phase = 0.0;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D diffuse : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth = 1.0;
uniform float roughness = 0.85;

const float FLY = 3.2;
// The model's weave repeats this many times in a metre.
const float WEAVE = 3.33;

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


// The sheet at "s" metres from the staff and "h" metres above its middle.
vec3 ensign(float s, float h) {
	float out_ = s / FLY;
	float calm = 1.0 - wind;
	float swing = 0.23 * wind * out_ * (0.35 + 0.65 * out_);
	float x = swing * (sin(3.6 * s + 0.55 * h - 8.0 * phase)
		+ 0.36 * sin(6.4 * s - 1.3 * h - 13.0 * phase + 1.0)
		+ 0.30 * sin(1.1 * s - 2.7 * phase));
	// In light air the cloth hangs in soft folds that run down from the head of the hoist.
	x += 0.085 * calm * out_ * sin(4.2 * h + 2.4 * s);
	float sag = mix(0.16, 0.95, calm) * out_ * out_ * (1.0 - 0.10 * h);
	// Waves and droop use up some of the length.
	float along = s * (1.0 - (0.07 * wind + 0.09 * calm) * out_);
	return vec3(x, h - sag, along - 0.5 * FLY);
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
	} else if (flag) {
		float s = VERTEX.z + 0.5 * FLY;
		float h = VERTEX.y;
		vec3 here = ensign(s, h);
		vec3 aft = ensign(s + 0.02, h) - here;
		vec3 up = ensign(s, h + 0.02) - here;
		VERTEX = here;
		NORMAL = normalize(cross(up, aft));
		TANGENT = normalize(aft);
		BINORMAL = normalize(up);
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
	if (flag) {
		vec2 weave = vec2(cloth_position.z, -cloth_position.y) * WEAVE;
		ALBEDO = tint.rgb * texture(diffuse, weave).rgb;
		NORMAL_MAP = texture(relief, weave).rgb;
	} else {
		vec3 p = cloth_position * vec3(2.0, -2.0, 2.0);
		ALBEDO = tint.rgb;
		NORMAL_MAP = texture(relief, p.xy).rgb * axis_weight.z
			+ texture(relief, p.xz).rgb * axis_weight.y
			+ texture(relief, p.zy * vec2(-1.0, 1.0)).rgb * axis_weight.x;
	}
	NORMAL_MAP_DEPTH = relief_depth;
	ROUGHNESS = roughness;
}
