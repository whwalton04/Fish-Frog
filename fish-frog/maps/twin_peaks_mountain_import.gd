@tool
extends EditorScenePostImport
## Import script for art/maps/twin-peaks-mountain.glb: dresses the mountain in
## the main scene's Terrain3D textures (see terrain_surface.gdshader).
##
## Rock and grass arrive on their own glTF materials ("Island Rock", "Island
## Grass"), which the .import file maps to the twin peaks stone and grass
## materials. Snow, tree foliage, trunks and the crater pond all share one glTF
## material ("Surface palette"), so the snow and foliage are picked out here by
## node name. Trunks and the pond keep the two-tone palette.

const SNOW := preload("res://maps/twin_peaks_mountain_snow.tres")
const FOLIAGE := preload("res://maps/twin_peaks_mountain_foliage.tres")


func _post_import(scene: Node) -> Object:
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var material := _material_for(String(part.name))
		if material == null or part.mesh == null:
			continue
		for surface in part.mesh.get_surface_count():
			part.mesh.surface_set_material(surface, material)
	return scene


func _material_for(node_name: String) -> Material:
	if node_name == "Crater walls":
		var slate := ShaderMaterial.new()
		slate.shader = preload("res://maps/crater_wall_slate.gdshader")
		return slate
	if node_name.contains("snow"):  # Summit snow, Crater lining snow
		return SNOW
	if node_name.contains("| Foliage"):  # "01 - Stepped canopy | Foliage_003"
		return FOLIAGE
	return null
