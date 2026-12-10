@tool
class_name Trampoline
extends Node3D
## A round trampoline: padded frame on short legs, with a springy mat. An
## animal, or a prop, that falls onto the mat is thrown back up as high as
## it fell from, the first time; each bounce after takes it only `keep` of
## the height it fell, so it bounces lower and lower until, too low to
## bother, it settles on the mat. (How far it fell is the highest it has
## been over the trampoline since it last bounced, or, for something that
## came in from the side, worked out from how fast it lands; the speed to go
## back up that high allows for what slows it in the air, its damping.) One that
## walks on, falling nowhere, gets a first hop of first_hop_height. Leaving
## the mat starts it afresh. A crab is thrown with the crabs riding it. An
## animal the player steers is carried the way it's steered, steer_speed
## across the ground, so holding a direction hops it off; one left alone
## bounces on the spot.
##
## Place it like any prop (props/trampoline.tscn). Resize it with radius
## and height in the inspector, or with the scale gizmo: the scale is folded
## into radius and height when the drag ends (one undo step), so the
## collision keeps a plain shape. "Drop onto ground" stands it on whatever
## is under it, as a Flag does.

## Of the mat, across (m). A crab is about 0.15 m across.
@export_range(0.1, 5.0, 0.01, "or_greater") var radius := 0.35:
	set(value):
		radius = maxf(value, 0.05)
		_rebuild()
## Of the mat over the ground (m).
@export_range(0.02, 2.0, 0.01, "or_greater") var height := 0.06:
	set(value):
		height = maxf(value, 0.01)
		_rebuild()
## How much of the height it fell something goes back up on each bounce
## after the first (which goes back up all of it).
@export_range(0.0, 1.0, 0.01) var keep := 0.65
## How high it throws something that walks on, or lands too softly to go
## that high (m).
@export_range(0.0, 2.0, 0.01) var first_hop_height := 0.15
## A bounce lower than this (m) isn't made: what's on the mat settles there.
@export_range(0.0, 1.0, 0.01) var settle_height := 0.04
## How fast it carries a steered animal the way it's steered (m/s).
@export_range(0.0, 5.0, 0.05) var steer_speed := 1.0
## How much of what lands on it's own speed across the ground it keeps.
@export_range(0.0, 1.0, 0.05) var carry := 0.5
@export var mat_color := Color(0.16, 0.17, 0.2):
	set(value):
		mat_color = value
		_paint()
@export var pad_color := Color(0.2, 0.55, 0.85):
	set(value):
		pad_color = value
		_paint()
## Editor only: moves it down (or up) onto the ground beneath it.
@export_tool_button("Drop onto ground") var drop_onto_ground := _drop_onto_ground

## Emitted for each thing it throws up.
signal bounced(body: Node3D)

const TWO_TONE := preload("res://assets/materials/two_tone.gdshader")
## Who it throws: animals (2) and props (3).
const BOUNCE_MASK := 0b110
## Rising faster than this (m/s), something isn't thrown again.
const RISING := 0.5
## How high over the mat it watches what falls, for how far it fell (m).
const WATCH_HEIGHT := 30.0
## Seconds before it throws the same thing again.
const COOLDOWN := 0.2
const LEGS := 6
# Of the padding round the mat, × radius.
const PAD := 0.14

var _body: StaticBody3D
var _shape: CollisionShape3D
var _area: Area3D
var _area_shape: CollisionShape3D
var _column: Area3D
var _column_shape: CollisionShape3D
var _mat: MeshInstance3D
var _pad: MeshInstance3D
var _legs: Array[MeshInstance3D] = []
var _mat_paint: ShaderMaterial
var _pad_paint: ShaderMaterial
var _leg_paint: ShaderMaterial
var _squash: Tween
# Body -> seconds before it can be thrown again.
var _cooling := {}
# Body -> how many times it has bounced since it came onto the mat, or -1
# once it has settled there.
var _bounces := {}
# Body -> the highest it has been over the trampoline since it last bounced.
var _apex := {}
var _terrain: Node
# The scale last seen in the editor, and for how long it has held.
var _last_scale := Vector3.ONE
var _scale_held := 0.0


