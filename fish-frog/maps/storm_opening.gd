extends Node3D

enum Phase { SETUP, DANCE, REACTION, FLIGHT, MOUNTAIN_FALL, JUNGLE_FALL, BLACK, WAKE, SEARCH, PULL, FLY_OUT, LAND, WAIT_FOR_TALK, TALKING }

const DANCE_STEP_TIME := 0.8
const DANCE_HALF_WIDTH := 0.18
const CALM_TIME := 3.2
const WIND_BUILDUP := 5.0
const WIND_LOAD := [0.95, 2.0, 3.6]
const WIND_SPEED := [1.0, 1.3, 1.7]
const BLACK_HOLD := 2.4
const WAKE_FADE := 3.0
const BIRD_FLIGHT_TIME := 2.8
const DIALOGUE_WPM := 220.0

@onready var team: Player = $"../Player"
@onready var orange: ContactCrab = $"../Player/BarnacleCrab2"
@onready var blue: ContactCrab = $"../Player/StiltCrab"
@onready var red: GrabCrab = $"../Player/GrabCrab"
@onready var mountain_crab: ContactCrab = $MissingCrabs/MountainCrab
@onready var jungle_crab: ContactCrab = $MissingCrabs/JungleCrab
@onready var pincers: BalloonPincers = red.get_node("Pincers")
@onready var bird: Bird = $"../Player/Bird"
@onready var camera: Camera3D = $Camera
@onready var weather: ShaderMaterial = $Overlay/Weather.material
@onready var hint: Label = $Overlay/Hint
@onready var speech: Label = $Overlay/BirdDialogue/Margin/Lines/Speech
@onready var letter_click: AudioStreamPlayer = $Overlay/BirdDialogue/LetterClick
@onready var reaction: Label = $Overlay/Reaction
@onready var checklist = get_node("/root/Checklist")

var phase := Phase.SETUP
var elapsed := 0.0
var wind_time := 0.0
var dance_spot: Vector3
var buried_spot: Vector3
var pull_start: Vector3
var pull_pose: Basis
var dialogue_duration := 0.0
var takeoff_spot: Vector3
var landing_spot: Vector3
var search_time := 0.0
var saved_layer: int
var saved_mask: int

func _ready() -> void:
	if "--frog" in OS.get_cmdline_user_args():
		queue_free()
		return
	team.active = false
	# The cutscene supplies the walking input until the crabs wake up.
	team.set_physics_process(false)
	team.get_node("ControlsHud").hide()
	checklist.hide()
	var dialogue_ink := speech.material.duplicate() as ShaderMaterial
	dialogue_ink.set_shader_parameter("frames_per_second", 3.0)
	for label in speech.get_parent().get_children():
		label.material = dialogue_ink
	checklist.remove_item(&"Talk to bird")
	checklist.add_item("Find the bird!")
	checklist.uncheck_item(&"Find the bird!")
	tree_exiting.connect(checklist.show)
	camera.make_current()
	_screen(0, 1)
	# Keep the bird out of recruitment, mounting, collisions and flag rallies.
	bird.reparent(self)
	bird.remove_from_group(Player.ANIMAL_GROUP)
	saved_layer = bird.collision_layer
	saved_mask = bird.collision_mask
	bird.freeze = true
	bird.collision_layer = 0
	bird.collision_mask = 0
	bird.process_mode = Node.PROCESS_MODE_DISABLED
	bird.hide()

func _flag_beach(offset: Vector2) -> Vector3:
	var p: Vector3 = $"../Flag1".global_position + Vector3(offset.x, 0, offset.y)
	p.y = $"../Terrain3D".data.get_height(p)
	return p

func _screen(gust: float, darkness: float) -> void:
	weather.set_shader_parameter("gust", gust)
	weather.set_shader_parameter("blackout", darkness)
	weather.set_shader_parameter("elapsed", wind_time)

func _stage(next: Phase) -> void:
	phase = next
	elapsed = 0

