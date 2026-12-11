extends "res://maps/fish_chapter/scripts/levels/pond_challenge.gd"

const GameBindings := preload("res://ui/game_bindings.gd")


var barrier := AnimatableBody3D.new()
var corks: Array[MeshInstance3D] = []
var school: Array[Node3D] = []
var released := 0
var snag: MeshInstance3D
var untangled := false
var eddy := Vector3(0, 0, -24)

func _ready() -> void:
	super()
	add_child(barrier)
	barrier.position.z = -14
	var shape := BoxShape3D.new()
	shape.size = Vector3(10, 5, 0.15)
	var hull := CollisionShape3D.new()
	hull.shape = shape
	barrier.add_child(hull)
	for i in range(13):
		var x := -5.0 + i * 10.0 / 12
		strand(Vector3(x,-2.5,0), Vector3(x,2.5,0), 0.029, barrier)
	for i in range(8):
		var y := -2.5 + i * 5.0 / 7
		strand(Vector3(-5,y,0), Vector3(5,y,0), 0.03, barrier)
	var loop := TorusMesh.new()
	loop.inner_radius = 0.36
	loop.outer_radius = 0.47
	snag = place_mesh(loop, Vector3(0,-1.85,0.4), Color("#cb9070"), barrier)
	snag.rotation.x = PI / 2
	for x in [-4,4]:
		var cork := place_mesh(SphereMesh.new(), Vector3(x,0.7,1), Color("#eab65b"), barrier)
		cork.scale = Vector3(0.8,1.3,0.8)
		corks.append(cork)
	for i in 4:
		school.append(swimmer(Vector3(i*0.8-1,0,-11), i))
	heading.text = "Ghost net   ·   Free the trapped school"
	GameMenu.bindings_changed.connect(_refresh_pulse_hint)

func _refresh_pulse_hint() -> void:
	if released == 2:
		heading.text = "Tail pulse unlocked   ·   %s" % GameBindings.key_name("tail_pulse")

func _physics_process(_delta: float) -> void:
	if released == 2:
		return
	for i in school.size():
		var angle := elapsed * (0.93 + i * 0.09) + i * 1.23
		var target := Vector3(i*0.8-1 + cos(angle), sin(angle*0.7+i)*0.35, -11+sin(angle)*1.7)
		if school[i].position.distance_to(target) > 0.001:
			school[i].look_at(target, Vector3.UP, true)
		school[i].position = target
	if not untangled:
		hint.text = "The lower line is caught. Trace the mesh down to the copper loop."
		if fish.position.distance_to(snag.global_position) < 2:
			hint.text = "%s   ·   Ease the snag off the bottom line" % GameBindings.key_name("interact")
		return
	for cork in corks:
		if cork.visible:
			var offset := cork.global_position - fish.position
			if Vector2(offset.x, offset.z).length() < 1.05 and offset.y > 0 and offset.y < 1.25 and fish.velocity.y > 0.6:
				cork.hide()
				released += 1
	hint.text = "Lift the amber corks from underneath with %s   ·   %d / 2 loose" % [GameBindings.key_name("swim_up"), released]
	if released == 2:
		pulse_unlocked = true
		create_tween().tween_property(barrier, "position:y", 7.0, 1.8)
		for i in school.size():
			var goal := eddy + Vector3(i-1.5,0,-1)
			school[i].look_at(goal, Vector3.UP, true)
			create_tween().tween_property(school[i],"position",goal,2.8+i*0.23).set_delay(0.17*i).set_trans(Tween.TRANS_SINE)
		_refresh_pulse_hint()
		hint.text = "Follow the school beyond the net. Pulse beside them to enter the tidal race."

func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if not untangled and event.is_action_pressed("interact") and fish.position.distance_to(snag.global_position) < 2:
		untangled = true
		snag.hide()

func pulse() -> void:
	if fish.position.distance_to(eddy) < 4.5:
		finished = true
		switch_chapter_scene(preload("res://maps/fish_chapter/scenes/levels/TideGates.tscn"))
