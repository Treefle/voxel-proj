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

# Tree spawning parameters
const TREE_SPAWN_PROBABILITY: float = 0.04  # 4% of valid surfaces get a tree
const MIN_TREE_HEIGHT: int = 1  # Minimum height to spawn a tree (scan from bottom)
const MAX_TREE_HEIGHT: int = 90  # Maximum height to spawn a tree (scan to near top)
const TREE_CROWN_RADIUS: int = 4  # Radius of tree crown in voxels
const TREE_CROWN_HEIGHT: int = 8  # Height of tree crown in voxels

func _ready() -> void:
	print("🌳 [TreeSpawner._ready()] CALLED")
	
	print("  Step 1: Find ChunkMesh in scene...")
	var chunk_mesh = get_tree().root.find_child("ChunkMesh", true, false)
	if chunk_mesh == null:
		printerr("  ❌ ChunkMesh not found!")
		return
	print("  ✅ Found ChunkMesh")
	
	print("  Step 2: Get voxel data...")
	voxel_data = chunk_mesh.get_voxel_data()
	if voxel_data == null:
		printerr("  ❌ Voxel data not found!")
		return
	print("  ✅ Got voxel_data")
	
	print("  Step 3: Generate tree mesh...")
	tree_mesh = TreeMeshGenerator.generate_tree_mesh(2.0)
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
	# Set color randomization parameters
	tree_material.set_shader_parameter("color_variation", 0.4)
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
	call_deferred("spawn_trees_on_surfaces")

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
	
	# Generate tree height with more variation (5-35 voxels)
	var tree_height = randi_range(5, 35)
	
	# Trunk height varies: 30-70% of total height
	var trunk_height = randi_range(int(tree_height * 0.3), int(tree_height * 0.7))
	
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
			
			if radius < 1:
				continue
			
			# Place leaves in circle
			for cz in range(max(0, ground_z - radius), min(VoxelData.DEPTH, ground_z + radius + 1)):
				for cx in range(max(0, ground_x - radius), min(VoxelData.WIDTH, ground_x + radius + 1)):
					var dx = cx - ground_x
					var dz = cz - ground_z
					var dist = sqrt(float(dx*dx + dz*dz))
					
					if dist <= radius + 0.5:
						var existing = voxel_data.get_voxel(cx, cy, cz)
						if existing == VoxelData.VoxelType.AIR:
							voxel_data.set_voxel(cx, cy, cz, VoxelData.VoxelType.TREE_LEAVES)
	
	# Create visual leaf clusters scattered along tree
	if tree_mesh != null and tree_materials.size() > 0:
		for i in range(crown_sections):
			var cluster_height = crown_start_y + int(i * TREE_CROWN_HEIGHT / crown_sections) + 2
			if cluster_height >= VoxelData.HEIGHT - 3:
				continue
			
			var leaf_instance = MeshInstance3D.new()
			leaf_instance.mesh = tree_mesh
			leaf_instance.material_override = tree_materials[0]
			leaf_instance.position = Vector3(ground_x, cluster_height, ground_z)
			leaf_instance.scale = Vector3(0.8 + randf() * 0.4, 1.0 + randf() * 0.2, 0.8 + randf() * 0.4)
			
			add_child(leaf_instance)
			tree_instances.append(leaf_instance)

func get_tree_count() -> int:
	return tree_instances.size()
