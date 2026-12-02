extends CharacterBody3D

const CRAB := preload("res://art/crab/pincer_crab.glb")
const FROG := preload("res://actors/frog/island_frog.tscn")
var frog := false
var model: Node3D
@onready var arm: SpringArm3D = $Arm

func _ready() -> void:
	model = (FROG if frog else CRAB).instantiate()
	if not frog:
		model.scale = Vector3.ONE * 2.0
	add_child(model)
	arm.add_excluded_object(get_rid())
	arm.rotation.y = 2.4 if frog else -2.4
	arm.get_node("Camera").make_current()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		arm.rotation.y -= event.relative.x * 0.003
		arm.rotation.x = clampf(arm.rotation.x - event.relative.y * 0.003, -1.15, 0.25)

func _physics_process(delta: float) -> void:
	var stick := Input.get_vector("walk_left", "walk_right", "walk_forward", "walk_backward")
	var direction := Vector3(stick.x, 0, stick.y).rotated(Vector3.UP, arm.rotation.y)
	var speed := 6.6 if frog else 4.0
	var on_ice := false
	if not frog and is_on_floor():
		for i in get_slide_collision_count():
			var surface := get_slide_collision(i).get_collider() as Node
			if surface and String(surface.get_parent().name).begins_with("Ice "):
				on_ice = true
	if not on_ice:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	if is_on_floor() and Input.is_action_just_pressed("Flap"):
		velocity.y = 12.5 if frog else 4.8
	else:
		velocity.y -= 19.0 * delta
	move_and_slide()
	if direction.length_squared() > 0.02:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-12.0 * delta))
