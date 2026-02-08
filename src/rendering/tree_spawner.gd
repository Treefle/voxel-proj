# Spawner for trees on terrain
# Places tree voxels (leaves) on suitable terrain
extends Node3D
class_name TreeSpawner

const TreeMeshGen = preload("res://src/rendering/tree_mesh_generator.gd")
const WoodTexGen = preload("res://src/rendering/wood_texture_generator.gd")
const LeafTexGen = preload("res://src/rendering/leaf_texture_generator.gd")

var voxel_data: Object  # VoxelData reference
var tree_instances: Array[Node3D] = []
var tree_materials: Dictionary = {}
var trunk_materials: Dictionary = {}
var tree_mesh: Mesh
var trunk_mesh: Mesh
var voxel_world: Node3D = null
var use_chunk_streaming: bool = false
var chunk_leaf_batches: Dictionary = {}  # Vector3i -> MultiMeshInstance3D
var chunk_trunk_batches: Dictionary = {}  # Vector3i -> MultiMeshInstance3D

# Tree spawning parameters
const TREE_SPAWN_PROBABILITY: float = 0.01  # 4% of valid surfaces get a tree
const MIN_TREE_HEIGHT: int = 40  # Minimum height to spawn a tree (scan from bottom)
const MAX_TREE_HEIGHT: int = 90  # Maximum height to spawn a tree (scan to near top)
const TREE_CROWN_RADIUS: int = 4  # Radius of tree crown in voxels
const TREE_CROWN_HEIGHT: int = 8  # Height of tree crown in voxels
const LOW_LEAF_DENSITY_SCALE: float = 0.33  # ~3x fewer leaves below player height

func _ready() -> void:
	print("🌳 [TreeSpawner._ready()] CALLED")

	# Prefer VoxelWorld streaming if available
	voxel_world = get_tree().root.find_child("VoxelWorld", true, false)
	if voxel_world != null:
		use_chunk_streaming = true
		print("  ✅ Found VoxelWorld - enabling chunk streaming trees")
	
	print("  Step 1: Find ChunkMesh in scene...")
	var chunk_mesh = get_tree().root.find_child("ChunkMesh", true, false)
	if chunk_mesh == null:
		if not use_chunk_streaming:
			printerr("  ❌ ChunkMesh not found!")
			return
		print("  ⚠️  ChunkMesh not found (streaming mode) - continuing")
	else:
		print("  ✅ Found ChunkMesh")
	
	print("  Step 2: Get voxel data...")
	if not use_chunk_streaming:
		voxel_data = chunk_mesh.get_voxel_data()
		if voxel_data == null:
			printerr("  ❌ Voxel data not found!")
			return
		print("  ✅ Got voxel_data")
	
	print("  Step 3: Generate tree mesh...")
	# Single-voxel leaf asset (cross-plane)
	tree_mesh = TreeMeshGenerator.generate_tree_mesh(1.0)
	if tree_mesh == null:
		printerr("  ❌ Tree mesh generation failed!")
		return
	print("  ✅ Tree mesh generated")
	
	print("  Step 4: Generate trunk mesh...")
	trunk_mesh = TreeMeshGen.generate_trunk_mesh(6.0, 0.6)
	if trunk_mesh == null:
		printerr("  ❌ Trunk mesh generation failed!")
		return
	print("  ✅ Trunk mesh generated")
	
	print("  Step 5: Create tree leaf material with shader...")
	var leaf_shader = load("res://assets/shaders/tree_leaves.gdshader")
	if leaf_shader == null:
		printerr("  ❌ Tree shader not found!")
		return
	var tree_material = ShaderMaterial.new()
	tree_material.shader = leaf_shader
	# Generate and assign leaf texture
	var leaf_texture = LeafTexGen.generate_leaf_texture(256)
	if leaf_texture != null:
		tree_material.set_shader_parameter("leaf_texture", leaf_texture)
	# Set color randomization parameters (more variation)
	tree_material.set_shader_parameter("color_variation", 0.7)
	tree_material.set_shader_parameter("base_color", Color(0.35, 0.55, 0.28))
	tree_materials[0] = tree_material
	print("  ✅ Tree leaf shader material created")
	
	print("  Step 6: Create trunk material with shader...")
	var trunk_shader = load("res://assets/shaders/tree_trunk.gdshader")
	if trunk_shader == null:
		printerr("  ❌ Trunk shader not found!")
		return
	var trunk_material = ShaderMaterial.new()
	trunk_material.shader = trunk_shader
	# Generate and assign wood texture
	var wood_texture = WoodTexGen.generate_wood_texture(256)
	if wood_texture != null:
		trunk_material.set_shader_parameter("wood_texture", wood_texture)
	trunk_materials[0] = trunk_material
	print("  ✅ Trunk shader material created")
	
	print("🌳 [TreeSpawner._ready()] COMPLETE")
	
	# Spawn trees on surfaces
	if use_chunk_streaming:
		_connect_chunk_streaming()
		call_deferred("_spawn_existing_chunks")
	else:
		call_deferred("spawn_trees_on_surfaces")

