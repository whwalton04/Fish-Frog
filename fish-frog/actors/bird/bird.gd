extends RigidBody3D

signal flapped

@export_group("Flight")
@export var hover_speed := 3.0
@export var boost_speed := 16.0
@export var flight_acceleration := 18.0
@export_group("Walking")
@export_range(0.1, 20.0, 0.1) var walk_speed: float = 5.0
@export_range(1.0, 100.0, 1.0) var walk_acceleration: float = 25.0
@export_range(1.0, 100.0, 1.0) var walk_braking: float = 35.0
@export var walk_turn_speed: float = deg_to_rad(360.0)
@export var maximum_walkable_slope: float = deg_to_rad(45.0)
@export_range(1.0, 20.0, 0.5) var takeoff_speed: float = 6.5

@export var show_cursor_debug: bool = true

@onready var visuals: Node3D = $Visuals
@onready var camera_pivot: Node3D = $CameraPivot

var yaw: float = 0.0
var cursor_debug_label := Label.new()
var powered_flight := false
var is_hovering: bool:
	get:
		return powered_flight and not is_grounded and not (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("boost"))
var _walking_gravity_scale: float
var is_grounded := false
var ground_normal := Vector3.UP
var ground_velocity := Vector3.ZERO
var takeoff_cooldown := 0.0
var _flap_requested := false


func _ready() -> void:
	_walking_gravity_scale = gravity_scale
	# Floor detection uses actual support contacts, not proximity to a wall.
	max_contacts_reported = maxi(max_contacts_reported, 8)
	# Keep the readout while tuning; it can be hidden in the Inspector.
	var debug_layer := CanvasLayer.new()
	add_child(debug_layer)
	debug_layer.add_child(cursor_debug_label)
	cursor_debug_label.position = Vector2(16.0, 16.0)
	cursor_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event.is_action_pressed("Flap") and not event.is_echo():
		_flap_requested = true
		get_viewport().set_input_as_handled()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var controls_active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	takeoff_cooldown = maxf(0.0, takeoff_cooldown - state.step)
	_update_ground_contact(state)
	if _flap_requested:
		_flap_requested = false
		if controls_active:
			state.linear_velocity = _perform_flap(state.linear_velocity)
	if is_grounded:
		var movement := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_backward")
		state.linear_velocity = _update_walk_velocity(state.linear_velocity, movement, state.step, controls_active)
	else:
		yaw = camera_pivot.rotation.y
		if powered_flight:
			var movement := Vector3.ZERO
			if controls_active:
				var planar := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_backward")
				movement = Vector3(planar.x, Input.get_axis("descend", "Flap"), planar.y)
			state.linear_velocity = _update_flight_velocity(state.linear_velocity, movement, state.step,
				controls_active and Input.is_action_pressed("boost"))


func _update_ground_contact(state: PhysicsDirectBodyState3D) -> void:
	var supported := false
	var best_up := cos(maximum_walkable_slope)
	ground_normal = Vector3.UP
	ground_velocity = Vector3.ZERO
	if takeoff_cooldown <= 0.0:
		for contact in range(state.get_contact_count()):
			# "Local" identifies this body's side of the contact; normals are world-space.
			var normal := state.get_contact_local_normal(contact).normalized()
			var support_velocity := state.get_contact_collider_velocity_at_position(contact)
			# Do not reattach to a floor while moving away from it after a flap.
			if normal.y >= best_up and (state.linear_velocity - support_velocity).dot(normal) <= 1.0:
				best_up = normal.y
				ground_normal = normal
				ground_velocity = support_velocity
				supported = true
	_set_grounded(supported)


func _set_grounded(value: bool) -> void:
	if is_grounded == value:
		return
	is_grounded = value
	if is_grounded:
		powered_flight = false
		gravity_scale = _walking_gravity_scale
	else:
		yaw = camera_pivot.rotation.y
		ground_normal = Vector3.UP
		ground_velocity = Vector3.ZERO


func _perform_flap(motion: Vector3) -> Vector3:
	if is_grounded:
		_set_grounded(false)
		takeoff_cooldown = 0.2
		motion.y = maxf(motion.y, 0.0) + takeoff_speed
	powered_flight = true
	gravity_scale = 0.0
	flapped.emit()
	return motion


func _update_walk_velocity(motion: Vector3, movement: Vector2, delta: float, controls_active: bool) -> Vector3:
	if not controls_active:
		movement = Vector2.ZERO
	movement = movement.limit_length(1.0)
	var camera_forward := -camera_pivot.global_basis.z
	camera_forward.y = 0.0
	camera_forward = camera_forward.normalized()
	var camera_right := camera_forward.cross(Vector3.UP)
	var direction := camera_right * movement.x - camera_forward * movement.y
	var desired := direction.slide(ground_normal).normalized() * walk_speed * movement.length()
	var relative := motion - ground_velocity
	var tangent := relative.slide(ground_normal)
	var acceleration := walk_acceleration if not movement.is_zero_approx() else walk_braking
	tangent = tangent.move_toward(desired, acceleration * delta)
	if not direction.is_zero_approx():
		var target_yaw := atan2(-direction.x, -direction.z)
		yaw = rotate_toward(yaw, target_yaw, walk_turn_speed * delta)
	return tangent + ground_normal * relative.dot(ground_normal) + ground_velocity


func _update_flight_velocity(motion: Vector3, movement: Vector3, delta: float, boosting: bool) -> Vector3:
	var target := Basis(Vector3.UP, yaw) * movement.limit_length(1.0) * hover_speed
	if boosting:
		var forward := -Basis.from_euler(Vector3(camera_pivot.rotation.x, yaw, 0.0)).z
		target = (target + forward * boost_speed).limit_length(boost_speed)
	return motion.move_toward(target, flight_acceleration * delta)


func _process(_delta: float) -> void:
	cursor_debug_label.visible = show_cursor_debug
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		cursor_debug_label.text = "Click to control the bird"
	elif is_grounded:
		cursor_debug_label.text = "Walking | WASD: move | Mouse: look | Space: take off"
	elif powered_flight:
		var mode := "Hover" if is_hovering else "Boost"
		cursor_debug_label.text = mode + " | WASD: move | Space/Ctrl: up/down | Shift: boost"
	else:
		cursor_debug_label.text = "Airborne | Space: hover"
	visuals.basis = Basis(Vector3.UP, yaw)
