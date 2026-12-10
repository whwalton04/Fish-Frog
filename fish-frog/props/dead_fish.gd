class_name DeadFish
extends Grabbable
## A fish washed up dead: a prop like any other, for a GrabCrab to carry and
## throw, lying on its side in the clownfish's colours gone pale. A hungry
## animal eats it (see BirdFeeding). Water floats it, belly up or not.

const STRIPES := preload("res://props/dead_fish_stripes.tres")
const TWO_TONE := preload("res://assets/materials/two_tone.gdshader")
const FIN_COLOR := Color("#b48a6c")
const EYE_COLOR := Color("#4a5256")


func _ready() -> void:
	super()
	var fins := ShaderMaterial.new()
	fins.shader = TWO_TONE
	fins.set_shader_parameter(&"base_color", FIN_COLOR)
	var eyes := ShaderMaterial.new()
	eyes.shader = TWO_TONE
	eyes.set_shader_parameter(&"base_color", EYE_COLOR)
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var id := String(part.name).to_lower()
		if id == "01 body":
			part.material_override = STRIPES
		else:
			part.material_override = eyes if "eye" in id else fins
