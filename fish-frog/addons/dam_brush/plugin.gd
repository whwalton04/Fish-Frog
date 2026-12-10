@tool
extends EditorPlugin
## Places junk-dam chunks (art/dam/*.glb, the "Dam …" Terrain3D mesh assets)
## one at a time and resizes them. Turn it on with the "Dam" button in the 3D
## toolbar, pick a chunk (or Random) and a size, then:
##
## - Click: place a chunk where the mouse points, on the terrain or on top of
##   whatever is there (other chunks too, to stack them).
## - Shift + mouse wheel: grow or shrink the chunk under the mouse (it lights
##   up orange), or the size of the next chunk if none is under the mouse.
## - Alt + mouse wheel: turn the chunk under the mouse.
## - Ctrl + click: remove the chunk under the mouse.
## - R: pick a new random turn (and piece, on Random) for the next chunk.
##
## Chunks are Terrain3D instances, saved with the terrain's regions, so the
## Instancer tool can also paint or erase them, and TerrainInstanceCollision
## makes them solid. Each change is one undo step; a run of wheel steps on
## one chunk is one step.

const PIECE_RANDOM := -1
## Size change per wheel step.
const SIZE_STEP := 1.1
## Turn per wheel step.
const TURN_STEP := deg_to_rad(15.0)
const MIN_SIZE := 0.1
const MAX_SIZE := 20.0
## What the click lands on besides the terrain (1 is "world").
const PICK_MASK := 1
const PREVIEW_COLOR := Color(0.55, 0.9, 1.0)
const HOVER_COLOR := Color(1.0, 0.6, 0.2)

var _toolbar: HBoxContainer
var _toggle: Button
var _piece: OptionButton
var _size: SpinBox
var _box_mesh: ArrayMesh
var _preview := RID()
var _hover := RID()
var _preview_material: StandardMaterial3D
var _hover_material: StandardMaterial3D

var _next_yaw := 0.0
var _next_random_piece := -1
# The chunk under the mouse, from DamInstances.pick(), or empty.
var _hovered := {}
var _last_mouse := Vector2.ZERO
var _last_camera: Camera3D
# What the last undo step changed, so wheel steps only merge on one chunk.
var _last_step := []


func _enter_tree() -> void:
	_toolbar = HBoxContainer.new()
	_toggle = Button.new()
	_toggle.text = "Dam"
	_toggle.tooltip_text = ("Place junk-dam chunks. Click: place. Shift+wheel: resize the chunk under "
			+ "the mouse (or the next one). Alt+wheel: turn it. Ctrl+click: remove it. R: new random turn.")
	_toggle.toggle_mode = true
	_toggle.flat = true
	_toggle.toggled.connect(_on_toggled)
	_toolbar.add_child(_toggle)
	_piece = OptionButton.new()
	_piece.tooltip_text = "Which dam chunk to place"
	_piece.visible = false
	_toolbar.add_child(_piece)
	_size = SpinBox.new()
	_size.min_value = MIN_SIZE
	_size.max_value = MAX_SIZE
	_size.step = 0.05
	_size.value = 1.0
	_size.prefix = "×"
	_size.tooltip_text = "Size of the next chunk (1 is about 1.6 m across)"
	_size.visible = false
	_size.value_changed.connect(func(_v: float) -> void: _refresh_cursor())
	_toolbar.add_child(_size)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)

	_box_mesh = _make_box_mesh()
	_preview_material = _line_material(PREVIEW_COLOR)
	_hover_material = _line_material(HOVER_COLOR)
	_preview = _make_cursor(_preview_material)
	_hover = _make_cursor(_hover_material)
	_reroll()


func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _toolbar)
	_toolbar.queue_free()
	RenderingServer.free_rid(_preview)
	RenderingServer.free_rid(_hover)


func _handles(object: Object) -> bool:
	return object is Node


func _on_toggled(on: bool) -> void:
	_piece.visible = on
	_size.visible = on
	if not on:
		_hide_cursors()
		return
	_fill_pieces()
	# The 3D view only passes input to a plugin that handles what's selected.
	var root := EditorInterface.get_edited_scene_root()
	if root and EditorInterface.get_selection().get_selected_nodes().is_empty():
		EditorInterface.edit_node(root)


