extends CharacterBody3D
class_name Player

# Movement
@export var walk_speed: float = 5.0
@export var jump_force: float = 5.0
@export var gravity: float = 9.8

# Camera/Look
@export var mouse_sensitivity: float = 0.003
@export var max_look_angle: float = 89.0  # Clamp vertical look

var neck: Node3D
var camera: Camera3D

# Physics
var current_velocity: Vector3 = Vector3.ZERO
var is_jumping: bool = false

func _ready() -> void:
	# Get references to child nodes
	neck = get_node_or_null("Neck")
	camera = get_node_or_null("Neck/SpringArm3D/Camera3D")
	
	if neck == null or camera == null:
		push_error("Player: Missing Neck or Camera nodes! Check scene hierarchy.")
		return
	
	# Capture mouse
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	print("✅ Player initialized at position: %s" % global_position)

func _physics_process(delta: float) -> void:
	# Handle input
	_handle_movement(delta)
	_handle_jump(delta)
	_apply_gravity(delta)
	
	# Move the character
	velocity = current_velocity
	move_and_slide()

func _input(event: InputEvent) -> void:
	# Mouse look
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_handle_mouse_look(event as InputEventMouseMotion)
	
	# Toggle mouse capture
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

## Handle WASD movement relative to camera direction
func _handle_movement(delta: float) -> void:
	var input_dir = Vector3.ZERO
	
	# Get input using key events directly
	if Input.is_key_pressed(KEY_W):  # W - forward
		input_dir += -global_transform.basis.z
	if Input.is_key_pressed(KEY_S):  # S - backward
		input_dir -= -global_transform.basis.z
	if Input.is_key_pressed(KEY_D):  # D - right
		input_dir += global_transform.basis.x
	if Input.is_key_pressed(KEY_A):  # A - left
		input_dir -= global_transform.basis.x
	
	# Normalize and apply speed
	if input_dir.length() > 0:
		input_dir = input_dir.normalized()
		# Zero out Y component (don't move up/down with WASD)
		input_dir.y = 0
		input_dir = input_dir.normalized()
	
	# Apply movement to horizontal velocity
	current_velocity.x = input_dir.x * walk_speed
	current_velocity.z = input_dir.z * walk_speed

## Handle jumping
func _handle_jump(delta: float) -> void:
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():  # Space
		current_velocity.y = jump_force
		is_jumping = true

## Apply gravity
func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		current_velocity.y -= gravity * delta
	else:
		# Clamp to small negative value to keep grounded
		if current_velocity.y < 0:
			current_velocity.y = -0.1

## Handle mouse look (horizontal and vertical)
func _handle_mouse_look(event: InputEventMouseMotion) -> void:
	# Horizontal rotation (rotate player body)
	var horizontal_angle = -event.relative.x * mouse_sensitivity
	rotate_y(deg_to_rad(horizontal_angle))
	
	# Vertical rotation (rotate neck/camera)
	var vertical_angle = -event.relative.y * mouse_sensitivity
	if neck:
		var current_angle = neck.rotation.x
		var new_angle = current_angle + deg_to_rad(vertical_angle)
		
		# Clamp vertical look angle
		new_angle = clamp(new_angle, deg_to_rad(-max_look_angle), deg_to_rad(max_look_angle))
		neck.rotation.x = new_angle
