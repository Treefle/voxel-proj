# Quick test to verify mesh generation is working
extends Node3D

func _ready() -> void:
	print("\n=== MESH GENERATION TEST ===\n")
	
	# Create a simple octree with some destruction
	var bounds = AABB(Vector3(0, 0, 0), Vector3(0.4064, 0.4064, 0.4064))
	var octree = VoxelOctree.new(bounds, 6)
	
	print("✓ Created octree with bounds: %s" % bounds)
	
	# Test destroying a sphere
	var destroyed = 0
	var center = Vector3(0.2, 0.2, 0.2)  # Center of chunk
	var radius = 0.1
	
	# Manually destroy some voxels
	var voxel_size = 0.0254
	for x in range(int((bounds.position.x - center.x - radius) / voxel_size), int((bounds.position.x + center.x + radius) / voxel_size) + 1):
		for y in range(int((bounds.position.y - center.y - radius) / voxel_size), int((bounds.position.y + center.y + radius) / voxel_size) + 1):
			for z in range(int((bounds.position.z - center.z - radius) / voxel_size), int((bounds.position.z + center.z + radius) / voxel_size) + 1):
				var voxel_pos = Vector3(x, y, z) * voxel_size + bounds.position
				var dist = voxel_pos.distance_to(center)
				if dist <= radius:
					if octree.set_voxel(voxel_pos, 0):
						destroyed += 1
	
	print("✓ Destroyed %d voxels" % destroyed)
	
	# Now test marching cubes
	var marching_cubes = MarchingCubes.new()
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var mesh = marching_cubes.generate_mesh(octree, bounds, voxel_size, vertices, indices)
	
	print("✓ Generated mesh: %d vertices, %d indices" % [vertices.size(), indices.size()])
	
	if mesh and mesh.get_surface_count() > 0:
		print("✓ Mesh has %d surfaces" % mesh.get_surface_count())
		var arrays = mesh.surface_get_arrays(0)
		var mesh_vertices = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		print("✓ First surface has %d vertices" % mesh_vertices.size())
	else:
		print("⚠️ Mesh has no surfaces!")
	
	print("\n=== TEST COMPLETE ===\n")
	
	# Cleanup
	get_tree().quit()
