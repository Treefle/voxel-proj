# Minimal test - just render a single mesh
extends Node3D

func _ready() -> void:
	print("\n=== MINIMAL MESH TEST ===\n")
	
	# Create camera
	var camera = Camera3D.new()
	camera.global_position = Vector3(0.2, 0.2, 0.4)
	camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	camera.current = true
	add_child(camera)
	print("Camera at: ", camera.global_position)
	
	# Create a simple cube mesh manually
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "TestMesh"
	
	# Create a simple box mesh directly from Godot
	var box_mesh = BoxMesh.new()
	box_mesh.size = Vector3(0.4, 0.4, 0.4)
	mesh_inst.mesh = box_mesh
	
	# Add material
	var material = StandardMaterial3D.new()
	material.albedo_color = Color(0.8, 0.8, 0.8, 1.0)
	material.metallic = 0.2
	mesh_inst.set_surface_override_material(0, material)
	
	mesh_inst.position = Vector3(0, 0, 0)
	add_child(mesh_inst)
	
	print("Mesh created at: ", mesh_inst.position)
	print("Mesh size: ", box_mesh.size)
	print("Material: ", material.albedo_color)
	print("\n=== You should see a gray cube ===\n")
