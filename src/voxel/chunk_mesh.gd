extends MeshInstance3D
class_name ChunkMesh

const TextureAtlasGenerator = preload("res://src/rendering/texture_atlas_generator.gd")

# Reference to voxel data
var voxel_data: VoxelData

# Texture atlas
var texture_atlas: Texture2D
var textured_material: StandardMaterial3D

# Voxel size in world units
const VOXEL_SIZE: float = 1.0

# Collision settings
const COLLISION_RADIUS: int = 15  # Only load collision within 15 voxels of player
const COLLISION_UPDATE_INTERVAL: float = 0.5  # Update collision every 0.5 seconds
var active_collision_regions: Dictionary = {}  # Track which regions have collision
var last_collision_update: float = 0.0
var cached_mesh: ArrayMesh = null
var mesh_generated: bool = false

# Threading
var mesh_thread: Thread = null
var pending_mesh: ArrayMesh = null

# Face directions and their normals
const FACES = {
	"right": {"normal": Vector3(1, 0, 0), "offset": Vector3i(1, 0, 0)},   # +X
	"left": {"normal": Vector3(-1, 0, 0), "offset": Vector3i(-1, 0, 0)},  # -X
	"top": {"normal": Vector3(0, 1, 0), "offset": Vector3i(0, 1, 0)},     # +Y
	"bottom": {"normal": Vector3(0, -1, 0), "offset": Vector3i(0, -1, 0)},# -Y
	"front": {"normal": Vector3(0, 0, 1), "offset": Vector3i(0, 0, 1)},   # +Z
	"back": {"normal": Vector3(0, 0, -1), "offset": Vector3i(0, 0, -1)},  # -Z
}

func _ready() -> void:
	# Create or reference voxel data
	if voxel_data == null:
		voxel_data = VoxelData.new()
	
	# Generate texture atlas from individual block textures
	print("📦 Generating texture atlas...")
	texture_atlas = TextureAtlasGenerator.generate_atlas()
	
	# Create material with texture atlas
	textured_material = StandardMaterial3D.new()
	textured_material.albedo_color = Color.WHITE  # Ensure default color is white, not black
	textured_material.albedo_texture = texture_atlas
	textured_material.metallic = 0.0
	textured_material.roughness = 0.8
	textured_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	textured_material.cull_mode = BaseMaterial3D.CULL_BACK
	self.material_override = textured_material
	
	# Start mesh generation in background thread
	if not mesh_generated:
		mesh_thread = Thread.new()
		mesh_thread.start(Callable(self, "_generate_mesh_threaded"))
	
	print("✅ ChunkMesh ready - texture atlas loaded, mesh generating in background thread")

## Check if mesh thread is done and apply it
func _process(_delta: float) -> void:
	if mesh_thread and mesh_thread.is_alive() and not mesh_generated:
		# Don't block, just check
		return
	
	if mesh_thread and not mesh_generated:
		# Thread is done, apply the mesh
		pending_mesh = mesh_thread.wait_to_finish()
		cached_mesh = pending_mesh
		self.mesh = cached_mesh
		mesh_generated = true
		print("✅ Mesh applied to scene")
		mesh_thread = null

## Generate mesh in background thread (non-blocking)
func _generate_mesh_threaded() -> ArrayMesh:
	print("🔧 Generating mesh with face culling (threaded)...")
	var start_time = Time.get_ticks_msec()
	
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var face_count = 0
	var vertex_count = 0
	var voxel_count = 0
	
	# Loop through every voxel
	for y in range(VoxelData.HEIGHT):
		for z in range(VoxelData.DEPTH):
			for x in range(VoxelData.WIDTH):
				var voxel_id = voxel_data.get_voxel(x, y, z)
				
				# Skip air voxels
				if voxel_id == VoxelData.VoxelType.AIR:
					continue
				
				voxel_count += 1
				
				# Only render faces that border air
				for face_name in FACES.keys():
					var face_info = FACES[face_name]
					var neighbor_pos = Vector3i(x, y, z) + face_info["offset"]
					var neighbor_id = voxel_data.get_voxel(neighbor_pos.x, neighbor_pos.y, neighbor_pos.z)
					
					# Only render if neighbor is air (exposed face)
					if neighbor_id == VoxelData.VoxelType.AIR:
						vertex_count = _add_face(surface_tool, x, y, z, face_name, voxel_id, vertex_count, y)
						face_count += 1
				
				# Commit surface every 10k voxels to avoid memory spike
				if voxel_count % 10000 == 0:
					print("  ⏳ Processing voxel %d..." % voxel_count)
	
	# Commit the mesh
	var result = surface_tool.commit()
	
	var gen_time = Time.get_ticks_msec() - start_time
	print("✅ Mesh generated in %dms (%d faces, %d solid voxels)" % [gen_time, face_count, voxel_count])
	
	return result

