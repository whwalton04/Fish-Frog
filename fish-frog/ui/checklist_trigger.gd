@tool
class_name ChecklistTrigger
extends Area3D
## Changes the Checklist when one of the animals walks, swims or flies into
## it: drop one in a map with a CollisionShape3D child for the area.
##
## ADD puts text on the list ("Head to the lighthouse"), CHECK ticks it off
## (adding it first if it isn't there, so finding somewhere new can show up
## already done), and REMOVE takes it off. Triggers can share an id: one at
## the dock might ADD "Cross the bridge" and another past the bridge CHECK it.
## "Find the bird!" starts on the list (see the Checklist's starting_items),
## so a CHECK trigger round the bird with that text ticks it off.

enum Action { ADD, CHECK, REMOVE }

@export var action := Action.CHECK
## The item's text, which is also its id unless id is set.
@export var text := ""
## Which item; the text when empty.
@export var id: StringName = &""
## For CHECK: seconds after the tick before the item comes off the list; less
## than 0 keeps it on.
@export var remove_after := -1.0
## Only the first time an animal enters.
@export var one_shot := true
## Bodies in this group set it off. The Player puts its animals in "animals".
@export var body_group: StringName = &"animals"

var _done := false


func _init() -> void:
	# Defaults for a new one; a scene's own values replace these. Layer 2 is
	# the animals.
	collision_layer = 0
	collision_mask = 2
	monitorable = false


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if text == "" and id == &"":
		warnings.append("Set text (or id) to say which checklist item this changes.")
	if action == Action.ADD and text == "":
		warnings.append("ADD needs text to show.")
	return warnings


## Does the action now, as if an animal had entered.
func trigger() -> void:
	if one_shot and _done:
		return
	_done = true
	var checklist := get_node_or_null(^"/root/Checklist")
	if not checklist:
		return
	var item_id := id if id != &"" else StringName(text)
	match action:
		Action.ADD:
			checklist.add_item(text, item_id)
		Action.CHECK:
			if not checklist.has_item(item_id) and text != "":
				checklist.add_item(text, item_id)
			checklist.check_item(item_id, remove_after)
		Action.REMOVE:
			checklist.remove_item(item_id)


func _on_body_entered(body: Node3D) -> void:
	if body_group == &"" or body.is_in_group(body_group):
		trigger()
