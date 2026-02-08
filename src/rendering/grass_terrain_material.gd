# Manages grass materials with wind animation and variants
extends Object
class_name GrassTerrainMaterial

const GRASS_SHADER = "res://assets/shaders/grass_wind.gdshader"

# Grass variants: 0 = grass, 1 = tall grass, 2 = flowers/bushes
var materials: Dictionary = {}
var grass_mesh: Mesh

## Initialize grass materials and mesh
static func create_grass_materials() -> Dictionary:
	var mats = {}
	print("📋 GrassTerrainMaterial.create_grass_materials() called")
	
	# Load shader
	print("  Loading shader from: " + GRASS_SHADER)
	var shader = load(GRASS_SHADER)
	if not shader:
		push_error("Failed to load grass shader: %s" % GRASS_SHADER)
		return mats
	print("  ✅ Shader loaded successfully")
	
	# Create 3 material variants
	for variant in range(3):
		print("  Creating variant " + str(variant) + "...")
		var material = ShaderMaterial.new()
		material.shader = shader
		if material.shader == null:
			print("    ⚠️  Shader is null after assignment!")
		else:
			print("    Shader assigned: " + material.shader.resource_path)
		
		# Set variant ID
		material.set_shader_parameter("grass_variant", float(variant))
		
		# Set wind parameters
		material.set_shader_parameter("wind_strength", 0.3 + variant * 0.1)
		material.set_shader_parameter("wind_speed", 1.0 + variant * 0.2)
		material.set_shader_parameter("wind_frequency", 0.3)
		
		# Procedural color modularity (slightly different per variant)
		match variant:
			0:
				material.set_shader_parameter("color_variation_strength", 0.45)
				material.set_shader_parameter("patch_scale", 0.28)
				material.set_shader_parameter("patch_contrast", 1.1)
				material.set_shader_parameter("hue_variation_strength", 0.12)
				material.set_shader_parameter("dryness_variation_strength", 0.18)
			1:
				material.set_shader_parameter("color_variation_strength", 0.35)
				material.set_shader_parameter("patch_scale", 0.22)
				material.set_shader_parameter("patch_contrast", 1.0)
				material.set_shader_parameter("hue_variation_strength", 0.08)
				material.set_shader_parameter("dryness_variation_strength", 0.12)
			2:
				material.set_shader_parameter("color_variation_strength", 0.25)
				material.set_shader_parameter("patch_scale", 0.2)
				material.set_shader_parameter("patch_contrast", 0.9)
				material.set_shader_parameter("hue_variation_strength", 0.05)
				material.set_shader_parameter("dryness_variation_strength", 0.08)
		
		# Load or generate grass textures
		print("    Loading textures...")
		var tex1 = _get_grass_texture(variant, 0)
		var tex2 = _get_grass_texture(variant, 1)
		var tex3 = _get_grass_texture(variant, 2)
		print("      tex1: " + ("OK" if tex1 else "FAILED"))
		print("      tex2: " + ("OK" if tex2 else "FAILED"))
		print("      tex3: " + ("OK" if tex3 else "FAILED"))
		
		material.set_shader_parameter("albedo_texture1", tex1)
		material.set_shader_parameter("albedo_texture2", tex2)
		material.set_shader_parameter("albedo_texture3", tex3)
		print("    Shader parameters set")
		
		# Set color based on variant
		match variant:
			0:
				material.set_shader_parameter("grass_color", Vector3(0.4, 0.8, 0.3))
				print("✅ Grass variant 0 (basic grass) - color: green")
			1:
				material.set_shader_parameter("grass_color", Vector3(0.35, 0.75, 0.25))
				print("✅ Grass variant 1 (tall grass) - color: dark green")
			2:
				material.set_shader_parameter("flower_color", Vector3(1.0, 0.95, 0.85))
				material.set_shader_parameter("berry_color", Vector3(1.0, 0.85, 0.2))
				print("✅ Grass variant 2 (small flowers)")
		
		mats[variant] = material
		print("  ✅ Variant " + str(variant) + " created")
	
	print("✅ GrassTerrainMaterial: Created " + str(mats.size()) + " material variants")
	return mats

