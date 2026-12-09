extends Node3D

const INTRO := preload("res://maps/fish_chapter/scenes/main.tscn")
@onready var island := get_parent()
@onready var team: Player = island.get_node("Player")
@onready var wetland := island.get_node("FrogWetland")
@onready var trapped_fish: Node3D = $TrappedFish
@onready var crossing = island.get_node("PondCrossing")
var fish_freed := false
var cutting := false
var layer: CanvasLayer
var screen: SubViewportContainer
var previous_mode: ProcessMode
var previous_mouse: Input.MouseMode
var guide := Label.new()

func _ready() -> void:
	preload("res://maps/fish_chapter/scripts/fish.gd").paint_clownfish($TrappedFish/Clownfish)
	var directions := CanvasLayer.new()
	add_child(directions)
	directions.add_child(guide)
	guide.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	guide.grow_horizontal = Control.GROW_DIRECTION_BOTH
	guide.position.y = 14
	guide.add_theme_constant_override("outline_size", 4)
	guide.add_theme_color_override("font_outline_color", Color("#192c32"))

func nearby() -> bool:
	var offset := team.get_center() - global_position
	# The playable approach is on the pond side of the rock face.
	return team.active and offset.length_squared() < 2.5 * 2.5 and offset.dot(Vector3(0.828, 0, 0.561)) >= 0.0

func _process(_delta: float) -> void:
	if not fish_freed:
		# The net catches on the shelf edge at low tide.
		trapped_fish.global_position.y = maxf(-0.55, island.get_node("Water").height_at(trapped_fish.global_position) - 0.12)
	var at_opening := nearby()
	var near_net := not fish_freed and team.active and team.get_center().distance_to(trapped_fish.global_position) < 2.5
	var ice_hint: String = crossing.approach_hint(team) if not fish_freed else ""
	guide.visible = not layer and (at_opening or near_net or not ice_hint.is_empty() or (wetland.active and wetland.finished))
	if wetland.active:
		guide.text = "T · Return to the island team" if wetland.finished else ""
	elif not fish_freed:
		if cutting:
			guide.text = "Cutting the net…"
		elif _can_cut():
			guide.text = "Shift · Cut the fishing net"
		elif not ice_hint.is_empty():
			guide.text = ice_hint
		elif crossing.completed():
			guide.text = "Bring the red claw crab close to the net"
		else:
			guide.text = "Cross the ice with the red claw crab to reach the net"
	elif at_opening:
		guide.text = "T · Enter the fish level"

func _can_cut() -> bool:
	var crab := team.controlled as GrabCrab
	return team.active and not layer and not wetland.active and not fish_freed and not cutting \
			and crab != null and crab.held == null and crab.global_position.distance_to(trapped_fish.global_position) <= crab.grab_range \
			and crossing.completed()

func _cut_net(crab: GrabCrab) -> void:
	cutting = true
	var pincers: BalloonPincers = crab.get_node("Pincers")
	pincers.tug_target = trapped_fish
	await get_tree().create_timer(0.25).timeout
	pincers.tug_target = null
	$TrappedFish/FishingNet.hide()
	fish_freed = true
	cutting = false
	# Dive from the surface into the existing inlet.
	var swim := create_tween().set_parallel(true)
	swim.tween_property(trapped_fish, "rotation:y", -0.90, 0.45)
	swim.tween_property(trapped_fish, "position:y", 0.62, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	swim.chain().tween_property(trapped_fish, "position", Vector3.ZERO, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	swim.chain().tween_callback(trapped_fish.hide)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ability") and _can_cut():
		get_viewport().set_input_as_handled()
		_cut_net(team.controlled as GrabCrab)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		if layer:
			leave.call_deferred(false)
		elif wetland.active and wetland.finished:
			return_to_team.call_deferred()
		elif fish_freed and nearby():
			enter.call_deferred()
		else:
			return
		get_viewport().set_input_as_handled()

func enter() -> void:
	if layer or not fish_freed or not nearby():
		return
	previous_mode = island.process_mode
	previous_mouse = Input.mouse_mode
	island.process_mode = Node.PROCESS_MODE_DISABLED
	PhysicsServer3D.space_set_active(get_world_3d().space, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	layer = CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	screen = preload("res://maps/fish_chapter/chapter_screen.gd").new()
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.stretch = true
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	screen.add_child(viewport)
	screen.connect("chapter_finished", leave.bind(true), CONNECT_DEFERRED)
	screen.call("show_chapter_scene", INTRO)

func leave(completed: bool) -> void:
	if not layer:
		return
	remove_child(layer)
	layer.queue_free()
	layer = null
	screen = null
	PhysicsServer3D.space_set_active(get_world_3d().space, true)
	island.process_mode = previous_mode
	Input.mouse_mode = previous_mouse
	if completed:
		wetland.activate()

func return_to_team() -> void:
	wetland.deactivate()
	team.get_node("CameraRig").make_current()