func _ready() -> void:
	_mat_paint = _paint_of(mat_color)
	_pad_paint = _paint_of(pad_color)
	_leg_paint = _paint_of(Color(0.35, 0.36, 0.38))
	_body = StaticBody3D.new()
	add_child(_body)
	_shape = CollisionShape3D.new()
	_shape.shape = CylinderShape3D.new()
	_body.add_child(_shape)
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = BOUNCE_MASK
	_area.monitorable = false
	add_child(_area)
	_area_shape = CollisionShape3D.new()
	_area_shape.shape = CylinderShape3D.new()
	_area.add_child(_area_shape)
	_column = Area3D.new()
	_column.collision_layer = 0
	_column.collision_mask = BOUNCE_MASK
	_column.monitorable = false
	add_child(_column)
	_column_shape = CollisionShape3D.new()
	_column_shape.shape = CylinderShape3D.new()
	_column.add_child(_column_shape)
	_mat = MeshInstance3D.new()
	_mat.mesh = CylinderMesh.new()
	add_child(_mat)
	_pad = MeshInstance3D.new()
	_pad.mesh = TorusMesh.new()
	add_child(_pad)
	for i in LEGS:
		var leg := MeshInstance3D.new()
		leg.mesh = CylinderMesh.new()
		add_child(leg)
		_legs.append(leg)
	_paint()
	if Engine.is_editor_hint():
		set_process(true)
	else:
		_fold_scale(false)
		set_process(false)
	_rebuild()


## Lays out the mat, frame, legs and shapes for radius and height.
func _rebuild() -> void:
	if not is_instance_valid(_mat):
		return
	var pad := radius * PAD
	var outer := radius + pad
	# The body stands from the ground to the top of the padding, so walking
	# animals step up onto it rather than through its legs.
	var cylinder := _shape.shape as CylinderShape3D
	cylinder.radius = outer
	cylinder.height = height
	_shape.position = Vector3.UP * height * 0.5
	# Just over the mat, where it catches whatever is on it.
	var catch := _area_shape.shape as CylinderShape3D
	catch.radius = radius
	catch.height = 0.12 + radius * 0.2
	_area_shape.position = Vector3.UP * (height + catch.height * 0.5 - 0.02)
	var column := _column_shape.shape as CylinderShape3D
	column.radius = outer
	column.height = WATCH_HEIGHT
	_column_shape.position = Vector3.UP * (height + WATCH_HEIGHT * 0.5)
	var mat := _mat.mesh as CylinderMesh
	mat.top_radius = radius
	mat.bottom_radius = radius
	mat.height = pad * 0.25
	mat.radial_segments = 40
	mat.rings = 1
	_mat.position = Vector3.UP * (height - mat.height * 0.5)
	var torus := _pad.mesh as TorusMesh
	torus.inner_radius = radius - pad * 0.2
	torus.outer_radius = outer
	torus.rings = 40
	torus.ring_segments = 10
	_pad.position = Vector3.UP * height
	_pad.scale = Vector3(1.0, 0.7, 1.0)
	for i in _legs.size():
		var leg := _legs[i]
		var tube := leg.mesh as CylinderMesh
		tube.top_radius = pad * 0.18
		tube.bottom_radius = pad * 0.18
		tube.height = height
		tube.radial_segments = 8
		tube.rings = 1
		var angle := TAU * i / _legs.size()
		leg.position = Vector3(cos(angle), 0.0, sin(angle)) * (radius + pad * 0.4) + Vector3.UP * height * 0.5


func _paint() -> void:
	if _mat_paint:
		_mat_paint.set_shader_parameter(&"base_color", mat_color)
		_pad_paint.set_shader_parameter(&"base_color", pad_color)
	if is_instance_valid(_mat):
		_mat.material_override = _mat_paint
		_pad.material_override = _pad_paint
		for leg in _legs:
			leg.material_override = _leg_paint


