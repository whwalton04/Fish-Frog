class_name Bird
extends RigidBody3D
## A bird that walks with the crabs and can take off and fly. It's one of the
## Player's animals: the Player sets move_direction every physics tick, which
## walks it on the ground, so it goes along with the group and can be picked
## out with the arrows like any crab. It takes the active Flag and is rallied
## back onto it as they are.
##
## Steered on its own (see set_controlled()), the mount action (space) takes
## off and flaps (see flap()). In the air the bird's own chase camera takes
## over the view (see get_view_camera()): the mouse steers by cursor bias,
## and walking forward (W) speeds it up. Landing hands the view back. Its
## ability (shift) picks up or drops a prop or a crab (see BirdGrab).
##
## Lengths and speeds are set for the bird's size in its scene. The defaults
## here are for a bird about 2 m tall. Its look and motion are in its
## Visuals (see BirdAnimation), which flaps on `flapped`.

signal flapped

@export var flap_boost: float = 5.0
@export var forward_acceleration: float = 8.0
@export var braking_deceleration: float = 3.0
@export_range(0.0, 2.0, 0.01) var glide_drag: float = 0.08
@export var maximum_pitch: float = deg_to_rad(60)
@export var maximum_roll: float = deg_to_rad(45)
@export var maximum_turn_rate: float = deg_to_rad(120)
@export var maximum_pitch_rate: float = deg_to_rad(45)
@export var max_velocity: float = 200
## Horizontal speed at which turns reach their full rate (m/s). Slower, they
## turn down to a fifth of it.
@export var full_turn_speed: float = 25.0

@export_group("Walking")
@export_range(0.1, 20.0, 0.1) var walk_speed: float = 5.0
@export_range(1.0, 100.0, 1.0) var walk_acceleration: float = 25.0
@export_range(1.0, 100.0, 1.0) var walk_braking: float = 35.0
@export var walk_turn_speed: float = deg_to_rad(360.0)
@export_range(0.001, 0.02, 0.001) var ground_look_sensitivity: float = 0.003
@export var maximum_ground_look_pitch: float = deg_to_rad(60.0)
@export var maximum_walkable_slope: float = deg_to_rad(45.0)
@export_range(1.0, 20.0, 0.5) var takeoff_speed: float = 6.5
## The flight pitch a take-off starts at, whatever the view's pitch.
@export var takeoff_pitch: float = deg_to_rad(10.0)

@export_group("Cursor Steering")
@export_range(1.0, 1000.0, 1.0) var cursor_radius: float = 200.0
@export_range(0.0, 0.9, 0.01) var cursor_dead_zone: float = 0.08
@export_range(1.0, 3.0, 0.1) var cursor_response_curve: float = 1.5
@export var maximum_aim_yaw: float = deg_to_rad(25)
@export var maximum_aim_pitch: float = deg_to_rad(20)

@export_group("Response Times")
@export_range(0.01, 2.0, 0.01) var aim_response_time: float = 0.10
@export_range(0.01, 2.0, 0.01) var bank_response_time: float = 0.20
@export_range(0.01, 2.0, 0.01) var travel_response_time: float = 0.35
@export_range(0.01, 2.0, 0.01) var camera_response_time: float = 0.45

@export_group("Camera Follow")
@export_range(0.01, 0.5, 0.01) var ground_camera_follow_time: float = 0.18
@export_range(0.0, 1.5, 0.05) var ground_camera_maximum_lag: float = 0.65
@export_range(0.0, 0.3, 0.01) var ground_camera_movement_lead: float = 0.12
@export_range(0.01, 0.5, 0.01) var ground_camera_look_time: float = 0.1
@export_range(0.0, 0.95, 0.05) var camera_aim_follow: float = 0.35
@export var maximum_camera_yaw_lag: float = deg_to_rad(12)
@export var maximum_camera_pitch_lag: float = deg_to_rad(8)
@export var maximum_camera_roll: float = deg_to_rad(5)
@export var show_cursor_debug: bool = false

@onready var visuals: Node3D = $Visuals
@onready var camera_pivot: Node3D = $CameraPivot