## Generate mesh with face culling (progressive)
func generate_mesh() -> void:
	if mesh_generated:
		return
	
	# Wait for thread to finish and apply the mesh
	if mesh_thread and mesh_thread.is_alive():
		pending_mesh = mesh_thread.wait_to_finish()
		cached_mesh = pending_mesh
		self.mesh = cached_mesh
		mesh_generated = true
		print("✅ Mesh applied to scene")

## Add a collision face (all vertices, no colors/UVs)
func _add_collision_face(surface_tool: SurfaceTool, x: int, y: int, z: int, face_name: String, vertex_count: int) -> int:
	var pos = Vector3(x, y, z) * VOXEL_SIZE
	var size = VOXEL_SIZE
	
	# Define vertices for each face
	var vertices: Array[Vector3] = []
	
	match face_name:
		"right":  # +X face
			vertices = [
				pos + Vector3(size, 0, 0),
				pos + Vector3(size, size, 0),
				pos + Vector3(size, size, size),
				pos + Vector3(size, 0, size),
			]
		
		"left":  # -X face
			vertices = [
				pos + Vector3(0, 0, size),
				pos + Vector3(0, size, size),
				pos + Vector3(0, size, 0),
				pos + Vector3(0, 0, 0),
			]
		
		"top":  # +Y face
			vertices = [
				pos + Vector3(0, size, 0),
				pos + Vector3(size, size, 0),
				pos + Vector3(size, size, size),
				pos + Vector3(0, size, size),
			]
		
		"bottom":  # -Y face
			vertices = [
				pos + Vector3(0, 0, size),
				pos + Vector3(size, 0, size),
				pos + Vector3(size, 0, 0),
				pos + Vector3(0, 0, 0),
			]
		
		"front":  # +Z face
			vertices = [
				pos + Vector3(0, 0, size),
				pos + Vector3(0, size, size),
				pos + Vector3(size, size, size),
				pos + Vector3(size, 0, size),
			]
		
		"back":  # -Z face
			vertices = [
				pos + Vector3(size, 0, 0),
				pos + Vector3(size, size, 0),
				pos + Vector3(0, size, 0),
				pos + Vector3(0, 0, 0),
			]
	
	# Add vertices only (no normals, UVs, or colors needed for collision)
	var face_normal = FACES[face_name]["normal"]
	for i in range(vertices.size()):
		surface_tool.set_normal(face_normal)
		surface_tool.add_vertex(vertices[i])
	
	# Add triangle indices
	var base_idx = vertex_count
	surface_tool.add_index(base_idx)
	surface_tool.add_index(base_idx + 1)
	surface_tool.add_index(base_idx + 2)
	surface_tool.add_index(base_idx)
	surface_tool.add_index(base_idx + 2)
	surface_tool.add_index(base_idx + 3)
	
	return vertex_count + 4

