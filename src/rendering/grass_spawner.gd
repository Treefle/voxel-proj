# Spawner for grass on terrain surfaces
# Places grass on top of dirt voxels with wind animation
extends Node3D
class_name GrassSpawner

var voxel_data: Object  # VoxelData reference
var grass_materials: Dictionary = {}
var grass_mesh: Mesh
var grass_mesh_short: Mesh
var grass_multimeshes: Dictionary = {}
var grass_multimesh_nodes: Array[MultiMeshInstance3D] = []

# Grass spawning
const GRASS_SPAWN_RATE: float = 1.0  # 1.0 = 100%, 0.5 = 50%, etc.
const GRASS_DENSITY_MULTIPLIER: float = 3.0  # Spawn multiple instances per surface
const TAPER_RADIUS: float = 45.0  # Radius from center where density is full
const TAPER_FALLOFF: float = 25.0  # Distance over which density tapers to edges

# Grass height + distribution
const GRASS_HEIGHT_NORMAL: float = 1.0
const GRASS_HEIGHT_SHORT: float = 0.2
const SHORT_GRASS_PROBABILITY: float = 0.85
const FLOWER_VARIANT_PROBABILITY: float = 0.08

# Density + variability
const CORNER_OFFSET: float = 0.35
const INSTANCE_SCALE_MIN: float = 0.85
const INSTANCE_SCALE_MAX: float = 1.2

# MultiMesh capacity controls
const MULTIMESH_GROW_STEP: int = 2048
const MULTIMESH_MAX_INSTANCES: int = 100000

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
	
	print("\n  Step 4: Generate grass meshes...")
	grass_mesh = GrassMeshGenerator.generate_grass_mesh(GRASS_HEIGHT_NORMAL)
	if grass_mesh == null:
		printerr("  ❌ Grass mesh generation failed!")
		return
	print("  ✅ Normal grass mesh generated: " + str(grass_mesh.get_surface_count()) + " surfaces")
	
	grass_mesh_short = GrassMeshGenerator.generate_grass_mesh(GRASS_HEIGHT_SHORT)
	if grass_mesh_short == null:
		printerr("  ❌ Short grass mesh generation failed!")
		return
	print("  ✅ Short grass mesh generated: " + str(grass_mesh_short.get_surface_count()) + " surfaces")

	print("\n  Step 4.5: Creating grass MultiMeshes...")
	_create_grass_multimeshes()
	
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
	print("  grass_mesh_short: " + ("✅ OK" if grass_mesh_short else "❌ NULL"))
	print("  grass_materials.size(): " + str(grass_materials.size()))
	
	if not voxel_data:
		printerr("❌ Voxel data not initialized!")
		return
	
	if grass_mesh == null:
		printerr("❌ Grass mesh not generated!")
		return
	if grass_mesh_short == null:
		printerr("❌ Short grass mesh not generated!")
		return
	
	if grass_materials.is_empty():
		printerr("❌ No grass materials created!")
		return

	if grass_multimeshes.is_empty():
		printerr("❌ Grass MultiMeshes not initialized!")
		return
	
	print("✅ All pre-flight checks passed\n")
	print("Scanning for dirt surfaces...")
	print("  Grid: " + str(VoxelData.WIDTH) + "x" + str(VoxelData.DEPTH) + "x" + str(VoxelData.HEIGHT) + " voxels")

	# Reset visible counts for a fresh spawn pass
	for key in grass_multimeshes.keys():
		var mm: MultiMesh = grass_multimeshes[key]
		mm.visible_instance_count = 0
	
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

## Spawn multiple grass instances at voxel position (one at each corner)
func _spawn_grass_at(x: int, y: int, z: int) -> void:
	if grass_materials.is_empty():
		push_error("❌ No grass materials available!")
		return

	var base_pos = Vector3(x, y, z)
	var corner_offsets = [
		Vector3(-CORNER_OFFSET, 0.0, -CORNER_OFFSET),
		Vector3(-CORNER_OFFSET, 0.0, CORNER_OFFSET),
		Vector3(CORNER_OFFSET, 0.0, -CORNER_OFFSET),
		Vector3(CORNER_OFFSET, 0.0, CORNER_OFFSET),
	]

	for offset in corner_offsets:
		_spawn_grass_instance(base_pos + offset)

