class_name Boot
extends Node
## Entry point. Chooses a run mode from the arguments after "--".


func _ready() -> void:
	print("boot: Weather Permitting %s on Godot %s" % [
		ProjectSettings.get_setting("application/config/version"),
		Engine.get_version_info()["string"],
	])
	if "--smoke" in OS.get_cmdline_user_args():
		get_tree().quit(0)
