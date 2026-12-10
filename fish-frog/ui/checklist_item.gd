class_name ChecklistItem
extends Control
## One line of the Checklist: a hand-drawn box and its text, and once it's
## checked a tick in the box and a line through the text. The Checklist
## autoload makes, animates and frees these: use its API rather than this.

## Emitted when it has finished leaving the list, just before it's freed.
signal left

## Side of the box (px).
const BOX := 20.0
## Space between the box and the text (px).
const GAP := 12.0
## How far it slides in from and out to the left (px).
const SLIDE := 40.0
const INK := Color(1.0, 0.97, 0.9)
const TICK_INK := Color(0.6, 1.0, 0.45)
const SHADOW := Color(0.1, 0.07, 0.05, 0.85)
## The text's colour once checked; its dark outline stays.
const DONE_INK := Color(0.72, 0.71, 0.68)
const LINE_WIDTH := 2.5
## Width of the dark edge each side of a line (px).
const EDGE := 2.0

var id: StringName
var checked := false
## True from remove until it's freed.
var leaving := false

var _label: Label
var _ink: Control
var _seed := 0
## Each 0..1, animated by the tweens. _shown is how much of its height it
## takes in the list, _in how far it has slid in (and faded in), _tick and
## _strike how much of the tick and the line through are drawn, and _pop
## the box's size.
var _shown := 0.0: set = _set_shown
var _in := 0.0: set = _set_in
var _tick := 0.0: set = _set_tick
var _strike := 0.0: set = _set_strike
var _pop := 1.0: set = _set_pop
var _move: Tween
var _mark: Tween
## When the animation in progress ends (ticks, ms), so the next one waits.
var _busy_until := 0


func setup(item_id: StringName, text: String, font: Font, font_size: int) -> void:
	id = item_id
	_seed = hash(item_id)
	mouse_filter = MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.text = text
	_label.mouse_filter = MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", font_size)
	_label.add_theme_color_override("font_color", INK)
	_label.add_theme_color_override("font_outline_color", SHADOW)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	# Drawn after the label, so the line through goes over the text.
	_ink = Control.new()
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.draw.connect(_draw_ink)
	add_child(_ink)
	_label.minimum_size_changed.connect(_layout)
	_layout()


func _ready() -> void:
	_layout()