func _connect_chunk_streaming() -> void:
	if voxel_world == null:
		return
	if voxel_world.has_signal("chunk_loaded"):
		voxel_world.chunk_loaded.connect(_on_chunk_loaded)
	if voxel_world.has_signal("chunk_unloaded"):
		voxel_world.chunk_unloaded.connect(_on_chunk_unloaded)

func _spawn_existing_chunks() -> void:
	if voxel_world == null:
		return
	if voxel_world.has_method("get_active_chunks"):
		var chunks = voxel_world.get_active_chunks()
		for chunk in chunks:
			if chunk and is_instance_valid(chunk):
				_on_chunk_loaded(chunk)

func _on_chunk_loaded(chunk: Node3D) -> void:
	if chunk == null or not is_instance_valid(chunk):
		return
	if not chunk.has_method("get"):
		return
	var chunk_pos = chunk.get("chunk_position")
	if chunk_pos == null:
		return
	if chunk_leaf_batches.has(chunk_pos) or chunk_trunk_batches.has(chunk_pos):
		return  # Already spawned
	_spawn_trees_in_chunk(chunk)

func _on_chunk_unloaded(chunk: Node3D) -> void:
	if chunk == null:
		return
	var chunk_pos = chunk.get("chunk_position")
	if chunk_pos == null:
		return
	if chunk_leaf_batches.has(chunk_pos):
		var leaf_batch = chunk_leaf_batches[chunk_pos]
		if leaf_batch and is_instance_valid(leaf_batch):
			leaf_batch.queue_free()
		chunk_leaf_batches.erase(chunk_pos)
	if chunk_trunk_batches.has(chunk_pos):
		var trunk_batch = chunk_trunk_batches[chunk_pos]
		if trunk_batch and is_instance_valid(trunk_batch):
			trunk_batch.queue_free()
		chunk_trunk_batches.erase(chunk_pos)

func _spawn_trees_in_chunk(chunk: Node3D) -> void:
	# Chunk streaming mode: generate trees and batch into per-chunk MultiMeshes
	if chunk == null or not is_instance_valid(chunk):
		return
	if not chunk.has_method("get"):
		return
	var chunk_pos = chunk.get("chunk_position")
	var chunk_bounds = chunk.get("chunk_bounds")
	var octree = chunk.get("octree")
	if chunk_pos == null or chunk_bounds == null or octree == null:
		return

	var leaf_transforms: Array[Transform3D] = []
	var trunk_transforms: Array[Transform3D] = []

	var rng = RandomNumberGenerator.new()
	rng.seed = _chunk_seed(chunk_pos)

	var voxel_scale = VoxelChunk.VOXEL_SIZE
	var origin = chunk_bounds.position

	for x in range(VoxelChunk.CHUNK_DIMENSION):
		for z in range(VoxelChunk.CHUNK_DIMENSION):
			var surface_y = _find_surface_y(octree, origin, x, z, voxel_scale)
			if surface_y < 0:
				continue
			if rng.randf() <= TREE_SPAWN_PROBABILITY:
				var ground_pos = Vector3(x, surface_y, z)
				_spawn_tree_at_streamed(ground_pos, origin, rng, voxel_scale, leaf_transforms, trunk_transforms)

	# Create leaf multimesh for this chunk
	if tree_mesh != null and tree_materials.size() > 0 and leaf_transforms.size() > 0:
		var leaf_multimesh = MultiMesh.new()
		leaf_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		leaf_multimesh.mesh = tree_mesh
		leaf_multimesh.instance_count = leaf_transforms.size()
		for i in range(leaf_transforms.size()):
			leaf_multimesh.set_instance_transform(i, leaf_transforms[i])
		var leaf_batch = MultiMeshInstance3D.new()
		leaf_batch.multimesh = leaf_multimesh
		leaf_batch.material_override = tree_materials[0]
		leaf_batch.name = "TreeLeaves_%s" % [str(chunk_pos)]
		add_child(leaf_batch)
		chunk_leaf_batches[chunk_pos] = leaf_batch

	# Create trunk multimesh for this chunk
	if trunk_mesh != null and trunk_materials.size() > 0 and trunk_transforms.size() > 0:
		var trunk_multimesh = MultiMesh.new()
		trunk_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		trunk_multimesh.mesh = trunk_mesh
		trunk_multimesh.instance_count = trunk_transforms.size()
		for i in range(trunk_transforms.size()):
			trunk_multimesh.set_instance_transform(i, trunk_transforms[i])
		var trunk_batch = MultiMeshInstance3D.new()
		trunk_batch.multimesh = trunk_multimesh
		trunk_batch.material_override = trunk_materials[0]
		trunk_batch.name = "TreeTrunks_%s" % [str(chunk_pos)]
		add_child(trunk_batch)
		chunk_trunk_batches[chunk_pos] = trunk_batch

