class_name Boot
extends Node
## Entry point. Chooses a run mode from the arguments after "--".
## P2.8a: with no --smoke it starts the shift scene (the loop). --shift-seed=<n>
## picks the run seed; the default is 2027.

const SHIFT_SCENE: String = "res://src/game/shift.tscn"
const SHIFT_SEED_ARG: String = "--shift-seed="
const DEFAULT_SHIFT_SEED: int = 2027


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
		return
	var seed_value: int = parse_shift_seed(OS.get_cmdline_user_args())
	var scene: ShiftScene = build_shift(loaded.content, seed_value)
	if scene == null:
		push_error("boot: the shift scene could not be built")
		if OS.is_debug_build():
			get_tree().quit(1)
		return
	add_child(scene)


## The run seed from --shift-seed=<n> in the arguments after "--". A whole
## number of 0 or more is taken; the last one wins. A missing, empty,
## non-numeric or negative value leaves DEFAULT_SHIFT_SEED.
static func parse_shift_seed(args: PackedStringArray) -> int:
	var value: int = DEFAULT_SHIFT_SEED
	for raw: String in args:
		if not raw.begins_with(SHIFT_SEED_ARG):
			continue
		var text: String = raw.trim_prefix(SHIFT_SEED_ARG)
		if not text.is_valid_int():
			continue
		var parsed: int = int(text)
		if parsed >= 0:
			value = parsed
	return value


## Builds the shift scene for the given content, run seed and save folder
## without entering the tree. The scene loads its company from the folder (a
## fresh one when there is no save) and draws its first shift from the seed.
static func build_shift(content: Content, seed_value: int = DEFAULT_SHIFT_SEED, folder: String = CompanyStore.DEFAULT_FOLDER) -> ShiftScene:
	if content == null:
		return null
	var packed: PackedScene = load(SHIFT_SCENE) as PackedScene
	if packed == null:
		return null
	var scene: ShiftScene = packed.instantiate() as ShiftScene
	if scene == null:
		return null
	scene.content = content
	scene.run_seed = seed_value
	scene.save_folder = folder
	return scene


func _has_flag(flag: String) -> bool:
	return flag in OS.get_cmdline_user_args() or flag in OS.get_cmdline_args()
