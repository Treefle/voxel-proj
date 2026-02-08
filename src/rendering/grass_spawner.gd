# Spawner for grass on terrain surfaces
# Places grass on top of dirt voxels with wind animation
extends Node3D
class_name GrassSpawner

var voxel_data: Object  # VoxelData reference
var grass_materials: Dictionary = {}
var grass_mesh: Mesh
var grass_instances: Array[Node3D] = []

# Grass spawning
const GRASS_SPAWN_RATE: float = 1.0  # 1.0 = 100%, 0.5 = 50%, etc.
const GRASS_DENSITY_MULTIPLIER: float = 3.0  # Spawn multiple instances per surface
const TAPER_RADIUS: float = 45.0  # Radius from center where density is full
const TAPER_FALLOFF: float = 25.0  # Distance over which density tapers to edges

# Wind data for animation coordination
var wind_time: float = 0.0
var wind_direction: Vector3 = Vector3.RIGHT

func _ready() -> void:
	print("🌱 [GrassSpawner._ready()] CALLED AT: " + str(Time.get_ticks_msec()))
#	print("=" * 60)
	print("🌱 [GrassSpawner._ready()] STARTING")
	print("  this: " + str(self))
	print("  is_node_ready(): " + str(is_node_ready()))
	print("  owner: " + str(owner))
	
	print("\n  Step 1: Find ChunkMesh in scene root...")
	var chunk_mesh = get_tree().root.find_child("ChunkMesh", true, false)
	if chunk_mesh == null:
		printerr("  ❌ ChunkMesh not found in scene!")
		print("    Scene root children:")
		for child in get_tree().root.get_children():
			print("      - " + child.name + " (" + child.get_class() + ")")
		return
	print("  ✅ Found ChunkMesh: " + chunk_mesh.name)
	
	print("\n  Step 2: Get voxel data from ChunkMesh...")
	voxel_data = chunk_mesh.get_voxel_data()
	if voxel_data == null:
		printerr("  ❌ ChunkMesh.get_voxel_data() returned null!")
		return
	print("  ✅ Got voxel_data: " + voxel_data.get_class())
	
	print("\n  Step 3: Create grass materials...")
	grass_materials = GrassTerrainMaterial.create_grass_materials()
	print("  Created " + str(grass_materials.size()) + " material variants")
	if grass_materials.size() == 0:
		printerr("  ❌ No grass materials were created!")
		return
	print("  ✅ Materials ready")
	
	print("\n  Step 4: Generate grass mesh...")
	grass_mesh = GrassMeshGenerator.generate_grass_mesh(2.0)
	if grass_mesh == null:
		printerr("  ❌ Grass mesh generation failed!")
		return
	print("  ✅ Mesh generated: " + str(grass_mesh.get_surface_count()) + " surfaces")
	
	print("\n  Step 5: Creating test objects...")
	
	# Get scene root for world-space positioning
	var scene_root = get_tree().root
	
	# Test 1: Simple colored cube to verify positioning
	print("  Test 1: Creating yellow cube...")
	var test_cube = MeshInstance3D.new()
	test_cube.mesh = BoxMesh.new()
	if test_cube.mesh == null:
		print("    ❌ BoxMesh.new() failed!")
	else:
		print("    ✅ BoxMesh created")
	test_cube.scale = Vector3(1.0, 2.0, 1.0)
	var cube_mat = StandardMaterial3D.new()
	cube_mat.albedo_color = Color.YELLOW
	cube_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	test_cube.material_override = cube_mat
	test_cube.name = "TestCube"
	scene_root.add_child.call_deferred(test_cube)
	test_cube.set.call_deferred("global_position", Vector3(60, 85, 50))
	print("✅ Test cube (YELLOW) at global (60, 85, 50)")
	
	# Test 2: Grass mesh with bright material
	print("  Test 2: Creating bright green grass...")
	if grass_mesh == null:
		print("    ❌ grass_mesh is NULL!")
	else:
		print("    ✅ grass_mesh exists with " + str(grass_mesh.get_surface_count()) + " surfaces")
	
	var test_grass = MeshInstance3D.new()
	test_grass.mesh = grass_mesh
	if test_grass.mesh == null:
		print("    ❌ Failed to assign grass_mesh!")
	else:
		print("    ✅ grass_mesh assigned")
	
	# Create a bright test material
	var test_material = StandardMaterial3D.new()
	test_material.albedo_color = Color(0.0, 1.0, 0.0, 1.0)  # Bright green
	test_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	test_grass.material_override = test_material
	test_grass.name = "TestGrass"
	scene_root.add_child.call_deferred(test_grass)
	test_grass.set.call_deferred("global_position", Vector3(70, 85, 50))
	print("✅ Test grass (BRIGHT GREEN) at global (70, 85, 50)")
	
	# Test 3: Using the actual grass material
	print("  Test 3: Creating shader-based grass...")
	if grass_materials.is_empty():
		print("    ❌ grass_materials is EMPTY!")
	elif 0 not in grass_materials:
		print("    ❌ Material variant 0 not found! Available: " + str(grass_materials.keys()))
	else:
		print("    ✅ Material variant 0 exists")
	
	var test_grass_shader = MeshInstance3D.new()
	test_grass_shader.mesh = grass_mesh
	if grass_materials.size() > 0:
		test_grass_shader.material_override = grass_materials[0]
		print("    ✅ Material 0 assigned")
	else:
		print("    ❌ No materials available!")
	test_grass_shader.name = "TestGrassShader"
	scene_root.add_child.call_deferred(test_grass_shader)
	test_grass_shader.set.call_deferred("global_position", Vector3(80, 85, 50))
	print("    ✅ Test grass (SHADER) at global (80, 85, 50)")
	print("  ✅ All test objects created")
	
	print("\n🌱 [GrassSpawner._ready()] COMPLETE")
	print("  Total children added: " + str(get_child_count()))
	print("  SUCCESS - All systems initialized successfully!")
	
	# Spawn grass on surfaces
	print("\n🌱 [GrassSpawner] Auto-spawning grass...")
	call_deferred("spawn_grass_on_surface")