func _find_surface_y(octree: Object, origin: Vector3, local_x: int, local_z: int, voxel_scale: float) -> int:
	# Scan from top of chunk downwards
	for y in range(VoxelChunk.CHUNK_DIMENSION - 1, -1, -1):
		var pos = origin + Vector3(local_x, y, local_z) * voxel_scale
		if octree.get_voxel(pos) == 1:
			# Check above within same chunk
			if y + 1 < VoxelChunk.CHUNK_DIMENSION:
				var above = origin + Vector3(local_x, y + 1, local_z) * voxel_scale
				if octree.get_voxel(above) != 0:
					continue
			return y
	return -1

func _leaf_density_scale_for_voxel_y(voxel_y: float) -> float:
	var eye_height_voxels = WorldSettings.get_eye_height_voxels()
	if voxel_y < eye_height_voxels:
		return LOW_LEAF_DENSITY_SCALE
	return 1.0

func _spawn_tree_at_streamed(ground_local: Vector3, origin: Vector3, rng: RandomNumberGenerator, voxel_scale: float, leaf_out: Array[Transform3D], trunk_out: Array[Transform3D]) -> void:
	# Generate tree height with variation (voxels)
	var tree_height = rng.randi_range(4, 60)
	var trunk_height = rng.randi_range(int(tree_height * 0.25), int(tree_height * 0.8))
	var crown_start_y = int(ground_local.y) + trunk_height

	# Trunk transform
	var trunk_pos = origin + Vector3(ground_local.x, ground_local.y + trunk_height * 0.5, ground_local.z) * voxel_scale
	var trunk_scale = Vector3(voxel_scale, voxel_scale * (float(trunk_height) / 6.0), voxel_scale)
	var trunk_basis = Basis().scaled(trunk_scale)
	trunk_out.append(Transform3D(trunk_basis, trunk_pos))

	# Leaves
	var crown_sections = max(1, int(tree_height / 5.0))
	var section_height = TREE_CROWN_HEIGHT / crown_sections

	for section in range(crown_sections):
		var section_start_y = crown_start_y + int(section * section_height)
		if section_start_y >= VoxelChunk.CHUNK_DIMENSION:
			break
		for cy in range(section_start_y, min(section_start_y + int(section_height) + 1, VoxelChunk.CHUNK_DIMENSION)):
			var section_pos = float(section) / crown_sections
			var radius_factor = sin(section_pos * 3.14159) * 0.8 + 0.4
			var height_in_section = cy - section_start_y
			var radius = int(TREE_CROWN_RADIUS * radius_factor * (1.0 - float(height_in_section) / section_height))
			# Increase leaf density toward the top of the crown
			var top_factor = clamp(float(cy - crown_start_y) / float(max(1, TREE_CROWN_HEIGHT)), 0.0, 1.0)
			var density_chance = lerp(0.35, 0.95, top_factor)
			var world_voxel_y = (origin.y / voxel_scale) + float(cy)
			density_chance *= _leaf_density_scale_for_voxel_y(world_voxel_y)
			if radius < 1:
				continue
			for cz in range(max(0, int(ground_local.z) - radius), min(VoxelChunk.CHUNK_DIMENSION, int(ground_local.z) + radius + 1)):
				for cx in range(max(0, int(ground_local.x) - radius), min(VoxelChunk.CHUNK_DIMENSION, int(ground_local.x) + radius + 1)):
					var dx = cx - int(ground_local.x)
					var dz = cz - int(ground_local.z)
					var dist = sqrt(float(dx * dx + dz * dz))
					if dist <= radius + 0.5:
						if rng.randf() > density_chance:
							continue
						var leaf_pos = origin + Vector3(cx, cy, cz) * voxel_scale
						var angle = rng.randf() * TAU
						var leaf_scale = Vector3.ONE * voxel_scale * 5.0
						var leaf_basis = Basis(Vector3.UP, angle).scaled(leaf_scale)
						leaf_out.append(Transform3D(leaf_basis, leaf_pos))

