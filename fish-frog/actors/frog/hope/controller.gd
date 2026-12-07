extends CharacterBody3D

@export var movement_speed: float = 0.45
@export_range(0.1, 15.0) var small_hop_height := 0.11
@export_range(0.1, 15.0) var big_jump_height := 0.5
@export_range(1.0, 60.0) var gravity := 1.9
@export_range(1.0, 100.0) var acceleration := 3.8
@export var turn_speed: float = 10.0
@export var camera_distance: float = 1.65
@export var camera_follow_speed: float = 6.0
@export var orbit_sensitivity: float = 0.005
@export var max_orbit_yaw_degrees: float = 80.0

@onready var visual: Node3D = $Visual
@onready var animation_player: AnimationPlayer = visual.find_child("AnimationPlayer", true, false)
@onready var camera: Camera3D = get_node_or_null("Camera3D")

var big_jump_pending := false
var in_big_jump := false
var ground_height := 0.0
@onready var spawn_position := global_position
var orbiting := false
var orbit_mouse_button := 0
var camera_yaw := 0.0
var camera_pitch := 0.35


func _ready() -> void:
	camera_pitch = deg_to_rad(25.0)
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	_make_small_hop_clip()
	ground_height = global_position.y
	if camera:
		camera.top_level = true
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = 65.0
		camera.global_position = _camera_goal()
		camera.look_at(_focus())


var enabled := false
var waiting_for_release := false
var last_surface: Node3D
var fall_requested := false
var camera_hidden: Array[MeshInstance3D] = []

