@tool
class_name Leash
extends Node3D
## Keeps an animal within radius of this node, across the ground, while the
## Player walks it: steered outward at the edge, it stops there (or slides
## along it) and the rest of the group goes on without it. Walking back in
## is never held up. Gone once the release_item on the Checklist is ticked,
## so a task can keep a crab near home until it's done.
##
## In the editor a ring shows the radius.

const META := &"leash"
const EASE := 0.8

## Who it holds. It puts itself on them as the "leash" meta, for the Player.
@export var animal: Node3D
@export var radius := 8.0:
	set(value):
		radius = value
		_update_ring()
## Checklist item (its id) whose tick lets go for good; empty keeps it.
@export var release_item: StringName = &""

var _ring: MeshInstance3D


func _ready() -> void:
	if Engine.is_editor_hint():
		_update_ring()
		return
	if animal:
		animal.set_meta(META, self)
	var checklist := get_node_or_null(^"/root/Checklist")
	if checklist and release_item != &"":
		checklist.item_checked.connect(func(id: StringName) -> void:
			if id == release_item:
				release())


## Lets go: the animal walks anywhere again.
func release() -> void:
	if is_instance_valid(animal) and animal.has_meta(META) and animal.get_meta(META) == self:
		animal.remove_meta(META)
	queue_free()


## move for an animal at `at`: as it is well inside; its outward part eased
## off over the last EASE metres to none at the edge or beyond, so it stops
## there rather than running on past.
func limit(at: Vector3, move: Vector3) -> Vector3:
	var out := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
	var distance := out.length()
	if distance < radius - EASE:
		return move
	out = out.normalized()
	var outward := move.dot(out)
	if outward <= 0.0:
		return move
	var allowed := clampf((radius - distance) / EASE, 0.0, 1.0)
	return move - out * outward * (1.0 - allowed)


func _update_ring() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if not _ring:
		_ring = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.4, 0.9, 1.0)
		mat.no_depth_test = true
		_ring.material_override = mat
		add_child(_ring, false, Node.INTERNAL_MODE_BACK)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 65:
		var angle := TAU * i / 64.0
		mesh.surface_add_vertex(Vector3(cos(angle), 0.0, sin(angle)) * radius)
	mesh.surface_end()
	_ring.mesh = mesh
