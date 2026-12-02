extends Node3D

@onready var sheet: MeshInstance3D = $"Island/Terrain/Tarn cascade and estuary"
@onready var camera: Camera3D = $Island/SouthCoast
var island_material: ShaderMaterial

enum Style { ISLAND, PUBLISHED, HANDMADE }
var style := Style.ISLAND
var river_view := false


func _ready() -> void:
	$Island/Bird.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camera.make_current()
	island_material = sheet.material_override
	update_comparison()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB: style = (style + 1) % Style.size()
			KEY_1: river_view = false
			KEY_2: river_view = true
			_: return
		update_comparison()
		get_viewport().set_input_as_handled()


func update_comparison() -> void:
	island_material.set_shader_parameter("use_published_fall", style != Style.HANDMADE)
	var canvas_material: ShaderMaterial = $Island/Water/FallCanvas/Waterfall.material
	canvas_material.set_shader_parameter("rounded_highlights", style == Style.ISLAND)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 60 if river_view else 76
	camera.position = Vector3(-46, 78, 142) if river_view else Vector3(-38, 74, 180)
	camera.look_at(Vector3(-56, 4, 117) if river_view else Vector3(-59, 32, 85))
	var mode: String = ["Island · rounded highlights", "Published shader · BluePhoenix1", "Handmade waterfall"][style]
	$HUD/Mode.text = "%s\nTab  Compare waterfall    1  Waterfall    2  River" % mode
