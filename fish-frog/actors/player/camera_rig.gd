extends Node3D
## Third-person orbit camera around the animals the player steers: the group,
## or the one animal being controlled, or the flag they're dropping onto in a
## rally. It keeps following while the player looks through an animal's own
## camera (see Player.is_animal_view()), but leaves the mouse to the animal. Mouse to look, wheel to zoom, Esc frees the mouse, click to capture
## it again.
##
## Against terrain: the arm is swept as a sphere, not a ray, so the near plane
## never pokes through a wall it grazes. It pulls in at once when something
## comes between the camera and the animals, and eases back out. The pivot is
## pushed off walls the animals cling to, and when a cliff or wall behind the
## camera squeezes the arm short, the camera rises up it to look down from
## above instead of pressing into the animals' backs.
##
## frame_shot() frames something else along with the animals, for a
## conversation: the view swings round to look past the animals at it, from
## a little to one side, and closes in on the two. Framed alone, the view
## pans over to it and closes in on it, seen from the animals' side.
## end_shot() hands the view back to the player, easing round to look from
## the animals straight at what they were facing, so forward walks up to it.

@export var player: Player
@export var distance := 1.2
@export var min_distance := 0.5
@export var max_distance := 3.5
## How much further out the camera sits as the group grows: the distance
## scales by 1 + this * (sqrt(animals) - 1), so one animal is unchanged.
## Controlling a single animal zooms back in.
@export var group_zoom := 0.4
@export var height_offset := 0.12
@export var mouse_sensitivity := 0.003
@export var follow_smoothing := 12.0
@export var zoom_smoothing := 4.0
@export_group("Terrain")
## What the camera keeps clear of: world (1) by default.
@export_flags_3d_physics var collision_mask := 1
## Radius of the sphere swept along the arm; at least the near plane's reach
## to its corners, so walls beside the camera stay out of view.
@export var probe_radius := 0.08
## How far the pivot keeps off surfaces near the animals, so the arm starts
## out in the open when they cling to a wall or creep under a ledge.
@export var pivot_clearance := 0.15
## How fast a blocked arm grows back once the way is clear (1/s). Pulling
## in is immediate.
@export var return_smoothing := 5.0
## How much the camera may rise (radians of pitch) to see over whatever
## squeezes the arm.
@export var max_lift := 0.8
## The arm is squeezed when blocked short of this fraction of its length.
@export_range(0.0, 1.0) var lift_threshold := 0.6
@export var lift_smoothing := 4.0
## While a shot's view is still further than this from where it's going
## (m), as it pans over to what it frames or back to the animals, it keeps
## above the ground instead of going straight through hills on the way.
@export var travel_distance := 1.0

@export_group("Shots")
## The camera's angle off straight behind the animals in a shot (radians),
## so they and what they face are both in view.
@export var shot_angle := 0.7
@export var shot_pitch := -0.3
## The arm's length in a shot: this, plus shot_spread times how far apart
## the two are (m).
@export var shot_distance := 0.45
@export var shot_spread := 1.1
## The arm's length framing something alone (m).
@export var close_distance := 0.9
@export var shot_smoothing := 3.0

const LIFT_STEPS := 4
# How far above the view a ray looks down for ground it's passing under (m).
const OVER_GROUND_PROBE := 40.0
const PITCH_MIN := -1.35
const PITCH_MAX := 0.35

var _yaw := 0.0
var _pitch := -0.45
var _zoom := 1.0
var _lift := 0.0
var _arm_length := -1.0
var _excluded: Array[RID] = []
var _sphere := SphereShape3D.new()
var _shot_target: Node3D
var _shot_alone := false
# The yaw being eased to after a shot, or NAN.
var _yaw_goal := NAN
# Whether the view is on its way back to the animals after a shot.
var _shot_returning := false

