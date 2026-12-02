extends SceneTree

var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	var bird = load("res://actors/bird/bird.tscn").instantiate()
	bird.freeze = true
	root.add_child(bird)
	var pivot = bird.camera_pivot
	pivot.orbit(Vector2(100, 50))
	bird.yaw = pivot.rotation.y
	bird._process(0.01)
	_check(is_equal_approx(bird.yaw, -.3) and is_equal_approx(pivot.rotation.x, -.6), "Mouse deltas rotate the orbit")
	_check(bird.visuals.basis.y.is_equal_approx(Vector3.UP), "Airborne bird stays level during orbit")
	bird.yaw = PI / 2
	pivot.rotation.x = 0.0
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3.ONE]:
		var actual: Vector3 = bird._update_flight_velocity(Vector3.ZERO, direction, 1.0, false)
		var expected: Vector3 = Basis(Vector3.UP, bird.yaw) * direction.normalized() * bird.hover_speed
		_check(actual.is_equal_approx(expected) and is_equal_approx(bird.yaw, PI / 2), "Hover input must translate without turning")
	var boosted: Vector3 = bird._update_flight_velocity(Vector3.ZERO, Vector3.ZERO, 0.1, true)
	_check(boosted.x < 0 and boosted.length() < bird.boost_speed, "Boost must accelerate progressively along the heading")
	_check(bird._update_flight_velocity(boosted, Vector3.ZERO, 1.0, false) == Vector3.ZERO, "Releasing controls must brake to hover")
	# Boost is on the right mouse button, as shift is every animal's ability.
	var boost_event: InputEvent = InputMap.action_get_events("boost")[0]
	_check(boost_event is InputEventMouseButton and boost_event.button_index == MOUSE_BUTTON_RIGHT
			and InputMap.action_get_events("descend")[0].physical_keycode == KEY_CTRL,
			"Boost and descent must bind the right mouse button and Ctrl")

	bird.free()
	if failures == 0:
		print("PASS: orbit, level facing, hover and boost")
	else:
		print("FAIL: %d flight checks" % failures)
	quit(1 if failures > 0 else 0)
