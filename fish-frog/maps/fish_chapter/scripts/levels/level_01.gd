extends "res://maps/fish_chapter/scripts/underwater_base.gd"

const GameBindings := preload("res://ui/game_bindings.gd")


const TOTAL_BOTTLES: int = 5

var bottles: Array[Node3D] = []
var carried_bottle: Node3D = null
var delivered_count: int = 0
var level_finished: bool = false

var collection_position := Vector3(-3, -1.6, -5)

var crevice_marker: Label3D
var objective_label: Label
var hint_label: Label
var result_panel: PanelContainer


func _ready() -> void:
	print("LEVEL 1 READY - START")
	create_environment()
	create_lighting()
	add_child(preload("res://maps/fish_chapter/environments/nursery_pool.tscn").instantiate())
	create_particles()

	create_fish()

	create_camera()

	create_collection_zone()
	create_bottles()
	create_level_ui()
	fade_in()
	print("LEVEL 1 READY - COMPLETE")


func _process(delta: float) -> void:
	# Keep the inherited follow camera working
	update_camera(delta)

	if fish == null or level_finished:
		return

	# Move carried bottle with the fish
	if carried_bottle != null:
		carried_bottle.global_position = (
			fish.global_position
			- fish.global_basis.z * 0.9
			+ Vector3.DOWN * 0.4
		)

	update_hint()


func _unhandled_input(event: InputEvent) -> void:
	if level_finished:
		return

	if event.is_action_pressed("interact"):
		interact()


func create_collection_zone() -> void:
	var shelf := preload("res://art/seabed/strata_ledge_overhang.glb")
	for side in [-1, 1]:
		var rock := shelf.instantiate() as Node3D
		rock.position = collection_position + Vector3(side * 1.55, -1.4, 0)
		rock.rotation.y = side * 1.3
		rock.scale = Vector3(1.1, 1.6, 1.0)
		add_child(rock)
		for part: MeshInstance3D in rock.find_children("*", "MeshInstance3D", true, false):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#63817e")
			part.material_override = mat
			part.create_trimesh_collision()
	crevice_marker = Label3D.new()
	crevice_marker.text = "▼  Shell cleft"
	crevice_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	crevice_marker.no_depth_test = true
	crevice_marker.position = collection_position + Vector3.UP * 2.4
	add_child(crevice_marker)
	crevice_marker.hide()


func create_bottles() -> void:
	var positions = [
		Vector3(-8.2, -2.48, -8.5), Vector3(9.3, -2.45, -13.5),
		Vector3(-9.2, -2.25, -22), Vector3(6.7, -2.42, -21.5),
		Vector3(-3.4, -2.45, -26.9)
	]

	for i in range(TOTAL_BOTTLES):
		var bottle = Node3D.new()
		bottle.name = "Bottle_" + str(i + 1)

		bottle.position = positions[i]
		add_child(bottle)

		var body = MeshInstance3D.new()
		var cylinder = CylinderMesh.new()
		cylinder.top_radius = 0.18
		cylinder.bottom_radius = 0.18
		cylinder.height = 0.8

		body.mesh = cylinder

		var plastic_mat = StandardMaterial3D.new()
		plastic_mat.albedo_color = Color(0.39, 0.56, 0.54)
		plastic_mat.metallic = 0.0
		plastic_mat.roughness = 0.4

		body.material_override = plastic_mat
		bottle.add_child(body)

		var cap = MeshInstance3D.new()
		var cap_mesh = CylinderMesh.new()
		cap_mesh.top_radius = 0.12
		cap_mesh.bottom_radius = 0.12
		cap_mesh.height = 0.12

		cap.mesh = cap_mesh
		cap.position.y = 0.45

		var cap_mat = StandardMaterial3D.new()
		cap_mat.albedo_color = Color(0.1, 0.35, 0.8)
		cap.material_override = cap_mat

		bottle.add_child(cap)

		# Tilt the bottle as if it is discarded
		bottle.rotation_degrees.z = 70

		bottles.append(bottle)

	print("Total bottles created: ", bottles.size())

	for bottle in bottles:
		print(
			bottle.name,
			" at position ",
			bottle.global_position
		)


