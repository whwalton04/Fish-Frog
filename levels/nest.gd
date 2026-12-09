class_name Nest
extends Area3D
## The nest: a dip in the sand with a little mound around it. Drop an egg in
## and it gets buried (TurtleEgg.bury()) and egg_buried fires. The soft light
## over it is so you can find it from anywhere on the beach.

signal egg_buried(egg: TurtleEgg)

## Of the hollow, out to the top of the mound (m).
@export_range(0.1, 3.0, 0.01) var radius := 0.45
## An egg slower than this counts as resting (m/s).
@export_range(0.01, 2.0, 0.01) var rest_speed := 0.4
@export var sand_color := Color(0.86, 0.74, 0.52)
@export var beacon_color := Color(0.55, 0.9, 0.75, 0.16)

var buried: Array[TurtleEgg] = []

var _puff: CPUParticles3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitorable = false
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = radius
	shape.shape.height = 0.6
	add_child(shape)

	var sand := StandardMaterial3D.new()
	sand.albedo_color = sand_color
	sand.roughness = 1.0
	var mound := TorusMesh.new()
	mound.inner_radius = radius * 0.7
	mound.outer_radius = radius
	mound.rings = 32
	mound.ring_segments = 8
	mound.material = sand
	var mound_mi := _add_mesh(mound, Transform3D(Basis().scaled(Vector3(1.0, 0.5, 1.0)), Vector3.ZERO))
	mound_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var hollow_mat := sand.duplicate() as StandardMaterial3D
	hollow_mat.albedo_color = sand_color.darkened(0.25)
	var hollow := CylinderMesh.new()
	hollow.top_radius = radius * 0.75
	hollow.bottom_radius = radius * 0.75
	hollow.height = 0.01
	hollow.radial_segments = 32
	hollow.rings = 1
	hollow.material = hollow_mat
	_add_mesh(hollow, Transform3D(Basis(), Vector3.UP * 0.005))

	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.cull_mode = BaseMaterial3D.CULL_DISABLED
	light.albedo_color = beacon_color
	var column := CylinderMesh.new()
	column.top_radius = radius * 0.1
	column.bottom_radius = radius * 0.6
	column.height = 6.0
	column.radial_segments = 16
	column.rings = 1
	column.cap_top = false
	column.cap_bottom = false
	column.material = light
	var column_mi := _add_mesh(column, Transform3D(Basis(), Vector3.UP * 3.0))
	column_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_puff = _make_puff(sand_color)
	add_child(_puff)


func _physics_process(_delta: float) -> void:
	for body in get_overlapping_bodies():
		var egg := body as TurtleEgg
		if egg and not egg.buried and not is_instance_valid(egg.carrier) \
				and egg.linear_velocity.length() < rest_speed:
			var spot := _next_spot()
			egg.bury(spot)
			_puff.global_position = spot
			_puff.restart()
			buried.append(egg)
			egg_buried.emit(egg)


## Where the next egg goes: the first in the middle, the rest round it.
func _next_spot() -> Vector3:
	var i := buried.size()
	if i == 0:
		return global_position
	var angle := TAU * (i - 1) / 6.0
	return global_position + Vector3(cos(angle), 0.0, sin(angle)) * radius * 0.4


func _add_mesh(mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = at
	add_child(mi)
	return mi


## Sand kicked up when an egg goes in.
func _make_puff(color: Color) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.1)
	mat.roughness = 1.0
	var grain := SphereMesh.new()
	grain.radius = 0.012
	grain.height = 0.024
	grain.radial_segments = 6
	grain.rings = 3
	grain.material = mat
	var p := CPUParticles3D.new()
	p.mesh = grain
	p.emitting = false
	p.one_shot = true
	p.amount = 24
	p.lifetime = 0.8
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.3
	p.gravity = Vector3(0, -4.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	return p
