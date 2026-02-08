# High-performance voxel world manager
# Handles chunk streaming, destruction queries, and rendering optimization
# Implements spatial hashing for O(1) chunk lookups

extends Node3D
class_name VoxelWorld

signal voxels_destroyed(total_count: int)
signal chunk_loaded(chunk: Node3D)
signal chunk_unloaded(chunk: Node3D)

const VOXEL_SIZE = 0.0254  # 1 inch
const CHUNK_SIZE = 16 * VOXEL_SIZE
const CHUNK_LOAD_DISTANCE = 3  # Load chunks within this distance (7x7x7 = 343 chunks)
const CHUNK_UNLOAD_DISTANCE = 5  # Don't unload until much farther away
# Multi-tier render distances (LOD0/LOD1/LOD2)
const CHUNK_RENDER_DISTANCE = 2  # LOD0 (full resolution)
const CHUNK_LOD1_DISTANCE = 4     # LOD1 (medium resolution)
const CHUNK_LOD2_DISTANCE = 6     # LOD2 (coarse resolution)
const MAX_CHUNKS_PER_FRAME = 512  # Load up to 512 chunks per frame for faster initialization

var world_settings: WorldSettings

var active_chunks: Dictionary = {}  # Vector3i -> VoxelChunk (hash map for O(1) lookup)
var active_chunks_array: Array[Node3D] = []  # Cache array for batch operations
var pending_chunks: Array = []
var pending_chunks_idx: int = 0
var pending_chunks_set: Dictionary = {}  # Vector3i -> true (avoid duplicate enqueue)
var camera: Camera3D

# Global thread pool for mesh generation
var max_concurrent_threads: int = 0  # Auto-set to CPU count - 1
var current_active_threads: int = 0
var mesh_work_queue: Array = []  # Queue of chunks waiting for mesh generation

# Terrain generation thread pool (separate from mesh generation)
var max_terrain_threads: int = 4  # Increased from 2 for faster fill
var current_terrain_threads: int = 0
var terrain_work_queue: Array = []  # Queue of chunks waiting for terrain generation

# Performance statistics
var stats: Dictionary = {
	"total_voxels": 0,
	"total_chunks": 0,
	"total_destroyed": 0,
	"fps": 0,
	"total_vertices": 0
}

var initialized: bool = false
var initialization_complete: bool = false  # True after mesh regeneration queued
var initialization_timer: float = 0.0
var debug_frame_counter: int = 0
const DEBUG_PRINT_INTERVAL: int = 30  # Throttle debug output to every 30 frames
var is_destroying: bool = false  # Flag to prevent chunk loading during destruction
var lod_debug_counter: int = 0
const LOD_DEBUG_INTERVAL: int = 60

func _ready() -> void:
	camera = get_viewport().get_camera_3d()
	
	if not camera:
		printerr("❌ No camera found! Camera must be in scene and current.")
		return
	
	# Initialize world settings
	world_settings = WorldSettings.new()
	
	# Auto-configure thread pool based on CPU cores
	max_concurrent_threads = max(4, OS.get_processor_count() - 1)
	
	var sep = ""
	for _i in range(60):
		sep += "="
	
	print("\n" + sep)
	print("🌍 VOXELWORLD INITIALIZING")
	print(sep)
	print("🧵 Thread Pool: %d concurrent threads" % max_concurrent_threads)
	print("🎨 GPU Instancing: ENABLED (draw call batching)")
	print("👁️ Eye Level: %.2f m (%.0f voxels high)" % [world_settings.EYE_HEIGHT, world_settings.get_eye_height_voxels()])
	print("🌐 Rendering: Only below eye level to avoid disorientation")
	print("💨 Target Air: %.0f%%" % [world_settings.air_percentage_target * 100])
	
	# Create batch renderer for GPU instancing
	var batch_renderer = Node3D.new()
	batch_renderer.set_script(load("res://src/rendering/batch_renderer.gd"))
	batch_renderer.name = "BatchRenderer"
	add_child(batch_renderer)
	
	# Create initial chunks around origin
	# Wider surface test: 128x128 voxels = 8x8 chunks (16 voxels per chunk)
	# Only 1 Y level for now (flat, shallow test)
	var surface_chunks: int = 8
	var half_surface: int = surface_chunks / 2  # 4
	for x in range(-half_surface, half_surface):
		for y in range(0, 1):  # Single Y level at 0
			for z in range(-half_surface, half_surface):
				var chunk_pos = Vector3i(x, y, z)
				pending_chunks.append(chunk_pos)
	
	print("📦 Queued %d chunks for loading (surface=%dx%d chunks, 1 level in Y)" % [pending_chunks.size(), surface_chunks, surface_chunks])
	print(sep + "\n")
	print("✅ VoxelWorld._ready() complete, waiting for process loop...")
	print(sep + "\n")

