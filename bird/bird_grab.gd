class_name BirdGrab
extends Node3D
## Physics-based carry for the bird, its parent. Grabs a prop near its feet:
## a Grabbable (see Grabbable.GROUP), or any RigidBody3D in the "grabbable"
## group. The prop stays collidable with the world and is pulled along by a
## damped spring, so it can't be dragged through walls. The bird's ability
## calls toggle(); the prop is let go if it's pulled too far away.

const GROUP := &"grabbable"

@export_range(0.05, 5.0, 0.01) var grab_radius: float = 1.5
## Where the prop is held, from the bird's centre in its visual frame (m).
@export var grip_offset := Vector3(0.0, -0.7, -1.0)
@export_range(0.1, 100.0, 0.1) var maximum_mass: float = 5.0
@export_range(1.0, 200.0, 1.0) var carry_stiffness: float = 80.0
@export_range(1.0, 50.0, 1.0) var carry_damping: float = 18.0
@export_range(1.0, 1000.0, 1.0) var maximum_carry_force: float = 200.0
@export_range(0.1, 10.0, 0.01) var release_distance: float = 3.0

@onready var bird: RigidBody3D = get_parent() as RigidBody3D
@onready var visuals: Node3D = bird.get_node_or_null("Visuals")

var held_body: RigidBody3D
var _grab_requested := false
var _added_bird_exception := false
var _added_object_exception := false
var _query_shape := SphereShape3D.new()


## Grabs the nearest prop in reach, or lets go of the one held, at the next
## physics step (space queries run there, not in the input callback).
func toggle() -> void:
	_grab_requested = true


func is_holding() -> bool:
	return is_instance_valid(held_body)


func get_grip_position() -> Vector3:
	var grip_basis := visuals.global_basis.orthonormalized() if visuals else bird.global_basis.orthonormalized()
	return bird.global_position + grip_basis * grip_offset


## The nearest grabbable prop within grab_radius of the grip that nobody
## else holds, isn't too heavy and can be seen from the bird; or null.
func find_grab_target() -> RigidBody3D:
	_query_shape.radius = grab_radius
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
		if body == null or body.is_queued_for_deletion() or body.freeze or body.mass > maximum_mass \
				or not (body.is_in_group(GROUP) or body.is_in_group(Grabbable.GROUP)):
			continue
		if "carrier" in body and is_instance_valid(body.carrier) and body.carrier != bird:
			continue
		var distance := get_grip_position().distance_squared_to(body.global_position)
		if distance > grab_radius * grab_radius or distance >= nearest_distance:
			continue
		var ray := PhysicsRayQueryParameters3D.create(bird.global_position, body.global_position, bird.collision_mask, [bird.get_rid(), body.get_rid()])
		ray.hit_from_inside = true
		if not space.intersect_ray(ray).is_empty():
			continue
		nearest = body
		nearest_distance = distance
	return nearest


func try_grab() -> bool:
	if is_instance_valid(held_body):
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
	held_body.sleeping = false
	if "carrier" in held_body:
		held_body.carrier = bird
	return true


func release() -> void:
	if is_instance_valid(held_body):
		if held_body.tree_exiting.is_connected(release):
			held_body.tree_exiting.disconnect(release)
		if _added_bird_exception:
			bird.remove_collision_exception_with(held_body)
		if _added_object_exception:
			held_body.remove_collision_exception_with(bird)
		if "carrier" in held_body and held_body.carrier == bird:
			held_body.carrier = null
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
		var error := get_grip_position() - held_body.global_position
		if held_body.is_queued_for_deletion() or error.length() > release_distance:
			release()
		else:
			# A damped spring carries the body without teleporting it through walls.
			var relative_velocity := held_body.linear_velocity - bird.linear_velocity
			var force := (error * carry_stiffness - relative_velocity * carry_damping) * held_body.mass
			# Holds its weight too, so it doesn't sag below the grip.
			force -= held_body.get_gravity() * held_body.gravity_scale * held_body.mass
			held_body.apply_central_force(force.limit_length(maximum_carry_force))
	else:
		held_body = null


func _exit_tree() -> void:
	release()
