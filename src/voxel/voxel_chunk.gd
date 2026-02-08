# High-performance voxel chunk manager
# Handles spatial partitioning, mesh generation, and destruction
# Optimized with frustum culling and LOD streaming

extends Node3D
class_name VoxelChunk

signal chunk_updated
signal voxels_destroyed(count: int)

const VOXEL_SIZE = 0.0254  # 1 inch in meters
const CHUNK_DIMENSION = 16  # 16x16x16 voxels = 16 inches per side
const CHUNK_SIZE = CHUNK_DIMENSION * VOXEL_SIZE  # ~0.4 meters
const PHYSICS_CULLING_DISTANCE = 100.0  # Only create physics bodies this close

# Load script classes
var TerrainGenerator = preload("res://src/voxel/terrain_generator.gd")

var chunk_position: Vector3i  # Grid position of this chunk
var octree: VoxelOctree
var chunk_bounds: AABB
var is_dirty: bool = true
var generated_mesh: Mesh
var should_generate_mesh: bool = false
var is_rendered: bool = false
var lod_level: int = 0
var mesh_voxel_size: float = VOXEL_SIZE
var collision_enabled: bool = true

# Terrain data (height map for fast queries)
var terrain_height_map: Dictionary = {}  # Vector2i(x,z) -> height in meters
var terrain_biome_map: Dictionary = {}   # Vector2i(x,z) -> biome string

# Physics bodies - use arrays and timestamps for better batching
var physics_bodies: Array[RigidBody3D] = []  # Array of debris bodies
var physics_body_times: Array[int] = []  # Timestamps for each body
var mesh_instance: MeshInstance3D
var collision_shape: CollisionShape3D

# Thread pool for parallel processing
const MAX_MESH_THREADS = 1  # One thread per chunk to avoid memory conflicts
var mesh_generation_threads: Array[Thread] = []  # Pool of threads
var pending_meshes: Array[Mesh] = []  # Results from threads
var is_generating_mesh: bool = false
var marching_cubes: GreedyMesher = null  # Greedy mesher for optimal vertex reduction

# Preallocated mesh data (reused between frames)
var reusable_vertices: PackedVector3Array = []
var reusable_indices: PackedInt32Array = []
var reusable_uvs: PackedVector2Array = []
const PREALLOCATED_VERTICES: int = 65536  # Max vertices per chunk (plenty of room for destruction)
const PREALLOCATED_INDICES: int = 131072  # Max indices per chunk (plenty of room)
const PREALLOCATED_UVS: int = 65536  # UV coordinates (one per vertex)

# Physics cleanup optimization
var cleanup_frame_counter: int = 0
const CLEANUP_INTERVAL: int = 10  # Only cleanup every 10 frames

# Cache voxel and vertex counts to avoid expensive recalculation
var cached_voxel_count: int = 0
var cached_vertex_count: int = 0

# Terrain generation (deferred to background thread)
var needs_terrain_generation: bool = true
var terrain_generation_thread: Thread = null
var is_generating_terrain: bool = false

# Flag to indicate chunk is fully initialized
var is_initialized: bool = false

func _ready() -> void:
	# Initialize immediately since chunk_position is now set before _ready() is called
	_initialize_chunk()

## Initialize chunk bounds and octree (called from _ready)
func _initialize_chunk() -> void:
	if is_initialized:
		return  # Already initialized
	
	# Initialize chunk
	chunk_bounds = AABB(
		Vector3(chunk_position) * CHUNK_SIZE,
		Vector3.ONE * CHUNK_SIZE
	)
	
	# Create octree for this chunk (empty, terrain will be generated later)
	# Use depth 4 instead of 6 for faster terrain generation (still enough for destruction)
	octree = VoxelOctree.new(chunk_bounds, 4)  # 16 voxels max depth per axis = 4096 total
	
	# Terrain generation will happen on background thread
	# Initialize these flags now
	needs_terrain_generation = true
	is_generating_terrain = false
	
	# Use greedy mesher for optimal vertex reduction
	marching_cubes = GreedyMesher.new()
	set_meta("mesher", marching_cubes)  # Store reference for debug toggling
	
	# Preallocate mesh data arrays (reused every frame)
	reusable_vertices.resize(PREALLOCATED_VERTICES)
	reusable_indices.resize(PREALLOCATED_INDICES)
	reusable_uvs.resize(PREALLOCATED_UVS)
	
	# Initialize voxel cache - count solid voxels after generation
	cached_voxel_count = _count_solid_voxels()
	
	# Create mesh instance
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "MeshInstance"
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # Don't cast shadows for performance
	add_child(mesh_instance)
	
	# Create collision shape
	collision_shape = CollisionShape3D.new()
	collision_shape.name = "CollisionShape"
	add_child(collision_shape)
	
	position = chunk_bounds.position
	name = "Chunk_%d_%d_%d" % [chunk_position.x, chunk_position.y, chunk_position.z]
	
	# DON'T start mesh generation yet - wait for initialization to complete
	is_dirty = true
	is_generating_mesh = false
	is_initialized = true  # Mark as fully initialized

