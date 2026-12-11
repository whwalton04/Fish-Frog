extends Node3D
## The fish chapter, played over the island. start() pauses the island and
## shows the chapter full screen; when the chapter is finished, or T skips
## out of it, the island carries on where it was and finished is emitted.
## A FishPond starts it when the fish is brought home.

signal finished

const INTRO := preload("res://maps/fish_chapter/scenes/main.tscn")

## What's paused while the chapter plays: the scene this is in by default.
@export var island: Node

var layer: CanvasLayer
var screen: SubViewportContainer
var previous_mode: ProcessMode
var previous_mouse: Input.MouseMode
var _island_space: RID


func _exit_tree() -> void:
	if _island_space.is_valid():
		PhysicsServer3D.space_set_active(_island_space, true)


func _ready() -> void:
	if not island:
		island = owner if owner else get_parent()


## Whether the chapter is on screen.
func is_playing() -> bool:
	return layer != null


func _input(event: InputEvent) -> void:
	if layer and event.is_action_pressed("leave_chapter"):
		leave.call_deferred()
		get_viewport().set_input_as_handled()


## Pauses the island and plays the chapter from its start.
func start() -> void:
	if layer:
		return
	previous_mode = island.process_mode
	previous_mouse = Input.mouse_mode
	island.process_mode = Node.PROCESS_MODE_DISABLED
	_island_space = get_world_3d().space
	PhysicsServer3D.space_set_active(_island_space, false)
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
	screen.connect("chapter_finished", leave, CONNECT_DEFERRED)
	screen.call("show_chapter_scene", INTRO)


## Takes the chapter off screen and lets the island carry on.
func leave() -> void:
	if not layer:
		return
	remove_child(layer)
	layer.queue_free()
	layer = null
	screen = null
	PhysicsServer3D.space_set_active(_island_space, true)
	_island_space = RID()
	island.process_mode = previous_mode
	Input.mouse_mode = previous_mouse
	finished.emit()