## World space, horizontal, length 0..1 of walk_speed; set by Player. In the
## air, pointing it ahead speeds the bird up.
var move_direction := Vector3.ZERO
## Set by Player like a crab's; the bird faces the way it walks instead.
var facing_direction := Vector3.ZERO
## Whether the Player is steering this bird on its own (see set_controlled()).
var controlled := false

var yaw: float = 0.0
var pitch: float = 0.0
var roll: float = 0.0
var aim_yaw: float = 0.0
var aim_pitch: float = 0.0
var cursor_offset := Vector2.ZERO
var cursor_bias := Vector2.ZERO
var cursor_debug_label := Label.new()
var is_grounded := false
var ground_normal := Vector3.UP
var ground_velocity := Vector3.ZERO
var ground_camera_yaw := 0.0
var ground_camera_pitch := 0.0
var takeoff_cooldown := 0.0
var _flap_requested := false
var _camera_home_offset := Vector3.ZERO
var _camera_world_position := Vector3.ZERO
var _ground_camera_blend := 0.0
# Whether it took off or flapped since it last landed: falling off a ledge,
# or dropped in a rally, isn't flying.
var _flown := false
# Where drop_at() puts the bird at the next physics step, if anywhere.
var _drop_to: Variant = null


func _ready() -> void:
	# Floor detection uses actual support contacts, not proximity to a wall.
	max_contacts_reported = maxi(max_contacts_reported, 8)
	# The body never turns (rotation is locked); the visuals show the heading.
	# Start upright, facing the way it was placed.
	var forward := -global_basis.z
	if Vector2(forward.x, forward.z).length_squared() > 1e-6:
		yaw = atan2(-forward.x, -forward.z)
	global_basis = Basis.IDENTITY
	ground_camera_yaw = yaw
	camera_pivot.rotation.y = yaw
	_camera_home_offset = camera_pivot.position
	_camera_world_position = camera_pivot.global_position
	# Keep the readout while tuning; it can be shown in the Inspector.
	var debug_layer := CanvasLayer.new()
	add_child(debug_layer)
	debug_layer.add_child(cursor_debug_label)
	cursor_debug_label.position = Vector2(16.0, 16.0)
	cursor_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _unhandled_input(event: InputEvent) -> void:
	# On the ground the Player's camera rig has the mouse; in the air, while
	# steered, it steers.
	if event is InputEventMouseMotion and controlled and is_flying() \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_cursor_motion(event.screen_relative)
		get_viewport().set_input_as_handled()


## Called by Player when it starts or stops steering this bird on its own.
## Let go in the air, it stops steering and glides down.
func set_controlled(value: bool) -> void:
	controlled = value
	cursor_offset = Vector2.ZERO
	cursor_bias = Vector2.ZERO


## Takes off from the ground, or flaps for height in the air; at the next
## physics step. Called by Player for the mount action.
func flap() -> void:
	_flap_requested = true


## Picks up the nearest prop or crab in reach, or drops the one held (see
## BirdGrab).
## Called by Player for the ability action.
func use_ability() -> void:
	var grabber := _grabber()
	if grabber:
		grabber.toggle()


## Where the ability arrow goes: over the prop a grab would take. Null when
## holding one or with none in reach.
func get_ability_marker() -> Variant:
	var grabber := _grabber()
	if not grabber or grabber.is_holding():
		return null
	var target := grabber.find_grab_target()
	if not target:
		return null
	if target.has_method("get_top"):
		return target.get_top()
	# Over an animal's back, as the mount arrow is.
	return target.global_position + Vector3.UP * 0.12


## Lets go of whatever it holds. Grabbable.reset() calls this on its carrier.
func release() -> void:
	var grabber := _grabber()
	if grabber:
		grabber.release()


## Whether it's in the air having taken off or flapped since it landed.
func is_flying() -> bool:
	return _flown and not is_grounded


## The camera to look through: the bird's chase camera while it's steered
## and flying, otherwise null for the Player's own.
func get_view_camera() -> Camera3D:
	if controlled and is_flying():
		return camera_pivot.get_node_or_null("SpringArm3D/Camera3D") as Camera3D
	return null


func get_controls_hint() -> String:
	if not is_flying():
		return "Bird\nSpace  take off\nShift  pick up / drop a box or crab"
	return "Bird (flying)\nMouse  steer\nW  speed up\nSpace  flap\nShift  pick up / drop a box or crab"


