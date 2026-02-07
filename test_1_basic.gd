# Step-by-step diagnostic
# Test 1: Can we render a basic BoxMesh? 
# If yes, move to test_octree.gd
# If no, something is wrong with viewport/camera/material setup

extends Node3D

func _ready() -> void:
	var sep = ""
	for _i in range(60):
		sep += "="
	
	print("\n" + sep)
	print("TEST 1: BASIC BOXMESH RENDER")
	print(sep)
	
	# Setup camera
	var camera = Camera3D.new()
	camera.global_position = Vector3(0.2, 0.2, 0.6)
	camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	camera.current = true
	add_child(camera)
	print("✅ Camera ready at ", camera.global_position)
	print("   Camera is current: ", camera.current)
	
	# Setup lighting
	var light = DirectionalLight3D.new()
	light.global_position = Vector3(1, 1, 1)
	light.light_energy = 2.0
	add_child(light)
	print("✅ Light ready at ", light.global_position)
	
	# Create simple mesh VERY EXPLICITLY
	print("\nCreating mesh...")
	var mesh_inst = MeshInstance3D.new()
	print("  - MeshInstance3D created: ", mesh_inst)
	
	var box = BoxMesh.new()
	box.size = Vector3(0.4, 0.4, 0.4)
	print("  - BoxMesh created with size: ", box.size)
	
	mesh_inst.mesh = box
	print("  - Mesh assigned to instance")
	
	mesh_inst.position = Vector3(0, 0, 0)
	print("  - Position set to: ", mesh_inst.position)
	
	# Material with bright color
	var material = StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	print("  - Material created: white, unshaded")
	
	mesh_inst.set_surface_override_material(0, material)
	print("  - Material assigned to surface 0")
	
	add_child(mesh_inst)
	print("  - Mesh instance added to scene tree")
	print("  - Mesh instance name: ", mesh_inst.name)
	print("  - Mesh instance visible: ", mesh_inst.visible)
	
	# Verify it's in the tree
	print("\n✅ Scene tree verification:")
	print("   Root: ", self.name)
	print("   Children count: ", get_child_count())
	for i in range(get_child_count()):
		var child = get_child(i)
		print("   - Child ", i, ": ", child.name, " (", child.get_class(), ")")
		if child is MeshInstance3D:
			print("     * Has mesh: ", child.mesh != null)
			print("     * Visible: ", child.visible)
	
	print("")
	print("EXPECTED: White box should be visible")
	print(sep + "\n")
