class_name Talker
extends Node3D
## Gives whatever it's put under something to say. Until it has spoken, a
## white question mark floats over it; when one of the player's animals
## comes within talk_radius, the player stops, both turn to face each other,
## the camera closes in to frame the two (see CameraRig.frame_shot()), and
## the Dialogue box says lines. A page with a node in line_focus shows that
## instead, close up, while it's read. Afterwards the player carries on, any
## add_items go on the Checklist, and with join_after the animal it's under
## joins the player's group.
##
## Drop one under an animal (or a sign, or anything 3D) and fill in
## speaker_name and lines; one line per page of the box. Put the animal in
## the `strangers` group too if it shouldn't join before it has spoken.
## With on_interact it waits for the player to press interact (E) instead,
## and the question mark turns to an E while the animals are near enough.

signal talked

@export var speaker_name := ""
## Each is one page of the dialogue box.
@export_multiline var lines := PackedStringArray()
## How near one of the player's animals comes before it speaks, across the
## ground (m).
@export var talk_radius := 0.9
## For each page, something to show close up while it's read; leave a page
## empty (or the list short) to keep the two of them in view. A ShotMark
## sets how far back and how steeply the camera looks at it, for something
## bigger than an animal, such as a pond.
@export var line_focus: Array[NodePath] = []
## Put on the Checklist when it has finished speaking.
@export var add_items := PackedStringArray()
## The animal it's under joins the player's group once it has spoken.
@export var join_after := false
## Speaks only the first time. Otherwise it speaks again each time the
## animals come back after going twice talk_radius away.
@export var one_shot := true
## Starts speaking by itself when the animals come within talk_radius. Off,
## it speaks only when something calls talk(), as a RiverFish does once it
## has shown itself.
@export var on_approach := true
## Starts speaking when the player presses interact (E) with one of the
## animals within talk_radius, rather than as soon as they come near
## (on_approach then does nothing).
@export var on_interact := false
## How high over its parent the question mark floats (m).
@export var marker_height := 0.32
@export var marker_font: Font = preload("res://assets/fonts/ShantellSans.ttf")

var _marker: Label3D
var _fonts: Array[Font] = []
var _talking := false
var _done := false
var _armed := true
var _boil_clock := 0.0
var _frame := 0
## The animal within talk_radius that interact would speak to, if any.
var _listener: Node3D


func _ready() -> void:
	_fonts = ChecklistItem.boil_fonts(marker_font, PackedFloat32Array([45.0, -45.0, 15.0]))
	_marker = Label3D.new()
	_marker.text = "?"
	_marker.font = _fonts[0]
	_marker.font_size = 96
	_marker.pixel_size = 0.0022
	_marker.outline_size = 22
	_marker.modulate = Color.WHITE
	_marker.outline_modulate = ChecklistItem.SHADOW
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.shaded = false
	_marker.top_level = true
	add_child(_marker)
	_place_marker(0.0)


func _process(delta: float) -> void:
	if not _marker.visible:
		return
	_boil_clock += delta
	if _boil_clock >= 1.0 / 6.0:
		_boil_clock = 0.0
		_frame += 1
		_marker.font = _fonts[_frame % _fonts.size()]
		_marker.rotation.z = [0.08, -0.06, 0.02][_frame % 3]
	_place_marker(Time.get_ticks_msec() / 1000.0)


func _physics_process(_delta: float) -> void:
	_listener = null
	if not (on_approach or on_interact) or _talking or (one_shot and _done) \
			or Dialogue.is_open():
		_show_reach()
		return
	var player := Player.find(get_tree())
	if not player or not player.active:
		_show_reach()
		return
	var nearest: Node3D = null
	var nearest_distance := INF
	for animal in player.get_animals():
		var distance := _ground_distance(animal)
		if distance < nearest_distance:
			nearest = animal
			nearest_distance = distance
	if on_interact:
		if nearest and nearest_distance < talk_radius:
			_listener = nearest
	elif not _armed:
		_armed = nearest_distance > talk_radius * 2.0
	elif nearest and nearest_distance < talk_radius:
		talk(player, nearest)
	_show_reach()


func _unhandled_input(event: InputEvent) -> void:
	if on_interact and is_instance_valid(_listener) and not event.is_echo() \
			and event.is_action_pressed("interact"):
		var player := Player.find(get_tree())
		if player and player.active:
			get_viewport().set_input_as_handled()
			talk(player, _listener)


func _show_reach() -> void:
	if _marker:
		_marker.text = "E" if is_instance_valid(_listener) else "?"


## Says its lines now, to listener, one of player's animals.
func talk(player: Player, listener: Node3D) -> void:
	if _talking or not Dialogue.say(speaker_name, lines):
		return
	_talking = true
	_armed = false
	_listener = null
	_marker.visible = false
	var speaker := get_parent() as Node3D
	var was_active := player.active
	player.active = false
	var rig := player.get_node_or_null(^"CameraRig")
	var frame_page := func(index: int) -> void:
		if not rig or not speaker:
			return
		var focus: Node3D = null
		if index < line_focus.size() and not line_focus[index].is_empty():
			focus = get_node_or_null(line_focus[index]) as Node3D
		if focus:
			rig.frame_shot(focus, true)
		else:
			rig.frame_shot(speaker)
	frame_page.call(0)
	Dialogue.line_started.connect(frame_page)
	if speaker:
		_face(listener, speaker.global_position)
		_face(speaker, listener.global_position)
	await Dialogue.finished
	Dialogue.line_started.disconnect(frame_page)
	if rig:
		rig.end_shot(speaker)
	if is_instance_valid(player):
		player.active = was_active
		if join_after and speaker and "move_direction" in speaker:
			player.add_animal(speaker)
	var checklist := get_node_or_null(^"/root/Checklist")
	if checklist:
		for text in add_items:
			checklist.add_item(text)
	_talking = false
	_done = true
	_marker.visible = not one_shot
	talked.emit()


func _face(animal: Node3D, at: Vector3) -> void:
	if not is_instance_valid(animal) or not "facing_direction" in animal:
		return
	var to := at - animal.global_position
	to.y = 0.0
	if to.length_squared() > 1e-4:
		animal.facing_direction = to.normalized()


func _ground_distance(animal: Node3D) -> float:
	var d := animal.global_position - global_position
	return Vector2(d.x, d.z).length()


func _place_marker(time: float) -> void:
	var size: float = get_parent().get("size") if "size" in get_parent() else 1.0
	_marker.global_position = global_position \
			+ Vector3.UP * (marker_height + sin(time * 2.5) * 0.015) * size
