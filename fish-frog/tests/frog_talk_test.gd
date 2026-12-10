extends SceneTree
## Headless run of meeting the frog at the wetland in main_combined. Run from
## the project folder:
##   godot --headless --path . -s res://tests/frog_talk_test.gd
## The frog waits on the wetland shore with a question mark over it. A crab
## beside it doesn't start it talking; the mark turns to an E, and interact
## does. After the frog's lines "Help the frog stop the leak" is on the list
## and the frog level starts: the frog hops and its camera shows. Once the
## barrel is mended the item is ticked off and, after a moment, the crabs
## and their camera take over again. The frog has nothing more to say.

const ITEM := &"Help the frog stop the leak"

var failures := 0


func _initialize() -> void:
	var checklist: Node = root.get_node("Checklist")
	var dialogue: Node = root.get_node("Dialogue")
	var world: Node3D = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	var player: Player = world.get_node("Player")
	var wetland: Node3D = world.get_node("FrogWetland")
	var frog: CharacterBody3D = wetland.get_node("Frog")
	var talker: Node3D = frog.get_node("Talker")
	var rig: Node3D = player.get_node("CameraRig")
	await _seconds(2.0)
	_expect(not wetland.active and not frog.enabled, "the frog level waits")
	_expect(talker._marker.visible and talker._marker.text == "?", "a question mark floats over the frog")

	var crab: Node3D = player.get_animals()[0]
	await physics_frame
	crab.global_position = frog.global_position + Vector3(0.7, 0.15, 0.0)
	await _seconds(1.0)
	_expect(not dialogue.is_open(), "walking up doesn't start the frog talking")
	_expect(talker._marker.text == "E", "the mark turns to an E beside the frog")
	_press(&"interact")
	await _seconds(0.3)
	_expect(dialogue.is_open() and dialogue._name.text == "Frog" and dialogue._lines.size() == 3,
			"interact starts the frog talking")
	_expect(not wetland.active, "the level doesn't start while it talks")
	while dialogue.is_open():
		_press(&"interact")
		await _seconds(0.4)
	await _seconds(0.3)
	_expect(checklist.has_item(ITEM) and not checklist.is_checked(ITEM), "\"%s\" is on the list" % ITEM)
	_expect(wetland.active and frog.enabled, "then the frog level starts")
	_expect(frog.camera.current, "the frog's camera shows")
	_expect(not player.active, "the crabs wait")
	_expect(not frog.get_node("Talker")._marker.visible, "no mark over the frog while it hops")

	wetland.return_delay = 0.5
	wetland.recover()
	await _seconds(2.2)
	_expect(wetland.finished and wetland.active, "the barrel is mended; the frog stays a moment")
	_expect(checklist.is_checked(ITEM), "\"%s\" is ticked off" % ITEM)
	await _seconds(1.0)
	_expect(not wetland.active and not frog.enabled, "then the frog level ends")
	_expect(player.active, "the crabs move again")
	_expect(rig.get_node("Pitch/SpringArm3D/Camera3D").current, "the crabs' camera shows")

	await _seconds(0.5)
	_press(&"interact")
	await _seconds(0.3)
	_expect(not dialogue.is_open() and not wetland.active, "the frog has nothing more to say")

	world.queue_free()
	await process_frame
	print("FAILED %d" % failures if failures else "PASSED")
	quit(1 if failures else 0)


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