#	print("=" * 60 + "\n")

func spawn_grass_on_surface() -> void:
	"""Spawn grass on top of dirt voxels"""
#	print("\n" + "=" * 60)
	print("🌱 spawn_grass_on_surface() called")
#	print("=" * 60 + "\n")
	
	print("Pre-flight checks:")
	print("  voxel_data: " + ("✅ OK (" + voxel_data.get_class() + ")" if voxel_data else "❌ NULL"))
	print("  grass_mesh: " + ("✅ OK" if grass_mesh else "❌ NULL"))
	print("  grass_materials.size(): " + str(grass_materials.size()))
	
	if not voxel_data:
		printerr("❌ Voxel data not initialized!")
		return
	
	if grass_mesh == null:
		printerr("❌ Grass mesh not generated!")
		return
	
	if grass_materials.is_empty():
		printerr("❌ No grass materials created!")
		return
	
	print("✅ All pre-flight checks passed\n")
	print("Scanning for dirt surfaces...")
	print("  Grid: " + str(VoxelData.WIDTH) + "x" + str(VoxelData.DEPTH) + "x" + str(VoxelData.HEIGHT) + " voxels")
	
	var grass_count = 0
	var dirt_count = 0
	var surface_count = 0
	var _start_time = Time.get_ticks_msec()
	var sample_positions: Array[String] = []
	var voxel_type_counts: Dictionary = {}
	var sample_voxels: Array[String] = []
	var voxel_count = 0
	
	# Iterate through all voxels to find dirt surfaces
	for y in range(VoxelData.HEIGHT - 1):  # -1 to check what's above
		for z in range(VoxelData.DEPTH):
			for x in range(VoxelData.WIDTH):
				voxel_count += 1
				
				# Progress report
				if voxel_count % 10000 == 0:
					print("  ⏳ Processing voxel " + str(voxel_count) + "...")
				
				var current_voxel = voxel_data.get_voxel(x, y, z)
				var above_voxel = voxel_data.get_voxel(x, y + 1, z)
				
				# Count voxel types for debugging
				if current_voxel not in voxel_type_counts:
					voxel_type_counts[current_voxel] = 0
				voxel_type_counts[current_voxel] += 1
				
				# Sample some voxels for debugging
				if sample_voxels.size() < 10 and current_voxel != 0:
					sample_voxels.append("(%d,%d,%d)=%d above=%d" % [x, y, z, current_voxel, above_voxel])
				
				# Check if current is dirt and above is NOT dirt (surface)
				# This includes air (0), grass (2), or stone (1) above
				if current_voxel == 3 and above_voxel != 3:  # DIRT with non-DIRT above
					surface_count += 1
					# Calculate taper factor based on distance from world center
					var spawn_pos = Vector3(x, y + 1, z)
					var world_center = Vector3(VoxelData.WIDTH * 0.5, VoxelData.HEIGHT * 0.5, VoxelData.DEPTH * 0.5)
					var dist_from_center = spawn_pos.distance_to(world_center)
					var taper_factor = 1.0
					if dist_from_center > TAPER_RADIUS:
						taper_factor = max(0.0, 1.0 - (dist_from_center - TAPER_RADIUS) / TAPER_FALLOFF)
					
					# Spawn grass with density multiplier and taper
					var spawn_chance = GRASS_SPAWN_RATE * GRASS_DENSITY_MULTIPLIER * taper_factor
					if randf() <= spawn_chance:
						_spawn_grass_at(x, y + 1, z)
						grass_count += 1
					
					# Save first few positions for debugging
					if sample_positions.size() < 3:
						sample_positions.append("(%d, %d, %d)" % [x, y + 1, z])
					
					# Log progress every 5000 grass instances
					if grass_count % 5000 == 0:
						print("  ⏳ Progress: " + str(grass_count) + " grass instances spawned...")
	#print("\n" + "═" * 60)
	print("✅ Grass spawning complete!")
	#print("═" * 60)
	print("Results:")
	print("  Total voxels scanned: " + str(VoxelData.WIDTH * VoxelData.DEPTH * (VoxelData.HEIGHT - 1)))
	print("  Voxel type breakdown:")
	for voxel_type in voxel_type_counts.keys():
		var type_name = ["AIR", "STONE", "GRASS", "DIRT"][voxel_type] if voxel_type < 4 else str(voxel_type)
		print("    [" + str(voxel_type) + "] " + type_name + ": " + str(voxel_type_counts[voxel_type]))
	print("  Dirt surfaces (with air above): " + str(surface_count))
	print("  Grass instances spawned: " + str(grass_count))
	print("  Spawn rate: " + str(int(GRASS_SPAWN_RATE * 100)) + "%")
	if surface_count > 0 and grass_count == 0:
		print("  ⚠️ WARNING: Found " + str(surface_count) + " surfaces but spawned 0 grass!")
	if surface_count == 0 and dirt_count > 0:
		print("  ⚠️ WARNING: Found " + str(dirt_count) + " dirt voxels but 0 surfaces!")
		print("  Sample voxels: " + str(sample_voxels))
	if sample_positions.size() > 0:
		print("  Sample spawn positions: " + str(sample_positions))
	#print("  Time taken: " + str(spawn_time) + "ms")
	#print("═" * 60 + "\n")