func _paint_of(color: Color) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = TWO_TONE
	paint.set_shader_parameter(&"base_color", color)
	return paint


# In the editor, the scale gizmo's scale goes into radius and height once
# the drag is over: the mouse let go, and the scale still for a moment.
func _process(delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	var size := transform.basis.get_scale()
	if not size.is_equal_approx(_last_scale):
		_last_scale = size
		_scale_held = 0.0
		return
	_scale_held += delta
	if _scale_held > 0.25 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_fold_scale(true)


## Takes any scale off the transform and into radius (the wider of x and z)
## and height, keeping where it stands and which way it faces; with
## `undoable` as one step of the editor's undo.
func _fold_scale(undoable: bool) -> void:
	var size := transform.basis.get_scale()
	if size.is_equal_approx(Vector3.ONE):
		return
	var new_radius := radius * maxf(absf(size.x), absf(size.z))
	var new_height := height * absf(size.y)
	var unscaled := Transform3D(transform.basis.orthonormalized(), transform.origin)
	if not undoable:
		transform = unscaled
		radius = new_radius
		height = new_height
		return
	# Looked up by name: the EditorInterface class is missing from exported games.
	var undo: Object = Engine.get_singleton("EditorInterface").get_editor_undo_redo()
	undo.create_action("Resize %s" % name)
	undo.add_do_property(self, "transform", unscaled)
	undo.add_do_property(self, "radius", new_radius)
	undo.add_do_property(self, "height", new_height)
	undo.add_undo_property(self, "transform", transform)
	undo.add_undo_property(self, "radius", radius)
	undo.add_undo_property(self, "height", height)
	undo.commit_action()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not is_instance_valid(_area):
		return
	for body in _cooling.keys():
		_cooling[body] -= delta
		if _cooling[body] <= 0.0 or not is_instance_valid(body):
			_cooling.erase(body)
	# Off the mat, it starts afresh next time.
	var reach := radius * (1.0 + PAD) + 0.1
	for body in _bounces.keys():
		if not is_instance_valid(body) or Vector2(body.global_position.x - global_position.x,
				body.global_position.z - global_position.z).length() > reach:
			_bounces.erase(body)
	var over := _column.get_overlapping_bodies()
	for body in _apex.keys():
		if body not in over:
			_apex.erase(body)
	for body in over:
		_apex[body] = maxf(_apex.get(body, -INF), body.global_position.y)
	for body in _area.get_overlapping_bodies():
		if not _cooling.has(body) and _bounces.get(body, 0) >= 0 and _can_throw(body):
			throw(body)


func _can_throw(body: Node3D) -> bool:
	if body is RigidBody3D:
		# A rider goes up with the crab it rides.
		if body.freeze or (&"mount" in body and is_instance_valid(body.get(&"mount"))):
			return false
		if &"carrier" in body and is_instance_valid(body.get(&"carrier")):
			return false
		return body.linear_velocity.y < RISING
	if body is CharacterBody3D:
		return body.velocity.y < RISING
	return false


## Throws `body`, with anything riding it, back up: as fast as it came down
## the first time, `keep` of that after, or, too soft a bounce, not at all
## (it settles).
func throw(body: Node3D) -> void:
	var g: float = body.get_gravity().length() if body is PhysicsBody3D else 9.8
	if body is RigidBody3D:
		g *= body.gravity_scale
	if g <= 0.0:
		g = 9.8
	var landing: Vector3 = body.linear_velocity if body is RigidBody3D else body.velocity
	var thrown: Array = body.get_stacked() if body.has_method(&"get_stacked") else [body]
	var count: int = _bounces.get(body, 0)
	var damp := _damp_of(body)
	var rise := _fall_height(maxf(-landing.y, 0.0), g, damp)
	if _apex.has(body):
		rise = maxf(rise, _apex[body] - body.global_position.y)
	if count == 0:
		rise = maxf(rise, first_hop_height)
	else:
		rise *= keep
	if rise < settle_height:
		for each in thrown:
			_bounces[each] = -1
		return
	var up := _launch_speed(rise, g, damp)
	var across := Vector3(landing.x, 0.0, landing.z) * carry
	if &"move_direction" in body:
		var steer: Vector3 = body.get(&"move_direction")
		across += Vector3(steer.x, 0.0, steer.z).limit_length(1.0) * steer_speed
	var velocity := across + Vector3.UP * up
	for each in thrown:
		_bounces[each] = count + 1
		_apex[each] = each.global_position.y
		if each is RigidBody3D:
			each.linear_velocity = velocity
			each.angular_velocity = Vector3.ZERO
		elif each is CharacterBody3D:
			each.velocity = velocity
		_cooling[each] = COOLDOWN
	_bounce_mat()
	bounced.emit(body)


## How much `body` is slowed in the air (1/s): its linear damping, with the
## project's default added unless it replaces it.
func _damp_of(body: Node3D) -> float:
	if not body is RigidBody3D:
		return 0.0
	var damp: float = body.linear_damp
	if body.linear_damp_mode == RigidBody3D.DAMP_MODE_COMBINE:
		damp += ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1)
	return maxf(damp, 0.0)


