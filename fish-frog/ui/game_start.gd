class_name GameStart
extends CanvasLayer
## Opens the game from black. The screen holds black for hold_time while the
## animals settle, then fades in over fade_time; the player can move once
## it's half way. The camera starts turned towards face, if set.

@export var player: Player
## The camera starts looking from the animals towards this.
@export var face: Node3D
@export var hold_time := 0.8
@export var fade_time := 2.0

var _black: ColorRect


func _ready() -> void:
	if get_parent().has_node("StormOpening"):
		queue_free()
		return
	layer = 100
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_black)
	if player:
		player.active = false
		_face()
	var tween := create_tween()
	tween.tween_interval(hold_time)
	tween.tween_property(_black, "color:a", 0.0, fade_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_callback(_start).set_delay(fade_time * 0.5)
	tween.tween_callback(queue_free)


func _face() -> void:
	var rig := player.get_node_or_null(^"CameraRig")
	if not rig or not is_instance_valid(face):
		return
	var to := face.global_position - player.get_center()
	to.y = 0.0
	if to.length_squared() > 1e-4:
		rig.look_along(Basis.looking_at(to))


func _start() -> void:
	if is_instance_valid(player):
		player.active = true