## Puts the bird at `at`, still and in the air, letting go of what it holds,
## so it falls and lands from there. Used by the Player's rally.
func drop_at(at: Vector3) -> void:
	release()
	_drop_to = at
	global_position = at
	linear_velocity = Vector3.ZERO
	move_direction = Vector3.ZERO
	_flap_requested = false
	_set_grounded(false)
	_flown = false


func _grabber() -> BirdGrab:
	return get_node_or_null("Grabber") as BirdGrab


func _apply_cursor_motion(movement: Vector2) -> void:
	if is_grounded:
		ground_camera_yaw = wrapf(ground_camera_yaw - movement.x * ground_look_sensitivity, -PI, PI)
		ground_camera_pitch = clampf(ground_camera_pitch - movement.y * ground_look_sensitivity,
			-maximum_ground_look_pitch, maximum_ground_look_pitch)
		return
	var radius := maxf(cursor_radius, 1.0)
	cursor_offset = (cursor_offset + movement).limit_length(radius)
	cursor_bias = _get_cursor_bias()


func _get_cursor_bias() -> Vector2:
	var input := (cursor_offset / maxf(cursor_radius, 1.0)).limit_length(1.0)
	var strength := input.length()
	var dead_zone := clampf(cursor_dead_zone, 0.0, 0.9)
	if strength <= dead_zone:
		return Vector2.ZERO
	# Remap outside the dead zone, retaining precision near the center.
	var remapped := (strength - dead_zone) / (1.0 - dead_zone)
	return input.normalized() * pow(remapped, cursor_response_curve)


func _response_weight(delta: float, response_time: float) -> float:
	return 1.0 - exp(-delta / maxf(response_time, 0.001))


func _update_steering(delta: float, controls_active: bool = true) -> void:
	var horizontal_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var speed_fraction := clampf(
		horizontal_speed / maxf(full_turn_speed, 0.001),
		0.0, 1.0
	)
	var turn_multiplier := lerpf(0.2, 1.0, speed_fraction)
	cursor_bias = _get_cursor_bias() if controls_active else Vector2.ZERO
	var aim_weight := _response_weight(delta, aim_response_time)
	aim_yaw = lerp_angle(aim_yaw, -cursor_bias.x * maximum_aim_yaw, aim_weight)
	aim_pitch = lerp_angle(aim_pitch, -cursor_bias.y * maximum_aim_pitch, aim_weight)

	# Right input lowers the right wing (negative local Z rotation).
	roll = lerp_angle(roll, -cursor_bias.x * maximum_roll,
		_response_weight(delta, bank_response_time))
	# Bank leads the turn. A held bias keeps changing heading indefinitely.
	yaw = wrapf(yaw + roll / maxf(maximum_roll, 0.001) * maximum_turn_rate * turn_multiplier * delta, -PI, PI)
	pitch = clampf(pitch - cursor_bias.y * maximum_pitch_rate * delta, -maximum_pitch, maximum_pitch)


func _steer_velocity(motion: Vector3, forward: Vector3, delta: float) -> Vector3:
	var speed := motion.length()
	if speed < 0.001:
		return motion
	var direction := motion / speed
	var axis := direction.cross(forward)
	var angle := direction.angle_to(forward)
	if angle < 0.00001:
		return motion
	# An opposite direction has no cross-product axis; choose a stable one.
	if axis.length_squared() < 0.000001:
		axis = direction.cross(Vector3.UP)
		if axis.length_squared() < 0.000001:
			axis = direction.cross(Vector3.RIGHT)
	return direction.rotated(axis.normalized(), angle *
		_response_weight(delta, travel_response_time)) * speed


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _drop_to != null:
		# Set here as well, as the engine may drop a transform set outside its step.
		state.transform = Transform3D(Basis.IDENTITY, _drop_to)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_drop_to = null
	# Like the crabs, it takes the keys with the mouse free too; only mouse
	# steering needs it captured (see _unhandled_input()).
	var controls_active := controlled
	var flight_active := controls_active and _flown
	takeoff_cooldown = maxf(0.0, takeoff_cooldown - state.step)
	_update_ground_contact(state)
	if _flap_requested:
		_flap_requested = false
		if controls_active:
			if is_grounded:
				_take_off_heading()
			state.linear_velocity = _perform_flap(state.linear_velocity)
	if is_grounded:
		state.linear_velocity = _walk_velocity(state.linear_velocity, move_direction, state.step)
		# Walking off a ledge goes on the way it was walking, level.
		ground_camera_yaw = yaw
		ground_camera_pitch = 0.0
	else:
		_update_steering(state.step, flight_active)
		state.linear_velocity = _update_flight_velocity(state.linear_velocity, state.step,
			flight_active, flight_active and _wants_speed())


