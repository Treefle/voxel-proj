# Advanced Greedy Meshing implementation
# Merges adjacent coplanar faces into larger quads for dramatic vertex reduction
# Reduces from 4+ vertices per voxel to averaging <1 vertex per voxel

extends Object
class_name GreedyMesher

# Debug flag - can be toggled at runtime
var debug_enabled: bool = false

# Optional neighboring octrees for proper boundary seaming
var neighbor_octrees: Dictionary = {}  # Direction vector -> octree (for +X, -X, +Y, -Y, +Z, -Z)

## Generate mesh from voxel octree using greedy meshing with optional neighbors for seaming
func generate_mesh(octree: VoxelOctree, region: AABB, voxel_size: float, vertices: PackedVector3Array, indices: PackedInt32Array) -> Mesh:
	vertices.clear()
	indices.clear()
	
	if octree == null:
		printerr("⚠️ Greedy mesher: octree is null!")
		return null
	
	var min_pos = region.position
	var voxel_size_inv = 1.0 / voxel_size
	var min_voxel = (min_pos * voxel_size_inv).round()
	var max_voxel = ((min_pos + region.size) * voxel_size_inv).round()
	
	var min_x = int(min_voxel.x)
	var min_y = int(min_voxel.y)
	var min_z = int(min_voxel.z)
	var max_x = int(max_voxel.x)
	var max_y = int(max_voxel.y)
	var max_z = int(max_voxel.z)
	
	# OPTIMIZED: Use octree's batch query instead of individual get_voxel() calls
	# Query with padding so we can check neighboring voxels for face culling
	# NOTE: region is in world coordinates already
	var padded_region = AABB(
		region.position - Vector3.ONE * voxel_size,
		region.size + Vector3.ONE * voxel_size * 2
	)
	
	# Pre-allocate array for efficiency
	var query_result: Array = []
	octree.query_region(padded_region, query_result)
	
	# Convert sparse query result into dense voxel_data for greedy meshing
	var voxel_data = {}
	var solid_count = 0
	
	for item in query_result:
		var pos = item[0] as Vector3
		var value = item[1] as int
		var voxel_coord = Vector3i((pos / voxel_size).round())
		voxel_data[voxel_coord] = (value != 0)
		if value != 0:
			solid_count += 1
	
	# Query neighbor octrees for boundary voxels (proper seaming)
	# Neighbors are stored with their offset vectors, so query them directly
	if not neighbor_octrees.is_empty():
		if debug_enabled and randf() < 0.05:
			print("🔗 SEAMING: Using %d neighbor octrees" % neighbor_octrees.size())
		
		# Query all neighbors with the same padded region (they're in same world coordinate system)
		for neighbor_octree in neighbor_octrees.values():
			var neighbor_query: Array = []
			neighbor_octree.query_region(padded_region, neighbor_query)
			
			for item in neighbor_query:
				var pos = item[0] as Vector3
				var value = item[1] as int
				var voxel_coord = Vector3i((pos / voxel_size).round())
				# Only add if we haven't already recorded this voxel
				if not voxel_data.has(voxel_coord):
					voxel_data[voxel_coord] = (value != 0)
					if value != 0:
						solid_count += 1
	elif debug_enabled and randf() < 0.01:
		print("⚠️  SEAMING: No neighbors available for region %s" % region)
	
	# Fill in the gaps with air (for efficient face culling)
	# Only iterate through the range we actually care about
	for x in range(min_x - 1, max_x + 1):
		for y in range(min_y - 1, max_y + 1):
			for z in range(min_z - 1, max_z + 1):
				var coord = Vector3i(x, y, z)
				if not voxel_data.has(coord):
					voxel_data[coord] = false  # Explicitly air
	
	# Only mesh if there are solid voxels
	if solid_count == 0:
		if debug_enabled and randf() < 0.01:
			print("⏭️  GREEDY: Skipped region with 0 solid voxels: %s" % region)
		return null
	
	# Debug: show what we found (on a very small percentage to avoid spam)
	if debug_enabled and randf() < 0.02:
		var neighbor_str = "NONE"
		if not neighbor_octrees.is_empty():
			neighbor_str = "%d neighbors" % neighbor_octrees.size()
		print("🔍 GREEDY: region=%s, solid=%d, neighbors=%s, voxel_data_size=%d" % [region, solid_count, neighbor_str, voxel_data.size()])
	
	# Greedy mesh each axis - but prioritize TOP surface (Y-axis)
	# Pass voxel_data by reference so boundary checking works
	var verts_before_y = vertices.size()
	_greedy_mesh_y_axis(voxel_data, octree, min_x, max_x, min_y, max_y, min_z, max_z, voxel_size, min_pos, vertices, indices)
	var verts_y = vertices.size() - verts_before_y
	
	# Also mesh X and Z sides for completeness
	var verts_before_x = vertices.size()
	_greedy_mesh_x_axis(voxel_data, octree, min_x, max_x, min_y, max_y, min_z, max_z, voxel_size, min_pos, vertices, indices)
	var verts_x = vertices.size() - verts_before_x
	
	var verts_before_z = vertices.size()
	_greedy_mesh_z_axis(voxel_data, octree, min_x, max_x, min_y, max_y, min_z, max_z, voxel_size, min_pos, vertices, indices)
	var verts_z = vertices.size() - verts_before_z
	
	if solid_count > 1000 and verts_x + verts_y + verts_z < 100:
		if debug_enabled:
			print("⚠️ AXES: solid=%d, x_verts=%d, y_verts=%d, z_verts=%d" % [solid_count, verts_x, verts_y, verts_z])
			print("   Range: x=[%d,%d] y=[%d,%d] z=[%d,%d]" % [min_x, max_x, min_y, max_y, min_z, max_z])
	
	if vertices.size() == 0 and solid_count > 1000:
		if debug_enabled:
			print("⚠️ MESH: Generated 0 vertices from %d solid voxels!" % solid_count)
	
	# Create mesh with properly calculated normals
	var mesh = ArrayMesh.new()
	if vertices.size() > 0:
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_NORMAL] = _calculate_normals(vertices, indices)
		
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	return mesh

