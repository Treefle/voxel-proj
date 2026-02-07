# Compute shader for GPU-accelerated voxel operations
# Used for parallel voxel destruction, mesh generation, and physics calculations

shader_type compute;

layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;

// Input data
layout(set = 0, binding = 0, std430) buffer VoxelBuffer {
	uint voxels[];
};

layout(set = 0, binding = 1, std430) buffer DestructionBuffer {
	vec4 destruction_spheres[];
};

// Uniforms
uniform int buffer_size;
uniform int destruction_count;
uniform float voxel_scale;

void main() {
	uvec3 id = gl_GlobalInvocationID;
	uint index = id.x + id.y * 16 + id.z * 256;
	
	if(index >= buffer_size) {
		return;
	}
	
	// Get voxel world position
	vec3 voxel_pos = vec3(id) * voxel_scale;
	
	// Check against all destruction spheres
	for(int i = 0; i < destruction_count; i++) {
		vec4 sphere = destruction_spheres[i];
		vec3 center = sphere.xyz;
		float radius = sphere.w;
		
		float dist = distance(voxel_pos, center);
		if(dist < radius) {
			// Mark voxel for destruction (bit 31)
			voxels[index] |= (1u << 31u);
		}
	}
}
