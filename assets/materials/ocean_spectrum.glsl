#[compute]
#version 450
// The waves at time 0: a JONSWAP wind sea (xy) and a long low swell (zw), one complex
// amplitude for each wave number. ocean_waves.gd repeats this formula: change both.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict writeonly buffer Start { vec4 start[]; };
layout(set = 0, binding = 1, std430) restrict readonly buffer Sea {
	vec4 lengths; vec4 cuts; // tile side, and the largest wave number, of each cascade
	vec4 wind;  // direction xz, peak rad/s, alpha
	vec4 swell; // direction xz, wave number, strength
};
const int N = 256;
const float G = 9.81, TAU = 6.28318530718;

uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}
vec2 gauss(uint key) {
	float a = (float(pcg(key) >> 8u) + 0.5) / 16777216.0;
	float b = (float(pcg(key + 0x40000000u) >> 8u) + 0.5) / 16777216.0;
	return sqrt(-2.0 * log(a)) * vec2(cos(TAU * b), sin(TAU * b));
}
float spread_norm(float s) {
	return s < 5.0 ? 0.163 + s * (0.192 + s * (-0.044 + s * (0.00776 - s * 0.000564)))
		: 0.393 + s * (0.059 + s * (-0.000953 + s * (0.0000107 - s * 0.000000048)));
}
void main() {
	ivec3 id = ivec3(gl_GlobalInvocationID);
	int c = id.z;
	ivec2 n = ivec2(id.x < N / 2 ? id.x : id.x - N, id.y < N / 2 ? id.y : id.y - N);
	float dk = TAU / lengths[c];
	vec2 k = vec2(n) * dk;
	float len = length(k);
	vec4 h = vec4(0.0);
	if (len > (c == 0 ? 0.001 : cuts[c - 1]) && len <= cuts[c]) {
		vec2 dir = k / len;
		float w = sqrt(G * len);
		float r = (w - wind.z) / ((w < wind.z ? 0.07 : 0.09) * wind.z);
		float jonswap = wind.w * G * G / pow(w, 5.0) * exp(-1.25 * pow(wind.z / w, 4.0)) * pow(3.3, exp(-0.5 * r * r));
		float s = 9.0 * pow(min(w / wind.z, wind.z / w), 0.9) + 0.9;
		float along = clamp(dot(dir, wind.xy), -1.0, 1.0);
		float s_wind = jonswap * (0.5 * G / w) / len * spread_norm(s) * pow(0.5 + 0.5 * along, s) * exp(-len * len * 0.0003);
		float far = (len - swell.z) / (0.25 * swell.z);
		float turn = acos(clamp(dot(dir, swell.xy), -1.0, 1.0)) / 0.35;
		float s_swell = swell.w * exp(-far * far - turn * turn);
		uint key = uint(id.x) | uint(id.y) << 8u | uint(c) << 16u;
		h = vec4(gauss(key) * sqrt(s_wind), gauss(key + 0x01000000u) * sqrt(s_swell)) * 0.5 * dk;
	}
	start[(c * N + id.y) * N + id.x] = h;
}
