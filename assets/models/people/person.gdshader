shader_type spatial;
render_mode cull_back;

// One material for a whole person. Indoors the diffuse lamplight is baked into the rooms,
// so people take theirs from a small grid measured from the same bake
// (tools/blender/people/build_light_grids.py). Parameter names shared with
// room_surface.gdshaderinc are driven by RoomLighting. Out on deck every light is live.
uniform sampler2D color : source_color, filter_linear_mipmap_anisotropic;  // a: .25 dyed cloth, .4 other cloth and hair, 1 skin
uniform sampler2D relief : hint_default_white, filter_linear_mipmap_anisotropic; // rg normal, b contact, a roughness
uniform vec3 tint = vec3(1.);

uniform bool baked = false;
uniform sampler3D grid_day : filter_linear, repeat_disable;   // r: root of the mean, gba: direction
uniform sampler3D grid_lamp : filter_linear, repeat_disable;
uniform mat4 room_from_world = mat4(1.);
uniform vec3 grid_low = vec3(0.);
uniform vec3 grid_size = vec3(1.);
uniform float grid_scale = 1.;
uniform float night_mix = 0.;
uniform vec3 day_light = vec3(.93, .97, 1.);
uniform vec3 lamp_light = vec3(1., .74, .47);
uniform float day_gain = 1.2;
uniform float lamp_gain = 1.75;
uniform float day_lamp_share = .42;
// Heads stand in the open, nearer to the lamps than the floor and chairs that the grid was
// measured from, so people get a little more light than those surfaces did.
uniform float room_gain = 1.3;
// White paint and pale planks send lamplight back into the shaded side of people on deck.
uniform float deck_bounce = .34;

varying vec3 place;

void vertex() {
	place = ((room_from_world * (MODEL_MATRIX * vec4(VERTEX, 1.))).xyz - grid_low) / grid_size;
}

float gathered(sampler3D grid, vec3 at, vec3 n) {
	vec4 v = texture(grid, at.xzy);  // Layers of the picture are heights
	vec3 way = v.gba * 2. - 1.;
	return max(v.r * v.r * grid_scale * (1. + dot(way, n)), 0.);
}

void fragment() {
	vec4 c = texture(color, UV);
	vec4 r = texture(relief, UV);
	float skin = smoothstep(.45, .85, c.a);
	ALBEDO = c.rgb * mix(tint, vec3(1.), smoothstep(.29, .37, c.a)); // Dyes the main cloth only
	vec2 slope = r.rg * 2. - 1.;
	NORMAL_MAP = vec3(r.rg, .5 + .5 * sqrt(max(1. - dot(slope, slope), 0.)));
	NORMAL_MAP_DEPTH = 1.;
	ROUGHNESS = r.a;
	SPECULAR = mix(.35, .42, skin);
	AO = pow(r.b, mix(.75, .4, skin)); // Hats would hide faces in a dim room
	AO_LIGHT_AFFECT = .25;
	BACKLIGHT = vec3(skin, 0., 0.);
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	if (baked) {
		vec3 local = normalize(mat3(room_from_world) * n);
		float d = gathered(grid_day, place, local);
		float l = gathered(grid_lamp, place, local);
		IRRADIANCE = vec4((day_light * d * day_gain * (1. - night_mix)
				+ lamp_light * l * lamp_gain * mix(day_lamp_share, 1., night_mix)) * room_gain, 1.);
	} else {
		IRRADIANCE = vec4(0.);
	}
}

void light() {
	float skin = BACKLIGHT.r;
	float raw = dot(NORMAL, LIGHT);
	float facing = max(raw, 0.);
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, .012);
	float nh = max(dot(NORMAL, h), 0.);
	float d = nh * nh * (a * a - 1.) + 1.;
	float lobe = a * a / (PI * d * d) * .25 / max(mix(1., dot(VIEW, h), .7), .1);
	SPECULAR_LIGHT += .04 * lobe * facing * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
	// Room lamps are already in the grid. Only sunlight is added there.
	if (!baked || LIGHT_IS_DIRECTIONAL) {
		// Light bleeds a little past the shadow line in skin, red furthest.
		vec3 wrap = vec3(.34, .13, .08) * skin;
		vec3 soft = clamp((raw + wrap) / ((1. + wrap) * (1. + wrap)), 0., 1.);
		if (!LIGHT_IS_DIRECTIONAL) {
			soft += deck_bounce * (.75 - .25 * raw);
		}
		DIFFUSE_LIGHT += soft * ATTENUATION * LIGHT_COLOR / PI;
	}
}
