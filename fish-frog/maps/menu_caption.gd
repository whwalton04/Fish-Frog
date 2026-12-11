extends Control
## Apply the ink shader to the caption while the native control handles input.
var caption: String
var hover_tween: Tween

func attach(host: Control) -> void:
	material = boil_material(hash(host.get_path()))
	caption = host.text
	host.accessibility_name = caption
	host.custom_minimum_size.y = maxf(host.custom_minimum_size.y, host.get_combined_minimum_size().y)
	host.text = ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.draw.connect(queue_redraw)
	host.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if host is Button:
		host.mouse_entered.connect(_set_hovered.bind(true))
		host.mouse_exited.connect(_set_hovered.bind(false))

func _set_hovered(hovered: bool) -> void:
	var host := get_parent() as Button
	pivot_offset = Vector2(0.0 if host is CheckButton else size.x * 0.5, size.y * 0.5)
	if hover_tween:
		hover_tween.kill()
	hover_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hover_tween.tween_property(self, "scale", Vector2.ONE * (1.12 if hovered and not host.disabled else 1.0), 0.12)

static func boil_material(seed_value: int) -> ShaderMaterial:
	var ink := preload("res://maps/letter_boil.tres").duplicate() as ShaderMaterial
	ink.set_shader_parameter("pattern_offset", Vector2(seed_value & 65535, (seed_value >> 16) & 65535) / 65536.0)
	return ink

func _draw() -> void:
	var host := get_parent() as Control
	var font_size := host.get_theme_font_size("font_size")
	var base_font := host.get_theme_font("font")
	var width := base_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x := (size.x - width) * 0.5
	var color_key := "font_color"
	if host is Button:
		match host.get_draw_mode():
			BaseButton.DRAW_DISABLED: color_key = "font_disabled_color"
			_: color_key = "font_focus_color" if host.has_focus() else "font_color"
	if host is Label:
		x = 0
	elif host is CheckButton:
		x = host.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
	var baseline := (size.y - base_font.get_height(font_size)) * 0.5 + base_font.get_ascent(font_size)
	var color := host.get_theme_color(color_key)
	var outline := host.get_theme_color("font_outline_color")
	var thickness := host.get_theme_constant("outline_size")
	var at := Vector2(roundf(x), roundf(baseline))
	draw_string_outline(base_font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, thickness, outline)
	draw_string(base_font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
