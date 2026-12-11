extends Sprite3D
## Displays a canvas-shaded glyph in the world, with the same ink as the HUD.

var _viewport := SubViewport.new()
var _label := Label.new()

var text: String:
	get:
		return _label.text
	set(value):
		if _label.text != value:
			_label.text = value
			_fit_label()


func _init(font: Font) -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	shaded = false
	top_level = true
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	add_child(_viewport)
	_label.add_theme_font_override("font", ChecklistItem.ink_font(font))
	_label.add_theme_font_size_override("font_size", 96)
	_label.add_theme_constant_override("outline_size", 22)
	_label.add_theme_color_override("font_outline_color", ChecklistItem.SHADOW)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.material = preload("res://maps/letter_boil.tres")
	_viewport.add_child(_label)
	texture = _viewport.get_texture()


func _ready() -> void:
	_fit_label()


func _fit_label() -> void:
	# Leave room for the outline and for wider, rebound interaction keys.
	_viewport.size = Vector2i(_label.get_minimum_size().ceil()) + Vector2i(52, 52)
	_label.size = _viewport.size
