shader_type spatial;

// Metal and paint of a lamp, by night. Its own light is a point inside it, a hand's breadth
// away, which would burn it white. The real glass is wide and soft, so strong light is held.

uniform vec3 albedo : source_color = vec3(0.8);
uniform float metallic = 0.0;
uniform float roughness = 0.5;

const float MOST = 1.6;

void fragment() {
	ALBEDO = albedo;
	METALLIC = metallic;
	ROUGHNESS = roughness;
}

void light() {
	vec3 light = LIGHT_COLOR * ATTENUATION;
	light *= MOST / (MOST + max(light.r, max(light.g, light.b)));
	DIFFUSE_LIGHT += light * clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0) * mix(0.318, 0.06, metallic);
	float shine = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), mix(90.0, 12.0, roughness));
	SPECULAR_LIGHT += light * shine * mix(vec3(0.04), albedo, metallic) * 0.5;
}
