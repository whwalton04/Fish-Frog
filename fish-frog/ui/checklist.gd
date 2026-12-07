extends CanvasLayer
## The goal checklist in the top-left corner, hand-drawn. It's an autoload,
## so any script can reach it as `Checklist`:
##
##     Checklist.add_item("Find the bird!")           # its id is its text...
##     Checklist.add_item("Climb the peak", &"peak")  # ...or one you give it
##     Checklist.check_item(&"peak")                  # tick it off
##     Checklist.check_item(&"peak", 3.0)             # tick it, gone 3 s later
##     Checklist.uncheck_item(&"peak")
##     Checklist.set_item_text(&"peak", "Climb the other peak")
##     Checklist.remove_item(&"peak")
##
## For areas of the map, a ChecklistTrigger does this without a script.
##
## New items go on the bottom. Each call returns whether it changed anything:
## adding an id that's already there, or checking one that isn't, does
## nothing. The animations queue up, so calling several at once (adding then
## checking straight away, say) plays them one after another. The list and
## its title are hidden while there's nothing on it.

signal item_added(id: StringName)
signal item_checked(id: StringName)
signal item_unchecked(id: StringName)
signal item_removed(id: StringName)

## Put on the list when the game starts.
@export var starting_items := PackedStringArray(["Find the bird!"])
## Above the items; empty for none.
@export var title := "To do"
@export var font: Font = preload("res://assets/fonts/ShantellSans.ttf")
@export var font_size := 24
## From the top-left corner of the screen (px).
@export var margin := Vector2(24.0, 18.0)
## How many times a second the lines and letters are redrawn with a fresh
## wobble, like hand-drawn animation; 0 keeps them still.
@export var boil_fps := 6.0
## Shantell Sans' bounce axis (-100..100) for successive boil frames: the
## letters hop between these. Its informal axis is always at full, for the
## Comic-ish shapes. Other fonts ignore both.
@export var bounces := PackedFloat32Array([45.0, -45.0, 15.0])
## Seconds between items added at once, so they arrive one at a time.
@export var add_stagger := 0.18

var _items: Dictionary[StringName, ChecklistItem] = {}
var _list: VBoxContainer
var _title: Label
var _title_tween: Tween
var _fonts: Array[Font] = []
var _frame := 0
var _boil_clock := 0.0
## When the next item added may start appearing (s, ticks).
var _next_add_at := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_fonts()
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.position = margin
	_list.add_theme_constant_override("separation", 4)
	add_child(_list)
	_title = Label.new()
	_title.text = title
	_title.visible = title != ""
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title.add_theme_font_override("font", _font_for(0))
	_title.add_theme_font_size_override("font_size", font_size + 6)
	_title.add_theme_color_override("font_color", ChecklistItem.INK)
	_title.add_theme_color_override("font_outline_color", ChecklistItem.SHADOW)
	_title.add_theme_constant_override("outline_size", 6)
	_title.modulate.a = 0.0
	_title.draw.connect(_draw_title_underline)
	_list.add_child(_title)
	for text in starting_items:
		add_item(text)


func _process(delta: float) -> void:
	if boil_fps <= 0.0:
		return
	_boil_clock += delta
	if _boil_clock < 1.0 / boil_fps:
		return
	_boil_clock = 0.0
	_frame += 1
	var font_now := _font_for(_frame)
	_title.add_theme_font_override("font", font_now)
	_title.queue_redraw()
	for child in _list.get_children():
		if child is ChecklistItem:
			child.boil(_frame, font_now)


## Puts text on the bottom of the list, unchecked. id defaults to the text.
func add_item(text: String, id: StringName = &"") -> bool:
	if id == &"":
		id = StringName(text)
	if _items.has(id):
		return false
	var item := ChecklistItem.new()
	item.setup(id, text, _font_for(_frame), font_size)
	item.left.connect(_on_item_left)
	_items[id] = item
	_list.add_child(item)
	var now := Time.get_ticks_msec() / 1000.0
	var delay := maxf(0.0, _next_add_at - now)
	_next_add_at = now + delay + add_stagger
	item.appear(delay)
	_show_title(true)
	item_added.emit(id)
	return true


## Ticks the item off. With remove_after of 0 or more, it also comes off the
## list that many seconds after the tick has been drawn.
func check_item(id: StringName, remove_after := -1.0) -> bool:
	var item: ChecklistItem = _items.get(id)
	if not item or item.checked:
		return false
	item.set_checked(true)
	item_checked.emit(id)
	if remove_after >= 0.0:
		get_tree().create_timer(item.busy_time() + remove_after).timeout.connect(func() -> void:
			if is_instance_valid(item) and _items.get(id) == item and item.checked:
				remove_item(id))
	return true


func uncheck_item(id: StringName) -> bool:
	var item: ChecklistItem = _items.get(id)
	if not item or not item.checked:
		return false
	item.set_checked(false)
	item_unchecked.emit(id)
	return true


## Takes the item off the list; the ones below close up the gap.
func remove_item(id: StringName) -> bool:
	var item: ChecklistItem = _items.get(id)
	if not item:
		return false
	_items.erase(id)
	item.leave()
	item_removed.emit(id)
	return true


func set_item_text(id: StringName, text: String) -> bool:
	var item: ChecklistItem = _items.get(id)
	if not item or item.get_text() == text:
		return false
	item.set_text(text)
	return true


func has_item(id: StringName) -> bool:
	return _items.has(id)


func is_checked(id: StringName) -> bool:
	return _items.has(id) and _items[id].checked


## The ids on the list, top to bottom.
func get_item_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for child in _list.get_children():
		if child is ChecklistItem and not child.leaving:
			ids.append(child.id)
	return ids


## Takes everything off the list.
func clear() -> void:
	for id in get_item_ids():
		remove_item(id)


func _on_item_left() -> void:
	if _items.is_empty():
		_show_title(false)


func _show_title(shown: bool) -> void:
	var target := 1.0 if shown else 0.0
	if is_equal_approx(_title.modulate.a, target) and not _title_tween:
		return
	if _title_tween:
		_title_tween.kill()
	_title_tween = create_tween()
	_title_tween.tween_property(_title, "modulate:a", target, 0.25)
	_title_tween.tween_callback(func() -> void: _title_tween = null)


func _draw_title_underline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _frame * 31 + 7
	var width := _title.get_combined_minimum_size().x
	var y := _title.size.y - 3.0
	var line := PackedVector2Array([
		Vector2(-3.0, y + rng.randf_range(-1.0, 1.0)),
		Vector2(width * 0.5, y + 1.0 + rng.randf_range(-1.0, 1.0)),
		Vector2(width + 8.0, y - 2.0 + rng.randf_range(-1.0, 1.0)),
	])
	ChecklistItem.draw_strokes(_title, [line], [ChecklistItem.INK])


func _make_fonts() -> void:
	_fonts.clear()
	var server := TextServerManager.get_primary_interface()
	for bounce in bounces if not bounces.is_empty() else PackedFloat32Array([0.0]):
		var variation := FontVariation.new()
		variation.base_font = font
		variation.variation_opentype = {
			server.name_to_tag("INFM"): 100.0,
			server.name_to_tag("BNCE"): bounce,
			server.name_to_tag("wght"): 560.0,
		}
		_fonts.append(variation)


func _font_for(frame: int) -> Font:
	return _fonts[frame % _fonts.size()]