func _process(delta: float) -> void:
	# Diagnostic: is this even being called?
	if debug_frame_counter == 0:
		print("🎮 VoxelWorld._process() starting, pending_chunks: %d" % pending_chunks.size())
	debug_frame_counter += 1
	if debug_frame_counter > 30:
		debug_frame_counter = 0
	
	# Update FPS counter
	stats["fps"] = Engine.get_frames_per_second()
	
	# Load chunks incrementally
	if pending_chunks_idx < pending_chunks.size():
		var chunks_to_load = min(MAX_CHUNKS_PER_FRAME, pending_chunks.size() - pending_chunks_idx)
		var start_time = Time.get_ticks_msec()
		for _i in range(chunks_to_load):
			var chunk_pos: Vector3i = pending_chunks[pending_chunks_idx]
			pending_chunks_idx += 1
			pending_chunks_set.erase(chunk_pos)
			if not active_chunks.has(chunk_pos):
				_load_chunk(chunk_pos)
		var load_time = Time.get_ticks_msec() - start_time
		if load_time > 50:
			print("⏱️ Frame %d: Loaded %d chunks in %dms" % [Engine.get_process_frames(), chunks_to_load, load_time])
	
	# After all chunks loaded, trigger mesh generation
	if not initialized and pending_chunks_idx >= pending_chunks.size():
		initialized = true
		
		print("🚀 WORLD GENERATION COMPLETE!")
		print("   Chunks: %d | Voxels: %d | FPS: %.0f" % [active_chunks.size(), stats["total_voxels"], stats["fps"]])
		
		# Mark only render + neighbor chunks dirty so they generate meshes starting this frame
		_update_chunk_visibility()
		print("   Marked render + neighbor chunks dirty for mesh generation\n")
	
	# Update active chunks - but only AFTER initial load is complete
	if camera and initialized:
		_update_chunk_visibility()
	
	# Collect stats
	_collect_stats()

## Load a chunk and add it to the world
func _load_chunk(chunk_pos: Vector3i) -> void:
	# Create a Node3D and attach the VoxelChunk script
	var chunk = Node3D.new()
	chunk.set_script(load("res://src/voxel/voxel_chunk.gd"))
	chunk.name = "Chunk_%d_%d_%d" % [chunk_pos.x, chunk_pos.y, chunk_pos.z]
	
	# Set chunk position BEFORE adding to scene so _ready() can use it
	chunk.chunk_position = chunk_pos
	
	# Add to scene tree (triggers _ready())
	add_child(chunk)
	
	# Track active chunk immediately
	active_chunks[chunk_pos] = chunk
	_rebuild_active_chunks_array()
	
	# Connect signal immediately (should work even if script is still loading)
	if chunk.has_signal("voxels_destroyed"):
		chunk.voxels_destroyed.connect(_on_voxels_destroyed)
	
	stats["total_chunks"] += 1
	chunk_loaded.emit(chunk)

## Unload a chunk
func _unload_chunk(chunk_pos: Vector3i) -> void:
	if active_chunks.has(chunk_pos):
		var chunk = active_chunks[chunk_pos]
		chunk_unloaded.emit(chunk)
		chunk.queue_free()
		active_chunks.erase(chunk_pos)
		stats["total_chunks"] -= 1
		# Rebuild array from dictionary to ensure consistency
		_rebuild_active_chunks_array()

