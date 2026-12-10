extends SceneTree
## Headless run of the chapter shortcuts in main_combined. Run from the
## project folder:
##   godot --headless --path . -s res://tests/chapter_shortcuts_test.gd
## Ctrl+Shift+F, straight away during the opening fade and without talking to
## the frog, starts the frog level and puts its task on the list; pressed
## again it hands back to the crabs. Ctrl+Shift+I starts the fish chapter,
## from the frog level too; Ctrl+Shift+F from the fish chapter leaves it for
## the frog. Plain F and I do nothing of the sort.

var failures := 0


func _initialize() -> void:
	var checklist: Node = root.get_node("Checklist")
	var world: Node3D = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	var player: Player = world.get_node("Player")
	var wetland: Node3D = world.get_node("FrogWetland")
	var inlet: Node = world.get_node("FishPond/TidalInlet")
	var item := StringName(wetland.checklist_item)
	await _frames(5)

	_key(KEY_F, false)
	_key(KEY_I, false)
	await _frames(5)
	_expect(not wetland.active and not inlet.is_playing(), "plain F and I start nothing")

	_key(KEY_F)
	await _frames(5)
	_expect(wetland.active and wetland.frog.enabled, "Ctrl+Shift+F starts the frog level during the fade")
	_expect(not player.active, "the crabs wait")
	_expect(checklist.has_item(item), "the frog's task is on the list")
	await _seconds(3.0)
	_expect(wetland.active and not player.active, "the end of the fade doesn't wake the crabs")

	_key(KEY_F)
	await _frames(5)
	_expect(not wetland.active and player.active, "Ctrl+Shift+F again hands back to the crabs")

	_key(KEY_F)
	await _frames(5)
	_key(KEY_I)
	await _frames(5)
	_expect(inlet.is_playing() and not wetland.active, "Ctrl+Shift+I leaves the frog for the fish chapter")
	_expect(world.process_mode == Node.PROCESS_MODE_DISABLED, "the island waits")

	_key(KEY_F)
	await _frames(5)
	_expect(not inlet.is_playing() and wetland.active, "Ctrl+Shift+F from the fish chapter starts the frog")
	_expect(world.process_mode != Node.PROCESS_MODE_DISABLED, "the island carries on")

	world.queue_free()
	await process_frame
	print("FAILED %d" % failures if failures else "PASSED")
	quit(1 if failures else 0)


func _key(code: Key, chord := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.ctrl_pressed = chord
	event.shift_pressed = chord
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate()
	release.pressed = false
	Input.parse_input_event(release)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _seconds(time: float) -> void:
	await create_timer(time).timeout


func _expect(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
