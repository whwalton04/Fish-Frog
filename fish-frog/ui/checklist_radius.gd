@tool
class_name ChecklistRadius
extends Node3D
## Ticks a Checklist item off the first time the animals the player is
## steering get further than radius from here, across the ground: out of a
## starting cove, say. With when set to ENTERS, the first time they come
## nearer instead.
##
## It only counts while the item is on the list and not yet ticked, so a
## goal handed out later (by a Talker, say) is met by doing it after it was
## given. In the editor a ring shows the radius.

enum When { LEAVES, ENTERS }

## The item's text, which is also its id unless id is set.
@export var text := ""
## Which item; the text when empty.
@export var id: StringName = &""
@export var radius := 3.5:
	set(value):
		radius = value
		_update_ring()
@export var when := When.LEAVES
## Seconds after the tick before the item comes off the list; less than 0
## keeps it on.
@export var remove_after := -1.0

var _ring: MeshInstance3D


func _ready() -> void:
	if Engine.is_editor_hint():
		_update_ring()
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(_delta: float) -> void:
	var checklist := get_node_or_null(^"/root/Checklist")
	var item_id := id if id != &"" else StringName(text)
	if not checklist or not checklist.has_item(item_id) or checklist.is_checked(item_id):
		return
	var player := Player.find(get_tree())
	if not player:
		return
	for animal in player.get_steered():
		var d := animal.global_position - global_position
		var outside := Vector2(d.x, d.z).length() > radius
		if outside == (when == When.LEAVES):
			checklist.check_item(item_id, remove_after)
			set_physics_process(false)
			return


func _update_ring() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if not _ring:
		_ring = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.85, 0.2)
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
