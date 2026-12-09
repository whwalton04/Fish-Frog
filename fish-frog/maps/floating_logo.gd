extends Control

# Positions in the original 2172 × 724 wordmark preserve its hand-lettered arc.
const CANVAS := Vector2(2172, 724)
const LETTERS := [
	preload("res://art/ui/logo_letters/fish_f.png"),
	preload("res://art/ui/logo_letters/i.png"),
	preload("res://art/ui/logo_letters/s.png"),
	preload("res://art/ui/logo_letters/h.png"),
	preload("res://art/ui/logo_letters/frog_f.png"),
	preload("res://art/ui/logo_letters/r.png"),
	preload("res://art/ui/logo_letters/o.png"),
	preload("res://art/ui/logo_letters/g.png"),
]
const ORIGINS := [
	Vector2(25, 177), Vector2(310, 216), Vector2(443, 170), Vector2(705, 137),
	Vector2(1058, 115), Vector2(1265, 152), Vector2(1525, 158), Vector2(1806, 193),
]
var elapsed := 0.0
var cursor_drift := Vector2.ZERO
var drift_fields: Array[FastNoiseLite] = []

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for texture: Texture2D in LETTERS:
		var field := FastNoiseLite.new()
		field.seed = rng.randi_range(0, 2147483647)
		field.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		field.fractal_type = FastNoiseLite.FRACTAL_NONE
		field.frequency = rng.randf_range(0.33, 0.62)
		drift_fields.append(field)
		var letter := Sprite2D.new()
		letter.texture = texture
		add_child(letter)
	resized.connect(_pose_letters)
	_pose_letters()

func _process(delta: float) -> void:
	elapsed += delta
	_pose_letters()

func _pose_letters() -> void:
	var fit := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	var margin := (size - CANVAS * fit) * 0.5 + cursor_drift
	for i in LETTERS.size():
		var letter := get_child(i) as Sprite2D
		var field := drift_fields[i]
		# Separate paths through the noise field keep sway, lift, and tilt independent.
		var drift := Vector2(6.0 * field.get_noise_2d(elapsed, 23.0),
				23.0 * field.get_noise_2d(elapsed, 71.0))
		letter.position = margin + fit * (ORIGINS[i] + letter.texture.get_size() * 0.5 + drift)
		letter.scale = Vector2.ONE * fit
		letter.rotation = 0.027 * field.get_noise_2d(elapsed, 139.0)
