extends Node
class_name TextureBootstrap

## Initialize default textures on project startup
func _ready() -> void:
	_ensure_textures_exist()

## Check if textures exist, if not, generate them
func _ensure_textures_exist() -> void:
	var texture_dir = "user://textures"
	var texture_manager = TextureManager.new()
	
	print("📁 Texture directory: %s" % texture_dir)
	print("📁 User data dir: %s" % OS.get_user_data_dir())
	
	# Create textures directory if it doesn't exist
	if not DirAccess.dir_exists_absolute(texture_dir):
		print("📁 Creating textures directory: %s" % texture_dir)
		var result = DirAccess.make_dir_absolute(texture_dir)
		if result != OK:
			print("⚠️  Could not create directory (error: %d), will attempt to save anyway" % result)
		else:
			print("✅ Directory created successfully")
	else:
		print("✅ Texture directory already exists")
	
	# Generate textures for each block type
	var textures_to_generate = [
		{
			"type": 1,  # STONE
			"name": "stone",
			"generator_func": "generate_stone_texture"
		},
		{
			"type": 2,  # GRASS
			"name": "grass",
			"generator_func": "generate_grass_texture"
		},
		{
			"type": 3,  # DIRT
			"name": "dirt",
			"generator_func": "generate_dirt_texture"
		}
	]
	
	for tex_data in textures_to_generate:
		var texture_path = "%s/%s.png" % [texture_dir, tex_data["name"]]
		
		if FileAccess.file_exists(texture_path):
			print("✅ Texture exists: %s" % texture_path)
		else:
			print("🎨 Generating %s texture..." % tex_data["name"])
			var image = _generate_texture(tex_data["generator_func"], 512)
			if image and _save_texture(image, texture_path):
				print("📦 %s texture generated successfully at: %s" % [tex_data["name"], texture_path])
	
	print("✅ Texture initialization complete!")

## Generate a texture using the specified generator function name
func _generate_texture(generator_func: String, size: int) -> Image:
	match generator_func:
		"generate_grass_texture":
			return TextureGenerator.generate_grass_texture(size)
		"generate_stone_texture":
			return TextureGenerator.generate_stone_texture(size)
		"generate_dirt_texture":
			return TextureGenerator.generate_dirt_texture(size)
		_:
			push_error("Unknown generator function: %s" % generator_func)
			return null

## Save image as PNG to the specified path
func _save_texture(image: Image, path: String) -> bool:
	var error = image.save_png(path)
	if error == OK:
		print("✅ Texture saved: %s" % path)
		return true
	else:
		print("❌ Failed to save texture: %s (error: %d)" % [path, error])
		return false

## Re-generate all textures (for development/testing)
func regenerate_all_textures() -> void:
	print("🔄 Regenerating all textures...")
	_ensure_textures_exist()
	print("✅ Texture regeneration complete!")
