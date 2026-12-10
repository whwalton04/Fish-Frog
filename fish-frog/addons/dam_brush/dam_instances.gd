@tool
class_name DamInstances
extends RefCounted
## Finds, places, resizes, turns and removes single junk-dam chunks
## (art/dam/*.glb) painted as Terrain3D instances, one instance at a time.
## The Dam brush (addons/dam_brush/plugin.gd) works through these, and the
## Instancer tool can paint the same chunks too: both are stored in the
## terrain's region data, so TerrainInstanceCollision makes them solid.
##
## A chunk is found by its mesh asset's name starting with "Dam".
## Picks are Dictionaries: {mesh_id, location (region, Vector2i), cell
## (Vector2i), index (in the cell), transform (global Transform3D)}.

const NAME_PREFIX := "Dam"


## The mesh asset ids of the dam chunks, in asset order.
static func ids(terrain: Terrain3D) -> PackedInt32Array:
	var found := PackedInt32Array()
	if not is_instance_valid(terrain) or not terrain.assets:
		return found
	for id in terrain.assets.get_mesh_count():
		var asset := terrain.assets.get_mesh_asset(id)
		if asset and asset.get_name().begins_with(NAME_PREFIX):
			found.append(id)
	return found


## Adds one chunk at the global transform.
static func place(terrain: Terrain3D, mesh_id: int, placed: Transform3D) -> void:
	terrain.instancer.add_transforms(mesh_id, [placed], PackedColorArray([Color.WHITE]), true)
	terrain.data.set_region_modified(terrain.data.get_region_location(placed.origin), true)


## Every dam chunk on the terrain.
static func list(terrain: Terrain3D) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var dam_ids := ids(terrain)
	for region: Terrain3DRegion in terrain.data.get_regions_active():
		var location := region.get_location()
		var corner := _corner(terrain, location)
		var instances := region.get_instances()
		for mesh_id: int in instances:
			if not dam_ids.has(mesh_id):
				continue
			for cell: Vector2i in instances[mesh_id]:
				var transforms: Array = instances[mesh_id][cell][0]
				for index in transforms.size():
					found.append({mesh_id = mesh_id, location = location, cell = cell,
							index = index, transform = (transforms[index] as Transform3D).translated(corner)})
	return found


## The chunk the ray (global, dir normalized) hits first, by its mesh's box,
## or an empty Dictionary. Its distance along the ray is in "distance".
static func pick(terrain: Terrain3D, from: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var best_distance := INF
	for chunk in list(terrain):
		var box := local_box(terrain, chunk.mesh_id)
		var to_local: Transform3D = (chunk.transform as Transform3D).affine_inverse()
		var local_from := to_local * from
		var local_dir := to_local.basis * dir
		var distance := _ray_box(local_from, local_dir, box)
		if distance >= 0.0 and distance < best_distance:
			best_distance = distance
			best = chunk
	if not best.is_empty():
		best.distance = best_distance
	return best


## The chunk's mesh bounds, in its own space.
static func local_box(terrain: Terrain3D, mesh_id: int) -> AABB:
	var mesh := terrain.assets.get_mesh_asset(mesh_id).get_mesh(0)
	return mesh.get_aabb() if mesh else AABB(Vector3(-0.5, 0.0, -0.5), Vector3.ONE)


## Moves the picked chunk to a new global transform, staying in its cell.
static func set_transform(terrain: Terrain3D, chunk: Dictionary, placed: Transform3D) -> void:
	var region := terrain.data.get_region(chunk.location)
	var instances := region.get_instances().duplicate(true)
	var entry: Array = instances[chunk.mesh_id][chunk.cell]
	entry[0][chunk.index] = placed.translated(-_corner(terrain, chunk.location))
	entry[2] = true
	_store(terrain, region, instances)
	chunk.transform = placed


## Takes the picked chunk away.
static func remove(terrain: Terrain3D, chunk: Dictionary) -> void:
	var region := terrain.data.get_region(chunk.location)
	var instances := region.get_instances().duplicate(true)
	var cells: Dictionary = instances[chunk.mesh_id]
	var entry: Array = cells[chunk.cell]
	(entry[0] as Array).remove_at(chunk.index)
	var colors: PackedColorArray = entry[1]
	if chunk.index < colors.size():
		colors.remove_at(chunk.index)
		entry[1] = colors
	entry[2] = true
	if (entry[0] as Array).is_empty():
		cells.erase(chunk.cell)
	if cells.is_empty():
		instances.erase(chunk.mesh_id)
	_store(terrain, region, instances)


## A copy of a region's instances, for undo.
static func snapshot(terrain: Terrain3D, location: Vector2i) -> Dictionary:
	var region := terrain.data.get_region(location)
	return region.get_instances().duplicate(true) if region else {}


## Puts back a region's instances from snapshot().
static func restore(terrain: Terrain3D, location: Vector2i, instances: Dictionary) -> void:
	var region := terrain.data.get_region(location)
	if not region:
		return
	var copy := instances.duplicate(true)
	# Every cell is redrawn, since any of them may differ from what's shown.
	for mesh_id: int in copy:
		for cell: Vector2i in copy[mesh_id]:
			copy[mesh_id][cell][2] = true
	_store(terrain, region, copy)


static func _store(terrain: Terrain3D, region: Terrain3DRegion, instances: Dictionary) -> void:
	region.set_instances(instances)
	region.set_modified(true)
	region.set_edited(true)
	terrain.instancer.update_mmis(true)


static func _corner(terrain: Terrain3D, location: Vector2i) -> Vector3:
	return Vector3(location.x, 0.0, location.y) * terrain.get_region_size() * terrain.vertex_spacing


## Distance along the ray to where it enters the box, or -1 if it misses.
static func _ray_box(from: Vector3, dir: Vector3, box: AABB) -> float:
	var near := -INF
	var far := INF
	for axis in 3:
		var lo := box.position[axis]
		var hi := box.end[axis]
		if absf(dir[axis]) < 1e-9:
			if from[axis] < lo or from[axis] > hi:
				return -1.0
			continue
		var t1 := (lo - from[axis]) / dir[axis]
		var t2 := (hi - from[axis]) / dir[axis]
		near = maxf(near, minf(t1, t2))
		far = minf(far, maxf(t1, t2))
	if near > far or far < 0.0:
		return -1.0
	# Inside the box counts as a hit right where the ray starts. The local ray
	# isn't unit length when the chunk is scaled, but t is the same along it.
	return maxf(near, 0.0)
