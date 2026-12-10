extends SceneTree
## Headless dam test: on the main map, finds the four "Dam" mesh assets, then
## through DamInstances places a chunk on the ground, picks it with a ray,
## resizes and turns it, checks it gets collision, takes it away, and puts it
## back from a snapshot as undo would. Leaves the terrain as it found it
## (nothing is saved). Run with
##   godot --headless --path . -s tests/dam_test.gd

var world: Node3D
var terrain: Terrain3D
var collision: TerrainInstanceCollision
var frame := 0
var ok := true
var spot := Vector3.ZERO
var start := {}
var location := Vector2i.ZERO


func _initialize() -> void:
	world = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	terrain = world.get_node("Terrain3D")
	collision = world.get_node("InstanceCollision")


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 5:
		_place()
	if frame == 10:
		_edit()
	if frame == 12:
		_finish()
		return true
	return false


func _place() -> void:
	var ids := DamInstances.ids(terrain)
	_check("four dam assets (%s)" % ids, ids.size() == 4)
	for id in ids:
		var asset := terrain.assets.get_mesh_asset(id)
		var mesh := asset.get_mesh(0)
		_check("%s has a mesh with colours" % asset.get_name(), mesh != null
				and mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR)
		if mesh:
			var size := mesh.get_aabb().size
			_check("%s is chunk sized (%s)" % [asset.get_name(), size],
					size.x > 0.8 and size.x < 3.5 and size.y > 0.5 and size.y < 2.0)
	# Any ground on the map: the first active region's middle.
	var region: Terrain3DRegion = terrain.data.get_regions_active()[0]
	location = region.get_location()
	var span := terrain.get_region_size() * terrain.vertex_spacing
	spot = Vector3(location.x + 0.5, 0.0, location.y + 0.5) * span
	spot.y = terrain.data.get_height(spot)
	start = DamInstances.snapshot(terrain, location)
	var before := DamInstances.list(terrain).size()
	var bodies := collision.body_count()
	DamInstances.place(terrain, ids[0], Transform3D(Basis.IDENTITY, spot))
	_check("one more chunk", DamInstances.list(terrain).size() == before + 1)
	collision.refresh()
	_check("the chunk collides", collision.body_count() == bodies + 1)


func _edit() -> void:
	var down := DamInstances.pick(terrain, spot + Vector3(0.0, 10.0, 0.0), Vector3.DOWN)
	_check("picked from above", not down.is_empty() and down.transform.origin.is_equal_approx(spot))
	_check("missed beside it", DamInstances.pick(terrain, spot + Vector3(30.0, 10.0, 0.0), Vector3.DOWN).is_empty()
			or not (DamInstances.pick(terrain, spot + Vector3(30.0, 10.0, 0.0), Vector3.DOWN).transform.origin as Vector3).is_equal_approx(spot))
	if down.is_empty():
		return
	var top := DamInstances.local_box(terrain, down.mesh_id).end.y

	var placed: Transform3D = down.transform
	DamInstances.set_transform(terrain, down, Transform3D(placed.basis.scaled_local(Vector3.ONE * 2.0), placed.origin))
	var grown := DamInstances.pick(terrain, spot + Vector3(0.0, 10.0, 0.0), Vector3.DOWN)
	_check("grown to twice the size", is_equal_approx(grown.transform.basis.get_scale().x, 2.0))
	_check("still sits in the same place", grown.transform.origin.is_equal_approx(spot))
	_check("hit lower from above when grown", is_equal_approx(grown.distance, 10.0 - top * 2.0))

	DamInstances.set_transform(terrain, grown, Transform3D(grown.transform.basis.rotated(Vector3.UP, PI / 2.0), spot))
	var turned := DamInstances.pick(terrain, spot + Vector3(0.0, 10.0, 0.0), Vector3.DOWN)
	_check("turned a quarter", turned.transform.basis.x.is_equal_approx(Vector3(0.0, 0.0, -2.0)))

	var after := DamInstances.snapshot(terrain, location)
	var count := DamInstances.list(terrain).size()
	DamInstances.remove(terrain, turned)
	_check("removed", DamInstances.list(terrain).size() == count - 1)
	DamInstances.restore(terrain, location, after)
	_check("undo puts it back", DamInstances.list(terrain).size() == count
			and not DamInstances.pick(terrain, spot + Vector3(0.0, 10.0, 0.0), Vector3.DOWN).is_empty())


func _finish() -> void:
	DamInstances.restore(terrain, location, start)
	terrain.data.set_region_modified(location, false)
	print("dam test ", "PASSED" if ok else "FAILED")
	if not ok:
		quit(1)


func _check(what: String, passed: bool) -> void:
	print(("ok   " if passed else "FAIL ") + what)
	ok = ok and passed
