extends SceneTree
## Loads the town scene with the arguments Godot was given after "--", prints
## which camera the viewport ended up with, and quits. Used by test_town.gd to
## prove that --camera=Name is read from the real OS user arguments and that
## its developer line is printed. Not a test file: no test_ prefix.

func _initialize() -> void:
	var packed: PackedScene = load("res://src/game/town.tscn") as PackedScene
	var town: Node3D = packed.instantiate() as Node3D
	root.add_child(town)
	await process_frame
	var current: Camera3D = root.get_camera_3d()
	if current == null:
		print("probe: current=none")
	else:
		print("probe: current=%s" % String(current.name))
	quit(0)
