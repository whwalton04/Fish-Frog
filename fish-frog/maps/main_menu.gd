extends Node3D

const ISLAND := preload("res://maps/main_combined.tscn")
const FOCUS := Vector3(3, 3, -13)
const RADIUS := 62.0
const MenuCaption := preload("res://maps/menu_caption.gd")
var angle := 0.55
var cursor_offset := Vector2.ZERO

@onready var camera: Camera3D = $Camera
@onready var actions: VBoxContainer = %Actions
@onready var settings: VBoxContainer = %Settings
@onready var interface_layer: CanvasLayer = $Interface
@onready var title = $Interface/Layout/Title

func _ready() -> void:
	if "--frog" in OS.get_cmdline_user_args():
		_play.call_deferred()
		return
	var checklist := get_node("/root/Checklist") as CanvasLayer
	var was_visible := checklist.visible
	checklist.hide()
	tree_exiting.connect(func(): checklist.visible = was_visible)
	for section in [actions, settings]:
		for control in section.get_children():
			if control is Button or control is Label:
				MenuCaption.new().attach(control)
	_position_camera()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	%Play.pressed.connect(_play)
	%Options.pressed.connect(_show_settings.bind(true))
	%Back.pressed.connect(_show_settings.bind(false))
	%Quit.visible = not OS.has_feature("web")
	%Quit.pressed.connect(get_tree().quit)
	%Volume.value = AudioServer.get_bus_volume_linear(0)
	%Volume.value_changed.connect(func(value: float): AudioServer.set_bus_volume_linear(0, value))
	%Play.grab_focus()

func _process(delta: float) -> void:
	var bounds := get_viewport().get_visible_rect()
	var mouse := get_viewport().get_mouse_position()
	var target := Vector2.ZERO
	if get_window().has_focus() and bounds.has_point(mouse):
		target = (mouse - bounds.get_center()) / (bounds.size * 0.5)
	cursor_offset = cursor_offset.lerp(target, 1.0 - exp(-6.0 * delta))
	interface_layer.offset = cursor_offset * 3.0
	title.cursor_drift = cursor_offset * 4.0
	if %Orbit.button_pressed:
		angle = fmod(angle + delta * 0.045, TAU)
		_position_camera()

func _position_camera() -> void:
	camera.position = FOCUS + Vector3(sin(angle) * RADIUS, 26, cos(angle) * RADIUS)
	camera.look_at(FOCUS)
	camera.rotate_object_local(Vector3.UP, -cursor_offset.x * 0.009)
	camera.rotate_object_local(Vector3.RIGHT, -cursor_offset.y * 0.006)

func _show_settings(open: bool) -> void:
	actions.visible = not open
	settings.visible = open
	if open:
		%Volume.grab_focus()
	else:
		%Options.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if settings.visible and event.is_action_pressed("ui_cancel"):
		_show_settings(false)
		get_viewport().set_input_as_handled()

func _play() -> void:
	get_tree().change_scene_to_packed(ISLAND)
