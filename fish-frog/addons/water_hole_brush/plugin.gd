@tool
extends EditorPlugin
## Cuts holes in the water (maps/water_hole.gd) from the 3D view, where the
## sea shouldn't be: under a cave's roof, in a basin below sea level. Turn it
## on with the "Hole" button in the 3D toolbar, pick a circle or a box, then
## click on the terrain, the water or a body on PICK_MASK to cut a hole of
## the toolbar's size straight down through the water there, or press and drag
## out from its centre to size it. Ctrl+click (Cmd on macOS) erases the holes
## under the mouse.
##
## Holes sit at the water's level under a "WaterHoles" node at the scene's
## root, made when first needed, and can be moved, turned, scaled and resized
## like any node afterwards. Each click or drag is one undo step.

const CONTAINER_NAME := "WaterHoles"
## Bodies the brush can click on, besides any Terrain3D and the water.
const PICK_MASK := 1
## A drag shorter than this (m) is a click, which uses the toolbar's size.
const MIN_DRAG := 0.25
const CURSOR_SEGMENTS := 48

var _toolbar: HBoxContainer
var _toggle: Button
var _shape: OptionButton
var _size: SpinBox
var _cursors: Array[ArrayMesh] = []  # one per WaterHole.Shape, a unit across
var _cursor := RID()

# A drag under way: the hole's centre at the water's level, and the height
# of the plane the mouse is followed across while sizing it.
var _dragging := false
var _centre := Vector3.INF
var _drag_plane_y := 0.0
var _drag_size := Vector2.ZERO


func _enter_tree() -> void:
	_toolbar = HBoxContainer.new()
	_toggle = Button.new()
	_toggle.text = "Hole"
	_toggle.tooltip_text = "Cut holes in the water: click on the terrain or water, or drag out from the centre to size one. Ctrl+click erases."
	_toggle.toggle_mode = true
	_toggle.flat = true
	_toggle.toggled.connect(_on_toggled)
	_toolbar.add_child(_toggle)
	_shape = OptionButton.new()
	_shape.add_item("Circle", WaterHole.Shape.CIRCLE)
	_shape.add_item("Box", WaterHole.Shape.BOX)
	_shape.tooltip_text = "Outline of new holes"
	_shape.flat = true
	_shape.visible = false
	_toolbar.add_child(_shape)
	_size = SpinBox.new()
	_size.min_value = 0.2
	_size.max_value = 500.0
	_size.step = 0.1
	_size.value = 6.0
	_size.suffix = "m"
	_size.tooltip_text = "Hole size across, for a click"
	_size.visible = false
	_toolbar.add_child(_size)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_cursors = [_make_cursor_mesh(WaterHole.Shape.CIRCLE), _make_cursor_mesh(WaterHole.Shape.BOX)]
	_cursor = RenderingServer.instance_create()
	RenderingServer.instance_set_visible(_cursor, false)


func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()
	RenderingServer.free_rid(_cursor)


func _handles(object: Object) -> bool:
	return object is Node


func _on_toggled(on: bool) -> void:
	_shape.visible = on
	_size.visible = on
	_dragging = false
	if not on:
		RenderingServer.instance_set_visible(_cursor, false)
		return
	# The 3D view only passes input to a plugin that handles what's selected.
	var root := EditorInterface.get_edited_scene_root()
	if root and EditorInterface.get_selection().get_selected_nodes().is_empty():
		EditorInterface.edit_node(root)


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _toggle.button_pressed or not EditorInterface.get_edited_scene_root():
		return AFTER_GUI_INPUT_PASS
	if not event is InputEventMouse:
		return AFTER_GUI_INPUT_PASS
	var water := _find_water()
	if not water:
		RenderingServer.instance_set_visible(_cursor, false)
		return AFTER_GUI_INPUT_PASS
	var button := event as InputEventMouseButton
	if _dragging:
		var on_plane := _on_plane(camera, event.position, _drag_plane_y)
		if on_plane != Vector3.INF:
			var offset := Vector2(on_plane.x - _centre.x, on_plane.z - _centre.z)
			if _shape.get_selected_id() == WaterHole.Shape.CIRCLE:
				_drag_size = Vector2.ONE * offset.length() * 2.0
			else:
				_drag_size = offset.abs() * 2.0
		var dragged := _drag_size.length() >= MIN_DRAG
		_show_cursor(_centre, _drag_size if dragged else _click_size())
		if button and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			_dragging = false
			if dragged:
				_size.set_value_no_signal(maxf(_drag_size.x, _drag_size.y))
			_add_hole(_centre, _drag_size if dragged else _click_size())
		return AFTER_GUI_INPUT_STOP
	var hit := _pick(camera, event.position, water)
	var centre := Vector3(hit.x, water.global_position.y, hit.z) if hit != Vector3.INF else Vector3.INF
	_show_cursor(centre, _click_size())
	if button and button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		if centre == Vector3.INF:
			return AFTER_GUI_INPUT_STOP
		if button.is_command_or_control_pressed():
			_erase_at(centre)
		else:
			_dragging = true
			_centre = centre
			_drag_plane_y = hit.y
			_drag_size = Vector2.ZERO
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


func _click_size() -> Vector2:
	return Vector2.ONE * _size.value