## Update chunk visibility and streaming based on camera position
func _update_chunk_visibility() -> void:
	var camera_chunk_coords = camera.global_position / CHUNK_SIZE
	var camera_chunk_pos = _world_to_chunk_pos(camera.global_position)
	var chunks_to_keep: Array[Vector3i] = []
	var render_chunks: Dictionary = {}  # Vector3i -> true
	var process_chunks: Dictionary = {}  # Vector3i -> true
	var chunk_lods: Dictionary = {}  # Vector3i -> lod_level

	# Prefetch ahead when camera is near chunk boundaries so new meshes/colliders
	# stream in before the player reaches the visible edge.
	var frac = camera_chunk_coords - Vector3(camera_chunk_pos)

	var load_distance = max(CHUNK_LOAD_DISTANCE, CHUNK_LOD2_DISTANCE)
	var load_min_x = -load_distance
	var load_max_x = load_distance
	var load_min_y = -load_distance
	var load_max_y = load_distance
	var load_min_z = -load_distance
	var load_max_z = load_distance

	if frac.x > 0.75:
		load_max_x += 1
	elif frac.x < 0.25:
		load_min_x -= 1
	if frac.y > 0.75:
		load_max_y += 1
	elif frac.y < 0.25:
		load_min_y -= 1
	if frac.z > 0.75:
		load_max_z += 1
	elif frac.z < 0.25:
		load_min_z -= 1

	# Calculate which chunks should be active
	for x in range(load_min_x, load_max_x + 1):
		for y in range(load_min_y, load_max_y + 1):
			for z in range(load_min_z, load_max_z + 1):
				var target_chunk = camera_chunk_pos + Vector3i(x, y, z)
				chunks_to_keep.append(target_chunk)
				
				if not active_chunks.has(target_chunk) and not pending_chunks_set.has(target_chunk):
					pending_chunks.append(target_chunk)
					pending_chunks_set[target_chunk] = true

	# Calculate rendered chunks (LOD0/LOD1/LOD2 tiers)
	var render_distance = CHUNK_LOD2_DISTANCE
	var render_min_x = -render_distance
	var render_max_x = render_distance
	var render_min_y = -render_distance
	var render_max_y = render_distance
	var render_min_z = -render_distance
	var render_max_z = render_distance

	if frac.x > 0.75:
		render_max_x += 1
	elif frac.x < 0.25:
		render_min_x -= 1
	if frac.y > 0.75:
		render_max_y += 1
	elif frac.y < 0.25:
		render_min_y -= 1
	if frac.z > 0.75:
		render_max_z += 1
	elif frac.z < 0.25:
		render_min_z -= 1

	for x in range(render_min_x, render_max_x + 1):
		for y in range(render_min_y, render_max_y + 1):
			for z in range(render_min_z, render_max_z + 1):
				var dist = max(abs(x), abs(y))
				dist = max(dist, abs(z))
				if dist > CHUNK_LOD2_DISTANCE:
					continue
				var render_chunk = camera_chunk_pos + Vector3i(x, y, z)
				render_chunks[render_chunk] = true
				if dist <= CHUNK_RENDER_DISTANCE:
					chunk_lods[render_chunk] = 0
				elif dist <= CHUNK_LOD1_DISTANCE:
					chunk_lods[render_chunk] = 1
				else:
					chunk_lods[render_chunk] = 2

	# Calculate processing chunks: rendered chunks + adjacent neighbors
	for render_chunk in render_chunks.keys():
		process_chunks[render_chunk] = true
		process_chunks[render_chunk + Vector3i(1, 0, 0)] = true
		process_chunks[render_chunk + Vector3i(-1, 0, 0)] = true
		process_chunks[render_chunk + Vector3i(0, 1, 0)] = true
		process_chunks[render_chunk + Vector3i(0, -1, 0)] = true
		process_chunks[render_chunk + Vector3i(0, 0, 1)] = true
		process_chunks[render_chunk + Vector3i(0, 0, -1)] = true
	
	# Unload chunks that are too far
	var chunks_to_remove = []
	for chunk_pos in active_chunks.keys():
		if chunk_pos not in chunks_to_keep:
			var distance = chunk_pos.distance_to(camera_chunk_pos)
			if distance > CHUNK_UNLOAD_DISTANCE:
				chunks_to_remove.append(chunk_pos)
	
	for chunk_pos in chunks_to_remove:
		_unload_chunk(chunk_pos)

	# Apply per-chunk rendering/processing flags
	lod_debug_counter += 1
	for chunk_pos in active_chunks.keys():
		var chunk = active_chunks[chunk_pos]
		if chunk and is_instance_valid(chunk):
			var should_render = render_chunks.has(chunk_pos)
			var should_process = process_chunks.has(chunk_pos)
			if chunk.has_method("set_processing_state"):
				chunk.set_processing_state(should_process, should_render)
			if chunk.has_method("set_lod_level") and chunk_lods.has(chunk_pos):
				chunk.set_lod_level(chunk_lods[chunk_pos])

	# LOD debug summary (throttled)
	if lod_debug_counter >= LOD_DEBUG_INTERVAL:
		lod_debug_counter = 0
		var lod0 = 0
		var lod1 = 0
		var lod2 = 0
		for level in chunk_lods.values():
			if level == 0:
				lod0 += 1
			elif level == 1:
				lod1 += 1
			else:
				lod2 += 1
		print("🧭 LOD Summary: active=%d render=%d | LOD0=%d LOD1=%d LOD2=%d | pending=%d" % [active_chunks.size(), render_chunks.size(), lod0, lod1, lod2, pending_chunks.size() - pending_chunks_idx])