func _physics_process(delta: float) -> void:
	elapsed += delta
	match phase:
		Phase.SETUP:
			dance_spot = _lake_bank(-13.05, -9.85) + Vector3.UP * 0.14
			orange.drop_at(dance_spot + Vector3.FORWARD * DANCE_HALF_WIDTH)
			blue.drop_at(dance_spot + Vector3.RIGHT * 0.24)
			red.drop_at(dance_spot + Vector3.LEFT * 0.24)
			blue.mount_onto(orange)
			red.mount_onto(blue)
			mountain_crab.drop_at(_lake_bank(-12.72, -10.5) + Vector3.UP * 0.14)
			jungle_crab.drop_at(_lake_bank(-12.72, -9.22) + Vector3.UP * 0.14)
			_stage(Phase.DANCE)
		Phase.DANCE:
			# The feet, shell contacts and mount joints stay live throughout.
			var beat := PI * elapsed / DANCE_STEP_TIME
			var sway := sin(beat)
			var target_z := dance_spot.z - DANCE_HALF_WIDTH * cos(beat)
			var speed := DANCE_HALF_WIDTH * PI / DANCE_STEP_TIME * sway
			speed += (target_z - orange.global_position.z) * 6.0
			orange.move_direction = Vector3.BACK * clampf(speed / orange.move_speed, -1.0, 1.0)
			orange.facing_direction = Vector3.LEFT
			orange.apply_torque(Vector3.BACK * orange.mass * 0.085 * sway)
			_frame_stack(0)
			_screen(0, 1.0 - smoothstep(0.15, 0.7, elapsed))
			if elapsed >= CALM_TIME:
				orange.move_direction = Vector3.ZERO
				_stage(Phase.REACTION)
				_set_wind(0.16, 0)
				$Spindrift.position = dance_spot
				$Spindrift.emitting = true
				reaction.show()
				reaction.pivot_offset = reaction.size * 0.5
				reaction.position = camera.unproject_position(red.global_position + Vector3.UP * 0.33) - reaction.pivot_offset
				reaction.scale = Vector2.ONE * 0.06
				var pop := create_tween()
				pop.tween_property(reaction, "scale", Vector2.ONE * 1.27, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				pop.tween_property(reaction, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE)
		Phase.REACTION:
			var stage := mini(floori(elapsed / (WIND_BUILDUP / 3.0)), 2)
			var wind := lerpf(0.16, 1.0, smoothstep(0, WIND_BUILDUP, elapsed))
			wind_time += delta * float(WIND_SPEED[stage])
			_set_wind(wind, stage)
			_buffet_stack(stage)
			_frame_stack(wind)
			reaction.position = camera.unproject_position(red.global_position + Vector3.UP * 0.33) - reaction.pivot_offset
			if elapsed >= WIND_BUILDUP:
				reaction.hide()
				_launch()
		Phase.FLIGHT:
			wind_time += delta * float(WIND_SPEED[2])
			var center := (red.global_position + orange.global_position + blue.global_position) / 3.0
			camera.position = center + Vector3(0.9, 0.15, -2.8) * (1.0 + elapsed * 0.5)
			camera.look_at(center)
			_screen(1.0, smoothstep(1.15, 1.9, elapsed))
			if elapsed >= 1.9:
				$Spindrift.emitting = false
				$Spindrift.hide()
				mountain_crab.drop_at(Vector3(-0.9, 27.6, -22.0))
				mountain_crab.ragdoll = true
				mountain_crab.linear_velocity = Vector3(0, -1.0, 1.5)
				mountain_crab.angular_velocity = Vector3(4.8, -1.6, 3.0)
				_set_level_shot(Vector3(5, 28, -16), Vector2(-0.7, -22))
				# Shift the frame below the horizon to show the crater's throat
				# while the camera stays level with the ground.
				camera.set_frustum(0.050, Vector2(0, -0.035), camera.near, camera.far)
				_stage(Phase.MOUNTAIN_FALL)
		Phase.MOUNTAIN_FALL:
			_fade_fall_shot()
			if elapsed >= 1.65:
				jungle_crab.drop_at(Vector3(-18, 12, 2))
				jungle_crab.ragdoll = true
				jungle_crab.linear_velocity = Vector3(0.25, -0.5, 0.35)
				jungle_crab.angular_velocity = Vector3(-3.2, 1.8, 5.1)
				_set_level_shot(Vector3(-16.7, 8.55, 7.4), Vector2(-17.8, 2.2))
				camera.projection = Camera3D.PROJECTION_PERSPECTIVE
				_stage(Phase.JUNGLE_FALL)
		Phase.JUNGLE_FALL:
			_fade_fall_shot()
			if elapsed >= 1.65:
				_stage(Phase.BLACK)
		Phase.BLACK:
			if elapsed >= BLACK_HOLD:
				_wake()
		Phase.WAKE:
			_screen(0, 1.0 - smoothstep(0.0, WAKE_FADE, elapsed))
			if elapsed >= WAKE_FADE:
				$Overlay/Weather.hide()
				team.set_physics_process(true)
				team.active = true
				team.get_node("ControlsHud").show()
				checklist.show()
				$MissingCrabs.begin_search(team)
				_stage(Phase.SEARCH)
		Phase.SEARCH:
			search_time += delta
			bird.rotation.z = sin(search_time * 9.0) * 0.09
			var near_bird := team.active and team.get_center().distance_to(buried_spot) < 1.0
			hint.visible = near_bird
			hint.text = "Shift  ·  Pull the bird free" if _can_pull() else "Bring the red claw crab close to the bird"
		Phase.PULL:
			var t := smoothstep(0.0, 0.8, elapsed)
			var grip := red.to_global(Vector3(0, 0.21, -0.19))
			bird.global_position = pull_start.lerp(grip, t) + Vector3.UP * sin(t * PI) * 0.17
			bird.basis = pull_pose.slerp(Basis.IDENTITY, t)
			if elapsed >= 0.8:
				_begin_flyout()
		Phase.FLY_OUT:
			var t := clampf(elapsed / BIRD_FLIGHT_TIME, 0.0, 1.0)
			bird.global_position = takeoff_spot.lerp(landing_spot, smoothstep(0.0, 1.0, t))
			bird.global_position.y += 2.65 * sin(PI * t)
			if t >= 1.0:
				bird.collision_layer = saved_layer
				bird.collision_mask = saved_mask
				bird.freeze = false
				bird.drop_at(landing_spot)
				_stage(Phase.LAND)
		Phase.LAND:
			if bird.is_grounded:
				_stage(Phase.WAIT_FOR_TALK)
		Phase.WAIT_FOR_TALK:
			hint.text = "E  ·  Talk to bird"
			hint.visible = _can_talk()
		Phase.TALKING:
			var length := speech.text.length()
			var count := mini(length, floori(elapsed * length / dialogue_duration))
			while speech.visible_characters < count:
				var character := speech.text[speech.visible_characters]
				speech.visible_characters += 1
				if character.to_upper() != character.to_lower():
					letter_click.play()

func _set_level_shot(at: Vector3, landmark: Vector2) -> void:
	camera.global_position = at
	camera.look_at(Vector3(landmark.x, at.y, landmark.y))

func _fade_fall_shot() -> void:
	_screen(0, maxf(1.0 - smoothstep(0, 0.16, elapsed), smoothstep(1.38, 1.65, elapsed)))

func _frame_stack(wind: float) -> void:
	var focus := orange.global_position.lerp(red.global_position, 0.6)
	focus.z = dance_spot.z
	camera.position = focus + Vector3(-1.25, 0.62, 0.32) * (1.0 + wind * 0.45)
	camera.look_at(focus)

func _set_wind(wind: float, stage: int) -> void:
	$Spindrift.amount_ratio = wind
	$Spindrift.speed_scale = WIND_SPEED[stage]
	weather.set_shader_parameter("wind_stage", stage)
	_screen(wind, 0)

func _buffet_stack(stage: int) -> void:
	# A gust catches the shells above their centres. The bottom crab's feet
	# push back against it and the upper crabs pull against their mount joints.
	var pulse := 0.85 + 0.42 * sin(5.2 * elapsed) + 0.19 * sin(9.1 * elapsed)
	var gust := Vector3(0.12, 0.16, 1.0) * float(WIND_LOAD[stage]) * pulse
	orange.apply_force(gust * orange.mass * 0.55, Vector3.UP * 0.09)
	blue.apply_force(gust * blue.mass * 0.85, Vector3.UP * 0.12)
	red.apply_force(gust * red.mass, Vector3.UP * 0.16)
	orange.move_direction = -gust.slide(Vector3.UP) * 0.022
	pincers.wind_acceleration = gust * 2.1

func _launch() -> void:
	pincers.wind_acceleration = Vector3.ZERO
	red.dismount()
	blue.dismount()
	for crab: ContactCrab in [orange, blue, red, mountain_crab, jungle_crab]:
		crab.ragdoll = true
	mountain_crab.apply_central_impulse(mountain_crab.mass * Vector3(2.2, 11.5, -2.4))
	jungle_crab.apply_central_impulse(jungle_crab.mass * Vector3(-2.1, 10.8, 2.6))
	mountain_crab.angular_velocity = Vector3(4.8, -1.6, 3.0)
	jungle_crab.angular_velocity = Vector3(-3.2, 1.8, 5.1)
	var speeds := [Vector3(-0.9, 10.8, 0.8), Vector3(0.45, 11.5, 1.5), Vector3(1.4, 12.2, 0.5)]
	for i in 3:
		var crab: ContactCrab = [orange, blue, red][i]
		crab.move_direction = Vector3.ZERO
		crab.apply_central_impulse(crab.mass * speeds[i])
		crab.angular_velocity = Vector3(3.1 - i * 2.4, 1.6 + i, 4.5 - i)
	_stage(Phase.FLIGHT)

func _lake_bank(x: float, z: float) -> Vector3:
	# The upper lake sits on the imported mountain, above Terrain3D.
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 20, z), Vector3(x, 0, z), 1)
	return get_world_3d().direct_space_state.intersect_ray(ray).position

