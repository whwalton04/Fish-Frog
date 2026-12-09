class_name BeachLamp
extends Node3D
## A lamp post on the beach. Baby turtles find the sea by heading for the
## brightest part of the horizon, so a lamp pulls them the wrong way. Bump it
## with any crab and it tips over and goes dark (knocked_over fires).

signal knocked_over

## How close a crab has to get to knock it (m).
@export var reach := 0.6
@export var light_color := Color(1.0, 0.8, 0.5)

var lit := true
var crabs: Array[Node3D] = []

var _light: OmniLight3D
var _bulb_mat: StandardMaterial3D


func _ready() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.25, 0.25, 0.27)
	metal.metallic = 0.6
	metal.roughness = 0.5
	var pole := CylinderMesh.new()
	pole.top_radius = 0.025
	pole.bottom_radius = 0.035
	pole.height = 1.4
	pole.material = metal
	var pole_mi := MeshInstance3D.new()
	pole_mi.mesh = pole
	pole_mi.position.y = 0.7
	add_child(pole_mi)

	_bulb_mat = StandardMaterial3D.new()
	_bulb_mat.albedo_color = light_color
	_bulb_mat.emission_enabled = true
	_bulb_mat.emission = light_color
	_bulb_mat.emission_energy_multiplier = 4.0
	var bulb := SphereMesh.new()
	bulb.radius = 0.09
	bulb.height = 0.18
	bulb.material = _bulb_mat
	var bulb_mi := MeshInstance3D.new()
	bulb_mi.mesh = bulb
	bulb_mi.position.y = 1.45
	add_child(bulb_mi)

	_light = OmniLight3D.new()
	_light.light_color = light_color
	_light.light_energy = 2.5
	_light.omni_range = 5.0
	_light.position.y = 1.4
	add_child(_light)


func _physics_process(_delta: float) -> void:
	if not lit:
		return
	for crab in crabs:
		var flat := crab.global_position - global_position
		flat.y = 0.0
		if flat.length() < reach:
			knock_over(flat)
			return


## Tips away from `from` and switches off.
func knock_over(from := Vector3.FORWARD) -> void:
	if not lit:
		return
	lit = false
	# falls away from whoever hit it
	var away := Vector3.UP.cross(-from).normalized()
	if away == Vector3.ZERO:
		away = Vector3.RIGHT
	var tip := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tip.tween_property(self, "quaternion", Quaternion(away, PI * 0.47), 0.5)
	var dark := create_tween()
	dark.tween_property(_light, "light_energy", 0.0, 0.3)
	dark.parallel().tween_property(_bulb_mat, "emission_energy_multiplier", 0.0, 0.3)
	knocked_over.emit()
