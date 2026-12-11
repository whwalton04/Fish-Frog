extends "res://maps/fish_chapter/scripts/underwater_base.gd"

const GameBindings := preload("res://ui/game_bindings.gd")

@export var level_01_scene: PackedScene

# UI elements
var menu_container: CenterContainer
var instruction_label: Label
var discovery_panel: PanelContainer
var discovery_center: CenterContainer

var discovery_area: Area3D

var portal_enabled: bool = false
var transitioning: bool = false

func _ready() -> void:
	create_environment()
	create_lighting()
	add_child(preload("res://maps/fish_chapter/environments/waterfall_passage.tscn").instantiate())
	create_particles()

	create_fish()

	create_camera()
	create_ui()
	create_discovery_area()


func _process(delta: float) -> void:
	update_camera(delta)

	if fish == null:
		return

	if portal_enabled and not transitioning:
		var passage_position = Vector3(0, 0.5, -24.0)

		if fish.global_position.distance_to(passage_position) < 2.0:
			enter_passage()

# ==========================================
# CREATE CAMERA
# ==========================================

func create_ui() -> void:

	# CanvasLayer keeps the UI in front of the 3D world
	var canvas = CanvasLayer.new()
	add_child(canvas)

	var screen = Control.new()
	canvas.add_child(screen)

	screen.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# =================================
	# MAIN MENU
	# =================================

	menu_container = CenterContainer.new()
	screen.add_child(menu_container)

	menu_container.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var menu = VBoxContainer.new()
	menu.alignment = BoxContainer.ALIGNMENT_CENTER
	menu.add_theme_constant_override("separation", 20)

	menu_container.add_child(menu)

	# Game title
	var title = Label.new()
	title.text = "BENEATH THE FALLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)

	menu.add_child(title)

	# Subtitle
	var subtitle = Label.new()
	subtitle.text = "The crabs cleared the inlet. Follow the tide into the mountain."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)

	menu.add_child(subtitle)

	# Start button
	var start_button = Button.new()
	start_button.text = "Enter the inlet"
	start_button.custom_minimum_size = Vector2(220, 55)

	menu.add_child(start_button)

	start_button.pressed.connect(_on_start_pressed)

	# =================================
	# MOVEMENT INSTRUCTIONS
	# =================================

	instruction_label = Label.new()
	_update_controls_hint()
	GameMenu.bindings_changed.connect(_update_controls_hint)
	instruction_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instruction_label.add_theme_font_size_override("font_size", 22)

	screen.add_child(instruction_label)

	instruction_label.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_WIDE
	)

	instruction_label.offset_top = 25
	instruction_label.offset_bottom = 80

	instruction_label.hide()

	# =================================
	# DISCOVERY PANEL
	# =================================

	discovery_center = CenterContainer.new()
	screen.add_child(discovery_center)

	discovery_center.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	# Don't let the invisible container block mouse clicks
	discovery_center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	discovery_panel = PanelContainer.new()
	discovery_panel.custom_minimum_size = Vector2(500, 250)

	discovery_center.add_child(discovery_panel)

	var discovery_content = VBoxContainer.new()
	discovery_content.add_theme_constant_override("separation", 15)

	discovery_panel.add_child(discovery_content)

	var discovery_title = Label.new()
	discovery_title.text = "Beyond the falls"
	discovery_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	discovery_title.add_theme_font_size_override("font_size", 28)

	discovery_content.add_child(discovery_title)

	var discovery_text = Label.new()
	discovery_text.text = "Shells line the old tidal channel. Beyond the arch, bottles have washed into the nursery pool."

	discovery_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	discovery_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	discovery_content.add_child(discovery_text)

	var continue_button = Button.new()
	continue_button.text = "Continue"
	continue_button.custom_minimum_size = Vector2(150, 45)

	discovery_content.add_child(continue_button)

	continue_button.pressed.connect(_on_discovery_continue)

	# Hide the entire discovery interface initially
	discovery_center.hide()

	# Stop the fish moving until the player starts
	fish.set_physics_process(false)



func _update_controls_hint() -> void:
	if not portal_enabled:
		instruction_label.text = "Follow the shells to the arch  ·  %s/%s swim  ·  %s/%s turn  ·  %s/%s rise/dive" % [GameBindings.key_name("swim_forward"), GameBindings.key_name("swim_backward"), GameBindings.key_name("turn_left"), GameBindings.key_name("turn_right"), GameBindings.key_name("swim_up"), GameBindings.key_name("swim_down")]

func _on_start_pressed() -> void:

	# Hide the title screen
	menu_container.hide()

	# Show movement instructions
	instruction_label.show()

	# Allow the player to control the fish
	fish.set_physics_process(true)



# ==========================================
# ENVIRONMENT
# ==========================================


func create_discovery_area() -> void:

	discovery_area = Area3D.new()
	discovery_area.name = "DiscoveryArea"

	# Detect the fish when it enters
	discovery_area.collision_layer = 0
	discovery_area.collision_mask = 1

	var collision = CollisionShape3D.new()
	var shape = SphereShape3D.new()

	shape.radius = 3.5

	collision.shape = shape

	discovery_area.add_child(collision)

	# Place the trigger inside the cave
	discovery_area.position = Vector3(0, 0, -22)

	add_child(discovery_area)

	# Connect the detection event
	discovery_area.body_entered.connect(
		_on_discovery_area_entered
	)


func _on_discovery_area_entered(body: Node3D) -> void:

	if body != fish:
		return

	# Prevent the discovery from triggering repeatedly
	discovery_area.set_deferred("monitoring", false)

	# Stop the fish while the player reads
	fish.set_physics_process(false)

	# Hide movement instructions
	instruction_label.hide()

	# Display the discovery
	discovery_center.show()


func _on_discovery_continue() -> void:
	discovery_center.hide()

	instruction_label.text = "Swim beneath the arch to reach the nursery pool."
	instruction_label.show()

	portal_enabled = true
	fish.set_physics_process(true)

func enter_passage() -> void:
	if transitioning:
		return

	if level_01_scene == null:
		push_error("Level 1 is not assigned in the Inspector!")
		return

	transitioning = true
	fish.set_physics_process(false)
	instruction_label.hide()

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

	fade_rect.modulate.a = 0.0

	var tween = create_tween()
	tween.tween_property(
		fade_rect,
		"modulate:a",
		1.0,
		0.8
	)

	await tween.finished

	var error = switch_chapter_scene(
		level_01_scene
	)

	if error != OK:
		push_error("Scene transition failed: " + str(error))
		fade_layer.queue_free()
		transitioning = false
		fish.set_physics_process(true)
		instruction_label.show()