func create_level_ui() -> void:
	var canvas = CanvasLayer.new()
	add_child(canvas)

	var screen = Control.new()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(screen)

	screen.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	objective_label = Label.new()
	objective_label.text = "Bottles recovered: 0 / 5"
	objective_label.position = Vector2(25, 20)
	objective_label.add_theme_font_size_override(
		"font_size", 24
	)
	screen.add_child(objective_label)

	hint_label = Label.new()
	hint_label.text = "Explore the ocean and find plastic bottles."
	hint_label.position = Vector2(25, 60)
	hint_label.add_theme_font_size_override(
		"font_size", 18
	)
	screen.add_child(hint_label)

	var center = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(center)

	center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	result_panel = PanelContainer.new()
	result_panel.custom_minimum_size = Vector2(520, 250)
	center.add_child(result_panel)

	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	result_panel.add_child(content)

	var heading = Label.new()
	heading.text = "Level 1 Complete!"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 30)
	content.add_child(heading)

	var message = Label.new()
	message.text = (
        "You recovered five plastic bottles!\n\n"
		+ "Plastic waste can harm marine animals through "
		+ "entanglement and ingestion. Reducing single-use "
		+ "plastics and disposing of waste responsibly "
		+ "can help prevent ocean pollution."
	)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)

	var restart_button = Button.new()
	restart_button.text = "Follow the school"
	restart_button.pressed.connect(
		func():
			switch_chapter_scene(preload("res://maps/fish_chapter/scenes/levels/GhostNet.tscn"))
	)
	content.add_child(restart_button)

	result_panel.hide()


func interact() -> void:
	if carried_bottle != null:
		# Deposit a bottle if close enough to the zone
		if fish.global_position.distance_to(
			collection_position
		) < 3.5:
			deposit_bottle()
		else:
			hint_label.text = (
                "Carry this bottle to the shell cleft!"
			)
		return

	# Find the nearest uncollected bottle
	var nearest: Node3D = null
	var nearest_distance: float = 1.8

	for bottle in bottles:
		if not is_instance_valid(bottle):
			continue

		var distance = fish.global_position.distance_to(
			bottle.global_position
		)

		if distance < nearest_distance:
			nearest = bottle
			nearest_distance = distance

	if nearest != null:
		carried_bottle = nearest
		hint_label.text = "Bottle collected! Return to the shell cleft."


func deposit_bottle() -> void:
	if carried_bottle == null:
		return

	bottles.erase(carried_bottle)
	carried_bottle.queue_free()
	carried_bottle = null

	delivered_count += 1

	objective_label.text = (
        "Bottles recovered: "
		+ str(delivered_count)
		+ " / "
		+ str(TOTAL_BOTTLES)
	)

	if delivered_count >= TOTAL_BOTTLES:
		complete_level()
	else:
		hint_label.text = "Great! Find the next bottle."


func update_hint() -> void:
	crevice_marker.visible = carried_bottle != null
	if carried_bottle != null:
		if fish.global_position.distance_to(
			collection_position
		) < 3.5:
			hint_label.text = "Press %s to deposit the bottle." % GameBindings.key_name("interact")
		else:
			var local := fish.to_local(collection_position)
			var bearing := rad_to_deg(atan2(local.x, -local.z))
			var steer := "straight ahead" if absf(bearing) < 18 else ("turn right" if bearing > 0 else "turn left")
			hint_label.text = "Shell cleft · %s · %d m" % [steer, fish.position.distance_to(collection_position)]
		return

	for bottle in bottles:
		if not is_instance_valid(bottle):
			continue

		if fish.global_position.distance_to(
			bottle.global_position
		) < 1.8:
			hint_label.text = "Press %s to pick up the bottle." % GameBindings.key_name("interact")
			return

	hint_label.text = (
        "Search kelp roots and the lips of stone shelves. "
		+ "Use %s to swim." % GameBindings.movement_names()
	)


func complete_level() -> void:
	level_finished = true
	fish.set_physics_process(false)

	objective_label.hide()
	hint_label.hide()
	result_panel.show()


func fade_in() -> void:
	var fade_layer = CanvasLayer.new()
	fade_layer.layer = 10
	add_child(fade_layer)

	var fade_rect = ColorRect.new()
	fade_rect.color = Color.BLACK
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	fade_layer.add_child(fade_rect)

	fade_rect.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	fade_rect.modulate.a = 1.0

	var tween = create_tween()

	tween.tween_property(
		fade_rect,
		"modulate:a",
		0.0,
		0.8
	)

	tween.tween_callback(fade_layer.queue_free)
