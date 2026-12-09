@tool
extends Area3D
## Pages-demo tide and buoyancy, sampled on the island's authored water surfaces.

const WATER := preload("res://maps/twin_peaks_water.tres")
## The island's size relative to the size it was modelled at: its model is
## imported at this root_scale (see twin-peaks.glb's import settings).
const WORLD_SCALE := 0.2
## The tide's height, in the world.
const AMPLITUDE := 0.3 * WORLD_SCALE
const PERIOD := 6.0
const BUOYANCY := 2.0
const LINEAR_DRAG := 2.0
const ANGULAR_DRAG := 2.0

var _sea: ShaderMaterial
var _stream: ShaderMaterial
var _sheet: MeshInstance3D
var _channel: TriangleMesh
var _bounds := {}
var _time := 0.0


func _ready() -> void:
	var terrain := get_node("../Terrain")
	_sea = WATER.duplicate() as ShaderMaterial
	_sea.set_shader_parameter("world_scale", WORLD_SCALE)
	_sea.set_shader_parameter("watercourse", false)
	_stream = WATER.duplicate() as ShaderMaterial
	_stream.set_shader_parameter("world_scale", WORLD_SCALE)
	_stream.render_priority = 1
	_configure_waterfall()
	_sheet = terrain.get_node("Tarn cascade and estuary")
	terrain.get_node("Sea level").set_instance_shader_parameter(&"ocean_surface", true)
	for surface: MeshInstance3D in [terrain.get_node("Sea level"), terrain.get_node("Crater pond"), _sheet]:
		surface.material_override = _stream if surface == _sheet else _sea
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surface.extra_cull_margin = AMPLITUDE


func _configure_waterfall() -> void:
	var canvas: SubViewport = $FallCanvas
	var material: ShaderMaterial = $FallCanvas/Waterfall.material
	var teal: Color = _sea.get_shader_parameter("deep_color")
	var blue: Color = _sea.get_shader_parameter("offshore_color")
	# Blend over roughly 13 m at each end, leaving a light-blue middle.
	var ramp := Gradient.new()
	ramp.interpolation_color_space = Gradient.GRADIENT_COLOR_SPACE_LINEAR_SRGB
	# The fall meets the pool at 0.89. The last part of the texture flows downstream.
	ramp.offsets = PackedFloat32Array([0.0, 0.02, 0.20, 0.70, 0.89, 1.0])
	ramp.colors = PackedColorArray([teal, teal, blue, blue, teal, teal])
	var palette := GradientTexture1D.new()
	palette.gradient = ramp
	material.set_shader_parameter("water_gradient", palette)
	material.set_shader_parameter("foam_color", _sea.get_shader_parameter("foam_color"))
	_stream.set_shader_parameter("reference_fall", canvas.get_texture())
	_stream.set_shader_parameter("use_published_fall", true)


func _physics_process(delta: float) -> void:
	_time += delta
	_sea.set_shader_parameter("wave_time", _time)
	_stream.set_shader_parameter("wave_time", _time)
	if Engine.is_editor_hint():
		return
	for body in get_overlapping_bodies():
		if body is RigidBody3D and not body.freeze:
			_float(body)


func height_at(pos: Vector3) -> float:
	var local := _sheet.to_local(pos)
	var box := _sheet.get_aabb()
	var level := global_position.y
	if local.x >= box.position.x and local.x <= box.end.x and local.z >= box.position.z and local.z <= box.end.z:
		if not _channel:
			_channel = _sheet.mesh.generate_triangle_mesh()
		var hit := _channel.intersect_ray(Vector3(local.x, box.end.y+1.0, local.z), Vector3.DOWN)
		if not hit.is_empty():
			level = maxf(level, _sheet.to_global(hit.position).y)
	return level + AMPLITUDE * sin(TAU * _time / PERIOD)


func _float(body: RigidBody3D) -> void:
	var box: AABB = _bounds.get(body, AABB())
	if not _bounds.has(body):
		box = _local_bounds(body)
		_bounds[body] = box
		body.tree_exiting.connect(func(): _bounds.erase(body), CONNECT_ONE_SHOT)
	if not box.has_volume():
		return
	var xform := body.global_transform
	var center := xform * box.get_center()
	var weight := body.mass * body.get_gravity().length()
	var buoyant: bool = not body.has_method("floats") or body.call("floats")
	var under := 0.0
	for i in 8:
		# Each corner stands for the slice of the body between it and the
		# centre, so a body resting just clear of the surface, such as on a
		# floe, isn't touched.
		var corner := xform * box.get_endpoint(i)
		var level := height_at(corner)
		var low := minf(corner.y, center.y)
		var high := maxf(corner.y, center.y)
		var share := 0.0
		if high - low > 1e-4:
			share = clampf((level - low) / (high - low), 0.0, 1.0)
		elif level > corner.y:
			share = 1.0
		if share > 0.0 and buoyant:
			body.apply_force(Vector3.UP * BUOYANCY * weight * share / 8.0, corner - body.global_position)
		under += share / 8.0
	if under > 0.0:
		if body is Bird:
			body.touch_water()
		body.apply_central_force(-body.linear_velocity * LINEAR_DRAG * body.mass * under)
		var radius_sq := box.size.length_squared() * 0.25
		body.apply_torque(-body.angular_velocity * ANGULAR_DRAG * body.mass * radius_sq * under)


func _local_bounds(body: RigidBody3D) -> AABB:
	var box := AABB()
	var first := true
	for owner_id in body.get_shape_owners():
		var shape_xform := body.shape_owner_get_transform(owner_id)
		for i in body.shape_owner_get_shape_count(owner_id):
			var shape_box: AABB = shape_xform * body.shape_owner_get_shape(owner_id, i).get_debug_mesh().get_aabb()
			box = shape_box if first else box.merge(shape_box)
			first = false
	return box
