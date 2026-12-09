extends Node3D
## The two storm survivors become ordinary team members on first contact.

const OBJECTIVE := &"missing_crabs"
@onready var checklist = get_node("/root/Checklist")
var team: Player

func _ready() -> void:
	set_physics_process(false)
	for crab in get_children():
		# Island recruitment normally uses horizontal distance. These survivors
		# need a close encounter, including depth inside the mountain.
		crab.remove_from_group(Player.ANIMAL_GROUP)

func begin_search(player: Player) -> void:
	team = player
	checklist.add_item("Gather the missing crabs (0/2)", OBJECTIVE)
	checklist.uncheck_item(OBJECTIVE)
	checklist.set_item_text(OBJECTIVE, "Gather the missing crabs (0/2)")
	set_physics_process(true)

func _physics_process(_delta: float) -> void:
	if not team.active:
		return
	var searchers := team.get_animals()
	for crab: ContactCrab in get_children():
		for animal in searchers:
			if animal.global_position.distance_to(crab.global_position) <= team.join_radius:
				crab.reparent(team)
				crab.add_to_group(Player.ANIMAL_GROUP)
				var found := 2 - get_child_count()
				checklist.set_item_text(OBJECTIVE, "Gather the missing crabs (%d/2)" % found)
				if found == 2:
					checklist.check_item(OBJECTIVE)
					set_physics_process(false)
				break
