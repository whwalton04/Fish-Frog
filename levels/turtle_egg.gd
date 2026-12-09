class_name TurtleEgg
extends Grabbable
## A sea turtle egg. The grab crab can carry it like any other prop. If it
## sits in the sea too long the tide takes it back to where it started.
## Once the Nest buries it, it's not a prop anymore.

signal washed_away
signal hatched(kind: String)
signal reached_sea

## What's inside: "common" (green sea turtle), "rare" (hawksbill), or "none"
## (doesn't hatch).
@export_enum("common", "rare", "none") var hatchling := "common"
## Seconds in the sea before the tide takes it.
@export_range(0.1, 10.0, 0.1) var tide_time := 1.5
## Little sparkle over the egg so you can spot it from across the beach.
@export var show_sparkle := true
## Set by the level.
@export var water: Node3D
@export var terrain: Node3D

## How fast the baby turtle crawls to the water (m/s).
const CRAWL_SPEED := 0.6
## Which way the sea is from the beach.
const SEA_DIR := Vector3(1, 0, 0)

var buried := false

var _in_sea := 0.0
var _sparkle: MeshInstance3D
var _baby: Node3D
var _flippers: Array[Node3D] = []
var _crawl_time := 0.0


func _ready() -> void:
	super()
	if show_sparkle:
		_sparkle = _make_sparkle()
		add_child(_sparkle)


func _physics_process(delta: float) -> void:
	if buried or is_instance_valid(carrier) or not _is_in_sea():
		_in_sea = 0.0
		return
	_in_sea += delta
	if _in_sea >= tide_time:
		_in_sea = 0.0
		reset()
		washed_away.emit()


func _process(delta: float) -> void:
	if _sparkle:
		_sparkle.global_position = global_position + Vector3.UP * 0.3
		_sparkle.visible = not is_instance_valid(carrier)
		# slow pulse
		var s := 1.0 + 0.25 * sin(Time.get_ticks_msec() * 0.004)
		_sparkle.scale = Vector3.ONE * s
	if _baby:
		_crawl(delta)


## Settles it into the sand at `at`.
func bury(at: Vector3) -> void:
	buried = true
	remove_from_group(GROUP)
	freeze = true
	collision_layer = 0
	collision_mask = 0
	if _sparkle:
		_sparkle.queue_free()
		_sparkle = null
	var tween := create_tween()
	tween.tween_property(self, "global_position", at + Vector3.UP * get_half_height(), 0.4)
	tween.tween_property(self, "global_position", at, 0.8).set_trans(Tween.TRANS_SINE)


## Wiggles, cracks open, and the baby turtle (if there is one) crawls down to
## the water. reached_sea fires when it gets there, or right away if nothing
## hatched.
func hatch() -> void:
	# push it back up out of the sand first
	var up := create_tween()
	up.tween_property(self, "global_position", global_position + Vector3.UP * get_half_height(), 0.3)
	await up.finished
	var shake := create_tween()
	for i in 6:
		shake.tween_property(self, "rotation:z", 0.25 if i % 2 == 0 else -0.25, 0.08)
	shake.tween_property(self, "rotation:z", 0.0, 0.08)
	await shake.finished
	$Mesh.visible = false
	for side in [-1.0, 1.0]:
		var half := MeshInstance3D.new()
		half.mesh = $Mesh.mesh
		half.scale = Vector3(0.8, 0.4, 0.8)
		add_child(half)
		var t := create_tween()
		t.tween_property(half, "position", Vector3(side * 0.08, -0.03, 0.0), 0.3)
		t.tween_interval(1.5)
		t.tween_property(half, "scale", Vector3.ZERO, 0.5)
	hatched.emit(hatchling)
	if hatchling == "none":
		reached_sea.emit()
		return
	_baby = _make_turtle(hatchling == "rare")
	add_child(_baby)
	_baby.top_level = true
	_baby.global_position = global_position
	_baby.look_at(global_position + SEA_DIR, Vector3.UP)
	_baby.scale = Vector3.ONE * 0.1
	create_tween().tween_property(_baby, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK)


