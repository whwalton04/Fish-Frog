class_name FishPond
extends Node3D
## Where a RiverFish belongs: the middle of the pond the dam cut it off
## from. Once the fish has shown itself, a glowing ring on the water and a
## soft column of light over it mark the spot, so it can be seen from
## across the island.
##
## Dropped or thrown into the water inside the ring, and left there for
## settle_time, the fish is home (see RiverFish.go_home()): the ring goes,
## and the fish chapter (inlet, a TidalInlet) plays. When it's over the
## island team carries on, the checklist item is ticked off, and the fish
## stays in the pond as one of the player's animals, to be switched to with
## the arrows like the rest.

## Emitted when the fish lands in the ring, before its chapter.
signal fish_arrived
## Emitted when the fish has joined the player's animals, after its chapter.
signal fish_joined

@export var fish: RiverFish
## The fish chapter's entry, played when the fish is home; none skips it.
@export var inlet: Node
## How near the middle the fish must land, across the water (m).
@export_range(0.1, 5.0, 0.05) var radius := 0.9
## Seconds the fish must stay in the ring, out of any crab's claws.
@export_range(0.0, 5.0, 0.05) var settle_time := 0.6
## Seconds between the fish arriving and its chapter starting.
@export_range(0.0, 5.0, 0.05) var chapter_delay := 1.0
## Ticked off the Checklist once the fish has joined.
@export var checklist_item := "Help the fish get back home!"
@export var color := Color(1.0, 0.85, 0.2)
## How high the column of light reaches over the water (m).
@export_range(0.0, 10.0, 0.1) var beam_height := 3.0

## Whether the fish has been brought home.
var done := false
var _chapter_pending := false

const PULSE_HZ := 0.8
# Seconds for a ripple to spread from the middle out past the ring.
const RIPPLE_TIME := 1.6
# Over the water, so the ring isn't lost in its surface (m).
const LIFT := 0.03

const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color;
uniform float strength = 0.5;
void fragment() {
	// UV.y runs from the top of the cylinder to the bottom.
	float fade = pow(UV.y, 2.5);
	// Faint at the edges seen from the side, like a glow, not a tube.
	float rim = abs(dot(NORMAL, VIEW));
	ALBEDO = color.rgb;
	ALPHA = fade * rim * strength;
}
"""

var _visual: Node3D
var _ring: MeshInstance3D
var _ripple: MeshInstance3D
var _beam: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _ripple_mat: StandardMaterial3D
var _beam_mat: ShaderMaterial
var _shown := 0.0
var _settle := 0.0
var _clock := 0.0


func _ready() -> void:
	_visual = Node3D.new()
	_visual.top_level = true
	add_child(_visual)
	_ring_mat = _material()
	_ring = _make_ring(0.12, _ring_mat)
	_visual.add_child(_ring)
	_ripple_mat = _material()
	_ripple = _make_ring(0.06, _ripple_mat)
	_visual.add_child(_ripple)
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.0
	cylinder.bottom_radius = 1.0
	cylinder.height = 1.0
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	cylinder.radial_segments = 32
	cylinder.rings = 1
	var shader := Shader.new()
	shader.code = BEAM_SHADER
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = shader
	_beam_mat.set_shader_parameter(&"color", color)
	cylinder.material = _beam_mat
	_beam = MeshInstance3D.new()
	_beam.mesh = cylinder
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(_beam)
	_visual.visible = false


func _process(delta: float) -> void:
	_clock += delta
	var want := 1.0 if _wanted() else 0.0
	_shown = move_toward(_shown, want, delta * 2.0)
	_visual.visible = _shown > 0.0
	if not _visual.visible:
		return
	var level := _water_level()
	_visual.global_position = Vector3(global_position.x, level + LIFT, global_position.z)
	var pulse := 0.5 + 0.5 * sin(_clock * TAU * PULSE_HZ)
	_ring.scale = Vector3.ONE * radius * lerpf(0.96, 1.04, pulse)
	_ring_mat.albedo_color = Color(color, _shown * lerpf(0.55, 0.95, pulse))
	var spread := fmod(_clock, RIPPLE_TIME) / RIPPLE_TIME
	_ripple.scale = Vector3.ONE * radius * lerpf(0.15, 1.25, spread)
	_ripple_mat.albedo_color = Color(color, _shown * 0.7 * (1.0 - spread))
	_beam.scale = Vector3(radius * 0.85, beam_height, radius * 0.85)
	_beam.position = Vector3.UP * beam_height * 0.5
	_beam_mat.set_shader_parameter(&"strength", _shown * lerpf(0.3, 0.5, pulse))


func _physics_process(delta: float) -> void:
	if _chapter_pending:
		var player := Player.find(get_tree())
		if player and player.active and is_in_ring(player.get_center()):
			_chapter_pending = false
			_start_chapter()
		return
	if done or not is_instance_valid(fish) or not fish.shown or fish.at_home:
		return
	if is_in_ring(fish.global_position) and not is_instance_valid(fish.carrier) and fish.is_wet():
		_settle += delta
		if _settle >= settle_time:
			_arrive()
	else:
		_settle = 0.0


## Whether `at` is inside the ring, across the water.
func is_in_ring(at: Vector3) -> bool:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length() < radius


## Whether the ring is wanted on show: once the fish has shown itself,
## until it's home.
func _wanted() -> bool:
	return _chapter_pending or not done and is_instance_valid(fish) and fish.shown and not fish.at_home


func _arrive() -> void:
	done = true
	fish.go_home(global_position)
	fish_arrived.emit()
	if chapter_delay > 0.0:
		await get_tree().create_timer(chapter_delay).timeout
	_start_chapter()


## A delivered fish waits at the marked pond if its chapter was interrupted.
func restore_delivery(joined: bool) -> void:
	done = true
	fish.global_position = global_position
	fish.go_home(global_position)
	_chapter_pending = not joined


func _start_chapter() -> void:
	if is_instance_valid(inlet) and inlet.has_method("start"):
		inlet.finished.connect(_join, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
		inlet.start()
	else:
		_join()


func _join() -> void:
	var player := Player.find(get_tree())
	if player and is_instance_valid(fish):
		player.add_animal(fish)
	var checklist := get_node_or_null(^"/root/Checklist")
	if checklist and checklist_item != "":
		checklist.check_item(StringName(checklist_item), 3.0)
	fish_joined.emit()


func _water_level() -> float:
	var water: Water = fish.water if is_instance_valid(fish) else null
	return water.height_at(global_position) if water else global_position.y


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 1
	mat.albedo_color = color
	return mat


## A flat ring of radius 1 lying on the ground, `width` wide.
func _make_ring(width: float, mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	const SEGMENTS := 64
	for i in SEGMENTS + 1:
		var angle := TAU * i / SEGMENTS
		var out := Vector3(cos(angle), 0.0, sin(angle))
		points.append(out * (1.0 - width * 0.5))
		points.append(out * (1.0 + width * 0.5))
	arrays[Mesh.ARRAY_VERTEX] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	mesh.surface_set_material(0, mat)
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring
