class_name GroupSwitcher
extends CanvasLayer

const GameBindings := preload("res://ui/game_bindings.gd")

## In the bottom corners of the screen, hand-drawn like the Checklist and the
## Dialogue box: who Q and E switch to. The animal Q
## would take is in the bottom-left corner and the one E
## would take in the bottom-right, each in a little inked frame, as a flat
## picture of it in its colour with an inked outline, named underneath,
## with its key beside it. It's there while the player has more than one
## animal to switch between and is steering them (not while someone is
## talking, say), and the frame on the side of the key pressed jumps.
##
## Each picture is its animal's outline, taken by a camera of the side's
## own when the animal comes to that side, and once more when it has had a
## moment to settle (so not one it's dropped into mid-fall), then filled in
## flat; it isn't live. The camera looks from a little above, at its front
## if it's wider than it's long, like a crab, or else at its side, like a
## fish. Only that animal is drawn in it: the
## switcher puts it on the side's render layer (see LAYERS), which nothing
## else uses, while it's on that side.

## Render layers 19 and 20, one for the animal on each side.
const LAYERS: Array[int] = [1 << 18, 1 << 19]
const PAPER := Color(0.1, 0.07, 0.05, 0.72)
## Names the animals go by, by class, when it isn't their node's name.
const NAMES := {
	&"RiverFish": "Fish",
	&"Bird": "Bird",
	&"ContactCrab": "Crab",
	&"SpecialCrab": "Crab",
}

## The player whose animals it shows; its parent by default.
@export var player: Player
@export var font: Font = preload("res://assets/fonts/ShantellSans.ttf")
@export var font_size := 16
## Of each framed picture (px).
@export var portrait_size := Vector2(88.0, 88.0)
## From the sides and bottom of the screen (px).
@export var margin := Vector2(48.0, 12.0)
## Frames a second of the hand-drawn "boil" (see Checklist.boil_fps).
@export var boil_fps := 6.0
## The pictures' camera's field of view (degrees), and how far round from
## straight in front and down from level it looks (radians).
@export var portrait_fov := 30.0
@export var portrait_yaw := 0.4
@export var portrait_pitch := 0.35
## The inked outline round each animal (px on screen).
@export var outline_width := 2.0

# Pixels of picture per pixel of frame, for a sharp outline.
const PICTURE_SCALE := 2.0
# Space between the frame and the picture (px).
const INSET := 4.0
const SLIDE := 30.0
# How much of the animal's bounding sphere the picture takes in: a little
# inside the box's corners, as legs reach out but the body is the animal.
const PORTRAIT_FILL := 0.8
# Seconds after an animal comes to a side before its picture is taken again.
const SETTLE_TIME := 0.6

const ICON_SHADER := """
shader_type canvas_item;
uniform vec4 fill : source_color;
uniform vec4 line : source_color;
// In the picture's own pixels.
uniform float width = 4.0;
void fragment() {
	float inside = texture(TEXTURE, UV).a;
	float near = inside;
	for (int i = 0; i < 16; i++) {
		float angle = float(i) * 6.2831853 / 16.0;
		vec2 dir = vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE;
		near = max(near, texture(TEXTURE, UV + dir * width).a);
		near = max(near, texture(TEXTURE, UV + dir * width * 0.5).a);
	}
	float body = smoothstep(0.35, 0.65, inside);
	COLOR = vec4(mix(line.rgb, fill.rgb, body), max(body * fill.a, near * line.a));
}
"""

var _canvas: Control
var _lettering: Font
var _letters: Control
## 0..1, how far it has come in.
var _in := 0.0
## The left and right side's pictures.
var _sides: Array[Portrait] = []
var _was_shown := false


## One side's picture: the animal in it, and the camera that takes it.
class Portrait:
	var index := 0
	var viewport: SubViewport
	var camera: Camera3D
	var icon: TextureRect
	var animal: Node3D
	## Seconds until the picture is taken again, or below 0 for never.
	var retake := -1.0
	## The size of the frame, 1 at rest, jumping when switched to.
	var pop := 1.0
	var tween: Tween


func _ready() -> void:
	layer = 11
	if not player:
		player = get_parent() as Player
	_lettering = ChecklistItem.ink_font(font)
	_canvas = Control.new()
	_canvas.material = ChecklistItem.ink_material(boil_fps, true)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)
	var shader := Shader.new()
	shader.code = ICON_SHADER
	for i in 2:
		_sides.append(_make_side(i, shader))
	_letters = Control.new()
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letters.material = ChecklistItem.ink_material(boil_fps)
	_letters.draw.connect(_draw_letters)
	_canvas.add_child(_letters)
	_canvas.modulate.a = 0.0