## The first thing the screen point's ray meets: the terrain, a body on
## PICK_MASK, or the water's surface at rest. Holes don't get in the way.
func _pick(camera: Camera3D, at: Vector2, water: Water) -> Vector3:
	var from := camera.project_ray_origin(at)
	var dir := camera.project_ray_normal(at)
	var to := from + dir * camera.far
	var on_water := _on_plane(camera, at, water.global_position.y)
	if on_water != Vector3.INF:
		to = on_water
	var query := PhysicsRayQueryParameters3D.create(from, to, PICK_MASK)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		to = hit.position
	var terrain := _find_terrain()
	if terrain:
		var ground := BarnaclePatch.intersect_terrain(terrain, from, to,
				float(terrain.get("vertex_spacing")) * 0.5)
		if not ground.is_empty():
			return ground.position
	if not hit.is_empty() or on_water != Vector3.INF:
		return to
	return Vector3.INF


## Where the screen point's ray crosses the level plane at height y, or the
## infinite point if it doesn't, in front of the camera.
func _on_plane(camera: Camera3D, at: Vector2, y: float) -> Vector3:
	var from := camera.project_ray_origin(at)
	var dir := camera.project_ray_normal(at)
	if absf(dir.y) < 1e-4:
		return Vector3.INF
	var distance := (y - from.y) / dir.y
	if distance <= 0.0 or distance > camera.far:
		return Vector3.INF
	return from + dir * distance


func _add_hole(centre: Vector3, size: Vector2) -> void:
	var root := EditorInterface.get_edited_scene_root()
	var undo := get_undo_redo()
	undo.create_action("Cut Water Hole", UndoRedo.MERGE_DISABLE, root)
	var parent := root.get_node_or_null(CONTAINER_NAME) as Node3D
	if not parent:
		parent = Node3D.new()
		parent.name = CONTAINER_NAME
		undo.add_do_method(root, "add_child", parent, true)
		undo.add_do_method(parent, "set_owner", root)
		undo.add_do_reference(parent)
		undo.add_undo_method(root, "remove_child", parent)
	var hole := WaterHole.new()
	hole.name = "WaterHole"
	hole.shape = _shape.get_selected_id() as WaterHole.Shape
	hole.size = size
	var parent_xform := parent.global_transform if parent.is_inside_tree() else Transform3D()
	hole.transform = parent_xform.affine_inverse() * Transform3D(Basis(), centre)
	undo.add_do_method(parent, "add_child", hole, true)
	undo.add_do_method(hole, "set_owner", root)
	undo.add_do_reference(hole)
	undo.add_undo_method(parent, "remove_child", hole)
	undo.commit_action()


func _erase_at(point: Vector3) -> void:
	var root := EditorInterface.get_edited_scene_root()
	var doomed: Array[WaterHole] = []
	for node in root.find_children("*", "Node3D", true, true):
		if node is WaterHole and node.contains(point):
			doomed.append(node)
	if doomed.is_empty():
		return
	var undo := get_undo_redo()
	undo.create_action("Erase Water Hole", UndoRedo.MERGE_DISABLE, root)
	for hole in doomed:
		undo.add_do_method(hole.get_parent(), "remove_child", hole)
	# Put back in reverse, so each goes back to its own place among its siblings.
	for i in range(doomed.size() - 1, -1, -1):
		var hole := doomed[i]
		var parent := hole.get_parent()
		undo.add_undo_method(parent, "add_child", hole, true)
		undo.add_undo_method(parent, "move_child", hole, hole.get_index())
		undo.add_undo_method(hole, "set_owner", root)
		undo.add_undo_reference(hole)
	undo.commit_action()


func _show_cursor(centre: Vector3, size: Vector2) -> void:
	if centre == Vector3.INF:
		RenderingServer.instance_set_visible(_cursor, false)
		return
	var root := EditorInterface.get_edited_scene_root()
	RenderingServer.instance_set_base(_cursor, _cursors[_shape.get_selected_id()].get_rid())
	RenderingServer.instance_set_scenario(_cursor, root.get_world_3d().scenario)
	var scale := Vector3(maxf(size.x, 0.01), 1.0, maxf(size.y, 0.01))
	RenderingServer.instance_set_transform(_cursor, Transform3D(Basis.from_scale(scale), centre))
	RenderingServer.instance_set_visible(_cursor, true)


## A level outline one unit across, drawn over everything.
func _make_cursor_mesh(shape: WaterHole.Shape) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = Color(1.0, 0.6, 0.35)
	var lines := PackedVector3Array()
	if shape == WaterHole.Shape.CIRCLE:
		for i in CURSOR_SEGMENTS:
			for k: int in [i, i + 1]:
				var angle := TAU * k / CURSOR_SEGMENTS
				lines.append(Vector3(cos(angle), 0.0, sin(angle)) * 0.5)
	else:
		var corners := [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]
		for i in 4:
			lines.append(corners[i])
			lines.append(corners[(i + 1) % 4])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


func _find_water() -> Water:
	var root := EditorInterface.get_edited_scene_root()
	if not root:
		return null
	if root is Water:
		return root
	for node in root.find_children("*", "Node3D", true, false):
		if node is Water:
			return node
	return null


func _find_terrain() -> Node:
	var root := EditorInterface.get_edited_scene_root()
	if not root:
		return null
	if root.is_class("Terrain3D"):
		return root
	var found := root.find_children("*", "Terrain3D", true, false)
	return found[0] if not found.is_empty() else null
