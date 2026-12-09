class_name NestingBeach
extends Node3D
## Turtle level, in three parts on the crabs' beach:
##   1. Eggs: the storm scattered a nest. Carry the eggs back (grab crab).
##   2. Lights Out: night falls and lamps on the beach would lead the babies
##      the wrong way. Bump each lamp with a crab to knock it over.
##   3. Clear the Path: driftwood is lying between the nest and the sea. Drag
##      it out of the way.
## Then the eggs hatch and the babies crawl down to the water.
##
## Stars: one for finishing, one if the tide didn't take any eggs, one for
## beating par_time.

const TITLE_SCENE := "res://levels/title.tscn"
const LEVEL_ID := "nesting_beach"
const BLOCK_SCENE := preload("res://world/block.tscn")

## Where the lamps go, behind the nest (away from the sea).
const LAMP_SPOTS := [Vector3(10.5, 0, -2.5), Vector3(10.0, 0, 3.5), Vector3(11.5, 0, 7.0)]
## Where the driftwood lands, right in the babies' way.
const WOOD_SPOTS := [Vector3(16.8, 0, 1.3), Vector3(18.0, 0, 1.8), Vector3(19.2, 0, 1.4)]
## Driftwood further than this from the nest's line to the sea is out of the way (m).
const PATH_HALF_WIDTH := 0.9

## Seconds to finish in for the time star.
@export var par_time := 300.0

var eggs: Array[TurtleEgg] = []
var buried := 0
var hatched_common := 0
var hatched_rare := 0
var in_sea := 0
var lost_to_tide := 0
var switches := 0
var time := 0.0
var running := false
## "eggs", "lights", "path", or "hatch"
var stage := "eggs"
var lamps: Array[BeachLamp] = []
var lamps_out := 0
var driftwood: Array[Node3D] = []
var path_clear := 0

@onready var world: Node3D = $World
@onready var nest: Nest = $Nest
@onready var hud: LevelHud = $Hud


func _ready() -> void:
	for egg in $Eggs.get_children():
		if egg is TurtleEgg:
			egg.terrain = world.get_node_or_null("Terrain3D")
			egg.water = world.get_node_or_null("Water")
			egg.washed_away.connect(_on_egg_washed_away)
			egg.hatched.connect(_on_egg_hatched)
			egg.reached_sea.connect(_on_reached_sea)
			eggs.append(egg)
	nest.egg_buried.connect(_on_egg_buried)
	# eggs are small, so the grab crab gets a bit more reach here
	for animal in world.get_node("Player").get_animals():
		if animal is GrabCrab:
			animal.grab_range = 1.0

	hud.started.connect(_start)
	hud.resumed.connect(_resume)
	hud.restart_requested.connect(_restart)
	hud.quit_requested.connect(_quit)
	hud.set_goal("Nesting Beach", "Carry the eggs back to the nest.")
	hud.set_progress(0, eggs.size(), "eggs")

	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var tips: Array[String] = [
		"Left / Right arrow to switch to the grab crab",
		"Shift picks up an egg, Shift again puts it down",
		"Look for the sparkles. Eggs left in the water wash back out.",
		"After that: lamps to knock over and driftwood to move",
	]
	hud.show_intro("Nesting Beach",
			"Last night's storm dug up a sea turtle nest and scattered the eggs all over the beach. Get them back in the sand before the tide gets to them.",
			tips)


func _process(delta: float) -> void:
	if running:
		time += delta
		hud.set_time(time)
	if stage == "path":
		_check_path()


func _input(event: InputEvent) -> void:
	if not running:
		return
	# not marked handled so the camera and player still get these
	if event.is_action_pressed("ui_cancel") and not hud.is_card_open():
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_pause()
	elif event.is_action_pressed("control_next") or event.is_action_pressed("control_previous"):
		switches += 1


func _start() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	running = true
	hud.toast("%d eggs are out there somewhere." % eggs.size())


func _resume() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)


func _on_egg_buried(_egg: TurtleEgg) -> void:
	buried += 1
	hud.set_progress(buried, eggs.size(), "eggs")
	var left := eggs.size() - buried
	if left == 0:
		_start_lights()
	elif left == 1:
		hud.toast("One more!", UiStyle.TEAL)
	else:
		hud.toast("%d to go" % left, UiStyle.TEAL)


func _on_egg_washed_away() -> void:
	lost_to_tide += 1
	hud.toast("The tide pulled an egg back out", UiStyle.CORAL)


## Part 2. It gets dark and the lamps come on.
func _start_lights() -> void:
	stage = "lights"
	hud.toast("All the eggs are home. Now it's getting dark...", UiStyle.TEAL)
	_make_night()
	await get_tree().create_timer(2.0).timeout
	var crabs: Array[Node3D] = world.get_node("Player").get_animals()
	for spot in LAMP_SPOTS:
		var lamp := BeachLamp.new()
		lamp.crabs = crabs
		$Eggs.add_child(lamp)
		lamp.global_position = _on_ground(spot)
		lamp.knocked_over.connect(_on_lamp_out)
		lamps.append(lamp)
	hud.set_goal("Lights Out", "Baby turtles head for the brightest light. Knock the lamps over so they go to the sea.")
	hud.set_progress(0, lamps.size(), "lamps")
	hud.toast("Walk any crab into a lamp to knock it over")