## Initialize chunk from world (called after script attachment)
## Chunks are now ready to generate meshes immediately after initialization
func mark_ready_for_mesh_generation() -> void:
	is_dirty = true

## Control whether this chunk should generate meshes and be rendered
func set_processing_state(should_process: bool, should_render: bool) -> void:
	should_generate_mesh = should_process
	is_rendered = should_render
	if mesh_instance:
		mesh_instance.visible = should_render
	if collision_shape:
		collision_shape.disabled = not collision_enabled

## Set LOD level (0 = full, 1 = medium, 2 = coarse)
func set_lod_level(new_lod: int) -> void:
	var clamped = clampi(new_lod, 0, 2)
	if clamped == lod_level:
		return
	lod_level = clamped
	mesh_voxel_size = VOXEL_SIZE * pow(2.0, float(lod_level))
	collision_enabled = lod_level == 0
	if collision_shape:
		collision_shape.disabled = not collision_enabled
	# Force mesh regeneration when LOD changes
	is_dirty = true
	if randf() < 0.05:
		print("🧩 %s LOD=%d (voxel=%.4f, collision=%s)" % [name, lod_level, mesh_voxel_size, str(collision_enabled)])

func _notification(what: int) -> void:
	# Clean up threads when chunk is freed
	if what == NOTIFICATION_PREDELETE:
		_cleanup_threads()

## Cleanup all mesh generation threads
func _cleanup_threads() -> void:
	var cleaned_count = 0
	for thread in mesh_generation_threads:
		if thread:
			# Always wait for finish, even if appears not alive
			# Some threads may be in intermediate states
			var result = thread.wait_to_finish()
			cleaned_count += 1
	
	# Decrement global thread counter by actual threads cleaned
	var world = get_parent() as Node3D
	if world and cleaned_count > 0:
		world.current_active_threads = max(0, world.current_active_threads - cleaned_count)
	
	mesh_generation_threads.clear()

