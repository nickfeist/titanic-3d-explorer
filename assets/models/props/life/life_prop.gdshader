shader_type spatial;

// Loose props, on deck and in rooms. The finish names and parameters are those of
// room_surface.gdshaderinc, and RoomLighting drives the shared ones. A room's diffuse
// lamplight is baked into its surfaces, so indoors a prop takes its own from a small
// grid measured from that bake (tools/blender/life_light.py). On deck every light is live.
uniform sampler2D diffuse : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D finish : filter_linear_mipmap, hint_default_white;
uniform sampler2D wear : filter_linear_mipmap, hint_default_white;
uniform vec3 tint = vec3(1.);
uniform float grain_mean = 0.;
uniform vec2 repeat_uv = vec2(1.);
uniform vec2 relief_repeat = vec2(1.);
uniform float relief_depth = 0.;
uniform vec4 finish_channel = vec4(0.);
uniform float roughness = .5;
uniform float metallic = 0.;
uniform float sheen = 0.;
// Uneven colour and polish from handling, from 0 to 1.
uniform float worn = 0.;
uniform float glow = 0.;
// Only dyed finishes, such as cloth and book covers, take a prop's own colour.
uniform bool dyed = false;
instance uniform vec3 wash : source_color = vec3(1.);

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

varying vec3 place;

void vertex() {
	place = ((room_from_world * (MODEL_MATRIX * vec4(VERTEX, 1.))).xyz - grid_low) / grid_size;
}

float gathered(sampler3D grid, vec3 at, vec3 n) {
	vec4 v = texture(grid, at.xzy);  // Layers of the picture are heights
	return max(v.r * v.r * grid_scale * (1. + dot(v.gba * 2. - 1., n)), 0.);
}

void fragment() {
	// MSAA can extrapolate vertex values past their range at thin edges.
	float contact = clamp(COLOR.r, 0., 1.);
	vec3 base = texture(diffuse, UV * repeat_uv).rgb;
	if (grain_mean > 0.) {
		float grain = dot(base, vec3(.2126, .7152, .0722)) / grain_mean;
		base = vec3(pow(grain, .62), pow(grain, .74), pow(grain, .86));
	}
	float use = (texture(wear, UV * vec2(6.1, 3.1)).r - .5) * worn;
	ALBEDO = base * tint * (dyed ? wash : vec3(1.)) * (1. + use * 1.1);
	if (relief_depth > 0.) {
		NORMAL_MAP = texture(relief, UV * relief_repeat).rgb;
		NORMAL_MAP_DEPTH = relief_depth;
	}
	float polish = dot(finish_channel, vec4(1.)) > 0. ? dot(texture(finish, UV * repeat_uv), finish_channel) : 1.;
	ROUGHNESS = clamp(polish * roughness * (1. - use * .7), .06, 1.);
	METALLIC = metallic;
	SPECULAR = .42;
	RIM = sheen;
	EMISSION = vec3(1., .62, .26) * glow;
	AO = contact;
	AO_LIGHT_AFFECT = .3;
	if (baked) {
		vec3 n = normalize(mat3(room_from_world) * (INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
		IRRADIANCE = vec4(day_light * gathered(grid_day, place, n) * day_gain * (1. - night_mix)
				+ lamp_light * gathered(grid_lamp, place, n) * lamp_gain * mix(day_lamp_share, 1., night_mix), 1.);
	} else {
		IRRADIANCE = vec4(0.);
	}
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.);
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, .012);
	float nh = max(dot(NORMAL, h), 0.);
	float d = nh * nh * (a * a - 1.) + 1.;
	float lobe = a * a / (PI * d * d) * .25 / max(mix(1., dot(VIEW, h), .7), .1);
	SPECULAR_LIGHT += mix(vec3(.04), ALBEDO, METALLIC) * lobe * facing * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
	// Room lamps are already in the grid. Only sunlight is added there.
	if (!baked || LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += facing * ATTENUATION * LIGHT_COLOR / PI * (1. - METALLIC);
	}
}
