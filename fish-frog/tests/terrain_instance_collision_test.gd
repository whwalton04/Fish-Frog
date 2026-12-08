extends SceneTree
## Headless test of collision for Terrain3D instances. Run with
##   godot --headless --path . -s tests/terrain_instance_collision_test.gd
##
## Paints rocks (one scaled up) into the main map's terrain in two regions, a shell, and a
## grass card, then casts rays down: rocks and the shell should be hit at
## their tops by the InstanceCollision body, the grass card should not, a
## mesh id listed in no_collision_ids should not, and a cleared rock should
## leave bare terrain.

const BOULDER := 1  # Boulder, 1.77 m tall
const LEDGE := 5
const SHELL := 9
const GRASS := 0
# Spots in two different regions (64 m each), so the region corner offset is checked.
const SPOT_A := Vector3(-2.0, 0.0, 20.0)
const SPOT_B := Vector3(10.0, 0.0, -7.0)
const SPOT_C := Vector3(-6.0, 0.0, 20.0)
const SPOT_D := Vector3(2.0, 0.0, 20.0)

var map: Node3D
var terrain: Terrain3D
var collision: TerrainInstanceCollision
var frame := 0
var ok := true


func _initialize() -> void:
	map = load("res://maps/main.tscn").instantiate()
	root.add_child(map)
	terrain = map.get_node("Terrain3D")
	collision = map.get_node("InstanceCollision")
	# Nothing in the way of the rays.
	for name in ["Player"]:
		map.get_node(name).free()


func _physics_process(_delta: float) -> bool:
	frame += 1
	if frame == 3:
		_check("starts with only already-painted instances", collision.body_count() == _painted_count())
		_paint(BOULDER, SPOT_A, 2.0)
		_paint(LEDGE, SPOT_B)
		_paint(SHELL, SPOT_C)
		_paint(GRASS, SPOT_D)
		collision.refresh()
	elif frame == 5:
		var a := _ray(SPOT_A)
		_check("ray hits the boulder, painted at 2x scale (%s)" % a, a.collider == collision and a.position.y > _ground(SPOT_A) + 2.6)
		var b := _ray(SPOT_B)
		_check("ray hits the ledge in another region (%s)" % b, b.collider == collision and b.position.y > _ground(SPOT_B) + 0.5)
		var c := _ray(SPOT_C + Vector3(0, 0, -0.1))
		_check("ray hits the shell (%s)" % c, c.collider == collision)
		var d := _ray(SPOT_D)
		_check("grass card has no collision (%s)" % d, d.collider == terrain)
		collision.no_collision_ids = PackedInt32Array([SHELL])
	elif frame == 7:
		var c := _ray(SPOT_C + Vector3(0, 0, -0.1))
		_check("no_collision_ids drops the shell (%s)" % c, c.collider == terrain)
		_check("boulder kept after the rebuild", _ray(SPOT_A).collider == collision)
		terrain.instancer.clear_by_mesh(BOULDER)
		collision.refresh()
	elif frame == 9:
		var a := _ray(SPOT_A)
		_check("cleared boulder leaves bare terrain (%s)" % a, a.collider == terrain)
		_check("ledge untouched by the boulder's removal", _ray(SPOT_B).collider == collision)
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
		return true
	return false


func _paint(mesh_id: int, at: Vector3, size := 1.0) -> void:
	var placed := Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * size), Vector3(at.x, _ground(at), at.z))
	terrain.instancer.add_transforms(mesh_id, [placed])


func _ground(at: Vector3) -> float:
	return terrain.data.get_height(at)


func _ray(at: Vector3) -> Dictionary:
	var from := Vector3(at.x, _ground(at) + 20.0, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0)
	var hit := map.get_world_3d().direct_space_state.intersect_ray(query)
	return hit if not hit.is_empty() else {collider = null, position = Vector3.INF}


func _painted_count() -> int:
	var count := 0
	for region: Terrain3DRegion in terrain.data.get_regions_active():
		var instances := region.get_instances()
		for mesh_id: int in instances:
			if mesh_id == GRASS:
				continue
			for cell in instances[mesh_id]:
				count += instances[mesh_id][cell][0].size()
	return count


func _check(what: String, passed: bool) -> void:
	print(("  ok  " if passed else "  FAIL ") + what)
	ok = ok and passed