func _process(_delta: float) -> void:
	# Check if any threaded mesh generation is complete
	var completed_indices: Array[int] = []
	var world = get_parent() as Node3D
	
	for i in range(mesh_generation_threads.size()):
		var thread = mesh_generation_threads[i]
		if not thread.is_alive():
			if thread.is_started():
				var mesh = thread.wait_to_finish()
				if mesh:
					pending_meshes.append(mesh)
			completed_indices.append(i)
			# Decrement global thread counter
			if world:
				world.current_active_threads = max(0, world.current_active_threads - 1)
	
	# Remove completed threads (in reverse order to preserve indices)
	for i in range(completed_indices.size() - 1, -1, -1):
		mesh_generation_threads.remove_at(completed_indices[i])
	
	# Apply all completed meshes immediately
	while pending_meshes.size() > 0:
		var mesh = pending_meshes.pop_front()
		if mesh:
			_apply_mesh(mesh)
	
	# Mark as not generating once all threads are done
	if mesh_generation_threads.is_empty():
		is_generating_mesh = false
	
	# Check if terrain generation thread is complete
	if terrain_generation_thread and not terrain_generation_thread.is_alive():
		if terrain_generation_thread.is_started():
			var result = terrain_generation_thread.wait_to_finish()
			if result:
				is_generating_terrain = false
				# Mark dirty so mesh generation starts now that terrain exists
				is_dirty = true
				# Decrement world's terrain thread counter
				if world:
					world.current_terrain_threads = max(0, world.current_terrain_threads - 1)
					# IMPORTANT: Mark neighboring chunks as dirty so they regenerate meshes
					# with this chunk's new terrain data for proper seaming
					_invalidate_neighbor_meshes()
			terrain_generation_thread = null
	
	# Start terrain generation if needed and not already generating
	if needs_terrain_generation and not is_generating_terrain and terrain_generation_thread == null:
		# Check world's terrain thread limit before starting
		if world and world.current_terrain_threads < world.max_terrain_threads:
			is_generating_terrain = true
			needs_terrain_generation = false
			terrain_generation_thread = Thread.new()
			terrain_generation_thread.start(_threaded_generate_terrain)
			world.current_terrain_threads += 1
			if randf() < 0.05:  # Print 5% of terrain starts
				print("🌍 %s: Starting terrain gen (active: %d/%d)" % [name, world.current_terrain_threads, world.max_terrain_threads])
		# else: wait for a terrain thread to free up
	
	# Start new mesh generation if dirty and not already generating
	# But only after terrain is generated and this chunk is within processing range
	if is_initialized and is_dirty and should_generate_mesh and not is_generating_mesh and not is_generating_terrain:
		is_dirty = false
		is_generating_mesh = true
		if randf() < 0.1:  # Print for 10% of chunks to reduce spam
			print("🧬 %s: Starting mesh generation (LOD=%d, voxel=%.4f, init=%s)" % [name, lod_level, mesh_voxel_size, is_initialized])
		_start_mesh_generation_threads()
	
	# Periodic physics cleanup (only every N frames)
	_cleanup_old_debris()

## Start multiple threads for mesh generation (up to MAX_MESH_THREADS)
func _start_mesh_generation_threads() -> void:
	# Safety: don't spawn thread if marching_cubes not initialized
	if marching_cubes == null or octree == null:
		push_error("Cannot start mesh generation: marching_cubes=%s, octree=%s" % [marching_cubes, octree])
		is_dirty = true
		is_generating_mesh = false
		return
	
	# Get voxel world reference
	var world = get_parent() as Node3D
	if not world:
		return
	
	# Only spawn thread if we haven't hit the global thread limit
	if world.current_active_threads < world.max_concurrent_threads:
		var thread = Thread.new()
		thread.start(_threaded_generate_mesh)
		mesh_generation_threads.append(thread)
		world.current_active_threads += 1
		# Reduced logging - only print 1% of spawns
		if randf() < 0.01:
			print("🧵 Thread spawned (active: %d/%d)" % [world.current_active_threads, world.max_concurrent_threads])
	else:
		# Queue this chunk for later when threads are available
		is_dirty = true
		is_generating_mesh = false
		# Removed thread limit logging to reduce spam

## Destroy voxels in a sphere (primary destruction method)
func destroy_sphere(center: Vector3, radius: float) -> int:
	var destroyed_count = 0
	var sphere_region = AABB(center - Vector3.ONE * radius, Vector3.ONE * radius * 2)
	
	# Optimize: only destroy voxels in intersection
	if not sphere_region.intersects(chunk_bounds):
		return 0
	
	var search_region = sphere_region.intersection(chunk_bounds)
	
	# Iterate through all voxel coordinates in the search region directly
	var min_pos = search_region.position
	var max_pos = search_region.position + search_region.size
	
	# Floor and ceil to get voxel grid coordinates (in world space)
	var min_voxel = (min_pos / VOXEL_SIZE).floor()
	var max_voxel = (max_pos / VOXEL_SIZE).ceil()
	
	for x in range(int(min_voxel.x), int(max_voxel.x)):
		for y in range(int(min_voxel.y), int(max_voxel.y)):
			for z in range(int(min_voxel.z), int(max_voxel.z)):
				var voxel_pos = Vector3(x, y, z) * VOXEL_SIZE
				
				# Check if voxel is within sphere
				var dist = voxel_pos.distance_to(center)
				if dist <= radius:
					# Try to destroy this voxel
					if octree.set_voxel(voxel_pos, 0):  # 0 = destroy (octree uses world coords)
						destroyed_count += 1
						cached_voxel_count -= 1  # Update cache
	
	if destroyed_count > 0:
		is_dirty = true
		# Force immediate regeneration - don't queue if at thread limit
		# Destruction meshes are critical for visual feedback
		voxels_destroyed.emit(destroyed_count)
	
	return destroyed_count

