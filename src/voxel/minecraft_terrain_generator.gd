# Minecraft-style world generator with biomes and layers
# Generates diverse terrain with grass, dirt, stone layers

extends Object
class_name MinecraftTerrainGenerator

const VOXEL_SIZE = 0.0254  # 1 inch
const CHUNK_DIMENSION = 16

# Voxel material types
enum VoxelMaterial {
	AIR = 0,
	STONE = 1,
	DIRT = 2,
	GRASS = 3,
	SAND = 4,
	WATER = 5,
}

# Noise for terrain generation
var noise_height: FastNoiseLite
var noise_detail: FastNoiseLite
var noise_biome: FastNoiseLite
var seed_value: int = 12345

# Terrain parameters
var base_height: float = 1.2  # Base terrain height (in world meters) - centered higher
var height_scale: float = 0.3  # Perlin noise amplitude for variation - much smaller for connection
var noise_frequency: float = 0.015  # Slightly higher frequency for smoother transitions

func _init(p_seed: int = 12345) -> void:
	seed_value = p_seed
	
	# Main terrain height with Perlin noise
	noise_height = FastNoiseLite.new()
	noise_height.seed = seed_value
	noise_height.frequency = noise_frequency
	
	# Biome selection
	noise_biome = FastNoiseLite.new()
	noise_biome.seed = seed_value + 2
	noise_biome.frequency = 0.02  # Very large biome regions

## Generate a chunk with Minecraft-like terrain
func generate_chunk(octree: VoxelOctree, chunk_pos: Vector3i, chunk_bounds: AABB,
					height_map: Dictionary = {}, biome_map: Dictionary = {}) -> void:
	# Build height map for this chunk
	var local_height_map = {}
	var local_biome_map = {}
	
	for x in range(CHUNK_DIMENSION):
		for z in range(CHUNK_DIMENSION):
			var world_x = chunk_bounds.position.x + x * VOXEL_SIZE
			var world_z = chunk_bounds.position.z + z * VOXEL_SIZE
			
			local_height_map[Vector2i(x, z)] = _get_terrain_height(world_x, world_z)
			local_biome_map[Vector2i(x, z)] = _get_biome(world_x, world_z)
	
	# Copy to output maps if provided
	for key in local_height_map:
		height_map[key] = local_height_map[key]
		biome_map[key] = local_biome_map[key]
	
	# Collect all voxels to set (batch operation for performance)
	var voxels_to_set: Array = []
	
	for x in range(CHUNK_DIMENSION):
		for y in range(CHUNK_DIMENSION):
			for z in range(CHUNK_DIMENSION):
				var voxel_pos = chunk_bounds.position + Vector3(x, y, z) * VOXEL_SIZE
				var xz_key = Vector2i(x, z)
				var terrain_height = local_height_map[xz_key]
				var biome = local_biome_map[xz_key]
				
				# Only generate voxels near the surface (within ~5 voxels of height)
				# This creates terrain surface, not solid columns
				var distance_to_surface = terrain_height - voxel_pos.y
				if distance_to_surface >= 0 and distance_to_surface < VOXEL_SIZE * 5:  # Top 5 voxels
					var material = _get_material_at_height(voxel_pos.y, terrain_height, biome)
					voxels_to_set.append([voxel_pos, material])
	
	if randf() < 0.02:  # Debug: 2% of chunks
		print("🌍 Chunk %s: generated %d voxels, height=%.2f" % [chunk_pos, voxels_to_set.size(), local_height_map[Vector2i(0, 0)]])
	
	# Batch set all voxels at once (much faster than individual calls)
	octree.set_voxels_batch(voxels_to_set)

## Get terrain height at world position
func _get_terrain_height(world_x: float, world_z: float) -> float:
	# Primary terrain shape - large landforms
	var noise1 = noise_height.get_noise_2d(world_x, world_z)
	
	# Secondary detail layer - adds smaller features
	var noise2 = FastNoiseLite.new()
	noise2.seed = seed_value + 1
	noise2.frequency = noise_frequency * 4  # 4x higher frequency for detail
	var detail = noise2.get_noise_2d(world_x, world_z) * 0.3  # 30% contribution
	
	# Combine layers
	var combined = noise1 * 0.7 + detail
	combined = (combined + 1.0) / 2.0  # Normalize from [-1, 1] to [0, 1]
	
	# Apply height scale to create mountains and valleys
	var height = base_height + (combined - 0.5) * height_scale
	return max(0.2, height)  # Ensure minimum height (don't go to 0)

## Get biome at position
func _get_biome(world_x: float, world_z: float) -> String:
	return "Plains"  # Always plains for simple flat terrain

## Get material type based on height and biome
func _get_material_at_height(voxel_y: float, surface_height: float, biome: String) -> int:
	var distance_to_surface = surface_height - voxel_y
	
	# Top layer: grass or sand
	if distance_to_surface < VOXEL_SIZE * 1.5:  # Top 1-2 voxels
		if biome == "Desert" or biome == "Beach":
			return VoxelMaterial.SAND
		else:
			return VoxelMaterial.GRASS
	
	# Middle layer: dirt
	elif distance_to_surface < VOXEL_SIZE * 5:  # 2-5 voxels deep
		if biome == "Desert" or biome == "Beach":
			return VoxelMaterial.SAND
		else:
			return VoxelMaterial.DIRT
	
	# Deep layer: stone
	else:
		return VoxelMaterial.STONE

## Get biome display name
func get_biome_name(biome: String) -> String:
	match biome:
		"desert": return "🏜️ Desert"
		"beach": return "🏖️ Beach"
		"plains": return "🌾 Plains"
		"forest": return "🌲 Forest"
		_: return "❓ Unknown"
