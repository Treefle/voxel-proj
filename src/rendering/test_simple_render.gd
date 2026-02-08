# Simple test to verify render pipeline with colored cube
extends Node3D

func _ready() -> void:
	print("\n=== SIMPLE RENDER TEST ===")
	
	# Create a simple material with a vibrant color (bright red)
	var material = StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.2, 0.2, 1.0)  # Bright red
	material.metallic = 0.0
	material.roughness = 0.8
	
	# Create a cube mesh
	var cube_mesh = BoxMesh.new()
	cube_mesh.size = Vector3(1, 1, 1)
	
	# Create mesh instance
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = cube_mesh
	mesh_instance.material_override = material
	mesh_instance.position = Vector3(0, 0, 0)
	add_child(mesh_instance)
	
	# Add physics body for debugging
	var static_body = StaticBody3D.new()
	var collision_shape = CollisionShape3D.new()
	collision_shape.shape = BoxShape3D.new()
	static_body.add_child(collision_shape)
	mesh_instance.add_child(static_body)
	
	print("✅ Test cube created - should be bright RED")
	print("  Position: (0, 0, 0)")
	print("  Size: 1x1x1")
	print("  Material: Bright red (1.0, 0.2, 0.2)")