## Destroy voxels in a box (for efficient AABB destruction)
func destroy_box(box: AABB) -> int:
	if not box.intersects(chunk_bounds):
		return 0
	
	var destroyed_count = 0
	var search_region = box.intersection(chunk_bounds)
	
	# Iterate through all voxel coordinates in the search region directly
	var min_pos = search_region.position
	var max_pos = search_region.position + search_region.size
	
	# Floor and ceil to get voxel grid coordinates
	var min_voxel = (min_pos / VOXEL_SIZE).floor()
	var max_voxel = (max_pos / VOXEL_SIZE).ceil()
	
	for x in range(int(min_voxel.x), int(max_voxel.x)):
		for y in range(int(min_voxel.y), int(max_voxel.y)):
			for z in range(int(min_voxel.z), int(max_voxel.z)):
				var voxel_pos = Vector3(x, y, z) * VOXEL_SIZE
				if box.has_point(voxel_pos):
					if octree.set_voxel(voxel_pos, 0):
						destroyed_count += 1
						cached_voxel_count -= 1  # Update cache
	
	if destroyed_count > 0:
		is_dirty = true
		voxels_destroyed.emit(destroyed_count)
		if destroyed_count > 100:
			print("✓ %s: destroyed %d voxels from box" % [name, destroyed_count])
	
	return destroyed_count

## Destroy voxels along a ray (for projectiles)
func destroy_ray(ray_start: Vector3, ray_dir: Vector3, length: float, radius: float) -> int:
	var destroyed_count = 0
	var ray_end = ray_start + ray_dir.normalized() * length
	
	# Check ray AABB intersection
	var ray_aabb = AABB(ray_start, ray_end - ray_start)
	if not ray_aabb.intersects(chunk_bounds):
		return 0
	
	# Raycast through voxels
	var current_pos = ray_start
	var step = VOXEL_SIZE * 0.5
	var direction = ray_dir.normalized()
	
	while current_pos.distance_to(ray_start) < length:
		var sphere_region = AABB(
			current_pos - Vector3.ONE * radius,
			Vector3.ONE * radius * 2
		)
		
		if sphere_region.intersects(chunk_bounds):
			destroyed_count += destroy_sphere(current_pos, radius)
		
		current_pos += direction * step
	
	return destroyed_count

## Spawn physics debris for destroyed voxel
func _spawn_physics_debris(voxel_pos: Vector3, impact_center: Vector3) -> void:
	# Only spawn physics bodies near camera/player
	var camera = get_viewport().get_camera_3d()
	if camera and voxel_pos.distance_to(camera.global_position) > PHYSICS_CULLING_DISTANCE:
		return
	
	# Create small physics body for this voxel
	var rigid_body = RigidBody3D.new()
	rigid_body.name = "VoxelDebris"
	
	# Create collision shape
	var shape = BoxShape3D.new()
	shape.size = Vector3.ONE * VOXEL_SIZE
	
	var collision = CollisionShape3D.new()
	collision.shape = shape
	rigid_body.add_child(collision)
	
	# Create mesh
	var mesh_instance = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = Vector3.ONE * VOXEL_SIZE
	mesh_instance.mesh = mesh
	rigid_body.add_child(mesh_instance)
	
	# Set physics properties
	rigid_body.mass = 0.1
	rigid_body.gravity_scale = 1.0
	rigid_body.global_position = voxel_pos + Vector3.ONE * VOXEL_SIZE * 0.5
	
	# Apply impulse from impact
	var impulse_dir = (voxel_pos - impact_center).normalized()
	var impulse_magnitude = randf_range(5.0, 15.0)
	rigid_body.apply_central_impulse(impulse_dir * impulse_magnitude)
	
	# Add to scene
	get_parent().add_child(rigid_body)
	
	# Store in arrays for batch processing
	physics_bodies.append(rigid_body)
	physics_body_times.append(Time.get_ticks_msec())

