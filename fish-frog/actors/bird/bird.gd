class_name Bird
extends RigidBody3D
## A bird that walks, takes off, hovers and boosts. It runs either way:
##
## - Under a Player (see is_player_driven()), it's one of the Player's
##   animals: the Player sets move_direction every physics tick, which walks
##   it with the group, and it can be picked out with the arrows like any
##   crab. It takes the active Flag and is rallied back onto it as they are.
##   Steered on its own (see set_controlled()), the mount action (space)
##   takes off (see flap()), and in the air its own camera takes over the
##   view (see get_view_camera()) until it lands. Let go of in the air, it
##   sinks down and lands. Its ability (shift) picks up or drops a prop or
##   a crab (see BirdGrab).
## - Outside a Player in a scene that has one, it waits like a loose crab:
##   no keys, it lands if in the air, and it joins the group (it's in the
##   `animals` group) when one of them comes near.
## - In a scene with no Player at all, it reads the keys itself while the
##   mouse is captured: WASD walk, Flap (space) takes off, and its camera is
##   the view.
##
## In the air it hovers (powered_flight): WASD moves it relative to the
## view, Flap / descend (space / ctrl) hold to climb or sink, and the mouse
## orbits the camera. Holding boost (right mouse button) flies fast ahead
## instead, steered by the mouse's cursor bias, until it's let go.
##
## Lengths and speeds are set for the bird's size in its scene. The defaults
## here are for a bird about 2 m tall. Its look and motion are in its
## Visuals (see BirdAnimation), which beats its wings while it hovers.

signal flapped

@export_group("Flight")
@export var hover_speed := 3.0
@export var boost_speed := 16.0
@export var flight_acceleration := 18.0
## How fast it sinks when the Player lets go of it in the air (m/s).
@export var unsteered_sink_speed := 1.5
@export_group("Glide Steering")
@export var maximum_pitch := deg_to_rad(60)
@export var maximum_roll := deg_to_rad(45)
@export var maximum_turn_rate := deg_to_rad(120)
@export var maximum_pitch_rate := deg_to_rad(45)
## Horizontal speed at which boosted turns reach their full rate (m/s).
## Slower, they turn down to a fifth of it.
@export var full_turn_speed := 25.0
@export_range(1.0, 1000.0) var cursor_radius := 200.0
@export_range(0.0, 0.9) var cursor_dead_zone := 0.08
@export_range(1.0, 3.0) var cursor_response_curve := 1.5
@export var maximum_aim_yaw := deg_to_rad(25)
@export var maximum_aim_pitch := deg_to_rad(20)
@export_range(0.01, 2.0, 0.01) var aim_response_time := 0.10
@export_range(0.01, 2.0, 0.01) var bank_response_time := 0.20
@export_group("Glide Camera")
@export_range(0.01, 2.0, 0.01) var camera_response_time := 0.45
@export_range(0.0, 0.95) var camera_aim_follow := 0.35
@export var maximum_camera_yaw_lag := deg_to_rad(12)
@export var maximum_camera_pitch_lag := deg_to_rad(8)
@export var maximum_camera_roll := deg_to_rad(5)
@export_group("Walking")
@export_range(0.1, 20.0, 0.1) var walk_speed: float = 5.0
@export_range(1.0, 100.0, 1.0) var walk_acceleration: float = 25.0
@export_range(1.0, 100.0, 1.0) var walk_braking: float = 35.0
@export var walk_turn_speed: float = deg_to_rad(360.0)
@export var maximum_walkable_slope: float = deg_to_rad(45.0)
@export_range(1.0, 20.0, 0.5) var takeoff_speed: float = 6.5

## The controls readout in the top left. Only shown on its own; under a
## Player, the Player's ControlsHud shows get_controls_hint() instead.
@export var show_cursor_debug: bool = true

@onready var visuals: Node3D = $Visuals
@onready var camera_pivot: Node3D = $CameraPivot

## World space, horizontal, length 0..1 of walk_speed; set by Player. In the
## air, it's the way the bird hovers.
var move_direction := Vector3.ZERO
## Set by Player like a crab's; the bird faces the way it walks instead.
var facing_direction := Vector3.ZERO
## Whether its keys are live: set by the Player (see set_controlled()), or
## always on its own.
var controlled := false

