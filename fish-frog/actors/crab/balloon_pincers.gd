class_name BalloonPincers
extends Node3D
## A pair of claws floating over the crab like balloons on strings. Purely
## visual: each claw's wrist is a point springing toward its spot over the
## shell, held back by the air as the crab moves so it trails behind. Its
## string runs straight on from the claw, like an arm, and can swing at most
## max_swing from rest; the claw turns with it. Claws and strings share the
## shell's material.
##
## Its two children are the claws, right then left; the left one is drawn
## mirrored. Settings are for the right side, at size 1, in the crab's frame
## (-Z forward); the left mirrors them. A child of the crab, so the crab's
## `size` scales them all.

## Where each string is tied on the shell (m): on its side, toward the
## front, where a real crab's arm would be.
@export var anchor := Vector3(0.12, 0.012, -0.085)
## Length of each string (m). It leaves the shell along the claw's own axis,
## so string and claw make one straight line at rest. Floats are upright
## however the crab tilts, and face where it's heading.
@export_range(0.0, 1.0, 0.001) var string_length := 0.107
## Scale of the claw model.
@export_range(0.1, 2.0, 0.01) var claw_scale := 0.55
## How far the claw is raised from pointing straight ahead (degrees).
@export_range(-90.0, 90.0, 0.5) var rest_pitch := 50.0
## How far the claw is turned in toward the middle (degrees); negative
## turns it out.
@export_range(-90.0, 90.0, 0.5) var rest_turn_in := -12.0

@export_group("Float")
## How quickly a claw springs back to its spot, in bounces per second.
@export_range(0.2, 6.0, 0.05) var float_hz := 1.4
## Damping of that spring, 1 settling without overshoot.
@export_range(0.05, 2.0, 0.01) var float_damping := 0.45
## How much the air holds a claw back from the crab's own motion: 0 none,
## 1 as if nothing pulled it along but its string.
@export_range(0.0, 1.0, 0.01) var drag := 0.35
## The furthest a string swings from its rest direction (degrees).
@export_range(0.0, 90.0, 0.5) var max_swing := 35.0
## Further from its spot than this (m), a claw jumps straight there, as
## when the crab is put somewhere new.
@export_range(0.1, 5.0, 0.1) var snap_distance := 0.6
## Radius of each string (m), about half the crab's legs.
@export_range(0.0005, 0.05, 0.0005) var string_radius := 0.006

var _claws: Array[Node3D] = []
var _pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _anchor_prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _started := false
## A point between the claws while tugging an animal free.
var tug_target: Node3D
## World-space wind load on the two spring-suspended claws.
var wind_acceleration := Vector3.ZERO
var _strings: Array[MeshInstance3D] = []


func _ready() -> void:
	# The claws match the shell, single-sided: the model's own material is
	# double-sided, which lights the mirrored claw back to front.
	var shell: Material = null
	var carapace := get_parent().get_node_or_null("Carapace") as MeshInstance3D
	if carapace and carapace.mesh:
		shell = carapace.mesh.surface_get_material(0)
	for child in get_children():
		if child is Node3D:
			var claw := child as Node3D
			claw.top_level = true
			if shell:
				for part: MeshInstance3D in claw.find_children("*", "MeshInstance3D", true, false):
					part.material_override = shell
			_claws.append(claw)
	# A unit-high tube, stretched between tie and wrist each tick.
	var tube := CylinderMesh.new()
	tube.height = 1.0
	tube.top_radius = string_radius
	tube.bottom_radius = string_radius
	tube.radial_segments = 8
	tube.rings = 1
	tube.material = shell
	for i in _claws.size():
		var string := MeshInstance3D.new()
		string.name = "String%d" % i
		string.mesh = tube
		string.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		string.top_level = true
		add_child(string)
		_strings.append(string)


func _physics_process(delta: float) -> void:
	var frame := global_transform
	var size := frame.basis.get_scale().x
	var heading := _heading_basis(frame.basis)
	for i in mini(_claws.size(), 2):
		var side := 1.0 if i == 0 else -1.0
		var mirror := Vector3(side, 1.0, 1.0)
		var tie := frame * (anchor * mirror)
		var pose := Basis.from_euler(Vector3(deg_to_rad(rest_pitch), side * deg_to_rad(rest_turn_in), 0.0))
		# The claw's long axis is its model's -Z.
		var rest := heading * (pose * Vector3.FORWARD) * string_length * size
		var target := tie + rest
		if is_instance_valid(tug_target):
			var grip := tug_target.global_position + heading.x * side * 0.045 * size
			rest = (grip - tie).limit_length(0.30 * size)
			target = tie + rest
		var tie_vel := (tie - _anchor_prev[i]) / delta if _started else Vector3.ZERO
		_anchor_prev[i] = tie
		if not _started or _pos[i].distance_to(target) > snap_distance * size:
			_pos[i] = target
			_vel[i] = tie_vel
		else:
			var omega := TAU * float_hz
			var air_vel := _vel[i] - tie_vel * (1.0 - drag)
			_vel[i] += (omega * omega * (target - _pos[i]) - 2.0 * float_damping * omega * air_vel + wind_acceleration) * delta
			var next := _keep_on_string(_pos[i] + _vel[i] * delta, tie, rest)
			_vel[i] = (next - _pos[i]) / delta
			_pos[i] = next
		var swing := Basis(Quaternion(rest.normalized(), (_pos[i] - tie).normalized()))
		var claw_basis := swing * heading * pose * Basis.from_scale(mirror * claw_scale * size)
		_claws[i].global_transform = Transform3D(claw_basis, _pos[i])
		var span := _pos[i] - tie
		var stretch := Basis.from_scale(Vector3(size, span.length(), size))
		_strings[i].global_transform = Transform3D(
				Basis(Quaternion(Vector3.UP, span.normalized())) * stretch, tie + span * 0.5)
	_started = true


## Holds a wrist within max_swing of its rest direction from the tie, and
## about a string's length from it.
func _keep_on_string(point: Vector3, tie: Vector3, rest: Vector3) -> Vector3:
	var offset := point - tie
	var length := rest.length()
	var rest_dir := rest / length
	var dir := offset.normalized() if offset.length_squared() > 1e-10 else rest_dir
	var angle := rest_dir.angle_to(dir)
	var limit := deg_to_rad(max_swing)
	if angle > limit:
		var axis := rest_dir.cross(dir)
		if axis.length_squared() < 1e-10:
			axis = rest_dir.cross(Vector3.RIGHT)
		dir = rest_dir.rotated(axis.normalized(), limit)
	return tie + dir * clampf(offset.length(), length * 0.8, length * 1.1)


## Upright, facing where the crab faces.
func _heading_basis(basis: Basis) -> Basis:
	var forward := -basis.z
	forward.y = 0.0
	if forward.length_squared() < 1e-8:
		forward = basis.y
		forward.y = 0.0
	if forward.length_squared() < 1e-8:
		return Basis.IDENTITY
	return Basis.looking_at(forward.normalized(), Vector3.UP)