## Points a take-off the way the view looks, level but for takeoff_pitch,
## so the flight camera picks up from where the Player's left off.
func _take_off_heading() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var view := -cam.global_basis.z
		if Vector2(view.x, view.z).length_squared() > 1e-6:
			ground_camera_yaw = atan2(-view.x, -view.z)
	ground_camera_pitch = takeoff_pitch
	# Take-off launches from the chase camera's visible view (see _set_grounded()).
	camera_pivot.rotation = Vector3(ground_camera_pitch, ground_camera_yaw, 0.0)


## Whether move_direction points the way the bird flies.
func _wants_speed() -> bool:
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return move_direction.dot(ahead) > 0.5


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
	# Both transitions clear steering input so mouse look cannot become a turn.
	cursor_offset = Vector2.ZERO
	cursor_bias = Vector2.ZERO
	aim_yaw = 0.0
	aim_pitch = 0.0
	pitch = 0.0
	roll = 0.0
	if is_grounded:
		_flown = false
		ground_camera_yaw = camera_pivot.rotation.y
		ground_camera_pitch = clampf(camera_pivot.rotation.x,
			-maximum_ground_look_pitch, maximum_ground_look_pitch)
	else:
		# Ground look has easing, so its target can still be ahead of what the
		# player sees. Launch from the visible view to avoid a flight-camera snap.
		yaw = camera_pivot.rotation.y
		pitch = clampf(camera_pivot.rotation.x, -maximum_pitch, maximum_pitch)
		ground_normal = Vector3.UP
		ground_velocity = Vector3.ZERO


func _perform_flap(motion: Vector3) -> Vector3:
	_flown = true
	if is_grounded:
		_set_grounded(false)
		takeoff_cooldown = 0.2
		motion.y = maxf(motion.y, 0.0) + takeoff_speed
	else:
		motion.y += flap_boost
	flapped.emit()
	return motion


## Walking from a stick-style input relative to the chase camera as seen:
## x right, y back. Ignored while controls aren't active.
func _update_walk_velocity(motion: Vector3, movement: Vector2, delta: float, controls_active: bool) -> Vector3:
	if not controls_active:
		movement = Vector2.ZERO
	movement = movement.limit_length(1.0)
	var camera_forward := -camera_pivot.global_basis.z
	camera_forward.y = 0.0
	camera_forward = camera_forward.normalized()
	var camera_right := camera_forward.cross(Vector3.UP)
	var direction := camera_right * movement.x - camera_forward * movement.y
	return _walk_velocity(motion, direction, delta)


## Walking toward `wish`: world space, horizontal, length 0..1 of walk_speed.
## Turns the bird to face it, follows the slope underfoot and rides along
## with whatever it stands on.
func _walk_velocity(motion: Vector3, wish: Vector3, delta: float) -> Vector3:
	var amount := minf(wish.length(), 1.0)
	var desired := wish.slide(ground_normal).normalized() * walk_speed * amount
	var relative := motion - ground_velocity
	var tangent := relative.slide(ground_normal)
	var acceleration := walk_acceleration if amount > 0.001 else walk_braking
	tangent = tangent.move_toward(desired, acceleration * delta)
	if amount > 0.001:
		var target_yaw := atan2(-wish.x, -wish.z)
		yaw = rotate_toward(yaw, target_yaw, walk_turn_speed * delta)
	return tangent + ground_normal * relative.dot(ground_normal) + ground_velocity


