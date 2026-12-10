class_name RiverFish
extends Grabbable
## A fish living in the water, met along the way. Until it's home it isn't
## one of the player's animals, so it can't be switched to, but a GrabCrab
## can pick it up and throw it like any other prop.
##
## Placed low in the water, it keeps out of sight until one of the player's
## animals comes within appear_radius of the spot; then it leaps up out of
## the water and its Talker (a child, with on_approach off) has its say,
## while it holds at the surface with its head out, facing whoever it's
## talking to.
##
## Afterwards it swims about a little area, wander_radius round its home,
## under the surface but above the bed. An animal that comes within
## curious_radius draws it over to swim round it, so a crab can reach it.
## Picked up, it wriggles; dropped or thrown into the water somewhere else,
## wherever it settles becomes its home. On land it flops where it lands;
## stranded just out of the water, on a crab's back at low tide, say, it
## flops back in.
## The rally (see Player) puts it back where it was placed, like any
## Grabbable.
##
## Brought home (see go_home(), and FishPond), it's no longer a prop: nothing
## picks it up or eats it, and it lives in its pond. Once it's one of the
## player's animals it's steered like them, through move_direction, swimming
## at steer_speed and keeping to water deep enough; left alone it swims about
## wherever it was left. The rally leaves it where it is.

signal appeared

## The sea it swims in; the first Water in the scene when unset.
@export var water: Water
## Keeps out of sight until an animal comes near. Off, it's there from the
## start.
@export var hidden_until_near := true
## How near, across the ground, an animal comes to show it (m).
@export_range(0.1, 5.0, 0.05) var appear_radius := 1.3
## The highest above the water an animal can be to show it (m), so one
## flying over doesn't.
@export_range(0.0, 5.0, 0.05) var appear_height := 0.6
## How fast it leaps out of the water when it shows itself (m/s).
@export_range(0.0, 5.0, 0.05) var leap_speed := 2.0

@export_group("Swimming")
@export_range(0.05, 2.0, 0.01) var swim_speed := 0.35
## How far from home it wanders, across the ground (m).
@export_range(0.1, 5.0, 0.05) var wander_radius := 0.9
## Animals within this of home, across the ground, draw it over (m).
@export_range(0.0, 5.0, 0.05) var curious_radius := 1.8
## How near it swims round an animal it's drawn to, nearest and furthest,
## across the ground (m): not so near it ends up on the animal's back.
@export var circle_radius := Vector2(0.22, 0.32)
## How far under the surface it swims, least and most (m). It rises and
## falls with the tide.
@export var depth := Vector2(0.1, 0.4)
## How far it keeps above the bed (m).
@export_range(0.0, 0.5, 0.01) var floor_clearance := 0.1
## How quickly it turns to where it's going, in turns per second.
@export_range(0.1, 5.0, 0.05) var turn_hz := 1.2
## How fast it swims while the player steers it (m/s).
@export_range(0.05, 3.0, 0.01) var steer_speed := 0.8

@export_group("Look")
## Tail beats per second, swimming at full speed.
@export_range(0.0, 30.0, 0.5) var tail_speed := 9.0
@export_range(0.0, 1.5, 0.01) var tail_strength := 0.55

## Whether it has shown itself.
var shown := false
## Which way it turns to face while it holds at the surface talking; set
## by its Talker, like an animal's.
var facing_direction := Vector3.ZERO
## The middle of where it swims about.
var home := Vector3.ZERO
## Whether it has been brought home (see go_home()).
var at_home := false
## Set by the Player while it's one of the animals: which way to swim, in
## world space, across the water, 0..1 of steer_speed.
var move_direction := Vector3.ZERO
## The rally leaves it in its water (see Player).
var rallies := false

const STRIPES := preload("res://actors/fish/island_stripes.tres")
const TWO_TONE := preload("res://assets/materials/two_tone.gdshader")
const FIN_COLOR := Color("#ed8134")
const EYE_COLOR := Color("#1d292c")

# How far under the surface it holds while talking (m), and how far its
# nose tips up (radians), with its head out.
const TALK_DEPTH := 0.0
const TALK_TILT := 0.45
const FLOP_DELAY := 0.5
# How far over the surface it can lie and still flop back into the water (m).
const STRANDED_HEIGHT := 0.25
# What it can be eaten as, by a hungry bird (see BirdFeeding).
const FOOD_GROUP := &"bird_food"
# How far ahead it looks for water deep enough, steered (m).
const STEER_LOOKAHEAD := 0.25
# Seconds after it leaps before it swims, so it clears the water.
const LEAP_TIME := 0.3
# How hard it steers to the speed it wants, per second.
const STEER := 6.0
# Where the bed is looked for, above and below the surface (m).
const PROBE_UP := 1.0
const PROBE_DOWN := 6.0

