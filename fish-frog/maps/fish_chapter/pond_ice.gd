extends IcePatch

var footprint: TriangleMesh

func _ready() -> void:
	super()
	steer_deg = 0.0
	freeboard = 0.065
	_shape.disabled = true
	_mesh.hide()
	var ribbon: MeshInstance3D = $Ribbon.find_children("*", "MeshInstance3D", true, false)[0]
	var collision := CollisionShape3D.new()
	collision.shape = ribbon.mesh.create_trimesh_shape()
	add_child(collision)
	footprint = ribbon.mesh.generate_triangle_mesh()

func contains_point(point: Vector3) -> bool:
	var local := to_local(point)
	return not footprint.intersect_ray(Vector3(local.x, 1.0, local.z), Vector3.DOWN).is_empty()
