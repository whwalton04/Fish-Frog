extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/save_slots_test.gd
## Each run has its own directory. The three player slots are never opened.

var failures := 0
var saves: Node
var checklist: Node
var test_dir: String

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok:
		failures += 1

func _settle() -> void:
	await scene_changed
	await physics_frame
	await physics_frame

func _run() -> void:
	saves = root.get_node("SaveSlots")
	checklist = root.get_node("Checklist")
	test_dir = "user://checkpoint-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(test_dir) != OK:
		quit(1)
		return
	saves._storage_pattern = test_dir + "/slot-%d-%d.save"
	_expect(not saves.has_slot(0) and not saves.new_game(4), "invalid slots are rejected")
	_expect(saves.new_game(2) and saves.has_slot(2), "new slot immediately has a checkpoint")
	await _settle()
	var storm = current_scene.get_node("StormOpening")
	storm.finish_opening()
	storm.restore_rescued_bird()
	storm.mountain_crab.drop_at(storm.red.global_position + Vector3.RIGHT * 0.2)
	await physics_frame
	await physics_frame
	var pond: FishPond = current_scene.get_node("FishPond")
	checklist.add_item("Feed the bird")
	storm.bird.get_node("Feeding").feed(pond.fish)
	current_scene.get_node("Flag2").activate(storm.red)
	var frog := current_scene.get_node("FrogWetland")
	frog.bark_collected = true
	checklist.add_item("Save child")
	checklist.check_item(&"Save child")
	checklist.add_item("Temporary task")
	checklist.check_item(&"Temporary task")
	checklist.remove_item(&"Temporary task")
	await create_timer(0.7).timeout
	_expect(saves._latest(2).state.flag == "Flag2", "progress autosaves without opening the menu")
	_expect(saves.continue_game(2), "checkpoint opens")
	await _settle()
	storm = current_scene.get_node("StormOpening")
	var team := current_scene.get_node("Player")
	_expect(Flag.active.name == &"Flag2" and storm.red.global_position.distance_to(Flag.active.global_position) < 1.5, "respawn at saved flag")
	_expect(storm.bird.get_parent() == team and storm.mountain_crab.get_parent() == team, "recruited animals restored")
	_expect(storm.jungle_crab.get_parent() != team and checklist.get_item_text(&"missing_crabs").contains("1/2"), "unfinished rescue preserved")
	_expect(not current_scene.has_node("RiverFish") and checklist.is_checked(&"Feed the bird"), "consumed fish and fed bird agree")
	_expect(saves._completed.has("Temporary task") and not checklist.has_item(&"Temporary task"), "removed checklist row retains completion")
	var child: Grabbable = current_scene.get_node("BarnacleChild")
	var home: Vector3 = current_scene.get_node("ChildDropZone").global_position
	await physics_frame
	_expect(child.global_position.distance_to(home) < 1.0, "rescued child is home")
	child.global_position += Vector3.RIGHT * 4
	child.reset()
	await physics_frame
	await physics_frame
	_expect(child.global_position.distance_to(home) < 1.0, "rally keeps rescued child at home")
	_expect(not current_scene.get_node("FrogWetland/BarkPickup").visible, "collected frog puzzle item stays collected")
	_expect(saves.new_game(3), "second independent slot opens")
	await _settle()
	_expect(not checklist.is_checked(&"Feed the bird") and current_scene.has_node("RiverFish"), "new slot starts fresh")
	_expect(saves.has_slot(2) and not saves.has_slot(1), "other slots are untouched")
	storm = current_scene.get_node("StormOpening")
	storm.finish_opening()
	pond = current_scene.get_node("FishPond")
	pond.fish.show_up(null, storm.red)
	checklist.add_item(pond.checklist_item)
	pond.chapter_delay = 0.0
	pond._arrive()
	_expect(pond.inlet.is_playing() and saves.save_now(), "can save inside the fish chapter")
	saves.continue_game(3)
	await _settle()
	pond = current_scene.get_node("FishPond")
	_expect(pond.done and pond.fish.at_home and not pond.inlet.is_playing(), "delivered fish waits at pond after interrupted chapter")
	pond._start_chapter()
	pond.inlet.leave()
	await process_frame
	frog = current_scene.get_node("FrogWetland")
	checklist.add_item(frog.checklist_item)
	frog.recover()
	await create_timer(2.2).timeout
	_expect(saves.save_now() and saves.continue_game(3), "finished chapters saved")
	await _settle()
	pond = current_scene.get_node("FishPond")
	frog = current_scene.get_node("FrogWetland")
	_expect(pond.fish.get_parent() == current_scene.get_node("Player") and pond.done, "returned fish stays recruited at pond")
	_expect(frog.finished and checklist.is_checked(StringName(frog.checklist_item)), "restored wetland remains complete")
	checklist.add_item("Newest change")
	saves.save_now()
	var newest: Dictionary = saves._latest(3)
	var file := FileAccess.open(saves._storage_pattern % [3, newest.generation % 2], FileAccess.WRITE)
	file.store_8(0)
	file.close()
	_expect(saves._latest(3).generation == newest.generation - 1, "damaged generation falls back to the previous checkpoint")
	_expect(saves.new_game(3), "existing slot can be replaced")
	await _settle()
	_expect(not saves._latest(3).state.started and saves.has_slot(2), "replacement clears only the selected slot")
	saves.active_slot = 0
	for filename in DirAccess.get_files_at(test_dir):
		DirAccess.remove_absolute(test_dir.path_join(filename))
	DirAccess.remove_absolute(test_dir)
	print("Checkpoint failures: ", failures)
	quit(failures)
