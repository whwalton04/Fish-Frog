extends Node3D

enum Stage { START, SLIDING, TURNED, FINISHED }

@onready var ice: IcePatch = $Ice
@onready var shelf: StaticBody3D = $Shelf.find_children("*", "StaticBody3D", true, false)[0]
@onready var red: GrabCrab = $"../Player/GrabCrab"
var stage := Stage.START

func _ready() -> void:
	for mesh: MeshInstance3D in $Shelf.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = preload("res://maps/waterfall_cave_stone.tres")
	red.get_parent().child_entered_tree.connect(_watch_crab)
	for crab in red.get_parent().get_animals():
		_watch_crab(crab)

func _watch_crab(crab: Node) -> void:
	if crab is ContactCrab and not crab.jumped_from_stack.is_connected(_on_jump.bind(crab)):
		crab.jumped_from_stack.connect(_on_jump.bind(crab))

func _on_jump(_carrier: ContactCrab, jumper: ContactCrab) -> void:
	var supported := red.get_stacked()[0]
	if stage != Stage.SLIDING or not _standing_on(supported, ice):
		return
	var rider: ContactCrab = jumper
	while rider and rider != red:
		rider = rider.rider
	if rider == red and _distance_to_bend() <= 1.65:
		stage = Stage.TURNED

func _distance_to_bend() -> float:
	var local := ice.to_local(red.global_position)
	return Vector2(local.x, local.z).distance_to(Vector2(3.85, -4.85))

func _standing_on(crab: ContactCrab, surface: PhysicsBody3D) -> bool:
	for leg in crab._legs:
		if leg.planted and leg.collider == surface:
			return true
	return false

func _physics_process(_delta: float) -> void:
	if stage == Stage.FINISHED:
		return
	var bottom: ContactCrab = red.get_stacked()[0]
	var local := ice.to_local(bottom.global_position)
	if stage == Stage.TURNED and _standing_on(bottom, shelf):
		stage = Stage.FINISHED
	elif stage == Stage.START:
		if Vector2(local.x, local.z).length() < 2.0 and _standing_on(bottom, ice):
			stage = Stage.SLIDING
	elif not ice.contains_point(bottom.global_position):
		# Allow feet to straddle either edge during a transfer.
		var end := Vector2(-4.35, -10.45)
		if stage != Stage.TURNED or Vector2(local.x, local.z).distance_to(end) > 1.8:
			stage = Stage.START

func completed() -> bool:
	return stage == Stage.FINISHED

func approach_hint(player: Player) -> String:
	if not player.active or stage == Stage.FINISHED:
		return ""
	var local := ice.to_local(player.get_center())
	if absf(local.y) > 1.6:
		return ""
	if stage == Stage.SLIDING and _distance_to_bend() < 2.6:
		return "Aim along the ice toward the shelf · %s to jump off the stack" % preload("res://ui/game_bindings.gd").key_name("mount")
	if Vector2(local.x, local.z).length() < 3.0:
		return "Stack the red crab on top and walk onto the ice"
	return ""
