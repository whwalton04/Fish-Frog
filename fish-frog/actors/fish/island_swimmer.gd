extends "res://actors/fish/shelf_swimmer.gd"

# Lake and sea meet at the same elevation in the imported island.
@export var water_level := 0.945

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_arm.rotation.y -= event.relative.x * 0.003
		camera_arm.rotation.x = clampf(camera_arm.rotation.x - event.relative.y * 0.003, -1.1, 0.35)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	global_position.y = minf(global_position.y, water_level - 0.64)
