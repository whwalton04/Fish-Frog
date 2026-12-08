extends SubViewportContainer

signal chapter_finished

func show_chapter_scene(next: PackedScene) -> void:
	var view := get_child(0) as SubViewport
	for old in view.get_children():
		view.remove_child(old)
		old.queue_free()
	view.add_child(next.instantiate())

func finish_chapter() -> void:
	chapter_finished.emit()
