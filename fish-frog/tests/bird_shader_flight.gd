extends Node3D

const TWO_TONE := preload("res://assets/materials/two_tone.gdshader")


func _ready() -> void:
	get_window().title = "Fish Frog - Bird Flight Test"
	var grass := _paint(Color("#9cb68b"))
	var sandstone := _paint(Color("#cfb795"))
	for block: CSGBox3D in find_children("*", "CSGBox3D", true, false):
		block.material = grass if block == $CSGBox3D2 else sandstone


func _paint(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TWO_TONE
	material.set_shader_parameter("base_color", color)
	return material