## Add a single face to the mesh with texture atlas UVs
func _add_face(surface_tool: SurfaceTool, x: int, y: int, z: int, face_name: String, voxel_id: int, vertex_count: int, _height: int) -> int:
	var pos = Vector3(x, y, z) * VOXEL_SIZE
	var size = VOXEL_SIZE
	
	# Get UV rect for this voxel type in the atlas (2x2 grid)
	var uv_rect = _get_atlas_uv_rect(voxel_id)
	var u_min = uv_rect.x
	var v_min = uv_rect.y
	var u_max = uv_rect.z
	var v_max = uv_rect.w
	
	# Define vertices for each face (counter-clockwise from outside)
	var vertices: Array[Vector3] = []
	var uv_coords: Array[Vector2] = []
	
	match face_name:
		"right":  # +X face
			vertices = [
				pos + Vector3(size, size, size),
				pos + Vector3(size, size, 0),
				pos + Vector3(size, 0, 0),
				pos + Vector3(size, 0, size),
			]
			uv_coords = [Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)]
		
		"left":  # -X face
			vertices = [
				pos + Vector3(0, 0, 0),
				pos + Vector3(0, size, 0),
				pos + Vector3(0, size, size),
				pos + Vector3(0, 0, size),
			]
			uv_coords = [Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max), Vector2(u_min, v_max)]
		
		"top":  # +Y face
			vertices = [
				pos + Vector3(0, size, 0),
				pos + Vector3(size, size, 0),
				pos + Vector3(size, size, size),
				pos + Vector3(0, size, size),
			]
			uv_coords = [Vector2(u_min, v_max), Vector2(u_max, v_max), Vector2(u_max, v_min), Vector2(u_min, v_min)]
		
		"bottom":  # -Y face
			vertices = [
				pos + Vector3(0, 0, 0),
				pos + Vector3(size, 0, 0),
				pos + Vector3(size, 0, size),
				pos + Vector3(0, 0, size),
			]
			uv_coords = [Vector2(u_min, v_max), Vector2(u_min, v_min), Vector2(u_max, v_min), Vector2(u_max, v_max)]
		
		"front":  # +Z face
			vertices = [
				pos + Vector3(size, 0, size),
				pos + Vector3(0, 0, size),
				pos + Vector3(0, size, size),
				pos + Vector3(size, size, size),
			]
			uv_coords = [Vector2(u_min, v_max), Vector2(u_max, v_max), Vector2(u_max, v_min), Vector2(u_min, v_min)]
		
		"back":  # -Z face
			vertices = [
				pos + Vector3(0, 0, 0),
				pos + Vector3(size, 0, 0),
				pos + Vector3(size, size, 0),
				pos + Vector3(0, size, 0),
			]
			uv_coords = [Vector2(u_min, v_max), Vector2(u_max, v_max), Vector2(u_max, v_min), Vector2(u_min, v_min)]
	
	# Add vertices with normals and UV (no colors - using texture instead)
	var face_normal = FACES[face_name]["normal"]
	for i in range(vertices.size()):
		surface_tool.set_normal(face_normal)
		surface_tool.set_uv(uv_coords[i])
		surface_tool.add_vertex(vertices[i])
	
	# Add triangle indices (two triangles per face)
	var base_idx = vertex_count
	surface_tool.add_index(base_idx)
	surface_tool.add_index(base_idx + 1)
	surface_tool.add_index(base_idx + 2)
	surface_tool.add_index(base_idx)
	surface_tool.add_index(base_idx + 2)
	surface_tool.add_index(base_idx + 3)
	
	return vertex_count + 4

## Get UV rectangle for a voxel type in the texture atlas
## Atlas layout (2x2):
## (0,0): AIR    | (1,0): STONE
## (0,1): GRASS  | (1,1): DIRT
func _get_atlas_uv_rect(voxel_type: int) -> Vector4:
	var tile_size = 0.5  # Each tile is 0.5x0.5 in a 2x2 grid
	
	var grid_x = 0
	var grid_y = 0
	
	match voxel_type:
		VoxelData.VoxelType.AIR:
			grid_x = 0
			grid_y = 0
		VoxelData.VoxelType.STONE:
			grid_x = 1
			grid_y = 0
		VoxelData.VoxelType.GRASS:
			grid_x = 0
			grid_y = 1
		VoxelData.VoxelType.DIRT:
			grid_x = 1
			grid_y = 1
		_:
			# Default to stone for unknown types
			grid_x = 1
			grid_y = 0
	
	var u_min = grid_x * tile_size
	var v_min = grid_y * tile_size
	var u_max = u_min + tile_size
	var v_max = v_min + tile_size
	
	return Vector4(u_min, v_min, u_max, v_max)