## Grows its row, then slides in, after delay seconds.
func appear(delay: float) -> void:
	_restart_move()
	_move.tween_property(self, "_shown", 1.0, 0.18).set_delay(delay) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move.tween_property(self, "_in", 1.0, 0.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_busy_until = _now() + int((delay + 0.58) * 1000.0)


## Slides out and closes up its row once what it's doing has finished, then
## emits left and frees itself.
func leave() -> void:
	leaving = true
	_restart_move()
	_move.tween_interval(_wait())
	_move.tween_property(self, "_in", 0.0, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_move.tween_property(self, "_shown", 0.0, 0.18) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move.tween_callback(func() -> void:
		left.emit()
		queue_free())


func set_checked(value: bool) -> void:
	if value == checked:
		return
	checked = value
	if _mark:
		_mark.kill()
	_mark = create_tween()
	var wait := _wait()
	_mark.tween_interval(wait)
	if checked:
		# The box jumps and the item wiggles while the tick is drawn, then the
		# line goes through the text.
		_mark.tween_property(self, "_pop", 1.35, 0.08).set_ease(Tween.EASE_OUT)
		_mark.parallel().tween_property(self, "_tick", 1.0, 0.22) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_mark.parallel().tween_property(self, "rotation", -0.06, 0.08)
		_mark.tween_property(self, "_pop", 1.0, 0.25) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_mark.parallel().tween_property(self, "rotation", 0.0, 0.35) \
				.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_mark.parallel().tween_property(self, "_strike", 1.0, 0.3) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT).set_delay(0.05)
		_mark.parallel().tween_method(_set_text_color, INK, DONE_INK, 0.3).set_delay(0.05)
		_busy_until = _now() + int((wait + 0.45) * 1000.0)
	else:
		_mark.tween_property(self, "_strike", 0.0, 0.15)
		_mark.parallel().tween_method(_set_text_color, DONE_INK, INK, 0.15)
		_mark.tween_property(self, "_tick", 0.0, 0.12)
		_busy_until = _now() + int((wait + 0.27) * 1000.0)


func get_text() -> String:
	return _label.text


func set_text(text: String) -> void:
	if text == _label.text:
		return
	_label.text = text
	# A little jump so the change is seen.
	var pop := create_tween()
	pop.tween_property(self, "_pop", 1.25, 0.08)
	pop.tween_property(self, "_pop", 1.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Seconds until the animation in progress ends.
func busy_time() -> float:
	return _wait()


## Redraws the lines with a new wobble and the text in font, one frame of the
## hand-drawn "boil".
func boil(frame: int, font: Font) -> void:
	_seed = hash(id) + frame * 7919
	_label.add_theme_font_override("font", font)
	_ink.queue_redraw()


## The hand-drawn "boil" frames of font: one variation per bounce, for
## Shantell Sans' bounce axis (-100..100), with its informal axis at full for
## the Comic-ish shapes. Other fonts ignore both.
static func boil_fonts(font: Font, bounces: PackedFloat32Array) -> Array[Font]:
	var fonts: Array[Font] = []
	var server := TextServerManager.get_primary_interface()
	for bounce in bounces if not bounces.is_empty() else PackedFloat32Array([0.0]):
		var variation := FontVariation.new()
		variation.base_font = font
		variation.variation_opentype = {
			server.name_to_tag("INFM"): 100.0,
			server.name_to_tag("BNCE"): bounce,
			server.name_to_tag("wght"): 560.0,
		}
		fonts.append(variation)
	return fonts


## Draws each line as a hand-inked stroke with a dark edge, all the edges
## first so they don't cut across the ink where lines cross.
static func draw_strokes(canvas: CanvasItem, strokes: Array[PackedVector2Array],
		colors: Array[Color]) -> void:
	for pass_index in 2:
		for i in strokes.size():
			var points := strokes[i]
			if points.size() < 2 or points[0].distance_to(points[-1]) < 0.5:
				continue
			var width := LINE_WIDTH + (EDGE * 2.0 if pass_index == 0 else 0.0)
			var color := SHADOW if pass_index == 0 else colors[mini(i, colors.size() - 1)]
			canvas.draw_polyline(points, color, width, true)
			# Round ends and joins.
			for p in points:
				canvas.draw_circle(p, width * 0.5, color, true, -1.0, true)


## The first t (0..1) of the line through points, by length.
static func partial_line(points: PackedVector2Array, t: float) -> PackedVector2Array:
	if t >= 1.0:
		return points
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	var remaining := total * maxf(t, 0.0)
	var out := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var length := points[i - 1].distance_to(points[i])
		if remaining >= length:
			out.append(points[i])
			remaining -= length
		else:
			out.append(points[i - 1].lerp(points[i], remaining / length))
			break
	return out


func _draw_ink() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var row := _row_height()
	var centre := Vector2(_slide_x() + BOX * 0.5, row * 0.5)
	var half := BOX * 0.5 * _pop
	var corners: Array[Vector2] = [
		centre + Vector2(-half, -half), centre + Vector2(half, -half),
		centre + Vector2(half, half), centre + Vector2(-half, half),
	]
	for i in corners.size():
		corners[i] += _wobble(rng, 1.2)
	var strokes: Array[PackedVector2Array] = []
	var colors: Array[Color] = []
	# Each side its own stroke, a bit long at the ends like a quick sketch.
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var dir := (b - a).normalized()
		strokes.append(PackedVector2Array([
			a - dir * rng.randf_range(0.0, 2.0),
			(a + b) * 0.5 + _wobble(rng, 0.7),
			b + dir * rng.randf_range(0.5, 3.0),
		]))
		colors.append(INK)
	if _tick > 0.0:
		# Out of the top right of the box, as a quick tick would.
		var tick := PackedVector2Array()
		for p in [Vector2(-0.45, -0.05), Vector2(-0.1, 0.35), Vector2(0.7, -0.8)]:
			tick.append(centre + p * BOX * _pop + _wobble(rng, 0.8))
		strokes.append(partial_line(tick, _tick))
		colors.append(TICK_INK)
	if _strike > 0.0:
		var left_x := _label.position.x - 5.0
		var right_x := _label.position.x + _label.size.x + 5.0
		var y := _label.position.y + _label.size.y * 0.55
		var line := PackedVector2Array([
			Vector2(left_x, y + rng.randf_range(-1.0, 2.0)),
			Vector2(lerpf(left_x, right_x, 0.5), y + rng.randf_range(-1.5, 1.5)),
			Vector2(right_x, y - 2.0 + rng.randf_range(-1.5, 1.0)),
		])
		strokes.append(partial_line(line, _strike))
		colors.append(INK)
	draw_strokes(_ink, strokes, colors)


func _layout() -> void:
	if not _label:
		return
	var row := _row_height()
	var text_size := _label.get_combined_minimum_size()
	var width := BOX + GAP + text_size.x + 8.0
	custom_minimum_size = Vector2(width, row * _shown)
	_label.position = Vector2(_slide_x() + BOX + GAP, (row - text_size.y) * 0.5)
	_label.size = text_size
	_ink.position = Vector2.ZERO
	_ink.size = Vector2(width, row)
	modulate.a = clampf(_in, 0.0, 1.0)
	pivot_offset = Vector2(BOX * 0.5, row * 0.5)
	_ink.queue_redraw()


func _row_height() -> float:
	return maxf(_label.get_combined_minimum_size().y, BOX + 8.0)


func _slide_x() -> float:
	return -SLIDE * (1.0 - _in)


func _wobble(rng: RandomNumberGenerator, amount: float) -> Vector2:
	return Vector2(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount))


func _restart_move() -> void:
	if _move:
		_move.kill()
	_move = create_tween()


func _wait() -> float:
	return maxf(0.0, (_busy_until - _now()) / 1000.0)


func _now() -> int:
	return Time.get_ticks_msec()


func _set_text_color(color: Color) -> void:
	_label.add_theme_color_override("font_color", color)


func _set_shown(value: float) -> void:
	_shown = value
	_layout()


func _set_in(value: float) -> void:
	_in = value
	_layout()


func _set_tick(value: float) -> void:
	_tick = value
	if _ink:
		_ink.queue_redraw()


func _set_strike(value: float) -> void:
	_strike = value
	if _ink:
		_ink.queue_redraw()


func _set_pop(value: float) -> void:
	_pop = value
	if _ink:
		_ink.queue_redraw()