func _make_side(index: int, shader: Shader) -> Portrait:
	var side := Portrait.new()
	side.index = index
	side.viewport = SubViewport.new()
	side.viewport.size = Vector2i(portrait_size * PICTURE_SCALE)
	side.viewport.transparent_bg = true
	side.viewport.msaa_3d = Viewport.MSAA_4X
	side.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	side.viewport.audio_listener_enable_3d = false
	add_child(side.viewport)
	side.camera = Camera3D.new()
	side.camera.cull_mask = LAYERS[index]
	side.camera.fov = portrait_fov
	side.camera.near = 0.01
	side.camera.far = 20.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	side.camera.environment = env
	side.viewport.add_child(side.camera)
	side.camera.current = true
	side.icon = TextureRect.new()
	side.icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	side.icon.stretch_mode = TextureRect.STRETCH_SCALE
	side.icon.texture = side.viewport.get_texture()
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"line", ChecklistItem.SHADOW)
	mat.set_shader_parameter(&"width", outline_width * PICTURE_SCALE)
	side.icon.material = mat
	side.icon.visible = false
	_canvas.add_child(side.icon)
	return side


## Whether it's on screen: the player is steering and has someone else to
## switch to.
func is_shown() -> bool:
	return is_instance_valid(player) and player.active and player.is_inside_tree() \
			and player.can_process() and player.get_cycle().size() >= 2


## The animals in the left and right pictures, or nulls while it's hidden.
func get_shown_animals() -> Array[Node3D]:
	var shown: Array[Node3D] = [null, null]
	if _was_shown:
		for i in 2:
			shown[i] = _sides[i].animal
	return shown


func _process(delta: float) -> void:
	var shown := is_shown()
	if shown:
		_update_animals()
	_was_shown = shown
	_in = move_toward(_in, 1.0 if shown else 0.0, delta * 4.0)
	_canvas.modulate.a = ease(_in, 0.5)
	if _in <= 0.0:
		return
	for side in _sides:
		if side.retake >= 0.0:
			side.retake -= delta
			if side.retake < 0.0 and is_instance_valid(side.animal):
				_take_picture(side)
	_layout()
	_canvas.queue_redraw()
	_letters.queue_redraw()


# The frame on the side of the key pressed jumps.
func _input(event: InputEvent) -> void:
	if not _was_shown or event.is_echo():
		return
	if event.is_action_pressed(&"control_previous"):
		_jump(_sides[0])
	elif event.is_action_pressed(&"control_next"):
		_jump(_sides[1])


## Who's on each side, with a fresh picture of anyone new there.
func _update_animals() -> void:
	for side in _sides:
		var animal := player.get_neighbour(-1 if side.index == 0 else 1)
		if animal == side.animal:
			continue
		if is_instance_valid(side.animal):
			_tag(side.animal, LAYERS[side.index], false)
		side.animal = animal
		side.icon.visible = animal != null
		if animal:
			_tag(animal, LAYERS[side.index], true)
			side.icon.material.set_shader_parameter(&"fill", color_of(animal))
			_take_picture(side)
			side.retake = SETTLE_TIME