## Get color for voxel type (legacy)

## Update collision around player position (dynamic loading)
func update_collision_near_player(player_pos: Vector3) -> void:
	# Only update collision every N seconds to reduce lag
	var current_time = Time.get_ticks_msec() / 1000.0
	if current_time - last_collision_update < COLLISION_UPDATE_INTERVAL:
		return
	last_collision_update = current_time
	
	var player_voxel = (player_pos / VOXEL_SIZE).round()
	var player_x = int(player_voxel.x)
	var player_y = int(player_voxel.y)
	var player_z = int(player_voxel.z)
	
	# Get active regions we should have
	var needed_regions: Dictionary = {}
	for x in range(player_x - COLLISION_RADIUS, player_x + COLLISION_RADIUS):
		for y in range(player_y - COLLISION_RADIUS, player_y + COLLISION_RADIUS):
			for z in range(player_z - COLLISION_RADIUS, player_z + COLLISION_RADIUS):
				# Skip if out of bounds
				if x < 0 or x >= VoxelData.WIDTH or y < 0 or y >= VoxelData.HEIGHT or z < 0 or z >= VoxelData.DEPTH:
					continue
				
				# Group voxels into 10x10x10 chunks for easier management
				var region_key = "%d_%d_%d" % [x/10, y/10, z/10]
				needed_regions[region_key] = true
	
	# Add new regions
	for region_key in needed_regions:
		if not region_key in active_collision_regions:
			_build_collision_region(region_key)
			active_collision_regions[region_key] = true
	
	# Remove regions that are too far away
	var keys_to_remove = []
	for region_key in active_collision_regions:
		if not region_key in needed_regions:
			_remove_collision_region(region_key)
			keys_to_remove.append(region_key)
	
	for key in keys_to_remove:
		active_collision_regions.erase(key)

## Build collision for a specific region
func _build_collision_region(region_key: String) -> void:
	var parts = region_key.split("_")
	var region_x = int(parts[0]) * 10
	var region_y = int(parts[1]) * 10
	var region_z = int(parts[2]) * 10
	
	# Create a static body for this region to hold collision shapes
	var region_body = StaticBody3D.new()
	region_body.name = "Region_%s" % region_key
	
	var shape_count = 0
	
	# Only add collision for voxels in this region
	for y in range(region_y, min(region_y + 10, VoxelData.HEIGHT)):
		for z in range(region_z, min(region_z + 10, VoxelData.DEPTH)):
			for x in range(region_x, min(region_x + 10, VoxelData.WIDTH)):
				var voxel_id = voxel_data.get_voxel(x, y, z)
				if voxel_id == VoxelData.VoxelType.AIR:
					continue
				
				# Create a simple box collider for each solid voxel
				var collision_shape = CollisionShape3D.new()
				var box_shape = BoxShape3D.new()
				box_shape.size = Vector3(VOXEL_SIZE, VOXEL_SIZE, VOXEL_SIZE)
				collision_shape.shape = box_shape
				
				# Position the collider at the voxel center
				collision_shape.position = Vector3(x, y, z) * VOXEL_SIZE + Vector3(VOXEL_SIZE / 2, VOXEL_SIZE / 2, VOXEL_SIZE / 2)
				region_body.add_child(collision_shape)
				shape_count += 1
	
	# Only add region if it has collision shapes
	if shape_count > 0:
		add_child(region_body)

## Remove collision for a specific region
func _remove_collision_region(region_key: String) -> void:
	var child = get_node_or_null("Region_%s" % region_key)
	if child:
		child.queue_free()

## Clear the mesh
func clear_mesh() -> void:
	self.mesh = null

## Regenerate the mesh (for updates)
func regenerate() -> void:
	clear_mesh()
	generate_mesh()
	# Dynamic collision will be updated in _process
## Get reference to voxel data (for external systems like grass spawner)
func get_voxel_data() -> VoxelData:
	if voxel_data == null:
		voxel_data = VoxelData.new()
	return voxel_data
