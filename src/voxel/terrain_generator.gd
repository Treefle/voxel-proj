# Flat terrain generator using Perlin noise for subtle variation
# Creates a wide, flat landscape with gentle rolling hills
# Only fills voxels below eye level to avoid disorienting meshes

extends Object
class_name TerrainGenerator

const VOXEL_SIZE = 0.0254  # 1 inch
const CHUNK_DIMENSION = 16

# Noise parameters
var noise: FastNoiseLite
var seed_value: int = 12345

# Settings reference
var world_settings: WorldSettings

# Terrain parameters
var base_terrain_height: float = 0.3  # ~5 chunks height - keeps it flat and low
var terrain_scale: float = 0.02  # Very low scale for large, gentle features
var height_variation: float = 0.05  # Minimal variation - mostly flat
var eye_level_threshold: float = 0.0  # Voxels above this are left as air

func _init(p_seed: int = 12345) -> void:
	seed_value = p_seed
	noise = FastNoiseLite.new()
	noise.seed = seed_value
	# Use default noise settings - FastNoiseLite handles everything internally
	# No need to set fractal_type or other advanced properties
	
	# Load world settings
	world_settings = WorldSettings.new()
	eye_level_threshold = world_settings.world_max_y

## Generate voxels for a chunk
func generate_chunk(octree: VoxelOctree, chunk_pos: Vector3i, chunk_bounds: AABB) -> void:
	# First pass: determine terrain height at each (x, z) position
	var height_map = {}
	
	for x in range(CHUNK_DIMENSION):
		for z in range(CHUNK_DIMENSION):
			var world_x = chunk_bounds.position.x + x * VOXEL_SIZE
			var world_z = chunk_bounds.position.z + z * VOXEL_SIZE
			var terrain_height = _get_terrain_height(world_x, world_z)
			height_map[Vector2i(x, z)] = terrain_height
	
	# Second pass: fill voxels ONLY below the surface
	# This ensures we only render the TOP surface, not internal faces
	for x in range(CHUNK_DIMENSION):
		for y in range(CHUNK_DIMENSION):
			for z in range(CHUNK_DIMENSION):
				var voxel_pos = chunk_bounds.position + Vector3(x, y, z) * VOXEL_SIZE
				
				# Skip voxels above eye level - leave as air
				if voxel_pos.y > eye_level_threshold:
					continue
				
				# Get terrain height at this (x, z) position
				var terrain_height = height_map[Vector2i(x, z)]
				
				# Fill voxel if it's below terrain height
				if voxel_pos.y < terrain_height:
					octree.set_voxel(voxel_pos, 1)

## Get terrain height at world position using noise
func _get_terrain_height(world_x: float, world_z: float) -> float:
	# Sample noise at this position
	var noise_val = noise.get_noise_2d(world_x * terrain_scale, world_z * terrain_scale)
	# noise ranges from -1 to 1, normalize to 0-1
	noise_val = (noise_val + 1.0) / 2.0
	
	# Convert to height (in world units)
	# base is flat, with minimal variation for a wide, flat landscape
	var height = base_terrain_height + (noise_val - 0.5) * height_variation
	
	return height

## Get biome type at position (for future use - grass, sand, snow, etc)
func get_biome(world_x: float, world_z: float) -> String:
	var noise_val = noise.get_noise_2d(world_x * terrain_scale, world_z * terrain_scale)
	
	# Simple biome distribution
	if noise_val < -0.3:
		return "ocean"
	elif noise_val < 0.0:
		return "beach"
	elif noise_val < 0.4:
		return "grass"
	else:
		return "mountain"
