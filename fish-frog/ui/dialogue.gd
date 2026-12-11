extends CanvasLayer

const GameBindings := preload("res://ui/game_bindings.gd")

## A speech box along the bottom of the screen, hand-drawn like the
## Checklist: the speaker's name, underlined, over their words, in a wobbly
## inked frame. It's an autoload, so any script can reach it as `Dialogue`:
##
##     Dialogue.say("Blue crab", ["Hey!", "Hop on my back."])
##     await Dialogue.finished
##
## Each line is typed out in turn. Interact (E), space, enter or a click
## shows the rest of the line at once, or once it's all there goes on to the
## next; after the last the box closes and finished is emitted. While it's
## open it takes those keys, so nothing else acts on them. To have a
## character in the world start talking when the animals come near, use a
## Talker instead.

signal line_started(index: int)
signal finished

@export var font: Font = preload("res://assets/fonts/ShantellSans.ttf")
@export var font_size := 26
@export var name_size := 22
## Letters typed out a second.
@export var type_speed := 45.0
## Widest the box gets (px); narrower on a small screen.
@export var max_width := 760.0
## From the bottom of the screen (px).
@export var bottom_margin := 40.0
## Space between the frame and the words (px).
@export var padding := Vector2(26.0, 18.0)
## Frames a second of the hand-drawn "boil" (see Checklist.boil_fps).
@export var boil_fps := 6.0
## Seconds after a line starts before a key goes on, so a key still held
## from walking up doesn't skip it.
@export var input_delay := 0.25

const PAPER := Color(0.1, 0.07, 0.05, 0.72)
const SLIDE := 30.0

var _lines := PackedStringArray()
var _index := -1
var _open := false
var _typed := 0.0
var _line_time := 0.0
var _lettering: Font
var _text_material: ShaderMaterial
## 0..1, how far the box has come in.
var _in := 0.0: set = _set_in
var _tween: Tween

var _box: Control
var _ink: Control
var _name: Label
var _text: Label


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_lettering = ChecklistItem.ink_font(font)
	_text_material = ChecklistItem.ink_material(boil_fps)
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_ink = Control.new()
	_ink.material = ChecklistItem.ink_material(boil_fps, true)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_draw_ink)
	_box.add_child(_ink)
	_name = _make_label(name_size + 4)
	_text = _make_label(font_size)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	get_viewport().size_changed.connect(_layout)
	_box.visible = false


func refresh_controls() -> void:
	if _open:
		_text.text = GameBindings.format_dialogue(_lines[_index])
		_layout()


func _make_label(size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.material = _text_material
	label.add_theme_font_override("font", _lettering)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", ChecklistItem.INK)
	label.add_theme_color_override("font_outline_color", ChecklistItem.SHADOW)
	label.add_theme_constant_override("outline_size", 6)
	_box.add_child(label)
	return label


## Opens the box and says lines one after another, as speaker. Returns false,
## doing nothing, if it's already saying something or there's nothing to say.
func say(speaker: String, lines: PackedStringArray) -> bool:
	if _open or lines.is_empty():
		return false
	_open = true
	_lines = lines
	_name.text = speaker
	_name.visible = speaker != ""
	_box.visible = true
	_start_line(0)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "_in", 1.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return true


## Whether the box is open, saying something.
func is_open() -> bool:
	return _open


## Shows the rest of the line, or goes on to the next, as the keys do.
func advance() -> void:
	if not _open:
		return
	if _text.visible_characters >= 0 and _text.visible_characters < _text.get_total_character_count():
		_typed = _text.get_total_character_count()
		_text.visible_characters = -1
	elif _index + 1 < _lines.size():
		_start_line(_index + 1)
	else:
		_close()


func _start_line(index: int) -> void:
	_index = index
	_text.text = GameBindings.format_dialogue(_lines[index])
	_typed = 0.0
	_text.visible_characters = 0
	_line_time = 0.0
	_layout()
	line_started.emit(index)


func _close() -> void:
	_open = false
	_index = -1
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "_in", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func() -> void:
		if not _open:
			_box.visible = false)
	finished.emit()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	# Keyboard Space follows the remappable mount/jump action. Enter and
	# the controller's UI accept button remain dialogue shortcuts.
	var accept := event.is_action_pressed("ui_accept")
	if event is InputEventKey and (event.physical_keycode == KEY_SPACE or event.keycode == KEY_SPACE):
		accept = false
	var pressed: bool = (event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT) \
			or (not event.is_echo() and (event.is_action_pressed("interact") \
			or event.is_action_pressed("mount") or accept))
	if pressed:
		get_viewport().set_input_as_handled()
		if _line_time >= input_delay:
			advance()
	elif (event is InputEventKey or event is InputEventMouseButton) \
			and not event.is_action("ui_cancel"):
		# Nothing else acts on keys while someone is talking, but Esc still
		# opens the pause menu.
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _box.visible:
		return
	_line_time += delta
	if _open and _text.visible_characters >= 0:
		_typed += type_speed * delta
		if _typed >= _text.get_total_character_count():
			_text.visible_characters = -1
		else:
			_text.visible_characters = int(_typed)
	_ink.queue_redraw()


