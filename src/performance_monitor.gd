# Real-time performance monitoring UI with thread tracking
# Displays FPS, voxel counts, vertex counts, and thread status
# Batches UI updates to avoid per-frame overhead

extends CanvasLayer
class_name PerformanceMonitor

var voxel_world: Node3D
var label: Label
var toggle_button: Button
var cursor_button: Button

# Monitor state
var monitor_enabled: bool = true

# UI update batching
const UPDATE_INTERVAL: float = 0.5  # Update UI every 0.5 seconds (not every frame!)
var time_since_update: float = 0.0
var cached_ui_text: String = ""  # Cache the UI text
var ui_dirty: bool = true  # Flag to batch updates

# Cached statistics
var cached_total_vertices: int = 0
var cached_total_voxels: int = 0
var cached_mesh_generating: int = 0
var cached_active_threads: int = 0
var cached_fps: int = 0
var cached_chunks_with_mesh: int = 0
var cached_chunks_dirty: int = 0

func _ready() -> void:
	# Create toggle button
	toggle_button = Button.new()
	toggle_button.text = "Monitor: ON"
	toggle_button.anchor_left = 1.0
	toggle_button.anchor_top = 0.0
	toggle_button.offset_left = -150
	toggle_button.offset_top = 10
	toggle_button.custom_minimum_size = Vector2(140, 40)
	toggle_button.pressed.connect(_on_toggle_pressed)
	add_child(toggle_button)
	
	# Create label for display
	label = Label.new()
	label.anchor_left = 0.0
	label.anchor_top = 0.0
	label.offset_left = 10
	label.offset_top = 10
	label.add_theme_font_size_override("font_size", 16)
	add_child(label)
	
	# Get reference to voxel world
	voxel_world = get_tree().root.find_child("VoxelWorld", true, false) as Node3D
	if not voxel_world:
		label.text = "ERROR: VoxelWorld not found!"
		return
	
	print("✅ Performance monitor initialized")

## Toggle monitor on/off
func _on_toggle_pressed() -> void:
	monitor_enabled = not monitor_enabled
	if monitor_enabled:
		toggle_button.text = "Monitor: ON"
		label.visible = true
		time_since_update = UPDATE_INTERVAL  # Trigger immediate update
	else:
		toggle_button.text = "Monitor: OFF"
		label.visible = false

## Update cursor button state (called from camera controller)
func _update_cursor_button() -> void:
	pass  # Button removed - P key is now handled directly in camera controller

func _process(delta: float) -> void:
	if not voxel_world or not monitor_enabled:
		return
	
	time_since_update += delta
	
	# Only update UI text every UPDATE_INTERVAL seconds
	if time_since_update >= UPDATE_INTERVAL:
		_calculate_stats()
		_build_ui_text()
		label.text = cached_ui_text  # Single batch write per interval
		time_since_update = 0.0

## Calculate all statistics (called every UPDATE_INTERVAL)
func _calculate_stats() -> void:
	cached_fps = Engine.get_frames_per_second()
	var stats = voxel_world.get_stats()
	
	# Reset counters
	cached_mesh_generating = 0
	cached_total_vertices = 0
	cached_total_voxels = 0
	cached_active_threads = 0
	cached_chunks_with_mesh = 0
	cached_chunks_dirty = 0
	
	var chunks = voxel_world.get_active_chunks()
	
	for chunk in chunks:
		if not chunk or not is_instance_valid(chunk):
			continue
		
		# Safety check: ensure chunk has the methods before calling
		if not chunk.has_method("get_cached_voxel_count"):
			continue
		
		# Use cached voxel count (avoid expensive octree traversal)
		cached_total_voxels += chunk.get_cached_voxel_count()
		
		# Use cached vertex count (avoids GPU readback)
		if chunk.has_method("get_cached_vertex_count"):
			cached_total_vertices += chunk.get_cached_vertex_count()
		
		# Count generating chunks (safe access)
		if chunk.get("is_generating_mesh"):
			cached_mesh_generating += 1
		
		# Count active threads (safe access)
		var threads = chunk.get("mesh_generation_threads")
		if threads:
			cached_active_threads += threads.size()
		
		# Track mesh status (safe access)
		if chunk.get("generated_mesh"):
			cached_chunks_with_mesh += 1
			if chunk.is_dirty:
				cached_chunks_dirty += 1

## Build UI text from cached stats (called every UPDATE_INTERVAL)
func _build_ui_text() -> void:
	var stats = voxel_world.get_stats()
	
	# Get batch renderer stats (use generic Node lookup to avoid type issues)
	var batch_renderer = voxel_world.get_node_or_null("BatchRenderer")
	var batch_count = 0
	if batch_renderer and batch_renderer.has_method("get_batch_stats"):
		var batch_stats = batch_renderer.get_batch_stats()
		batch_count = batch_stats.get("active_instances", 0)
	
	# Build entire UI string at once
	var lines: Array[String] = []
	lines.append("═══ PERFORMANCE MONITOR ═══")
	lines.append("")
	lines.append("FPS: %d" % cached_fps)
	lines.append("Chunks: %d (%d gen, %d with mesh)" % [stats["total_chunks"], cached_mesh_generating, cached_chunks_with_mesh])
	lines.append("Voxels: %d" % cached_total_voxels)
	lines.append("Est. Verts: %d" % cached_total_vertices)
	lines.append("Destroyed: %d" % stats["total_destroyed"])
	lines.append("")
	lines.append("═══ THREADS ═══")
	
	var thread_count = OS.get_processor_count()
	lines.append("Available CPUs: %d" % thread_count)
	lines.append("Active Threads: %d" % cached_active_threads)
	lines.append("")
	lines.append("═══ GPU BATCHING ═══")
	lines.append("Batched Chunks: %d" % batch_count)
	lines.append("Draw Call Opt: ENABLED")
	lines.append("")
	lines.append("═══ MEMORY ═══")
	lines.append("Voxel Mem: %.2f MB" % (cached_total_voxels * 4 / 1024.0 / 1024.0))
	lines.append("Vert Mem: %.2f MB" % (cached_total_vertices * 12 / 1024.0 / 1024.0))
	
	# Join all lines at once
	cached_ui_text = "\n".join(lines)
