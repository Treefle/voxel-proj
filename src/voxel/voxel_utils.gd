# Voxel utility functions for common operations
# Includes flood filling, painting, and bulk operations

extends Object
class_name VoxelUtils

const VOXEL_SIZE = 0.0254

## Flood fill voxels starting from a position (like paint bucket tool)
static func flood_fill(octree: VoxelOctree, start_pos: Vector3, new_value: int, max_iterations: int = 10000) -> int:
	if not octree.world_bounds.has_point(start_pos):
		return 0
	
	var filled_count = 0
	var original_value = octree.get_voxel(start_pos)
	
	if original_value == new_value:
		return 0  # No change needed
	
	# BFS flood fill using array as queue
	var queue: Array = []
	var visited = {}
	
	queue.append(start_pos)
	visited[start_pos] = true
	
	var iterations = 0
	var queue_idx = 0
	while queue_idx < queue.size() and iterations < max_iterations:
		iterations += 1
		var current_pos: Vector3 = queue[queue_idx]
		queue_idx += 1
		
		# Set this voxel
		if octree.set_voxel(current_pos, new_value):
			filled_count += 1
		
		# Check 6 neighbors (26-connected would be 26)
		var neighbors = [
			current_pos + Vector3(VOXEL_SIZE, 0, 0),
			current_pos - Vector3(VOXEL_SIZE, 0, 0),
			current_pos + Vector3(0, VOXEL_SIZE, 0),
			current_pos - Vector3(0, VOXEL_SIZE, 0),
			current_pos + Vector3(0, 0, VOXEL_SIZE),
			current_pos - Vector3(0, 0, VOXEL_SIZE),
		]
		
		for neighbor_pos in neighbors:
			var hash = str(neighbor_pos.round())
			if hash not in visited and octree.world_bounds.has_point(neighbor_pos):
				if octree.get_voxel(neighbor_pos) == original_value:
					queue.append(neighbor_pos)
					visited[hash] = true
	
	return filled_count

## Smooth voxel surface by removing isolated voxels
static func smooth_surface(octree: VoxelOctree, region: AABB, iterations: int = 1) -> int:
	var removed_count = 0
	
	for _iter in range(iterations):
		var voxels_to_remove = []
		var voxels_in_region = octree.get_voxels_in_region(region)
		
		for voxel_pos in voxels_in_region:
			# Count solid neighbors
			var neighbor_count = 0
			
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						if dx == 0 and dy == 0 and dz == 0:
							continue
						
						var neighbor_pos = voxel_pos + Vector3(dx, dy, dz) * VOXEL_SIZE
						if octree.get_voxel(neighbor_pos) == 1:
							neighbor_count += 1
			
			# Remove if less than 3 neighbors (isolated)
			if neighbor_count < 3:
				voxels_to_remove.append(voxel_pos)
		
		# Apply removals
		for voxel_pos in voxels_to_remove:
			if octree.set_voxel(voxel_pos, 0):
				removed_count += 1
	
	return removed_count

## Fill cavity/hole by expanding from surface
static func fill_cavity(octree: VoxelOctree, cavity_center: Vector3, fill_radius: float) -> int:
	var filled_count = 0
	var fill_region = AABB(cavity_center - Vector3.ONE * fill_radius, Vector3.ONE * fill_radius * 2)
	var empty_voxels = []
	
	# Get all empty voxels in region
	var pos = fill_region.position
	while pos.x < fill_region.position.x + fill_region.size.x:
		pos.y = fill_region.position.y
		while pos.y < fill_region.position.y + fill_region.size.y:
			pos.z = fill_region.position.z
			while pos.z < fill_region.position.z + fill_region.size.z:
				if octree.get_voxel(pos) == 0:  # Empty
					var dist = pos.distance_to(cavity_center)
					if dist <= fill_radius:
						empty_voxels.append(pos)
				pos.z += VOXEL_SIZE
		pos.y += VOXEL_SIZE
	pos.x += VOXEL_SIZE
	
	# Fill empty voxels
	for voxel_pos in empty_voxels:
		if octree.set_voxel(voxel_pos, 1):
			filled_count += 1
	
	return filled_count

