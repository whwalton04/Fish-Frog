extends Node3D

const INK := preload("res://assets/materials/two_tone.gdshader")
const PALETTE := {
	"kelp_thicket": Color("#54866a"), "kelp_tower": Color("#397f77"),
	"scallop_valve": Color("#ebb790"), "sea_star": Color("#e98b67"),
	"split_boulder": Color("#496772"), "strata_ledge": Color("#739497"),
}

func _ready() -> void:
	var paints := {}
	for family: String in PALETTE:
		var paint := ShaderMaterial.new()
		paint.shader = INK
		paint.set_shader_parameter("base_color", PALETTE[family])
		paints[family] = paint
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for family: String in paints:
			if String(part.name).begins_with(family) or String(part.get_parent().name).begins_with(family):
				part.material_override = paints[family]
				if family in ["split_boulder", "strata_ledge"]:
					part.create_trimesh_collision()
				break
