extends Object
class_name TextureManager

# Block type to texture mapping
var block_textures: Dictionary = {}
var block_colors: Dictionary = {}  # Fallback colors if texture unavailable

# Texture atlas settings
var texture_size: int = 512
var tile_size: int = 64  # Size of each block's texture in the atlas

func _init() -> void:
	_init_default_textures()

## Initialize default texture mappings
func _init_default_textures() -> void:
	# Map block types to textures and colors
	block_colors = {
		0: Color(0.0, 0.0, 0.0, 0.0),          # AIR - transparent
		1: Color(0.5, 0.5, 0.5, 1.0),          # STONE - gray
		2: Color(0.2, 0.8, 0.2, 1.0),          # GRASS - green
		3: Color(0.6, 0.5, 0.3, 1.0),          # DIRT - brown
	}
	
	# Initialize texture paths (will be generated at runtime if needed)
	block_textures = {
		0: "",  # AIR - no texture
		1: "user://textures/stone.png",
		2: "user://textures/grass.png",
		3: "user://textures/dirt.png",
	}

## Get the color for a block type (fallback if texture unavailable)
func get_block_color(block_type: int) -> Color:
	if block_type in block_colors:
		return block_colors[block_type]
	return Color.WHITE

## Get texture path for a block type
func get_block_texture_path(block_type: int) -> String:
	if block_type in block_textures:
		return block_textures[block_type]
	return ""

## Calculate UV coordinates for a block type in a texture atlas
## Returns a Vector4(u_min, v_min, u_max, v_max) for the block's region
func get_block_uv_rect(block_type: int) -> Vector4:
	# Simple grid-based atlas: arrange textures in a 4x4 grid
	var grid_size = 4
	var atlas_x = block_type % grid_size
	var atlas_y = block_type / grid_size
	
	var u_min = float(atlas_x) / grid_size
	var v_min = float(atlas_y) / grid_size
	var u_max = float(atlas_x + 1) / grid_size
	var v_max = float(atlas_y + 1) / grid_size
	
	return Vector4(u_min, v_min, u_max, v_max)

## Get UV coordinates for a specific face of a voxel (0=top, 1=bottom, 2=front, 3=back, 4=left, 5=right)
func get_face_uvs(block_type: int, face_index: int) -> PackedVector2Array:
	var uv_rect = get_block_uv_rect(block_type)
	var u_min = uv_rect.x
	var v_min = uv_rect.y
	var u_max = uv_rect.z
	var v_max = uv_rect.w
	
	# Return UV coordinates for the quad (assuming CCW winding)
	return PackedVector2Array([
		Vector2(u_min, v_min),
		Vector2(u_max, v_min),
		Vector2(u_max, v_max),
		Vector2(u_min, v_max)
	])

## Create a material with texture support
func create_textured_material(texture_path: String = "") -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	
	if texture_path != "" and ResourceLoader.exists(texture_path):
		var texture = load(texture_path) as Texture2D
		if texture:
			material.albedo_texture = texture
	
	material.metallic = 0.1
	material.metallic_specular = 0.3
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.cull_mode = BaseMaterial3D.CULL_BACK
	
	return material

## Create a material for a block type (with fallback to color if texture unavailable)
func create_block_material(block_type: int) -> StandardMaterial3D:
	var material = StandardMaterial3D.new()
	
	# Try to load texture first
	var texture_path = get_block_texture_path(block_type)
	print("🔍 Creating material for block type %d" % block_type)
	print("   Texture path: %s" % texture_path)
	
	if texture_path != "":
		# Check if file exists using FileAccess (works with user://)
		if FileAccess.file_exists(texture_path):
			print("   ✅ Texture file exists, loading...")
			var texture = load(texture_path) as Texture2D
			if texture:
				material.albedo_texture = texture
				print("   ✅ Texture loaded successfully!")
			else:
				print("   ❌ load() failed (returned null)")
		else:
			print("   ❌ Texture file not found!")
	
	# Set fallback color
	material.albedo_color = get_block_color(block_type)
	material.metallic = 0.1
	material.metallic_specular = 0.3
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.cull_mode = BaseMaterial3D.CULL_BACK
	
	return material
