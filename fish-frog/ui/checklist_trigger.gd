@tool
class_name ChecklistTrigger
extends Area3D
## Changes the Checklist when one of the animals walks, swims or flies into
## it: drop one in a map with a CollisionShape3D child for the area.
##
## ADD puts text on the list ("Head to the lighthouse"), CHECK ticks it off
## (adding it first if it isn't there, so finding somewhere new can show up
## already done), and REMOVE takes it off. Triggers can share an id: one at
## the dock might ADD "Cross the bridge" and another past the bridge CHECK it.
## A CHECK trigger also works for an item put on the list at the start (see
## the Checklist's starting_items) or by a Talker. With only_when_listed it
## waits for the item to be on the list, and with highlight it shows where it
## is, as a glowing column the size of its shape, until it has gone off: a
## drop-off spot for a task, say, with body_group set to what's dropped
## there (and collision_mask to its layer: 4 for props).

enum Action { ADD, CHECK, REMOVE }

@export var action := Action.CHECK
## The item's text, which is also its id unless id is set.
@export var text := ""
## Which item; the text when empty.
@export var id: StringName = &""
## For CHECK: seconds after the tick before the item comes off the list; less
## than 0 keeps it on.
@export var remove_after := -1.0
## Only the first time an animal enters.
@export var one_shot := true
## Bodies in this group set it off. The Player puts its animals in "animals".
@export var body_group: StringName = &"animals"
## Only while its item is on the list (and for CHECK, not yet ticked).
@export var only_when_listed := false
## Shows the area, glowing, while it can go off.
@export var highlight := false
@export var highlight_color := Color(1.0, 0.85, 0.3, 0.35)

var _done := false
var _glow: MeshInstance3D


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	# Not in _init: a scene sets collision_mask before or after attaching the
	# script, depending on how the editor saved it, and _init runs as the
	# script is attached, so it could undo the scene's own mask. Area3D's
	# default mask (1, the ground) means it was left unset: watch the
	# animals' layer, 2.
	if collision_mask == 1:
		collision_mask = 2
	collision_layer = 0
	monitorable = false
	body_entered.connect(_on_body_entered)
	if highlight:
		_glow = _make_glow()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var armed := _armed()
	if _glow:
		_glow.visible = armed
		var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.004)
		(_glow.material_override as StandardMaterial3D).albedo_color.a = highlight_color.a * pulse
	# Whatever was already inside when the item came on the list.
	if armed and only_when_listed:
		for body in get_overlapping_bodies():
			_on_body_entered(body)


## Whether it can go off now.
func _armed() -> bool:
	if one_shot and _done:
		return false
	if not only_when_listed:
		return true
	var checklist := get_node_or_null(^"/root/Checklist")
	var item_id := id if id != &"" else StringName(text)
	if not checklist or not checklist.has_item(item_id):
		return false
	return action != Action.CHECK or not checklist.is_checked(item_id)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if text == "" and id == &"":
		warnings.append("Set text (or id) to say which checklist item this changes.")
	if action == Action.ADD and text == "":
		warnings.append("ADD needs text to show.")
	return warnings


## Does the action now, as if an animal had entered.
func trigger() -> void:
	if not _armed():
		return
	_done = true
	var checklist := get_node_or_null(^"/root/Checklist")
	if not checklist:
		return
	var item_id := id if id != &"" else StringName(text)
	match action:
		Action.ADD:
			checklist.add_item(text, item_id)
		Action.CHECK:
			if not checklist.has_item(item_id) and text != "":
				checklist.add_item(text, item_id)
			checklist.check_item(item_id, remove_after)
		Action.REMOVE:
			checklist.remove_item(item_id)


func _on_body_entered(body: Node3D) -> void:
	if body_group == &"" or body.is_in_group(body_group):
		trigger()


# A glowing column over each of its shapes: a cylinder round a sphere or
# cylinder's footprint, a box for a box.
func _make_glow() -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = highlight_color
	var glow := MeshInstance3D.new()
	glow.material_override = mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visible = false
	for child in get_children():
		if not child is CollisionShape3D or not child.shape:
			continue
		var shape: Shape3D = child.shape
		if shape is BoxShape3D:
			var box := BoxMesh.new()
			box.size = shape.size
			glow.mesh = box
		elif shape is CylinderShape3D or shape is SphereShape3D:
			var column := CylinderMesh.new()
			column.top_radius = shape.radius
			column.bottom_radius = shape.radius
			column.height = shape.height if shape is CylinderShape3D else shape.radius * 2.0
			column.cap_top = false
			glow.mesh = column
		glow.transform = child.transform
		break
	add_child(glow)
	return glow
