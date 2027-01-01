extends Node
## Opens a scene, waits for it to settle, saves one PNG and quits.
## Called by tools/shot.sh. Arguments: --scene=res://... --out=path --frames=N


func _ready() -> void:
	var args: Dictionary[String, String] = {"scene": "", "out": "", "frames": "12"}
	for raw: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = raw.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var packed: PackedScene = load(args["scene"]) as PackedScene
	if packed == null:
		printerr("shot: cannot load scene '%s'" % args["scene"])
		get_tree().quit(1)
		return
	add_child(packed.instantiate())
	for _i: int in args["frames"].to_int():
		await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var err: Error = image.save_png(args["out"])
	print("shot: %s %dx%d %s" % [args["out"], image.get_width(), image.get_height(), error_string(err)])
	get_tree().quit(0 if err == OK else 1)
