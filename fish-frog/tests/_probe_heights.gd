extends SceneTree
func _initialize() -> void:
	var world: Node3D = load("res://maps/main_combined.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var t = world.get_node("Terrain3D")
	var lines := []
	for zi in range(-6, 22):
		var z := zi * 1.0
		var row := "%5.1f " % z
		for xi in range(4, 30):
			var x := xi * 1.0
			var h: float = t.data.get_height(Vector3(x, 0, z))
			row += "%5.1f" % h
		lines.append(row)
	var hdr := "      "
	for xi in range(4, 30):
		hdr += "%5d" % xi
	print(hdr)
	for l in lines: print(l)
	quit()
