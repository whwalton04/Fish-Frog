extends Node
## The main theme, "Nolstagic Complex on this Isolated Island once more",
## looping under the whole game. It's an autoload, so any script can reach it
## as `Music`, and keep time with it:
##
##     Music.beats()              # where the song is now, in beats
##     Music.seconds_per_beat()
##
## The beat grid was measured from the recording: it's a steady 104 BPM in
## 4/4 with the first downbeat at the very start, so beats() is a whole
## multiple of BEATS_PER_BAR on each downbeat. It counts what can be heard,
## not what has been mixed: the output latency is taken off.

const THEME: AudioStream = preload("res://assets/audio/music/nolstagic_complex.mp3")
const BPM := 104.0
const BEATS_PER_BAR := 4
## Where the first downbeat falls in the recording (s).
const FIRST_DOWNBEAT := 0.0

## Loudness of the theme (dB).
@export_range(-60.0, 12.0, 0.5) var volume_db := 0.0:
	set(value):
		volume_db = value
		if _player:
			_player.volume_db = value

var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var stream: AudioStream = THEME.duplicate()
	if "loop" in stream:
		stream.loop = true
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.volume_db = volume_db
	add_child(_player)
	_player.play()


func is_playing() -> bool:
	return _player != null and _player.playing


func seconds_per_beat() -> float:
	return 60.0 / BPM


## Where the song is as heard now, in beats from its first downbeat. Starts
## again from 0 each time it loops.
func beats() -> float:
	if not is_playing():
		return 0.0
	var heard := _player.get_playback_position() + AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	return (heard - FIRST_DOWNBEAT) / seconds_per_beat()
