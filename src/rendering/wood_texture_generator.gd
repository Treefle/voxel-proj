# Generate procedural wood texture
class_name WoodTextureGenerator

## Generate a wood grain texture procedurally
static func generate_wood_texture(size: int = 256) -> Texture2D:
	var image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	if image == null:
		print("❌ Image.create() returned null!")
		return null
	
	# Create wood grain pattern
	for y in range(size):
		for x in range(size):
			# Wood grain using sine waves
			var grain = sin(float(y) / size * 15.0 * 3.14159) * 0.5 + 0.5
			var variation = sin(float(x) / size * 3.0 * 3.14159 + float(y) / size * 2.0) * 0.3
			
			# Mix in some noise for natural look
			var noise_factor = 0.3
			var r = 0.55 + (grain - 0.5) * noise_factor + variation
			var g = 0.35 + (grain - 0.5) * noise_factor * 0.7 + variation * 0.5
			var b = 0.2 + (grain - 0.5) * noise_factor * 0.5 + variation * 0.3
			
			image.set_pixel(x, y, Color(clamp(r, 0.0, 1.0), clamp(g, 0.0, 1.0), clamp(b, 0.0, 1.0), 1.0))
	
	return ImageTexture.create_from_image(image)
