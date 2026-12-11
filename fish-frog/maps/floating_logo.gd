extends Control

const WORDMARK := "FISH FROG"
const TYPE_SIZE := 64
var cursor_drift := Vector2.ZERO:
	set(value):
		for letter in letters:
			letter.position += value - cursor_drift
		cursor_drift = value
var letters: Array[Label] = []
var offsets := PackedFloat32Array()

func _ready() -> void:
	var font := get_theme_default_font()
	var advance := 0.0
	for i in WORDMARK.length():
		var glyph := WORDMARK.substr(i, 1)
		var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, TYPE_SIZE).x
		if glyph != " ":
			var letter := Label.new()
			letter.text = glyph
			letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
			letter.add_theme_font_size_override("font_size", TYPE_SIZE)
			letter.add_theme_constant_override("outline_size", 8)
			add_child(letter)
			letter.reset_size()
			letter.pivot_offset = letter.size * 0.5
			letters.append(letter)
			var motion_seed := ("Fish Frog title/%d" % i).md5_text().left(8).hex_to_int()
			letter.material = preload("res://maps/menu_caption.gd").boil_material(motion_seed)
			offsets.append(advance)
		advance += width
	# Fit once per resize using the fixed glyph widths.
	resized.connect(_layout.bind(advance))
	_layout(advance)

func _layout(advance: float) -> void:
	var fit := minf((size.x - 12.0) / advance, 1.0)
	for i in letters.size():
		var letter := letters[i]
		var arc := ((offsets[i] + letter.pivot_offset.x) / advance - 0.5) * 2.0
		letter.scale = Vector2.ONE * fit
		letter.rotation = arc * 0.11
		var origin := Vector2((size.x - advance * fit) * 0.5, (size.y - letter.size.y * fit) * 0.5 - 4.0)
		letter.position = origin + Vector2(offsets[i], arc * arc * 11.0) * fit - letter.pivot_offset * (1.0 - fit) + cursor_drift
