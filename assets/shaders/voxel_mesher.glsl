#[compute]
#version 450

// Voxel Mesher Compute Shader
// Generates mesh geometry from voxel data on GPU
// Processes entire chunk in parallel

// Workgroup size: 8x8x8 = 512 threads per invocation
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;

// Input: Voxel data texture (3D)
layout(set = 0, binding = 0, r32ui) uniform uimage3D voxel_data;

// Output: Vertex buffer
struct Vertex {
	vec3 position;
	uint _padding;
};
layout(set = 0, binding = 1, std430) buffer VertexBuffer {
	Vertex vertices[];
};

// Output: Index buffer
layout(set = 0, binding = 2, std430) buffer IndexBuffer {
	uint indices[];
};

// Counter for vertices and indices
layout(set = 0, binding = 3, std430) buffer CounterBuffer {
	uint vertex_count;
	uint index_count;
};

// Input parameters
layout(set = 0, binding = 4, std430) uniform Parameters {
	uint chunk_size;
	float voxel_size;
	uint max_vertices;
	uint max_indices;
};

// Shared memory for atomic operations
shared uint local_vertex_count;
shared uint local_index_count;

void main() {
	// Initialize shared counters
	if (gl_LocalInvocationIndex == 0) {
		local_vertex_count = 0;
		local_index_count = 0;
	}
	barrier();
	
	// Get voxel coordinates
	uvec3 voxel_pos = gl_GlobalInvocationID.xyz;
	
	// Bounds check
	if (any(greaterThanEqual(voxel_pos, uvec3(chunk_size)))) {
		return;
	}
	
	// Read voxel value
	uint voxel = imageLoad(voxel_data, ivec3(voxel_pos)).r;
	
	// Skip empty voxels
	if (voxel == 0u) {
		return;
	}
	
	// Check 6 faces for culling
	vec3 positions[6] = vec3[](
		vec3(voxel_pos + uvec3(1, 0, 0)),  // Right
		vec3(voxel_pos - uvec3(1, 0, 0)),  // Left
		vec3(voxel_pos + uvec3(0, 1, 0)),  // Top
		vec3(voxel_pos - uvec3(0, 1, 0)),  // Bottom
		vec3(voxel_pos + uvec3(0, 0, 1)),  // Front
		vec3(voxel_pos - uvec3(0, 0, 1))   // Back
	);
	
	vec3 face_verts[6][4] = vec3[6][4](
		// Right face (+X)
		vec3[](
			vec3(1, 0, 0),
			vec3(1, 1, 0),
			vec3(1, 1, 1),
			vec3(1, 0, 1)
		),
		// Left face (-X)
		vec3[](
			vec3(0, 0, 1),
			vec3(0, 1, 1),
			vec3(0, 1, 0),
			vec3(0, 0, 0)
		),
		// Top face (+Y)
		vec3[](
			vec3(0, 1, 1),
			vec3(1, 1, 1),
			vec3(1, 1, 0),
			vec3(0, 1, 0)
		),
		// Bottom face (-Y)
		vec3[](
			vec3(0, 0, 0),
			vec3(1, 0, 0),
			vec3(1, 0, 1),
			vec3(0, 0, 1)
		),
		// Front face (+Z)
		vec3[](
			vec3(1, 0, 1),
			vec3(1, 1, 1),
			vec3(0, 1, 1),
			vec3(0, 0, 1)
		),
		// Back face (-Z)
		vec3[](
			vec3(0, 0, 0),
			vec3(0, 1, 0),
			vec3(1, 1, 0),
			vec3(1, 0, 0)
		)
	);
	
	// Process each face
	for (int face = 0; face < 6; face++) {
		// Check if neighbor is empty
		uint neighbor = imageLoad(voxel_data, ivec3(positions[face])).r;
		
		if (neighbor == 0u) {
			// Face is visible - add vertices and indices
			uint base_vertex = atomicAdd(local_vertex_count, 4u);
			
			// Check bounds
			if (base_vertex + 4 >= max_vertices || local_index_count + 6 >= max_indices) {
				continue;
			}
			
			// Add 4 vertices for this face
			for (int v = 0; v < 4; v++) {
				vec3 world_pos = (vec3(voxel_pos) + face_verts[face][v]) * voxel_size;
				uint vert_idx = base_vertex + v;
				vertices[vert_idx].position = world_pos;
			}
			
			// Add 2 triangles (6 indices)
			uint base_index = atomicAdd(local_index_count, 6u);
			indices[base_index + 0] = base_vertex + 0;
			indices[base_index + 1] = base_vertex + 1;
			indices[base_index + 2] = base_vertex + 2;
			indices[base_index + 3] = base_vertex + 0;
			indices[base_index + 4] = base_vertex + 2;
			indices[base_index + 5] = base_vertex + 3;
		}
	}
	
	barrier();
	
	// Update global counters
	if (gl_LocalInvocationIndex == 0) {
		atomicAdd(vertex_count, local_vertex_count);
		atomicAdd(index_count, local_index_count);
	}
}