## How far something fell from rest to be going `speed` (m/s), under gravity
## `g` and damping `damp`.
static func _fall_height(speed: float, g: float, damp: float) -> float:
	if damp < 1e-4:
		return speed * speed / (2.0 * g)
	# Falling, v = g/d (1 - e^(-dt)); so t, then the distance covered.
	var x := minf(damp * speed / g, 0.999)
	var t := -log(1.0 - x) / damp
	return (g * t - speed) / damp


## How fast to throw something up for it to rise `rise` (m), under gravity
## `g` and damping `damp`.
static func _launch_speed(rise: float, g: float, damp: float) -> float:
	var speed := sqrt(2.0 * g * maxf(rise, 0.0))
	if damp < 1e-4 or rise <= 0.0:
		return speed
	# Rising from u, it climbs u/d - g/d² ln(1 + du/g): solve for u.
	for i in 8:
		var k := 1.0 + damp * speed / g
		var f := speed / damp - g / (damp * damp) * log(k) - rise
		var slope := (speed / g) / k
		if slope <= 1e-6:
			break
		speed -= f / slope
	return speed


# The mat gives under the landing and springs back.
func _bounce_mat() -> void:
	if _squash:
		_squash.kill()
	var rest := Vector3.UP * (height - (_mat.mesh as CylinderMesh).height * 0.5)
	_mat.position = rest + Vector3.DOWN * radius * 0.12
	_squash = create_tween()
	_squash.tween_property(_mat, "position", rest, 0.45) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## The terrain's height under it, or NAN off the terrain or with none.
func _terrain_height() -> float:
	if not is_instance_valid(_terrain):
		_terrain = null
		var top := get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
		if top:
			var found := top.find_children("*", "Terrain3D", true, false)
			if not found.is_empty():
				_terrain = found[0]
	if not _terrain or not _terrain.get("data"):
		return NAN
	return _terrain.data.get_height(global_position)


## The ground under it: the first collider below a point a little above it
## (the mountain, rocks), or the terrain, whichever is higher. Not itself.
func _ground_height() -> float:
	var ground := _terrain_height()
	var from := Vector3(global_position.x, maxf(global_position.y, 0.0 if is_nan(ground) else ground) + 2.0, global_position.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0)
	if is_instance_valid(_body):
		query.exclude = [_body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		ground = hit.position.y if is_nan(ground) else maxf(ground, hit.position.y)
	return ground


func _drop_onto_ground() -> void:
	var ground := _ground_height()
	if is_nan(ground):
		push_warning("%s: no ground found under the trampoline." % name)
		return
	var to := Vector3(global_position.x, ground, global_position.z)
	if not Engine.is_editor_hint():
		global_position = to
		return
	var undo: Object = Engine.get_singleton("EditorInterface").get_editor_undo_redo()
	undo.create_action("Drop %s onto ground" % name)
	undo.add_do_property(self, "global_position", to)
	undo.add_undo_property(self, "global_position", global_position)
	undo.commit_action()
