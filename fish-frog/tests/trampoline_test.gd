extends SceneTree
## Headless trampoline test on the test terrain. Run from the project folder:
##   godot --headless --path . -s res://tests/trampoline_test.gd
## A crab dropped on the mat bounces back as high as it fell from the first
## time, then lower and lower, by keep each time, until it settles on the mat;
## steered, it hops off the way it's steered and walks on. Walked up to it,
## a crab climbs on and is thrown up a little. A stack is
## thrown together and stays stacked. A prop bounces too. Placed with a
## scale, the scale goes into its radius and height.

const SPOT := Vector3(2.0, 0.0, 1.0)

var world: Node3D
var player: Player
var crab: ContactCrab
var other: ContactCrab
var rig: Node3D
var trampoline: Trampoline
var failures := 0


func _initialize() -> void:
	world = load("res://maps/test_terrain.tscn").instantiate()
	root.add_child(world)
	player = world.get_node("Player")
	crab = player.get_node("Crab1")
	other = world.get_node("Crab4")
	rig = player.get_node("CameraRig")
	trampoline = load("res://props/trampoline.tscn").instantiate()
	trampoline.position = SPOT
	world.add_child(trampoline)
	await physics_frame
	await physics_frame
	trampoline.drop_onto_ground.call()
	var ground := trampoline.global_position.y
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			SPOT + Vector3(0.0, 5.0, 1.5), SPOT + Vector3(0.0, -5.0, 1.5)))
	_expect(hit and absf(hit.position.y - ground) < 0.05,
			"\"Drop onto ground\" stands it on the ground (y %.2f)" % ground)
	await _seconds(0.5)
	var top := ground + trampoline.height
	var spot := Vector3(SPOT.x, ground, SPOT.z)

	# Dropped on the mat, it bounces back as high as it fell, then lower and
	# lower, and settles.
	var count := [0]
	trampoline.bounced.connect(func(_b: Node3D) -> void: count[0] += 1)
	const DROP := 0.8
	crab.drop_at(Vector3(spot.x, top + DROP, spot.z))
	await physics_frame
	var fell := crab.global_position.y - top
	var peaks: Array[float] = []
	var last_y := crab.global_position.y
	var rising := false
	var last_bounce_at := 0.0
	var t := 0.0
	var seen := 0
	while t < 8.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		var y := crab.global_position.y
		if y > last_y:
			rising = true
		elif rising and y < last_y:
			rising = false
			if last_y - top > 0.15:
				peaks.append(last_y - top)
		last_y = y
		if count[0] != seen:
			seen = count[0]
			last_bounce_at = t
	print("     peaks over the mat: ", peaks.map(func(p: float) -> String: return "%.2f" % p))
	_expect(peaks.size() >= 3, "it bounces again and again (%d bounces)" % count[0])
	_expect(not peaks.is_empty() and absf(peaks[0] - fell) < fell * 0.05,
			"the first bounce takes it as high as it fell from (%.2f m, fell %.2f)" % [peaks[0] if peaks else 0.0, fell])
	var lower := true
	for i in range(1, peaks.size()):
		lower = lower and peaks[i] < peaks[i - 1]
	_expect(lower, "each bounce after is lower")
	var ratio: float = peaks[1] / peaks[0] if peaks.size() > 1 else 0.0
	_expect(absf(ratio - trampoline.keep) < 0.1,
			"by about keep (%.2f, keep %.2f)" % [ratio, trampoline.keep])
	_expect(t - last_bounce_at > 1.0 and crab.global_position.y - top < 0.25,
			"then it settles on the mat (last bounce %.1f s ago, %.2f m over it)" % [t - last_bounce_at, crab.global_position.y - top])
	_expect(_flat(crab.global_position, spot) < trampoline.radius,
			"bouncing on the spot, it stays over the mat (%.2f m off the middle)" % _flat(crab.global_position, spot))
	_expect(crab.global_basis.y.y > 0.8, "it lands the right way up")

	# Dropped again, it starts afresh: up as high as it fell.
	crab.drop_at(Vector3(spot.x + trampoline.radius * 3.0, top + 0.3, spot.z))
	await _seconds(1.0)
	crab.drop_at(Vector3(spot.x, top + DROP, spot.z))
	var again := -INF
	await _seconds(0.5)
	t = 0.0
	while t < 1.2:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		again = maxf(again, crab.global_position.y - top)
	_expect(absf(again - fell) < fell * 0.05, "having left the mat, it starts afresh (%.2f m)" % again)
	await _seconds(6.0)

	# Steered, it hops off.
	player._control(crab)
	rig._yaw = 0.0  # Forward is -z.
	Input.action_press(&"move_forward")
	await _seconds(3.0)
	Input.action_release(&"move_forward")
	await _seconds(1.5)
	var off := _flat(crab.global_position, spot)
	_expect(off > trampoline.radius + 0.3, "steered, it hops off the mat (%.2f m from the middle)" % off)
	var before: int = count[0]
	await _seconds(1.0)
	_expect(count[0] == before and crab.global_position.y < top + 0.3, "and walks on, off the trampoline")
	_expect(crab.global_basis.y.y > 0.8, "the right way up")

	# Walked up to from the ground, it climbs on and is thrown up.
	crab.drop_at(spot + Vector3(0.0, 0.15, 1.0))
	await _seconds(1.0)
	rig._yaw = 0.0
	before = count[0]
	Input.action_press(&"move_forward")
	t = 0.0
	while count[0] == before and t < 5.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	Input.action_release(&"move_forward")
	_expect(count[0] > before, "walked up to, a crab gets onto the mat and is thrown (after %.1f s)" % t)
	await _seconds(4.0)

	# A stack goes up together.
	player.add_animal(other)
	crab.drop_at(spot + Vector3(1.5, 0.15, 0.0))
	other.drop_at(spot + Vector3(1.5, 0.4, 0.0))
	await _seconds(0.5)
	_expect(other.mount_onto(crab), "a second crab rides the first")
	await _seconds(1.0)
	player._control(null)
	crab.drop_at(Vector3(spot.x, top + 0.3, spot.z))
	other.drop_at(Vector3(spot.x, top + 0.55, spot.z))
	await _seconds(0.1)
	other.mount_onto(crab)
	await _seconds(3.0)
	_expect(other.mount == crab, "bouncing, the stack stays together")

	# A prop bounces too.
	var box: RigidBody3D = load("res://props/grabbable_box.tscn").instantiate()
	world.add_child(box)
	crab.leave_stack()
	crab.drop_at(spot + Vector3(2.0, 0.15, 2.0))
	other.drop_at(spot + Vector3(-2.0, 0.15, 2.0))
	box.global_position = Vector3(spot.x, top + 0.4, spot.z)
	before = count[0]
	await _seconds(1.5)
	_expect(count[0] > before, "a prop dropped on it bounces")

	# Placed scaled, the scale goes into radius and height.
	var big: Trampoline = load("res://props/trampoline.tscn").instantiate()
	big.transform = Transform3D(Basis.from_scale(Vector3(2.0, 3.0, 2.0)), spot + Vector3(-3.0, 0.0, 0.0))
	world.add_child(big)
	_expect(big.transform.basis.get_scale().is_equal_approx(Vector3.ONE)
			and is_equal_approx(big.radius, 0.7) and is_equal_approx(big.height, 0.18),
			"placed scaled, it's resized instead (radius %.2f, height %.2f)" % [big.radius, big.height])
	big.radius = 1.2
	var shape: CylinderShape3D = big._shape.shape
	_expect(shape.radius > 1.2 and is_equal_approx((big._mat.mesh as CylinderMesh).top_radius, 1.2),
			"changing the radius resizes the mat and its collision")

	print("trampoline_test: ", "OK" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures else 0)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _seconds(seconds: float) -> void:
	await create_timer(seconds).timeout


func _expect(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1
