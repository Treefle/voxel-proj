# Global world settings for voxel terrain
# Configure terrain generation, rendering, and gameplay parameters

extends Object
class_name WorldSettings

# Eye level and viewing parameters
const EYE_HEIGHT: float = 1.7  # Standard human eye height in meters
const VOXEL_SIZE: float = 0.0254  # 1 inch in meters

# Calculate eye height in voxel units
static func get_eye_height_voxels() -> float:
	return EYE_HEIGHT / VOXEL_SIZE

# Terrain generation parameters
var terrain_enabled: bool = true
var flat_terrain: bool = true  # If true, generate completely flat landscape
var terrain_base_height: float = 0.3  # Height in chunks (~5 blocks)
var terrain_height_variation: float = 0.05  # Minimal variation for flat terrain
var terrain_scale: float = 0.02  # Large-scale features
var terrain_seed: int = 12345

# Rendering parameters
var render_above_eye_level: bool = false  # Don't render meshes above eye level
var render_below_ground: bool = true  # Render terrain below ground
var mesh_optimization_enabled: bool = true  # Use greedy meshing

# Memory optimization
var air_percentage_target: float = 0.8  # Target 80% of voxels as air to save memory
var chunk_dimension: int = 16  # 16x16x16 voxels per chunk
var max_chunks_loaded: int = 343  # 7x7x7 chunks

# World bounds (in world space, meters)
var world_min_y: float = -100.0  # Don't generate terrain below this
var world_max_y: float = get_eye_height_voxels() * VOXEL_SIZE  # Stop generation at eye level
var world_generation_radius: float = 50.0  # Generate terrain within this distance

func _init() -> void:
	# Calculate world bounds based on eye level
	world_max_y = get_eye_height_voxels() * VOXEL_SIZE

## Get settings dictionary for easy access
func get_all_settings() -> Dictionary:
	return {
		"eye_height": EYE_HEIGHT,
		"eye_height_voxels": get_eye_height_voxels(),
		"terrain_enabled": terrain_enabled,
		"terrain_base_height": terrain_base_height,
		"terrain_height_variation": terrain_height_variation,
		"render_above_eye_level": render_above_eye_level,
		"render_below_ground": render_below_ground,
		"air_percentage_target": air_percentage_target,
		"world_max_y": world_max_y,
	}

## Print all settings
func print_settings() -> void:
	var settings = get_all_settings()
	print("\n=== WORLD SETTINGS ===")
	for key in settings.keys():
		print("  %s: %s" % [key, settings[key]])
	print("===================\n")
