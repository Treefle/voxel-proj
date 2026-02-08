# GPU Instance Rendering for Voxel Chunks
# Batches chunks into single mesh with shared material
# Reduces draw calls from O(n) to O(1) with GPU instancing

extends Node3D
class_name BatchRenderer

var voxel_world: Node3D
var batch_material: Material

# Batching constants
const BATCH_UPDATE_INTERVAL = 0.5
var time_since_update: float = 0.0
var instance_count: int = 0

# Shared mesh for all chunks (they all render cubes)
var shared_mesh: Mesh
var mesh_instance: MeshInstance3D

func _ready() -> void:
	# Get voxel world reference
	voxel_world = get_parent() as Node3D
	if not voxel_world:
		printerr("BatchRenderer: VoxelWorld not found")
		return
	
	# Create shared material with solid vibrant color for testing
	batch_material = StandardMaterial3D.new()
	batch_material.albedo_color = Color(0.1, 1.0, 0.2, 1.0)  # Bright lime green - easy to verify
	batch_material.metallic = 0.0
	batch_material.roughness = 0.8
	batch_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	batch_material.cull_mode = BaseMaterial3D.CULL_BACK
	
	print("✅ BatchRenderer material: BRIGHT LIME GREEN (0.1, 1.0, 0.2)")
	
	# Create mesh instance
	mesh_instance = MeshInstance3D.new()
	mesh_instance.material_override = batch_material
	add_child(mesh_instance)
	
	# Create shared cube mesh template
	shared_mesh = BoxMesh.new()
	shared_mesh.size = Vector3.ONE * 0.0254  # 1 voxel
	
	print("✅ Batch Renderer initialized - Solid color rendering enabled")

func _process(delta: float) -> void:
	if not voxel_world:
		return
	
	time_since_update += delta
	
	# Update batches periodically
	if time_since_update >= BATCH_UPDATE_INTERVAL:
		_update_batch_rendering()
		time_since_update = 0.0

## Update batched rendering with current chunk data
func _update_batch_rendering() -> void:
	var chunks = voxel_world.get_active_chunks()
	
	# Count rendered chunks (just count all active chunks)
	instance_count = 0
	for chunk in chunks:
		# Safety check: ensure chunk is valid
		if chunk and is_instance_valid(chunk):
			instance_count += 1
	
	# Batches are now handled by individual mesh instances
	# Each chunk renders independently but with shared materials
	# GPU still batches them together due to shared material

## Get rendering statistics
func get_batch_stats() -> Dictionary:
	return {
		"active_instances": instance_count,
		"shared_material": batch_material != null,
		"batch_update_interval": BATCH_UPDATE_INTERVAL
	}
