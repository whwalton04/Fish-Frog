extends Node
## Island checkpoints. Two generations per slot keep the previous checkpoint
## readable if writing the next one is interrupted.
const ISLAND := "res://maps/island_demo.tscn"
var _storage_pattern := "user://island-slot-%d-%d.save"
const FORMAT := 1

var active_slot := 0
var _island: Node
var _pending: Dictionary
var _loading := false
var _last_state: Dictionary
var _generation := 0
var _poll_time := 0.0
var _animals: Dictionary
var _talkers: Dictionary
var _triggers: Dictionary
var _completed: Dictionary
var _eaten: Array

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().scene_changed.connect(_on_scene_changed)
	var checklist := get_node("/root/Checklist")
	checklist.item_checked.connect(_checked)
	checklist.item_unchecked.connect(_unchecked)

func has_slot(slot: int) -> bool:
	return not _latest(slot).is_empty()

func new_game(slot: int) -> bool:
	if slot < 1 or slot > 3 or _loading:
		return false
	var previous := _latest(slot)
	var initial := {"started": false}
	var generation := int(previous.get("generation", 0)) + 1
	if not _write(slot, generation, initial):
		return false
	return _enter(slot, generation, initial)

func continue_game(slot: int) -> bool:
	if _loading:
		return false
	var saved := _latest(slot)
	if saved.is_empty():
		return false
	return _enter(slot, saved.generation, saved.state)

func _enter(slot: int, generation: int, state: Dictionary) -> bool:
	var dialogue := get_node("/root/Dialogue")
	if dialogue.is_open():
		dialogue._close()
	if get_tree().change_scene_to_file(ISLAND) != OK:
		return false
	active_slot = slot
	_generation = generation
	_loading = true
	_pending = state
	_last_state = state
	_completed = {}
	_eaten = []
	get_tree().paused = false
	get_node("/root/Checklist").clear()
	return true

func _on_scene_changed() -> void:
	_island = get_tree().current_scene
	if not _loading or _island.scene_file_path != ISLAND:
		_island = null
		active_slot = 0
		_loading = false
		return
	# Keep authored paths as IDs even after recruitment reparents the animals.
	_animals.clear()
	_talkers.clear()
	_triggers.clear()
	for node in _island.find_children("*", "Node3D", true, false):
		var path := str(_island.get_path_to(node))
		if "move_direction" in node:
			_animals[path] = node
		if node is Talker:
			_talkers[path] = node
		if node is ChecklistTrigger:
			_triggers[path] = node
		if node is BirdFeeding:
			node.fed.connect(_food_eaten)
	if _pending.started:
		# Terrain3D and the rigid bodies must have entered the physics space.
		await get_tree().physics_frame
		if is_instance_valid(_island):
			_restore(_pending)
	_pending = {}
	_loading = false

func _checked(id: StringName) -> void:
	if is_instance_valid(_island) and not _loading:
		_completed[str(id)] = get_node("/root/Checklist").get_item_text(id)
		if id == &"Save child":
			_set_child_home(false)

func _unchecked(id: StringName) -> void:
	if not _loading:
		_completed.erase(str(id))

func _food_eaten(food: Node3D) -> void:
	_eaten.append(str(food.name))

func _process(delta: float) -> void:
	if active_slot == 0 or _loading or not is_instance_valid(_island):
		return
	_poll_time += delta
	if _poll_time >= 0.4:
		_poll_time = 0
		save_now()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_now()

func save_now() -> bool:
	if active_slot == 0 or _loading or not is_instance_valid(_island) or not _island.is_inside_tree():
		return false
	var state := _snapshot()
	if state == _last_state:
		return true
	if not _write(active_slot, _generation + 1, state):
		return false
	_generation += 1
	_last_state = state
	return true

func _snapshot() -> Dictionary:
	var storm = _island.get_node("StormOpening")
	if storm.phase < storm.Phase.SEARCH:
		return {"started": false}
	var player: Player = _island.get_node("Player")
	var roster: Array[String] = []
	for path: String in _animals:
		var animal: Variant = _animals[path]
		if is_instance_valid(animal) and animal.get_parent() == player:
			roster.append(path)
	var checklist := get_node("/root/Checklist")
	var items := {}
	for id: StringName in checklist.get_item_ids():
		items[str(id)] = checklist.get_item_text(id)
		if checklist.is_checked(id):
			_completed[str(id)] = items[str(id)]
	var fish: Variant = _island.get_node("FishPond").fish
	return {
		"started": true,
		"flag": str(_island.get_path_to(Flag.active)) if is_instance_valid(Flag.active) else "",
		"roster": roster,
		"items": items,
		"completed": _completed.duplicate(),
		"talked": _done_paths(_talkers),
		"triggered": _done_paths(_triggers),
		"bird_rescued": storm.phase >= storm.Phase.FLY_OUT,
		"eaten": _eaten.duplicate(),
		"net_cut": checklist.is_checked(&"Cut the fishing net"),
		"fish_returned": is_instance_valid(fish) and fish.at_home,
		"frog": _island.get_node("FrogWetland").checkpoint_state(),
	}