## Remove debris that's too old or too far away (called only every N frames)
func _cleanup_old_debris() -> void:
	cleanup_frame_counter += 1
	if cleanup_frame_counter < CLEANUP_INTERVAL:
		return
	cleanup_frame_counter = 0
	
	var current_time = Time.get_ticks_msec()
	var indices_to_remove: Array[int] = []
	
	# Batch process array (iterate in reverse to remove safely)
	for i in range(physics_bodies.size() - 1, -1, -1):
		var body = physics_bodies[i]
		var time_created = physics_body_times[i]
		
		var should_remove = false
		if body == null or not is_instance_valid(body):
			should_remove = true
		elif current_time - time_created > 10000:  # 10 seconds
			should_remove = true
		else:
			var camera = get_viewport().get_camera_3d()
			if camera:
				var dist = body.global_position.distance_to(camera.global_position)
				if dist > PHYSICS_CULLING_DISTANCE * 2:
					should_remove = true
		
		if should_remove:
			if body and is_instance_valid(body):
				body.queue_free()
			# Remove from arrays
			physics_bodies.remove_at(i)
			physics_body_times.remove_at(i)

## Generate terrain on a background thread
func _threaded_generate_terrain() -> bool:
	# Safety: check octree still exists
	if octree == null or not is_instance_valid(self):
		return false
	
	# Generate Perlin noise based flat terrain
	var terrain_gen = MinecraftTerrainGenerator.new()
	if terrain_gen == null:
		push_error("Failed to create terrain generator for %s" % name)
		return false
	
	var start_time = Time.get_ticks_msec()
	
	# Generate terrain (stores height map internally, fills octree)
	terrain_gen.generate_chunk(octree, chunk_position, chunk_bounds, terrain_height_map, terrain_biome_map)
	
	var gen_time = Time.get_ticks_msec() - start_time
	
	if gen_time > 50:
		print("⚠️ %s terrain generation took %dms" % [name, gen_time])
	
	return true

## Generate mesh on a background thread
## Uses preallocated arrays for zero-allocation performance
func _threaded_generate_mesh() -> Mesh:
	# CRITICAL: Must check these exist before anything else
	if marching_cubes == null:
		push_error("ERROR: marching_cubes is NULL in _threaded_generate_mesh!")
		return null
	
	if octree == null:
		push_error("ERROR: octree is NULL in _threaded_generate_mesh!")
		return null
	
	# Check if chunk still exists and has required objects
	if not is_instance_valid(self) or not is_instance_valid(octree) or not is_instance_valid(marching_cubes):
		return null
	
	# Safely optimize octree
	if is_instance_valid(octree):
		octree.optimize()
	else:
		return null
	
	# Triple-check before mesh generation
	if not is_instance_valid(self) or not is_instance_valid(marching_cubes) or not is_instance_valid(octree):
		return null
	
	# Set up neighbor octrees for boundary checking (seaming)
	var world = get_parent() as Node3D
	if world and world is VoxelWorld:
		var world_voxel = world as VoxelWorld
		
		# Check all 6 neighbors
		var neighbor_offsets = [
			Vector3i(1, 0, 0),   # +X
			Vector3i(-1, 0, 0),  # -X
			Vector3i(0, 1, 0),   # +Y
			Vector3i(0, -1, 0),  # -Y
			Vector3i(0, 0, 1),   # +Z
			Vector3i(0, 0, -1),  # -Z
		]
		
		# Look up neighbor chunks and extract their octrees
		var neighbor_count = 0
		for offset in neighbor_offsets:
			var neighbor_pos = chunk_position + offset
			if world_voxel.active_chunks.has(neighbor_pos):
				var neighbor_chunk = world_voxel.active_chunks[neighbor_pos] as VoxelChunk
				if neighbor_chunk and neighbor_chunk.octree:
					marching_cubes.neighbor_octrees[offset] = neighbor_chunk.octree
					neighbor_count += 1
		
		if randf() < 0.01 and neighbor_count > 0:
			print("🔗 Chunk %s: Found %d neighbors for seaming" % [chunk_position, neighbor_count])
	
	# Call marching cubes with preallocated arrays
	# Pass by reference so it clears and reuses them
	var result = marching_cubes.generate_mesh(octree, chunk_bounds, mesh_voxel_size, reusable_vertices, reusable_indices)
	
	# Clear neighbors after use to avoid memory issues
	marching_cubes.neighbor_octrees.clear()
	
	return result