func _fill_pieces() -> void:
	var keep := _piece.get_selected_id() if _piece.item_count > 0 else PIECE_RANDOM
	_piece.clear()
	_piece.add_item("Random", PIECE_RANDOM)
	var terrain := _find_terrain()
	if terrain:
		for id in DamInstances.ids(terrain):
			_piece.add_item(terrain.assets.get_mesh_asset(id).get_name(), id)
	var index := _piece.get_item_index(keep)
	_piece.select(index if index >= 0 else 0)


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _toggle.button_pressed or not EditorInterface.get_edited_scene_root():
		return AFTER_GUI_INPUT_PASS
	var terrain := _find_terrain()
	if not terrain or not terrain.data or not terrain.assets:
		_hide_cursors()
		return AFTER_GUI_INPUT_PASS
	_last_camera = camera

	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_R and not key.is_command_or_control_pressed():
		_reroll()
		_refresh_cursor()
		return AFTER_GUI_INPUT_STOP

	if not event is InputEventMouse:
		return AFTER_GUI_INPUT_PASS
	_last_mouse = event.position
	_refresh_cursor()

	var button := event as InputEventMouseButton
	if not button or not button.pressed:
		return AFTER_GUI_INPUT_PASS
	if button.button_index == MOUSE_BUTTON_LEFT:
		if button.is_command_or_control_pressed():
			if not _hovered.is_empty():
				_remove(terrain, _hovered)
		else:
			_place(terrain, camera, event.position)
		_refresh_cursor()
		return AFTER_GUI_INPUT_STOP
	var wheel := 0
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		wheel = 1
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		wheel = -1
	if wheel == 0:
		return AFTER_GUI_INPUT_PASS
	if button.shift_pressed:
		if _hovered.is_empty():
			_size.value = clampf(_size.value * pow(SIZE_STEP, wheel), MIN_SIZE, MAX_SIZE)
		else:
			_resize(terrain, _hovered, pow(SIZE_STEP, wheel))
		_refresh_cursor()
		return AFTER_GUI_INPUT_STOP
	if button.alt_pressed:
		if not _hovered.is_empty():
			_turn(terrain, _hovered, TURN_STEP * wheel)
			_refresh_cursor()
		return AFTER_GUI_INPUT_STOP
	return AFTER_GUI_INPUT_PASS


func _place(terrain: Terrain3D, camera: Camera3D, at: Vector2) -> void:
	var point := _pick_point(terrain, camera, at)
	if point == Vector3.INF:
		return
	var mesh_id := _next_piece(terrain)
	if mesh_id < 0:
		push_warning("Dam brush: no \"Dam …\" mesh assets on the Terrain3D.")
		return
	var location := terrain.data.get_region_location(point)
	if not terrain.data.has_region(location):
		return
	var before := DamInstances.snapshot(terrain, location)
	DamInstances.place(terrain, mesh_id, _next_transform(point))
	_commit("Place Dam Chunk", terrain, location, before, UndoRedo.MERGE_DISABLE)
	_reroll()


func _resize(terrain: Terrain3D, chunk: Dictionary, factor: float) -> void:
	var placed: Transform3D = chunk.transform
	var size := placed.basis.get_scale().x * factor
	if size < MIN_SIZE or size > MAX_SIZE:
		return
	var before := DamInstances.snapshot(terrain, chunk.location)
	# Scaled about its base, so it stays sitting where it was.
	DamInstances.set_transform(terrain, chunk,
			Transform3D(placed.basis.scaled_local(Vector3.ONE * factor), placed.origin))
	_commit("Resize Dam Chunk", terrain, chunk.location, before, UndoRedo.MERGE_ENDS)


func _turn(terrain: Terrain3D, chunk: Dictionary, angle: float) -> void:
	var placed: Transform3D = chunk.transform
	var before := DamInstances.snapshot(terrain, chunk.location)
	DamInstances.set_transform(terrain, chunk,
			Transform3D(placed.basis.rotated(Vector3.UP, angle), placed.origin))
	_commit("Turn Dam Chunk", terrain, chunk.location, before, UndoRedo.MERGE_ENDS)


func _remove(terrain: Terrain3D, chunk: Dictionary) -> void:
	var before := DamInstances.snapshot(terrain, chunk.location)
	DamInstances.remove(terrain, chunk)
	_hovered = {}
	_commit("Remove Dam Chunk", terrain, chunk.location, before, UndoRedo.MERGE_DISABLE)


## Makes one undo step of a change to one region's instances, already made.
func _commit(action: String, terrain: Terrain3D, location: Vector2i, before: Dictionary, merge: int) -> void:
	var after := DamInstances.snapshot(terrain, location)
	var step := [action, location]
	if merge == UndoRedo.MERGE_ENDS and step != _last_step:
		merge = UndoRedo.MERGE_DISABLE
	_last_step = step
	var undo := get_undo_redo()
	undo.create_action(action, merge, terrain)
	undo.add_do_method(self, "_restore", terrain, location, after)
	undo.add_undo_method(self, "_restore", terrain, location, before)
	undo.commit_action(false)
	EditorInterface.mark_scene_as_unsaved()


