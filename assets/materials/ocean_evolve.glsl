#[compute]
#version 450
// The spectrum now, as four complex signals that hold eight real maps.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Start { vec4 start[]; };
layout(set = 0, binding = 1, std430) restrict writeonly buffer Lines { vec4 lines[]; };
layout(push_constant, std430) uniform Now {
	vec4 lengths;
	float time; float wind_gain; float swell_gain; float period;
	float chop; float fine_gain; int first; float pad1;
};
const int N = 256;
const float G = 9.81, TAU = 6.28318530718;
vec2 mul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 times_i(vec2 a) { return vec2(-a.y, a.x); }
void main() {
	ivec3 id = ivec3(gl_GlobalInvocationID);
	int c = id.z + first;
	ivec2 n = ivec2(id.x < N / 2 ? id.x : id.x - N, id.y < N / 2 ? id.y : id.y - N);
	vec2 k = vec2(n) * TAU / lengths[c];
	float len = max(length(k), 1e-5);
	vec2 gain = vec2(c < 2 ? wind_gain : fine_gain, swell_gain);
	vec4 a = start[(c * N + id.y) * N + id.x];
	vec4 b = start[(c * N + ((N - id.y) & 255)) * N + ((N - id.x) & 255)];
	vec2 ha = a.xy * gain.x + a.zw * gain.y;
	vec2 hb = b.xy * gain.x + b.zw * gain.y;
	// Whole turns in one period, so the clock can wrap without a jump.
	float w = round(sqrt(G * len) * period / TAU) * TAU / period;
	float phase = mod(w * time, TAU);
	vec2 turn = vec2(cos(phase), -sin(phase));
	vec2 h = mul(ha, turn) + mul(vec2(hb.x, -hb.y), vec2(turn.x, -turn.y));
	// Textures are read at the middle of a texel, the transform gives its corner.
	float half_texel = (k.x + k.y) * 0.5 * lengths[c] / float(N);
	h = mul(h, vec2(cos(half_texel), sin(half_texel)));
	vec2 ih = times_i(h);
	vec2 dir = k / len * chop;
	vec2 dx = ih * dir.x, dz = ih * dir.y, dxz = -h * k.x * dir.y;
	vec2 sx = ih * k.x, sz = ih * k.y, dxx = -h * k.x * dir.x, dzz = -h * k.y * dir.y;
	int at = ((c * 2) * N + id.y) * N + id.x;
	lines[at] = vec4(dx + times_i(dz), h + times_i(dxz));
	lines[at + N * N] = vec4(sx + times_i(sz), dxx + times_i(dzz));
}
