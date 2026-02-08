# Greedy Meshing implementation for voxel to mesh conversion
# Merges coplanar adjacent faces into larger quads for dramatic vertex reduction

extends Object
class_name MarchingCubes

# Throttle debug output
var debug_frame_counter: int = 0
const DEBUG_PRINT_INTERVAL: int = 30  # Only print every 30 frames

## Generate mesh from voxel octree in a region using face culling
func generate_mesh(octree: VoxelOctree, region: AABB, voxel_size: float, vertices: PackedVector3Array, indices: PackedInt32Array, uvs: PackedVector2Array) -> Mesh:
	vertices.clear()
	indices.clear()
	uvs.clear()
	
	if octree == null:
		printerr("⚠️ Marching cubes: octree is null!")
		return null
	
	var min_pos = region.position
	var voxel_size_inv = 1.0 / voxel_size
	var min_voxel = (min_pos * voxel_size_inv).round()
	var max_voxel = ((min_pos + region.size) * voxel_size_inv).round()
	
	# Count solid vs empty voxels
	var solid_count = 0
	var empty_count = 0
	
	# Render all exposed faces with PURE face culling (no boundary rendering)
	# Vertices are generated in LOCAL space (relative to chunk origin at 0,0,0)
	for x in range(int(min_voxel.x), int(max_voxel.x)):
		for y in range(int(min_voxel.y), int(max_voxel.y)):
			for z in range(int(min_voxel.z), int(max_voxel.z)):
				# World position for voxel queries (x,y,z are already in world voxel coords)
				var world_voxel_pos = Vector3(x, y, z) * voxel_size
				# Local position for mesh generation (relative to chunk, subtract chunk origin)
				var local_voxel_pos = world_voxel_pos - min_pos
				var voxel_id = octree.get_voxel(world_voxel_pos)
				if voxel_id != 1:
					empty_count += 1
					continue
				
				solid_count += 1
				var base = local_voxel_pos
				var size = voxel_size
				var idx = vertices.size()
				
				# Get UV coordinates for this block type (default to full quad if not available)
				var uv_rect = _get_uv_rect_for_voxel(octree, world_voxel_pos)
				var u_min = uv_rect.x
				var v_min = uv_rect.y
				var u_max = uv_rect.z
				var v_max = uv_rect.w
				
				# Early exit: if all 6 neighbors are solid, skip (completely internal voxel)
				if octree.get_voxel(world_voxel_pos + Vector3(size, 0, 0)) == 1 and \
				   octree.get_voxel(world_voxel_pos - Vector3(size, 0, 0)) == 1 and \
				   octree.get_voxel(world_voxel_pos + Vector3(0, size, 0)) == 1 and \
				   octree.get_voxel(world_voxel_pos - Vector3(0, size, 0)) == 1 and \
				   octree.get_voxel(world_voxel_pos + Vector3(0, 0, size)) == 1 and \
				   octree.get_voxel(world_voxel_pos - Vector3(0, 0, size)) == 1:
					continue  # Skip - no exposed faces
				
				# +X face (right) - only if neighbor is empty
				if octree.get_voxel(world_voxel_pos + Vector3(size, 0, 0)) != 1:
					vertices.append(base + Vector3(size, 0, 0))
					vertices.append(base + Vector3(size, 0, size))
					vertices.append(base + Vector3(size, size, size))
					vertices.append(base + Vector3(size, size, 0))
					uvs.append_array([Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)])
					indices.append_array([idx, idx + 1, idx + 2, idx, idx + 2, idx + 3])
					idx += 4
				
				# -X face (left) - only if neighbor is empty
				if octree.get_voxel(world_voxel_pos - Vector3(size, 0, 0)) != 1:
					vertices.append(base + Vector3(0, 0, size))
					vertices.append(base + Vector3(0, 0, 0))
					vertices.append(base + Vector3(0, size, 0))
					vertices.append(base + Vector3(0, size, size))
					uvs.append_array([Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)])
					indices.append_array([idx, idx + 1, idx + 2, idx, idx + 2, idx + 3])
					idx += 4
				
				# +Y face (top) - only if neighbor is empty
				if octree.get_voxel(world_voxel_pos + Vector3(0, size, 0)) != 1:
					vertices.append(base + Vector3(0, size, 0))
					vertices.append(base + Vector3(0, size, size))
					vertices.append(base + Vector3(size, size, size))
					vertices.append(base + Vector3(size, size, 0))
					uvs.append_array([Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)])
					indices.append_array([idx, idx + 1, idx + 2, idx, idx + 2, idx + 3])
					idx += 4
				
				# -Y face (bottom) - only if neighbor is empty
				if octree.get_voxel(world_voxel_pos - Vector3(0, size, 0)) != 1:
					vertices.append(base + Vector3(0, 0, size))
					vertices.append(base + Vector3(0, 0, 0))
					vertices.append(base + Vector3(size, 0, 0))
					vertices.append(base + Vector3(size, 0, size))
					uvs.append_array([Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)])
					indices.append_array([idx, idx + 1, idx + 2, idx, idx + 2, idx + 3])
					idx += 4
				
				# +Z face (front) - only if neighbor is empty
				if octree.get_voxel(world_voxel_pos + Vector3(0, 0, size)) != 1:
					vertices.append(base + Vector3(0, 0, size))
					vertices.append(base + Vector3(size, 0, size))
					vertices.append(base + Vector3(size, size, size))
					vertices.append(base + Vector3(0, size, size))
					uvs.append_array([Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)])
					indices.append_array([idx, idx + 1, idx + 2, idx, idx + 2, idx + 3])
					idx += 4
				
				# -Z face (back) - only if neighbor is empty
				if octree.get_voxel(world_voxel_pos - Vector3(0, 0, size)) != 1:
					vertices.append(base + Vector3(size, 0, 0))
					vertices.append(base + Vector3(0, 0, 0))
					vertices.append(base + Vector3(0, size, 0))
					vertices.append(base + Vector3(size, size, 0))
					uvs.append_array([Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)])
					indices.append_array([idx, idx + 1, idx + 2, idx, idx + 2, idx + 3])
	
	# Create mesh
	var mesh = ArrayMesh.new()
	if vertices.size() > 0:
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_TEX_UV] = uvs if uvs.size() > 0 else _generate_default_uvs(vertices.size())
		
		# Calculate normals for proper back-face culling
		# For each face quad (4 vertices, 2 triangles), calculate the face normal
		var normals = _calculate_face_normals(vertices, indices)
		arrays[Mesh.ARRAY_NORMAL] = normals
		
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	return mesh

