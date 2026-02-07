# Octree-based voxel storage for hierarchical spatial queries
# Performance optimized for destruction and LOD operations
# Voxel size: 1 inch (0.0254m) - standard for destructible environments

extends Object
class_name VoxelOctree

const INCH_TO_METERS = 0.0254
const VOXEL_SIZE = INCH_TO_METERS  # 1 inch in meters
const MAX_DEPTH = 8  # 2^8 = 256^3 voxels max per octree
const LEAF_THRESHOLD = 1  # Subdivide when more than 1 voxel differs

class OctreeNode:
	var children: Array[OctreeNode]
	var is_leaf: bool = true
	var value: int = 0  # 0 = empty, 1 = solid
	var bounds: AABB
	var depth: int = 0
	
	func _init(p_bounds: AABB, p_depth: int) -> void:
		bounds = p_bounds
		depth = p_depth
		children.resize(8)
		for i in range(8):
			children[i] = null

var root: OctreeNode
var world_bounds: AABB
var max_depth: int

func _init(p_bounds: AABB, p_max_depth: int = MAX_DEPTH) -> void:
	world_bounds = p_bounds
	max_depth = p_max_depth
	root = OctreeNode.new(p_bounds, 0)
	root.value = 0  # Start with fully empty (air)

## Set voxel at position. Returns true if modification occurred.
func set_voxel(pos: Vector3, value: int) -> bool:
	if not world_bounds.has_point(pos):
		return false
	return _set_voxel_recursive(root, pos, value, 0)

## Batch set multiple voxels (optimized for terrain generation - subdivides once, then bulk fills)
func set_voxels_batch(voxel_list: Array) -> int:
	if voxel_list.is_empty():
		return 0
	
	# First pass: ensure all children are created up to max_depth-1
	# This avoids repeated subdivision during bulk filling
	var count = 0
	for item in voxel_list:
		var pos = item[0] as Vector3
		var value = item[1] as int
		
		# Navigate to leaf but don't set yet
		var node = root
		for depth in range(max_depth - 1):
			if node.is_leaf:
				_subdivide_node(node)
			
			var center = node.bounds.get_center()
			var octant = _get_octant_index(pos, center)
			var child_bounds = _get_child_bounds(node.bounds, octant)
			
			if node.children[octant] == null:
				node.children[octant] = OctreeNode.new(child_bounds, depth + 1)
				node.children[octant].value = node.value
			
			node = node.children[octant]
		
		# Now set the value at this leaf
		if node.value != value:
			node.value = value
			count += 1
	
	return count

func _set_voxel_recursive(node: OctreeNode, pos: Vector3, value: int, depth: int) -> bool:
	# Check if we're at leaf depth or max subdivision
	if depth >= max_depth or node.is_leaf:
		if node.value == value:
			return false  # No change
		
		# If leaf and needs subdivision, subdivide
		if depth < max_depth and node.is_leaf:
			_subdivide_node(node)
			# Recursively set on new children
			return _set_voxel_recursive(node, pos, value, depth)
		else:
			# Can't subdivide further, update value
			node.value = value
			return true
	
	# Find which octant the position falls into
	var center = node.bounds.get_center()
	var octant = _get_octant_index(pos, center)
	var child_bounds = _get_child_bounds(node.bounds, octant)
	
	# Create child if needed
	if node.children[octant] == null:
		node.children[octant] = OctreeNode.new(child_bounds, depth + 1)
		node.children[octant].value = node.value  # Inherit parent value
	
	return _set_voxel_recursive(node.children[octant], pos, value, depth + 1)

## Get voxel at position. Returns 0 (empty) or 1 (solid).
func get_voxel(pos: Vector3) -> int:
	if not world_bounds.has_point(pos):
		return 0
	return _get_voxel_recursive(root, pos, 0)

func _get_voxel_recursive(node: OctreeNode, pos: Vector3, depth: int) -> int:
	if node == null or node.is_leaf:
		return node.value if node else 0
	
	var center = node.bounds.get_center()
	var octant = _get_octant_index(pos, center)
	
	if node.children[octant] == null:
		return node.value  # Return parent value if child not created
	
	return _get_voxel_recursive(node.children[octant], pos, depth + 1)

## Subdivide a node into 8 children
func _subdivide_node(node: OctreeNode) -> void:
	if not node.is_leaf:
		return
	
	node.is_leaf = false
	var half_extents = node.bounds.size * 0.25  # 0.25 because AABB.size is already doubled
	var min_corner = node.bounds.position
	
	for i in range(8):
		var child_bounds = _get_child_bounds(node.bounds, i)
		node.children[i] = OctreeNode.new(child_bounds, node.depth + 1)
		node.children[i].value = node.value

## Get octant index (0-7) for position relative to center
func _get_octant_index(pos: Vector3, center: Vector3) -> int:
	var idx = 0
	if pos.x >= center.x: idx |= 1
	if pos.y >= center.y: idx |= 2
	if pos.z >= center.z: idx |= 4
	return idx

## Get bounds for a child octant
func _get_child_bounds(parent_bounds: AABB, octant: int) -> AABB:
	var half_size = parent_bounds.size * 0.5
	var offset = Vector3(
		(octant & 1) * half_size.x,
		((octant >> 1) & 1) * half_size.y,
		((octant >> 2) & 1) * half_size.z
	)
	return AABB(parent_bounds.position + offset, half_size)

