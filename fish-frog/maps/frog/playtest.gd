extends Node3D
## Development-only entry. The production main scene never auto-activates the frog.
func _ready() -> void:
 $Main/FrogWetland.activate.call_deferred()

func _unhandled_key_input(event: InputEvent) -> void:
 if event is InputEventKey and event.pressed and not event.echo:
  if event.physical_keycode == KEY_F7:
   $Main/FrogWetland.activate()
  elif event.physical_keycode == KEY_F8:
   $Main/FrogWetland.deactivate()