func _restore(terrain: Terrain3D, location: Vector2i, instances: Dictionary) -> void:
	if is_instance_valid(terrain):
		DamInstances.restore(terrain, location, instances)
	_hovered = {}


## Where a click lands: the nearer of the terrain and any physics body (rocks,
## painted instances, chunks already placed), or the infinite point.
func _pick_point(terrain: Terrain3D, camera: Camera3D, at: Vector2) -> Vector3:
	var from := camera.project_ray_origin(at)
	var to := from + camera.project_ray_normal(at) * minf(camera.far, 2000.0)
	var best := Vector3.INF
	var hit := BarnaclePatch.intersect_terrain(terrain, from, to, terrain.vertex_spacing * 0.5)
	if not hit.is_empty():
		best = hit.position
		to = best
	var query := PhysicsRayQueryParameters3D.create(from, to, PICK_MASK)
	var body := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if not body.is_empty():
		best = body.position
	# Fall back on the chunk boxes, for chunks whose collision isn't built yet.
	var chunk := DamInstances.pick(terrain, from, camera.project_ray_normal(at))
	if not chunk.is_empty():
		var on_chunk := from + camera.project_ray_normal(at) * float(chunk.distance)
		if best == Vector3.INF or from.distance_to(on_chunk) < from.distance_to(best):
			best = on_chunk
	return best


func _next_piece(terrain: Terrain3D) -> int:
	var chosen := _piece.get_selected_id() if _piece.item_count > 0 else PIECE_RANDOM
	if chosen != PIECE_RANDOM:
		return chosen
	var all := DamInstances.ids(terrain)
	if all.is_empty():
		return -1
	if not all.has(_next_random_piece):
		_next_random_piece = all[randi() % all.size()]
	return _next_random_piece


func _next_transform(point: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _next_yaw).scaled_local(Vector3.ONE * _size.value), point)


## A new turn, and a new piece for Random, for the next chunk.
func _reroll() -> void:
	_next_yaw = randf() * TAU
	_next_random_piece = -1


func _refresh_cursor() -> void:
	var terrain := _find_terrain()
	var camera := _last_camera
	if not _toggle.button_pressed or not terrain or not terrain.assets or not is_instance_valid(camera):
		_hide_cursors()
		return
	var scenario: RID = EditorInterface.get_edited_scene_root().get_world_3d().scenario
	var from := camera.project_ray_origin(_last_mouse)
	_hovered = DamInstances.pick(terrain, from, camera.project_ray_normal(_last_mouse))
	if _hovered.is_empty():
		RenderingServer.instance_set_visible(_hover, false)
	else:
		_show_box(_hover, scenario, _hovered.transform, DamInstances.local_box(terrain, _hovered.mesh_id))
	var point := _pick_point(terrain, camera, _last_mouse)
	var mesh_id := _next_piece(terrain)
	if point == Vector3.INF or mesh_id < 0:
		RenderingServer.instance_set_visible(_preview, false)
		return
	_show_box(_preview, scenario, _next_transform(point), DamInstances.local_box(terrain, mesh_id))


func _show_box(cursor: RID, scenario: RID, placed: Transform3D, box: AABB) -> void:
	RenderingServer.instance_set_scenario(cursor, scenario)
	RenderingServer.instance_set_transform(cursor,
			placed * Transform3D(Basis.from_scale(box.size), box.position))
	RenderingServer.instance_set_visible(cursor, true)


func _hide_cursors() -> void:
	_hovered = {}
	RenderingServer.instance_set_visible(_preview, false)
	RenderingServer.instance_set_visible(_hover, false)


func _make_cursor(material: Material) -> RID:
	var cursor := RenderingServer.instance_create()
	RenderingServer.instance_set_base(cursor, _box_mesh.get_rid())
	RenderingServer.instance_geometry_set_material_override(cursor, material.get_rid())
	RenderingServer.instance_set_visible(cursor, false)
	return cursor


func _line_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = color
	return material


## The edges of the unit box from (0, 0, 0) to (1, 1, 1).
func _make_box_mesh() -> ArrayMesh:
	var lines := PackedVector3Array()
	for a in 8:
		for axis in 3:
			var bit := 1 << axis
			if a & bit == 0:
				lines.append(Vector3(a & 1, (a >> 1) & 1, (a >> 2) & 1))
				var b := a | bit
				lines.append(Vector3(b & 1, (b >> 1) & 1, (b >> 2) & 1))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


func _find_terrain() -> Terrain3D:
	var root := EditorInterface.get_edited_scene_root()
	if not root:
		return null
	if root is Terrain3D:
		return root
	var found := root.find_children("*", "Terrain3D", true, false)
	return found[0] as Terrain3D if not found.is_empty() else null
