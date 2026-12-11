extends SceneTree
## Headless test of the bird among the crabs. On the test terrain, with the
## crabs gathered and a bird added beside them:
## - the bird is one of the animals, and the arrows come round to it;
## - the group walks it along with the crabs;
## - steered on its own, space takes off, the view goes to its own camera,
##   holding space climbs and W moves it; let go in the air (Q), the view
##   comes back to the rig and the bird sinks down and lands;
## - shift grabs a block, pinning it in its feet, carries it, and shift
##   again drops it; and the same with a crab, which hangs its legs while
##   carried, flies off with the bird, and ends up on its feet when dropped
##   (flipping itself over if it lands on its back);
## - coming near a flag takes it, with the bird among its animals, and the
##   rally drops it back there.
## Run with
##   godot --headless --path . -s tests/bird_test.gd

var player: Player
var bird: Bird
var flag: Flag
var block: Grabbable
var fish: Grabbable
var crab: GrabCrab
var frame := 0
var ok := true
var start := Vector3.ZERO
var takeoff_y := 0.0
var max_height := 0.0
var top_speed := 0.0
var rally_at := INF


func _initialize() -> void:
	var world: Node3D = load("res://maps/test_terrain.tscn").instantiate()
	load("res://tests/group_test.gd").gather_crabs(world)
	player = world.get_node("Player")
	bird = load("res://actors/bird/bird.tscn").instantiate()
	bird.position = Vector3(1.2, 0.3, 1.5)
	player.add_child(bird)
	flag = load("res://props/flag.tscn").instantiate()
	flag.position = Vector3(-3.0, 0.0, 6.0)
	world.add_child(flag)
	block = load("res://props/block.tscn").instantiate()
	block.position = Vector3(6.0, 0.1, 6.0)
	world.add_child(block)
	root.add_child(world)


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	if _at(t, 1.5):
		_check("bird is an animal", bird in player.get_animals())
		_check("bird in the cycle", bird in player.get_cycle())
		_check("standing", bird.is_grounded and not bird.is_flying())
		start = bird.global_position
		Input.action_press(&"move_right")
	if _at(t, 3.0):
		Input.action_release(&"move_right")
		var moved := bird.global_position - start
		print("group walk moved the bird %.2f m" % Vector2(moved.x, moved.z).length())
		_check("walks with the group", Vector2(moved.x, moved.z).length() > 1.0)
		_check("still in the group", bird in player.get_animals())
	if _at(t, 4.0):
		for i in player.get_cycle().size():
			_press(&"control_next")
			if player.controlled == bird:
				break
		_check("arrows reach the bird", player.controlled == bird and bird.controlled)
		_check("hint is the bird's", bird.get_controls_hint().begins_with("Bird"))
		takeoff_y = bird.global_position.y
		_press(&"mount")
	if _at(t, 4.3):
		_check("took off", bird.is_flying() and bird.global_position.y > takeoff_y + 0.1)
		_check("looks through the chase camera", player.is_animal_view()
				and root.get_viewport().get_camera_3d() == bird.get_view_camera())
		Input.action_press(&"move_forward")
		Input.action_press(&"mount")
	if _at(t, 4.8):
		Input.action_release(&"move_forward")
		Input.action_release(&"mount")
	if t > 4.3 and t < 5.5:
		max_height = maxf(max_height, bird.global_position.y - takeoff_y)
		top_speed = maxf(top_speed, Vector2(bird.linear_velocity.x, bird.linear_velocity.z).length())
	if _at(t, 5.5):
		print("flight: up to %.2f m above take-off, %.2f m/s across" % [max_height, top_speed])
		_check("holding space climbs", max_height > 0.3)
		_check("W moves it", top_speed > 2.0)
		# Let go of it in the air: it should come down by itself.
		_press(&"control_group")
	if _at(t, 5.6):
		_check("view back on the rig", not player.is_animal_view()
				and root.get_viewport().get_camera_3d() == player.get_node("CameraRig/Pitch/SpringArm3D/Camera3D"))
	if _at(t, 8.0):
		_check("sank down and landed", bird.is_grounded and not bird.is_flying())
		# Back beside the crabs, to rejoin the group.
		bird.drop_at(player.get_center() + Vector3(0.6, 0.4, 0.0))
	if _at(t, 9.0):
		_check("rejoined the group", bird in player.get_animals())
		for i in player.get_cycle().size():
			_press(&"control_next")
			if player.controlled == bird:
				break
		# Off to flat ground for the grab: on a slope the carry pose can dip
		# into the ground ahead, and the grab is refused.
		bird.drop_at(Vector3(-6.0, -0.1, 0.0))
	if _at(t, 9.6):
		var ahead := Vector3(-sin(bird.yaw), 0.0, -cos(bird.yaw))
		block.global_position = bird.global_position + ahead * 0.25 + Vector3.DOWN * 0.08
		block.linear_velocity = Vector3.ZERO
	if _at(t, 10.0):
		_check("arrow over the block", bird.get_ability_marker() != null)
		_press(&"ability")
	if _at(t, 10.2):
		_check("holds the block", bird._grabber().held_body == block and block.carrier == bird
				and bird._grabber().get_node_or_null("CarryAnchor/CarryJoint") is PinJoint3D)
		start = block.global_position
		Input.action_press(&"move_right")
	if _at(t, 11.2):
		Input.action_release(&"move_right")
		var carried := block.global_position - start
		print("block carried %.2f m, %.2f m from the carry anchor" % [Vector2(carried.x, carried.z).length(),
				block.global_position.distance_to(bird._grabber()._anchor.global_position)])
		_check("carries it", Vector2(carried.x, carried.z).length() > 0.8
				and bird._grabber().held_body == block)
		_press(&"ability")
	if _at(t, 11.4):
		_check("dropped it", bird._grabber().held_body == null and block.carrier == null
				and not block.lock_rotation)
		# Clear of the block, for the crab.
		bird.drop_at(Vector3(-6.0, -0.1, 3.0))
	if _at(t, 11.9):
		crab = preload("res://actors/crab/grab_crab.tscn").instantiate()
		player.get_parent().add_child(crab)
		fish = preload("res://props/dead_fish.tscn").instantiate()
		player.get_parent().add_child(fish)
		var ahead := Vector3(-sin(bird.yaw), 0.0, -cos(bird.yaw))
		crab.drop_at(bird.global_position + ahead * 0.3 + Vector3.DOWN * 0.05)
		fish.global_position = crab.get_hold_point() + Vector3.UP * fish.get_half_height()
		crab.grab(fish)
	if _at(t, 12.6):
		_check("arrow over the crab", bird.get_ability_marker() != null
				and bird._grabber().find_grab_target() == crab)
		_press(&"ability")
	if _at(t, 12.8):
		_check("picks up the crab", bird._grabber().held_body == crab and crab.is_carried()
				and crab.carried_by == bird)
		_check("fish stays in the claw and cannot push the bird", crab.held == fish
				and (bird in fish.get_collision_exceptions() or fish in bird.get_collision_exceptions()))
		_check("crab hangs its legs", crab._legs.all(func(l): return not l.planted)
				and not crab.can_walk() and not crab.can_be_mounted())
		start = crab.global_position
		Input.action_press(&"move_right")
	if _at(t, 13.8):
		Input.action_release(&"move_right")
		var carried := crab.global_position - start
		print("crab carried %.2f m, %.2f m from the carry anchor" % [Vector2(carried.x, carried.z).length(),
				crab.global_position.distance_to(bird._grabber()._anchor.global_position)])
		_check("carries the crab", Vector2(carried.x, carried.z).length() > 0.8 and crab.is_carried())
		takeoff_y = crab.global_position.y
		_press(&"mount")
	if t > 13.8 and t < 14.3 and frame % 15 == 0:
		_press(&"mount")
	if _at(t, 14.3):
		print("crab lifted %.2f m" % (crab.global_position.y - takeoff_y))
		_check("flies off with the crab", bird.is_flying() and crab.is_carried() and crab.held == fish
				and crab.global_position.y > takeoff_y + 0.15)
		_press(&"ability")
	if _at(t, 14.4):
		_check("drop restores bird/fish collisions", bird not in fish.get_collision_exceptions()
				and fish not in bird.get_collision_exceptions())
		_check("drops the crab", not crab.is_carried() and bird._grabber().held_body == null
				and not crab.lock_rotation)
	if _at(t, 19.0):
		var planted := crab._legs.filter(func(l): return l.planted).size()
		print("dropped crab up %.2f, %d feet planted" % [crab.global_basis.y.y, planted])
		_check("crab lands on its feet", crab.global_basis.y.y > 0.8 and planted >= 4 and crab.can_walk())
		# Walk the bird into the flag.
		bird.drop_at(flag.global_position + Vector3(0.3, 0.3, 0.0))
	if _at(t, 20.1):
		_check("bird took the flag", Flag.active == flag and bird in flag.crabs)
		print("flag remembers %d animals" % flag.crabs.size())
		bird.drop_at(flag.global_position + Vector3(4.0, 0.3, 0.0))
	if _at(t, 21.1):
		_press(&"rally")
		rally_at = t
	if _at(t, rally_at + 4.0):
		var d := bird.global_position - flag.global_position
		print("bird %.2f m from the flag after the rally" % Vector2(d.x, d.z).length())
		_check("rallied to the flag", Vector2(d.x, d.z).length() < 1.0 and bird.is_grounded)
		_check("still upright", bird.global_basis.y.y > 0.99)
		print("RESULT %s" % ("PASS" if ok else "FAIL"))
		return true
	return false


func _at(t: float, when: float) -> bool:
	return absf(t - when) < 0.5 / Engine.physics_ticks_per_second


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok  " if passed else "FAIL", what])
	ok = ok and passed
