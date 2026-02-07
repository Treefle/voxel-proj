# Quick test scene for visual verification
extends Node3D

func _ready() -> void:
	var separator = "="
	for _i in range(80):
		separator += "="
	
	print("\n" + separator)
	print("🧪 VOXEL ENGINE TEST SCENE")
	print(separator)
	
	# Create camera
	var camera = Camera3D.new()
	camera.global_position = Vector3(0.2, 0.2, 0.4)
	camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	camera.current = true
	add_child(camera)
	
	print("✅ Camera at: ", camera.global_position)
	print("✅ Looking at: (0, 0, 0)")
	
	# Create VoxelWorld
	var voxel_world_node = Node3D.new()
	voxel_world_node.set_script(load("res://src/voxel/voxel_world.gd"))
	voxel_world_node.name = "VoxelWorld"
	add_child(voxel_world_node)
	
	print("\n📚 Scene hierarchy created!")
	print(separator + "\n")
	
	print("Expected behavior:")
	print("  - Camera should see a solid white/gray cube in the center")
	print("  - The cube is made of voxels arranged in chunks")
	print("\nDebugging info:")
	print("  - Check console output above for chunk loading messages")
	print("  - Look for '✅ Chunk_...' messages")
	print("  - Look for '✅ Marching Cubes:' messages showing vertex counts")
