extends Node3D

# References
var chunk_mesh: ChunkMesh
var player: Player
var mesh_generated: bool = false

func _ready() -> void:
	print("🎮 VOXEL WORLD - MAIN SCENE INITIALIZING")
	
	# Capture mouse immediately
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	print("🖱️  Mouse captured")
	
	# Get references
	chunk_mesh = get_node_or_null("ChunkMesh")
	player = get_node_or_null("Player")
	
	if chunk_mesh == null:
		print("❌ ChunkMesh not found!")
		return
	if player == null:
		print("❌ Player not found!")
		return
	
	# Wait one frame to ensure collision is set up
	await get_tree().process_frame
	
	print("✅ Scene ready - Player at %s" % player.global_position)
	print("🕹️  Controls:")
	print("   - WASD: Move")
	print("   - Mouse: Look around")
	print("   - Space: Jump")
	print("   - ESC: Toggle mouse")

func _process(delta: float) -> void:
	# Generate mesh on first frame (lazy loading)
	if not mesh_generated and chunk_mesh:
		chunk_mesh.generate_mesh()
		mesh_generated = true
	
	# Update collision dynamically around player
	if chunk_mesh and player:
		chunk_mesh.update_collision_near_player(player.global_position)
