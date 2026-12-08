extends Node3D

const FISH_SCENE = preload("res://maps/fish_chapter/scenes/fish.tscn")

var fish: CharacterBody3D
var camera_rig: Node3D
var camera: Camera3D

@export var camera_distance: float = 7.0
@export var camera_height: float = 3.0
@export var camera_look_height: float = 0.5

@export var camera_position_smoothing: float = 3.0
@export var camera_rotation_smoothing: float = 2.0


func create_fish() -> void:
	fish = FISH_SCENE.instantiate()
	fish.position = Vector3.ZERO
	add_child(fish)


func create_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 70.0

	camera_rig.add_child(camera)
	camera.current = true

	camera_rig.global_position = (
		fish.global_position
		+ fish.global_basis.z * camera_distance
		+ Vector3.UP * camera_height
	)

	camera_rig.look_at(
		fish.global_position
		+ Vector3.UP * camera_look_height,
		Vector3.UP
	)


func update_camera(delta: float) -> void:
	if fish == null or camera_rig == null or camera == null:
		return

	var target_position = (
		fish.global_position
		+ fish.global_basis.z * camera_distance
		+ Vector3.UP * camera_height
	)

	var position_weight = 1.0 - exp(
		-camera_position_smoothing * delta
	)

	var look_target = fish.global_position + Vector3.UP * camera_look_height
	var desired := camera_rig.global_position.lerp(target_position, position_weight)
	var ray := PhysicsRayQueryParameters3D.create(look_target, desired, 1, [fish.get_rid()])
	var hit := fish.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		desired = hit.position + (look_target - desired).normalized() * 0.2
	camera_rig.global_position = desired

	var old_rotation = (
		camera_rig.global_basis.get_rotation_quaternion()
	)

	camera_rig.look_at(look_target, Vector3.UP)

	var target_rotation = (
		camera_rig.global_basis.get_rotation_quaternion()
	)

	var rotation_weight = 1.0 - exp(
		-camera_rotation_smoothing * delta
	)

	camera_rig.global_basis = Basis(
		old_rotation.slerp(
			target_rotation,
			rotation_weight
		)
	)


#========================================
# Environment
#========================================


func create_environment() -> void:

	var world = WorldEnvironment.new()
	var environment = Environment.new()

	# Underwater background color
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.015, 0.12, 0.16)

	# Ambient lighting
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.15, 0.45, 0.5)
	environment.ambient_light_energy = 0.8

	# Add subtle atmospheric fog
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.04, 0.25, 0.3)
	environment.fog_density = 0.015
	environment.fog_sky_affect = 0.5

	world.environment = environment
	add_child(world)


func create_lighting() -> void:

	var light = DirectionalLight3D.new()

	light.rotation_degrees = Vector3(
		-45, -30, 0
	)

	light.light_energy = 1.2

	add_child(light)


func create_particles() -> void:

	var particles = GPUParticles3D.new()
	particles.name = "WaterParticles"

	particles.amount = 300
	particles.lifetime = 10.0
	particles.emitting = true

	var particle_mesh = SphereMesh.new()
	particle_mesh.radius = 0.025
	particle_mesh.height = 0.05

	var particle_material = StandardMaterial3D.new()
	particle_material.albedo_color = Color(0.7, 0.9, 0.9)
	particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	particle_mesh.material = particle_material

	particles.draw_pass_1 = particle_mesh

	var particle_process = ParticleProcessMaterial.new()

	particle_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	particle_process.emission_box_extents = Vector3(20, 8, 20)

	particle_process.direction = Vector3(0, 1, 0)
	particle_process.initial_velocity_min = 0.05
	particle_process.initial_velocity_max = 0.2

	particles.process_material = particle_process

	particles.position = Vector3(0, 0, 0)

	add_child(particles)

# Standalone F6 runs use SceneTree. On the island the inlet owns a separate viewport.
func switch_chapter_scene(next: PackedScene) -> Error:
	var inlet := get_viewport().get_parent()
	if inlet.has_method("show_chapter_scene"):
		inlet.show_chapter_scene.call_deferred(next)
		return OK
	return get_tree().change_scene_to_packed(next)