var yaw: float = 0.0
var pitch := 0.0
var roll := 0.0
var aim_yaw := 0.0
var aim_pitch := 0.0
var cursor_offset := Vector2.ZERO
var _gliding := false
var cursor_debug_label := Label.new()
## In the air having taken off or flapped since it last landed: gravity is
## off and it holds its height. Falling off a ledge, or dropped in a rally,
## isn't flying.
var powered_flight := false
var is_hovering: bool:
	get:
		return powered_flight and not is_grounded and not _gliding
var _walking_gravity_scale: float
var is_grounded := false
var _last_water_contact := -10
var ground_normal := Vector3.UP
var ground_velocity := Vector3.ZERO
var takeoff_cooldown := 0.0
var _flap_requested := false
# Where drop_at() puts the bird at the next physics step, if anywhere.
var _drop_to: Variant = null
# Whether there's a Player anywhere in the tree; looked up once, when first
# needed (see is_player_driven()).
var _scene_has_player: Variant = null


func _ready() -> void:
	_walking_gravity_scale = gravity_scale
	if not is_player_driven():
		controlled = true
	# Floor detection uses actual support contacts, not proximity to a wall.
	max_contacts_reported = maxi(max_contacts_reported, 8)
	# The body never turns (rotation is locked); the visuals show the heading.
	# Start upright, facing the way it was placed.
	var forward := -global_basis.z
	if Vector2(forward.x, forward.z).length_squared() > 1e-6:
		yaw = atan2(-forward.x, -forward.z)
	global_basis = Basis.IDENTITY
	camera_pivot.rotation.y = yaw
	# Keep the readout while tuning; it can be hidden in the Inspector.
	var debug_layer := CanvasLayer.new()
	add_child(debug_layer)
	debug_layer.add_child(cursor_debug_label)
	cursor_debug_label.position = Vector2(16.0, 16.0)
	cursor_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Whether a Player steers it (it's one of the Player's animals) or may
## (it's loose in a scene with a Player, waiting to join), rather than it
## reading the keys itself.
func is_player_driven() -> bool:
	if get_parent() is Player:
		return true
	if _scene_has_player == null:
		# Asked first by the camera pivot's _ready(), before this one's.
		_scene_has_player = false
		if is_inside_tree():
			for node in get_tree().root.find_children("*", "Node3D", true, false):
				if node is Player:
					_scene_has_player = true
					break
	return _scene_has_player


func _unhandled_input(event: InputEvent) -> void:
	if not controlled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		if _gliding:
			cursor_offset = (cursor_offset + event.screen_relative).limit_length(cursor_radius)
			get_viewport().set_input_as_handled()
		elif _is_viewed():
			# Under a Player, the mouse is the camera rig's until the bird's
			# own camera is the view.
			camera_pivot.orbit(event.relative)
			get_viewport().set_input_as_handled()
	elif not is_player_driven() and event.is_action_pressed("Flap") and not event.is_echo():
		# Under a Player, its mount action calls flap() instead.
		_flap_requested = true
		get_viewport().set_input_as_handled()


## Called by Player when it starts or stops steering this bird on its own.
## Let go in the air, it sinks down and lands.
func set_controlled(value: bool) -> void:
	controlled = value
	cursor_offset = Vector2.ZERO


## Takes off from the ground, or starts hovering if falling; at the next
## physics step. Called by Player for the mount action.
func flap() -> void:
	_flap_requested = true


func touch_water() -> void:
	_last_water_contact = Engine.get_physics_frames()


func touching_water() -> bool:
	# The water sample and body integration can run on adjacent physics ticks.
	return Engine.get_physics_frames() - _last_water_contact <= 1


## Picks up the nearest prop or crab in reach, or drops the one held (see
## BirdGrab).
## Called by Player for the ability action.
func use_ability() -> void:
	var grabber := _grabber()
	if grabber:
		grabber.toggle()


## Where the ability arrow goes: over the prop a grab would take. Null when
## holding one, with none in reach, or while it can't grab.
func get_ability_marker() -> Variant:
	var grabber := _grabber()
	if not grabber or grabber.is_holding() or not grabber.can_grab():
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
	return powered_flight and not is_grounded


