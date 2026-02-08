# Main scene setup for voxel engine
# Instantiates camera, world, and destruction controller

extends Node3D

var voxel_world: Node3D

func _ready() -> void:
	var sep = ""
	for _i in range(60):
		sep += "="
	
	print("\n" + sep)
	print("🎮 VOXEL ENGINE - INITIALIZING")
	print(sep)
	
	# Create camera
	var camera = Camera3D.new()
	camera.global_position = Vector3(1, 1, 3)
	camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	camera.current = true
	camera.set_script(load("res://src/camera_controller.gd"))
	add_child(camera)
	print("✅ Camera created at: ", camera.global_position)
	
	# Add light for visibility
	var light = DirectionalLight3D.new()
	light.global_position = Vector3(5, 5, 5)
	light.look_at(Vector3(0, 0, 0), Vector3.UP)
	add_child(light)
	print("✅ Light added")
	
	# Wait a frame for camera to be properly initialized
	await get_tree().process_frame
	
	# Create voxel world (needs to be added before controller)
	print("\n[DEBUG] Creating VoxelWorld node...")
	var voxel_world_node = Node3D.new()
	voxel_world_node.set_script(load("res://src/voxel/voxel_world.gd"))
	voxel_world_node.name = "VoxelWorld"
	print("[DEBUG] Adding VoxelWorld to scene tree...")
	add_child(voxel_world_node)
	print("[DEBUG] VoxelWorld added. Waiting for process frame...")
	
	# Wait for world to initialize
	await get_tree().process_frame
	print("[DEBUG] Process frame complete after VoxelWorld init")
	
	voxel_world = voxel_world_node as Node3D
	if voxel_world:
		print("✅ VoxelWorld created")
		voxel_world.voxels_destroyed.connect(_on_voxels_destroyed)
	else:
		printerr("❌ Failed to create VoxelWorld")
	
	# Create destruction controller
	var destruction_controller = Node3D.new()
	destruction_controller.set_script(load("res://src/destruction_controller.gd"))
	destruction_controller.name = "DestructionController"
	add_child(destruction_controller)
	print("✅ DestructionController created")
	
	# CRITICAL: Check if we reach the grass code at all
	print("\n[CRITICAL] About to initialize grass spawner...")
	print("[TIME] Timestamp: " + str(Time.get_ticks_msec()) + " ms")
	
	# Create grass spawner
	await get_tree().process_frame  # Wait for chunk mesh to be ready
	print("[CRITICAL] Got past first await in grass section")
	#print("\n" + "=" * 60)
	print("🌱 GrassSpawner - INITIALIZATION")
	#print("=" * 60)
	
	print("\nScene tree before creating GrassSpawner:")
	print("  Root children (MainScene):")
	for child in get_children():
		print("    - " + child.name + " (" + child.get_class() + ")")
	
	print("\nVoxelWorld children:")
	var vw = voxel_world_node.get_node_or_null("ChunkMesh")
	if vw:
		print("  ChunkMesh found: ✅")
		for child in voxel_world_node.get_children():
			print("    - " + child.name + " (" + child.get_class() + ")")
	
	print("\nStep 1: Creating Node3D...")
	var grass_spawner = Node3D.new()
	if grass_spawner == null:
		printerr("  ❌ Node3D.new() failed!")
	else:
		print("  ✅ Node3D created")
	
	print("Step 2: Loading grass_spawner.gd script...")
	var grass_script = load("res://src/rendering/grass_spawner.gd")
	if grass_script == null:
		printerr("  ❌ Failed to load grass_spawner.gd!")
	else:
		print("  ✅ Script loaded: " + grass_script.resource_path)
	
	print("Step 3: Attaching script to Node3D...")
	grass_spawner.set_script(grass_script)
	if grass_spawner.get_script() == null:
		printerr("  ❌ Failed to attach script!")
	else:
		print("  ✅ Script attached")
	
	grass_spawner.name = "GrassSpawner"
	print("Step 4: Adding to scene tree...")
	add_child(grass_spawner)
	print("  ✅ GrassSpawner added to scene")
	
	# Wait for grass spawner's _ready() to complete
	print("Step 5: Waiting for GrassSpawner._ready() to complete...")
	await get_tree().process_frame
	print("  ✅ Process frame complete")
	
	print("\nGrassSpawner children after _ready():")
	for child in grass_spawner.get_children():
		print("  - " + child.name + " (" + child.get_class() + ")")
	
	# Spawn grass on dirt surfaces
	print("\nStep 6: Checking for spawn_grass_on_surface() method...")
	if grass_spawner.has_method("spawn_grass_on_surface"):
		print("  ✅ Method found, calling...")
		grass_spawner.spawn_grass_on_surface()
	else:
		print("  ❌ GrassSpawner doesn't have spawn_grass_on_surface method!")
	
	#print("=" * 60)
	print("✅ Grass system initialization complete")
	#print("=" * 60 + "\n")
	
	# Create performance monitor UI
	var monitor = CanvasLayer.new()
	monitor.set_script(load("res://src/performance_monitor.gd"))
	monitor.name = "PerformanceMonitor"
	add_child(monitor)
	print("✅ Performance Monitor created")
	
	print(sep)
	print("✅ Main scene initialized!")
	print(sep + "\n")
	
	# Test input - spacebar to destroy
	print("Press SPACEBAR to destroy voxels at camera")
	print()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_SPACE:
			_test_destruction()

func _test_destruction() -> void:
	if not voxel_world:
		print("❌ VoxelWorld not ready")
		return
	
	var camera = get_viewport().get_camera_3d()
	if not camera:
		print("❌ Camera not found")
		return
	
	var center = camera.global_position - camera.global_transform.basis.z * 1.0
	print("\n💥 Testing destruction at: ", center)
	
	var count = voxel_world.destroy_voxels_sphere(center, 0.5)
	print("   Destroyed: " + str(count) + " voxels")

func _on_voxels_destroyed(count: int) -> void:
	print("   [Event] Voxels destroyed: " + str(count))
