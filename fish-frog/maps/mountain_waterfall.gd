@tool
extends Node
## The twin peaks waterfall on a placed copy of the mountain (see
## twin-peaks-mountain.glb): animates its tarn and cascade with the published
## waterfall canvas, as twin_peaks_water.gd does on the whole island.
##
## The cascade's shader measures everything in the island's own frame, so the
## mountain can be moved, turned and lowered freely; this keeps the shader's
## frame in step with it.

const WATER := preload("res://maps/twin_peaks_water.tres")

## The placed mountain, whose "Tarn cascade and estuary" this animates.
@export var island: Node3D
## The mountain's size relative to the size it was modelled at: its import
## root_scale (see twin-peaks-mountain.glb's import settings).
@export var world_scale := 0.2

var _stream: ShaderMaterial
var _time := 0.0


func _ready() -> void:
	if island == null:
		return
	var sheet := island.find_child("Tarn cascade and estuary", true, false) as MeshInstance3D
	if sheet == null:
		push_warning("%s: no waterfall under %s" % [name, island.name])
		return
	_stream = WATER.duplicate() as ShaderMaterial
	_stream.set_shader_parameter("world_scale", world_scale)
	_stream.render_priority = 1
	_configure_canvas()
	sheet.material_override = _stream
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.extra_cull_margin = float(_stream.get_shader_parameter("amplitude")) * world_scale
	_follow_island()


func _configure_canvas() -> void:
	var canvas: SubViewport = $FallCanvas
	var material: ShaderMaterial = $FallCanvas/Waterfall.material
	var teal: Color = _stream.get_shader_parameter("deep_color")
	var blue: Color = _stream.get_shader_parameter("offshore_color")
	# Teal at each end, light blue in the middle; the fall meets its pool at
	# 0.89 and the rest of the texture flows downstream.
	var ramp := Gradient.new()
	ramp.interpolation_color_space = Gradient.GRADIENT_COLOR_SPACE_LINEAR_SRGB
	ramp.offsets = PackedFloat32Array([0.0, 0.02, 0.20, 0.70, 0.89, 1.0])
	ramp.colors = PackedColorArray([teal, teal, blue, blue, teal, teal])
	var palette := GradientTexture1D.new()
	palette.gradient = ramp
	material.set_shader_parameter("water_gradient", palette)
	material.set_shader_parameter("foam_color", _stream.get_shader_parameter("foam_color"))
	_stream.set_shader_parameter("reference_fall", canvas.get_texture())
	_stream.set_shader_parameter("use_published_fall", true)


func _follow_island() -> void:
	_stream.set_shader_parameter("island_frame", Projection(island.global_transform.affine_inverse()))


func _process(delta: float) -> void:
	if _stream == null:
		return
	_time += delta
	_stream.set_shader_parameter("wave_time", _time)
	# The mountain may be dragged about in the editor.
	_follow_island()
