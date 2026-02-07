# Simple FPS camera controller
extends Camera3D

var speed: float = 5.0
var sensitivity: float = 0.003
var velocity: Vector3 = Vector3.ZERO

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("Camera Controller Ready")
	print("WASD: Move forward/back/strafe")
	print("Space/Ctrl: Up/Down")
	print("Mouse: Look around")
	print("ESC: Release mouse")

func _process(delta: float) -> void:
	var input_dir = Vector3.ZERO
	
	if Input.is_key_pressed(KEY_W):
		input_dir.z -= 1
	if Input.is_key_pressed(KEY_S):
		input_dir.z += 1
	if Input.is_key_pressed(KEY_A):
		input_dir.x -= 1
	if Input.is_key_pressed(KEY_D):
		input_dir.x += 1
	if Input.is_key_pressed(KEY_SPACE):
		input_dir.y += 1
	if Input.is_key_pressed(KEY_CTRL):
		input_dir.y -= 1
	
	if input_dir != Vector3.ZERO:
		input_dir = input_dir.normalized()
		velocity = global_transform.basis * (input_dir * speed)
	else:
		velocity = Vector3.ZERO
	
	global_position += velocity * delta
	
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		# Toggle cursor lock with T key
		if event.keycode == KEY_T:
			if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			# Update cursor button (if monitor exists)
			var monitor = get_tree().root.get_node_or_null("PerformanceMonitor")
			if monitor and monitor.has_method("_update_cursor_button"):
				monitor._update_cursor_button()
			return
	
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * sensitivity)
		rotate_object_local(Vector3.RIGHT, -event.relative.y * sensitivity)
