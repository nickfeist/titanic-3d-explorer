#[compute]
#version 450
// The maps that materials read. Foam starts where the surface folds, and fades.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Lines { vec4 lines[]; };
layout(set = 0, binding = 1, std430) restrict buffer Foam { float foam[]; };
layout(set = 0, binding = 2, rgba16f) uniform restrict writeonly image2DArray displacement;
layout(set = 0, binding = 3, rgba16f) uniform restrict writeonly image2DArray slopes;
layout(push_constant, std430) uniform Now { vec4 fold; float delta; float fade; float gain; int first; };
const int N = 256;
void main() {
	ivec3 id = ivec3(gl_GlobalInvocationID);
	id.z += first;
	int texel = id.y * N + id.x;
	vec4 a = lines[id.z * 2 * N * N + texel];
	vec4 b = lines[(id.z * 2 + 1) * N * N + texel];
	float jacobian = (1.0 + b.z) * (1.0 + b.w) - a.w * a.w;
	vec2 slope = b.xy / max(vec2(0.35), 1.0 + b.zw);
	int at = id.z * N * N + texel;
	float now = foam[at] * exp(-delta * fade);
	now = min(1.0, now + clamp((fold[id.z] - jacobian) * gain, 0.0, 1.0) * min(1.0, delta * 9.0));
	foam[at] = now;
	imageStore(displacement, id, vec4(a.x, a.z, a.y, jacobian));
	imageStore(slopes, id, vec4(slope, dot(slope, slope), now));
}
