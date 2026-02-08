# Debug test for grass visibility
extends Node3D

func _ready() -> void:
	print("\n=== GRASS TEST ===\n")
	
	# Test 1: Check if GrassTerrainMaterial works
	print("Test 1: Creating grass materials...")
	var materials = GrassTerrainMaterial.create_grass_materials()
	print("  Created %d materials" % materials.size())
	
	# Test 2: Check if mesh generator works
	print("\nTest 2: Generating grass mesh...")
	var mesh = GrassMeshGenerator.generate_grass_mesh(1.0)
	print("  Mesh created with %d surfaces" % mesh.get_surface_count())
	
	# Test 3: Create a test grass instance at known position
	print("\nTest 3: Creating test grass instance...")
	var test_grass = MeshInstance3D.new()
	test_grass.mesh = mesh
	test_grass.material_override = materials[0]
	test_grass.position = Vector3(50, 20, 50)  # Middle of world
	add_child(test_grass)
	print("  Test grass at position: (50, 20, 50)")
	print("  Material: variant 0")
	
	# Test 4: Check voxel data
	print("\nTest 4: Checking voxel data...")
	var voxel_data = VoxelData.new()
	print("  Voxel data created: %s" % voxel_data.get_info())
	
	# Check what's at player position
	var player_x = 50
	var player_y = 80
	var player_z = 50
	var voxel_at_player = voxel_data.get_voxel(player_x, player_y, player_z)
	print("  Voxel at player (50, 80, 50): %d" % voxel_at_player)
	
	# Find some dirt/grass surfaces near player
	var found = 0
	for y in range(70, 85):
		for z in range(48, 52):
			for x in range(48, 52):
				var voxel = voxel_data.get_voxel(x, y, z)
				var above = voxel_data.get_voxel(x, y + 1, z)
				if voxel == 3 and above == 0 and found < 5:  # DIRT with AIR above
					print("    Found dirt surface at (%d, %d, %d)" % [x, y, z])
					
					# Create visible indicator
					var indicator = MeshInstance3D.new()
					indicator.mesh = BoxMesh.new()
					indicator.scale = Vector3(0.3, 0.3, 0.3)
					indicator.position = Vector3(x, y + 1, z)
					var mat = StandardMaterial3D.new()
					mat.albedo_color = Color.RED
					indicator.material_override = mat
					add_child(indicator)
					found += 1
	
	print("\n=== END TEST ===\n")
