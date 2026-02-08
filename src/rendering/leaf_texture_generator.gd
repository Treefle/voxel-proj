# Generate procedural leaf texture for dense foliage
class_name LeafTextureGenerator

## Generate a dense leaf texture procedurally
static func generate_leaf_texture(size: int = 256) -> Texture2D:
	var image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	if image == null:
		print("❌ Image.create() returned null!")
		return null
	
	# Create dense leaf pattern
	for y in range(size):
		for x in range(size):
			var uv_x = float(x) / size
			var uv_y = float(y) / size
			
			# Create multiple overlapping leaf shapes
			var density = 0.0
			
			# Large leaves
			for i in range(3):
				var center_x = sin(float(i) * 2.1 + 0.5) * 0.4 + 0.5
				var center_y = cos(float(i) * 1.7 + 1.2) * 0.4 + 0.5
				var dist = sqrt(pow(uv_x - center_x, 2) + pow(uv_y - center_y, 2))
				var leaf_shape = 1.0 - smoothstep(0.0, 0.3, dist)
				leaf_shape *= (sin(uv_x * 20.0 + i * 3.0) * 0.5 + 0.5) * 0.8 + 0.2
				density += leaf_shape * 0.4
			
			# Small leaves/clusters
			for j in range(5):
				var small_x = (sin(float(j) * 3.7) * 0.5 + 0.5) * 0.8 + 0.1
				var small_y = (cos(float(j) * 2.3) * 0.5 + 0.5) * 0.8 + 0.1
				var small_dist = sqrt(pow(uv_x - small_x, 2) + pow(uv_y - small_y, 2))
				var small_leaf = 1.0 - smoothstep(0.0, 0.15, small_dist)
				small_leaf *= (sin(uv_x * 30.0 + uv_y * 25.0 + j * 5.0) * 0.5 + 0.5)
				density += small_leaf * 0.3
			
			# Add some noise for texture
			var noise = sin(uv_x * 50.0) * cos(uv_y * 45.0) * 0.1
			density += noise
			
			density = clamp(density, 0.0, 1.0)
			
			# Base green color with slight variation
			var base_green = Color(0.3, 0.5, 0.2, density)
			
			image.set_pixel(x, y, base_green)
	
	return ImageTexture.create_from_image(image)