extends RefCounted
## Actions sharing a physical control across the island and its chapters.
const GROUPS := {
	"Forward": ["move_forward", "walk_forward", "swim_forward"],
	"Back": ["move_back", "walk_backward", "swim_backward"],
	"Left": ["move_left", "walk_left", "turn_left"],
	"Right": ["move_right", "walk_right", "turn_right"],
	"Mount / jump / rise": ["mount", "Flap", "swim_up"],
	"Ability / dive": ["ability", "swim_down"],
	"Interact / next animal": ["interact", "control_next", "grab"],
	"Previous animal": ["control_previous"],
	"Steer group": ["control_group"],
	"Rally animals": ["rally"],
	"Descend in flight": ["descend"],
	"Boost in flight": ["boost"],
	"Fish tail pulse": ["tail_pulse"],
	"Leave fish chapter": ["leave_chapter"],
}

static func key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event

static func set_key(group: String, code: Key) -> void:
	for action: String in GROUPS[group]:
		Input.action_release(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				InputMap.action_erase_event(action, event)
		InputMap.action_add_event(action, key_event(code))

static func key_name(action: String) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key: Key = event.physical_keycode
			if DisplayServer.get_name() != "headless":
				key = DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)
			return OS.get_keycode_string(key if key != KEY_NONE else event.physical_keycode)
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			return "Right mouse" if event.button_index == MOUSE_BUTTON_RIGHT else event.as_text()
	return "Unbound"

static func movement_names() -> String:
	return "/".join([key_name("move_forward"), key_name("move_left"), key_name("move_back"), key_name("move_right")])


static func format_dialogue(line: String) -> String:
	if "{" not in line:
		return line
	for action in ["control_previous", "control_next", "ability", "mount"]:
		line = line.replace("{%s}" % action, key_name(action))
	return line
