extends Object
class_name VoxelData

# Grid dimensions
const WIDTH: int = 100
const DEPTH: int = 100
const HEIGHT: int = 100

# Voxel types with texture mapping
enum VoxelType {
	AIR = 0,
	STONE = 1,
	GRASS = 2,
	DIRT = 3,
	TREE_LEAVES = 4,
}

# Block type to texture file mapping
var texture_manager: TextureManager

# Flat array storage (more memory efficient than 3D array)
var voxel_data: PackedByteArray = PackedByteArray()

# Noise for terrain generation
var noise: FastNoiseLite

# Cache file path
const CACHE_FILE: String = "user://voxel_world_cache.bin"

func _init() -> void:
	# Initialize texture manager
	texture_manager = TextureManager.new()
	
	# Try to load from cache first
	if ResourceLoader.exists(CACHE_FILE):
		print("📦 Loading world from cache...")
		var start = Time.get_ticks_msec()
		load_from_cache()
		var load_time = Time.get_ticks_msec() - start
		print("✅ World loaded from cache in %dms" % load_time)
	else:
		# Initialize the flat array with AIR
		voxel_data.resize(WIDTH * DEPTH * HEIGHT)
		voxel_data.fill(VoxelType.AIR)
		
		# Setup noise
		noise = FastNoiseLite.new()
		noise.seed = 12345
		noise.frequency = 0.05
		
		# Generate initial terrain
		generate_terrain()
		
		# Save to cache for next time
		save_to_cache()

## Convert 3D coordinates to 1D index
## Formula: x + (width * z) + (width * depth * y)
func get_index(x: int, y: int, z: int) -> int:
	if not _is_in_bounds(x, y, z):
		return -1
	return x + (WIDTH * z) + (WIDTH * DEPTH * y)

## Check if coordinates are within bounds
func _is_in_bounds(x: int, y: int, z: int) -> bool:
	return x >= 0 and x < WIDTH and y >= 0 and y < HEIGHT and z >= 0 and z < DEPTH

## Set a voxel at position (x, y, z)
func set_voxel(x: int, y: int, z: int, voxel_id: int) -> bool:
	var index = get_index(x, y, z)
	if index == -1:
		return false
	
	voxel_data[index] = voxel_id
	return true

## Get a voxel at position (x, y, z)
func get_voxel(x: int, y: int, z: int) -> int:
	var index = get_index(x, y, z)
	if index == -1:
		return VoxelType.AIR  # Out of bounds = air
	
	return voxel_data[index]

## Get the texture color for a voxel at position (x, y, z)
func get_voxel_color(x: int, y: int, z: int) -> Color:
	var voxel_type = get_voxel(x, y, z)
	if texture_manager:
		return texture_manager.get_block_color(voxel_type)
	return Color.WHITE

## Get the UV rectangle for a voxel type (for texture atlas)
func get_voxel_uv_rect(x: int, y: int, z: int) -> Vector4:
	var voxel_type = get_voxel(x, y, z)
	if texture_manager:
		return texture_manager.get_block_uv_rect(voxel_type)
	return Vector4(0.0, 0.0, 1.0, 1.0)  # Full quad

## Generate terrain using 2D Perlin noise heightmap with smoothing
func generate_terrain() -> void:
	print("🌍 Generating terrain for %dx%dx%d voxel grid..." % [WIDTH, DEPTH, HEIGHT])
	var start_time = Time.get_ticks_msec()
	
	# First pass: Generate raw heightmap with lower frequency (smoother)
	var heightmap: Array[int] = []
	heightmap.resize(WIDTH * DEPTH)
	
	for x in range(WIDTH):
		for z in range(DEPTH):
			# Use lower frequency for smoother terrain
			var noise_val = noise.get_noise_2d(x * 0.5, z * 0.5)
			noise_val = (noise_val + 1.0) / 2.0  # Normalize to [0, 1]
			
			# Scale to a reasonable height range (30-50 for 100x100x100)
			var surface_height = int(noise_val * 20) + 30
			heightmap[x + z * WIDTH] = surface_height
	
	# Second pass: Smooth the heightmap to limit height differences
	for x in range(WIDTH):
		for z in range(DEPTH):
			var idx = x + z * WIDTH
			var current_height = heightmap[idx]
			var sum_neighbors = current_height
			var neighbor_count = 1
			
			# Check all neighbors and clamp to within 1-2 voxels
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					if dx == 0 and dz == 0:
						continue
					var nx = x + dx
					var nz = z + dz
					if nx >= 0 and nx < WIDTH and nz >= 0 and nz < DEPTH:
						var neighbor_height = heightmap[nx + nz * WIDTH]
						# Clamp to within 2 voxels of current
						var clamped = clamp(neighbor_height, current_height - 2, current_height + 2)
						heightmap[nx + nz * WIDTH] = clamped
	
	# Third pass: Fill voxels based on smoothed heightmap
	for x in range(WIDTH):
		for z in range(DEPTH):
			var surface_height = heightmap[x + z * WIDTH]
			
			# Fill all voxels below surface with stone/dirt/grass layers
			for y in range(HEIGHT):
				if y < surface_height:
					# Grass on top layer
					if y == surface_height - 1:
						set_voxel(x, y, z, VoxelType.GRASS)
					# Dirt on next 3 layers
					elif y >= surface_height - 4:
						set_voxel(x, y, z, VoxelType.DIRT)
					# Stone below that
					else:
						set_voxel(x, y, z, VoxelType.STONE)
	
	var gen_time = Time.get_ticks_msec() - start_time
	print("✅ Terrain generation complete in %dms - %s" % [gen_time, get_info()])

## Get the height at a specific (x, z) position
func get_surface_height(x: int, z: int) -> int:
	if x < 0 or x >= WIDTH or z < 0 or z >= DEPTH:
		return 0
	
	# Scan from top down to find first solid block
	for y in range(HEIGHT - 1, -1, -1):
		if get_voxel(x, y, z) != VoxelType.AIR:
			return y + 1
	
	return 0

## Clear all voxels (reset to air)
func clear() -> void:
	voxel_data.fill(VoxelType.AIR)

## Get debug info
func get_info() -> String:
	var solid_count = 0
	for voxel in voxel_data:
		if voxel != VoxelType.AIR:
			solid_count += 1
	
	return "VoxelData: %d/%d blocks solid (%.1f%%)" % [solid_count, voxel_data.size(), (solid_count as float / voxel_data.size()) * 100]

## Save world to cache file
func save_to_cache() -> void:
	print("Saving world cache to: ", CACHE_FILE)
	var file = FileAccess.open(CACHE_FILE, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open cache file for writing: ", CACHE_FILE)
		return
	
	# Write voxel data as raw bytes
	file.store_buffer(voxel_data)
	print("World cache saved successfully (%d bytes)" % voxel_data.size())

## Load world from cache file
func load_from_cache() -> bool:
	print("Loading world cache from: ", CACHE_FILE)
	var file = FileAccess.open(CACHE_FILE, FileAccess.READ)
	if file == null:
		push_error("Failed to open cache file for reading: ", CACHE_FILE)
		return false
	
	# Read voxel data from file
	var file_size = file.get_length()
	if file_size != voxel_data.size():
		push_error("Cache file size mismatch! Expected %d bytes, got %d" % [voxel_data.size(), file_size])
		return false
	
	voxel_data = file.get_buffer(file_size)
	print("World cache loaded successfully (%d bytes)" % voxel_data.size())
	return true
