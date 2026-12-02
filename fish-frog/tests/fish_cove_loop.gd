extends "res://maps/four_animal_playtest.gd"
## Standalone shelf-layout study. Open fish_cove_loop.tscn and play the current scene (F6).

var shelf_reached := false
var investigation_time := 0.0
var waiting_school: Array[Tween] = []
@onready var net_barrier := AnimatableBody3D.new()
var escape_direction: Vector3

func _ready() -> void:
	super._ready()
	# Local +Z faces the swimmer as they emerge onto the shelf.
	$ShelfPocket.position = float_goal
	var approach: Vector3 = CHANNEL.back() - float_goal
	$ShelfPocket.rotation.y = atan2(approach.x, approach.z)
	var far_peg := _center(island.get_node("Net peg_002"))
	var span := Vector3(far_peg.x - float_goal.x, 0, far_peg.z - float_goal.z)
	var along_net := span.normalized()
	escape_direction = along_net.cross(Vector3.DOWN)
	# Leave the cork end clear so a swimmer can nose underneath it.
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(span.length() - 2.4, 11.4, 0.14)
	collision.shape = shape
	net_barrier.add_child(collision)
	net_barrier.sync_to_physics = false
	add_child(net_barrier)
	net_barrier.position = float_goal + span * 0.5 + along_net * 1.2 + Vector3.DOWN * 5.6
	net_barrier.rotation.y = atan2(-along_net.z, along_net.x)
	for i in shoal.size():
		var fish := shoal[i]
		var near_net := float_goal + along_net * (6.0 + i * 1.5) - escape_direction * 1.1
		near_net.y -= 2.2 + i * 0.2
		var retreat := near_net - escape_direction * 3.1 + Vector3.UP * 0.35
		fish.position = near_net
		var pacing := create_tween().set_loops()
		pacing.tween_interval(0.15 + 0.25 * i)
		pacing.tween_callback(fish.look_at.bind(retreat, Vector3.UP, true))
		pacing.tween_property(fish, "position", retreat, 1.7).set_trans(Tween.TRANS_SINE)
		pacing.tween_callback(fish.look_at.bind(near_net, Vector3.UP, true))
		pacing.tween_property(fish, "position", near_net, 1.9).set_trans(Tween.TRANS_SINE)
		waiting_school.append(pacing)

func _physics_process(delta: float) -> void:
	if swimming and not net_freed and player.global_position.distance_to(float_goal) < 28.0:
		shelf_reached = true
		investigation_time += delta
	super._physics_process(delta)

func _free_net() -> void:
	# The release is a physical approach from underneath, with no ordered checkpoints.
	var offset := player.global_position - float_goal
	if offset.y < -2.6 or offset.y > -1.0 or Vector2(offset.x, offset.z).length() > 1.55:
		return
	if (player as CharacterBody3D).velocity.y <= 0.1:
		return
	for pacing in waiting_school:
		pacing.kill()
	net_freed = true
	var lift := create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for part in net_meshes:
		lift.tween_property(part, "position:y", part.position.y + 12.0, 2.0).set_trans(Tween.TRANS_SINE)
	lift.tween_property(net_barrier, "position:y", net_barrier.position.y + 12.0, 2.0).set_trans(Tween.TRANS_SINE)
	for fish in shoal:
		var open_water := fish.position + escape_direction * 16.0
		fish.look_at(open_water, Vector3.UP, true)
		var swim := create_tween()
		swim.tween_interval(2.0)
		swim.tween_property(fish, "position", open_water, 4.5).set_trans(Tween.TRANS_SINE)

func _spawn(next: Habitat) -> void:
	super._spawn(next)
	if next == Habitat.SHORE and net_freed:
		var direction: Vector3 = $Mooring.global_position - player.global_position
		player.get_node("Arm").rotation.y = atan2(-direction.x, -direction.z)

func _reset_actor() -> void:
	if swimming and shelf_reached and not net_freed:
		player.global_position = CHANNEL.back()
		player.velocity = Vector3.ZERO
		var direction := float_goal - player.global_position
		player.get_node("CameraArm").rotation = Vector3(-0.06, atan2(-direction.x, -direction.z), 0)
		investigation_time = 0.0
		return
	super._reset_actor()

func _update_hud() -> void:
	super._update_hud()
	if swimming and not net_freed and (shelf_reached or guide_index == CHANNEL.size()):
		objective.text = "Deep ocean   ·   The school keeps turning back at the net"
		if investigation_time > 18.0:
			objective.text = "Deep ocean   ·   The cork is wedged. Can you lift it from below?"
	elif swimming and net_freed:
		objective.text = "The school is free.   Tab to see the striped mooring from shore."
