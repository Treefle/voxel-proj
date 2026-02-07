# Test octree generation
extends Node3D

func _ready() -> void:
	print("\n=== OCTREE TEST ===\n")
	
	# Create an octree
	var bounds = AABB(Vector3(0, 0, 0), Vector3(0.4, 0.4, 0.4))
	var octree = VoxelOctree.new(bounds, 6)
	
	print("Octree created with bounds: ", bounds)
	print("Root value (should be 1=solid): ", octree.root.value)
	print("Root is_leaf: ", octree.root.is_leaf)
	
	# Try to get some voxel values
	var test_pos = Vector3(0.1, 0.1, 0.1)
	var voxel = octree.get_voxel(test_pos)
	print("Voxel at ", test_pos, " = ", voxel)
	
	var center_pos = bounds.position + bounds.size * 0.5
	var center_voxel = octree.get_voxel(center_pos)
	print("Voxel at center ", center_pos, " = ", center_voxel)
	
	# Now try marching cubes
	print("\nCalling Marching Cubes...")
	var mc = MarchingCubes.new()
	var mesh = mc.generate_mesh(octree, bounds, 0.0254)
	
	print("Mesh returned: ", mesh)
	
	if mesh and mesh.get_surface_count() > 0:
		print("✅ Mesh generated!")
		print("   Surfaces: ", mesh.get_surface_count())
		print("   Faces: ", mesh.get_faces().size() / 3, " triangles")
		
		# Create a mesh instance to display it
		var mesh_inst = MeshInstance3D.new()
		mesh_inst.mesh = mesh
		
		# Add material
		var material = StandardMaterial3D.new()
		material.albedo_color = Color.WHITE
		mesh_inst.set_surface_override_material(0, material)
		
		add_child(mesh_inst)
		print("   Mesh instance added to scene")
	else:
		print("⚠️  No mesh generated or empty mesh")
	
	# Add camera to see it
	var camera = Camera3D.new()
	camera.global_position = Vector3(0.2, 0.2, 0.4)
	camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	camera.current = true
	add_child(camera)
	print("\nCamera added")
	
	# Add light
	var light = DirectionalLight3D.new()
	light.global_position = Vector3(1, 1, 1)
	add_child(light)
	print("Light added\n")