## Apply the generated mesh to the scene (called from main thread)
func _apply_mesh(mesh: Mesh) -> void:
	if not is_instance_valid(self):
		return
	
	# Safety check: ensure mesh_instance exists
	if mesh_instance == null:
		return
	
	generated_mesh = mesh
	
	if generated_mesh:
		mesh_instance.mesh = generated_mesh
		if randf() < 0.05:  # Print for 5% of meshes
			print("✅ %s: Mesh applied (LOD=%d, surfaces=%d)" % [name, lod_level, generated_mesh.get_surface_count()])
		var surface_count = generated_mesh.get_surface_count()
		if surface_count > 0:
			var arrays = generated_mesh.surface_get_arrays(0)
			if arrays.size() > ArrayMesh.ARRAY_VERTEX:
				var vertices = arrays[ArrayMesh.ARRAY_VERTEX] as PackedVector3Array
				cached_vertex_count = vertices.size()
			else:
				cached_vertex_count = 0
			
			# Use shared material for GPU batching (only if mesh has surfaces)
			# All chunks use same material to enable draw call batching
			var shared_material = _get_shared_material()
			mesh_instance.set_surface_override_material(0, shared_material)
			
			# Use simple box collision for performance (convex shape is expensive)
			if collision_enabled:
				var box_shape = BoxShape3D.new()
				box_shape.size = Vector3.ONE * CHUNK_SIZE
				collision_shape.shape = box_shape
				collision_shape.disabled = false
			else:
				collision_shape.shape = null
				collision_shape.disabled = true
		else:
			cached_vertex_count = 0
	
	chunk_updated.emit()

## Get or create shared material for GPU batching
func _get_shared_material() -> Material:
	# Check if world has batch renderer with shared material
	var world = get_parent() as Node3D
	if world:
		var batch_renderer = world.get_node_or_null("BatchRenderer")
		if batch_renderer:
			# Try to get batch_material property
			if batch_renderer.get("batch_material"):
				if randf() < 0.05:  # Log 5% of the time
					print("📌 Chunk using BatchRenderer material")
				return batch_renderer.get("batch_material")
	
	# Fallback: create textured material using TextureManager
	print("📌 Creating local textured material for chunk")
	var texture_manager = TextureManager.new()
	var material = StandardMaterial3D.new()
	
	# Try to load grass texture
	var grass_texture_path = texture_manager.get_block_texture_path(2)  # 2 = GRASS
	if grass_texture_path != "":
		if FileAccess.file_exists(grass_texture_path):
			print("  ✅ Grass texture exists, loading: %s" % grass_texture_path)
			var texture = load(grass_texture_path) as Texture2D
			if texture:
				material.albedo_texture = texture
				print("  ✅ Texture assigned to material!")
		else:
			print("  ⚠️  Grass texture file not found: %s" % grass_texture_path)
	else:
		print("  ⚠️  Grass texture path is empty")
	
	# Set fallback color
	material.albedo_color = texture_manager.get_block_color(2)  # Grass green
	material.metallic = 0.1
	material.metallic_specular = 0.3
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.cull_mode = BaseMaterial3D.CULL_BACK
	return material

