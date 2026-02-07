extends Node3D
class_name WorldViewController

# References
var chunk_mesh: ChunkMesh
var voxel_data: VoxelData

# View distance settings
var view_distance: int = 50  # Initial render distance in voxels
var min_view_distance: int = 10
var max_view_distance: int = 100
var last_view_distance: int = 50  # Track previous distance

# FPS counter
var fps_counter: int = 0
var frame_count: int = 0
var last_fps: int = 0

# UI label for FPS
var fps_label: Label

# Terrain generation
var max_height: int = 100  # Maximum terrain height

func _ready() -> void:
	# Get references
	chunk_mesh = get_parent().get_node_or_null("ChunkMesh")
	
	# Wait a frame to ensure chunk_mesh is initialized
	await get_tree().process_frame
	
	# Get voxel data from chunk_mesh
	if chunk_mesh:
		voxel_data = chunk_mesh.voxel_data
		print("✅ Got reference to voxel_data: %s" % (voxel_data != null))
	else:
		print("❌ ChunkMesh not found!")
	
	# Create FPS label
	_setup_fps_label()
	
	print("✅ WorldViewController ready")
	print("   Press + to increase view distance")
	print("   Press - to decrease view distance")
	print("   Current view distance: %d voxels" % view_distance)

## Create and setup FPS display label
func _setup_fps_label() -> void:
	fps_label = Label.new()
	fps_label.text = "FPS: 0"
	fps_label.add_theme_font_size_override("font_size", 32)
	
	# Position in top-left corner
	var canvas_layer = CanvasLayer.new()
	canvas_layer.layer = 128  # Higher layer to appear on top
	add_child(canvas_layer)
	canvas_layer.add_child(fps_label)
	
	fps_label.anchor_left = 0.0
	fps_label.anchor_top = 0.0
	fps_label.offset_left = 10.0
	fps_label.offset_top = 10.0

## Update FPS counter
func _process(delta: float) -> void:
	frame_count += 1
	fps_counter += 1
	
	# Update FPS every second
	if fps_counter >= 60:
		last_fps = int(1.0 / delta)
		fps_label.text = "FPS: %d\nView Distance: %d" % [last_fps, view_distance]
		fps_counter = 0
	
	# Handle input for view distance
	if Input.is_action_just_pressed("ui_plus"):
		_increase_view_distance()
	elif Input.is_action_just_pressed("ui_minus"):
		_decrease_view_distance()

## Increase view distance
func _increase_view_distance() -> void:
	view_distance = min(view_distance + 10, max_view_distance)
	_apply_view_distance()
	print("📍 View distance increased to: %d voxels" % view_distance)

## Decrease view distance
func _decrease_view_distance() -> void:
	view_distance = max(view_distance - 10, min_view_distance)
	_apply_view_distance()
	print("📍 View distance decreased to: %d voxels" % view_distance)

## Apply view distance changes (add new voxels incrementally)
func _apply_view_distance() -> void:
	if not chunk_mesh or not voxel_data:
		print("❌ Cannot apply view distance: chunk_mesh=%s, voxel_data=%s" % [chunk_mesh != null, voxel_data != null])
		return
	
	var distance_change = view_distance - last_view_distance
	
	if distance_change == 0:
		return  # No change
	
	if distance_change > 0:
		print("📈 Expanding terrain by %d voxels..." % distance_change)
		_expand_voxel_data(last_view_distance, view_distance)
	else:
		print("📉 Shrinking terrain by %d voxels..." % (-distance_change))
		_shrink_voxel_data(view_distance, last_view_distance)
	
	last_view_distance = view_distance
	
	# Regenerate mesh on background thread
	print("🧵 Regenerating mesh...")
	_regenerate_mesh_threaded()

## Expand voxel data with new terrain
func _expand_voxel_data(old_distance: int, new_distance: int) -> void:
	var start_time = Time.get_ticks_msec()
	
	var noise = voxel_data.noise
	if not noise:
		noise = FastNoiseLite.new()
		noise.seed = 12345
		noise.frequency = 0.05
		voxel_data.noise = noise
	
	# Generate terrain only for newly exposed areas
	for x in range(VoxelData.WIDTH):
		for z in range(VoxelData.DEPTH):
			# Calculate distance from center
			var dist_x = x - (VoxelData.WIDTH / 2)
			var dist_z = z - (VoxelData.DEPTH / 2)
			var dist = sqrt(dist_x * dist_x + dist_z * dist_z)
			
			# Only fill voxels that are between old and new distance
			if dist > old_distance and dist <= new_distance:
				# Generate height using noise
				var noise_val = noise.get_noise_2d(x * 0.5, z * 0.5)
				noise_val = (noise_val + 1.0) / 2.0  # Normalize to [0, 1]
				
				# Scale to height range based on view distance
				var height_scale = int(20.0 + (new_distance / 100.0) * 30.0)
				var surface_height = int(noise_val * height_scale) + 10
				surface_height = clamp(surface_height, 1, VoxelData.HEIGHT - 1)
				
				# Fill voxels from ground up to surface height
				for y in range(VoxelData.HEIGHT):
					if y < surface_height:
						# Grass at top layer
						if y == surface_height - 1:
							voxel_data.set_voxel(x, y, z, VoxelData.VoxelType.GRASS)
						# Dirt on next 3 layers
						elif y >= surface_height - 4:
							voxel_data.set_voxel(x, y, z, VoxelData.VoxelType.DIRT)
						# Stone below that
						else:
							voxel_data.set_voxel(x, y, z, VoxelData.VoxelType.STONE)
					else:
						voxel_data.set_voxel(x, y, z, VoxelData.VoxelType.AIR)
	
	var gen_time = Time.get_ticks_msec() - start_time
	print("✅ Expanded terrain in %dms" % gen_time)

## Shrink voxel data (clear terrain beyond new distance)
func _shrink_voxel_data(new_distance: int, old_distance: int) -> void:
	var start_time = Time.get_ticks_msec()
	
	# Clear voxels that are beyond the new distance
	for x in range(VoxelData.WIDTH):
		for z in range(VoxelData.DEPTH):
			# Calculate distance from center
			var dist_x = x - (VoxelData.WIDTH / 2)
			var dist_z = z - (VoxelData.DEPTH / 2)
			var dist = sqrt(dist_x * dist_x + dist_z * dist_z)
			
			# Clear voxels that are beyond the new distance
			if dist > new_distance:
				for y in range(VoxelData.HEIGHT):
					voxel_data.set_voxel(x, y, z, VoxelData.VoxelType.AIR)
	
	var gen_time = Time.get_ticks_msec() - start_time
	print("✅ Shrunk terrain in %dms" % gen_time)

## Regenerate mesh on background thread
func _regenerate_mesh_threaded() -> void:
	# Reset mesh to force regeneration
	chunk_mesh.mesh_generated = false
	chunk_mesh.cached_mesh = null
	chunk_mesh.mesh = null
	
	# Start new mesh generation thread
	if chunk_mesh.mesh_thread and chunk_mesh.mesh_thread.is_alive():
		chunk_mesh.mesh_thread.wait_to_finish()
	
	chunk_mesh.mesh_thread = Thread.new()
	chunk_mesh.mesh_thread.start(Callable(chunk_mesh, "_generate_mesh_threaded"))
	print("✅ Mesh regeneration thread started")
