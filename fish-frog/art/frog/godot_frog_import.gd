@tool
extends EditorScenePostImport
## Set this file as the GLB's Import Script, then Reimport.
## Godot 4.7.2 retained COLOR_0 but did not enable it on the skin material.
func _post_import(scene: Node) -> Object:
    for node in scene.find_children("*", "MeshInstance3D", true, false):
        for surface in range(node.mesh.get_surface_count()):
            var colors = node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
            var material = node.mesh.surface_get_material(surface)
            if colors != null and colors.size() > 0 and material is StandardMaterial3D:
                material.vertex_color_use_as_albedo = true
    return scene
