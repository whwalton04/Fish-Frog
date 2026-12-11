class_name BirdGrab
extends Node3D

const GameBindings := preload("res://ui/game_bindings.gd")

## The bird's carry, on the bird (its parent). Grabs a prop near its grip: a
## Grabbable (see Grabbable.GROUP), any RigidBody3D in the "grabbable" group,
## or an animal that can be carried, such as a crab (one with set_carried(),
## told as it's picked up and let go; see ContactCrab). The prop is moved into the bird's feet and pinned to a kinematic
## anchor that follows the carry pose: in front on the ground, under the body
## in the air. BirdAnimation closes the feet on it (see
## get_foot_grip_position()). It grabs standing or hovering, not while
## boosting or falling (see can_grab()). Under a Player, the bird's ability
## calls toggle(); on its own, the grab action (E) does, with a hint in the
## top left. The prop is let go if it's pulled too far from the anchor, and a
## grab that would move it into something is refused.
##
## Lengths are set for the bird's size in its scene; the defaults are for a
## bird about 2 m tall.

const GROUP := &"grabbable"

@export_range(0.05, 5.0, 0.01) var grab_radius: float = 1.5
## Extra reach straight down for something swimming under the surface, such
## as a RiverFish (one whose is_wet() is true), so it can be plucked out of
## the water like a crab off the ground.
@export_range(0.0, 1.0, 0.01) var water_reach := 0.45
## Where a prop is looked for, from the bird's centre in its visual frame (m).
@export var grip_offset := Vector3(0.0, -0.7, -1.0)
@export_range(0.1, 100.0, 0.1) var maximum_mass: float = 5.0
## The heaviest animal it can pick up (kg).
@export_range(0.1, 100.0, 0.1) var maximum_animal_mass: float = 10.0
@export_range(0.1, 10.0, 0.01) var release_distance: float = 3.0
## Shows "E: Grab" / "E: Release" while the bird runs on its own.
@export var show_grab_hint: bool = true

@export_group("Carry Pose")
## Where the anchor is held from the bird's centre, in its visual frame (m).
@export var ground_carry_offset := Vector3(0.0, -0.3, -0.35)
@export var air_carry_offset := Vector3(0.0, -0.7, 0.1)
## How far above the floor a prop carried on the ground is kept (m).
@export_range(0.0, 1.0, 0.001) var ground_clearance: float = 0.06
## The prop's half size when it has no box collider to measure (m).
@export_range(0.01, 2.0, 0.01) var default_half_size: float = 0.3
## How far above the prop's top the feet grip, and how far apart (m).
@export_range(0.0, 0.5, 0.0001) var foot_grip_height: float = 0.0488125
@export_range(0.0, 1.0, 0.001) var foot_grip_spread: float = 0.15

@onready var bird: RigidBody3D = get_parent() as RigidBody3D
@onready var visuals: Node3D = bird.get_node_or_null("Visuals")

var held_body: RigidBody3D
var _anchor: AnimatableBody3D
var _joint: PinJoint3D
var _previous_rotation_lock := false
var _half_size := Vector3.ONE * .3
var _grab_requested := false
var _added_bird_exception := false
var _added_object_exception := false
var _query_shape := SphereShape3D.new()
var _hint := Label.new()


func _ready() -> void:
	_anchor = AnimatableBody3D.new()
	_anchor.name = "CarryAnchor"
	_anchor.collision_layer = 0
	_anchor.collision_mask = 0
	_anchor.sync_to_physics = false
	add_child(_anchor)
	_anchor.top_level = true
	var hud := CanvasLayer.new()
	hud.name = "GrabHint"
	add_child(hud)
	hud.add_child(_hint)
	_hint.position = Vector2(16, 44)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Grabs the nearest prop in reach, or lets go of the one held, at the next
## physics step (space queries run there, not in the input callback).
func toggle() -> void:
	_grab_requested = true


func _unhandled_input(event: InputEvent) -> void:
	# Under a Player, its ability action calls toggle() instead.
	if not _is_player_driven() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and event.is_action_pressed("grab") and not event.is_echo():
		toggle()
		get_viewport().set_input_as_handled()


