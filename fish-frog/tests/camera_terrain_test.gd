extends SceneTree
## Headless checks that the player camera keeps clear of walls. Run with
##   godot --headless --path . -s tests/camera_terrain_test.gd
## Uses the 4 x 2.07 x 4 platform in test_terrain: x -2..2, y 0.19..2.26,
## z -11.6..-7.6, its open face toward -z.

const FACE_Z := -11.597
const TOP_Y := 2.257

var crab: RigidBody3D
var rig: Node3D
var camera: Camera3D
var failures := 0


func _initialize() -> void:
	var world: Node = load("res://maps/test_terrain.tscn").instantiate()
	var player: Node = world.get_node("Player")
	crab = player.get_animals()[0]
	root.add_child(world)
	rig = player.get_node("CameraRig")
	camera = rig.get_node("Pitch/SpringArm3D/Camera3D")
	crab.freeze = true
	await physics_frame

	# Open ground: full arm, no lift.
	await _settle(Vector3(0, 0.107, 5), 0.0)
	_check("open ground full arm", absf(rig._arm.spring_length - rig.distance) < 0.02,
			"arm=%.2f" % rig._arm.spring_length)
	_check("open ground no lift", rig._lift < 0.01, "lift=%.2f" % rig._lift)

	# Wall right behind the camera: it rises rather than pressing in.
	await _settle(Vector3(0, 0.107, -12.1), 0.0)
	_check("wall behind: camera outside", _outside(camera.global_position),
			"cam=%s" % camera.global_position)
	_check("wall behind: lifted", rig._lift > 0.1, "lift=%.2f arm=%.2f" % [rig._lift, rig._arm.spring_length])

	# Clinging to the wall face: the pivot comes off it, and no yaw puts the
	# camera inside the platform.
	await _settle(Vector3(0, 1.0, -11.68), PI)
	_check("clinging: pivot off wall", rig.global_position.z < FACE_Z - rig.pivot_clearance + 0.01,
			"pivot z=%.3f" % rig.global_position.z)
	var worst := INF
	for i in 24:
		rig._yaw = TAU * i / 24.0
		await _wait(0.3)
		worst = minf(worst, _clearance(camera.global_position))
	_check("clinging: camera clear at every yaw", worst > rig.probe_radius * 0.8, "worst=%.3f" % worst)

	# Climbing over the top edge, camera below: never inside.
	await _settle(Vector3(0, TOP_Y + 0.1, -11.45), PI)
	rig._pitch = 0.3
	await _wait(1.0)
	_check("over the lip: camera outside", _outside(camera.global_position),
			"cam=%s" % camera.global_position)

	# Switch across the raised platform in both directions.
	var other := preload("res://actors/crab/grab_crab.tscn").instantiate() as GrabCrab
	player.add_child(other)
	other.freeze = true
	other.global_position = Vector3(0, 0.12, -6.5)
	player._control(crab)
	await _settle(Vector3(0, 0.12, -13), 0)
	var clearance := INF
	for target in [other, crab]:
		player._control(target)
		for i in 50:
			await physics_frame
			clearance = minf(clearance, _clearance(camera.global_position))
	_check("switch across a ridge keeps the camera clear", clearance > 0.06, "clearance=%.3f" % clearance)

	# A rally must snap to the new flag before smoothing resumes. Otherwise
	# the camera can take a straight path beneath the beach on the way there.
	var flag := preload("res://props/flag.tscn").instantiate() as Flag
	world.add_child(flag)
	flag.global_position = Vector3(4, TOP_Y, -6)
	flag.activate(crab)
	player._start_rally()
	var flag_offset := camera.global_position.distance_to(flag.get_top())
	_check("rally camera starts at the destination", flag_offset < 1.0, "offset=%.2f" % flag_offset)

	print("camera_terrain_test: %s" % ("PASS" if failures == 0 else "%d FAILED" % failures))
	quit(failures)


func _settle(at: Vector3, yaw: float) -> void:
	crab.global_position = at
	rig._yaw = yaw
	rig._pitch = -0.45
	rig.global_position = at
	await _wait(1.5)


func _wait(seconds: float) -> void:
	for f in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# Distance from `p` to the platform box (negative inside).
func _clearance(p: Vector3) -> float:
	var lo := Vector3(-2.0, 0.187, FACE_Z)
	var hi := Vector3(2.0, TOP_Y, FACE_Z + 4.0)
	var outside := Vector3(maxf(lo.x - p.x, p.x - hi.x), maxf(lo.y - p.y, p.y - hi.y),
			maxf(lo.z - p.z, p.z - hi.z))
	if outside.x > 0.0 or outside.y > 0.0 or outside.z > 0.0:
		return Vector3(maxf(outside.x, 0.0), maxf(outside.y, 0.0), maxf(outside.z, 0.0)).length()
	return maxf(outside.x, maxf(outside.y, outside.z))


func _outside(p: Vector3) -> bool:
	return _clearance(p) > rig.probe_radius * 0.8


func _check(name: String, ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
	print("%s %s  %s" % ["ok  " if ok else "FAIL", name, detail])
