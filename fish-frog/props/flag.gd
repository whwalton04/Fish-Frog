@tool
class_name Flag
extends Node3D
## A pole with a triangular pennant. An animal (a crab or the bird) coming
## near makes it the active flag, and the pennant turns the crabs' orange;
## only one flag is active at a time. The player's animals brought within
## save_radius of it, while it's active, are saved there: a small sphere of
## each one's colour circles over the flag, and the player's rally action
## drops those back onto it (see Player).
##
## In the editor the pole and pennant are drawn at the default size, with the
## flag's name above them (visible through the ground). The name turns red
## when the flag is below the terrain; "Drop onto ground" in the inspector
## puts it back on whatever is under it.

## Of the whole flag, about twice a crab's (m). The editor draws the default.
@export_range(0.05, 3.0, 0.01) var height := 0.3
## How near an animal's centre must come to make this the active flag (m).
@export_range(0.05, 3.0, 0.01) var reach := 0.5
## How near the player's animals must come, across the ground, to be saved
## at it while it's active (m).
@export_range(0.1, 5.0, 0.05) var save_radius := 1.2
@export var idle_color := Color(0.92, 0.9, 0.84)
@export var active_color := Color(0.82, 0.32, 0.18)
## Editor only: moves the flag down (or up) onto the ground beneath it.
@export_tool_button("Drop onto ground") var drop_onto_ground := _drop_onto_ground

## The active flag, or null.
static var active: Flag

## The animals saved at it: the one that took it, with its stack, and the
## player's others brought within save_radius since. Empty if it was
## activated with no animal.
var crabs: Array[Node3D] = []

# Over the flag, one sphere for each saved animal.
var _saved_marks: Node3D

var _pennant_mat: StandardMaterial3D
var _label: Label3D
var _terrain: Node


func _ready() -> void:
	if Engine.is_editor_hint():
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.fixed_size = true
		_label.pixel_size = 0.0015
		_label.font_size = 24
		_label.outline_size = 8
		_label.position = Vector3.UP * (height + 0.15)
		add_child(_label)  # No owner: never saved into the scene.
		return

	# The scene's meshes and reach are drawn at the defaults; size them to
	# this flag, each with its own pennant material so only it turns orange.
	var pole := ($Pole.mesh as CylinderMesh).duplicate() as CylinderMesh
	pole.top_radius = height * 0.02
	pole.bottom_radius = height * 0.02
	pole.height = height
	$Pole.mesh = pole
	$Pole.position = Vector3.UP * height * 0.5

	var pennant := ($Pennant.mesh as PrismMesh).duplicate() as PrismMesh
	pennant.size = Vector3(height * 0.3, height * 0.45, height * 0.03)
	_pennant_mat = (pennant.material as StandardMaterial3D).duplicate() as StandardMaterial3D
	pennant.material = _pennant_mat
	$Pennant.mesh = pennant
	$Pennant.position = Vector3(height * 0.225, height * 0.85, 0.0)

	var shape := SphereShape3D.new()
	shape.radius = reach
	$Reach/Shape.shape = shape
	$Reach.body_entered.connect(_on_body_entered)
	_saved_marks = Node3D.new()
	_saved_marks.position = Vector3.UP * (height * 1.25)
	add_child(_saved_marks)
	_show_active()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or active != self:
		return
	var player := Player.find(get_tree())
	if not player:
		return
	var added := false
	for animal in player.get_animals():
		var d := animal.global_position - global_position
		if animal not in crabs and Vector2(d.x, d.z).length() < save_radius:
			crabs.append(animal)
			added = true
	if added:
		_show_saved()


func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		if _saved_marks and _saved_marks.visible:
			_saved_marks.rotate_y(delta * 1.2)
		return
	if not _label:
		return
	var ground := _terrain_height()
	var buried := not is_nan(ground) and global_position.y < ground - 0.05
	_label.text = "%s\n%.1f m below ground" % [name, ground - global_position.y] if buried else String(name)
	_label.modulate = Color(1.0, 0.35, 0.3) if buried else Color(1.0, 0.85, 0.3)


func _exit_tree() -> void:
	if active == self:
		active = null


## The top of the pole.
func get_top() -> Vector3:
	return global_position + global_basis.y * height


## Makes this the active flag, taken by `by`, if an animal: saves it and its
## stack (the player's others are saved as they come within save_radius).
func activate(by: Node3D = null) -> void:
	crabs.clear()
	if by:
		var stack: Array = by.get_stacked() if by.has_method("get_stacked") else [by]
		for crab in stack:
			if crab not in crabs:
				crabs.append(crab)
	var was := active
	active = self
	if is_instance_valid(was) and was != self:
		was._show_active()
	_show_active()


## Only the player's animals take it, not strays.
func _on_body_entered(body: Node3D) -> void:
	if "move_direction" in body and active != self and body.get_parent() is Player:
		activate(body)


func _show_active() -> void:
	_pennant_mat.albedo_color = active_color if active == self else idle_color
	_show_saved()


func _show_saved() -> void:
	if not _saved_marks:
		return
	for mark in _saved_marks.get_children():
		mark.queue_free()
	_saved_marks.visible = active == self
	if active != self:
		return
	var saved := crabs.filter(func(animal: Node3D) -> bool: return is_instance_valid(animal))
	var ring := height * 0.12 * sqrt(float(saved.size())) if saved.size() > 1 else 0.0
	for i in saved.size():
		var animal: Node3D = saved[i]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = animal.get_color() if animal.has_method("get_color") else Color.WHITE
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.4
		var sphere := SphereMesh.new()
		sphere.radius = height * 0.06
		sphere.height = height * 0.12
		sphere.material = mat
		var mark := MeshInstance3D.new()
		mark.mesh = sphere
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.position = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / saved.size()) * ring
		_saved_marks.add_child(mark)


## The terrain's height under the flag, or NAN off the terrain or with none.
func _terrain_height() -> float:
	if not is_instance_valid(_terrain):
		_terrain = null
		var top := get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
		if top:
			var found := top.find_children("*", "Terrain3D", true, false)
			if not found.is_empty():
				_terrain = found[0]
	if not _terrain or not _terrain.get("data"):
		return NAN
	return _terrain.data.get_height(global_position)


## The ground under the flag: the first collider below a point a little above
## it (the mountain, rocks), or the terrain, whichever is higher.
func _ground_height() -> float:
	var ground := _terrain_height()
	var from := Vector3(global_position.x, maxf(global_position.y, 0.0 if is_nan(ground) else ground) + 2.0, global_position.z)
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0))
	if hit:
		ground = hit.position.y if is_nan(ground) else maxf(ground, hit.position.y)
	return ground


func _drop_onto_ground() -> void:
	var ground := _ground_height()
	if is_nan(ground):
		push_warning("%s: no ground found under the flag." % name)
		return
	var to := Vector3(global_position.x, ground, global_position.z)
	if not Engine.is_editor_hint():
		global_position = to
		return
	# Looked up by name: the EditorInterface class is missing from exported games.
	var undo: Object = Engine.get_singleton("EditorInterface").get_editor_undo_redo()
	undo.create_action("Drop %s onto ground" % name)
	undo.add_do_property(self, "global_position", to)
	undo.add_undo_property(self, "global_position", global_position)
	undo.commit_action()