var _layer := 0
var _mask := 0
var _talking := false
var _talk_spot := Vector3.ZERO
# Where it's swimming to across the water, how far under the surface it
# swims there, as the tide comes and goes, and the bed there.
var _target := Vector3.ZERO
var _target_depth := 0.2
var _target_bed := -INF
var _target_clock := 0.0
var _leap_time := 0.0
# Whether it's back in the water since it leapt, to hold at the surface.
var _surfaced := false
var _last_level := NAN
# Whether it has been carried or thrown since it last settled in the water.
var _rehome := false
var _dry_time := 0.0
var _flop_clock := 0.0
var _rng := RandomNumberGenerator.new()
# Whether the player is steering it on its own; it holds still when left.
var _controlled := false
var _steering := false

var _skeleton: Skeleton3D
var _tail_bone := -1
var _tail_rest := Quaternion.IDENTITY
var _tail_axis := Vector3.UP
var _tail_phase := 0.0


func _ready() -> void:
	super()
	_rng.randomize()
	home = global_position
	_target = home
	_target_bed = _start.origin.y - 1.0
	_layer = collision_layer
	_mask = collision_mask
	if not water:
		water = _find_water()
	_paint()
	_skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton:
		_tail_bone = _skeleton.find_bone("Tail")
	if _tail_bone >= 0:
		_tail_rest = _skeleton.get_bone_pose_rotation(_tail_bone)
		var tail_basis := _skeleton.get_bone_global_rest(_tail_bone).basis
		_tail_axis = (tail_basis.inverse() * Vector3.UP).normalized()
	var talker := _talker()
	if talker:
		talker.on_approach = false
	if hidden_until_near:
		_hide()
	else:
		shown = true


## Shows itself to `listener`, one of player's animals: leaps up out of the
## water and has its Talker speak. Does nothing if it's already shown.
func show_up(player: Player, listener: Node3D) -> void:
	if shown:
		return
	shown = true
	visible = true
	collision_layer = _layer
	collision_mask = _mask
	if not is_in_group(GROUP):
		add_to_group(GROUP)
	var to := listener.global_position - global_position
	to.y = 0.0
	facing_direction = to.normalized() if to.length_squared() > 1e-6 else -global_basis.z
	global_basis = Basis.looking_at(facing_direction, Vector3.UP)
	freeze = false
	linear_velocity = Vector3.UP * leap_speed
	angular_velocity = Vector3.ZERO
	_leap_time = LEAP_TIME
	_surfaced = false
	_talk_spot = global_position
	var talker := _talker()
	if talker and player:
		_talking = true
		talker.talked.connect(_on_talked, CONNECT_ONE_SHOT)
		talker.talk(player, listener)
	appeared.emit()


## Brought home to `at`: it swims about there from now on, and it's no
## longer a prop to pick up, throw, rally or feed to anyone.
func go_home(at: Vector3) -> void:
	at_home = true
	if is_instance_valid(carrier) and carrier.has_method("release"):
		carrier.release()
	carrier = null
	remove_from_group(GROUP)
	remove_from_group(FOOD_GROUP)
	home = Vector3(at.x, global_position.y, at.z)
	_target = home
	_target_clock = 0.0
	_rehome = false
	_talking = false


## Called by the Player when it's steered on its own, or no longer.
func set_controlled(value: bool) -> void:
	_controlled = value
	if value:
		_hold_here()


## Its colour, for the switcher's picture and the flags: its orange fins.
func get_color() -> Color:
	return FIN_COLOR


## Whether it's in the water, with its middle under the surface.
func is_wet() -> bool:
	if not water:
		return false
	var at := global_position
	return at.y < water.height_at(at) and not water.in_hole(at)


## Where it's swimming to, at the water's height now.
func get_target() -> Vector3:
	var y := maxf(_surface(_target) - _target_depth, _target_bed + floor_clearance)
	return Vector3(_target.x, y, _target.z)


## The Water floats props, but a fish swims at whatever depth it likes.
func floats() -> bool:
	return false


func reset() -> void:
	super()
	home = _start.origin
	_target = home
	_target_clock = 0.0
	_rehome = false
	_talking = false


func _physics_process(delta: float) -> void:
	if not shown:
		_watch()
		return
	var carried := is_instance_valid(carrier)
	var wet := not carried and is_wet()
	if wet and _leap_time <= 0.0:
		_surfaced = true
	# Talking, it holds at the surface with its head out of the water.
	wet = wet or (_talking and _surfaced and not carried)
	if carried:
		_rehome = true
	# The crab holding it reckons with its weight; in the water it swims
	# at whatever depth it likes.
	gravity_scale = 0.0 if wet else 1.0
	_dry_time = 0.0 if wet or carried else _dry_time + delta
	_leap_time = maxf(0.0, _leap_time - delta)
	if wet:
		_swim(delta)
	elif not carried and _dry_time > FLOP_DELAY:
		_flop(delta)
	_animate_tail(delta, carried)


