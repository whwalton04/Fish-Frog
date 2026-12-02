extends Node3D

const FISH := preload("res://actors/fish/island_swimmer.tscn")
const BIRD := preload("res://actors/bird/bird.tscn")
const WALKER := preload("res://actors/island_walker.tscn")
enum Habitat { LAKE, SHORE, RIDGE, JUNGLE }
# The pond shelf falls westward into the flooded chamber and the ocean beyond.
const CHANNEL := [
	Vector3(-76, -2.1, -2), Vector3(-90, -4.3, -1), Vector3(-113, -7.5, -2),
	Vector3(-130, -10.8, -10), Vector3(-143, -12.6, -15),
	Vector3(-158, -13.2, -9), Vector3(-181, -13.6, 23),
	Vector3(-203, -14, 32),
]
const CARGO_HOME := Vector3(-23.7, 38.4, -87.4)
const PERCH := Vector3(-25, 39.2, -89)

@export var underwater: Environment
@onready var island: Node3D = $Island
@onready var cargo: RigidBody3D = $Cargo
@onready var recovery_pad: MeshInstance3D = $RecoveryPad
@onready var objective: Label = %Objective
@onready var controls: Label = %Controls

var player: PhysicsBody3D
var habitat := Habitat.LAKE
var swimming: bool:
	get: return habitat == Habitat.LAKE
var net_freed := false
var cargo_secured := false
var guide_index := 0
var net_float: MeshInstance3D
var float_goal: Vector3
var net_meshes: Array[MeshInstance3D] = []
var shoal: Array[Node3D] = []
var fish_start: Vector3
var swim_checkpoint: Vector3
@onready var guide_light := OmniLight3D.new()
var plant_floor := true
var shore_crates: Array[MeshInstance3D] = []
var stored := 0
var carried: MeshInstance3D
var sheet: MeshInstance3D
var nursery_inlet: MeshInstance3D
var blades_to_mark: Array[MeshInstance3D] = []
var drain_clear := false
var use_requested := false
var shore_store := Vector3(-38, 4.5, 22)
@onready var marker := Label3D.new()

func _ready() -> void:
	fish_start = island.get_node("Fish_Start").global_position
	swim_checkpoint = fish_start
	# Keep the ledge as a landmark alongside the channel at the tunnel mouth.
	island.get_node("strata_ledge_stack_004").position.z += 17.0
	for node in island.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var id := String(part.name)
		if id.begins_with("Sling cargo"):
			shore_crates.append(part)
		if id.begins_with("Sheet caught in fork"):
			sheet = part
		if id.begins_with("Nursery inlet"):
			nursery_inlet = part
			part.material_override = _paint(Color("#9e8058"))
		if id.begins_with("Marked blade"):
			blades_to_mark.append(part)
			part.material_override = _paint(Color("#e5dbc1"))
		if id.begins_with("Net float"):
			net_float = part
			float_goal = part.global_transform * part.get_aabb().get_center()
		if id.begins_with("Western ocean"):
			part.material_override = preload("res://maps/island_water.tres")
		if id.begins_with("Net ") and not id.begins_with("Net peg"):
			net_meshes.append(part)
		# Terrain, decks and frog steps already carry imported collision.
		if id.begins_with("Turbine mast") or id.begins_with("Blade_") or id.begins_with("Marked blade") or id.begins_with("Simple canopy") or id.begins_with("Winch upright") or id.begins_with("Winch drum"):
			part.create_trimesh_collision()
	for part in $OffshoreStacks.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _paint(Color("#536662"))
		part.create_trimesh_collision()
	cargo.get_node("BoxMesh").material_override = _paint(Color("#cf762e"))
	guide_light.light_color = Color(0.48, 0.95, 0.88)
	guide_light.light_energy = 2.0
	guide_light.omni_range = 16.0
	add_child(guide_light)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 32
	marker.pixel_size = 0.024
	marker.modulate = Color("#ffe3a0")
	marker.outline_size = 8
	add_child(marker)
	_place_swim_cues()
	_spawn(Habitat.LAKE)