## Whether the bird can pick something up now: standing, or hovering.
func can_grab() -> bool:
	return bool(bird.get("is_grounded")) or bool(bird.get("is_hovering"))


func _is_player_driven() -> bool:
	return bird.has_method("is_player_driven") and bird.is_player_driven()


func is_holding() -> bool:
	return is_instance_valid(held_body)


func get_grip_position() -> Vector3:
	var grip_basis := visuals.global_basis.orthonormalized() if visuals else bird.global_basis.orthonormalized()
	return bird.global_position + grip_basis * grip_offset


## The nearest grabbable prop within grab_radius of the grip that nobody
## else holds, isn't too heavy and can be seen from the bird; or null.
func find_grab_target() -> RigidBody3D:
	_query_shape.radius = grab_radius + water_reach
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _query_shape
	query.transform = Transform3D(Basis.IDENTITY, get_grip_position())
	query.collision_mask = bird.collision_mask
	query.exclude = [bird.get_rid()]
	var nearest: RigidBody3D
	var nearest_distance := INF
	var space := get_world_3d().direct_space_state
	for hit in space.intersect_shape(query, 64):
		var body := hit.collider as RigidBody3D
		if body == null or body.is_queued_for_deletion() or body.freeze:
			continue
		var animal := _is_animal(body)
		if not (animal or body.is_in_group(GROUP) or body.is_in_group(Grabbable.GROUP)) \
				or body.mass > (maximum_animal_mass if animal else maximum_mass):
			continue
		if "carrier" in body and is_instance_valid(body.carrier) and body.carrier != bird:
			continue
		if animal and body.is_carried() and body.carried_by != bird:
			continue
		var offset := body.global_position - get_grip_position()
		if offset.y < 0.0 and body.has_method("is_wet") and body.is_wet():
			offset.y = minf(0.0, offset.y + water_reach)
		var distance := offset.length_squared()
		if distance > grab_radius * grab_radius or distance >= nearest_distance:
			continue
		var ray := PhysicsRayQueryParameters3D.create(bird.global_position, body.global_position, bird.collision_mask, _carry_exclusions(body))
		ray.hit_from_inside = true
		if not space.intersect_ray(ray).is_empty():
			continue
		nearest = body
		nearest_distance = distance
	return nearest


func try_grab() -> bool:
	if not can_grab() or is_instance_valid(held_body):
		return false
	held_body = find_grab_target()
	if held_body == null:
		return false
	_added_bird_exception = not bird.get_collision_exceptions().has(held_body)
	_added_object_exception = not held_body.get_collision_exceptions().has(bird)
	if _added_bird_exception:
		bird.add_collision_exception_with(held_body)
	if _added_object_exception:
		held_body.add_collision_exception_with(bird)
	# Remove exceptions while its physics RID is still alive, including deletion.
	held_body.tree_exiting.connect(release, CONNECT_ONE_SHOT)
	# An animal lets go of the ground and any stack before it's moved.
	if _is_animal(held_body):
		held_body.set_carried(bird)
	_previous_rotation_lock = held_body.lock_rotation
	held_body.lock_rotation = true
	_half_size = _measure_half_size(held_body)
	_anchor.global_position = _carry_position()
	var destination := _anchor.global_position - held_body.global_basis.y.normalized() * _half_size.y
	var motion := PhysicsTestMotionParameters3D.new()
	motion.from = held_body.global_transform
	motion.motion = destination - held_body.global_position
	motion.exclude_bodies = [bird.get_rid()]
	if PhysicsServer3D.body_test_motion(held_body.get_rid(), motion):
		release()
		return false
	held_body.global_position = destination
	held_body.linear_velocity = bird.linear_velocity
	held_body.angular_velocity = Vector3.ZERO
	held_body.sleeping = false
	if "carrier" in held_body:
		held_body.carrier = bird
	_joint = PinJoint3D.new()
	_joint.name = "CarryJoint"
	_anchor.add_child(_joint)
	_joint.node_a = _joint.get_path_to(_anchor)
	_joint.node_b = _joint.get_path_to(held_body)
	return true