func _watch() -> void:
	var player := Player.find(get_tree())
	if not player or not player.active:
		return
	for animal in player.get_animals():
		var d := animal.global_position - global_position
		if Vector2(d.x, d.z).length() < appear_radius \
				and animal.global_position.y < _surface(animal.global_position) + appear_height:
			show_up(player, animal)
			return


func _swim(delta: float) -> void:
	# How fast the tide lifts the water here, to rise and fall with it.
	var level := _surface(global_position)
	var tide := 0.0 if is_nan(_last_level) else (level - _last_level) / delta
	_last_level = level
	if _rehome and linear_velocity.length() < swim_speed * 1.5:
		_rehome = false
		home = global_position
		_target_clock = 0.0
	var steer := Vector3(move_direction.x, 0.0, move_direction.z)
	var steering := steer.length_squared() > 1e-4 and not _talking
	if _steering and not steering:
		# Left where it was steered to, it lives there now.
		home = global_position
		_hold_here()
	_steering = steering
	var speed := swim_speed
	if _talking:
		_target = _talk_spot
		_target_depth = TALK_DEPTH
		_target_bed = -INF
		speed *= 2.0
	elif not steering and not _controlled:
		_target_clock -= delta
		if _target_clock <= 0.0 or global_position.distance_to(get_target()) < 0.08:
			_pick_target()
	if steering:
		_steer(steer, tide)
	elif _leap_time <= 0.0:
		var to := get_target() - global_position
		var want := to.normalized() * minf(speed, to.length() * 2.0) if to.length() > 1e-3 else Vector3.ZERO
		want.y += tide
		# It swims through the water, which drags only at what doesn't swim.
		var drag := water.linear_drag if water else 0.0
		apply_central_force(mass * ((want - linear_velocity) * STEER + linear_velocity * drag))

	# Steered, it turns the way it's sent even when the shallows stop it.
	var heading := facing_direction if _talking else (steer if steering else linear_velocity)
	heading.y = 0.0
	if heading.length_squared() < 0.0025:
		heading = -global_basis.z
		heading.y = 0.0
	if heading.length_squared() > 1e-6:
		heading = heading.normalized()
		if _talking:
			heading = heading * cos(TALK_TILT) + Vector3.UP * sin(TALK_TILT)
		_turn_to(Basis.looking_at(heading, Vector3.UP))


# Swims along `steer` as the player steers it, at a depth it likes, but
# stops short of water too shallow to swim in at low tide, so the tide
# going out doesn't leave it on the bottom.
func _steer(steer: Vector3, tide: float) -> void:
	var at := global_position
	var ahead := at + steer.normalized() * STEER_LOOKAHEAD
	var want := steer.limit_length(1.0) * steer_speed
	var low := water.global_position.y - water.amplitude if water else _surface(ahead)
	if low - _bed(ahead) < depth.x:
		want = Vector3.ZERO
	var level := _surface(at)
	var y := maxf(level - (depth.x + depth.y) * 0.5, _bed(at) + floor_clearance)
	want.y = clampf((y - at.y) * 3.0, -steer_speed, steer_speed) + tide
	var drag := water.linear_drag if water else 0.0
	apply_central_force(mass * ((want - linear_velocity) * STEER + linear_velocity * drag))
	_target = at
	_target_depth = level - y
	_target_bed = _bed(at)


# Holds where it is, at the depth it is.
func _hold_here() -> void:
	_target = global_position
	_target_depth = clampf(_surface(global_position) - global_position.y, depth.x, depth.y)
	_target_bed = _bed(global_position)
	_target_clock = 0.0


# Somewhere new to swim to: round an animal near home, or anywhere about
# home, always in water deep enough.
func _pick_target() -> void:
	_target_clock = _rng.randf_range(1.5, 3.5)
	var center := home
	var animal := _nearest_animal()
	if animal:
		var at := animal.global_position - home
		at.y = 0.0
		center = home + at.limit_length(wander_radius)
	for attempt in 8:
		var angle := _rng.randf() * TAU
		var r := wander_radius * sqrt(_rng.randf())
		if animal:
			r = _rng.randf_range(circle_radius.x, circle_radius.y)
		var spot := center + Vector3(cos(angle), 0.0, sin(angle)) * r
		var level := _surface(spot)
		var bed := _bed(spot)
		var top := level - depth.x
		var bottom := maxf(level - depth.y, bed + floor_clearance)
		if bottom > top:
			continue  # Too shallow.
		var y := _rng.randf_range(bottom, top)
		if animal:
			# Level with the animal, to be in reach.
			y = clampf(animal.global_position.y, bottom, top)
		_target = spot
		_target_depth = level - y
		_target_bed = bed
		return
	_target = home
	_target_depth = clampf(_surface(home) - global_position.y, depth.x, depth.y)
	_target_bed = _bed(home)


