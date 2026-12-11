extends CanvasLayer

signal closed
signal bindings_changed

const TITLE := "res://maps/main_menu.tscn"
const SETTINGS_FILE := "user://controls_and_audio.cfg"
const FONT := preload("res://assets/fonts/ShantellSans.ttf")
const InkCaption := preload("res://maps/menu_caption.gd")
const Bindings := preload("res://ui/game_bindings.gd")

var orbit_enabled := true
var _config := ConfigFile.new()
var _shade := ColorRect.new()
var _column := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _page := ""
var _from_title := false
var _capture := ""
var _status: Label
var _key_buttons := {}
var _previous_mouse: Input.MouseMode
var _previous_focus: WeakRef
var _was_paused := false
var _dialogue_mode: ProcessMode
var _music_volume := 1.0
var _menu_button := Button.new()
var _island_player: Player
var _storm: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 120
	if not InputMap.has_action("leave_chapter"):
		InputMap.add_action("leave_chapter")
		InputMap.action_add_event("leave_chapter", Bindings.key_event(KEY_T))
	bindings_changed.connect(get_node("/root/Dialogue").refresh_controls)
	_config.load(SETTINGS_FILE)
	orbit_enabled = _config.get_value("display", "orbit", true)
	AudioServer.set_bus_volume_linear(0, clampf(_config.get_value("audio", "master", 1.0), 0, 1))
	_music_volume = clampf(_config.get_value("audio", "music", 1.0), 0, 1)
	_apply_music()
	for group: String in Bindings.GROUPS:
		var code = _config.get_value("keys", group, 0)
		if typeof(code) == TYPE_INT and code > 0:
			Bindings.set_key(group, code)
	add_child(_shade)
	_shade.color = Color(0.045, 0.065, 0.07, 0.94)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.theme = Theme.new()
	var lettering := FontVariation.new()
	lettering.base_font = FONT
	var server := TextServerManager.get_primary_interface()
	lettering.variation_opentype = {
		server.name_to_tag("BNCE"): 45.0, server.name_to_tag("INFM"): 100.0,
		server.name_to_tag("wght"): 560.0,
	}
	_shade.theme.default_font = lettering
	_shade.theme.default_font_size = 24
	for type in ["Button", "Label", "CheckBox"]:
		_shade.theme.set_color("font_color", type, Color(1, 0.97, 0.9))
		_shade.theme.set_color("font_outline_color", type, Color(0.1, 0.07, 0.05, 0.85))
		_shade.theme.set_constant("outline_size", type, 4)
	var margin := MarginContainer.new()
	_shade.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(center)
	center.add_child(_column)
	_column.add_theme_constant_override("separation", 9)
	_shade.hide()
	add_child(_menu_button)
	_menu_button.hide()
	_menu_button.theme = _shade.theme
	_menu_button.material = InkCaption.boil_material(47)
	_menu_button.text = "Esc · Menu"
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.flat = true
	_menu_button.add_theme_font_size_override("font_size", 19)
	_menu_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_menu_button.offset_left = -142
	_menu_button.offset_right = -14
	_menu_button.offset_top = 10
	_menu_button.offset_bottom = 48
	_menu_button.pressed.connect(_open_pause)
	get_tree().scene_changed.connect(_track_scene)

func _track_scene() -> void:
	var scene := get_tree().current_scene
	_island_player = scene.get_node_or_null("Player") as Player
	_storm = scene.get_node_or_null("StormOpening")

func _process(_delta: float) -> void:
	_menu_button.visible = not is_open() and is_instance_valid(_island_player) \
			and _island_player.can_process() and _island_player.active \
			and not get_node("/root/Dialogue").is_open() \
			and (not is_instance_valid(_storm) or _storm.phase in [_storm.Phase.SEARCH, _storm.Phase.FINISHED])

func _open_pause() -> void:
	_menu_button.hide()
	_open(false)
	_pause_page()

func is_open() -> bool:
	return _shade.visible and _shade.is_inside_tree()

func key_name(action: String) -> String:
	return Bindings.key_name(action)

func open_settings() -> void:
	if not is_open():
		_open(true)
	_settings()

func _open(from_title: bool) -> void:
	_from_title = from_title
	_was_paused = get_tree().paused
	_previous_mouse = Input.mouse_mode
	_previous_focus = weakref(get_viewport().gui_get_focus_owner()) if get_viewport().gui_get_focus_owner() else null
	var dialogue := get_node("/root/Dialogue")
	_dialogue_mode = dialogue.process_mode
	dialogue.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_shade.show()

func _close() -> void:
	_capture = ""
	_shade.hide()
	get_tree().paused = _was_paused
	get_node("/root/Dialogue").process_mode = _dialogue_mode
	Input.mouse_mode = _previous_mouse
	if _previous_focus:
		var focus := _previous_focus.get_ref() as Control
		if is_instance_valid(focus) and focus.is_visible_in_tree():
			focus.grab_focus()
	closed.emit()

func _input(event: InputEvent) -> void:
	if is_open() and _capture != "" and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_accept_key(event)
		return
	if not (event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10)):
		return
	var scene := get_tree().current_scene
	if not is_open() and (scene == null or scene.scene_file_path == TITLE):
		return
	get_viewport().set_input_as_handled()
	if is_open():
		_back()
	else:
		_open_pause()

func _back() -> void:
	match _page:
		"controls": _settings()
		"settings":
			if _from_title: _close()
			else: _pause_page()
		_: _close()