## Spawn a single grass instance at voxel position
func _spawn_grass_at(x: int, y: int, z: int) -> void:
	if grass_materials.is_empty():
		push_error("❌ No grass materials available!")
		return
	
	# Create mesh instance for grass
	var grass_instance = MeshInstance3D.new()
	if grass_instance == null:
		printerr("❌ Failed to create MeshInstance3D!")
		return
	
	grass_instance.mesh = grass_mesh
	if grass_instance.mesh == null:
		printerr("❌ Failed to assign grass_mesh to instance!")
		return
	
	# Select random material variant
	var variant = randi() % grass_materials.size()
	if variant not in grass_materials:
		printerr("❌ Invalid variant " + str(variant) + ", available: " + str(grass_materials.keys()))
		variant = 0
	
	grass_instance.material_override = grass_materials[variant]
	
	# Position at voxel center
	grass_instance.position = Vector3(x, y, z)
	
	# Add to scene
	add_child(grass_instance)
	grass_instances.append(grass_instance)

func _process(_delta: float) -> void:
	"""Process grass (wind is handled by shader using TIME)"""
	wind_time += _delta  # Just track time for any future systems

func get_grass_count() -> int:
	return grass_instances.size()

func get_grass_stats() -> Dictionary:
	return {
		"grass_instances": grass_instances.size(),
		"material_variants": grass_materials.size(),
		"wind_time": wind_time,
		"wind_direction": wind_direction,
	}

## Clear all grass
func clear_grass() -> void:
	for grass in grass_instances:
		grass.queue_free()
	grass_instances.clear()
	print("🧹 Grass cleared")