## Check if a voxel is solid at the given coordinate
## All voxel data (local + neighbors) should already be loaded in voxel_data dict
func _is_voxel_solid(coord: Vector3i, voxel_data: Dictionary, octree: VoxelOctree, voxel_size: float, region_min: Vector3) -> bool:
	# Check the pre-loaded voxel_data dictionary (includes neighbors)
	if voxel_data.has(coord):
		return voxel_data[coord]
	
	# Fallback: shouldn't happen if fill-in-the-gaps worked correctly
	# This is just defensive programming
	return false

## Convert voxel indices to world position
func _index_to_world(x: int, y: int, z: int, min_pos: Vector3, voxel_size: float) -> Vector3:
	return Vector3(x, y, z) * voxel_size + min_pos

## Greedy mesh X-axis faces (YZ plane)
func _greedy_mesh_x_axis(voxel_data: Dictionary, octree: VoxelOctree, min_x: int, max_x: int, min_y: int, max_y: int, min_z: int, max_z: int, 
	voxel_size: float, min_pos: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	
	# Process all boundaries between voxels
	for x in range(min_x - 1, max_x + 1):
		var face_mask = {}
		
		# Build face mask for the boundary between x and x+1
		for y in range(min_y, max_y + 1):
			for z in range(min_z, max_z + 1):
				var pos = Vector3i(x, y, z)
				var next_pos = Vector3i(x + 1, y, z)
				
				var is_solid = _is_voxel_solid(pos, voxel_data, octree, voxel_size, min_pos)
				var next_solid = _is_voxel_solid(next_pos, voxel_data, octree, voxel_size, min_pos)
				
				# Render face if there's a transition from solid to empty or vice versa
				if is_solid != next_solid:
					# Determine which side is solid and which is empty
					var direction = 1 if is_solid else -1
					face_mask[Vector2i(y, z)] = direction
		
		if face_mask.is_empty():
			continue
		
		# Greedy merge faces (scan deterministically)
		var merged = {}
		var rects_added = 0
		for yy in range(min_y, max_y + 1):
			for zz in range(min_z, max_z + 1):
				var pos = Vector2i(yy, zz)
				if not face_mask.has(pos) or merged.has(pos):
					continue
				var direction = face_mask[pos]
				# Find width
				var width = 1
				while pos.x + width <= max_y and face_mask.has(Vector2i(pos.x + width, pos.y)) and face_mask.get(Vector2i(pos.x + width, pos.y)) == direction:
					width += 1
				# Find height
				var height = 1
				var can_extend = true
				while can_extend:
					if pos.y + height > max_z:
						break
					for i in range(width):
						if not face_mask.has(Vector2i(pos.x + i, pos.y + height)) or face_mask.get(Vector2i(pos.x + i, pos.y + height)) != direction:
							can_extend = false
							break
					if can_extend:
						height += 1
				# Mark merged
				for i in range(height):
					for j in range(width):
						merged[Vector2i(pos.x + j, pos.y + i)] = true
				# Add quad
				_add_quad_x(x, pos.x, pos.y, width, height, direction, voxel_size, min_pos, vertices, indices)
				rects_added += 1
		# Debug: if too many small rects, print info
		if debug_enabled and rects_added > 256:
			print("⚠️ GREEDY: Added %d rects at X layer %d" % [rects_added, x])
	
## Greedy mesh Y-axis faces (XZ plane)
func _greedy_mesh_y_axis(voxel_data: Dictionary, octree: VoxelOctree, min_x: int, max_x: int, min_y: int, max_y: int, min_z: int, max_z: int, 
	voxel_size: float, min_pos: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	
	# Process all boundaries between voxels
	for y in range(min_y - 1, max_y + 1):
		var face_mask = {}
		
		# Build face mask for the boundary between y and y+1
		for x in range(min_x, max_x + 1):
			for z in range(min_z, max_z + 1):
				var pos = Vector3i(x, y, z)
				var next_pos = Vector3i(x, y + 1, z)
				
				var is_solid = _is_voxel_solid(pos, voxel_data, octree, voxel_size, min_pos)
				var next_solid = _is_voxel_solid(next_pos, voxel_data, octree, voxel_size, min_pos)
				
				# Render face if there's a transition
				if is_solid != next_solid:
					var direction = 1 if is_solid else -1
					face_mask[Vector2i(x, z)] = direction
		
		if face_mask.is_empty():
			continue
		
		# Greedy merge faces (scan deterministically)
		var merged = {}
		var rects_added = 0
		for xx in range(min_x, max_x + 1):
			for zz in range(min_z, max_z + 1):
				var pos = Vector2i(xx, zz)
				if not face_mask.has(pos) or merged.has(pos):
					continue
				var direction = face_mask[pos]
				# Find width
				var width = 1
				while pos.x + width <= max_x and face_mask.has(Vector2i(pos.x + width, pos.y)) and face_mask.get(Vector2i(pos.x + width, pos.y)) == direction:
					width += 1
				# Find height
				var height = 1
				var can_extend = true
				while can_extend:
					if pos.y + height > max_z:
						break
					for i in range(width):
						if not face_mask.has(Vector2i(pos.x + i, pos.y + height)) or face_mask.get(Vector2i(pos.x + i, pos.y + height)) != direction:
							can_extend = false
							break
					if can_extend:
						height += 1
				# Mark merged
				for i in range(height):
					for j in range(width):
						merged[Vector2i(pos.x + j, pos.y + i)] = true
				_add_quad_y(y, pos.x, pos.y, width, height, direction, voxel_size, min_pos, vertices, indices)
				rects_added += 1
		# Debug: if too many small rects, print info
		if debug_enabled and rects_added > 256:
			print("⚠️ GREEDY: Added %d rects at Y layer %d" % [rects_added, y])

## Greedy mesh Z-axis faces (XY plane)
func _greedy_mesh_z_axis(voxel_data: Dictionary, octree: VoxelOctree, min_x: int, max_x: int, min_y: int, max_y: int, min_z: int, max_z: int, 
	voxel_size: float, min_pos: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	
	# Process all boundaries between voxels
	for z in range(min_z - 1, max_z + 1):
		var face_mask = {}
		
		# Build face mask for the boundary between z and z+1
		for x in range(min_x, max_x + 1):
			for y in range(min_y, max_y + 1):
				var pos = Vector3i(x, y, z)
				var next_pos = Vector3i(x, y, z + 1)
				
				var is_solid = _is_voxel_solid(pos, voxel_data, octree, voxel_size, min_pos)
				var next_solid = _is_voxel_solid(next_pos, voxel_data, octree, voxel_size, min_pos)
				
				# Render face if there's a transition
				if is_solid != next_solid:
					var direction = 1 if is_solid else -1
					face_mask[Vector2i(x, y)] = direction
		
		if face_mask.is_empty():
			continue
		
		# Greedy merge faces (scan deterministically)
		var merged = {}
		var rects_added = 0
		for xx in range(min_x, max_x + 1):
			for yy in range(min_y, max_y + 1):
				var pos = Vector2i(xx, yy)
				if not face_mask.has(pos) or merged.has(pos):
					continue
				var direction = face_mask[pos]
				var width = 1
				while pos.x + width <= max_x and face_mask.has(Vector2i(pos.x + width, pos.y)) and face_mask.get(Vector2i(pos.x + width, pos.y)) == direction:
					width += 1
				var height = 1
				var can_extend = true
				while can_extend:
					if pos.y + height > max_y:
						break
					for i in range(width):
						if not face_mask.has(Vector2i(pos.x + i, pos.y + height)) or face_mask.get(Vector2i(pos.x + i, pos.y + height)) != direction:
							can_extend = false
							break
					if can_extend:
						height += 1
				for i in range(height):
					for j in range(width):
						merged[Vector2i(pos.x + j, pos.y + i)] = true
				_add_quad_z(z, pos.x, pos.y, width, height, direction, voxel_size, min_pos, vertices, indices)
				rects_added += 1
		if debug_enabled and rects_added > 256:
			print("⚠️ GREEDY: Added %d rects at Z layer %d" % [rects_added, z])

## Add X-axis quad
func _add_quad_x(x: int, y0: int, z0: int, width: int, height: int, direction: int, voxel_size: float, min_pos: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var base_idx = vertices.size()
	# X position is at the boundary between voxel x and x+1
	var x_pos = (x + 1) * voxel_size
	var y_pos = y0 * voxel_size
	var z_pos = z0 * voxel_size
	var w = width * voxel_size
	var h = height * voxel_size
	
	# Consistent winding for correct normals (counter-clockwise when viewing from outside)
	if direction > 0:  # +X face (solid on left, empty on right)
		vertices.append(Vector3(x_pos, y_pos, z_pos))
		vertices.append(Vector3(x_pos, y_pos, z_pos + h))
		vertices.append(Vector3(x_pos, y_pos + w, z_pos + h))
		vertices.append(Vector3(x_pos, y_pos + w, z_pos))
	else:  # -X face (empty on left, solid on right)
		vertices.append(Vector3(x_pos, y_pos, z_pos))
		vertices.append(Vector3(x_pos, y_pos + w, z_pos))
		vertices.append(Vector3(x_pos, y_pos + w, z_pos + h))
		vertices.append(Vector3(x_pos, y_pos, z_pos + h))
	
	indices.append(base_idx)
	indices.append(base_idx + 1)
	indices.append(base_idx + 2)
	indices.append(base_idx)
	indices.append(base_idx + 2)
	indices.append(base_idx + 3)

## Add Y-axis quad
func _add_quad_y(y: int, x0: int, z0: int, width: int, height: int, direction: int, voxel_size: float, min_pos: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var base_idx = vertices.size()
	# Y position is at the boundary between voxel y and y+1
	var y_pos = (y + 1) * voxel_size
	var x_pos = x0 * voxel_size
	var z_pos = z0 * voxel_size
	var w = width * voxel_size
	var h = height * voxel_size
	
	# Consistent winding for correct normals (counter-clockwise when viewing from outside)
	if direction > 0:  # +Y face (solid below, empty above)
		vertices.append(Vector3(x_pos, y_pos, z_pos))
		vertices.append(Vector3(x_pos + w, y_pos, z_pos))
		vertices.append(Vector3(x_pos + w, y_pos, z_pos + h))
		vertices.append(Vector3(x_pos, y_pos, z_pos + h))
	else:  # -Y face (empty below, solid above)
		vertices.append(Vector3(x_pos, y_pos, z_pos))
		vertices.append(Vector3(x_pos, y_pos, z_pos + h))
		vertices.append(Vector3(x_pos + w, y_pos, z_pos + h))
		vertices.append(Vector3(x_pos + w, y_pos, z_pos))
	
	indices.append(base_idx)
	indices.append(base_idx + 1)
	indices.append(base_idx + 2)
	indices.append(base_idx)
	indices.append(base_idx + 2)
	indices.append(base_idx + 3)

## Add Z-axis quad
func _add_quad_z(z: int, x0: int, y0: int, width: int, height: int, direction: int, voxel_size: float, min_pos: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var base_idx = vertices.size()
	# Z position is at the boundary between voxel z and z+1
	var z_pos = (z + 1) * voxel_size
	var x_pos = x0 * voxel_size
	var y_pos = y0 * voxel_size
	var w = width * voxel_size
	var h = height * voxel_size
	
	# Consistent winding for correct normals (counter-clockwise when viewing from outside)
	if direction > 0:  # +Z face (solid below, empty above)
		vertices.append(Vector3(x_pos, y_pos, z_pos))
		vertices.append(Vector3(x_pos + w, y_pos, z_pos))
		vertices.append(Vector3(x_pos + w, y_pos + h, z_pos))
		vertices.append(Vector3(x_pos, y_pos + h, z_pos))
	else:  # -Z face (empty below, solid above)
		vertices.append(Vector3(x_pos, y_pos, z_pos))
		vertices.append(Vector3(x_pos, y_pos + h, z_pos))
		vertices.append(Vector3(x_pos + w, y_pos + h, z_pos))
		vertices.append(Vector3(x_pos + w, y_pos, z_pos))
	
	indices.append(base_idx)
	indices.append(base_idx + 1)
	indices.append(base_idx + 2)
	indices.append(base_idx)
	indices.append(base_idx + 2)
	indices.append(base_idx + 3)

## Calculate smooth normals for the mesh
func _calculate_normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var normals = PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.ZERO)
	
	# Accumulate face normals for each vertex
	for i in range(0, indices.size(), 3):
		var i0 = indices[i]
		var i1 = indices[i + 1]
		var i2 = indices[i + 2]
		
		var v0 = vertices[i0]
		var v1 = vertices[i1]
		var v2 = vertices[i2]
		
		var edge1 = v1 - v0
		var edge2 = v2 - v0
		var face_normal = edge1.cross(edge2)
		
		# Add to all three vertices
		normals[i0] += face_normal
		normals[i1] += face_normal
		normals[i2] += face_normal
	
	# Normalize all normals
	for i in range(normals.size()):
		if normals[i].length() > 0:
			normals[i] = normals[i].normalized()
		else:
			normals[i] = Vector3.UP
	
	return normals
