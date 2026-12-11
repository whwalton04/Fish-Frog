extends SceneTree
## Headless split test: on the test terrain, takes one crab off on its own
## and walks it far from the others. It stays in the group, and the arrows
## still reach it and the others. Switching to one of the others and going
## back to the group (G) steers those near it, while the far one waits. Run
## with
##   godot --headless --path . -s tests/split_test.gd
var player: Player
var scout: Node3D
var frame := 0
var phase := "settle"
var phase_at := 0.0
var others: Array[Node3D] = []
var scout_at := Vector3.ZERO
var ok := true


func _initialize() -> void:
	var world: Node3D = load("res://maps/test_terrain.tscn").instantiate()
	load("res://tests/group_test.gd").gather_crabs(world)
	root.add_child(world)
	player = world.get_node("Player")


func _physics_process(delta: float) -> bool:
	frame += 1
	var t := frame * delta
	match phase:
		"settle":
			if t >= 2.0:
				_press(&"control_next")
				phase = "pick"
		"pick":
			scout = player.controlled
			others = player.get_animals()
			others.erase(scout)
			Input.action_press("move_forward")
			phase = "scout"
			phase_at = t
		"scout":
			if t > phase_at + 4.0:
				Input.action_release("move_forward")
				var apart := _nearest(scout, others)
				_check("%s walked well away (%.1fm)" % [scout.name, apart], apart > player.leave_radius)
				_check("it's still in the group", scout.get_parent() == player and player.get_animals().size() == 6)
				_press(&"control_next")
				phase = "switch"
				phase_at = t
		"switch":
			if t > phase_at + 0.2:
				_check("the arrow reaches one of the others", player.controlled in others)
				_press(&"control_group")
				phase = "group"
				phase_at = t
		"group":
			if t > phase_at + 0.2:
				var steered := player.get_steered()
				_check("the group steered is the others (%d)" % steered.size(),
						steered.size() == others.size() and scout not in steered)
				scout_at = scout.global_position
				Input.action_press("move_back")
				phase = "walk"
				phase_at = t
		"walk":
			if t > phase_at + 1.5:
				Input.action_release("move_back")
				var moved := Vector2(scout.global_position.x - scout_at.x, scout.global_position.z - scout_at.z).length()
				_check("the far one waits (%.2fm)" % moved, moved < 0.2)
				_check("everyone still in the group", player.get_animals().size() == 6)
				print("RESULT %s" % ("PASS" if ok else "FAIL"))
				return true
	return false


func _nearest(animal: Node3D, from: Array[Node3D]) -> float:
	var best := INF
	for other in from:
		var d := animal.global_position - other.global_position
		best = minf(best, Vector2(d.x, d.z).length())
	return best


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok  " if passed else "FAIL", what])
	ok = ok and passed


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
