extends SceneTree
## Headless run of the hungry bird at the beach flag, in
## main_combined. Run from the project folder:
##   godot --headless --path . -s res://tests/hungry_bird_test.gd
## The bird stands by the beach flag and doesn't join when an animal comes near.
## An animal by the beach flag starts its dialogue, after which "Feed the bird"
## is on the list. A dead fish lies on the ice behind the spike, a prop to
## carry. The grab crab holding it beside the bird doesn't feed it by itself:
## a ring round the bird takes the place of the ability arrow, and Shift
## feeds it. The fish is eaten, the item is ticked off, the bird joins the
## group, and the river fish's task is left alone. Run again with the river
## fish instead, which says "You betrayed me!" before it's eaten, and also
## ticks off "Help the fish get back home!".

const ITEM := &"Feed the bird"
const FISH_ITEM := &"Help the fish get back home!"

var world: Node3D
var player: Player
var grab: GrabCrab
var bird: Bird
var checklist: Node
var dialogue: Node
var failures := 0


func _initialize() -> void:
	checklist = root.get_node("Checklist")
	dialogue = root.get_node("Dialogue")

	print("With the dead fish:")
	await _load()
	var dead_fish: RigidBody3D = world.get_node("DeadFish")
	var fish_start := dead_fish.global_position
	_expect(dead_fish is Grabbable and dead_fish.is_in_group(&"bird_food"),
			"the dead fish is a prop the bird eats")
	_expect(Vector2(fish_start.x, fish_start.z).distance_to(Vector2(28, 13.75)) < 0.5,
			"the dead fish is behind the spike, seen from the island")
	# The floes ride the tide, between about -0.8 and -0.2.
	_expect(fish_start.y > -0.85 and fish_start.y < -0.1,
			"the dead fish rests on the ice (y %.2f)" % fish_start.y)
	await _talk()
	await _seconds(4.0)
	_expect(not checklist.is_checked(ITEM), "nothing is eaten with no food near")
	var drift := Vector2(dead_fish.global_position.x - fish_start.x, dead_fish.global_position.z - fish_start.z).length()
	_expect(drift < 0.1, "the dead fish stays put on the ice as it rides the tide (drifted %.2f m)" % drift)
	await _bring(dead_fish)
	_press(&"ability")
	await _seconds(0.2)
	_expect(not dialogue.is_open(), "the dead fish says nothing")
	await _seconds(0.4)
	_expect(checklist.is_checked(ITEM), "Shift feeds the bird the dead fish: \"Feed the bird\" is ticked off")
	_expect(not grab.held, "the grab crab holds nothing")
	_expect(not player._feed_ring.visible, "the ring is gone")
	_expect(not is_instance_valid(dead_fish), "the dead fish is gone")
	_expect(bird in player.get_animals() and not bird.is_in_group(Player.STRANGER_GROUP),
			"the bird joins the group")
	_expect(not checklist.has_item(FISH_ITEM), "the river fish's task is left alone")
	await _unload()

	print("With the river fish:")
	await _load()
	var fish: RiverFish = world.get_node("RiverFish")
	await _talk()
	fish.show_up(player, grab)
	await _seconds(0.5)
	_expect(dialogue.is_open(), "the river fish speaks")
	while dialogue.is_open():
		_press(&"interact")
		await _seconds(0.4)
	_expect(checklist.has_item(FISH_ITEM) and not checklist.is_checked(FISH_ITEM),
			"\"%s\" is on the list" % FISH_ITEM)
	await _bring(fish)
	_press(&"ability")
	await _seconds(0.3)
	_expect(dialogue.is_open() and dialogue._name.text == "Fish"
			and dialogue._lines == PackedStringArray(["You betrayed me!"]),
			"the river fish says \"You betrayed me!\"")
	_expect(is_instance_valid(fish) and not checklist.is_checked(ITEM), "it isn't eaten while it speaks")
	_expect(not player.active, "the player waits while it speaks")
	await _seconds(0.5)
	while dialogue.is_open():
		_press(&"interact")
		await _seconds(0.4)
	await _seconds(0.4)
	_expect(player.active, "the player moves again")
	_expect(checklist.is_checked(ITEM), "then the bird eats it: \"Feed the bird\" is ticked off")
	_expect(checklist.is_checked(FISH_ITEM), "and \"%s\" is ticked off" % FISH_ITEM)
	_expect(not is_instance_valid(fish), "the river fish is gone")
	_expect(bird in player.get_animals(), "the bird joins the group")
	await _unload()

	print("FAILED %d" % failures if failures else "PASSED")
	quit(1 if failures else 0)


func _load() -> void:
	if checklist.is_node_ready():
		checklist.clear()
	world = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	player = world.get_node("Player")
	grab = player.get_node("GrabCrab")
	bird = world.get_node("HungryBird")
	await _seconds(3.2)
	_expect(bird.is_grounded and bird.global_position.distance_to(world.get_node("Flag").global_position) < 1.1,
			"the bird stands by the beach flag (y %.2f)" % bird.global_position.y)
	_expect(not bird in player.get_animals() and bird.is_in_group(Player.STRANGER_GROUP),
			"the bird waits, a stranger")


func _unload() -> void:
	world.queue_free()
	await process_frame


# Puts the grab crab by the beach flag beside the bird and reads the dialogue
# through.
func _talk() -> void:
	await physics_frame
	grab.global_position = bird.global_position + Vector3(-0.7, 0.15, 0.1)
	var waited := 0.0
	while not dialogue.is_open() and waited < 3.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	_expect(dialogue.is_open(), "an animal by the beach flag starts the bird talking (%.1f s)" % waited)
	_expect(dialogue._name.text == "Bird" and dialogue._lines == PackedStringArray(
			["I am hungry! Find me a fish or something and I will take you anywhere you want!"]),
			"it says it's hungry")
	await _seconds(0.5)
	while dialogue.is_open():
		_press(&"interact")
		await _seconds(0.4)
	await _seconds(0.3)
	_expect(checklist.has_item(ITEM) and not checklist.is_checked(ITEM), "\"Feed the bird\" is on the list")
	_expect(not bird in player.get_animals(), "the bird doesn't join before it's fed")


# Has the grab crab, beside the bird, pick food up, as if it had carried it
# up; checks it isn't eaten by itself and the ring shows instead of the arrow.
func _bring(food: RigidBody3D) -> void:
	_expect(not player._feed_ring.visible, "no ring before there's food")
	await physics_frame
	food.global_position = grab.get_hold_point() + Vector3.UP * 0.05
	food.linear_velocity = Vector3.ZERO
	await physics_frame
	grab.grab(food)
	await _seconds(1.5)
	_expect(grab.held == food, "the grab crab holds the food beside the bird")
	_expect(player.controlled == grab, "the grab crab is steered on its own")
	_expect(not checklist.is_checked(ITEM) and is_instance_valid(food), "the bird doesn't eat it by itself")
	await process_frame
	_expect(player._feed_ring.visible and not player._ability_arrow.visible,
			"a ring takes the place of the ability arrow")
	var off := player._feed_ring.global_position - bird.global_position
	_expect(Vector2(off.x, off.z).length() < 0.05 and absf(off.y) < 0.15,
			"the ring is centred on the bird (%.2f m off)" % off.length())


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
