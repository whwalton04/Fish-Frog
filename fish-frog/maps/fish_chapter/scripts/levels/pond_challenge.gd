extends "res://maps/fish_chapter/scripts/underwater_base.gd"

var heading := Label.new()
var hint := Label.new()
var elapsed := 0.0
var pulse_unlocked := false
var cooldown := 0.0
var finished := false

func _ready() -> void:
	create_environment()
	create_lighting()
	add_child(preload("res://maps/fish_chapter/environments/nursery_pool.tscn").instantiate())
	create_particles()
	create_fish()
	create_camera()
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 18)
	canvas.add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	for label in [heading, hint]:
		rows.add_child(label)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_font_size_override("font_size", 23)

func _process(delta: float) -> void:
	elapsed += delta
	cooldown = maxf(0.0, cooldown - delta)
	update_camera(delta)

func _unhandled_input(event: InputEvent) -> void:
	if pulse_unlocked and not finished and cooldown <= 0 and event.is_action_pressed("tail_pulse"):
		cooldown = 1.4
		var ring := TorusMesh.new()
		ring.inner_radius = 0.9
		ring.outer_radius = 1.0
		var ripple := place_mesh(ring, fish.position, Color("#96ddd3"))
		ripple.scale = Vector3.ONE * 0.1
		var tween := create_tween()
		tween.tween_property(ripple, "scale", Vector3(4, 0.12, 4), 0.42)
		tween.tween_callback(ripple.queue_free)
		pulse()

func pulse() -> void:
	pass

func place_mesh(mesh: Mesh, at: Vector3, color: Color, parent: Node3D = self) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	part.material_override = paint
	parent.add_child(part)
	part.position = at
	return part

func strand(a: Vector3, b: Vector3, radius: float, parent: Node3D) -> void:
	var rope := CylinderMesh.new()
	rope.height = a.distance_to(b)
	rope.top_radius = radius
	rope.bottom_radius = radius
	rope.radial_segments = 6
	var segment := place_mesh(rope, (a+b)*0.5, Color("#7d9782"), parent)
	segment.quaternion = Quaternion(Vector3.UP, (b-a).normalized())

func swimmer(at: Vector3, index: int) -> Node3D:
	var model := preload("res://art/fish/clownfish_rigged.glb").instantiate() as Node3D
	add_child(model)
	model.position = at
	model.scale = Vector3.ONE * (0.29 + 0.018 * index)
	var scales := [Color("#429a99"), Color("#528fa5"), Color("#60aaa0"), Color("#487f95")]
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name == &"01 Body":
			var body := StandardMaterial3D.new()
			body.albedo_color = scales[index % scales.size()]
			body.metallic = 0.22
			part.material_override = body
		else:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#252e30") if "eye" in String(part.name).to_lower() else Color("#2c666e").lightened(index * 0.035)
			part.material_override = mat
	return model
