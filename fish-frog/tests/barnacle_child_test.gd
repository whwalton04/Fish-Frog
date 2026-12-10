extends SceneTree
## Headless run through the barnacle crab's task in main_combined. Run from
## the project folder:
##   godot --headless --path . -s res://tests/barnacle_child_test.gd
## The grab crab walks up to the barnacle crab, which only joins once it has
## spoken; its second page shows the child on the rock close up. Then "Save
## child" is on the list, the drop zone glows, and the barnacle crab can't be
## walked out of its leash. The child dropped in the zone ticks the item off,
## the glow goes, the leash lets go and the child is still a loose prop.
## Last, a flag saves only the animals brought to it, with a sphere for each,
## and the rally drops only those back onto it.

const ITEM := &"Save child"

var world: Node3D
var player: Player
var grab: GrabCrab
var parent: ContactCrab
var child: RigidBody3D
var zone: Area3D
var leash: Node3D
var rig: Node3D
var failures := 0


func _initialize() -> void:
	world = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	player = world.get_node("Player")
	grab = player.get_node("GrabCrab")
	parent = world.get_node("BarnacleCrab2")
	child = world.get_node("BarnacleChild")
	zone = world.get_node("ChildDropZone")
	leash = world.get_node("BarnacleLeash")
	rig = player.get_node("CameraRig")
	var checklist: Node = root.get_node("Checklist")
	var dialogue: Node = root.get_node("Dialogue")
	await _seconds(3.2)

	# Walk up to the barnacle crab from the beach to its east.
	await physics_frame
	grab.global_position = parent.global_position + Vector3(2.0, 0.3, 0.0)
	await _seconds(0.5)
	_expect(not parent in player.get_animals(), "the barnacle crab doesn't join before it has spoken")
	rig.look_along(Basis.looking_at(parent.global_position - grab.global_position))
	Input.action_press(&"move_forward")
	var waited := 0.0
	while not dialogue.is_open() and waited < 6.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	Input.action_release(&"move_forward")
	_expect(dialogue.is_open(), "the barnacle crab speaks (%.1f s)" % waited)
	_expect(rig._shot_target == parent and not rig._shot_alone, "the first page frames the two")
	await _seconds(0.5)
	_press(&"interact")
	await _seconds(0.3)
	_press(&"interact")
	await _seconds(1.5)
	_expect(rig._shot_target == child and rig._shot_alone, "the second page shows the child")
	_expect(rig.global_position.distance_to(child.global_position) < 0.6,
			"the camera has gone over to the rock (%.2f m off)" % rig.global_position.distance_to(child.global_position))
	while dialogue.is_open():
		_press(&"interact")
		await _seconds(0.3)
	await _seconds(0.3)
	_expect(checklist.has_item(ITEM), "Save child is on the list")
	_expect(parent in player.get_animals(), "the barnacle crab joins")
	_expect(zone._glow and zone._glow.visible, "the drop zone glows")
	_expect(zone.collision_mask == child.collision_layer, "the drop zone watches the child's layer (mask %d, layer %d)" % [zone.collision_mask, child.collision_layer])

	# The barnacle crab can't be walked away from home.
	player._control(parent)
	rig.look_along(Basis.looking_at(Vector3.RIGHT))
	Input.action_press(&"move_forward")
	await _seconds(6.0)
	Input.action_release(&"move_forward")
	var from_home := _ground(parent.global_position - leash.global_position)
	_expect(from_home < leash.radius + 0.3, "held at its leash (%.2f of %.1f m)" % [from_home, leash.radius])

	# The child, brought down into the zone.
	await physics_frame
	child.global_position = zone.global_position + Vector3.UP * 0.4
	child.linear_velocity = Vector3.ZERO
	await _seconds(1.0)
	_expect(checklist.is_checked(ITEM), "Save child is ticked off")
	_expect(not zone._glow.visible, "the glow has gone")
	_expect(not is_instance_valid(leash) and not parent.has_meta(&"leash"), "the leash has let go")
	_expect(is_instance_valid(child) and child is Grabbable and not child.freeze, "the child is still a loose prop")
	Input.action_press(&"move_forward")
	await _seconds(3.0)
	Input.action_release(&"move_forward")
	from_home = _ground(parent.global_position - Vector3(-13.75, 0.0, 27.85))
	_expect(from_home > 9.0, "the barnacle crab walks on freely (%.1f m out)" % from_home)

	# A flag saves only the animals brought to it.
	var flag: Flag = world.get_node("Flag2")
	await physics_frame
	grab.global_position = flag.global_position + Vector3(0.0, 0.3, 0.2)
	await _seconds(1.0)
	_expect(Flag.active == flag, "the grab crab takes the flag")
	_expect(flag.crabs == [grab], "only it is saved there, got %s" % [flag.crabs])
	_expect(flag._saved_marks.visible and flag._saved_marks.get_child_count() == 1, "one sphere over the flag")
	await physics_frame
	parent.global_position = flag.global_position + Vector3(0.5, 0.3, 0.0)
	await _seconds(1.0)
	_expect(parent in flag.crabs, "the barnacle crab brought to it is saved too")
	await process_frame
	_expect(flag._saved_marks.get_child_count() == 2, "two spheres")
	var colors: Array = flag._saved_marks.get_children().map(func(m: MeshInstance3D) -> Color:
		return m.mesh.material.albedo_color)
	_expect(colors.has(grab.get_color()) and colors.has(parent.get_color()), "in the crabs' colours")

	# Walk them both off, then rally: both come back; anyone else wouldn't.
	await physics_frame
	grab.global_position = flag.global_position + Vector3(4.0, 0.3, 0.0)
	parent.global_position = flag.global_position + Vector3(4.0, 0.3, 1.0)
	await _seconds(1.0)
	_press(&"rally")
	await _seconds(2.0)
	_expect(_ground(grab.global_position - flag.global_position) < 0.8, "the grab crab rallies to the flag")
	_expect(_ground(parent.global_position - flag.global_position) < 0.8, "the barnacle crab rallies to the flag")
	var stilt: Node3D = world.get_node("StiltCrab")
	_expect(_ground(stilt.global_position - flag.global_position) > 5.0, "the unsaved blue crab stays where it was")

	print("barnacle child: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)


func _ground(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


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
