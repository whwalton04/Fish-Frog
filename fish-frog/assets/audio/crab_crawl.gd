class_name CrabCrawl
extends AudioStreamPlayer3D
## The patter of a crab's feet as it walks, under a ContactCrab. Loops all
## the time, its volume following how fast the crab is walking on its own
## legs: silent standing still, riding another crab, carried, in the air or
## sliding with no input.

## Loudness at full walking speed (dB).
@export_range(-60.0, 12.0, 0.5) var walk_volume_db := 0.0
## How quickly the sound follows the crab's pace (per second).
@export_range(0.5, 30.0, 0.5) var response := 10.0

var _crab: ContactCrab
var _level := 0.0


func _ready() -> void:
	_crab = get_parent() as ContactCrab
	if not stream:
		stream = Sfx.CRAB_CRAWL.duplicate()
	if "loop" in stream:
		stream.loop = true
	unit_size = Sfx.UNIT_SIZE
	max_distance = Sfx.MAX_DISTANCE
	volume_db = -80.0
	if not _crab or Engine.is_editor_hint():
		return
	# Smaller crabs patter higher; each a little different.
	pitch_scale = clampf(1.0 / sqrt(_crab.size), 0.7, 1.6) * randf_range(0.95, 1.05)
	play(randf() * stream.get_length())


func _physics_process(delta: float) -> void:
	if not _crab:
		return
	_level = lerpf(_level, _pace(), 1.0 - exp(-response * delta))
	volume_db = walk_volume_db + linear_to_db(maxf(_level, 1e-4))
	stream_paused = _level < 0.01


## How fast the crab is walking itself, 0..1 of its full speed.
func _pace() -> float:
	if _crab.is_carried() or _crab.mount or _crab._airborne:
		return 0.0
	var trying := clampf(_crab.move_direction.length(), 0.0, 1.0)
	var v := _crab.linear_velocity
	var going := Vector2(v.x, v.z).length() / maxf(_crab.move_speed * _crab.size, 0.01)
	return minf(trying, clampf(going, 0.0, 1.0))