func _jump(side: Portrait) -> void:
	if side.tween:
		side.tween.kill()
	side.tween = create_tween()
	side.tween.tween_method(func(v: float) -> void: side.pop = v, 1.0, 1.18, 0.07) \
			.set_ease(Tween.EASE_OUT)
	side.tween.tween_method(func(v: float) -> void: side.pop = v, 1.18, 1.0, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Puts the animal's own meshes on render layer `bit`, besides their own
## layers, or takes them off it. Not its labels, such as a Talker's.
func _tag(animal: Node3D, bit: int, on: bool) -> void:
	for node in animal.find_children("*", "GeometryInstance3D", true, false):
		if node is Label3D or node is SpriteBase3D:
			continue
		node.layers = node.layers | bit if on else node.layers & ~bit


## Points the side's camera at its animal and takes one picture, which
## stays until another animal comes to that side.
func _take_picture(side: Portrait) -> void:
	if not side.animal.is_inside_tree():
		return
	var animal := side.animal
	var local := _bounds(animal)
	var reach := maxf(local.size.length() * 0.5 * PORTRAIT_FILL, 0.05)
	# Its front if it's wide, like a crab; its side if it's long, like a fish.
	var axis := animal.global_basis.x if local.size.z > local.size.x * 1.2 else -animal.global_basis.z
	axis.y = 0.0
	if axis.length_squared() < 1e-4:
		axis = Vector3.FORWARD
	# Turned the same way round on both sides, toward the middle of the screen.
	var look := axis.normalized().rotated(Vector3.UP, portrait_yaw if side.index == 0 else -portrait_yaw)
	look = (look * cos(portrait_pitch) + Vector3.UP * sin(portrait_pitch)).normalized()
	var distance := reach / sin(deg_to_rad(portrait_fov) * 0.5)
	side.camera.global_transform = Transform3D(Basis.looking_at(-look, Vector3.UP),
			animal.global_transform * local.get_center() + look * distance)
	side.camera.far = distance + reach * 4.0
	side.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## The animal's meshes' box, in its own frame.
func _bounds(animal: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var to_local := animal.global_transform.affine_inverse()
	for node in animal.find_children("*", "GeometryInstance3D", true, false):
		if node is Label3D or node is SpriteBase3D or not node.is_visible_in_tree():
			continue
		var part: AABB = to_local * node.global_transform * node.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


## The colour the animal is drawn in: its get_color(), as the flags use,
## or else the colour of its first mesh.
static func color_of(animal: Node3D) -> Color:
	if animal.has_method(&"get_color"):
		return animal.get_color()
	for node in animal.find_children("*", "MeshInstance3D", true, false):
		var mat: Material = node.material_override
		if not mat and node.mesh and node.mesh.get_surface_count() > 0:
			mat = node.get_active_material(0)
		if mat is BaseMaterial3D:
			return mat.albedo_color
		if mat is ShaderMaterial and mat.get_shader_parameter(&"base_color") is Color:
			return mat.get_shader_parameter(&"base_color")
	return Color.WHITE


## What the animal is called in the switcher.
static func name_of(animal: Node3D) -> String:
	if not is_instance_valid(animal):
		return "Group"
	if &"display_name" in animal and str(animal.get(&"display_name")) != "":
		return str(animal.get(&"display_name"))
	var script: Script = animal.get_script()
	if script and NAMES.has(script.get_global_name()):
		return NAMES[script.get_global_name()]
	var words := String(animal.name).rstrip("0123456789").capitalize()
	return words.substr(0, 1) + words.substr(1).to_lower()


## Each side's frame, in the bottom corners, slid down out of sight as it
## goes.
func _rects() -> Array[Rect2]:
	var screen := _canvas.get_viewport_rect().size
	var name_height := _lettering.get_height(font_size)
	var top := screen.y - margin.y - name_height - portrait_size.y + SLIDE * (1.0 - _in)
	return [
		Rect2(Vector2(margin.x, top), portrait_size),
		Rect2(Vector2(screen.x - margin.x - portrait_size.x, top), portrait_size),
	]


func _layout() -> void:
	var rects := _rects()
	for side in _sides:
		var rect := rects[side.index].grow(-INSET)
		side.icon.position = rect.position
		side.icon.size = rect.size
		side.icon.pivot_offset = rect.size * 0.5
		side.icon.scale = Vector2.ONE * side.pop


func _draw_canvas() -> void:
	var rects := _rects()
	for side in _sides:
		_draw_side(side, rects[side.index])


func _draw_side(side: Portrait, rect: Rect2) -> void:
	if not is_instance_valid(side.animal):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = side.index * 101
	var centre := rect.get_center()
	_canvas.draw_set_transform(centre * (1.0 - side.pop), 0.0, Vector2.ONE * side.pop)
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]
	for c in corners.size():
		corners[c] += _wobble(rng, 2.0)
	_canvas.draw_colored_polygon(PackedVector2Array(corners), PAPER)
	var strokes: Array[PackedVector2Array] = []
	var colors: Array[Color] = []
	# Each side its own stroke, a bit long at the ends like a quick sketch.
	for c in 4:
		var a := corners[c]
		var b := corners[(c + 1) % 4]
		var dir := (b - a).normalized()
		strokes.append(PackedVector2Array([
			a - dir * rng.randf_range(0.0, 4.0),
			a.lerp(b, 0.33) + _wobble(rng, 1.2),
			a.lerp(b, 0.66) + _wobble(rng, 1.2),
			b + dir * rng.randf_range(1.0, 5.0),
		]))
		colors.append(ChecklistItem.INK)
	ChecklistItem.draw_strokes(_canvas, strokes, colors)
	_canvas.draw_set_transform(Vector2.ZERO)


func _draw_letters() -> void:
	var rects := _rects()
	for side in _sides:
		if not is_instance_valid(side.animal):
			continue
		var rect := rects[side.index]
		var centre := rect.get_center()
		_letters.draw_set_transform(centre * (1.0 - side.pop), 0.0, Vector2.ONE * side.pop)
		var key := GameBindings.key_name("control_previous" if side.index == 0 else "control_next")
		var inset := 8.0 + _lettering.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5
		var key_x := rect.end.x + inset if side.index == 0 else rect.position.x - inset
		_draw_text(key, Vector2(key_x, centre.y + font_size * 0.35), _lettering, font_size)
		var label_y := rect.end.y + _lettering.get_ascent(font_size) + 3.0
		_draw_text(name_of(side.animal), Vector2(centre.x, label_y), _lettering, font_size)
	_letters.draw_set_transform(Vector2.ZERO)


## `text` centred on `at`, which is on its baseline, in ink with a dark edge.
func _draw_text(text: String, at: Vector2, font_now: Font, size: int) -> void:
	var width := font_now.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := at - Vector2(width * 0.5, 0.0)
	_letters.draw_string_outline(font_now, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6,
			ChecklistItem.SHADOW)
	_letters.draw_string(font_now, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ChecklistItem.INK)


func _wobble(rng: RandomNumberGenerator, amount: float) -> Vector2:
	return Vector2(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount))