func _done_paths(nodes: Dictionary) -> Array[String]:
	var done: Array[String] = []
	for path: String in nodes:
		var node: Variant = nodes[path]
		if is_instance_valid(node) and node._done:
			done.append(path)
	return done

func _restore(state: Dictionary) -> void:
	var storm = _island.get_node("StormOpening")
	var player: Player = _island.get_node("Player")
	storm.finish_opening()
	if state.bird_rescued:
		storm.restore_rescued_bird()
	_eaten.assign(state.eaten)
	for id in _eaten:
		var food := _island.get_node_or_null(NodePath(id))
		if food and food.is_in_group(&"bird_food"):
			food.queue_free()
	var pond: FishPond = _island.get_node("FishPond")
	var fish := pond.fish
	if "RiverFish" not in _eaten and ("RiverFish/Talker" in state.talked or state.fish_returned):
		fish.show_up(null, storm.red)
		fish.linear_velocity = Vector3.ZERO
		if state.fish_returned:
			pond.restore_delivery("RiverFish" in state.roster)
	for path in state.talked:
		var talker: Variant = _talkers.get(path)
		if is_instance_valid(talker):
			talker.restore_conversation()
	for path in state.triggered:
		if _triggers.has(path):
			_triggers[path]._done = true
	var flag: Flag
	if state.flag != "":
		flag = _island.get_node_or_null(NodePath(state.flag)) as Flag
	var spawn: Vector3 = flag.get_top() if flag else storm.cove_start
	var index := 0
	for path in state.roster:
		var animal: Node3D = _animals.get(path)
		if not is_instance_valid(animal) or animal.is_queued_for_deletion():
			continue
		player.add_animal(animal)
		if animal.has_method("drop_at"):
			var offset := Vector3.RIGHT.rotated(Vector3.UP, index * 2.4) * sqrt(float(index)) * 0.17
			animal.drop_at(spawn + Vector3.UP * 0.2 + offset)
			index += 1
	if flag:
		flag.activate()
		flag.crabs.assign(player.get_animals())
		flag._show_saved()
		player.get_node("CameraRig").snap_to_rally(spawn + Vector3.UP * player.rally_drop_height)
	if state.net_cut:
		var net := _island.get_node("TidalInlet")
		net.fish_freed = true
		net.trapped_fish.hide()
	var checklist := get_node("/root/Checklist")
	checklist.clear()
	_completed = state.completed.duplicate()
	for id: String in state.items:
		checklist.add_item(state.items[id], StringName(id))
	# Replay checks for gameplay listeners, including the barnacle crab's leash.
	for id: String in _completed:
		var visible_item: bool = checklist.has_item(StringName(id))
		if not visible_item:
			checklist.add_item(_completed[id], StringName(id))
		checklist.check_item(StringName(id))
		if not visible_item:
			checklist.remove_item(StringName(id))
	if _completed.has("Save child"):
		_set_child_home(true)
	var frog := _island.get_node("FrogWetland")
	frog.restore_checkpoint(state.frog)
	if frog.finished:
		checklist.check_item(StringName(frog.checklist_item))

func _set_child_home(return_home: bool) -> void:
	var child: Grabbable = _island.get_node("BarnacleChild")
	var drop_zone: Node3D = _island.get_node("ChildDropZone")
	child.set_reset_position(drop_zone.global_position + Vector3.UP * 0.15)
	if return_home:
		child.reset()

func _latest(slot: int) -> Dictionary:
	var latest := {}
	if slot < 1 or slot > 3:
		return latest
	for bank in 2:
		var path := _storage_pattern % [slot, bank]
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if not file or file.get_length() > 1024 * 1024 or file.get_length() < 8:
			continue
		var record: Variant = file.get_var(false)
		if record is Dictionary and record.get("version") == FORMAT and record.get("generation") is int \
				and record.get("state") is Dictionary and record.state.get("started") is bool \
				and record.generation > latest.get("generation", 0):
			if record.state.started:
				var state: Dictionary = record.state
				if not (state.get("flag") is String and state.get("roster") is Array and state.get("talked") is Array
						and state.get("items") is Dictionary and state.get("completed") is Dictionary
						and state.get("triggered") is Array and state.get("frog") is Dictionary
						and state.get("eaten") is Array and state.get("net_cut") is bool
						and state.get("fish_returned") is bool and state.get("bird_rescued") is bool):
					continue
			latest = record
	return latest

func _write(slot: int, generation: int, state: Dictionary) -> bool:
	var path := _storage_pattern % [slot, generation % 2]
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return false
	file.store_var({"version": FORMAT, "generation": generation, "state": state})
	file.flush()
	var success := file.get_error() == OK
	file.close()
	return success and DirAccess.rename_absolute(path + ".tmp", path) == OK
