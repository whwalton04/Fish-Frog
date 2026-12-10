extends SceneTree
## Headless checks for the Checklist autoload and ChecklistTrigger. Run from
## the project folder:
##   godot --headless --path . -s res://tests/checklist_test.gd
## With SHOTS=<folder> (and a window, not --headless) it also saves
## screenshots of each animation part-way through to that folder.

var checklist: Node
var failures := 0
var shots := OS.get_environment("SHOTS")


func _initialize() -> void:
	await process_frame
	checklist = root.get_node("Checklist")
	if shots != "":
		var backdrop := ColorRect.new()
		backdrop.color = Color(0.45, 0.68, 0.82)
		backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
		backdrop.size = root.size
		root.add_child(backdrop)
		root.move_child(backdrop, 0)
	_expect(checklist.get_item_ids().is_empty(), "starts empty")
	_expect(checklist.add_item("Find the bird!"), "add the first item")
	await _wait(0.8, "01_started")

	_expect(checklist.add_item("Reach the twin peaks", &"peaks"), "add returns true")
	_expect(not checklist.add_item("Reach the twin peaks", &"peaks"), "adding the same id again does nothing")
	checklist.add_item("Splash in the waterfall")
	await _wait(0.12, "02_adding")
	await _wait(0.8, "03_added")
	_expect(checklist.get_item_ids() == [&"Find the bird!", &"peaks", &"Splash in the waterfall"],
			"items in order, got %s" % [checklist.get_item_ids()])

	_expect(checklist.check_item(&"Find the bird!"), "check returns true")
	_expect(not checklist.check_item(&"Find the bird!"), "checking twice does nothing")
	_expect(not checklist.check_item(&"nope"), "checking a missing id does nothing")
	_expect(checklist.is_checked(&"Find the bird!"), "is_checked after check")
	await _wait(0.15, "04_checking")
	await _wait(0.6, "05_checked")

	_expect(checklist.remove_item(&"peaks"), "remove returns true")
	_expect(not checklist.has_item(&"peaks"), "removed id is gone at once")
	await _wait(0.2, "06_removing")
	await _wait(0.6, "07_removed")
	_expect(checklist.get_item_ids() == [&"Find the bird!", &"Splash in the waterfall"],
			"remaining items, got %s" % [checklist.get_item_ids()])

	_expect(checklist.uncheck_item(&"Find the bird!"), "uncheck returns true")
	_expect(not checklist.is_checked(&"Find the bird!"), "unchecked")
	_expect(checklist.set_item_text(&"Splash in the waterfall", "Splash in BOTH waterfalls"), "set text")
	await _wait(0.6, "08_unchecked")

	# Check with remove_after: gone after the tick plus the delay.
	checklist.check_item(&"Splash in the waterfall", 0.3)
	await _wait(0.5)
	_expect(checklist.has_item(&"Splash in the waterfall"), "still there before remove_after")
	await _wait(0.6)
	_expect(not checklist.has_item(&"Splash in the waterfall"), "gone after remove_after")

	# A CHECK trigger adds its item if missing, then ticks it, once.
	var trigger := ChecklistTrigger.new()
	trigger.text = "Found the hidden cove"
	root.add_child(trigger)
	_expect(trigger.collision_mask == 2 and trigger.collision_layer == 0, "trigger watches the animals layer")
	var counts := {"checked": 0}
	checklist.item_checked.connect(func(_id: StringName) -> void: counts.checked += 1)
	trigger.trigger()
	trigger.trigger()
	_expect(checklist.is_checked(&"Found the hidden cove"), "trigger added and checked its item")
	_expect(counts.checked == 1, "one-shot trigger fired once")
	await _wait(1.2, "09_trigger")

	# A body that isn't an animal doesn't set it off.
	var remove_trigger := ChecklistTrigger.new()
	remove_trigger.action = ChecklistTrigger.Action.REMOVE
	remove_trigger.text = "Found the hidden cove"
	root.add_child(remove_trigger)
	var stranger := StaticBody3D.new()
	root.add_child(stranger)
	remove_trigger.body_entered.emit(stranger)
	_expect(checklist.has_item(&"Found the hidden cove"), "non-animal body ignored")
	stranger.add_to_group(&"animals")
	remove_trigger.body_entered.emit(stranger)
	_expect(not checklist.has_item(&"Found the hidden cove"), "animal body removes it")

	checklist.clear()
	await _wait(1.0, "10_cleared")
	_expect(checklist.get_item_ids().is_empty(), "clear empties the list")
	_expect(checklist._list.get_child_count() == 1, "left items freed (only the title remains)")
	_expect(is_zero_approx(checklist._title.modulate.a), "title hidden when empty")

	print("checklist_test: %s" % ("PASS" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _wait(seconds: float, shot := "") -> void:
	await create_timer(seconds).timeout
	if shot != "" and shots != "":
		await process_frame
		var image := root.get_texture().get_image()
		image.get_region(Rect2i(0, 0, 560, 260)).save_png("%s/%s.png" % [shots, shot])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
	else:
		print("ok   ", what)