func _is_animal(body: Node) -> bool:
	return body.has_method("set_carried") and body.has_method("is_carried")


## Half the size of the body's first collision shape: exact for a box, its
## bounding box for anything else (a crab's shell), default_half_size for
## none.
func _measure_half_size(body: Node3D) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D and child.shape:
			var size: Vector3 = child.shape.size if child.shape is BoxShape3D \
					else child.shape.get_debug_mesh().get_aabb().size
			return size * child.global_basis.get_scale().abs() * .5
	return Vector3.ONE * default_half_size


func _carry_exclusions(body: RigidBody3D) -> Array[RID]:
	var exclude: Array[RID] = [bird.get_rid(), body.get_rid()]
	if body is GrabCrab and is_instance_valid(body.held):
		exclude.append(body.held.get_rid())
	return exclude


func _carry_position() -> Vector3:
	var grip_basis := visuals.global_basis.orthonormalized() if visuals else bird.global_basis.orthonormalized()
	var grounded := bool(bird.get("is_grounded"))
	var offset := ground_carry_offset if grounded else air_carry_offset
	var point := bird.global_position + grip_basis * offset
	if grounded:
		var ray := PhysicsRayQueryParameters3D.create(bird.global_position,
			bird.global_position + Vector3.DOWN * 2.0, bird.collision_mask, _carry_exclusions(held_body))
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			point.y = maxf(point.y, hit.position.y + _half_size.y * 2.0 + ground_clearance)
	return point


## Where the foot on `side` ("L" or "R") grips the held prop: on its top,
## either side of the middle. The grip position with nothing held.
func get_foot_grip_position(side: String) -> Vector3:
	if not is_instance_valid(held_body):
		return get_grip_position()
	var up := held_body.global_basis.y.normalized()
	var across := held_body.global_basis.x.normalized()
	return held_body.global_position + up * (_half_size.y + foot_grip_height) \
		+ across * minf(foot_grip_spread, _half_size.x * .5) * (-1.0 if side == "L" else 1.0)


func release() -> void:
	if is_instance_valid(_joint):
		_joint.node_a = NodePath()
		_joint.node_b = NodePath()
		_joint.free()
	_joint = null
	if is_instance_valid(held_body):
		held_body.lock_rotation = _previous_rotation_lock
		if held_body.tree_exiting.is_connected(release):
			held_body.tree_exiting.disconnect(release)
		if _added_bird_exception:
			bird.remove_collision_exception_with(held_body)
		if _added_object_exception:
			held_body.remove_collision_exception_with(bird)
		if "carrier" in held_body and held_body.carrier == bird:
			held_body.carrier = null
		if _is_animal(held_body) and held_body.carried_by == bird:
			held_body.set_carried(null)
	held_body = null
	_added_bird_exception = false
	_added_object_exception = false


func _physics_process(_delta: float) -> void:
	if _grab_requested:
		_grab_requested = false
		if is_instance_valid(held_body):
			release()
		else:
			try_grab()
	if is_instance_valid(held_body):
		_anchor.global_position = _carry_position()
		if held_body.is_queued_for_deletion() or _anchor.global_position.distance_to(held_body.global_position) > release_distance:
			release()
	else:
		held_body = null
		# Keep the anchor with the bird between carries. Moving a kinematic
		# body gives it the velocity of the move, so jumping it from wherever
		# the last carry ended (or the spawn) to the bird on the next grab
		# would fling the prop through the joint.
		var grip_basis := visuals.global_basis.orthonormalized() if visuals else bird.global_basis.orthonormalized()
		var offset := ground_carry_offset if bool(bird.get("is_grounded")) else air_carry_offset
		_anchor.global_position = bird.global_position + grip_basis * offset
	_hint.visible = show_grab_hint and not _is_player_driven() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _hint.visible:
		_hint.text = "%s: Release" % GameBindings.key_name("grab") if held_body else "%s: Grab" % GameBindings.key_name("grab") if can_grab() and find_grab_target() else ""


func _exit_tree() -> void:
	release()