func _plant_channel() -> void:
	var points := [fish_start] + CHANNEL
	var space := get_world_3d().direct_space_state
	for i in points.size():
		# The original shelf already includes its own planted kelp beds.
		if points[i].x > -103.0:
			continue
		for bank in [-1.0, 1.0]:
			var p: Vector3 = points[i] + Vector3(-2.7, 0, bank * (4.5 + i % 3))
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 55, 1))
			if hit.is_empty() or hit.normal.y < 0.4:
				continue
			var growth := preload("res://art/seabed/kelp_thicket_leaning.glb").instantiate() as Node3D
			growth.position = hit.position
			growth.rotation.y = i * 1.7 + bank
			growth.scale = Vector3.ONE * (1.1 + (i % 3) * 0.35)
			add_child(growth)
			for mesh: MeshInstance3D in growth.find_children("*", "MeshInstance3D", true, false):
				mesh.material_override = _paint(Color("#63985a") if bank > 0 else Color("#41846c"))

func _place_swim_cues() -> void:
	var shell := SphereMesh.new()
	shell.radius = 0.18
	shell.height = 0.36
	shell.radial_segments = 8
	shell.rings = 3
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.5, 0.96, 0.80)
	glow.emission_enabled = true
	glow.emission = glow.albedo_color
	shell.material = glow
	for point: Vector3 in CHANNEL:
		for offset in [Vector3(0, -0.4, 0), Vector3(0.4, -0.6, 0.55), Vector3(0.82, -0.75, 0.26)]:
			var cue := MeshInstance3D.new()
			cue.mesh = shell
			cue.position = point + offset
			add_child(cue)
	for i in range(3):
		var fish := preload("res://art/fish/clownfish_rigged.glb").instantiate() as Node3D
		fish.position = float_goal + Vector3(-5.0 - i * 1.2, 0.5 + i * 0.38, -2.0 - i)
		fish.scale = Vector3.ONE * (0.32 + 0.05 * i)
		add_child(fish)
		_color_fish(fish)
		shoal.append(fish)

var paints: Dictionary[Color, ShaderMaterial] = {}

func _paint(color: Color) -> ShaderMaterial:
	if not paints.has(color):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://assets/materials/two_tone.gdshader")
		mat.set_shader_parameter("base_color", color)
		paints[color] = mat
	return paints[color]

func _color_fish(fish: Node3D) -> void:
	for part: MeshInstance3D in fish.find_children("*", "MeshInstance3D", true, false):
		var id := String(part.name).to_lower()
		if id == "01 body":
			part.material_override = preload("res://actors/fish/island_stripes.tres")
			continue
		part.material_override = _paint(Color("#1d292c") if "eye" in id else Color("#ed8134"))

