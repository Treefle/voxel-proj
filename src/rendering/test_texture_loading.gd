# Test texture loading to debug black texture issue
extends Node

func _ready() -> void:
	print("\n=== TEXTURE LOADING TEST ===\n")
	
	var test_paths = {
		"stone": "user://textures/stone.png",
		"grass": "user://textures/grass.png",
		"dirt": "user://textures/dirt.png",
	}
	
	for name in test_paths.keys():
		var path = test_paths[name]
		print("Testing: %s" % name)
		print("  Path: %s" % path)
		
		# Check if file exists
		if not FileAccess.file_exists(path):
			print("  ❌ File does not exist!")
			continue
		
		print("  ✅ File exists")
		
		# Get file info
		var file = FileAccess.open(path, FileAccess.READ)
		if file:
			var file_size = file.get_length()
			print("  📦 File size: %d bytes" % file_size)
		
		# Try loading as Texture2D
		var texture = load(path) as Texture2D
		if not texture:
			print("  ❌ load() returned null!")
			continue
		
		print("  ✅ Loaded as %s" % texture.get_class())
		
		# Try to get image
		var image: Image = null
		if texture is CompressedTexture2D:
			image = (texture as CompressedTexture2D).get_image()
			print("  ✅ Got image from CompressedTexture2D")
		elif texture is ImageTexture:
			image = (texture as ImageTexture).get_image()
			print("  ✅ Got image from ImageTexture")
		else:
			if texture.has_method("get_image"):
				image = texture.get_image()
				print("  ✅ Got image from get_image() method")
		
		if not image:
			print("  ❌ Could not get image!")
			continue
		
		print("  🖼️  Image dimensions: %dx%d" % [image.get_width(), image.get_height()])
		
		# Sample a few pixels
		var sample_pixel = image.get_pixel(0, 0)
		print("  🎨 Pixel at (0,0): %s" % sample_pixel)
		
		var mid_x = image.get_width() / 2
		var mid_y = image.get_height() / 2
		var mid_pixel = image.get_pixel(mid_x, mid_y)
		print("  🎨 Pixel at center: %s" % mid_pixel)
		
		print()
	
	print("=== TEST COMPLETE ===\n")
