# Generate a texture atlas from individual block textures
extends Object
class_name TextureAtlasGenerator

## Create a 2x2 texture atlas from individual block textures
## Layout:
## 0 (AIR - empty)  | 1 (STONE)
## 2 (GRASS)         | 3 (DIRT)
static func generate_atlas() -> Texture2D:
	var atlas_size = 512
	var tile_size: int = 512 / 2  # 256x256 per tile in 2x2 grid
	
	# Grid positions for each block type in 2x2 atlas
	var grid_positions = {
		0: Vector2i(0, 0),
		1: Vector2i(1, 0),
		2: Vector2i(0, 1),
		3: Vector2i(1, 1),
	}
	
	# Create atlas image
	var atlas = Image.create(atlas_size, atlas_size, false, Image.FORMAT_RGB8)
	
	# Fill each tile with fallback colors first
	var fallback_colors = {
		0: Color.BLACK,          # AIR - black
		1: Color(0.5, 0.5, 0.5), # STONE - gray
		2: Color.GREEN,          # GRASS - green
		3: Color(0.6, 0.4, 0.2), # DIRT - brown
	}
	
	for block_type in fallback_colors.keys():
		var grid_pos = grid_positions[block_type]
		var offset = grid_pos * tile_size
		var color = fallback_colors[block_type]
		
		# Fill the tile with fallback color
		for y in range(tile_size):
			for x in range(tile_size):
				atlas.set_pixel(offset.x + x, offset.y + y, color)
	
	# Texture paths
	var textures = {
		0: "",  # AIR - leave empty/black
		1: "user://textures/stone.png",
		2: "user://textures/grass.png",
		3: "user://textures/dirt.png",
	}
	
	# Load and place each texture
	for block_type in textures.keys():
		if textures[block_type] == "":
			continue  # Skip AIR
		
		var texture_path = textures[block_type]
		if not FileAccess.file_exists(texture_path):
			print("⚠️  Texture not found: %s" % texture_path)
			continue
		
		print("\n📖 Loading texture: %s" % texture_path)
		
		var tex_image: Image = null
		
		# Try multiple ways to load the image
		# Method 1: Load directly as PNG
		tex_image = Image.new()
		var error = tex_image.load(texture_path)
		if error == OK:
			print("   ✅ Loaded via Image.load()")
			print("   🖼️  Dimensions: %dx%d" % [tex_image.get_width(), tex_image.get_height()])
		else:
			print("   ❌ Image.load() failed with error %d" % error)
			tex_image = null
		
		# Method 2: Try loading as texture resource
		if not tex_image:
			var texture = load(texture_path) as Texture2D
			if texture:
				print("   ✅ Loaded as %s" % texture.get_class())
				
				if texture is CompressedTexture2D:
					tex_image = (texture as CompressedTexture2D).get_image()
					if tex_image:
						print("   ✅ Decompressed image from CompressedTexture2D")
				elif texture is ImageTexture:
					tex_image = (texture as ImageTexture).get_image()
					if tex_image:
						print("   ✅ Extracted image from ImageTexture")
		
		# If no image loaded, create smart fallback based on block type
		if not tex_image:
			print("   ⚠️  Creating fallback image")
			tex_image = Image.create(tile_size, tile_size, false, Image.FORMAT_RGB8)
			
			# Use appropriate fallback color
			match block_type:
				1:  # STONE
					tex_image.fill(Color(0.5, 0.5, 0.5))
					print("   📦 Stone fallback (gray)")
				2:  # GRASS
					tex_image.fill(Color(0.2, 0.8, 0.2))
					print("   📦 Grass fallback (green)")
				3:  # DIRT
					tex_image.fill(Color(0.6, 0.4, 0.2))
					print("   📦 Dirt fallback (brown)")
				_:
					tex_image.fill(Color.WHITE)
		else:
			# Sample some pixels to verify image is loaded
			var sample = tex_image.get_pixel(0, 0)
			print("   🎨 Sample pixel at (0,0): R=%.2f G=%.2f B=%.2f" % [sample.r, sample.g, sample.b])
		
		# Resize to tile size if needed
		if tex_image.get_width() != tile_size or tex_image.get_height() != tile_size:
			print("   📏 Resizing from %dx%d to %dx%d" % [tex_image.get_width(), tex_image.get_height(), tile_size, tile_size])
			tex_image.resize(tile_size, tile_size)
		
		# Calculate position in atlas
		var grid_pos = grid_positions[block_type]
		var offset = grid_pos * tile_size
		
		# Copy texture into atlas at the right position
		var pixels_copied = 0
		for y in range(tile_size):
			for x in range(tile_size):
				var pixel = tex_image.get_pixel(x, y)
				atlas.set_pixel(offset.x + x, offset.y + y, pixel)
				pixels_copied += 1
		
		print("   ✅ Copied %d pixels to atlas at grid position (%d, %d)" % [pixels_copied, grid_pos.x, grid_pos.y])
	
	# Convert image to texture
	var atlas_texture = ImageTexture.create_from_image(atlas)
	
	# Save atlas to user directory for debug
	var save_path = "user://voxel_atlas.png"
	atlas.save_png(save_path)
	print("📊 Texture atlas (512x512) saved to: %s" % save_path)
	print("   - Top-left: AIR (empty)")
	print("   - Top-right: STONE")
	print("   - Bottom-left: GRASS")
	print("   - Bottom-right: DIRT")
	
	return atlas_texture
