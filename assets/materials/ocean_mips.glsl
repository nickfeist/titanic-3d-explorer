#[compute]
#version 450
// Means of slope and of slope squared: far off, their difference becomes roughness.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict readonly image2DArray fine;
layout(set = 0, binding = 1, rgba16f) uniform restrict writeonly image2DArray coarse;
layout(push_constant, std430) uniform Way { int size; int first; int pad0; int pad1; };
void main() {
	ivec3 id = ivec3(gl_GlobalInvocationID);
	if (id.x >= size || id.y >= size) return;
	id.z += first;
	ivec3 p = ivec3(id.xy * 2, id.z);
	imageStore(coarse, id, 0.25 * (imageLoad(fine, p) + imageLoad(fine, p + ivec3(1, 0, 0)) + imageLoad(fine, p + ivec3(0, 1, 0)) + imageLoad(fine, p + ivec3(1, 1, 0))));
}