## Get UV rect for a voxel (queries voxel type to determine texture)
func _get_uv_rect_for_voxel(octree: VoxelOctree, world_pos: Vector3) -> Vector4:
	# Get voxel type from octree (defaults to texture atlas 0,0 if unavailable)
	# For now, return a default full-quad UV (0, 0, 1, 1)
	# This can be extended to look up proper UVs based on voxel type
	return Vector4(0.0, 0.0, 1.0, 1.0)

## Generate default UVs if not provided
func _generate_default_uvs(vertex_count: int) -> PackedVector2Array:
	var default_uvs = PackedVector2Array()
	# Default to full quad for each 4-vertex block
	for i in range(0, vertex_count, 4):
		default_uvs.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	return default_uvs

## Calculate normals for face culling
func _calculate_face_normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var normals = PackedVector3Array()
	normals.resize(vertices.size())
	
	# For each triangle, calculate and assign its normal to all three vertices
	for i in range(0, indices.size(), 3):
		var i0 = indices[i]
		var i1 = indices[i + 1]
		var i2 = indices[i + 2]
		
		var v0 = vertices[i0]
		var v1 = vertices[i1]
		var v2 = vertices[i2]
		
		# Calculate face normal using cross product
		var edge1 = v1 - v0
		var edge2 = v2 - v0
		var face_normal = edge1.cross(edge2).normalized()
		
		# Assign this normal to all three vertices
		# (for quads made of 2 triangles, the normal will be shared)
		normals[i0] = face_normal
		normals[i1] = face_normal
		normals[i2] = face_normal
	
	return normals