func _wake() -> void:
	# The storm survivor waits on the passage floor just inland of high tide.
	mountain_crab.drop_at(Vector3(-1.85, 0.08, -13.1))
	jungle_crab.ragdoll = false
	orange.drop_at(_flag_beach(Vector2(-0.40, 0.38)) + Vector3.UP * 0.18)
	blue.drop_at(_flag_beach(Vector2(0.06, 0.50)) + Vector3.UP * 0.18)
	red.drop_at(_flag_beach(Vector2(-0.12, 0.04)) + Vector3.UP * 0.18)
	buried_spot = _flag_beach(Vector2(-1.1, -1.1)) + Vector3.UP * 0.144
	bird.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-146)), buried_spot)
	bird.show()
	var rig = team.get_node("CameraRig")
	rig.look_along(Basis.looking_at(buried_spot - red.global_position, Vector3.UP))
	rig.make_current()
	# Terrain3D retains the cutscene camera until its detail focus is handed back.
	$"../Terrain3D".set_camera(get_viewport().get_camera_3d())
	_stage(Phase.WAKE)

func _can_pull() -> bool:
	return team.active and team.controlled == red and red.held == null and red.rider == null \
			and red.global_position.distance_to(buried_spot) <= red.grab_range

func _can_talk() -> bool:
	if team.active:
		for animal in team.get_steered():
			if animal.global_position.distance_to(bird.global_position) <= team.join_radius:
				return true
	return false

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if phase == Phase.WAIT_FOR_TALK and _can_talk():
			get_viewport().set_input_as_handled()
			hint.hide()
			team.active = false
			team.get_node("ControlsHud").hide()
			dialogue_duration = speech.text.split(" ", false).size() * 60.0 / DIALOGUE_WPM
			speech.visible_characters = 0
			$Overlay/BirdDialogue.show()
			checklist.check_item(&"Talk to bird")
			_stage(Phase.TALKING)
			return
		if phase == Phase.TALKING:
			get_viewport().set_input_as_handled()
			$Overlay/BirdDialogue.hide()
			letter_click.stop()
			team.get_node("ControlsHud").show()
			team.active = true
			_stage(Phase.WAIT_FOR_TALK)
			return
	if phase == Phase.SEARCH and event.is_action_pressed("ability") and _can_pull():
		get_viewport().set_input_as_handled()
		hint.hide()
		pull_start = bird.global_position
		pull_pose = bird.basis
		team.active = false
		red.facing_direction = (buried_spot - red.global_position).slide(Vector3.UP).normalized()
		red.get_node("Pincers").tug_target = bird
		red.apply_central_impulse(-red.facing_direction * red.mass * 0.28)
		_stage(Phase.PULL)

func _begin_flyout() -> void:
	red.get_node("Pincers").tug_target = null
	takeoff_spot = bird.global_position
	# Inland sand just beyond the flag enclosure's north wall.
	landing_spot = _flag_beach(Vector2(-1.2, -4.7))
	var capsule := bird.get_node("CollisionShape3D").shape as CapsuleShape3D
	landing_spot.y += capsule.height * 0.5 + 0.025
	var travel := landing_spot - takeoff_spot
	bird.yaw = atan2(-travel.x, -travel.z)
	bird.camera_pivot.rotation.y = bird.yaw
	bird.set_controlled(false)
	bird.powered_flight = true
	bird.process_mode = Node.PROCESS_MODE_INHERIT
	red.facing_direction = Vector3.ZERO
	team.active = true
	checklist.check_item(&"Find the bird!", 0.4)
	checklist.add_item("Talk to bird")
	_stage(Phase.FLY_OUT)