func _unhandled_input(event: InputEvent) -> void:
	if not enabled: return
	if event is InputEventKey and event.physical_keycode == KEY_SPACE:
		if event.pressed and not event.echo and not in_big_jump:
			big_jump_pending = true
	elif event is InputEventPanGesture:
		_orbit(event.delta * 0.07)
	elif event is InputEventMouseButton:
		# Two-finger secondary click and Control-click both work on a Mac trackpad.
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			var axes := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
			_orbit(axes[event.button_index - MOUSE_BUTTON_WHEEL_UP] * event.factor * 0.07)
		elif event.pressed and (event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and event.ctrl_pressed)):
			orbit_mouse_button = event.button_index
			orbiting = true
		elif not event.pressed and event.button_index == orbit_mouse_button:
			orbiting = false
	if event is InputEventMouseMotion and (orbiting or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		_orbit(event.relative * orbit_sensitivity)


func _orbit(amount: Vector2) -> void:
	camera_yaw = wrapf(camera_yaw - amount.x, -PI, PI)
	camera_pitch = clampf(camera_pitch + amount.y, deg_to_rad(8.0), deg_to_rad(65.0))


func _focus() -> Vector3:
	var focus_y := lerpf(ground_height, global_position.y, 0.12)
	return Vector3(global_position.x, focus_y + 0.12, global_position.z)


func _process(delta: float) -> void:
	if not enabled:
		for mesh in camera_hidden:
			if is_instance_valid(mesh): mesh.show()
		camera_hidden.clear()
		return
	if camera:
		camera.global_position = camera.global_position.lerp(_camera_goal(), 1.0 - exp(-camera_follow_speed * delta))
		# Resolve the smoothed position too, so following cannot ease through a wall.
		camera.global_position = _camera_clearance(camera.global_position)
		camera.look_at(_focus())
		for mesh in camera_hidden:
			if is_instance_valid(mesh): mesh.show()
		camera_hidden.clear()
		var plants = get_parent().get_node_or_null("Plants")
		if plants:
			for mesh in plants.find_children("*", "MeshInstance3D", true, false):
				var bounds: AABB = mesh.global_transform * mesh.get_aabb()
				for t in [0.0, .2, .4, .6, .8]:
					if bounds.grow(.10).has_point(camera.global_position.lerp(_focus(), t)):
						mesh.hide()
						camera_hidden.append(mesh)
						break


func _camera_clearance(goal: Vector3) -> Vector3:
	var origin := _focus()
	var result := goal
	# A small ray fan approximates the camera near-plane clearance.
	for offset in [Vector3.ZERO, Vector3.UP * .08, Vector3.RIGHT * .08, Vector3.LEFT * .08]:
		var query := PhysicsRayQueryParameters3D.create(origin + offset, goal + offset, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var safe: Vector3 = hit.position - offset + hit.normal * .10
			if origin.distance_to(safe) < origin.distance_to(result): result = safe
	return result


func _camera_goal() -> Vector3:
	var orbit_offset := Vector3(
		sin(camera_yaw) * cos(camera_pitch),
		sin(camera_pitch),
		cos(camera_yaw) * cos(camera_pitch)
	) * camera_distance
	return _camera_clearance(_focus() + orbit_offset) if is_inside_tree() else _focus() + orbit_offset


# Keep all phases of Jump. Short hops need less hind-leg extension than
# the source pose, whose toes reach below the available flight clearance.
func _make_small_hop_clip() -> void:
	var clip := animation_player.get_animation("Jump").duplicate() as Animation
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		if not str(clip.track_get_path(track)).contains(":Hind_"):
			continue
		var rest: Quaternion = clip.track_get_key_value(track, 0)
		for key in clip.track_get_key_count(track):
			var t := clip.track_get_key_time(track, key)
			var extension := smoothstep(0.10, 0.18, t) * (1.0 - smoothstep(0.40, 0.50, t))
			var pose: Quaternion = clip.track_get_key_value(track, key)
			clip.track_set_key_value(track, key, rest.slerp(pose, 1.0 - 0.64 * extension))
	var library := AnimationLibrary.new()
	library.add_animation("SmallHop", clip)
	animation_player.add_animation_library("movement", library)


func _start_hop(big: bool, delta: float) -> void:
	var height := big_jump_height if big else small_hop_height
	var launch := sqrt(2.0 * gravity * height)
	# Half-step correction for the discrete gravity update below.
	velocity.y = launch + 0.5 * gravity * delta
	in_big_jump = big
	big_jump_pending = false
	var clip: StringName = &"Jump" if big else &"movement/SmallHop"
	var end := animation_player.get_animation(clip).length
	var rate := end / (2.0 * launch / gravity)
	animation_player.speed_scale = 1.0
	animation_player.play_section(clip, 0.0, end, 0.06 if big else 0.0, rate)
	animation_player.seek(0.0, true)


func _physics_process(delta: float) -> void:
	if not enabled: return
	if waiting_for_release:
		big_jump_pending = false
		velocity = Vector3.DOWN * 0.1
		move_and_slide()
		for key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
			if Input.is_physical_key_pressed(key): return
		waiting_for_release = false
		return
	var move_input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	).normalized()
	var direction := Vector3(move_input.x, 0.0, move_input.y)
	if camera:
		var camera_right := camera.global_basis.x
		var camera_forward := -camera.global_basis.z
		camera_right.y = 0.0
		camera_forward.y = 0.0
		direction = (camera_right.normalized() * move_input.x - camera_forward.normalized() * move_input.y).normalized()
	var grounded := is_on_floor()
	var moving := direction.length_squared() > 0.0
	if grounded and (big_jump_pending or moving):
		_start_hop(big_jump_pending, delta)

	var horizontal := Vector2(velocity.x, velocity.z)
	horizontal = horizontal.move_toward(Vector2(direction.x, direction.z) * movement_speed, acceleration * delta)
	if grounded and not moving:
		horizontal = Vector2.ZERO
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	if moving:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-turn_speed * delta))

	velocity.y -= gravity * delta
	move_and_slide()
	if is_on_floor():
		in_big_jump = false
		ground_height = global_position.y
		if not grounded and animation_player.is_playing():
			animation_player.speed_scale = 2.0
	var previous_surface := last_surface
	last_surface = null
	if is_on_floor():
		for i in get_slide_collision_count():
			var contact = get_slide_collision(i)
			if contact.get_normal().y > 0.65:
				last_surface = contact.get_collider() as Node3D
				break
		# Floor snapping may report grounded without a new slide collision.
		# Keep contact-based interactions stable while the frog settles.
		if last_surface == null:
			var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.04, global_position - Vector3.UP * 0.06, collision_mask, [get_rid()])
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				last_surface = hit.collider as Node3D
			elif is_instance_valid(previous_surface):
				last_surface = previous_surface

func restore(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	big_jump_pending = false
	in_big_jump = false
	last_surface = null
	ground_height = at.y
	animation_player.stop()
	animation_player.play("Jump")
	animation_player.seek(0.0, true)
	animation_player.pause()
	waiting_for_release = true
	reset_physics_interpolation()
	camera.global_position = _camera_goal()
	camera.look_at(_focus())