func _chunk_seed(chunk_pos: Vector3i) -> int:
	var seed = int(chunk_pos.x * 73856093) ^ int(chunk_pos.y * 19349663) ^ int(chunk_pos.z * 83492791)
	return abs(seed)

func spawn_trees_on_surfaces() -> void:
	"""Spawn trees on suitable terrain"""
	print("🌳 spawn_trees_on_surfaces() called")
	
	if not voxel_data:
		printerr("❌ Voxel data not initialized!")
		return
	
	print("Scanning for suitable tree spawn locations...")
	print("  Y range: " + str(MIN_TREE_HEIGHT) + " to " + str(MAX_TREE_HEIGHT))
	print("  Voxel grid: " + str(VoxelData.WIDTH) + "x" + str(VoxelData.DEPTH) + "x" + str(VoxelData.HEIGHT))
	
	# Test voxel access
	var test_voxel = voxel_data.get_voxel(50, 50, 50)
	print("  Test voxel at (50, 50, 50): " + str(test_voxel))
	
	var tree_count = 0
	var spawn_locations = 0
	var dirt_found = 0
	var air_above_dirt = 0
	var samples: Array[String] = []
	var by_type: Dictionary = {}
	
	# Iterate through all voxels to find suitable tree spawn locations
	# Find surfaces the same way grass does: any block with air-ish space above
	for y in range(MIN_TREE_HEIGHT, MAX_TREE_HEIGHT):
		for z in range(VoxelData.DEPTH):
			for x in range(VoxelData.WIDTH):
				var current_voxel = voxel_data.get_voxel(x, y, z)
				
				# Count voxel types
				if current_voxel not in by_type:
					by_type[current_voxel] = 0
				by_type[current_voxel] += 1
				
				# Look for DIRT (solid surface under terrain)
				if current_voxel == VoxelData.VoxelType.DIRT:
					# Check what's above it
					if y + 1 < VoxelData.HEIGHT:
						var above_voxel = voxel_data.get_voxel(x, y + 1, z)
						
						# Spawn tree if there's air or anything non-dirt above (like grass spawner does)
						if above_voxel != VoxelData.VoxelType.DIRT:
							air_above_dirt += 1
							spawn_locations += 1
							if samples.size() < 5:
								samples.append("(%d,%d,%d)=%d, above=%d" % [x, y, z, current_voxel, above_voxel])
							
							# Spawn tree with probability
							if randf() <= TREE_SPAWN_PROBABILITY:
								_spawn_tree_at(x, y, z)
								tree_count += 1
	
	print("✅ Tree spawning complete!")
	print("  Voxel type breakdown:")
	for vtype in by_type.keys():
		var type_name = ["AIR", "STONE", "GRASS", "DIRT", "TREE_LEAVES"][vtype] if vtype < 5 else str(vtype)
		print("    [" + str(vtype) + "] " + type_name + ": " + str(by_type[vtype]))
	print("  Dirt/stone blocks found: " + str(dirt_found))
	print("  Dirt with air above: " + str(air_above_dirt))
	print("  Suitable locations: " + str(spawn_locations))
	print("  Trees spawned: " + str(tree_count))
	if samples.size() > 0:
		print("  Sample positions: " + str(samples))