@onready var _pitch_pivot: Node3D = $Pitch
@onready var _arm: SpringArm3D = $Pitch/SpringArm3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# The player may sit anywhere; the rig goes where the animals are.
	top_level = true
	# The rig does its own sweep: the spring arm just holds the length given.
	_arm.collision_mask = 0
	if player:
		global_position = _pivot(player.get_center() + Vector3.UP * height_offset)
		_zoom = _group_zoom()
		var animals: Array = player.get_animals() + get_tree().get_nodes_in_group(Player.ANIMAL_GROUP)
		for animal in animals:
			if animal is CollisionObject3D:
				_excluded.append(animal.get_rid())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and _steers_view():
		_yaw -= event.relative.x * mouse_sensitivity
		_yaw_goal = NAN
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, PITCH_MIN, PITCH_MAX)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP when _steers_view():
				distance = maxf(min_distance, distance - 0.1)
			MOUSE_BUTTON_WHEEL_DOWN when _steers_view():
				distance = minf(max_distance, distance + 0.1)
			MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if player:
		var goal := player.get_focus()
		var zoom_goal := _group_zoom()
		var follow := follow_smoothing
		if is_instance_valid(_shot_target):
			var target := _shot_target.global_position
			# A ShotMark says how it's best seen.
			var pitch: float = _shot_target.get(&"shot_pitch") if &"shot_pitch" in _shot_target else shot_pitch
			var length := _frame_toward(player.get_focus(), target, pitch, delta)
			if _shot_alone:
				goal = target
				length = _shot_target.get(&"shot_distance") if &"shot_distance" in _shot_target else close_distance
			else:
				goal = goal.lerp(target, 0.5)
			zoom_goal = length / distance
			follow = shot_smoothing
		elif not is_nan(_yaw_goal):
			_yaw = lerp_angle(_yaw, _yaw_goal, 1.0 - exp(-shot_smoothing * delta))
			if absf(angle_difference(_yaw, _yaw_goal)) < 0.01:
				_yaw_goal = NAN
		goal += Vector3.UP * height_offset
		var at := global_position.lerp(goal, 1.0 - exp(-follow * delta))
		if is_instance_valid(_shot_target) or _shot_returning:
			if at.distance_to(goal) > travel_distance:
				at = _over_ground(at)
			else:
				_shot_returning = false
		global_position = _pivot(at)
		_zoom = lerpf(_zoom, zoom_goal, 1.0 - exp(-zoom_smoothing * delta))
	rotation = Vector3(0.0, _yaw, 0.0)
	var length := distance * _zoom
	# The least rise that sees past whatever is behind the camera.
	var lift_goal := 0.0
	if max_lift > 0.0 and _clear_length(_pitch, length) < length * lift_threshold:
		var best := -1.0
		for step in range(1, LIFT_STEPS + 1):
			var lift := max_lift * step / LIFT_STEPS
			if _pitch - lift < PITCH_MIN:
				break
			var reach := _clear_length(_pitch - lift, length)
			if reach > best:
				best = reach
				lift_goal = lift
			if reach >= length * lift_threshold:
				break
	_lift = lerpf(_lift, lift_goal, 1.0 - exp(-lift_smoothing * delta))
	var pitch := clampf(_pitch - _lift, PITCH_MIN, PITCH_MAX)
	_pitch_pivot.rotation = Vector3(pitch, 0.0, 0.0)
	var clear := _clear_length(pitch, length)
	if _arm_length < 0.0 or clear < _arm_length:
		_arm_length = clear
	else:
		_arm_length = lerpf(_arm_length, clear, 1.0 - exp(-return_smoothing * delta))
	_arm.spring_length = _arm_length


## Rally teleports the team. Following that jump with smoothing can send
## the camera through the island before its collision sweep even begins.
func snap_to_rally(destination: Vector3) -> void:
	_shot_target = null
	_shot_returning = false
	_yaw_goal = NAN
	snap_to_focus(destination)


func snap_to_focus(destination: Vector3) -> void:
	global_position = _pivot(destination + Vector3.UP * height_offset)
	_arm_length = 0.0
	_arm.spring_length = 0.0
	_arm.get_node("Camera3D").position = Vector3.ZERO
	reset_physics_interpolation()