func _spawn_grass_instance(position: Vector3) -> void:
	# Select random material variant (flowers less common)
	var variant = 0
	if grass_materials.size() >= 3:
		variant = 2 if randf() < FLOWER_VARIANT_PROBABILITY else (0 if randf() < 0.6 else 1)
	else:
		variant = randi() % grass_materials.size()

	if variant not in grass_materials:
		printerr("❌ Invalid variant " + str(variant) + ", available: " + str(grass_materials.keys()))
		variant = 0

	# Choose mesh: mostly short grass, keep flowers/berries taller
	var use_short = randf() < SHORT_GRASS_PROBABILITY
	if variant == 2:
		use_short = false

	var key = _get_grass_key(variant, use_short)
	if key not in grass_multimeshes:
		printerr("❌ Grass MultiMesh missing for key " + str(key))
		return

	var multimesh: MultiMesh = grass_multimeshes[key]
	var index = multimesh.visible_instance_count
	if not _ensure_multimesh_capacity(multimesh, index + 1):
		return
	multimesh.visible_instance_count = index + 1

	# Position + random rotation/scale
	var scale = randf_range(INSTANCE_SCALE_MIN, INSTANCE_SCALE_MAX)
	var basis = Basis()
	basis = basis.rotated(Vector3.UP, randf_range(0.0, TAU))
	basis = basis.scaled(Vector3(scale, scale, scale))
	var transform = Transform3D(basis, position)
	multimesh.set_instance_transform(index, transform)

	# Custom data for color + variation
	var color_jitter = Color(
		randf_range(0.85, 1.15),
		randf_range(0.85, 1.15),
		randf_range(0.85, 1.15),
		randf()
	)
	multimesh.set_instance_custom_data(index, color_jitter)

func _process(_delta: float) -> void:
	"""Process grass (wind is handled by shader using TIME)"""
	wind_time += _delta  # Just track time for any future systems

func get_grass_count() -> int:
	var count = 0
	for key in grass_multimeshes.keys():
		var mm: MultiMesh = grass_multimeshes[key]
		count += mm.instance_count
	return count

func get_grass_stats() -> Dictionary:
	return {
		"grass_instances": get_grass_count(),
		"material_variants": grass_materials.size(),
		"wind_time": wind_time,
		"wind_direction": wind_direction,
	}

## Clear all grass
func clear_grass() -> void:
	for node in grass_multimesh_nodes:
		node.queue_free()
	grass_multimesh_nodes.clear()
	grass_multimeshes.clear()
	print("🧹 Grass cleared")

func _ensure_multimesh_capacity(multimesh: MultiMesh, required: int) -> bool:
	if required <= multimesh.instance_count:
		return true

	var new_count = int(ceil(float(required) / float(MULTIMESH_GROW_STEP))) * MULTIMESH_GROW_STEP
	new_count = min(new_count, MULTIMESH_MAX_INSTANCES)

	if new_count <= multimesh.instance_count:
		return required <= multimesh.instance_count

	if new_count < required:
		printerr("❌ Grass MultiMesh capacity exceeded (" + str(required) + "/" + str(MULTIMESH_MAX_INSTANCES) + ")")
		return false

	multimesh.instance_count = new_count
	return true

func _create_grass_multimeshes() -> void:
	# Clean up existing
	for node in grass_multimesh_nodes:
		node.queue_free()
	grass_multimesh_nodes.clear()
	grass_multimeshes.clear()

	for variant in grass_materials.keys():
		_create_grass_multimesh(variant, true)
		_create_grass_multimesh(variant, false)

func _create_grass_multimesh(variant: int, use_short: bool) -> void:
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = 0

	var node = MultiMeshInstance3D.new()
	if node == null:
		printerr("❌ Failed to create MultiMeshInstance3D!")
		return

	mm.mesh = grass_mesh_short if use_short else grass_mesh
	node.multimesh = mm
	node.material_override = grass_materials[variant]

	add_child(node)
	grass_multimesh_nodes.append(node)
	grass_multimeshes[_get_grass_key(variant, use_short)] = mm

func _get_grass_key(variant: int, use_short: bool) -> String:
	return str(variant) + ("_short" if use_short else "_tall")
