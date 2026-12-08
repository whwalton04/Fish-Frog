@tool
class_name WaterHole
extends Node3D
## A patch where the scene's Water isn't: its surface isn't drawn over it and
## nothing floats in it, as under a cave's roof or in a basin below sea level.
##
## The hole is a column straight up and down through the water, its outline a
## circle or rectangle size across in this node's X and Z (scaled with it),
## turned with it about Y. Its height doesn't matter. Paint holes with the
## "Hole" button in the 3D toolbar, or add this node anywhere in a scene.

enum Shape { CIRCLE, BOX }

const GROUP := &"water_holes"
const OUTLINE_SEGMENTS := 48

## Outline of the hole across the water.
@export var shape := Shape.CIRCLE:
	set(value):
		shape = value
		_update_outline()
## Size of the hole across, along this node's X and Z (m, before scaling).
@export var size := Vector2(4.0, 4.0):
	set(value):
		size = value.max(Vector2(0.01, 0.01))
		_update_outline()

var _outline: MeshInstance3D


func _enter_tree() -> void:
	add_to_group(GROUP)
	set_notify_transform(true)


func _exit_tree() -> void:
	remove_from_group(GROUP)


func _ready() -> void:
	if Engine.is_editor_hint():
		_outline = MeshInstance3D.new()
		_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_outline, false, INTERNAL_MODE_BACK)
		_update_outline()


## Whether a point is over or under the hole (its height is ignored).
func contains(point: Vector3) -> bool:
	var place := shader_place()
	var shape_data := shader_shape()
	var d := Vector2(point.x, point.z) - Vector2(place.x, place.y)
	var axis := Vector2(place.z, place.w)
	var local := Vector2(d.dot(axis), d.dot(Vector2(-axis.y, axis.x))) / Vector2(shape_data.x, shape_data.y)
	if shape_data.z > 0.5:
		return local.length_squared() <= 1.0
	return absf(local.x) <= 1.0 and absf(local.y) <= 1.0


## Centre across the water (x, z) and the hole's X axis across it (z, w),
## for the water's shader.
func shader_place() -> Vector4:
	var xform := _xform()
	var axis := Vector2(xform.basis.x.x, xform.basis.x.z)
	var stretch := axis.length()
	axis = axis / stretch if stretch > 1e-6 else Vector2.RIGHT
	return Vector4(xform.origin.x, xform.origin.z, axis.x, axis.y)


## Half its size along its X and Z (m, scaled) and 1 for a circle or 0 for a
## box, for the water's shader.
func shader_shape() -> Vector4:
	var basis := _xform().basis
	var half_x := size.x * 0.5 * Vector2(basis.x.x, basis.x.z).length()
	var half_z := size.y * 0.5 * Vector2(basis.z.x, basis.z.z).length()
	return Vector4(maxf(half_x, 0.005), maxf(half_z, 0.005), 1.0 if shape == Shape.CIRCLE else 0.0, 0.0)


func _xform() -> Transform3D:
	return global_transform if is_inside_tree() else transform


## A line round the hole, seen only in the editor, so it can be found.
func _update_outline() -> void:
	if not _outline:
		return
	var lines := PackedVector3Array()
	var half := size * 0.5
	if shape == Shape.CIRCLE:
		for i in OUTLINE_SEGMENTS:
			for k: int in [i, i + 1]:
				var angle := TAU * k / OUTLINE_SEGMENTS
				lines.append(Vector3(cos(angle) * half.x, 0.0, sin(angle) * half.y))
	else:
		var corners := [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y),
				Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y)]
		for i in 4:
			lines.append(corners[i])
			lines.append(corners[(i + 1) % 4])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.albedo_color = Color(1.0, 0.45, 0.3)
	mesh.surface_set_material(0, material)
	_outline.mesh = mesh
