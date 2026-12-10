extends SceneTree
## Headless run of the river fish in main_combined. Run from the project
## folder:
##   godot --headless --path . -s res://tests/river_fish_test.gd
## The fish keeps out of sight, and out of reach, until the barnacle crab,
## carrying the grab crab, comes down to the low point of the barnacle
## crossing; then it leaps up and speaks, framed close up, then the pond at
## the middle of the island is shown, and afterwards "Help the fish get back
## home!" is on the list. It swims about near the crossing, under the surface
## and over the bed, comes over to the crabs, and the grab crab picks it up
## and throws it onto the bank, where it flops; the rally puts it back in
## the river. It's never one of the animals to switch to.

const ITEM := &"Help the fish get back home!"
# Up the shore from the crossing, and downstream in the river.
const SHORE := Vector2(3.3, 15.8)
const UP_SHORE := Vector2(1.8, 17.4)
const DOWNSTREAM := Vector3(8.75, -0.5, 17.0)
const BANK_SIDE := Vector3(4.2, -0.2, 15.1)
const LOW_POINT := Vector3(6.3, -0.95, 13.85)

var world: Node3D
var player: Player
var grab: GrabCrab
var barnacle: BarnacleCrab
# Untyped: RiverFish's Talker needs the Dialogue autoload to load.
var fish: Node3D
var rig: Node3D
var checklist: Node
var dialogue: Node
var failures := 0


