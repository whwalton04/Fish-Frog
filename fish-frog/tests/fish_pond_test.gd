extends SceneTree
## Headless run of the group switcher and the fish's pond in main_combined.
## Run from the project folder:
##   godot --headless --path . -s res://tests/fish_pond_test.gd
## With one animal the switcher along the bottom is hidden; with two it
## shows the one each arrow would switch to, in the bottom-left and
## bottom-right corners, each a still picture in its colour, and follows
## along as the arrows switch. Once the fish has shown itself, a ring marks
## the middle of the dammed pond; the fish set down in the water inside it
## is home: the fish chapter plays, and when it's over the fish is one of
## the animals, swimming in the pond, steered like the rest, switched to
## from the switcher, and left there by the rally.

const ITEM := &"Help the fish get back home!"
const BANK_SIDE := Vector3(4.2, -0.2, 15.1)

var world: Node3D
var player: Player
var grab: GrabCrab
var barnacle: BarnacleCrab
var switcher: GroupSwitcher
# Untyped: RiverFish's Talker needs the Dialogue autoload to load.
var fish: Node3D
var pond: Node3D
var inlet: Node
var checklist: Node
var failures := 0


func _initialize() -> void:
	world = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	player = world.get_node("Player")
	grab = player.get_node("GrabCrab")
	barnacle = world.get_node("BarnacleCrab2")
	switcher = player.get_node("GroupSwitcher")
	fish = world.get_node("RiverFish")
	pond = world.get_node("FishPond")
	inlet = pond.get_node("TidalInlet")
	checklist = root.get_node("Checklist")

	await _seconds(3.2)
	_expect(player.active, "the player moves once the fade is in")
	_expect(not switcher.is_shown(), "with one animal the switcher is hidden")
	_expect(not pond._visual.visible, "the pond's ring is hidden before the fish has shown itself")

	# A second animal: the switcher comes up.
	barnacle.get_node("Talker").free()
	player.add_animal(barnacle)
	barnacle.drop_at(BANK_SIDE)
	grab.drop_at(BANK_SIDE + Vector3(0.6, 0.25, 0.0))
	await _seconds(0.6)
	_expect(switcher.is_shown(), "with two animals the switcher shows")
	var shown := switcher.get_shown_animals()
	_expect(shown[0] == player.get_neighbour(-1) and shown[1] == player.get_neighbour(1),
			"left is who ← switches to, right who → does (%s, %s)" % [_name(shown[0]), _name(shown[1])])
	_expect(switcher._sides[0].camera.cull_mask == GroupSwitcher.LAYERS[0]
			and switcher._sides[1].camera.cull_mask == GroupSwitcher.LAYERS[1],
			"each picture shows only its own animal's layer")
	var tagged := true
	for i in 2:
		for mesh in shown[i].find_children("*", "MeshInstance3D", true, false):
			if mesh.visible and not mesh.layers & GroupSwitcher.LAYERS[i]:
				tagged = false
	_expect(tagged, "the pictured animals' meshes are on their side's layer")
	_expect(switcher._sides[0].icon.material.get_shader_parameter(&"fill") == GroupSwitcher.color_of(shown[0]),
			"the picture is filled with the animal's colour")
	await _seconds(0.3)
	# UPDATE_ONCE: the rendering server draws it once and then stops.
	_expect(switcher._sides[0].viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS
			and switcher._sides[1].viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS,
			"the picture is taken once, not kept live")
	var screen: Vector2 = switcher._canvas.get_viewport_rect().size
	var rects: Array[Rect2] = switcher._rects()
	_expect(rects[0].position.x < screen.x * 0.15 and rects[1].end.x > screen.x * 0.85,
			"the left picture is in the bottom-left corner, the right in the bottom-right")

	var right: Node3D = shown[1]
	_press(&"control_next")
	await _seconds(0.3)
	_expect(player.controlled == right, "→ switches to the animal on the right")
	shown = switcher.get_shown_animals()
	_expect(shown[0] == player.get_neighbour(-1) and shown[1] == player.get_neighbour(1),
			"the pictures move along (%s, %s)" % [_name(shown[0]), _name(shown[1])])
	_expect(GroupSwitcher.name_of(barnacle) == "Barnacle crab" and GroupSwitcher.name_of(fish) == "Fish"
			and GroupSwitcher.name_of(null) == "Group", "the animals' names read well")

	# While someone talks the switcher goes.
	var dialogue := root.get_node("Dialogue")
	dialogue.say("Test", PackedStringArray(["Hello."]))
	player.active = false
	await _seconds(0.5)
	_expect(not switcher.is_shown() and switcher._in < 0.1, "the switcher hides while someone talks")
	dialogue.advance()
	dialogue.advance()
	player.active = true
	await _seconds(0.3)

	# The fish shows itself; the pond's ring comes up. (Its Talker would put
	# the item on the list.)
	fish.get_node("Talker").free()
	checklist.add_item(String(ITEM))
	fish.show_up(player, barnacle)
	await _seconds(1.0)
	_expect(pond._visual.visible and pond._shown > 0.9, "once the fish has shown itself, the pond's ring shows")
	var water: Water = fish.water
	var spot: Vector3 = pond.global_position
	var level := water.height_at(spot)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(spot.x, level + 2.0, spot.z),
			Vector3(spot.x, level - 6.0, spot.z), 1))
	var bed: float = hit.position.y if hit else -INF
	# The pond's bed is flat, about 0.2 m under the water at low tide.
	_expect(level - bed > 0.15 and not water.in_hole(spot),
			"the ring is on water deep enough to swim in (%.2f m deep)" % (level - bed))
	_expect(absf(pond._visual.global_position.y - level) < 0.1, "the ring lies on the water")

	# Set down just outside the ring, it isn't home.
	_put_fish(spot + Vector3(pond.radius + 0.6, 0.0, 0.0), level - 0.2)
	await _seconds(1.5)
	_expect(not pond.done and not fish.at_home, "the fish outside the ring isn't home")

	# In the middle of the ring it is, and the chapter plays.
	_put_fish(spot, level - 0.2)
	var waited := 0.0
	while not inlet.is_playing() and waited < 4.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	_expect(fish.at_home and pond.done, "the fish in the ring is home")
	_expect(inlet.is_playing(), "the fish chapter plays (after %.1f s)" % waited)
	_expect(world.process_mode == Node.PROCESS_MODE_DISABLED, "the island waits meanwhile")
	_expect(not fish.is_in_group(Grabbable.GROUP) and not fish.is_in_group(&"bird_food"),
			"home, the fish is no longer a prop or food")
	_expect(not fish in player.get_animals(), "it isn't one of the animals until its chapter is over")
	await _seconds(0.5)
	inlet.leave()
	await _seconds(0.3)
	_expect(not inlet.is_playing() and world.process_mode != Node.PROCESS_MODE_DISABLED,
			"after the chapter the island carries on")
	_expect(fish in player.get_animals() and fish in player.get_cycle(), "the fish is one of the animals now")
	_expect(checklist.is_checked(ITEM), "%s is ticked off" % ITEM)
	await _seconds(1.0)
	_expect(not pond._visual.visible, "the ring is gone")
	_expect(fish.is_wet() and pond.is_in_ring(fish.global_position), "the fish stays in the pond")

	# Switched to with the arrows, and in the switcher's pictures.
	var found := false
	for i in player.get_cycle().size():
		if fish in switcher.get_shown_animals():
			found = true
		if player.controlled == fish:
			break
		_press(&"control_next")
		await _seconds(0.2)
	_expect(found, "the fish turns up in the switcher's pictures")
	_expect(player.controlled == fish, "the arrows switch to the fish")

	# Steered, it swims, and stays in the water.
	var from: Vector3 = fish.global_position
	var rig: Node3D = player.get_node("CameraRig")
	rig._yaw = 0.0
	Input.action_press(&"move_forward")
	await _seconds(1.5)
	Input.action_release(&"move_forward")
	var moved := Vector2(fish.global_position.x - from.x, fish.global_position.z - from.z).length()
	_expect(moved > 0.4, "steered, the fish swims (%.2f m)" % moved)
	_expect(fish.is_wet(), "it keeps in the water")
	await _seconds(0.5)
	var left_at: Vector3 = fish.global_position
	await _seconds(2.0)
	_expect(fish.global_position.distance_to(left_at) < 0.3,
			"left alone while it's steered, it holds where it is (%.2f m)" % fish.global_position.distance_to(left_at))

	# Steered toward the shore, it stops in the shallows.
	Input.action_press(&"move_back")
	await _seconds(8.0)
	Input.action_release(&"move_back")
	_expect(fish.is_wet(), "steered at the shore, it stops in the water")
	await _seconds(float(fish.water.period))
	_expect(fish.is_wet(), "and stays in it as the tide goes out")

	# The rally leaves it in the pond.
	var before: Vector3 = fish.global_position
	var flag: Flag = world.get_node("Flag2")
	Flag.active = flag
	flag.crabs.clear()
	_press(&"rally")
	await _seconds(2.0)
	_expect(fish.global_position.distance_to(before) < 0.5 and fish.is_wet(), "the rally leaves the fish in the pond")
	_expect(grab.global_position.distance_to(flag.global_position) < 1.5, "while the crabs drop onto the flag")

	print("fish_pond_test: ", "OK" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures else 0)


func _put_fish(at: Vector3, y: float) -> void:
	var where := Transform3D(Basis(), Vector3(at.x, y, at.z))
	PhysicsServer3D.body_set_state(fish.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, where)
	PhysicsServer3D.body_set_state(fish.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	fish.global_transform = where


func _name(animal: Node3D) -> String:
	return GroupSwitcher.name_of(animal)


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _seconds(seconds: float) -> void:
	await create_timer(seconds).timeout


func _expect(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