## Rebuild active chunks array from dictionary (ensures consistency)
func _rebuild_active_chunks_array() -> void:
	active_chunks_array.clear()
	for chunk in active_chunks.values():
		if chunk and is_instance_valid(chunk):
			active_chunks_array.append(chunk)

## Convert world position to chunk grid position
func _world_to_chunk_pos(world_pos: Vector3) -> Vector3i:
	return (world_pos / CHUNK_SIZE).floor()

## Convert chunk grid position to world position
func _chunk_to_world_pos(chunk_pos: Vector3i) -> Vector3:
	return Vector3(chunk_pos) * CHUNK_SIZE

## Destroy voxels in a sphere (primary destruction API)
func destroy_voxels_sphere(center: Vector3, radius: float) -> int:
	var total_destroyed = 0
	var affected_region = AABB(center - Vector3.ONE * radius, Vector3.ONE * radius * 2)
	
	# Query overlapping chunks
	var min_chunk = _world_to_chunk_pos(affected_region.position)
	var max_chunk = _world_to_chunk_pos(affected_region.position + affected_region.size)
	
	for x in range(min_chunk.x, max_chunk.x + 1):
		for y in range(min_chunk.y, max_chunk.y + 1):
			for z in range(min_chunk.z, max_chunk.z + 1):
				var chunk_pos = Vector3i(x, y, z)
				if active_chunks.has(chunk_pos):
					var chunk = active_chunks[chunk_pos]
					# Safety check: ensure chunk has the method
					if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_sphere"):
						var destroyed = chunk.destroy_sphere(center, radius)
						total_destroyed += destroyed
	
	if total_destroyed > 0:
		stats["total_destroyed"] += total_destroyed
		voxels_destroyed.emit(total_destroyed)
	
	return total_destroyed

## Destroy voxels along a ray (for projectiles, bullets, etc.)
func destroy_voxels_ray(ray_start: Vector3, ray_dir: Vector3, ray_length: float, impact_radius: float) -> int:
	var total_destroyed = 0
	var ray_end = ray_start + ray_dir.normalized() * ray_length
	var ray_aabb = AABB(ray_start, ray_end - ray_start)
	
	var min_chunk = _world_to_chunk_pos(ray_aabb.position)
	var max_chunk = _world_to_chunk_pos(ray_aabb.position + ray_aabb.size)
	
	for x in range(min_chunk.x, max_chunk.x + 1):
		for y in range(min_chunk.y, max_chunk.y + 1):
			for z in range(min_chunk.z, max_chunk.z + 1):
				var chunk_pos = Vector3i(x, y, z)
				if active_chunks.has(chunk_pos):
					var chunk = active_chunks[chunk_pos]
					# Safety check: ensure chunk has the method
					if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_ray"):
						var destroyed = chunk.destroy_ray(ray_start, ray_dir, ray_length, impact_radius)
						total_destroyed += destroyed
	
	if total_destroyed > 0:
		stats["total_destroyed"] += total_destroyed
		voxels_destroyed.emit(total_destroyed)
	
	return total_destroyed

