extends Node3D

enum Page { TITLE, SLOTS, OCCUPIED, REPLACE }
const FOCUS := Vector3(3, 3, -13)
const RADIUS := 62.0
const MenuCaption := preload("res://maps/menu_caption.gd")
var page := Page.TITLE
var selected_slot := 0
var angle := 0.55
var cursor_offset := Vector2.ZERO

@onready var camera: Camera3D = $Camera
@onready var actions: VBoxContainer = %Actions
@onready var slots: VBoxContainer = %Slots
@onready var interface_layer: CanvasLayer = $Interface
@onready var title = $Interface/Layout/Title

func _ready() -> void:
	if "--frog" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://maps/island_demo.tscn")
		return
	var checklist := get_node("/root/Checklist") as CanvasLayer
	checklist.hide()
	tree_exiting.connect(checklist.show)
	for button: Button in actions.get_children():
		MenuCaption.new().attach(button)
	_position_camera()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	%Play.pressed.connect(_show_slots)
	%Options.pressed.connect(func(): get_node("/root/GameMenu").open_settings())
	%Quit.visible = not OS.has_feature("web")
	%Quit.pressed.connect(get_tree().quit)
	%SaveStatus.material = preload("res://maps/letter_boil.tres")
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
	if get_node("/root/GameMenu").orbit_enabled:
		angle = fmod(angle + delta * 0.045, TAU)
		_position_camera()

func _position_camera() -> void:
	camera.position = FOCUS + Vector3(sin(angle) * RADIUS, 26, cos(angle) * RADIUS)
	camera.look_at(FOCUS)
	camera.rotate_object_local(Vector3.UP, -cursor_offset.x * 0.009)
	camera.rotate_object_local(Vector3.RIGHT, -cursor_offset.y * 0.006)

func _show_slots() -> void:
	_switch_page(Page.SLOTS)
	var saves := get_node("/root/SaveSlots")
	for slot in range(1, 4):
		var label := "Slot %d   ·   %s" % [slot, "Saved game" if saves.has_slot(slot) else "Empty"]
		var button := _button(label, _select_slot.bind(slot))
		if slot == maxi(selected_slot, 1):
			button.grab_focus()
	_button("Back", _show_title)

func _select_slot(slot: int) -> void:
	selected_slot = slot
	if not get_node("/root/SaveSlots").has_slot(slot):
		_start(true)
		return
	_switch_page(Page.OCCUPIED)
	_heading("Slot %d" % slot)
	_button("Continue", _start.bind(false)).grab_focus()
	_button("New Game", _confirm_replace)
	_button("Back", _show_slots)

func _confirm_replace() -> void:
	_switch_page(Page.REPLACE)
	_heading("Replace the save in slot %d?" % selected_slot)
	_button("Keep save", _select_slot.bind(selected_slot)).grab_focus()
	_button("Replace and start", _start.bind(true))

func _start(fresh: bool) -> void:
	var saves := get_node("/root/SaveSlots")
	var ok: bool = saves.new_game(selected_slot) if fresh else saves.continue_game(selected_slot)
	if not ok:
		%SaveStatus.text = "Could not open slot %d. Please try again." % selected_slot
		%SaveStatus.show()

func _switch_page(next: Page) -> void:
	page = next
	%SaveStatus.hide()
	actions.visible = page == Page.TITLE
	slots.visible = page != Page.TITLE
	for child in slots.get_children():
		slots.remove_child(child)
		child.queue_free()

func _show_title() -> void:
	_switch_page(Page.TITLE)
	%Play.grab_focus()

func _heading(caption: String) -> void:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.material = preload("res://maps/letter_boil.tres")
	slots.add_child(label)

func _button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	slots.add_child(button)
	MenuCaption.new().attach(button)
	button.pressed.connect(callback)
	return button

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or get_node("/root/GameMenu").is_open():
		return
	match page:
		Page.REPLACE: _select_slot(selected_slot)
		Page.OCCUPIED: _show_slots()
		Page.SLOTS: _show_title()
		_: return
	get_viewport().set_input_as_handled()