func _spawn(next: Habitat) -> void:
	if is_instance_valid(player):
		if swimming:
			swim_checkpoint = player.global_position
		elif habitat == Habitat.RIDGE:
			player.get_node("Grabber").release()
		if carried:
			_put_crate_back()
		remove_child(player)
		player.queue_free()
	habitat = next
	use_requested = false
	match habitat:
		Habitat.LAKE:
			player = FISH.instantiate()
			player.position = swim_checkpoint
		Habitat.RIDGE:
			player = BIRD.instantiate()
			player.position = PERCH
		Habitat.SHORE, Habitat.JUNGLE:
			player = WALKER.instantiate()
			player.set("frog", habitat == Habitat.JUNGLE)
			var spawn_name := "Frog_Start" if habitat == Habitat.JUNGLE else "Crab_Start"
			player.position = island.get_node(spawn_name).global_position + Vector3.UP * 1.4
	if habitat == Habitat.RIDGE:
		player.set("show_cursor_debug", false)
		player.get_node("Grabber").set("show_grab_hint", false)
		player.get_node("Grabber").grab_radius = 2.15
		player.get_node("CameraPivot").maximum_distance = 10.0
		player.get_node("CameraPivot/SpringArm3D").spring_length = 6.5
	add_child(player)
	if swimming:
		_color_fish(player)
		player.get_node("CameraArm/Camera3D").environment = underwater
	elif habitat == Habitat.RIDGE:
		player.get_node("CameraPivot").rotation.y = -2.5
		player.get_node("CameraPivot").rotation.x = -0.12
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	guide_light.visible = swimming
	_update_hud()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_TAB:
			_spawn(wrapi(habitat + 1, 0, Habitat.size()) as Habitat)
		KEY_1, KEY_2, KEY_3, KEY_4:
			_spawn((event.physical_keycode - KEY_1) as Habitat)
		KEY_E:
			if habitat == Habitat.SHORE or habitat == Habitat.JUNGLE:
				use_requested = true
			else:
				return
		KEY_R:
			_reset_actor()
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_:
			return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _reset_actor() -> void:
	if swimming:
		player.global_position = fish_start
		swim_checkpoint = fish_start
		guide_index = 0
	else:
		_spawn(habitat)
		if habitat == Habitat.RIDGE and not cargo_secured:
			_reset_cargo()

func _reset_cargo() -> void:
	cargo.global_position = CARGO_HOME
	cargo.linear_velocity = Vector3.ZERO
	cargo.angular_velocity = Vector3.ZERO
	cargo.sleeping = false

func _physics_process(_delta: float) -> void:
	if plant_floor:
		_plant_channel()
		plant_floor = false
	if use_requested:
		use_requested = false
		_use_ground_object()
	var p := player.global_position
	if absf(p.x) > 303 or absf(p.z) > 179 or p.y < -44 or p.y > 190:
		_reset_actor()
		return
	if swimming:
		guide_light.global_position = CHANNEL[guide_index] if guide_index < CHANNEL.size() else float_goal
		if guide_index < CHANNEL.size() and p.distance_to(CHANNEL[guide_index]) < 8:
			guide_index += 1
		if not net_freed and p.distance_to(float_goal) < 3.4:
			_free_net()
	elif habitat == Habitat.RIDGE and not cargo_secured:
		var held: RigidBody3D = player.get_node("Grabber").held_body
		var pos := cargo.global_position
		var target := recovery_pad.global_position
		if held == null and Vector2(pos.x - target.x, pos.z - target.z).length() < 2.6 and absf(pos.y - target.y) < 0.85 and cargo.linear_velocity.length() < 1.0:
			cargo_secured = true
			cargo.freeze = true
			for blade in blades_to_mark:
				blade.material_override = _paint(Color("#202827"))
	if carried:
		var center := carried.global_transform * carried.get_aabb().get_center()
		carried.global_position += player.global_position + Vector3.UP * 0.85 - center
	if not cargo_secured and (cargo.position.y < 0 or absf(cargo.position.x) > 304 or absf(cargo.position.z) > 180):
		_reset_cargo()
	_update_hud()

func _center(mesh: MeshInstance3D) -> Vector3:
	return mesh.global_transform * mesh.get_aabb().get_center()

func _put_crate_back() -> void:
	carried.global_position = carried.get_meta("pickup_origin")
	carried = null

