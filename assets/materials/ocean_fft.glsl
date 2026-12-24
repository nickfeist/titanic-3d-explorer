#[compute]
#version 450
// One line of 256 for each group: an inverse radix-4 Stockham transform in place.
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict buffer Lines { vec4 lines[]; };
layout(push_constant, std430) uniform Way { int columns; int first; int pad0; int pad1; };
const int N = 256;
const float TAU = 6.28318530718;
shared vec4 work[2][N];
vec4 mul(vec4 a, vec2 b) { return vec4(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x, a.z * b.x - a.w * b.y, a.z * b.y + a.w * b.x); }
int place(int i) {
	int line = int(gl_WorkGroupID.x), layer = int(gl_WorkGroupID.y) + first * 2;
	return layer * N * N + (columns == 1 ? i * N + line : line * N + i);
}
void main() {
	int i = int(gl_LocalInvocationID.x);
	for (int q = 0; q < 4; q++) work[0][i + q * 64] = lines[place(i + q * 64)];
	int from = 0;
	for (int p = 1; p < N; p *= 4) {
		barrier();
		int k = i & (p - 1);
		float angle = TAU * float(k) / float(4 * p);
		vec4 x0 = work[from][i];
		vec4 x1 = mul(work[from][i + 64], vec2(cos(angle), sin(angle)));
		vec4 x2 = mul(work[from][i + 128], vec2(cos(2.0 * angle), sin(2.0 * angle)));
		vec4 x3 = mul(work[from][i + 192], vec2(cos(3.0 * angle), sin(3.0 * angle)));
		vec4 a = x0 + x2, b = x0 - x2, c = x1 + x3, d = x1 - x3;
		d = vec4(-d.y, d.x, -d.w, d.z);
		int to = 1 - from, j = ((i - k) << 2) + k;
		work[to][j] = a + c;
		work[to][j + p] = b + d;
		work[to][j + 2 * p] = a - c;
		work[to][j + 3 * p] = b - d;
		from = to;
	}
	barrier();
	for (int q = 0; q < 4; q++) lines[place(i + q * 64)] = work[0][i + q * 64];
}
