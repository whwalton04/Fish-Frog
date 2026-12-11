extends Node3D

const GameBindings := preload("res://ui/game_bindings.gd")

## An optional rescue at the pond. Returning the river fish still starts its chapter.
const ITEM := &"Cut the fishing net"
@onready var player: Player = $"../Player"
@onready var water: Water = $"../Water"
var freed := false

func _ready() -> void:
	for part: MeshInstance3D in $Clownfish.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"01 Body":
			part.material_override = preload("res://actors/fish/island_stripes.tres")

func _physics_process(_delta: float) -> void:
	if freed:
		return
	global_position.y = maxf(-0.55, water.height_at(global_position) - 0.12)
	if player.active and player.get_center().distance_to(global_position) < 2.5:
		Checklist.add_item(String(ITEM), ITEM)
	if _can_cut():
		$Hint.text = "%s · Cut the fishing net" % GameBindings.key_name("ability")
		$Hint.show()
	else:
		$Hint.hide()

func _can_cut() -> bool:
	var crab := player.controlled as GrabCrab
	return not freed and player.active and crab != null and crab.held == null \
		and crab.global_position.distance_to(global_position) <= crab.grab_range

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ability") and _can_cut():
		get_viewport().set_input_as_handled()
		freed = true
		$Hint.hide()
		var pincers: BalloonPincers = player.controlled.get_node("Pincers")
		pincers.tug_target = self
		var swim := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		swim.tween_interval(0.25)
		swim.tween_callback(func():
			pincers.tug_target = null
			$FishingNet.hide()
			Checklist.add_item(String(ITEM), ITEM)
			Checklist.check_item(ITEM))
		swim.tween_property(self, "global_position", $"../MountainOpening".global_position, 1.1)
		swim.tween_callback(hide)
