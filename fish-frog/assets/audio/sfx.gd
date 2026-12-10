class_name Sfx
## The game's sound effects, and fire-and-forget playing of them in the world
## where something happened:
##
##     Sfx.play_at(self, Sfx.splash(speed), global_position)
##
## Each sound plays on its own AudioStreamPlayer3D, freed when it finishes.
## Ongoing sounds have their own players: the waves (ShoreWaves) and each
## crab's crawling (CrabCrawl).

const SPLASH_SMALL: AudioStream = preload("res://assets/audio/sfx/splash_small.ogg")
const SPLASH_MEDIUM: AudioStream = preload("res://assets/audio/sfx/splash_medium.ogg")
const SPLASH_LARGE: AudioStream = preload("res://assets/audio/sfx/splash_large.ogg")
## The sea, 10 bars of the music long, a swell every SWELL_BEATS beats from
## its start (see ShoreWaves).
const OCEAN: AudioStream = preload("res://assets/audio/sfx/ocean_loop.ogg")
const SWELL_BEATS := 10
## Rapid little feet on sand, to loop (see CrabCrawl).
const CRAB_CRAWL: AudioStream = preload("res://assets/audio/sfx/crab_crawl.ogg")

## Distance at which a sound is heard at its full volume (m); it fades past
## this, and is silent past MAX_DISTANCE.
const UNIT_SIZE := 4.0
const MAX_DISTANCE := 60.0

# Sound -> when it last started (ms), so one doesn't stack on itself.
static var _last_played := {}


## The splash for something going into the water falling at `speed` (m/s).
static func splash(speed: float) -> AudioStream:
	if speed < 3.5:
		return SPLASH_SMALL
	if speed < 6.0:
		return SPLASH_MEDIUM
	return SPLASH_LARGE


## Plays `stream` at `at`, at volume_db, its pitch varied by up to
## ±pitch_spread so repeats don't sound the same. Skipped if the same sound
## started less than min_gap seconds ago. Returns the player, or null if
## skipped.
static func play_at(from: Node, stream: AudioStream, at: Vector3, volume_db := 0.0,
		pitch_spread := 0.06, min_gap := 0.08) -> AudioStreamPlayer3D:
	if not stream or not from or not from.is_inside_tree():
		return null
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(stream, -1_000_000)) < int(min_gap * 1000.0):
		return null
	_last_played[stream] = now
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	player.unit_size = UNIT_SIZE
	player.max_distance = MAX_DISTANCE
	player.finished.connect(player.queue_free)
	var root := from.get_tree().current_scene
	if not root:
		root = from.get_tree().root
	root.add_child(player)
	player.global_position = at
	player.play()
	return player
