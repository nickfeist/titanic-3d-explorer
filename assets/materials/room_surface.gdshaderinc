// Baked room light from tools/blender/interior_light.py: daylight in R, lamps
// in G and contact in B, as square roots. Lamps add highlights only, because
// their diffuse light is already baked. Sunlight through windows stays live.
uniform sampler2D diffuse : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D finish : filter_linear_mipmap, hint_default_white;
uniform sampler2D transfer : filter_linear, repeat_disable;
uniform bool from_vertices;
uniform vec3 tint = vec3(1.);
// Above zero, take only the grain from the texture: its mean brightness.
uniform float grain_mean = 0.;
uniform vec2 repeat_uv = vec2(1.);
uniform float relief_depth = 0.;
uniform vec4 finish_channel = vec4(0.);
uniform float roughness = .5;
uniform float metallic = 0.;
uniform float sheen = 0.;
// Above zero the finish is waxed, and this much of the wax is worn away in patches.
uniform float wear = 0.;
uniform sampler2D wear_map : filter_linear_mipmap, hint_default_white;
uniform float night_mix;
uniform vec3 day_light = vec3(.93, .97, 1.);
uniform vec3 lamp_light = vec3(1., .74, .47);
uniform float day_gain = 1.2;
uniform float lamp_gain = 1.75;
uniform float day_lamp_share = .42;

void fragment() {
	// MSAA can extrapolate vertex light past its range at thin edges, which sparkles.
	vec3 light = from_vertices ? clamp(COLOR.rgb, 0., 1.) : texture(transfer, UV2).rgb;
	light *= light;
	vec2 uv = UV * repeat_uv;
	vec3 base = texture(diffuse, uv).rgb;
	if (grain_mean > 0.) {
		float grain = dot(base, vec3(.2126, .7152, .0722)) / grain_mean;
		base = vec3(pow(grain, .62), pow(grain, .74), pow(grain, .86));
	}
	ALBEDO = base * tint;
	if (relief_depth > 0.) {
		NORMAL_MAP = texture(relief, uv).rgb;
		NORMAL_MAP_DEPTH = relief_depth;
	}
	float worn = dot(finish_channel, vec4(1.)) > 0. ? dot(texture(finish, uv), finish_channel) : 1.;
	ROUGHNESS = clamp(worn * roughness, .06, 1.);
	if (wear > 0.) {
		vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
		float broad = texture(wear_map, at.xz * .19 + at.y * .1).r;
		float fine = texture(wear_map, at.zx * .83 + .37).r;
		ROUGHNESS = clamp(ROUGHNESS * (1. + wear * 2.2 * smoothstep(.35, .8, broad * .6 + fine * .4)), .06, 1.);
	}
	METALLIC = metallic;
	SPECULAR = wear > 0. ? .62 : .42;
	RIM = sheen;
	vec3 baked = day_light * light.r * day_gain * (1. - night_mix)
			+ lamp_light * light.g * lamp_gain * mix(day_lamp_share, 1., night_mix);
	// Metal has no diffuse response, so contact dims its reflections instead.
	AO = mix(1., light.b, metallic * .55);
	AO_LIGHT_AFFECT = 0.;
	if (wear > 0.) {
		// What the wax throws back never reaches the colour under it, so a floor seen at a low
		// angle shows the dark stairs as well as the bright lamps.
		float glance = pow(1. - clamp(dot(NORMAL, VIEW), 0., 1.), 5.);
		baked *= 1. - (.04 + .96 * glance) * (1. - smoothstep(.1, .75, ROUGHNESS));
	}
	IRRADIANCE = vec4(baked, 1.);
}

void light() {
	float facing = max(dot(NORMAL, LIGHT), 0.);
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, .012);
	float nh = max(dot(NORMAL, h), 0.);
	float d = nh * nh * (a * a - 1.) + 1.;
	float lobe = a * a / (PI * d * d) * .25 / max(mix(1., dot(VIEW, h), .7), .1);
	vec3 f0 = mix(vec3(.04), ALBEDO, METALLIC);
	SPECULAR_LIGHT += f0 * lobe * facing * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += facing * ATTENUATION * LIGHT_COLOR / PI * (1. - METALLIC);
	}
}