## Whether it's flying fast with boost held, steered by the mouse.
func is_boosting() -> bool:
	return _gliding


## The camera to look through: the bird's own while it's steered and
## flying, otherwise null for the Player's.
func get_view_camera() -> Camera3D:
	if controlled and is_flying():
		return camera_pivot.camera
	return null


func get_controls_hint() -> String:
	if touching_water():
		return "Bird (walking)\nWASD  move\nReach dry ground to take off"
	if not is_flying():
		return "Bird\nSpace  take off\nShift  pick up / drop a box or crab"
	return "Bird (flying)\nWASD  move\nSpace / Ctrl  up / down\nRight mouse  hold to boost, mouse steers" \
		+ "\nShift  pick up / drop a box or crab"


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
	powered_flight = false
	gravity_scale = _walking_gravity_scale


func _grabber() -> BirdGrab:
	return get_node_or_null("Grabber") as BirdGrab


## Whether its camera is the one being looked through.
func _is_viewed() -> bool:
	var camera: Camera3D = camera_pivot.camera
	return camera.is_inside_tree() and camera.current


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _drop_to != null:
		# Set here as well, as the engine may drop a transform set outside its step.
		state.transform = Transform3D(Basis.IDENTITY, _drop_to)
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_drop_to = null
	# Under a Player it takes the keys with the mouse free too, like the
	# crabs; only mouse steering needs it captured (see _unhandled_input()).
	var controls_active := controlled and (is_player_driven() \
		or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	takeoff_cooldown = maxf(0.0, takeoff_cooldown - state.step)
	var wet := touching_water()
	_update_ground_contact(state, wet)
	if _flap_requested:
		_flap_requested = false
		if controls_active and not wet:
			if is_grounded and is_player_driven():
				_take_off_heading()
			state.linear_velocity = _perform_flap(state.linear_velocity)
	var boosting := powered_flight and not is_grounded and controls_active and Input.is_action_pressed("boost")
	if boosting:
		if not _gliding:
			yaw = camera_pivot.rotation.y
			pitch = clampf(camera_pivot.rotation.x, -maximum_pitch, maximum_pitch)
		_update_glide_steering(state.step)
	else:
		cursor_offset = Vector2.ZERO
		var weight := 1.0 - exp(-state.step / bank_response_time)
		pitch = lerpf(pitch, 0.0, weight)
		roll = lerpf(roll, 0.0, weight)
		aim_yaw = lerpf(aim_yaw, 0.0, weight)
		aim_pitch = lerpf(aim_pitch, 0.0, weight)
	_gliding = boosting
	if is_grounded:
		if is_player_driven():
			state.linear_velocity = _walk_velocity(state.linear_velocity, move_direction, state.step)
		else:
			var movement := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_backward")
			state.linear_velocity = _update_walk_velocity(state.linear_velocity, movement, state.step, controls_active)
	else:
		if not boosting and (controls_active or not is_player_driven()):
			yaw = camera_pivot.rotation.y
		if powered_flight:
			var movement := Vector3.ZERO
			if controls_active:
				# Under a Player, space is its mount action (on the same key).
				var vertical := Input.get_axis("descend", "mount" if is_player_driven() else "Flap")
				if is_player_driven():
					# move_direction is world space; hover moves are the bird's own.
					var local := Basis(Vector3.UP, yaw).inverse() * move_direction
					movement = Vector3(local.x, vertical, local.z)
				else:
					var planar := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_backward")
					movement = Vector3(planar.x, vertical, planar.y)
			elif is_player_driven():
				# Let go of in the air: it sinks down and lands.
				movement = Vector3.DOWN * unsteered_sink_speed / maxf(hover_speed, 0.001)
			state.linear_velocity = _update_flight_velocity(state.linear_velocity, movement, state.step, boosting)


## Points a take-off the way the Player's view looks, so the bird's camera
## picks up from where the Player's left off.
func _take_off_heading() -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam or cam == camera_pivot.camera:
		return
	var view := -cam.global_basis.z
	if Vector2(view.x, view.z).length_squared() > 1e-6:
		camera_pivot.rotation.y = atan2(-view.x, -view.z)
	camera_pivot.rotation.x = clampf(asin(clampf(view.y, -1.0, 1.0)), -1.35, 0.35)
	camera_pivot.rotation.z = 0.0


func _update_glide_steering(delta: float) -> void:
	var stick := cursor_offset / cursor_radius
	var strength := clampf((stick.length() - cursor_dead_zone) / (1.0 - cursor_dead_zone), 0.0, 1.0)
	var bias := stick.normalized() * pow(strength, cursor_response_curve)
	var aim_weight := 1.0 - exp(-delta / aim_response_time)
	aim_yaw = lerp_angle(aim_yaw, -bias.x * maximum_aim_yaw, aim_weight)
	aim_pitch = lerp_angle(aim_pitch, -bias.y * maximum_aim_pitch, aim_weight)
	roll = lerp_angle(roll, -bias.x * maximum_roll, 1.0 - exp(-delta / bank_response_time))
	# The bank leads the heading; sustained mouse bias keeps the bird turning.
	var horizontal_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var turn_scale := lerpf(0.2, 1.0, clampf(horizontal_speed / maxf(full_turn_speed, 0.001), 0.0, 1.0))
	yaw = wrapf(yaw + roll / maxf(maximum_roll, 0.001) * maximum_turn_rate * turn_scale * delta, -PI, PI)
	pitch = clampf(pitch - bias.y * maximum_pitch_rate * delta, -maximum_pitch, maximum_pitch)


func _update_ground_contact(state: PhysicsDirectBodyState3D, wet: bool) -> void:
	var supported := wet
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
		if controlled:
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


## Walking from a stick-style input relative to the camera as seen: x
## right, y back. Ignored while controls aren't active.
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


## Hovering toward `movement`, in the bird's heading frame (x right, y up,
## z back; length 0..1 of hover_speed), or flying ahead at boost_speed.
func _update_flight_velocity(motion: Vector3, movement: Vector3, delta: float, boosting: bool) -> Vector3:
	var target := Basis(Vector3.UP, yaw) * movement.limit_length(1.0) * hover_speed
	if boosting:
		var forward := -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z
		target = (target + forward * boost_speed).limit_length(boost_speed)
	return motion.move_toward(target, flight_acceleration * delta)


func _glide_camera_angle(current: float, target: float, weight: float, limit: float) -> float:
	var followed := lerp_angle(current, target, weight)
	return target - clampf(angle_difference(followed, target), -limit, limit)


func _process(delta: float) -> void:
	cursor_debug_label.visible = show_cursor_debug and not is_player_driven()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		cursor_debug_label.text = "Click to control the bird"
	elif touching_water():
		cursor_debug_label.text = "Walking | WASD: move | Reach dry ground to take off"
	elif is_grounded:
		cursor_debug_label.text = "Walking | WASD: move | Mouse: look | Space: take off"
	elif powered_flight:
		var mode := "Hover" if is_hovering else "Boost"
		cursor_debug_label.text = mode + " | WASD: move | Space/Ctrl: up/down | Right mouse: boost"
	else:
		cursor_debug_label.text = "Airborne | Space: hover"
	visuals.basis = Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Basis.from_euler(Vector3(aim_pitch, aim_yaw, roll))
	if is_player_driven() and not _is_viewed():
		# Out of view, the camera keeps behind the bird, ready for a take-off.
		camera_pivot.rotation = Vector3(camera_pivot.rotation.x, yaw, 0.0)
		return
	var weight := 1.0 - exp(-delta / camera_response_time)
	var view := camera_pivot.rotation
	var target_roll := 0.0
	if _gliding:
		view.y = _glide_camera_angle(view.y, yaw + aim_yaw * camera_aim_follow, weight, maximum_camera_yaw_lag)
		view.x = _glide_camera_angle(view.x, pitch + aim_pitch * camera_aim_follow, weight, maximum_camera_pitch_lag)
		target_roll = roll / maxf(maximum_roll, 0.001) * maximum_camera_roll
	view.z = lerp_angle(view.z, target_roll, weight)
	camera_pivot.rotation = view
