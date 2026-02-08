extends Object
class_name TextureGenerator

## Generate a simple grass texture (green with some noise) - OPTIMIZED
static func generate_grass_texture(size: int = 512) -> Image:
	var image = Image.new()
	image.create(size, size, false, Image.FORMAT_RGB8)
	
	# Use create_from_data for much faster pixel operations
	var data = PackedByteArray()
	data.resize(size * size * 3)
	
	var idx = 0
	for y in range(size):
		for x in range(size):
			# Base grass green color
			var r = 76  # Base green R
			var g = 180  # Base green G
			var b = 50   # Base green B
			
			# Add some noise variation for texture
			var noise_val = int(randf_range(-20, 20))
			r = clampi(r + noise_val, 0, 255)
			g = clampi(g + noise_val, 0, 255)
			b = clampi(b + noise_val, 0, 255)
			
			# Make a few random darker spots for detail
			if randf() < 0.05:
				g = clampi(g - 50, 0, 255)
			
			data[idx] = r
			data[idx + 1] = g
			data[idx + 2] = b
			idx += 3
	
	image.set_data(size, size, false, Image.FORMAT_RGB8, data)
	return image

## Generate a simple stone texture (gray with noise) - OPTIMIZED
static func generate_stone_texture(size: int = 512) -> Image:
	var image = Image.new()
	image.create(size, size, false, Image.FORMAT_RGB8)
	
	var data = PackedByteArray()
	data.resize(size * size * 3)
	
	var idx = 0
	for y in range(size):
		for x in range(size):
			# Base stone gray color
			var r = 128
			var g = 128
			var b = 128
			
			# Add some noise variation
			var noise_val = int(randf_range(-30, 30))
			r = clampi(r + noise_val, 0, 255)
			g = clampi(g + noise_val, 0, 255)
			b = clampi(b + noise_val, 0, 255)
			
			data[idx] = r
			data[idx + 1] = g
			data[idx + 2] = b
			idx += 3
	
	image.set_data(size, size, false, Image.FORMAT_RGB8, data)
	return image

## Generate a simple dirt texture (brown with noise) - OPTIMIZED
static func generate_dirt_texture(size: int = 512) -> Image:
	var image = Image.new()
	image.create(size, size, false, Image.FORMAT_RGB8)
	
	var data = PackedByteArray()
	data.resize(size * size * 3)
	
	var idx = 0
	for y in range(size):
		for x in range(size):
			# Base dirt brown color
			var r = 139  # Brown R
			var g = 101  # Brown G
			var b = 70   # Brown B
			
			# Add some noise variation
			var noise_val = int(randf_range(-25, 25))
			r = clampi(r + noise_val, 0, 255)
			g = clampi(g + noise_val, 0, 255)
			b = clampi(b + noise_val, 0, 255)
			
			data[idx] = r
			data[idx + 1] = g
			data[idx + 2] = b
			idx += 3
	
	image.set_data(size, size, false, Image.FORMAT_RGB8, data)
	return image

## Save image as PNG to the specified path
static func save_texture(image: Image, path: String) -> bool:
	var error = image.save_png(path)
	if error == OK:
		print("✅ Texture saved: %s" % path)
		return true
	else:
		print("❌ Failed to save texture: %s (error: %d)" % [path, error])
		return false