func _nearest_animal() -> Node3D:
	var player := Player.find(get_tree())
	if not player or curious_radius <= 0.0:
		return null
	var best: Node3D = null
	var best_distance := curious_radius
	for animal in player.get_animals():
		if animal == self:
			continue
		var d := animal.global_position - home
		var distance := Vector2(d.x, d.z).length()
		if distance < best_distance:
			best = animal
			best_distance = distance
	return best


# A hop now and then, rolling, where it lies.
func _flop(delta: float) -> void:
	_flop_clock -= delta
	if _flop_clock > 0.0 or linear_velocity.length() > 0.2:
		return
	_flop_clock = _rng.randf_range(0.7, 1.6)
	var hop := Vector3.UP * _rng.randf_range(0.9, 1.4)
	# Stranded just out of the water, on a crab's back, say, it flops back
	# in toward where it was swimming.
	if water and global_position.y - _surface(global_position) < STRANDED_HEIGHT:
		var back := get_target() - global_position
		back.y = 0.0
		hop += back.normalized() * 0.6 if back.length_squared() > 1e-4 else Vector3.ZERO
	apply_central_impulse(hop * mass)
	var spin := Vector3.UP * _rng.randf_range(-6.0, 6.0) + global_basis.z * _rng.randf_range(-2.0, 2.0)
	apply_torque_impulse(get_inverse_inertia_tensor().inverse() * spin)


# Turns it toward `want` with a damped spring, keeping it upright.
func _turn_to(want: Basis) -> void:
	var turn := (want * global_basis.orthonormalized().inverse()).get_rotation_quaternion()
	var angle := turn.get_angle()
	if angle > PI:
		angle -= TAU
	var axis: Vector3 = turn.get_axis() if absf(angle) > 1e-4 else Vector3.ZERO
	var omega := TAU * turn_hz
	var accel := axis * angle * omega * omega - angular_velocity * 2.0 * omega
	apply_torque(get_inverse_inertia_tensor().inverse() * accel)


func _animate_tail(delta: float, carried: bool) -> void:
	if _tail_bone < 0:
		return
	var beat := clampf(linear_velocity.length() / swim_speed, 0.35, 1.0)
	var strength := tail_strength
	if carried:
		# Wriggling to get free.
		beat = 2.2
		strength *= 1.4
	elif _dry_time > 0.0:
		beat = 0.6
	_tail_phase = fmod(_tail_phase + delta * tail_speed * beat, TAU)
	var swing := Quaternion(_tail_axis, sin(_tail_phase) * strength)
	_skeleton.set_bone_pose_rotation(_tail_bone, _tail_rest * swing)


func _on_talked() -> void:
	_talking = false
	_surfaced = false
	_target_clock = 0.0


# The clownfish's colours, as the other fish wear them: a striped body,
# orange fins and dark eyes.
func _paint() -> void:
	var fins := ShaderMaterial.new()
	fins.shader = TWO_TONE
	fins.set_shader_parameter(&"base_color", FIN_COLOR)
	var eyes := ShaderMaterial.new()
	eyes.shader = TWO_TONE
	eyes.set_shader_parameter(&"base_color", EYE_COLOR)
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var id := String(part.name).to_lower()
		if id == "01 body":
			part.material_override = STRIPES
		else:
			part.material_override = eyes if "eye" in id else fins


func _hide() -> void:
	shown = false
	visible = false
	freeze = true
	collision_layer = 0
	collision_mask = 0
	remove_from_group(GROUP)


# Its Talker. Found by what it does, not its class, which needs the
# Dialogue autoload to load.
func _talker() -> Node:
	for child in get_children():
		if child.has_method(&"talk") and &"on_approach" in child:
			return child
	return null


func _surface(at: Vector3) -> float:
	return water.height_at(at) if water else global_position.y


# How high the ground is under `at`, or far down if there's none.
func _bed(at: Vector3) -> float:
	var level := _surface(at)
	var from := Vector3(at.x, level + PROBE_UP, at.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (PROBE_UP + PROBE_DOWN), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else level - PROBE_DOWN


func _find_water() -> Water:
	var scene := get_tree().current_scene if get_tree().current_scene else get_tree().root
	for node in scene.find_children("*", "Node3D", true, false):
		if node is Water:
			return node
	return null