func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var width := minf(max_width, screen.x - 48.0)
	var text_width := width - padding.x * 2.0
	# Sized for the whole line, so it doesn't grow as it's typed.
	_text.custom_minimum_size = Vector2(text_width, 0.0)
	_text.size = Vector2(text_width, 0.0)
	var text_height := _text.get_combined_minimum_size().y
	var height := text_height + padding.y * 2.0
	_box.size = Vector2(width, height)
	_box.position = Vector2((screen.x - width) * 0.5,
			screen.y - bottom_margin - height + SLIDE * (1.0 - _in))
	_box.modulate.a = clampf(_in, 0.0, 1.0)
	_box.pivot_offset = _box.size * 0.5
	_box.scale = Vector2.ONE * lerpf(0.92, 1.0, clampf(_in, 0.0, 1.2))
	_text.position = padding
	var name_size_px := _name.get_combined_minimum_size()
	_name.position = Vector2(padding.x - 6.0, -name_size_px.y * 0.62)
	_name.size = name_size_px
	_ink.position = Vector2.ZERO
	_ink.size = _box.size


func _draw_ink() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var size := _box.size
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]
	for i in corners.size():
		corners[i] += _wobble(rng, 2.0)
	# The paper, a little skewed like the strokes.
	_ink.draw_colored_polygon(PackedVector2Array(corners), PAPER)
	var strokes: Array[PackedVector2Array] = []
	var colors: Array[Color] = []
	# Each side its own stroke, a bit long at the ends like a quick sketch.
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var dir := (b - a).normalized()
		strokes.append(PackedVector2Array([
			a - dir * rng.randf_range(0.0, 4.0),
			a.lerp(b, 0.33) + _wobble(rng, 1.2),
			a.lerp(b, 0.66) + _wobble(rng, 1.2),
			b + dir * rng.randf_range(1.0, 6.0),
		]))
		colors.append(ChecklistItem.INK)
	if _name.visible and _name.text != "":
		# Under the name, like the Checklist's title.
		var y := _name.position.y + _name.size.y - 4.0
		var left := _name.position.x - 3.0
		var right := _name.position.x + _name.size.x + 6.0
		strokes.append(PackedVector2Array([
			Vector2(left, y + rng.randf_range(-1.0, 1.0)),
			Vector2(lerpf(left, right, 0.5), y + 1.0 + rng.randf_range(-1.0, 1.0)),
			Vector2(right, y - 2.0 + rng.randf_range(-1.0, 1.0)),
		]))
		colors.append(ChecklistItem.INK)
	if _open and _text.visible_characters < 0:
		# A bobbing arrow in the corner: there's more, or it's done.
		var bob := sin(Time.get_ticks_msec() * 0.008) * 3.0
		var tip := Vector2(size.x - padding.x, size.y - padding.y * 0.6 + bob)
		var arrow := PackedVector2Array()
		for p in [Vector2(-7.0, -9.0), Vector2(0.0, 0.0), Vector2(7.0, -9.0)]:
			arrow.append(tip + p + _wobble(rng, 0.7))
		strokes.append(arrow)
		colors.append(ChecklistItem.INK)
	ChecklistItem.draw_strokes(_ink, strokes, colors)


func _wobble(rng: RandomNumberGenerator, amount: float) -> Vector2:
	return Vector2(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount))


func _set_in(value: float) -> void:
	_in = value
	_layout()