## Get voxel statistics in a region
static func get_region_stats(octree: VoxelOctree, region: AABB) -> Dictionary:
	var solid_count = 0
	var empty_count = 0
	var surface_count = 0
	
	var voxels = octree.get_voxels_in_region(region)
	
	for voxel_pos in voxels:
		var voxel = octree.get_voxel(voxel_pos)
		if voxel == 1:
			solid_count += 1
			
			# Check if on surface
			var neighbor_solid = 0
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						if dx == 0 and dy == 0 and dz == 0:
							continue
						var neighbor = octree.get_voxel(voxel_pos + Vector3(dx, dy, dz) * VOXEL_SIZE)
						if neighbor == 0:
							surface_count += 1
							break
		else:
			empty_count += 1
	
	return {
		"solid": solid_count,
		"empty": empty_count,
		"surface": surface_count,
		"density": float(solid_count) / (solid_count + empty_count) if (solid_count + empty_count) > 0 else 0.0
	}

## Paint voxels in a sphere (additive)
static func paint_sphere(octree: VoxelOctree, center: Vector3, radius: float) -> int:
	var painted_count = 0
	var paint_region = AABB(center - Vector3.ONE * radius, Vector3.ONE * radius * 2)
	
	var pos = paint_region.position
	while pos.x < paint_region.position.x + paint_region.size.x:
		pos.y = paint_region.position.y
		while pos.y < paint_region.position.y + paint_region.size.y:
			pos.z = paint_region.position.z
			while pos.z < paint_region.position.z + paint_region.size.z:
				var dist = pos.distance_to(center)
				if dist <= radius:
					if octree.set_voxel(pos, 1):
						painted_count += 1
				pos.z += VOXEL_SIZE
		pos.y += VOXEL_SIZE
	pos.x += VOXEL_SIZE
	
	return painted_count

## Create hollow sphere (shell structure)
static func create_shell_sphere(octree: VoxelOctree, center: Vector3, outer_radius: float, inner_radius: float) -> int:
	var created_count = 0
	var shell_region = AABB(center - Vector3.ONE * outer_radius, Vector3.ONE * outer_radius * 2)
	
	var pos = shell_region.position
	while pos.x < shell_region.position.x + shell_region.size.x:
		pos.y = shell_region.position.y
		while pos.y < shell_region.position.y + shell_region.size.y:
			pos.z = shell_region.position.z
			while pos.z < shell_region.position.z + shell_region.size.z:
				var dist = pos.distance_to(center)
				# Create voxel if in shell range
				if dist <= outer_radius and dist >= inner_radius:
					if octree.set_voxel(pos, 1):
						created_count += 1
				else:
					# Clear if inside hollow
					if dist < inner_radius:
						if octree.get_voxel(pos) == 1:
							octree.set_voxel(pos, 0)
				pos.z += VOXEL_SIZE
		pos.y += VOXEL_SIZE
	pos.x += VOXEL_SIZE
	
	return created_count

## Expand all voxels by 1 voxel (dilation)
static func dilate(octree: VoxelOctree, region: AABB) -> int:
	var dilated_count = 0
	var voxels_to_add = []
	var existing_voxels = octree.get_voxels_in_region(region)
	
	# For each existing voxel, mark neighbors for addition
	for voxel_pos in existing_voxels:
		if octree.get_voxel(voxel_pos) == 1:
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						var neighbor_pos = voxel_pos + Vector3(dx, dy, dz) * VOXEL_SIZE
						if region.has_point(neighbor_pos) and octree.get_voxel(neighbor_pos) == 0:
							voxels_to_add.append(neighbor_pos)
	
	# Add marked voxels
	for voxel_pos in voxels_to_add:
		if octree.set_voxel(voxel_pos, 1):
			dilated_count += 1
	
	return dilated_count

## Contract all voxels by 1 voxel (erosion)
static func erode(octree: VoxelOctree, region: AABB) -> int:
	var eroded_count = 0
	var voxels_to_remove = []
	var existing_voxels = octree.get_voxels_in_region(region)
	
	# Find surface voxels (neighbors to empty space)
	for voxel_pos in existing_voxels:
		if octree.get_voxel(voxel_pos) == 1:
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					for dz in range(-1, 2):
						if dx == 0 and dy == 0 and dz == 0:
							continue
						var neighbor = octree.get_voxel(voxel_pos + Vector3(dx, dy, dz) * VOXEL_SIZE)
						if neighbor == 0:
							voxels_to_remove.append(voxel_pos)
							break
	
	# Remove surface voxels
	for voxel_pos in voxels_to_remove:
		if octree.set_voxel(voxel_pos, 0):
			eroded_count += 1
	
	return eroded_count