## Spawn a single tree at ground position
func _spawn_tree_at(ground_x: int, ground_y: int, ground_z: int) -> void:
	"""Spawn a tree structure at the given ground position"""
	
	# Generate tree height with more variation (4-60 voxels)
	var tree_height = randi_range(4, 60)
	
	# Trunk height varies: 25-80% of total height
	var trunk_height = randi_range(int(tree_height * 0.25), int(tree_height * 0.8))
	
	# Crown start position
	var crown_start_y = ground_y + trunk_height
	
	# Create visual trunk first
	if trunk_mesh != null and trunk_materials.size() > 0:
		var trunk_instance = MeshInstance3D.new()
		trunk_instance.mesh = trunk_mesh
		trunk_instance.material_override = trunk_materials[0]
		trunk_instance.position = Vector3(ground_x, ground_y + trunk_height * 0.5, ground_z)
		trunk_instance.scale = Vector3(1.0, trunk_height / 6.0, 1.0)  # Scale height based on tree
		
		add_child(trunk_instance)
		tree_instances.append(trunk_instance)
	
	# Distribute leaves along the tree (not just at top)
	# Create multiple crown sections for bushier trees
	var crown_sections = max(1, int(tree_height / 5.0))  # One section per ~5 voxels of height
	var section_height = TREE_CROWN_HEIGHT / crown_sections
	var leaf_transforms: Array[Transform3D] = []
	
	for section in range(crown_sections):
		var section_start_y = crown_start_y + int(section * section_height)
		if section_start_y >= VoxelData.HEIGHT:
			break
		
		# Create leaves for this section
		for cy in range(section_start_y, min(section_start_y + int(section_height) + 1, VoxelData.HEIGHT)):
			# Calculate radius - wider in middle sections, narrower at top
			var section_pos = float(section) / crown_sections
			var radius_factor = sin(section_pos * 3.14159) * 0.8 + 0.4  # 0.4 to 1.2
			var height_in_section = cy - section_start_y
			var radius = int(TREE_CROWN_RADIUS * radius_factor * (1.0 - float(height_in_section) / section_height))
			# Increase leaf density toward the top of the crown
			var top_factor = clamp(float(cy - crown_start_y) / float(max(1, TREE_CROWN_HEIGHT)), 0.0, 1.0)
			var density_chance = lerp(0.35, 0.95, top_factor)
			density_chance *= _leaf_density_scale_for_voxel_y(float(cy))
			
			if radius < 1:
				continue
			
			# Place leaves in circle
			for cz in range(max(0, ground_z - radius), min(VoxelData.DEPTH, ground_z + radius + 1)):
				for cx in range(max(0, ground_x - radius), min(VoxelData.WIDTH, ground_x + radius + 1)):
					var dx = cx - ground_x
					var dz = cz - ground_z
					var dist = sqrt(float(dx*dx + dz*dz))
					
					if dist <= radius + 0.5:
						if randf() > density_chance:
							continue
						var existing = voxel_data.get_voxel(cx, cy, cz)
						if existing == VoxelData.VoxelType.AIR:
							# Collect leaf transforms for MultiMesh batching
							if tree_mesh != null and tree_materials.size() > 0:
								var angle = randf() * TAU
								var basis = Basis(Vector3.UP, angle).scaled(Vector3.ONE * 5.0)
								leaf_transforms.append(Transform3D(basis, Vector3(cx, cy, cz)))

		# Create a single MultiMesh instance for all leaves in this tree
		if tree_mesh != null and tree_materials.size() > 0 and leaf_transforms.size() > 0:
			var multimesh = MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = tree_mesh
			multimesh.instance_count = leaf_transforms.size()

			for i in range(leaf_transforms.size()):
				multimesh.set_instance_transform(i, leaf_transforms[i])

			var leaf_batch = MultiMeshInstance3D.new()
			leaf_batch.multimesh = multimesh
			leaf_batch.material_override = tree_materials[0]
			add_child(leaf_batch)
			tree_instances.append(leaf_batch)

func get_tree_count() -> int:
	return tree_instances.size()