## Regenerate mesh from octree data
func _regenerate_mesh() -> void:
	# Optimize tree before mesh generation
	octree.optimize()
	
	# Generate mesh using cached marching cubes and preallocated arrays
	if marching_cubes:
		# Set up neighbor octrees for boundary checking (seaming)
		var world = get_parent() as Node3D
		if world and world is VoxelWorld:
			var world_voxel = world as VoxelWorld
			
			# Check all 6 neighbors
			var neighbor_offsets = [
				Vector3i(1, 0, 0),   # +X
				Vector3i(-1, 0, 0),  # -X
				Vector3i(0, 1, 0),   # +Y
				Vector3i(0, -1, 0),  # -Y
				Vector3i(0, 0, 1),   # +Z
				Vector3i(0, 0, -1),  # -Z
			]
			
			# Look up neighbor chunks and extract their octrees
			var neighbor_count = 0
			for offset in neighbor_offsets:
				var neighbor_pos = chunk_position + offset
				if world_voxel.active_chunks.has(neighbor_pos):
					var neighbor_chunk = world_voxel.active_chunks[neighbor_pos] as VoxelChunk
					if neighbor_chunk and neighbor_chunk.octree:
						marching_cubes.neighbor_octrees[offset] = neighbor_chunk.octree
						neighbor_count += 1
			
			if randf() < 0.01 and neighbor_count > 0:
				print("🔗 Regenerate Chunk %s: Found %d neighbors for seaming" % [chunk_position, neighbor_count])
		
		generated_mesh = marching_cubes.generate_mesh(octree, chunk_bounds, mesh_voxel_size, reusable_vertices, reusable_indices)
	
	if generated_mesh:
		mesh_instance.mesh = generated_mesh
		
		# Apply textured material
		var material = _get_shared_material()
		if material:
			mesh_instance.set_surface_override_material(0, material)
		
		# Update collision shape (simplified - use convex decomposition in production)
		if collision_enabled:
			var shape = mesh_instance.mesh.create_convex_shape()
			if shape:
				collision_shape.shape = shape
				collision_shape.disabled = false
		else:
			collision_shape.shape = null
			collision_shape.disabled = true
	
	chunk_updated.emit()

## Count solid voxels by sampling the octree (used for terrain generation)
func _count_solid_voxels() -> int:
	var count = 0
	# Sample voxels in a coarse grid to estimate solid count
	var step = max(1, CHUNK_DIMENSION / 4)  # Sample 4x4x4 = 64 points
	for x in range(0, CHUNK_DIMENSION, step):
		for y in range(0, CHUNK_DIMENSION, step):
			for z in range(0, CHUNK_DIMENSION, step):
				var voxel_pos = chunk_bounds.position + Vector3(x, y, z) * VOXEL_SIZE
				if octree.get_voxel(voxel_pos) == 1:
					count += step * step * step  # Estimate by sampling resolution
	return count

## Get chunk statistics
func get_stats() -> Dictionary:
	# Return empty stats if not initialized yet
	if octree == null:
		return {
			"position": chunk_position,
			"solid_voxels": 0,
			"empty_voxels": 0,
			"physics_bodies": 0,
			"is_dirty": false
		}
	
	return {
		"position": chunk_position,
		"solid_voxels": octree.count_voxels(1),
		"empty_voxels": octree.count_voxels(0),
		"physics_bodies": physics_bodies.size(),
		"is_dirty": is_dirty
	}

## Invalidate neighboring chunks' meshes so they regenerate with proper seaming
## Called when this chunk finishes terrain generation
func _invalidate_neighbor_meshes() -> void:
	var world = get_parent() as Node3D
	if not (world and world is VoxelWorld):
		return
	
	var world_voxel = world as VoxelWorld
	
	# Check all 6 neighbors
	var neighbor_offsets = [
		Vector3i(1, 0, 0),
		Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0),
		Vector3i(0, -1, 0),
		Vector3i(0, 0, 1),
		Vector3i(0, 0, -1),
	]
	
	for offset in neighbor_offsets:
		var neighbor_pos = chunk_position + offset
		if world_voxel.active_chunks.has(neighbor_pos):
			var neighbor_chunk = world_voxel.active_chunks[neighbor_pos] as VoxelChunk
			if neighbor_chunk:
				# Mark neighbor as dirty so it regenerates mesh with seaming
				neighbor_chunk.is_dirty = true
				if randf() < 0.1:
					print("🔄 Invalidating neighbor mesh at %s (I just finished at %s)" % [neighbor_pos, chunk_position])

## Get cached voxel count (fast - no calculation)
func get_cached_voxel_count() -> int:
	return cached_voxel_count

## Get cached vertex count (fast - no calculation)
func get_cached_vertex_count() -> int:
	return cached_vertex_count
