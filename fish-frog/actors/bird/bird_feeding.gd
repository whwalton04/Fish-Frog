class_name BirdFeeding
extends Node3D
## Makes the animal it's put under hungry. Once its item is on the Checklist
## (put there by its Talker, say), an animal steered on its own that comes
## within reach holding food (a GrabCrab's held prop) can feed it with the
## ability action (shift): the Player rings the hungry animal instead of
## marking the ability's arrow, and calls take_from(). Food with last_words
## says them first. Then the food is eaten, the item is ticked off, along
## with any item also_check gives for that food, and the animal joins the
## player's group.
##
## Food is anything in food_group, such as a DeadFish or a RiverFish. Put
## the animal in the `strangers` group too, so it doesn't join before then.

signal fed(food: Node3D)

const GROUP := &"feeders"

## The Checklist item (its text, which is its id) feeding ticks off. It
## can't be fed until it's on the list.
@export var item := "Feed the bird"
## What counts as food.
@export var food_group: StringName = &"bird_food"
## How near an animal holding food comes to it to feed it (m).
@export_range(0.1, 3.0, 0.05) var reach := 1.0
## Radius of the ring round it while it can be fed (m).
@export_range(0.05, 1.0, 0.01) var ring_radius := 0.3
## Where the ring's middle is, above its origin (m).
@export_range(-1.0, 1.0, 0.01) var ring_height := 0.05
## Food that ticks off another item as well when eaten, and that item: the
## river fish's own task, say.
@export var also_check: Dictionary[NodePath, String] = {}
## Food that says something just before it's eaten, and what, under the name
## its Talker speaks with.
@export var last_words: Dictionary[NodePath, String] = {}
## The animal it's under joins the player's group once fed.
@export var join_after := true

# Seconds the food takes to fly into its beak.
const GULP_TIME := 0.25

var _feeding := false


func _ready() -> void:
	add_to_group(GROUP)


## The food `animal` holds that it would eat now, or null: while its item is
## on the list and not ticked off, with `animal` within reach and nobody
## talking.
func food_from(animal: Node3D) -> Node3D:
	if _feeding or not is_instance_valid(animal) or not "held" in animal:
		return null
	var food := animal.held as Node3D
	if not is_instance_valid(food) or food.is_queued_for_deletion() or not food.is_in_group(food_group):
		return null
	var checklist := get_node_or_null(^"/root/Checklist")
	if not checklist or not checklist.has_item(StringName(item)) \
			or checklist.is_checked(StringName(item)):
		return null
	var dialogue := get_node_or_null(^"/root/Dialogue")
	if dialogue and dialogue.is_open():
		return null
	if animal.global_position.distance_to(global_position) > reach:
		return null
	return food


## The middle of the ring round it.
func get_ring_center() -> Vector3:
	return global_position + Vector3.UP * ring_height


## Takes the food `animal` holds and eats it, after its last words if it
## has any. Does nothing if food_from() gives none.
func take_from(animal: Node3D) -> void:
	var food := food_from(animal)
	if not food:
		return
	_feeding = true
	var words := _lookup(last_words, food)
	if words != "":
		await _say_last_words(food, words)
	_feeding = false
	if is_instance_valid(food) and not food.is_queued_for_deletion():
		feed(food)


## Eats food now: ticks the items off and has the animal join.
func feed(food: Node3D) -> void:
	var extra := _lookup(also_check, food)
	_gulp(food)
	var checklist := get_node_or_null(^"/root/Checklist")
	if checklist:
		checklist.check_item(StringName(item))
		if extra != "":
			checklist.add_item(extra)
			checklist.check_item(StringName(extra))
	var animal := get_parent() as Node3D
	var player := Player.find(get_tree())
	if join_after and player and animal and "move_direction" in animal:
		player.add_animal(animal)
	fed.emit(food)


func _lookup(table: Dictionary[NodePath, String], food: Node3D) -> String:
	for path in table:
		if get_node_or_null(path) == food:
			return table[path]
	return ""


# The food has its say, framed close up, while the player waits.
func _say_last_words(food: Node3D, words: String) -> void:
	var dialogue := get_node_or_null(^"/root/Dialogue")
	if not dialogue:
		return
	var speaker := ""
	for child in food.get_children():
		if "speaker_name" in child:
			speaker = child.speaker_name
	if not dialogue.say(speaker, PackedStringArray([words])):
		return
	var player := Player.find(get_tree())
	var was_active := player.active if player else false
	if player:
		player.active = false
	var rig := player.get_node_or_null(^"CameraRig") if player else null
	if rig:
		rig.frame_shot(food, true)
	await dialogue.finished
	if rig:
		rig.end_shot(get_parent() as Node3D)
	if is_instance_valid(player):
		player.active = was_active


# Out of whoever carries it, out of reach of anyone else, and into the
# beak; then gone.
func _gulp(food: Node3D) -> void:
	food.remove_from_group(food_group)
	food.remove_from_group(Grabbable.GROUP)
	var carrier: Variant = food.get("carrier")
	if is_instance_valid(carrier) and carrier.has_method("release"):
		carrier.release()
	if food is RigidBody3D:
		food.freeze = true
		food.collision_layer = 0
		food.collision_mask = 0
	var tween := food.create_tween()
	tween.tween_property(food, "global_position", global_position + Vector3.UP * 0.12, GULP_TIME)
	tween.tween_callback(food.queue_free)