func _on_lamp_out() -> void:
	lamps_out += 1
	hud.set_progress(lamps_out, lamps.size(), "lamps")
	if lamps_out == lamps.size():
		_start_path()
	else:
		hud.toast("%d left" % (lamps.size() - lamps_out), UiStyle.TEAL)


## Part 3. Driftwood washes up between the nest and the water.
func _start_path() -> void:
	stage = "path"
	for spot in WOOD_SPOTS:
		var wood := _make_driftwood()
		$Eggs.add_child(wood)
		wood.global_position = _on_ground(spot) + Vector3.UP * 0.15
		driftwood.append(wood)
	hud.set_goal("Clear the Path", "Drag the driftwood out of the way between the nest and the sea.")
	hud.set_progress(0, driftwood.size(), "cleared")
	hud.toast("Lights are out! But there's driftwood in the way", UiStyle.TEAL)


func _check_path() -> void:
	var clear := 0
	for wood in driftwood:
		if absf(wood.global_position.z - nest.global_position.z) > PATH_HALF_WIDTH \
				or wood.global_position.x < nest.global_position.x:
			clear += 1
	if clear != path_clear:
		path_clear = clear
		hud.set_progress(path_clear, driftwood.size(), "cleared")
	if path_clear == driftwood.size():
		_hatch_all()


## Everything's ready. Stop the clock, then hatch them one after another.
func _hatch_all() -> void:
	stage = "hatch"
	running = false
	hud.set_goal("Hatching", "Watch them go!")
	hud.toast("The path is clear. Now wait...", UiStyle.TEAL)
	await get_tree().create_timer(2.5).timeout
	for egg in eggs:
		egg.hatch()
		await get_tree().create_timer(0.7).timeout


func _on_egg_hatched(kind: String) -> void:
	match kind:
		"common":
			hatched_common += 1
		"rare":
			hatched_rare += 1
			hud.toast("A hawksbill! Those are critically endangered.", UiStyle.SAND)


func _on_reached_sea() -> void:
	in_sea += 1
	if in_sea == eggs.size():
		await get_tree().create_timer(1.5).timeout
		_finish()


func _finish() -> void:
	var stars := 1
	if lost_to_tide == 0:
		stars += 1
	if time <= par_time:
		stars += 1
	var health_from := GameProgress.get_health()
	var best_before := GameProgress.get_best(LEVEL_ID)
	var new_best := GameProgress.record(LEVEL_ID, {"stars": stars, "time": time, "eggs": buried})
	var best_time: float = time if new_best else best_before.time
	var babies := hatched_common + hatched_rare

	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_results({
		"heading": "%d babies made it to the water" % babies,
		"stars": stars,
		"new_best": new_best and not best_before.is_empty(),
		"rows": [
			["Time", GameProgress.format_time(time)],
			["Eggs saved", "%d / %d" % [buried, eggs.size()]],
			["Hatched", "%d green, %d hawksbill" % [hatched_common, hatched_rare]],
			["Washed out", lost_to_tide],
			["Crab switches", switches],
			["Best time", GameProgress.format_time(best_time)],
		],
		"health_from": health_from,
		"health_to": GameProgress.get_health(),
		"discovery_title": "Did you know?",
		"discovery": "The temperature of the sand decides if a baby turtle is male or female. Warmer nests make more females, so as beaches heat up, there are fewer males. 6 of the 7 sea turtle species are threatened or endangered.",
	})


func _on_ground(at: Vector3) -> Vector3:
	var terrain := world.get_node_or_null("Terrain3D")
	if terrain and terrain.get("data"):
		var h: float = terrain.data.get_height(at)
		if not is_nan(h):
			at.y = h
	return at


## Dims the sun and turns it moonlight blue.
func _make_night() -> void:
	var sun := world.get_node_or_null("Sun") as DirectionalLight3D
	var env_node := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var t := create_tween().set_parallel()
	if sun:
		t.tween_property(sun, "light_energy", sun.light_energy * 0.2, 3.0)
		t.tween_property(sun, "light_color", Color(0.6, 0.7, 1.0), 3.0)
	if env_node and env_node.environment:
		var env := env_node.environment
		t.tween_property(env, "ambient_light_energy", env.ambient_light_energy * 0.3, 3.0)
		t.tween_property(env, "background_energy_multiplier", 0.25, 3.0)


## A block made to look like a piece of driftwood.
func _make_driftwood() -> Node3D:
	var wood := BLOCK_SCENE.instantiate()
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.55, 0.48, 0.4)
	bark.roughness = 1.0
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.05
	trunk.bottom_radius = 0.065
	trunk.height = 0.5
	trunk.radial_segments = 8
	trunk.material = bark
	var mesh := wood.get_node("Mesh") as MeshInstance3D
	mesh.mesh = trunk
	mesh.rotation.z = PI / 2
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.12, 0.12)
	(wood.get_node("CollisionShape3D") as CollisionShape3D).shape = shape
	return wood


## Only used by the screenshot tool.
func _debug_bury_all() -> void:
	for egg in eggs:
		egg.global_position = nest.global_position + Vector3.UP * 0.3
		egg.linear_velocity = Vector3.ZERO


func _debug_lamps() -> void:
	for lamp in lamps:
		lamp.knock_over(Vector3.LEFT)


func _debug_clear_path() -> void:
	for wood in driftwood:
		wood.global_position.z += 2.0
