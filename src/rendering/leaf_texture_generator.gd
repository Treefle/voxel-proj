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
				var center_x = sin(float(i) * 2.1 + 0.5) * 0.35 + 0.5
				var center_y = cos(float(i) * 1.7 + 1.2) * 0.35 + 0.5
				var dx = (uv_x - center_x) / 0.22
				var dy = (uv_y - center_y) / 0.32
				var ellipse = 1.0 - clamp(dx * dx + dy * dy, 0.0, 1.0)
				var tip = clamp((uv_y - center_y) / 0.32, 0.0, 1.0)
				var leaf_shape = smoothstep(0.15, 0.85, ellipse) * (0.6 + tip * 0.8)
				# Light vein modulation
				leaf_shape *= 0.75 + 0.25 * sin(uv_x * 28.0 + float(i) * 1.7)
				density += leaf_shape * 0.55
			
			# Small leaves/clusters
			for j in range(5):
				var small_x = (sin(float(j) * 3.7) * 0.5 + 0.5) * 0.8 + 0.1
				var small_y = (cos(float(j) * 2.3) * 0.5 + 0.5) * 0.8 + 0.1
				var sdx = (uv_x - small_x) / 0.12
				var sdy = (uv_y - small_y) / 0.18
				var sellipse = 1.0 - clamp(sdx * sdx + sdy * sdy, 0.0, 1.0)
				var stip = clamp((uv_y - small_y) / 0.18, 0.0, 1.0)
				var small_leaf = smoothstep(0.15, 0.85, sellipse) * (0.6 + stip * 0.8)
				small_leaf *= 0.7 + 0.3 * sin(uv_y * 22.0 + float(j) * 1.3)
				density += small_leaf * 0.35
			
			# Inverse leaf-shaped cutouts (small leaf holes)
			var cutout = 0.0
			for k in range(4):
				var hole_x = (sin(float(k) * 4.1 + 0.9) * 0.5 + 0.5) * 0.9 + 0.05
				var hole_y = (cos(float(k) * 3.3 + 1.4) * 0.5 + 0.5) * 0.9 + 0.05
				var hdx = (uv_x - hole_x) / 0.10
				var hdy = (uv_y - hole_y) / 0.16
				var hellipse = 1.0 - clamp(hdx * hdx + hdy * hdy, 0.0, 1.0)
				var htip = clamp((uv_y - hole_y) / 0.16, 0.0, 1.0)
				var hole_shape = smoothstep(0.20, 0.85, hellipse) * (0.6 + htip * 0.7)
				cutout = max(cutout, hole_shape)
			# Subtract cutouts to create see-through leaf gaps
			density -= cutout * 0.8
			
			# Add subtle noise for breakup
			var noise = sin(uv_x * 50.0) * cos(uv_y * 45.0) * 0.6
			
			density += noise
			
			# Build a strong alpha mask with clear transparency gaps
			var mask = clamp((density - 0.25) * 1.4, 0.0, 1.0)
			mask = smoothstep(0.15, 0.85, mask)
			
			# Encode mask into red channel AND alpha for shader use
			var base_green = Color(mask, 0.25 + mask * 0.55, 0.15 + mask * 0.35, mask)
			
			image.set_pixel(x, y, base_green)
	
	return ImageTexture.create_from_image(image)
