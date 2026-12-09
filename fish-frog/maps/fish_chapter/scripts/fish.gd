
extends CharacterBody3D

# ==========================================
# MOVEMENT SETTINGS
# ==========================================

@export var swim_speed: float = 4.0
@export var acceleration: float = 3.0
@export var turn_speed: float = 2.0
@export var vertical_speed: float = 2.0

# ==========================================
# SWIMMING ANIMATION SETTINGS
# ==========================================

@export var bob_height: float = 0.06

var swim_time: float = 0.0
var current_speed: float = 0.0

@onready var visual_pivot: Node3D = $VisualPivot


@onready var rig: Skeleton3D = $"VisualPivot/fish/Fish Rig/Skeleton3D"
@onready var tail := rig.find_bone("Tail")
var tail_rest: Quaternion
var tail_axis: Vector3

func _ready() -> void:
	tail_rest = rig.get_bone_pose_rotation(tail)
	tail_axis = ((rig.global_basis * rig.get_bone_global_rest(tail).basis).inverse() * Vector3.UP).normalized()
	paint_clownfish(visual_pivot)
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING


static func paint_clownfish(model: Node3D) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"01 Body":
			part.material_override = preload("res://actors/fish/island_stripes.tres")
		else:
			var paint := ShaderMaterial.new()
			paint.shader = preload("res://assets/materials/two_tone.gdshader")
			paint.set_shader_parameter("base_color", Color("#202b2e") if "eye" in String(part.name).to_lower() else Color("#ed8134"))
			part.material_override = paint


func _physics_process(delta: float) -> void:

	# ======================================
	# 1. READ PLAYER INPUT
	# ======================================

	var forward_input = (
		Input.get_action_strength("swim_forward")
		- Input.get_action_strength("swim_backward")
	)

	var turn_input = (
		Input.get_action_strength("turn_left")
		- Input.get_action_strength("turn_right")
	)

	var vertical_input = (
		Input.get_action_strength("swim_up")
		- Input.get_action_strength("swim_down")
	)

	# ======================================
	# 2. ROTATE THE FISH
	# ======================================

	rotate_y(turn_input * turn_speed * delta)

	# ======================================
	# 3. ACCELERATE AND DECELERATE
	# ======================================

	var target_speed = forward_input * swim_speed

	current_speed = move_toward(
		current_speed,
		target_speed,
		acceleration * delta
	)

	# ======================================
	# 4. CALCULATE MOVEMENT DIRECTION
	# ======================================

	var forward_direction = -global_basis.z

	# ======================================
	# 5. APPLY VELOCITY
	# ======================================

	velocity = (
		forward_direction * current_speed
		+ Vector3.UP * vertical_input * vertical_speed
	)

	# ======================================
	# 6. MOVE THE FISH
	# ======================================

	move_and_slide()

	# ======================================
	# 7. ANIMATE THE FISH
	# ======================================

	var effort := clampf(get_real_velocity().length() / swim_speed, 0.0, 1.0)
	swim_time += delta * (2.0 + effort * 6.0)
	rig.set_bone_pose_rotation(tail, tail_rest * Quaternion(tail_axis, sin(swim_time) * (0.07 + effort * 0.46)))
	visual_pivot.position.y = sin(swim_time * 0.5) * bob_height
	visual_pivot.rotation.z = sin(swim_time * 0.5) * 0.025
