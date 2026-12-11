extends "res://maps/fish_chapter/scripts/levels/pond_challenge.gd"

const GameBindings := preload("res://ui/game_bindings.gd")


# The upper boom steers floating waste. The submerged boom steers the school.
const GATE_POSITIONS := [Vector3(0, 1.8, -12), Vector3(0, -1.2, -18)]
const CHANNELS := ["shell pocket", "outflow", "reed nursery"]
const OUTLETS := [-7.0, 0.0, 7.0]
const DURATION := 8.0
var booms: Array[Node3D] = []
var routes := [1, 0]
var driftwood: Array[MeshInstance3D] = []
var shoal: Array[Node3D] = []
var run_time := -1.0
var last_result := ""
var launcher := Vector3(0,0,-5)

func _ready() -> void:
	super()
	pulse_unlocked = true
	heading.text = "Tidal race   ·   Sort the current"
	for i in GATE_POSITIONS.size():
		var boom := Node3D.new()
		add_child(boom)
		boom.position = GATE_POSITIONS[i]
		booms.append(boom)
		strand(Vector3.ZERO, Vector3(0,0,-3), 0.11, boom)
		for z in [0,-1,-2,-3]:
			place_mesh(SphereMesh.new(), Vector3(0,0,z), Color("#edb967"), boom).scale = Vector3.ONE*0.65
		aim(i)
		signpost("Surface boom" if i == 0 else "Deep boom", boom.position + Vector3.UP)
	for i in 3:
		var outlet := Vector3(OUTLETS[i],-1,-27)
		signpost(CHANNELS[i].capitalize(), outlet + Vector3.UP * 2.4)
		if i == 0:
			for j in 8:
				var angle := j * PI / 7
				strand(outlet + Vector3(2*cos(angle),-1.7,-2*sin(angle)), outlet + Vector3(2*cos(angle),1.8,-2*sin(angle)),0.16,self)
		elif i == 2:
			for j in 6:
				var kelp := preload("res://art/seabed/kelp_tower_ribbon.glb").instantiate()
				$NurseryPool.add_child(kelp)
				kelp.position = outlet + Vector3(cos(j)*2,-2,sin(j)*2)
				kelp.rotation.y = j
				for mesh: MeshInstance3D in kelp.find_children("*","MeshInstance3D",true,false):
					var mat := StandardMaterial3D.new()
					mat.albedo_color = Color("#488778")
					mesh.material_override = mat
	signpost("Tide bell", launcher + Vector3.UP)
	var bell := SphereMesh.new()
	place_mesh(bell, launcher, Color("#caa66c"))
	for i in 3:
		var scrap := BoxMesh.new()
		scrap.size = Vector3(0.45,0.18,0.7)
		driftwood.append(place_mesh(scrap, Vector3.ZERO, Color("#ae7963")))
		shoal.append(swimmer(Vector3.ZERO, i))
	move_samples(0)

func signpost(caption: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = caption
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at
	label.font_size = 28
	add_child(label)

func aim(i: int) -> void:
	booms[i].rotation.y = -deg_to_rad(42.0 * (routes[i]-1))

func pulse() -> void:
	if run_time >= 0:
		return
	var nearest := 0 if fish.position.distance_to(booms[0].position) < fish.position.distance_to(booms[1].position) else 1
	var offset := fish.position - booms[nearest].position
	if offset.length() > 4:
		last_result = "Swim within 4 m of an amber pivot."
	elif absf(offset.x) < 0.6:
		last_result = "Pulse from the side to swing the boom away from you."
	else:
		routes[nearest] = clampi(routes[nearest] - int(signf(offset.x)), 0, 2)
		aim(nearest)
		last_result = ""

func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if event.is_action_pressed("interact") and fish.position.distance_to(launcher) < 3 and run_time < 0:
		if finished:
			var inlet := get_viewport().get_parent()
			if inlet.has_method("finish_chapter"):
				inlet.finish_chapter.call_deferred()
			else:
				get_tree().change_scene_to_file("res://maps/main.tscn")
		else:
			run_time = 0
			last_result = ""

func _process(delta: float) -> void:
	super(delta)
	if run_time >= 0:
		run_time += delta
		move_samples(minf(1, run_time / DURATION))
		hint.text = "Watch the surface scraps and the school below."
		if run_time >= DURATION:
			run_time = -1
			finished = routes == [0, 2]
			var waste := "Scraps reached the " + str(CHANNELS[routes[0]]) + "."
			var school := "School reached the " + str(CHANNELS[routes[1]]) + "."
			last_result = waste + " " + school
	elif finished:
		heading.text = "Nursery restored   ·   The school is home"
		hint.text = "A stained trickle still runs down from the wetland above.
%s at the tide bell follows the stream to the wetland." % GameBindings.key_name("interact")
	else:
		heading.text = "Tidal race   ·   Surface → %s   ·   Deep → %s" % [CHANNELS[routes[0]], CHANNELS[routes[1]]]
		hint.text = "Send scraps to the shell pocket and fish to the reeds.\n%s beside a pivot swings it away from you. %s at the tide bell releases a test tide." % [GameBindings.key_name("tail_pulse"), GameBindings.key_name("interact")]
		if not last_result.is_empty():
			hint.text += "\n" + last_result

func move_samples(progress: float) -> void:
	for i in shoal.size():
		var z := lerpf(-6,-28,progress) + i * 0.46
		for lane in 2:
			var gate: Vector3 = GATE_POSITIONS[lane]
			var blend := smoothstep(0,1, (gate.z-z)/(gate.z+27))
			var x := float(OUTLETS[routes[lane]]) * blend + (i-1)*0.55
			var at := Vector3(x,gate.y + sin(progress*TAU*3+i)*0.13,z)
			if lane == 0:
				driftwood[i].position = at
				driftwood[i].rotation.y = progress*2+i
			else:
				at += Vector3(sin(progress*9+i*2.1)*0.25, cos(progress*11+i)*0.18, sin(progress*7+i)*0.45)
				if shoal[i].position.distance_to(at) > 0.01:
					shoal[i].look_at(at,Vector3.UP,true)
				shoal[i].position = at
