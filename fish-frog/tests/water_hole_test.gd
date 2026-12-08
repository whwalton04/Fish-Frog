extends SceneTree
## Headless test of holes in the water. Run with
##   godot --headless --path . -s tests/water_hole_test.gd
##
## Two crates drop onto calm water, one beside a WaterHole and one over it.
## The first should float; the second should sink, as there's no water there.
## A turned, stretched box hole and a circle should each contain the points
## they cover and not the ones they don't, and the water should hand the
## holes to its shader.

var water: Water
var floater: RigidBody3D
var sinker: RigidBody3D
var hole: WaterHole
var box: WaterHole
var frame := 0
var ok := true


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	water = Water.new()
	water.extent = 100.0
	water.amplitude = 0.0
	world.add_child(water)
	hole = WaterHole.new()
	hole.size = Vector2(4, 4)
	hole.position = Vector3(5, 0, 0)
	world.add_child(hole)
	floater = _crate(world, Vector3(-5, 1, 0))
	sinker = _crate(world, Vector3(5, 1, 0))
	box = WaterHole.new()
	box.shape = WaterHole.Shape.BOX
	box.size = Vector2(2, 10)
	box.rotation_degrees.y = 90.0
	box.scale = Vector3(1, 1, 2)
	box.position = Vector3(0, 0, 20)
	world.add_child(box)


func _check_shapes() -> void:
	# Turned a quarter, the box's Z (10 m × 2 scale) runs along world X.
	_check("box holds a point along its turned length", box.contains(Vector3(9, 0, 20)))
	_check("box doesn't hold a point past its end", not box.contains(Vector3(11, 0, 20)))
	_check("box doesn't hold a point off its width", not box.contains(Vector3(0, 0, 21.5)))
	_check("circle holds its centre at any height", hole.contains(Vector3(5, -50, 0)))
	_check("circle doesn't hold a point past its rim", not hole.contains(Vector3(7.1, 0, 0)))
	_check("water knows the hole", water.in_hole(Vector3(5, 0, 1)))
	_check("water knows open sea", not water.in_hole(Vector3(-5, 0, 0)))


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 2:
		_check_shapes()
		var material := water.get_child(0).material_override as ShaderMaterial
		_check("shader gets both holes", material.get_shader_parameter("hole_count") == 2)
		var places: PackedVector4Array = material.get_shader_parameter("hole_place")
		_check("shader gets the circle's centre", places[0].is_equal_approx(Vector4(5, 0, 1, 0)))
	if frame < 180:
		return false
	_check("crate beside the hole floats (y=%.2f)" % floater.global_position.y, floater.global_position.y > -0.6)
	_check("crate over the hole sinks (y=%.2f)" % sinker.global_position.y, sinker.global_position.y < -5.0)
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true


func _crate(parent: Node3D, at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = 1.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 1)
	shape.shape = box
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _check(what: String, passed: bool) -> void:
	print(("  ok  " if passed else "  FAIL ") + what)
	ok = ok and passed
