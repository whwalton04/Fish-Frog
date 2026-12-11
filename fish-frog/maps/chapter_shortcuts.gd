extends Node
## Shortcuts that jump straight into a chapter, without meeting its animal
## first: Ctrl+Shift+F starts the frog level, Ctrl+Shift+I the fish
## chapter. Either one leaves the other first if it's playing. Runs while
## the island is paused, so it works from inside the fish chapter too.

## The frog wetland level (maps/frog/hope/level.gd).
@export var frog_level: Node
## The fish chapter's entry (maps/fish_chapter/inlet.gd).
@export var fish_inlet: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo or not key.ctrl_pressed or not key.shift_pressed:
		return
	match key.physical_keycode:
		KEY_F:
			get_viewport().set_input_as_handled()
			start_frog.call_deferred()
		KEY_I:
			get_viewport().set_input_as_handled()
			start_fish.call_deferred()


## Starts the frog level, putting its task on the Checklist as talking to
## the frog would. Pressed again while it plays, it hands back to the crabs.
func start_frog() -> void:
	if not is_instance_valid(frog_level):
		return
	if frog_level.active:
		frog_level.deactivate()
		return
	if _fish_playing():
		fish_inlet.leave()
	var dialogue := get_node_or_null(^"/root/Dialogue")
	if dialogue and dialogue.has_method("is_open") and dialogue.is_open():
		return
	await _skip_opening_fade()
	if not frog_level.activate():
		return
	var checklist := get_node_or_null(^"/root/Checklist")
	if checklist and frog_level.checklist_item != "":
		checklist.add_item(frog_level.checklist_item)


## Starts the fish chapter from its beginning.
func start_fish() -> void:
	if not is_instance_valid(fish_inlet) or _fish_playing():
		return
	if is_instance_valid(frog_level) and frog_level.active:
		frog_level.deactivate()
	await _skip_opening_fade()
	fish_inlet.start()


## Ends the GameStart fade now, so its black doesn't cover a chapter and it
## doesn't hand control back to the crabs later, while the frog is hopping.
func _skip_opening_fade() -> void:
	var storm := get_parent().get_node_or_null("StormOpening")
	if storm and storm.phase < storm.Phase.SEARCH:
		# Settle the restored bodies before a chapter pauses island physics.
		await get_tree().physics_frame
		storm.finish_opening()
		await get_tree().physics_frame
	for node in get_parent().get_children():
		if node is GameStart:
			node.queue_free()
			var player: Player = node.player
			if is_instance_valid(player):
				player.active = true


func _fish_playing() -> bool:
	return is_instance_valid(fish_inlet) and fish_inlet.is_playing()