func _initialize() -> void:
	world = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	player = world.get_node("Player")
	grab = player.get_node("GrabCrab")
	barnacle = world.get_node("BarnacleCrab2")
	fish = world.get_node("RiverFish")
	rig = player.get_node("CameraRig")
	checklist = root.get_node("Checklist")
	dialogue = root.get_node("Dialogue")

	await _seconds(3.2)
	_expect(player.active, "the player moves once the fade is in")
	_expect(not fish.visible and not fish.shown, "the fish is out of sight at first")
	_expect(not fish.is_in_group(Grabbable.GROUP), "the hidden fish can't be grabbed")

	# The barnacle crab, done talking, joins, with the grab crab on its back,
	# on the bank.
	barnacle.get_node("Talker").free()
	player.add_animal(barnacle)
	barnacle.drop_at(BANK_SIDE)
	grab.drop_at(BANK_SIDE + Vector3(0.0, 0.25, 0.0))
	await _seconds(0.3)
	_expect(grab.mount_onto(barnacle), "the grab crab rides the barnacle crab")
	await _seconds(1.0)
	_expect(not fish.shown, "the fish stays hidden while the crabs are on the bank (%.2f m away)" % _flat(barnacle, fish))

	# Down to the low point of the crossing.
	barnacle.drop_at(LOW_POINT)
	grab.drop_at(LOW_POINT + Vector3(0.0, 0.25, 0.0))
	await _seconds(0.1)
	_expect(grab.mount_onto(barnacle), "the grab crab rides it down to the low point")
	var waited := 0.0
	while not dialogue.is_open() and waited < 3.0:
		await physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	_expect(fish.shown and fish.visible, "the fish shows itself at the low point")
	_expect(dialogue.is_open(), "the fish speaks (%.1f s)" % waited)
	_expect(not player.active, "the player stops to listen")
	_expect(rig._shot_target == fish and rig._shot_alone, "the camera closes in on the fish")
	var leap := -INF
	var t := 0.0
	while t < 1.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		leap = maxf(leap, fish.global_position.y - _water().height_at(fish.global_position))
	_expect(leap > 0.05, "the fish leaps up out of the water (%.2f m over)" % leap)
	await _seconds(1.0)
	var bob: float = fish.global_position.y - _water().height_at(fish.global_position)
	_expect(absf(bob) < 0.06, "it holds at the surface, head out, while it talks (%.2f m)" % bob)
	_press(&"interact")
	await _seconds(0.3)
	_press(&"interact")
	await _seconds(0.3)
	_expect(rig._shot_target == world.get_node("FishHome"), "the second page shows the pond")
	await _seconds(4.0)
	var cam: Camera3D = rig.get_node("Pitch/SpringArm3D/Camera3D")
	var home_mark: Node3D = world.get_node("FishHome")
	_expect(absf(cam.global_position.distance_to(home_mark.global_position) - home_mark.shot_distance) < 2.5,
			"the camera stands back to show the whole pond (%.1f m)" % cam.global_position.distance_to(home_mark.global_position))
	var pages := 0
	while dialogue.is_open() and pages < 6:
		_press(&"interact")
		await _seconds(0.3)
		_press(&"interact")
		await _seconds(0.3)
		pages += 1
	_expect(not dialogue.is_open(), "the dialogue closes")
	await _seconds(0.3)
	_expect(player.active, "the player carries on afterwards")
	_expect(checklist.has_item(ITEM) and not checklist.is_checked(ITEM), "%s is on the list" % ITEM)
	_expect(fish.is_in_group(Grabbable.GROUP), "the fish can be grabbed now")
	_expect(not fish in player.get_animals() and not fish in player.get_cycle(), "the fish isn't one of the animals")

	# It swims about near the crossing, curious about the crabs.
	var lowest := INF
	# How often it's out of the water: at low tide the crabs' backs are at
	# the surface, and it may end up on one for a moment before it flops
	# back in.
	var above := 0
	var samples := 0
	var farthest := 0.0
	var reach_time := -1.0
	await _seconds(1.5)
	t = 0.0
	while t < 8.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		var at: Vector3 = fish.global_position
		lowest = minf(lowest, at.y)
		samples += 1
		if at.y > _water().height_at(at):
			above += 1
		farthest = maxf(farthest, _flat_at(at, fish._start.origin))
		if reach_time < 0.0 and grab.grab_candidate() == fish:
			reach_time = t
	_expect(fish.is_wet(), "the fish stays in the water")
	_expect(above < samples * 0.1 and lowest > -1.1,
			"it swims under the surface and over the bed (down to %.2f, out %d%% of the time)" % [lowest, 100 * above / maxi(samples, 1)])
	_expect(farthest < float(fish.wander_radius) + 0.6, "it keeps near the crossing (%.2f m at most)" % farthest)
	_expect(reach_time >= 0.0, "it comes within the grab crab's reach (after %.1f s)" % reach_time)

	# The grab crab picks it up, though the player can't steer it.
	player._control(grab)
	t = 0.0
	while grab.grab_candidate() != fish and t < 8.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	_press(&"ability")
	await _seconds(1.0)
	_expect(grab.held == fish and fish.carrier == grab, "the grab crab holds the fish")
	_expect(fish.global_position.distance_to(grab.get_hold_point()) < 0.15,
			"the fish is held over the crab (%.2f m off)" % fish.global_position.distance_to(grab.get_hold_point()))
	player._cycle(1)
	_expect(player.controlled != fish, "switching never lands on the fish")
	player._control(grab)

	# Up on the shore, thrown further up it, it lands out of the water and
	# flops where it lies.
	grab.drop_at(Vector3(SHORE.x, _ground(SHORE) + 0.25, SHORE.y))
	await _seconds(0.6)
	_expect(fish.carrier == null, "a crab set down somewhere new lets go")
	fish.global_position = grab.get_hold_point()
	_expect(grab.grab(fish), "the grab crab picks the fish up again on the shore")
	await _seconds(1.0)
	var land := Vector3(UP_SHORE.x, _ground(UP_SHORE), UP_SHORE.y)
	grab.throw_to(land)
	await _seconds(2.0)
	_expect(grab.held == null and fish.carrier == null, "the throw lets go")
	_expect(not fish.is_wet(), "the fish lands up the shore, out of the water (at %s)" % fish.global_position)
	_expect(_flat_at(fish.global_position, land) < 0.8, "it lands near where it was thrown (%.2f m off)" % _flat_at(fish.global_position, land))
	var resting: Vector3 = fish.global_position
	var peak := -INF
	var trough := INF
	t = 0.0
	while t < 3.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		peak = maxf(peak, fish.global_position.y)
		trough = minf(trough, fish.global_position.y)
	_expect(peak - trough > 0.02, "it flops on the shore (hops %.2f m)" % (peak - trough))
	_expect(_flat_at(fish.global_position, resting) < 0.5, "it flops where it lies (%.2f m off)" % _flat_at(fish.global_position, resting))

	# Thrown into the river downstream, it makes its home there.
	grab.drop_at(fish.global_position + Vector3(0.0, 0.15, 0.2))
	await _seconds(0.6)
	_expect(grab.grab(fish), "the grab crab picks the fish up off the shore")
	await _seconds(1.0)
	grab.throw_to(DOWNSTREAM)
	await _seconds(3.0)
	_expect(fish.is_wet(), "the fish lands in the river downstream")
	_expect(_flat_at(fish.home, DOWNSTREAM) < 1.0, "its home moves there (%.2f m off)" % _flat_at(fish.home, DOWNSTREAM))
	farthest = 0.0
	t = 0.0
	while t < 4.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		farthest = maxf(farthest, _flat_at(fish.global_position, fish.home))
	_expect(fish.is_wet() and farthest < float(fish.wander_radius) + 0.4,
			"it swims about its new home (%.2f m at most)" % farthest)

	# The rally puts it back in the river.
	_press(&"rally")
	await _seconds(1.5)
	_expect(fish.is_wet(), "the rally puts the fish back in the river")
	_expect(_flat_at(fish.global_position, fish._start.origin) < 0.6, "back at the crossing")

	print("river_fish_test: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _ground(at: Vector2) -> float:
	return world.get_node("Terrain3D").data.get_height(Vector3(at.x, 0.0, at.y))


func _water() -> Water:
	return world.get_node("Water")


func _flat(a: Node3D, b: Node3D) -> float:
	return _flat_at(a.global_position, b.global_position)


func _flat_at(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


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
