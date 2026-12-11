extends Node3D
## The bird's camera (on its CameraPivot): follows the bird smoothly, orbits
## with the mouse (see orbit()), and widens the view and adds speed streaks
## and barrel distortion as the bird flies faster. On its own the bird's
## camera is the view; under a Player, the Player makes it current while the
## bird is steered in the air (see Bird.get_view_camera()). The effects only
## show while it's the view.

const SpeedStreaks = preload("res://assets/effects/speed_streaks.tscn")
const BarrelDistortion = preload("res://assets/effects/barrel_distortion.tscn")

@export_group("Speed Feedback")
@export var speed_effects_enabled: bool = true
@export_range(0.0, 200.0, 0.5) var effect_start_speed: float = 3.0
@export_range(0.0, 200.0, 0.5) var effect_full_speed: float = 25.0
@export_range(0.0, 40.0, 0.5) var maximum_fov_increase: float = 20.0
@export_range(0.0, 40.0, 0.5) var acceleration_fov_kick: float = 14.0
@export_range(0.1, 1.0, 0.05) var fov_speed_exponent: float = 0.5
@export_range(0.01, 2.0, 0.01) var fov_response_time: float = 0.12
@export_range(0.01, 2.0, 0.01) var speed_effect_response_time: float = 0.25
@export_range(0.0, 1.0, 0.01) var speed_streak_opacity: float = 0.65

@export_group("Barrel Distortion")
@export var barrel_distortion_enabled: bool = true
@export_range(0.0, 0.3, 0.005) var maximum_barrel_distortion: float = 0.15

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var base_fov: float = 75.0
var speed_intensity: float = 0.0
var speed_streaks: GPUParticles3D = SpeedStreaks.instantiate()
var barrel_distortion: ColorRect = BarrelDistortion.instantiate()


@export_group("Orbit Camera")
@export var mouse_sensitivity := 0.003
@export var follow_smoothing := 12.0
@export var height_offset := 0.12
@export var maximum_distance := 3.5

func _unhandled_input(event: InputEvent) -> void:
	# Under a Player, its camera rig handles these until this is the view.
	if _is_player_driven() and not camera.current:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				spring_arm.spring_length = maxf(0.5, spring_arm.spring_length - 0.1)
			MOUSE_BUTTON_WHEEL_DOWN:
				spring_arm.spring_length = minf(maximum_distance, spring_arm.spring_length + 0.1)
			MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Turns the view with mouse motion: yaw around the bird, pitch up and down.
func orbit(movement: Vector2) -> void:
	rotation.y -= movement.x * mouse_sensitivity
	rotation.x = clampf(rotation.x - movement.y * mouse_sensitivity, -1.35, 0.35)

func _ready() -> void:
	top_level = true
	global_position = get_parent().global_position + Vector3.UP * height_offset
	spring_arm.add_excluded_object((get_parent() as PhysicsBody3D).get_rid())
	if not _is_player_driven():
		# On its own, the bird's camera is the view.
		camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	base_fov = camera.fov
	# Native 3D streaks stream past the camera, leaving space around the bird.
	camera.add_child(speed_streaks)
	var overlay := CanvasLayer.new()
	overlay.name = "SpeedFeedback"
	overlay.layer = 0
	add_child(overlay)
	# Distort the world and its 3D streaks before drawing the debug HUD.
	overlay.add_child(barrel_distortion)
	barrel_distortion.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	var goal: Vector3 = get_parent().global_position + Vector3.UP * height_offset
	global_position = global_position.lerp(goal, 1.0 - exp(-follow_smoothing * delta))
	var accelerating := bool(get_parent().call("is_boosting")) if get_parent().has_method("is_boosting") else false
	_update_speed_effects(delta, accelerating)


func snap_to_bird() -> void:
	global_position = get_parent().global_position + Vector3.UP * height_offset
	camera.position = Vector3.ZERO
	reset_physics_interpolation()


func _is_player_driven() -> bool:
	return get_parent().has_method("is_player_driven") and get_parent().is_player_driven()


## Whether this camera is the one being looked through. Always, outside a
## viewport (as in a test).
func _is_viewed() -> bool:
	return not camera.is_inside_tree() or camera.current


func _update_speed_effects(delta: float, accelerating: bool = false) -> void:
	var in_flight := not bool(get_parent().get("is_grounded"))
	# Actual speed includes dives and coasting, rather than only the boost key.
	var speed := (get_parent() as RigidBody3D).linear_velocity.length()
	var speed_range := maxf(effect_full_speed - effect_start_speed, 0.001)
	var target := clampf((speed - effect_start_speed) / speed_range, 0.0, 1.0)
	if not speed_effects_enabled or not in_flight or not _is_viewed():
		target = 0.0
	var weight := 1.0 - exp(-delta / maxf(speed_effect_response_time, 0.001))
	speed_intensity = lerpf(speed_intensity, target, weight)
	# Reserve most widening for the throttle, with only a small speed-based tail.
	# Exponent 0.5 is a square root: strong early response, diminishing increases.
	var fov_budget := maxf(maximum_fov_increase, 0.0)
	var kick := clampf(acceleration_fov_kick, 0.0, fov_budget)
	var speed_widening := (fov_budget - kick) * pow(target, clampf(fov_speed_exponent, 0.1, 1.0))
	var throttle_widening := kick if accelerating and speed_effects_enabled and in_flight and _is_viewed() else 0.0
	var target_fov := clampf(base_fov + throttle_widening + speed_widening, 1.0, 150.0)
	var fov_weight := 1.0 - exp(-delta / maxf(fov_response_time, 0.001))
	camera.fov = lerpf(camera.fov, target_fov, fov_weight)
	speed_streaks.process_material.color = Color(1.0, 1.0, 1.0,
		speed_intensity * speed_streak_opacity)
	speed_streaks.amount_ratio = speed_intensity
	# Scale simulation speed instead of stretching the geometry into long rays.
	speed_streaks.speed_scale = clampf(speed / 25.0, 0.15, 8.0)
	speed_streaks.emitting = target > 0.001
	speed_streaks.visible = speed_intensity > 0.001
	var distortion := clampf(maximum_barrel_distortion, 0.0, 0.3) * speed_intensity
	if not barrel_distortion_enabled:
		distortion = 0.0
	barrel_distortion.material.set_shader_parameter("strength", distortion)
	barrel_distortion.visible = distortion > 0.0001
