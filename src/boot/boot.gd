class_name Boot
extends Node
## Entry point. Chooses a run mode from the arguments after "--".
## P2.8a: with no --smoke it starts the shift scene (the loop). --shift-seed=<n>
## picks the run seed; the default is 2027.
## P2.8c: --selftest=shift plays the first shift from board to results through
## the in-build self-test (src/selftest/shift_selftest.gd) and exits 0 on
## success or 1 on failure. --selftest-folder=<absolute path> is where its
## save and settings land; the self-test refuses res://, user:// and relative
## paths so it can never write into the shared user:// folder.
## P2.9: the normal run also carries the tuning panel (F1) and the performance
## overlay (F2); the self-test run leaves them out.

const SHIFT_SCENE: String = "res://src/game/shift.tscn"
const SHIFT_SEED_ARG: String = "--shift-seed="
const DEFAULT_SHIFT_SEED: int = 2027
const SELFTEST_ARG: String = "--selftest="
const SELFTEST_FOLDER_ARG: String = "--selftest-folder="
const SELFTEST_SHIFT: String = "shift"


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
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seed_value: int = parse_shift_seed(args)
	if has_selftest(args):
		await _run_selftest(parse_selftest(args), args, loaded.content, seed_value)
		return
	var scene: ShiftScene = build_shift(loaded.content, seed_value)
	if scene == null:
		push_error("boot: the shift scene could not be built")
		if OS.is_debug_build():
			get_tree().quit(1)
		return
	add_child(scene)
	# P2.9: F1 tuning panel and F2 performance overlay, once, after content.
	# The self-test path above leaves them out, so the exported self-test stays
	# the build that was verified.
	var tuning_panel: TuningPanel = TuningPanel.new()
	tuning_panel.configure(loaded.content)
	scene.tuning_panel = tuning_panel
	add_child(tuning_panel)
	add_child(PerfOverlay.new())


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


## True when any argument after "--" asks for a self-test.
static func has_selftest(args: PackedStringArray) -> bool:
	for raw: String in args:
		if raw.begins_with(SELFTEST_ARG):
			return true
	return false


## The self-test name from --selftest=<name> after "--", the last one winning.
## Empty when none was given or the name was left empty.
static func parse_selftest(args: PackedStringArray) -> String:
	var value: String = ""
	for raw: String in args:
		if raw.begins_with(SELFTEST_ARG):
			value = raw.trim_prefix(SELFTEST_ARG)
	return value


## The folder from --selftest-folder=<absolute path> after "--", the last one
## winning. Empty when missing, relative, or inside res:// or user://: the
## self-test must never write a save or settings into the shared user:// folder.
static func parse_selftest_folder(args: PackedStringArray) -> String:
	var value: String = ""
	for raw: String in args:
		if raw.begins_with(SELFTEST_FOLDER_ARG):
			value = raw.trim_prefix(SELFTEST_FOLDER_ARG)
	if value == "":
		return ""
	if value.begins_with("res://") or value.begins_with("user://"):
		return ""
	if not value.is_absolute_path():
		return ""
	return value


## Runs the self-test named by --selftest= and quits with its exit code: 0 on
## success, 1 on failure. The shift scene is built for the given seed and the
## absolute folder; its settings folder is the folder's settings subfolder.
func _run_selftest(mode: String, args: PackedStringArray, content: Content, seed_value: int) -> void:
	if mode != SELFTEST_SHIFT:
		print("selftest: FAILED unknown selftest '%s'" % mode)
		get_tree().quit(1)
		return
	var folder: String = parse_selftest_folder(args)
	if folder == "":
		print("selftest: FAILED --selftest-folder=<absolute path> is required and must not be under res:// or user://")
		get_tree().quit(1)
		return
	var scene: ShiftScene = build_shift(content, seed_value, folder)
	if scene == null:
		print("selftest: FAILED the shift scene could not be built")
		get_tree().quit(1)
		return
	scene.settings_folder = folder.path_join(ShiftSelfTest.SETTINGS_SUBFOLDER)
	add_child(scene)
	var selftest: ShiftSelfTest = ShiftSelfTest.new()
	selftest.scene = scene
	selftest.folder = folder
	add_child(selftest)
	var ok: bool = await selftest.run()
	get_tree().quit(0 if ok else 1)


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
