# Example destruction controller demonstrating the voxel engine
# Shows how to use the VoxelWorld API for real-time destruction

extends Node3D
class_name DestructionController

const VOXEL_SIZE = 0.0254  # 1 inch

var voxel_world: Node3D
var destruction_radius = 1.0  # 1 meter radius spheres
var destruction_power = 0.5
var debug_enabled: bool = false

func _ready() -> void:
	# Get VoxelWorld from scene root
	var root = get_tree().root
	voxel_world = root.find_child("VoxelWorld", true, false) as Node3D
	
	if not voxel_world:
		# Try to get from parent
		voxel_world = get_parent().find_child("VoxelWorld", true, false) as Node3D
	
	# Verify engine is loaded
	if not voxel_world:
		printerr("VoxelWorld not found in scene!")
		return
	
	print("Voxel Engine Ready")
	voxel_world.voxels_destroyed.connect(_on_voxels_destroyed)

func _process(_delta: float) -> void:
	# Input handling
	if Input.is_action_pressed("ui_accept"):  # Spacebar
		_destroy_at_cursor()
	
	if Input.is_action_pressed("ui_select"):  # Left mouse button
		_destroy_large_sphere()
	
	if Input.is_action_pressed("ui_cancel"):  # Right mouse button
		_destroy_ray_cast()
	
	# Toggle debug output
	if Input.is_action_just_pressed("ui_home"):
		debug_enabled = not debug_enabled
		print("🔧 Debug: %s" % ("ON" if debug_enabled else "OFF"))
		_toggle_debug(debug_enabled)

## Destroy voxels at camera look direction
func _destroy_at_cursor() -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera:
		return
	
	var center = camera.global_position + camera.global_transform.basis.z * -10.0
	var destroyed = voxel_world.destroy_voxels_sphere(center, destruction_radius)
	
	if debug_enabled and destroyed > 0:
		print("⛏️  Destroyed %d voxels" % destroyed)

## Destroy large sphere (impact-like)
func _destroy_large_sphere() -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera:
		return
	
	var center = camera.global_position + camera.global_transform.basis.z * -15.0
	var destroyed = voxel_world.destroy_voxels_sphere(center, 2.0)
	
	if debug_enabled and destroyed > 0:
		print("💣 Explosion: destroyed %d voxels" % destroyed)

## Destroy along ray (projectile-like)
func _destroy_ray_cast() -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera:
		return
	
	var ray_start = camera.global_position + camera.global_transform.basis.z * -5.0
	var ray_dir = -camera.global_transform.basis.z
	var destroyed = voxel_world.destroy_voxels_ray(ray_start, ray_dir, 50.0, 0.5)
	
	if debug_enabled and destroyed > 0:
		print("🔫 Projectile: destroyed %d voxels" % destroyed)

## Toggle debug output on all meshers
func _toggle_debug(enabled: bool) -> void:
	# Find all voxel chunks and enable/disable debug on their meshers
	for chunk in voxel_world.get_active_chunks():
		if chunk and is_instance_valid(chunk):
			if chunk.has_meta("mesher"):
				var mesher = chunk.get_meta("mesher")
				mesher.debug_enabled = enabled

## Print engine statistics
func _print_stats() -> void:
	var stats = voxel_world.get_stats()
	print("\n=== VOXEL ENGINE STATS ===")
	print("Active Chunks: ", stats["total_chunks"])
	print("Total Solid Voxels: ", stats["total_voxels"])
	print("Total Destroyed: ", stats["total_destroyed"])
	print("FPS: %.1f" % stats["fps"])
	print("========================\n")

func _on_voxels_destroyed(count: int) -> void:
	# Callback when voxels are destroyed
	pass