## Destroy voxels in a box (AABB destruction)
func destroy_voxels_box(box: AABB) -> int:
	var total_destroyed = 0
	var min_chunk = _world_to_chunk_pos(box.position)
	var max_chunk = _world_to_chunk_pos(box.position + box.size)
	
	for x in range(min_chunk.x, max_chunk.x + 1):
		for y in range(min_chunk.y, max_chunk.y + 1):
			for z in range(min_chunk.z, max_chunk.z + 1):
				var chunk_pos = Vector3i(x, y, z)
				if active_chunks.has(chunk_pos):
					var chunk = active_chunks[chunk_pos]
					# Safety check: ensure chunk has the method
					if chunk and is_instance_valid(chunk) and chunk.has_method("destroy_box"):
						var destroyed = chunk.destroy_box(box)
						total_destroyed += destroyed
	
	if total_destroyed > 0:
		stats["total_destroyed"] += total_destroyed
		voxels_destroyed.emit(total_destroyed)
	
	return total_destroyed

func _on_voxels_destroyed(count: int) -> void:
	pass  # Stats handled in destroy_voxels_* methods

## Create initial destruction pattern to make geometry visible
func _create_initial_destruction() -> void:
	# Create small cavities - much smaller scale to avoid destroying entire chunks
	# VOXEL_SIZE = 0.0254m, so radius should be in voxel units:
	# radius 0.2 = ~8 voxels, radius 0.3 = ~12 voxels, radius 0.5 = ~20 voxels
	var spheres = [
		# Small central cavity - radius ~20 voxels
		{"pos": Vector3(0.2, 0.2, 0.2), "radius": 0.5},
		
		# Additional small cavities
		{"pos": Vector3(0.6, 0.6, 0.2), "radius": 0.3},
		{"pos": Vector3(-0.4, 0.6, 0.2), "radius": 0.3},
		{"pos": Vector3(0.6, -0.4, 0.2), "radius": 0.3},
		{"pos": Vector3(-0.4, -0.4, 0.2), "radius": 0.3},
		
		# Vertical cavities
		{"pos": Vector3(0.2, 0.2, 0.6), "radius": 0.25},
		{"pos": Vector3(0.2, 0.2, -0.4), "radius": 0.25},
		
		# Scattered destruction for variety
		{"pos": Vector3(1.0, 0.2, 0.2), "radius": 0.2},
		{"pos": Vector3(-0.8, 0.2, 0.2), "radius": 0.2},
		{"pos": Vector3(0.2, 1.0, 0.2), "radius": 0.2},
		{"pos": Vector3(0.2, -0.8, 0.2), "radius": 0.2},
	]
	
	var total_destroyed = 0
	for sphere_data in spheres:
		var destroyed = destroy_voxels_sphere(sphere_data["pos"], sphere_data["radius"])
		total_destroyed += destroyed
	
	print("💥 DESTRUCTION: Destroyed %d total voxels" % total_destroyed)

## Collect statistics
func _collect_stats() -> void:
	var total_voxels = 0
	for chunk in active_chunks.values():
		# Safety check: ensure chunk is valid and has the script
		if not chunk or not is_instance_valid(chunk):
			continue
		if not chunk.has_method("get_stats"):
			continue
		var chunk_stats = chunk.get_stats()
		if chunk_stats and "solid_voxels" in chunk_stats:
			total_voxels += chunk_stats["solid_voxels"]
	stats["total_voxels"] = total_voxels

## Get world statistics
func get_stats() -> Dictionary:
	return stats.duplicate()

## Get all active chunks (uses cached array for performance)
func get_active_chunks() -> Array[Node3D]:
	return active_chunks_array
