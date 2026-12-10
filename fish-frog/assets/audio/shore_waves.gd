class_name ShoreWaves
extends Node
## The sea washing on the shore, in time with the music (see the Music
## autoload).
##
## The sound is a loop of swells, one every Sfx.SWELL_BEATS beats, played so
## each swell starts on its beat of the music. The sea rises and falls with
## them: its period is set to one swell, and it's at its lowest as each swell
## starts, rising as it breaks. Both are eased, or crossfaded for the sound,
## back into step whenever they drift out, as they do when the music loops.
##
## It's heard near the waterline: full within near_distance of it, from the
## listener, fading out by far_distance.

## The sea whose waves these are.
@export var water: Water
## Who hears the waves: the Player, whose animals' centre is used, or any
## Node3D. Unset, the camera.
@export var listener: Node3D
## Within this of the waterline the waves are at full volume (m).
@export_range(0.0, 100.0, 0.5) var near_distance := 8.0
## Past this from the waterline they're silent (m).
@export_range(0.0, 300.0, 0.5) var far_distance := 50.0
## Loudness of the waves at the waterline (dB).
@export_range(-60.0, 12.0, 0.5) var volume_db := -2.0
## Whether the sea's rise and fall is kept in step with the music.
@export var lock_water := true
## The most the sea runs fast or slow to get back in step, as a fraction of
## its usual speed.
@export_range(0.0, 1.0, 0.01) var max_catch_up := 0.25

# The Music autoload's script, for its tempo.
const MusicClock := preload("res://assets/audio/music.gd")
const DRIFT := 0.06  # s the sound may wander from the music before it's put back
const CROSSFADE := 0.5  # s to crossfade it back

# Two players, so the sound can crossfade to where it should be.
var _players: Array[AudioStreamPlayer] = []
var _current := 0
var _fade := 1.0  # 0..1 through a crossfade to _current; 1 when done
var _locked := false  # whether the sea has been put in step yet


func _ready() -> void:
	var stream: AudioStream = Sfx.OCEAN.duplicate()
	if "loop" in stream:
		stream.loop = true
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = -80.0
		add_child(player)
		_players.append(player)


func _physics_process(delta: float) -> void:
	var music := _music()
	if lock_water and is_instance_valid(water) and music:
		_keep_in_step(music.beats() / Sfx.SWELL_BEATS, delta)
	_keep_sound_in_step(music)
	_fade = minf(_fade + delta / CROSSFADE, 1.0)
	var near := _nearness()
	for i in 2:
		var gain := sin(_fade * PI * 0.5) if i == _current else cos(_fade * PI * 0.5)
		_players[i].volume_db = volume_db + linear_to_db(maxf(gain * near, 1e-4))
		if i != _current and _fade >= 1.0 and _players[i].playing:
			_players[i].stop()


## Starts the sound, or crossfades it, to where the music says it should
## be. Without music it just loops.
func _keep_sound_in_step(music: Node) -> void:
	var player := _players[_current]
	if not music:
		if not player.playing:
			player.play()
		return
	var length := player.stream.get_length()
	# A sound started now is heard the output latency later, so it's put
	# that far ahead.
	var ahead: float = music.beats() * 60.0 / MusicClock.BPM + AudioServer.get_output_latency()
	var want := fposmod(ahead, length)
	if not player.playing:
		player.play(want)
		_fade = 1.0
		return
	var at := player.get_playback_position() + AudioServer.get_time_since_last_mix()
	if absf(wrapf(at - want, -length * 0.5, length * 0.5)) > DRIFT and _fade >= 1.0:
		_current = 1 - _current
		_players[_current].play(want)
		_fade = 0.0


## How near the listener is to the waterline, 1 within near_distance down to
## 0 at far_distance.
func _nearness() -> float:
	if not is_instance_valid(water):
		return 0.0
	var at: Variant = _listener_position()
	if at == null:
		return 0.0
	var d := absf(water.shore_distance(at))
	return 1.0 - smoothstep(near_distance, maxf(far_distance, near_distance + 0.01), d)


func _listener_position() -> Variant:
	if is_instance_valid(listener):
		if listener.has_method("get_focus"):
			return listener.get_focus()
		return listener.global_position
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else null


## Eases the sea's rise and fall toward where it should be `phase` swells
## into the music: at its lowest as each swell starts. Snaps the first time,
## before anyone has seen it.
func _keep_in_step(phase: float, delta: float) -> void:
	var period := Sfx.SWELL_BEATS * 60.0 / MusicClock.BPM
	if not is_equal_approx(water.period, period):
		water.period = period
	# sin(TAU * x) is lowest at x = 0.75.
	var off := wrapf(phase + 0.75 - water.time / period, -0.5, 0.5) * period
	if not _locked:
		water.advance(off)
		_locked = true
		return
	var most := max_catch_up * delta
	water.advance(clampf(off, -most, most))


## The Music autoload while it's playing, or null.
func _music() -> Node:
	var music := get_node_or_null(^"/root/Music")
	return music if music and music.is_playing() else null
