extends Node3D

const INTRO := preload("res://maps/fish_chapter/scenes/main.tscn")
@onready var island := get_parent().get_parent()
@onready var team: Player = island.get_node("Player")
@onready var wetland := island.get_node("FrogWetland")
var layer: CanvasLayer
var screen: SubViewportContainer
var previous_mode: ProcessMode
var previous_mouse: Input.MouseMode
var guide := Label.new()

func _ready() -> void:
	var directions := CanvasLayer.new()
	add_child(directions)
	directions.add_child(guide)
	guide.position = Vector2(16, 14)
	guide.add_theme_constant_override("outline_size", 4)
	guide.add_theme_color_override("font_outline_color", Color("#192c32"))

func nearby() -> bool:
	return team.active and team.get_center().distance_to(global_position) < 2.5

func _process(_delta: float) -> void:
	guide.visible = not layer and (team.active or wetland.finished)
	if wetland.active:
		guide.text = "T · Return to the island team" if wetland.finished else ""
	elif nearby():
		guide.text = "T · Enter the tidal inlet"
	else:
		guide.text = "Tidal inlet · shore flag · %d m" % roundi(team.get_center().distance_to(global_position))
	if not layer:
		$Marker.text = "T · Enter tidal inlet" if nearby() else "Tidal inlet"

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		if layer:
			leave.call_deferred(false)
		elif wetland.active and wetland.finished:
			return_to_team.call_deferred()
		elif nearby():
			enter.call_deferred()
		else:
			return
		get_viewport().set_input_as_handled()

func enter() -> void:
	if layer or not nearby():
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