func make_current() -> void:
	$Pitch/SpringArm3D/Camera3D.make_current()


## Frames `target` along with the animals, or with `alone` by itself, until
## end_shot().
func frame_shot(target: Node3D, alone := false) -> void:
	_shot_target = target
	_shot_alone = alone
	_yaw_goal = NAN


## Hands the view back, easing round to face `facing` (by default whatever
## was framed) from the animals.
func end_shot(facing: Node3D = null) -> void:
	if not is_instance_valid(facing):
		facing = _shot_target
	if is_instance_valid(facing) and player:
		var to := facing.global_position - player.get_focus()
		if Vector2(to.x, to.z).length_squared() > 1e-6:
			_yaw_goal = atan2(-to.x, -to.z)
	_shot_returning = is_instance_valid(_shot_target)
	_shot_target = null


## Turns to look the way `view` faces, across the ground; the pitch stays.
func look_along(view: Basis) -> void:
	var forward := -view.z
	if Vector2(forward.x, forward.z).length_squared() > 1e-6:
		_yaw = atan2(-forward.x, -forward.z)
		_yaw_goal = NAN


# Whether the mouse and wheel are the rig's: not while the player is off,
# or looks through an animal's own camera.
func _steers_view() -> bool:
	return not player or (player.active and not player.is_animal_view())


func _group_zoom() -> float:
	return 1.0 + group_zoom * (sqrt(maxf(player.get_steered().size(), 1.0)) - 1.0)


# Swings the view towards looking from `from` to `to`, shot_angle off to
# whichever side it's already on, and down at `pitch`, and gives the arm's
# length for the shot.
func _frame_toward(from: Vector3, to: Vector3, pitch: float, delta: float) -> float:
	var back := Vector3(from.x - to.x, 0.0, from.z - to.z)
	var apart := back.length()
	if apart > 1e-3:
		back /= apart
		var side := Vector3(back.z, 0.0, -back.x)
		if side.dot(Vector3(sin(_yaw), 0.0, cos(_yaw))) < 0.0:
			side = -side
		var dir := back * cos(shot_angle) + side * sin(shot_angle)
		var t := 1.0 - exp(-shot_smoothing * delta)
		_yaw = lerp_angle(_yaw, atan2(dir.x, dir.z), t)
		_pitch = lerpf(_pitch, pitch, t)
	return shot_distance + shot_spread * apart


# `at` moved off any surface within pivot_clearance of it.
func _pivot(at: Vector3) -> Vector3:
	if pivot_clearance <= 0.0 or not is_inside_tree():
		return at
	var space := get_world_3d().direct_space_state
	var query := _query(pivot_clearance)
	for i in 3:
		query.transform = Transform3D(Basis(), at)
		var rest := space.get_rest_info(query)
		if rest.is_empty():
			break
		var normal: Vector3 = rest.normal
		var point: Vector3 = rest.point
		var depth := pivot_clearance - (at - point).dot(normal)
		if depth <= 1e-4:
			break
		at += normal * depth
	return at


# `at` raised above any ground over it.
func _over_ground(at: Vector3) -> Vector3:
	if not is_inside_tree():
		return at
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * OVER_GROUND_PROBE, at, collision_mask)
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		at.y = maxf(at.y, hit.position.y + pivot_clearance)
	return at


# How far the camera can sit back along the arm at `pitch` before it would
# touch the world, up to `length`.
func _clear_length(pitch: float, length: float) -> float:
	if length <= 0.0 or not is_inside_tree():
		return length
	var dir := Basis.from_euler(Vector3(pitch, _yaw, 0.0), EULER_ORDER_YXZ).z
	var query := _query(probe_radius)
	query.transform = Transform3D(Basis(), global_position)
	query.motion = dir * length
	var fractions := get_world_3d().direct_space_state.cast_motion(query)
	return length * fractions[0]


# A sphere query of `radius` against what the camera keeps clear of.
func _query(radius: float) -> PhysicsShapeQueryParameters3D:
	_sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _sphere
	query.collision_mask = collision_mask
	query.exclude = _excluded
	return query
