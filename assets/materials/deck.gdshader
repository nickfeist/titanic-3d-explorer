shader_type spatial;

#include "ship_light.gdshaderinc"

uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D contact : filter_linear_mipmap, repeat_disable;
// Added when a copy of the deck is drawn in a room's own coordinates.
instance uniform vec3 ship_origin = vec3(0.0);
varying vec3 ship_pos;

void vertex() {
	ship_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + ship_origin;
}

float hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	// Meter-scale boards, caulk and paired plugs, continuous across deck sections.
	vec2 p = ship_pos.xz;
	float row = floor(p.x / 0.132);
	vec2 size = vec2(0.132, 4.2 + hash(vec2(row, 0.5)) * 1.8);
	vec2 grid = (p + vec2(0.0, hash(vec2(row, 1.3)) * size.y)) / size;
	vec2 cell = floor(grid);
	vec2 local = (fract(grid) - 0.5) * size;
	vec2 edge = size * 0.5 - abs(local);
	vec2 pixel = max(fwidth(p), vec2(0.0001));
	vec2 taper = 1.0 - smoothstep(vec2(0.018), vec2(0.095), pixel);
	vec2 seam = (1.0 - smoothstep(vec2(0.0021) - pixel * 0.5, vec2(0.0021) + pixel * 0.5, edge)) * taper;
	float caulk = max(seam.x, seam.y);
	float plug = length(edge - vec2(0.034, 0.046));
	float aa = max(pixel.x, pixel.y);
	float peg = (1.0 - smoothstep(0.008 - aa, 0.008 + aa, plug)) * taper.x * taper.y;
	float seed = hash(cell);
	vec2 grain = p.yx * vec2(0.39, 0.74);
	vec2 uv = grain + vec2(seed, hash(cell.yx + 45.0));
	vec3 wood = textureGrad(timber, uv, dFdx(grain), dFdy(grain)).rgb;
	float tone = dot(wood, vec3(0.5, 0.4, 0.1));
	vec3 teak = vec3(0.39, 0.242, 0.135) * (0.61 + 3.0 * tone + (seed - 0.5) * 0.29);
	teak *= 1.0 - 0.26 * peg;
	vec2 ao_uv = (p + vec2(14.4, 77.0)) / vec2(28.8, 36.0);
	float occlusion = texture(contact, ao_uv).r;
	float mask = step(17.5, ship_pos.y) * smoothstep(0.0, 0.06, min(ao_uv.y, 1.0 - ao_uv.y));
	occlusion = mix(1.0, 0.12 + 0.88 * occlusion, mask);
	vec4 map_irradiance = vec4(0.0);
	vec4 map_radiance = vec4(0.0);
	ship_light(ship_pos, normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz),
			map_irradiance, map_radiance);
	IRRADIANCE = map_irradiance;
	RADIANCE = map_radiance;
	// The picture is finer than the map. Where both see the same shade, it counts once.
	AO = min(occlusion / max(1.0 - map_irradiance.a, 0.2), 1.0);
	AO_LIGHT_AFFECT = 0.35;
	ALBEDO = mix(teak, vec3(0.032, 0.024, 0.018), caulk);
	ROUGHNESS = mix(clamp(0.58 + seed * 0.09 - tone * 0.48, 0.4, 0.7), 0.88, caulk);
	vec2 bevel = exp(-abs(edge - 0.003) * 620.0) * taper * sign(local);
	vec3 slope = vec3(bevel.x, 0.0, bevel.y) * 0.29;
	slope.x += (tone - 0.12) * 0.31;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * slope);
}