## Get or generate a texture for a grass variant
static func _get_grass_texture(variant: int, index: int) -> Texture2D:
	# Try to load from file first
	var texture_paths = [
		"user://textures/grass_variant_%d_%d.png" % [variant, index]
	]
	
	for path in texture_paths:
		if FileAccess.file_exists(path):
			var texture = load(path) as Texture2D
			if texture:
				print("      Loaded texture from file: " + path)
				return texture
	
	# Generate a simple procedural texture as fallback
	print("      Generating procedural texture for variant " + str(variant) + " index " + str(index))
	var generated = _generate_grass_texture(variant, index)
	if generated:
		print("        ✅ Procedural texture created")
	else:
		print("        ❌ Procedural texture FAILED")
	return generated

## Generate a simple grass texture procedurally
static func _generate_grass_texture(_variant: int, index: int) -> Texture2D:
	var size = 256
	var image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	if image == null:
		print("        ❌ Image.create() returned null!")
		return null
	print("        Created image " + str(size) + "x" + str(size))
	
	# Create different grass blade appearances based on index
	match index:
		0:
			# Main grass texture - vertical blade shapes with transparency
			for y in range(size):
				for x in range(size):
					# Create vertical grass blade pattern
					var blade_pattern = sin(float(x) / size * 12.0 * 3.14159)
					var blade_strength = abs(blade_pattern)
					
					# Create variance in blade width and opacity - reduced thresholds
					var width_var = 0.15 + 0.2 * sin(float(y) / size * 6.28)
					var alpha = 0.0
					
					# Only show pixels where blade strength is high
					if blade_strength > width_var:
						alpha = clamp(blade_strength - width_var, 0.0, 1.0) * 0.85
						# Natural muted green with vertical variation
						var height_factor = float(y) / size
						var r = 0.35 + height_factor * 0.15
						var g = 0.55 + height_factor * 0.25
						var b = 0.28 + height_factor * 0.12
						image.set_pixel(x, y, Color(r, g, b, alpha))
					else:
						# Transparent pixels should be fully transparent (not black)
						image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
		
		1:
			# Secondary grass - yellowy-green blades for variation
			for y in range(size):
				for x in range(size):
					var blade_frequency = 15.0
					var blade_pattern = sin(float(x) / size * blade_frequency * 3.14159)
					var blade_strength = abs(blade_pattern)
					
					var width_var = 0.25 + 0.15 * sin(float(y) / size * 3.14)  # Reduced threshold
					var alpha = 0.0
					
					if blade_strength > width_var:
						alpha = clamp(blade_strength - width_var, 0.0, 1.0) * 0.8
						# Slightly yellow-green for natural variation
						var height_factor = float(y) / size
						var r = 0.4 + height_factor * 0.18
						var g = 0.62 + height_factor * 0.22
						var b = 0.25 + height_factor * 0.1
						image.set_pixel(x, y, Color(r, g, b, alpha))
					else:
						image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
		
		2:
			# Small flowers - green leaves with subtle white/yellow patches
			# First create green leaf base
			for y in range(size):
				for x in range(size):
					var blade_pattern = sin(float(x) / size * 10.0 * 3.14159)
					var blade_strength = abs(blade_pattern)
					var width_var = 0.2 + 0.2 * sin(float(y) / size * 6.28)  # Reduced threshold
					var alpha = 0.0
					
					if blade_strength > width_var:
						alpha = clamp(blade_strength - width_var, 0.0, 1.0) * 0.8
						# Forest green base
						var height_factor = float(y) / size
						var r = 0.32 + height_factor * 0.12
						var g = 0.5 + height_factor * 0.28
						var b = 0.26 + height_factor * 0.14
						image.set_pixel(x, y, Color(r, g, b, alpha))
					else:
						image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			
			# Add larger white/yellow flower patches (less dense)
			for i in range(int(float(size * size) / 420.0)):
				var cx = randi() % size
				var cy = randi() % size
				# Create tiny flower clusters with soft edges
				for dx in range(-5, 6):
					for dy in range(-5, 6):
						var nx = cx + dx
						var ny = cy + dy
						if nx >= 0 and nx < size and ny >= 0 and ny < size:
							var dist = sqrt(float(dx*dx + dy*dy))
							if dist < 5.0:
								var flower_alpha = max(0.0, 1.0 - dist / 5.0) * 0.6
								# White petals with yellow center bias
								var yellow_bias = clamp((1.0 - dist / 5.0) * 0.6, 0.0, 0.6)
								var r = 1.0
								var g = 0.95 + yellow_bias * 0.05
								var b = 0.88 - yellow_bias * 0.25
								image.set_pixel(nx, ny, Color(r, g, b, flower_alpha))
	
	return ImageTexture.create_from_image(image)
