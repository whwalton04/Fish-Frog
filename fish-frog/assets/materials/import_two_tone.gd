@tool
extends EditorScenePostImport

const TWO_TONE := preload("res://assets/materials/two_tone.gdshader")
const TRANSLUCENT := preload("res://assets/materials/two_tone_transparent.gdshader")

func _post_import(scene: Node) -> Object:
	var palette: Dictionary[StandardMaterial3D, ShaderMaterial] = {}
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := part.mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var source := mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			if not palette.has(source):
				var ink := ShaderMaterial.new()
				ink.resource_name = source.resource_name
				if source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					ink.shader = TRANSLUCENT
				else:
					ink.shader = TWO_TONE
					ink.set_shader_parameter("use_vertex_palette", source.vertex_color_use_as_albedo)
				ink.set_shader_parameter("base_color", source.albedo_color)
				palette[source] = ink
			mesh.surface_set_material(surface, palette[source])
	return scene
