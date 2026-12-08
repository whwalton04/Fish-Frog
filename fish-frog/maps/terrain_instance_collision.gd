@tool
class_name TerrainInstanceCollision
extends Node3D
## Collision for the meshes painted with Terrain3D's Instancer tool, which
## Terrain3D 1.0 draws but does not collide with. Each painted instance gets a
## static body shaped like its mesh's triangles, placed, turned and scaled as
## painted, so rocks and ledges are solid ground. Ray and contact hits report
## this node as the collider.
##
## Paint with the Instancer as usual. In the editor the collision follows the
## painting (checked every POLL_SECONDS, only changed regions are redone), so
## ray picks such as the barnacle brush land on painted rocks. In game it is
## built once the terrain has loaded; call refresh() after adding instances
## from code.
##
## Every mesh asset made from a scene collides. Generated texture cards
## (grass), disabled assets and the ids in no_collision_ids do not.
##
## The bodies live on the physics server, one per instance, rather than as
## shapes of one body: Jolt rebuilds a body's whole compound shape whenever a
## shape is added, which takes seconds for a painted beach. Being server-only,
## they don't show with Debug > Visible Collision Shapes.

const POLL_SECONDS := 0.5

## The Terrain3D whose instances get collision. The bodies sit where it draws
## them; this node's own transform doesn't move them.
@export var terrain: Terrain3D:
	set(value):
		terrain = value
		if is_inside_tree():
			_watch_assets()
			_rebuild_all()

## Mesh asset ids (the numbers in Terrain3D's asset dock) to leave without
## collision, such as plants things should pass through.
@export var no_collision_ids: PackedInt32Array:
	set(value):
		no_collision_ids = value
		if is_inside_tree():
			_rebuild_all()

## The physics layers the instances are on (1 is "world").
@export_flags_3d_physics var collision_layer := 1:
	set(value):
		collision_layer = value
		if is_inside_tree():
			_rebuild_all()

## Friction and bounce of the instances; none is the engine default.
@export var physics_material_override: PhysicsMaterial:
	set(value):
		physics_material_override = value
		if is_inside_tree():
			_rebuild_all()

# Mesh asset id → its Shape3D, or null for one without collision.
var _shapes := {}
# Region location (Vector2i) → {hash = hash of its instance data, bodies = Array[RID]}.
var _regions := {}
var _watched_assets: Terrain3DAssets
var _poll := 0.0


func _enter_tree() -> void:
	# Bodies are dropped on leaving the tree; rebuild them on return.
	if is_node_ready():
		_rebuild_all.call_deferred()


func _ready() -> void:
	_watch_assets()
	if terrain and not terrain.assets_changed.is_connected(_on_assets_changed):
		terrain.assets_changed.connect(_on_assets_changed)
	set_process(Engine.is_editor_hint())
	# Terrain3D loads its regions as it enters the tree; build after that.
	_rebuild_all.call_deferred()


func _exit_tree() -> void:
	_clear_all()


func _process(delta: float) -> void:
	_poll += delta
	if _poll >= POLL_SECONDS:
		_poll = 0.0
		refresh()


## Brings the collision in line with the painted instances, redoing only the
## regions whose instances changed.
func refresh() -> void:
	if not is_inside_tree() or not _terrain_ready():
		return
	var span := terrain.get_region_size() * terrain.vertex_spacing
	var space := get_world_3d().space
	var seen := {}
	for region: Terrain3DRegion in terrain.data.get_regions_active():
		var location := region.get_location()
		seen[location] = true
		var instances := region.get_instances()
		var stamp := instances.hash()
		if _regions.has(location) and _regions[location].hash == stamp:
			continue
		_clear_region(location)
		# Instance transforms are kept relative to their region's corner.
		var corner := Vector3(location.x, 0.0, location.y) * span
		_regions[location] = {hash = stamp, bodies = _build_region(instances, corner, space)}
	for location: Vector2i in _regions.keys():
		if not seen.has(location):
			_clear_region(location)
			_regions.erase(location)


## How many instances have collision now.
func body_count() -> int:
	var count := 0
	for location: Vector2i in _regions:
		count += _regions[location].bodies.size()
	return count


func _build_region(instances: Dictionary, corner: Vector3, space: RID) -> Array[RID]:
	var bodies: Array[RID] = []
	for mesh_id: int in instances:
		var shape := _shape_for(mesh_id)
		if shape == null:
			continue
		for cell: Vector2i in instances[mesh_id]:
			for placed: Transform3D in instances[mesh_id][cell][0]:
				bodies.append(_make_body(shape, placed.translated(corner), space))
	return bodies


func _make_body(shape: Shape3D, placed: Transform3D, space: RID) -> RID:
	var ps := PhysicsServer3D
	var body := ps.body_create()
	ps.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	# Bodies can't be scaled, so the painted scale goes on the shape.
	var scale := placed.basis.get_scale()
	ps.body_add_shape(body, shape.get_rid(), Transform3D(Basis.from_scale(scale)))
	ps.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM,
			Transform3D(placed.basis.orthonormalized(), placed.origin))
	ps.body_set_collision_layer(body, collision_layer)
	ps.body_set_collision_mask(body, 0)
	ps.body_attach_object_instance_id(body, get_instance_id())
	if physics_material_override:
		var material := physics_material_override
		ps.body_set_param(body, PhysicsServer3D.BODY_PARAM_FRICTION,
				-material.friction if material.rough else material.friction)
		ps.body_set_param(body, PhysicsServer3D.BODY_PARAM_BOUNCE,
				-material.bounce if material.absorbent else material.bounce)
	ps.body_set_space(body, space)
	return body


func _shape_for(mesh_id: int) -> Shape3D:
	if _shapes.has(mesh_id):
		return _shapes[mesh_id]
	var shape: ConcavePolygonShape3D = null
	var assets := terrain.assets
	if not no_collision_ids.has(mesh_id) and mesh_id >= 0 and mesh_id < assets.get_mesh_count():
		var asset := assets.get_mesh_asset(mesh_id)
		if asset.is_enabled() and asset.get_scene_file() and asset.get_generated_type() == 0:
			var mesh: Mesh = asset.get_mesh(0)
			if mesh:
				shape = mesh.create_trimesh_shape()
				# Kelp leaves and shell edges are open, one-sided sheets.
				shape.backface_collision = true
	_shapes[mesh_id] = shape
	return shape


func _clear_region(location: Vector2i) -> void:
	if not _regions.has(location):
		return
	for body: RID in _regions[location].bodies:
		PhysicsServer3D.free_rid(body)
	_regions[location].bodies.clear()


func _clear_all() -> void:
	for location: Vector2i in _regions:
		_clear_region(location)
	_regions.clear()


func _rebuild_all() -> void:
	_clear_all()
	_shapes.clear()
	refresh()


func _terrain_ready() -> bool:
	return is_instance_valid(terrain) and terrain.data != null and terrain.assets != null


func _watch_assets() -> void:
	if _watched_assets and _watched_assets.meshes_changed.is_connected(_rebuild_all):
		_watched_assets.meshes_changed.disconnect(_rebuild_all)
	_watched_assets = terrain.assets if is_instance_valid(terrain) else null
	if _watched_assets:
		_watched_assets.meshes_changed.connect(_rebuild_all)


func _on_assets_changed() -> void:
	_watch_assets()
	_rebuild_all()