func _update_flight_velocity(motion: Vector3, delta: float, controls_active: bool, accelerating: bool) -> Vector3:
	if controls_active:
		var forward := -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z
		if accelerating:
			motion += forward * forward_acceleration * delta
		# Redirect existing momentum even when the accelerate button is released.
		motion = _steer_velocity(motion, forward, delta)
		if not accelerating:
			# Glide with gentle drag instead of actively braking to a stop.
			var retention := exp(-glide_drag * delta)
			motion.x *= retention
			motion.z *= retention
	else:
		# Without control, horizontal motion brakes and the bird comes down.
		var horizontal := Vector3(motion.x, 0.0, motion.z)
		horizontal = horizontal.move_toward(Vector3.ZERO, braking_deceleration * delta)
		motion.x = horizontal.x
		motion.z = horizontal.z
	return motion.limit_length(max_velocity)


func _limited_camera_angle(current: float, target: float, delta: float, limit: float, response_time: float = -1.0) -> float:
	var response := camera_response_time if response_time < 0.0 else response_time
	var followed := lerp_angle(current, target, _response_weight(delta, response))
	var gap := wrapf(target - followed, -PI, PI)
	return target - clampf(gap, -maxf(limit, 0.0), maxf(limit, 0.0))


func _update_camera(delta: float) -> void:
	_update_camera_position(delta)
	if is_grounded:
		# Mouse look orbits independently from the bird's walking direction.
		camera_pivot.rotation = Vector3(
			_limited_camera_angle(camera_pivot.rotation.x, ground_camera_pitch, delta, deg_to_rad(15.0), ground_camera_look_time),
			_limited_camera_angle(camera_pivot.rotation.y, ground_camera_yaw, delta, deg_to_rad(25.0), ground_camera_look_time),
			lerp_angle(camera_pivot.rotation.z, 0.0, _response_weight(delta, 0.1)))
		return
	# Use the commanded heading at every speed. Velocity already lags during
	# turns; following it here would add that lag to the camera's own smoothing.
	var target_yaw := yaw
	var target_pitch := pitch
	# Follow a fraction of the bird's mouse aim, keeping its turn visible.
	var aim_follow := clampf(camera_aim_follow, 0.0, 0.95)
	target_yaw += aim_yaw * aim_follow
	target_pitch += aim_pitch * aim_follow
	var camera_rotation := camera_pivot.rotation
	camera_rotation.y = _limited_camera_angle(camera_rotation.y, target_yaw, delta, maximum_camera_yaw_lag)
	camera_rotation.x = _limited_camera_angle(camera_rotation.x, target_pitch, delta, maximum_camera_pitch_lag)
	var target_roll := roll / maxf(maximum_roll, 0.001) * maximum_camera_roll
	camera_rotation.z = lerp_angle(camera_rotation.z, target_roll, _response_weight(delta, camera_response_time))
	camera_pivot.rotation = camera_rotation


func _update_camera_position(delta: float) -> void:
	_ground_camera_blend = move_toward(_ground_camera_blend, 1.0 if is_grounded else 0.0, delta / .2)
	var movement := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	var lead := (movement * ground_camera_movement_lead).limit_length(ground_camera_maximum_lag * .46) * _ground_camera_blend
	var target := to_global(_camera_home_offset) + lead
	if _ground_camera_blend <= 0.0:
		_camera_world_position = target
	else:
		var response := ground_camera_follow_time * _ground_camera_blend
		_camera_world_position = _camera_world_position.lerp(target, _response_weight(delta, response))
		_camera_world_position = target + (_camera_world_position - target).limit_length(ground_camera_maximum_lag * _ground_camera_blend)
	# Retain a world-space follow position even though the pivot is a child of
	# the moving bird; inheriting the parent's translation would cancel lag.
	camera_pivot.global_position = _camera_world_position


func _process(delta: float) -> void:
	cursor_debug_label.visible = show_cursor_debug
	cursor_debug_label.text = "Walking" if is_grounded else \
		"Flying | Cursor bias: (%.2f, %.2f) | strength: %.2f" % [cursor_bias.x, cursor_bias.y, cursor_bias.length()]
	# Aim and bank are local offsets, independent of the accumulated heading.
	visuals.basis = Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Basis.from_euler(Vector3(aim_pitch, aim_yaw, roll))
	_update_camera(delta)
