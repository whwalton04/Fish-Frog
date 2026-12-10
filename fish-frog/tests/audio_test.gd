extends SceneTree
## Headless test of the music and the sounds in time with it. Run with
##   godot --headless --path . -s tests/audio_test.gd
##
## The Music autoload should be playing the theme, its beat clock running at
## 104 BPM. ShoreWaves should play the ocean so each swell starts on its beat
## of the music, set the sea's period to one swell and keep its lowest point
## on each swell's start. A crab dropped into the sea should splash, loudest
## as it first goes in, and not again as it bobs there. A crab walking should
## patter, and one standing still shouldn't.

const SECONDS := 10.0
const MusicClock := preload("res://assets/audio/music.gd")

var water: Water
var waves: ShoreWaves
var diver: ContactCrab
var walker: ContactCrab
var splashes: Array[float] = []  # how fast each splash was falling
var worst_phase := 0.0
var worst_sound := 0.0
var walk_db := -INF
var stand_db := -INF
var started_ms := 0
var beats_at_1s := -1.0
var ok := true


func _initialize() -> void:
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	_box(world, Vector3(0, -3.5, 0), Vector3(40, 1, 40))
	_box(world, Vector3(0, 0.5, 15), Vector3(10, 1, 10))  # a dry beach
	water = Water.new()
	water.extent = 100.0
	water.amplitude = 0.05
	world.add_child(water)
	water.splashed.connect(func(body: RigidBody3D, _at: Vector3, speed: float):
		print("     %s splashed at %.2f m/s, t=%.2f: %s" % [
				"diver" if body == diver else "walker", speed, _t(), Sfx.splash(speed).resource_path.get_file()])
		if body == diver:
			splashes.append(speed))
	waves = ShoreWaves.new()
	waves.water = water
	world.add_child(waves)
	diver = _crab(world, Vector3(0, 2.0, 0))
	walker = _crab(world, Vector3(0, 1.2, 13))
	started_ms = Time.get_ticks_msec()


func _physics_process(_delta: float) -> bool:
	if not waves:
		return false
	var t := _t()
	var music := root.get_node_or_null(^"Music")
	if not music:
		_check("Music autoload is there", false)
		return true
	if beats_at_1s < 0.0 and t >= 1.0:
		beats_at_1s = music.beats()
	var crawl: CrabCrawl = walker.get_node("Crawl")
	# Stands for 2 s, then walks.
	walker.move_direction = Vector3(1, 0, 0) if t > 2.0 else Vector3.ZERO
	if t > 1.0 and t < 2.0:
		stand_db = maxf(stand_db, -80.0 if crawl.stream_paused else crawl.volume_db)
	if t > 3.0 and t < 4.0:
		walk_db = maxf(walk_db, crawl.volume_db)
	if t > 0.5:
		var beats: float = music.beats()
		var want: float = beats / Sfx.SWELL_BEATS + 0.75
		worst_phase = maxf(worst_phase, absf(wrapf(want - water.time / water.period, -0.5, 0.5)))
	if t > 1.0:
		var player: AudioStreamPlayer = waves._players[waves._current]
		var length := player.stream.get_length()
		var heard := player.get_playback_position() + AudioServer.get_time_since_last_mix() \
				- AudioServer.get_output_latency()
		var want := fposmod(float(music.beats()) * 60.0 / MusicClock.BPM, length)
		worst_sound = maxf(worst_sound, absf(wrapf(heard - want, -length * 0.5, length * 0.5)))
	if t < SECONDS:
		return false

	_check("music is playing", music.is_playing())
	var rate: float = (music.beats() - beats_at_1s) / (t - 1.0) * 60.0
	_check("beat clock runs at 104 BPM (%.1f)" % rate, absf(rate - 104.0) < 2.0)
	var period: float = Sfx.SWELL_BEATS * 60.0 / 104.0
	_check("sea's period is one swell, %d beats (%.3f s)" % [Sfx.SWELL_BEATS, water.period],
			is_equal_approx(water.period, period))
	_check("ocean loop is 4 swells long (%.3f s)" % Sfx.OCEAN.get_length(),
			absf(Sfx.OCEAN.get_length() - 4 * period) < 0.01)
	_check("sea stays in step with the music (worst %.3f of a swell off)" % worst_phase, worst_phase < 0.02)
	_check("ocean sound stays in step with the music (worst %.3f s off)" % worst_sound, worst_sound < 0.1)
	_check("the crab splashed dropping in, loudest first (%s)" % [splashes.map(func(v): return snappedf(v, 0.01))],
			splashes.size() in [1, 2] and splashes.max() == splashes[0])
	_check("it floats there", diver.global_position.y > -1.0)
	_check("a standing crab is silent (%.1f dB)" % stand_db, stand_db <= -60.0)
	_check("a walking crab patters (%.1f dB)" % walk_db, walk_db > -10.0)
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true


func _t() -> float:
	return (Time.get_ticks_msec() - started_ms) / 1000.0


func _crab(parent: Node3D, at: Vector3) -> ContactCrab:
	var c: ContactCrab = (load("res://actors/crab/crab2.tscn") as PackedScene).instantiate()
	c.position = at
	parent.add_child(c)
	return c


func _box(parent: Node3D, at: Vector3, box_size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box_size
	body.add_child(shape)
	body.position = at
	parent.add_child(body)


func _check(what: String, passed: bool) -> void:
	print("%s %s" % ["ok  " if passed else "FAIL", what])
	ok = ok and passed
