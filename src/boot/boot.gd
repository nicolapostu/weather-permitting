class_name Boot
extends Node
## Entry point. Chooses a run mode from the arguments after "--".


func _ready() -> void:
	print("boot: Weather Permitting %s on Godot %s" % [
		ProjectSettings.get_setting("application/config/version"),
		Engine.get_version_info()["string"],
	])
	var loaded: ContentLoadResult = ContentLoader.load_all()
	if not loaded.is_ok():
		# ARCHITECTURE 11: name every problem and stop a development build.
		for line: String in loaded.messages():
			push_error("content: %s" % line)
		if OS.is_debug_build():
			get_tree().quit(1)
		return
	print("content: ok")
	var service: SteamService = SteamService.choose(_has_flag("--steam=fake"))
	if service is SteamFake:
		print("steam: fake")
	else:
		var who: Dictionary = service.identity()
		if bool(who.get("ok", false)):
			print("steam: live %s" % str(who.get("name", "")))
		else:
			push_error("steam: live without an identity: %s" % str(who.get("message", "")))
			print("steam: live (no identity)")
	if _has_flag("--smoke"):
		get_tree().quit(0)


func _has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args() or flag in OS.get_cmdline_args()