## Get all solid voxels in region (for marching cubes)
func get_voxels_in_region(region: AABB) -> PackedVector3Array:
	var voxels: PackedVector3Array = []
	_get_voxels_recursive(root, region, voxels, 0)
	return voxels

func _get_voxels_recursive(node: OctreeNode, region: AABB, voxels: PackedVector3Array, depth: int) -> void:
	if node == null or not node.bounds.intersects(region):
		return
	
	if node.is_leaf:
		if node.value == 1:  # Solid
			# Add representative voxel at bounds center
			voxels.append(node.bounds.get_center())
		return
	
	for i in range(8):
		if node.children[i] != null:
			_get_voxels_recursive(node.children[i], region, voxels, depth + 1)

## Count total voxels (for stats/debugging)
func count_voxels(target_value: int = 1) -> int:
	return _count_recursive(root, target_value)

func _count_recursive(node: OctreeNode, target_value: int) -> int:
	if node == null:
		return 0
	if node.is_leaf:
		return 1 if node.value == target_value else 0
	
	var count = 0
	for child in node.children:
		count += _count_recursive(child, target_value)
	return count

## Query voxels in a region, starting with large volumes for efficiency
## Returns array of [position, value] for all non-empty voxels in the region
## Pre-allocates memory for efficiency
func query_region(region: AABB, voxel_list: Array = []) -> Array:
	voxel_list.clear()
	if not region.intersects(world_bounds):
		return voxel_list
	
	var intersection = region.intersection(world_bounds)
	_query_region_recursive(root, intersection, voxel_list)
	return voxel_list

func _query_region_recursive(node: OctreeNode, region: AABB, voxel_list: Array) -> void:
	if node == null or not node.bounds.intersects(region):
		return
	
	# If node is fully solid or fully empty, can skip detailed iteration
	if node.is_leaf:
		if node.value != 0:  # Non-empty
			voxel_list.append([node.bounds.get_center(), node.value])
		return
	
	# Recursively query children
	for child in node.children:
		if child != null:
			_query_region_recursive(child, region, voxel_list)

## Get all solid voxel positions in a region (for destruction/collision)
## Optimized: stops at larger volumes if entire region is uniform
func get_solid_voxels_in_region(region: AABB, result_array: Array = []) -> Array:
	result_array.clear()
	if not region.intersects(world_bounds):
		return result_array
	
	var intersection = region.intersection(world_bounds)
	_collect_solid_voxels_recursive(root, intersection, result_array)
	return result_array

func _collect_solid_voxels_recursive(node: OctreeNode, region: AABB, voxel_list: Array) -> void:
	if node == null or not node.bounds.intersects(region):
		return
	
	# If entire node bounds are within region and node is uniform
	if region.encloses(node.bounds):
		if node.value != 0:  # Entire region is solid
			voxel_list.append([node.bounds.get_center(), node.value, node.bounds])
		return  # Can skip children - they inherit parent value
	
	# Partial overlap - need to check children
	if node.is_leaf:
		if node.value != 0:
			voxel_list.append([node.bounds.get_center(), node.value, node.bounds])
		return
	
	for child in node.children:
		if child != null:
			_collect_solid_voxels_recursive(child, region, voxel_list)

## Test if a sphere intersects any solid voxels (for fast destruction checks)
func has_solid_in_sphere(center: Vector3, radius: float) -> bool:
	var sphere_bounds = AABB(center - Vector3.ONE * radius, Vector3.ONE * radius * 2)
	if not sphere_bounds.intersects(world_bounds):
		return false
	
	var intersection = sphere_bounds.intersection(world_bounds)
	return _check_solid_in_sphere_recursive(root, center, radius, intersection)

func _check_solid_in_sphere_recursive(node: OctreeNode, center: Vector3, radius: float, region: AABB) -> bool:
	if node == null or not node.bounds.intersects(region):
		return false
	
	# Fast rejection: if entire node is empty, skip children
	if node.value == 0 and node.is_leaf:
		return false
	
	# Calculate distance from center to closest point on AABB bounds
	var closest = center.clamp(node.bounds.position, node.bounds.position + node.bounds.size)
	if closest.distance_to(center) > radius:
		return false  # Node doesn't intersect sphere
	
	if node.is_leaf:
		return node.value != 0
	
	# Check children
	for child in node.children:
		if child != null and _check_solid_in_sphere_recursive(child, center, radius, region):
			return true
	
	return false

## Optimize tree by merging identical leaf nodes
func optimize() -> void:
	_optimize_recursive(root)

func _optimize_recursive(node: OctreeNode) -> bool:
	if node == null or node.is_leaf:
		return true
	
	var all_children_same = true
	var child_value = -1
	
	for child in node.children:
		if child == null:
			continue
		
		if not _optimize_recursive(child):
			all_children_same = false
		
		if child_value == -1:
			child_value = child.value
		elif child.value != child_value:
			all_children_same = false
	
	if all_children_same and child_value != -1:
		node.is_leaf = true
		node.value = child_value
		for i in range(8):
			node.children[i] = null
		return true
	
	return false