func _crawl(delta: float) -> void:
	_crawl_time += delta
	var pos := _baby.global_position + SEA_DIR * CRAWL_SPEED * delta
	# a little side to side so it doesn't look like it's on rails
	pos.z += sin(_crawl_time * 3.0) * 0.004
	var ground := _ground_at(pos)
	pos.y = ground
	_baby.global_position = pos
	# flippers go back and forth
	for i in _flippers.size():
		var f := _flippers[i]
		f.rotation.y = sin(_crawl_time * 10.0 + (PI if i % 2 == 0 else 0.0)) * 0.5
	if water and ground < water.global_position.y - 0.05:
		var baby := _baby
		_baby = null
		var sink := create_tween()
		sink.tween_property(baby, "global_position", baby.global_position + Vector3(0.3, -0.25, 0), 1.0)
		sink.tween_callback(baby.queue_free)
		reached_sea.emit()


func _ground_at(pos: Vector3) -> float:
	if terrain and terrain.get("data"):
		var h: float = terrain.data.get_height(pos)
		if not is_nan(h):
			return h
	return pos.y


func _is_in_sea() -> bool:
	if not water:
		return false
	var sea_level := water.global_position.y
	if terrain and terrain.get("data"):
		var ground: float = terrain.data.get_height(global_position)
		return not is_nan(ground) and ground < sea_level and global_position.y < sea_level + 0.3
	return global_position.y < sea_level


func _make_sparkle() -> MeshInstance3D:
	# a little 4 point star with a warm glow around it
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var dx := absf(x - size * 0.5 + 0.5) / (size * 0.5)
			var dy := absf(y - size * 0.5 + 0.5) / (size * 0.5)
			var glow := clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var arms := maxf(clampf(1.0 - dx * 1.1 - dy * 9.0, 0.0, 1.0), clampf(1.0 - dy * 1.1 - dx * 9.0, 0.0, 1.0))
			var a := clampf(arms + glow * glow * 0.7, 0.0, 1.0)
			var c := Color(1.0, 0.8, 0.3).lerp(Color.WHITE, clampf(arms * 1.2, 0.0, 1.0))
			img.set_pixel(x, y, Color(c, a))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# stays the same size on screen however far away it is
	mat.fixed_size = true
	mat.no_depth_test = true
	mat.albedo_texture = ImageTexture.create_from_image(img)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	return mi


## Baby turtle out of basic shapes. Faces -Z, so look_at points it.
func _make_turtle(hawksbill: bool) -> Node3D:
	var turtle := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.22, 0.2, 0.17)
	skin.roughness = 0.8
	var shell_mat := StandardMaterial3D.new()
	# hatchlings are pretty dark; hawksbills a bit more brown/amber
	shell_mat.albedo_color = Color(0.45, 0.3, 0.15) if hawksbill else Color(0.2, 0.24, 0.16)
	shell_mat.roughness = 0.5

	var shell := SphereMesh.new()
	shell.radius = 0.06
	shell.height = 0.05
	shell.material = shell_mat
	_part(turtle, shell, Vector3(0, 0.025, 0), Vector3(1.0, 1.0, 1.25))

	var head := SphereMesh.new()
	head.radius = 0.022
	head.height = 0.04
	head.material = skin
	_part(turtle, head, Vector3(0, 0.03, -0.085), Vector3.ONE)

	var flipper := BoxMesh.new()
	flipper.size = Vector3(0.07, 0.006, 0.025)
	flipper.material = skin
	var small := BoxMesh.new()
	small.size = Vector3(0.035, 0.006, 0.02)
	small.material = skin
	for side in [-1.0, 1.0]:
		# front flippers are the big ones, and they're what move
		var front := Node3D.new()
		front.position = Vector3(side * 0.045, 0.015, -0.035)
		turtle.add_child(front)
		_part(front, flipper, Vector3(side * 0.03, 0, 0), Vector3.ONE)
		_flippers.append(front)
		_part(turtle, small, Vector3(side * 0.045, 0.012, 0.055), Vector3.ONE)
	return turtle


func _part(parent: Node3D, mesh: Mesh, at: Vector3, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.scale = size
	parent.add_child(mi)
	return mi