func _begin_page(page: String, heading: String) -> void:
	_page = page
	_capture = ""
	_key_buttons.clear()
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	var title := _label(heading)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)

func _label(caption: String, parent: Control = null) -> Label:
	var label := Label.new()
	label.text = caption
	label.material = InkCaption.boil_material(hash(caption))
	(parent if parent else _column).add_child(label)
	return label

func _button(caption: String, callback: Callable, parent: Control = null) -> Button:
	var button := Button.new()
	button.text = caption
	button.material = InkCaption.boil_material(hash(caption))
	button.flat = true
	button.pressed.connect(callback)
	(parent if parent else _column).add_child(button)
	return button

func _pause_page() -> void:
	_begin_page("pause", "Paused")
	_button("Resume", _close).grab_focus()
	_button("Settings", _settings)
	var in_slot: bool = get_node("/root/SaveSlots").active_slot != 0
	_button("Save and return to title" if in_slot else "Return to title", _leave_game.bind(false))
	if not OS.has_feature("web"):
		_button("Save and quit" if in_slot else "Quit", _leave_game.bind(true))

func _leave_game(desktop: bool) -> void:
	var saves := get_node("/root/SaveSlots")
	if saves.active_slot != 0 and not saves.save_now():
		_label("Couldn’t save. Try again.")
		return
	_close()
	var dialogue := get_node("/root/Dialogue")
	if dialogue.is_open():
		dialogue._close()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if desktop:
		get_tree().quit()
	else:
		get_tree().change_scene_to_file(TITLE)

func _settings() -> void:
	_begin_page("settings", "Settings")
	_volume_slider("Master volume", "master", AudioServer.get_bus_volume_linear(0)).grab_focus()
	_volume_slider("Music volume", "music", _music_volume)
	if _from_title:
		var orbit := CheckBox.new()
		orbit.text = "Orbit camera"
		orbit.button_pressed = orbit_enabled
		orbit.material = InkCaption.boil_material(13)
		orbit.toggled.connect(func(on: bool):
			orbit_enabled = on
			_store("display", "orbit", on))
		_column.add_child(orbit)
	_button("Keyboard controls", _controls)
	_button("Back", _back)

func _volume_slider(caption: String, setting: String, current: float) -> HSlider:
	var row := HBoxContainer.new()
	_column.add_child(row)
	_label(caption, row).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var readout := _label("%d%%" % roundi(current * 100), row)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 240
	slider.accessibility_name = caption
	slider.value = roundi(current * 100)
	_column.add_child(slider)
	slider.value_changed.connect(func(value: float):
		var volume := value / 100.0
		readout.text = "%d%%" % roundi(value)
		if setting == "master":
			AudioServer.set_bus_volume_linear(0, volume)
		else:
			_music_volume = volume
			_apply_music()
		_store("audio", setting, volume))
	return slider

func _apply_music() -> void:
	var music := get_node_or_null("/root/Music")
	if music:
		music.volume_db = linear_to_db(maxf(_music_volume, 0.00001))

func _controls() -> void:
	_begin_page("controls", "Keyboard controls")
	_status = _label("Choose a control to change its key.")
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for group: String in Bindings.GROUPS:
		var row := HBoxContainer.new()
		_column.add_child(row)
		_label(group, row).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button := _button(key_name(Bindings.GROUPS[group][0]), _listen.bind(group), row)
		button.accessibility_name = group + ", " + button.text
		button.custom_minimum_size.x = 110
		_key_buttons[group] = button
	_button("Restore default keys", _reset_keys)
	_button("Back", _back)
	_key_buttons.values()[0].grab_focus()

func _listen(group: String) -> void:
	_capture = group
	_status.text = "Press a key for %s. Esc cancels." % group.to_lower()

func _accept_key(event: InputEventKey) -> void:
	var code := event.physical_keycode
	if code == KEY_ESCAPE:
		_capture = ""
		_status.text = "Choose a control to change its key."
		return
	var chord := (event.shift_pressed and code != KEY_SHIFT) or (event.ctrl_pressed and code != KEY_CTRL)
	if code == KEY_NONE or code == KEY_F10 or event.meta_pressed or event.alt_pressed or chord:
		_status.text = "Choose another key. Esc cancels."
		return
	for group: String in Bindings.GROUPS:
		if group != _capture and InputMap.event_is_action(event, Bindings.GROUPS[group][0]):
			_status.text = "Already used for %s. Try another key." % group.to_lower()
			return
	Bindings.set_key(_capture, code)
	var button: Button = _key_buttons[_capture]
	button.text = key_name(Bindings.GROUPS[_capture][0])
	button.accessibility_name = _capture + ", " + button.text
	_status.text = "%s now uses %s." % [_capture, button.text]
	_store("keys", _capture, code)
	_capture = ""
	bindings_changed.emit()

func _reset_keys() -> void:
	for group: String in Bindings.GROUPS:
		for action: String in Bindings.GROUPS[group]:
			Input.action_release(action)
			InputMap.action_erase_events(action)
			var defaults: Array = [Bindings.key_event(KEY_T)] if action == "leave_chapter" else ProjectSettings.get_setting("input/" + action).events
			for event: InputEvent in defaults:
				InputMap.action_add_event(action, event)
	if _config.has_section("keys"):
		_config.erase_section("keys")
	_config.save(SETTINGS_FILE)
	bindings_changed.emit()
	_controls()

func _store(section: String, setting: String, value: Variant) -> void:
	_config.set_value(section, setting, value)
	if _config.save(SETTINGS_FILE) != OK:
		push_warning("Could not save settings to " + SETTINGS_FILE)