func _use_ground_object() -> void:
	if habitat == Habitat.JUNGLE:
		if not drain_clear and player.position.distance_to(_center(sheet)) < 3.5:
			drain_clear = true
			create_tween().tween_property(sheet, "position", sheet.position + Vector3(3.4, 1.0, -0.8), 0.6)
			var clear_water := nursery_inlet.material_override.duplicate() as ShaderMaterial
			nursery_inlet.material_override = clear_water
			create_tween().tween_property(clear_water, "shader_parameter/base_color", Color("#46989a"), 2.4)
		return
	if carried:
		if player.position.distance_to(shore_store) < 3.6:
			var spot := shore_store + Vector3(stored * 1.5, 0, 0)
			var floor_hit := get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 3, spot + Vector3.DOWN * 8, 1))
			if not floor_hit.is_empty():
				var bounds := carried.global_transform * carried.get_aabb()
				spot.y = floor_hit.position.y + bounds.size.y * 0.5
			carried.global_position += spot - _center(carried)
			shore_crates.erase(carried)
			carried = null
			stored += 1
		return
	for crate in shore_crates:
		if player.position.distance_to(_center(crate)) < 2.7:
			carried = crate
			carried.set_meta("pickup_origin", carried.global_position)
			return

func _mark(label: String, point: Vector3) -> void:
	marker.text = label
	marker.global_position = point + Vector3.UP * 1.6
	marker.visible = true

func _free_net() -> void:
	net_freed = true
	var lift := create_tween().set_parallel(true)
	for part in net_meshes:
		lift.tween_property(part, "position:y", part.position.y + 6.0, 2.0).set_trans(Tween.TRANS_SINE)
	for fish in shoal:
		var swim := create_tween()
		swim.tween_interval(1.2)
		swim.tween_property(fish, "position", fish.position + Vector3(-18, 2, 20), 5.0).set_trans(Tween.TRANS_SINE)

func _update_hud() -> void:
	marker.visible = false
	if swimming:
		if net_freed:
			objective.text = "The school is free.   Tab to reach the inner shore."
		elif guide_index < 2:
			objective.text = "Cave pond   ·   Follow the edge of the shallows"
		elif guide_index < 5:
			objective.text = "Flooded chamber   ·   Dive through the passage toward open water"
		elif guide_index < CHANNEL.size():
			objective.text = "Deep ocean   ·   Follow the lights to the trapped school"
		else:
			objective.text = "Deep ocean   ·   Swim into the gold float to lift the net"
		controls.text = "WASD swim   ·   Mouse look   ·   Space / Ctrl rise / dive   ·   1–4 habitats   ·   R return"
	elif habitat == Habitat.RIDGE:
		if cargo_secured:
			objective.text = "The blades are marked for passing birds.   Tab to reach the jungle."
		elif player.get_node("Grabber").held_body != null:
			objective.text = "Windmill ridge   ·   Deliver the marking paint to the gold pad"
			_mark("Recovery pad", recovery_pad.position)
		else:
			if cargo.position.distance_to(player.position) > 9.0:
				objective.text = "Windmill ridge   ·   Recover the paint crate from the winch deck"
				_mark("Paint crate", cargo.position)
			else:
				objective.text = "Recovery perch   ·   Hover over the paint crate and press E"
		controls.text = "WASD fly   ·   Space / Ctrl rise / descend   ·   Shift boost   ·   E carry / release   ·   1–4 habitats   ·   R return"
	elif habitat == Habitat.SHORE:
		controls.text = "WASD scuttle   ·   Mouse look   ·   Space hop   ·   E lift / store   ·   1–4 habitats   ·   R return"
		if carried:
			objective.text = "Inner shore   ·   Carry the storm debris above the tide line"
			_mark("Dry storage", shore_store)
		elif shore_crates.is_empty():
			objective.text = "All three crates are dry.   Tab to reach the ridge."
		else:
			objective.text = "Inner shore   ·   Gather the loose crates   %d / 3" % stored
			_mark("Loose crate", _center(shore_crates.front()))
	else:
		controls.text = "WASD move   ·   Mouse look   ·   Space hop   ·   E pull   ·   1–4 habitats   ·   R return"
		objective.text = "Jungle drain   ·   Follow the stepping stones and pull the sheet from the reed inlet"
		if drain_clear:
			objective.text = "The reed inlet is clear.   Runoff can reach the settling pool."
		else:
			_mark("Blocked inlet", _center(sheet))
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		controls.text = "Click to resume   ·   Tab to switch animal"

