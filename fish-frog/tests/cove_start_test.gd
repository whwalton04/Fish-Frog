extends SceneTree
## Headless run through the opening of main_combined. Run from the project
## folder:
##   godot --headless --path . -s res://tests/cove_start_test.gd
## The game fades in with the grab crab alone, steered on its own and the
## checklist empty; walking up to the blue stilt crab starts its dialogue
## with the player stopped and the camera framing the two; afterwards
## "Escape the cove" is on the list and the blue crab joins. The grab crab
## mounts it, an arrow switches down to it, it walks to the west wall and
## Shift raises its stilts, an arrow switches back up, Space jumps over the
## rocks, and the item is ticked off; the blue crab stays switchable.

const ITEM := &"Escape the cove"

var world: Node3D
var player: Player
var grab: GrabCrab
var stilt: StiltCrab
var rig: Node3D
var failures := 0


func _initialize() -> void:
	world = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	player = world.get_node("Player")
	grab = player.get_node("GrabCrab")
	stilt = world.get_node("StiltCrab")
	rig = player.get_node("CameraRig")
	var checklist: Node = root.get_node("Checklist")
	var dialogue: Node = root.get_node("Dialogue")

	await process_frame
	_expect(not player.active, "the player waits while the screen is black")
	_expect(not player.has_node("ControlsHud"), "no controls on screen")
	await _seconds(3.2)
	_expect(player.active, "the player moves once the fade is in")
	_expect(player.get_animals() == [grab], "only the grab crab in the group, got %s" % [player.get_animals()])
	_expect(player.controlled == grab, "the lone grab crab is steered on its own")
	_expect(checklist.get_item_ids().is_empty(), "the checklist starts empty, got %s" % [checklist.get_item_ids()])

	# The camera starts turned to the blue crab: walk forward up to it.
	Input.action_press(&"move_forward")
	var waited := 0.0
	while not dialogue.is_open() and waited < 10.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	Input.action_release(&"move_forward")
	_expect(dialogue.is_open(), "the blue crab speaks when the grab crab comes near (%.1f s)" % waited)
	_expect(not player.active, "the player stops to listen")
	_expect(rig._shot_target == stilt, "the camera frames the blue crab")
	_expect(not stilt in player.get_animals(), "the blue crab doesn't join before it has spoken")
	await _seconds(0.6)
	var pages := 0
	while dialogue.is_open() and pages < 10:
		_press(&"interact")  # The rest of the line at once...
		await _seconds(0.3)
		_press(&"interact")  # ...and on to the next.
		await _seconds(0.3)
		pages += 1
	_expect(not dialogue.is_open(), "the dialogue closes after its pages")
	await _seconds(0.3)
	_expect(player.active, "the player carries on afterwards")
	_expect(rig._shot_target == null, "the camera is handed back")
	_expect(checklist.has_item(ITEM) and not checklist.is_checked(ITEM), "Escape the cove is on the list")
	_expect(stilt in player.get_animals(), "the blue crab joins the group")
	_expect(player.controlled == grab, "still steering the grab crab")

	# Up onto the blue crab's back.
	Input.action_press(&"move_forward")
	waited = 0.0
	while player.looked_at != stilt and waited < 4.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	Input.action_release(&"move_forward")
	_expect(player.looked_at == stilt, "the blue crab is marked to mount")
	_press(&"mount")
	await _seconds(1.0)
	_expect(grab.mount == stilt, "the grab crab rides the blue crab")

	# Down the stack to the blue crab, over to the west wall, stilts up.
	_press(&"control_previous")
	await _seconds(0.2)
	_expect(player.controlled == stilt, "an arrow switches down to the blue crab")
	rig.look_along(Basis.looking_at(Vector3.LEFT))
	Input.action_press(&"move_forward")
	waited = 0.0
	while stilt.global_position.x > 2.6 and waited < 5.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	Input.action_release(&"move_forward")
	await _seconds(0.5)
	_expect(grab.mount == stilt, "the rider stays on while it walks (blue crab at %s)" % stilt.global_position)
	var low := grab.global_position.y
	_press(&"ability")
	await _seconds(1.8)
	_expect(stilt.leg_extension > 4.9, "Shift raises the blue crab's stilts (%.2f)" % stilt.leg_extension)
	_expect(grab.global_position.y > low + 0.2, "the rider goes up with it (%.2f -> %.2f)" % [low, grab.global_position.y])

	# Back up to the grab crab, and over the rocks.
	_press(&"control_next")
	await _seconds(0.3)
	_expect(player.controlled == grab, "an arrow switches back up to the grab crab")
	_expect(player.has_jump_target, "there's a spot to jump to")
	print("  jumping from %s to %s" % [grab.global_position, player.jump_target])
	_press(&"mount")
	await _seconds(2.5)
	print("  landed at %s" % grab.global_position)
	# Landing on top of the rocks, walk on off the far side.
	Input.action_press(&"move_forward")
	waited = 0.0
	while _out() < 4.2 and waited < 3.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	Input.action_release(&"move_forward")
	var out := _out()
	_expect(out > 4.2, "over the rocks (%.1f m out)" % out)
	_expect(checklist.is_checked(ITEM), "Escape the cove is ticked off")
	_expect(stilt in player.get_animals(), "the blue crab left behind stays in the group")
	_press(&"control_previous")
	await _seconds(0.2)
	_expect(player.controlled == stilt, "and can be switched to from outside the cove")

	print("cove start: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)


# How far the grab crab is from the middle of the cove, across the ground.
func _out() -> float:
	return Vector2(grab.global_position.x - 5.0, grab.global_position.z - 29.5).length()


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var release := InputEventAction.new()
	release.action = action
	Input.parse_input_event(release)


func _seconds(seconds: float) -> void:
	await create_timer(seconds, true, true).timeout


func _expect(condition: bool, what: String) -> void:
	print(("  ok    " if condition else "  FAIL  ") + what)
	if not condition:
		failures += 1
