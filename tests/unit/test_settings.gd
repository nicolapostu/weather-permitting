extends GutTest
## P2.7b: Settings and SettingsStore. Scratch files live under res://reports/,
## never user://, because every project on this machine shares user:// and two
## check runs at once would collide there.

const SCRATCH: String = "res://reports/test_settings"


func _folder(name: String) -> String:
	var folder: String = SCRATCH.path_join(name)
	_clean(folder)
	return folder


func _clean(folder: String) -> void:
	if DirAccess.dir_exists_absolute(folder):
		_remove_tree(folder)


func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _write_text(path: String, text: String) -> void:
	var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(handle, "can write %s" % path)
	if handle == null:
		return
	handle.store_string(text)
	handle.close()


func test_defaults_are_empty_device_normal_sensitivity_and_voices_on() -> void:
	var settings: Settings = Settings.new()
	var dict: Dictionary = settings.to_dict()
	var from_empty: Settings = Settings.from_dict({})
	print("settings: defaults device '%s', sensitivity %.2f, listen %s; dict keys %s; from {} device '%s', sensitivity %.2f, listen %s" % [settings.device, settings.sensitivity, str(settings.listen_to_voices), str(dict.keys()), from_empty.device, from_empty.sensitivity, str(from_empty.listen_to_voices)])
	assert_eq(settings.device, "")
	assert_almost_eq(settings.sensitivity, 1.0, 0.0001)
	assert_true(settings.listen_to_voices)
	assert_true(dict.has("device") and dict.has("sensitivity") and dict.has("listen_to_voices"))
	assert_eq(dict["device"], "")
	assert_almost_eq(float(dict["sensitivity"]), 1.0, 0.0001)
	assert_eq(dict["listen_to_voices"], true)
	assert_eq(from_empty.device, "")
	assert_almost_eq(from_empty.sensitivity, 1.0, 0.0001)
	assert_true(from_empty.listen_to_voices)


func test_a_round_trip_through_the_store_keeps_every_setting() -> void:
	var folder: String = _folder("round_trip")
	var store: SettingsStore = SettingsStore.new(folder)
	assert_eq(SettingsStore.new().folder, "user://", "the default folder is user://")
	assert_eq(store.file_path(), folder.path_join("settings.json"))
	var settings: Settings = Settings.new()
	settings.device = "Desk USB Mic"
	settings.sensitivity = 1.7
	settings.listen_to_voices = false
	var saved: bool = store.save(settings)
	var file_exists: bool = FileAccess.file_exists(store.file_path())
	var temp_exists: bool = FileAccess.file_exists(store.temp_path())
	var back: Settings = store.load_settings()
	print("settings: save %s file %s temp left %s; loaded device '%s', sensitivity %.2f, listen %s" % [str(saved), str(file_exists), str(temp_exists), back.device, back.sensitivity, str(back.listen_to_voices)])
	assert_true(saved, "save succeeds")
	assert_true(file_exists, "settings.json exists")
	assert_false(temp_exists, "no temporary file is left behind")
	assert_eq(back.device, "Desk USB Mic")
	assert_almost_eq(back.sensitivity, 1.7, 0.0001)
	assert_false(back.listen_to_voices)
	settings.device = "Lapel Mic"
	settings.sensitivity = 0.8
	settings.listen_to_voices = true
	var saved_again: bool = store.save(settings)
	var replaced: Settings = store.load_settings()
	print("settings: second save over the old file %s -> device '%s', sensitivity %.2f, listen %s" % [str(saved_again), replaced.device, replaced.sensitivity, str(replaced.listen_to_voices)])
	assert_true(saved_again, "a second save renames over the old settings.json")
	assert_eq(replaced.device, "Lapel Mic")
	assert_almost_eq(replaced.sensitivity, 0.8, 0.0001)
	assert_true(replaced.listen_to_voices)


func test_wrong_types_and_out_of_range_sensitivity_fall_back_or_clamp() -> void:
	var wrong: Settings = Settings.from_dict({
		"device": 42,
		"sensitivity": "loud",
		"listen_to_voices": "yes",
		"unknown_key": true,
	})
	var high: Settings = Settings.from_dict({"sensitivity": 9.0})
	var low: Settings = Settings.from_dict({"sensitivity": 0.1})
	var inside: Settings = Settings.from_dict({"sensitivity": 1.25})
	var not_a_dict: Settings = Settings.from_dict(["device"])
	var blank: Settings = Settings.from_dict(null)
	var partial: Settings = Settings.from_dict({"listen_to_voices": false})
	var folder: String = _folder("bad_types")
	var store: SettingsStore = SettingsStore.new(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	_write_text(store.file_path(), "{\"device\": 17, \"sensitivity\": 99, \"listen_to_voices\": 3, \"extra\": 1}")
	var from_file: Settings = store.load_settings()
	print("settings: wrong types -> device '%s', sensitivity %.2f, listen %s; clamp high %.2f, low %.2f, inside %.2f; non-dict defaults sensitivity %.2f; file wrong types -> device '%s', sensitivity %.2f, listen %s" % [wrong.device, wrong.sensitivity, str(wrong.listen_to_voices), high.sensitivity, low.sensitivity, inside.sensitivity, not_a_dict.sensitivity, from_file.device, from_file.sensitivity, str(from_file.listen_to_voices)])
	assert_eq(wrong.device, "", "a non-string device falls back to the default")
	assert_almost_eq(wrong.sensitivity, 1.0, 0.0001, "a non-number sensitivity falls back to the default")
	assert_true(wrong.listen_to_voices, "a non-bool listen_to_voices falls back to the default")
	assert_almost_eq(high.sensitivity, 2.0, 0.0001, "above the range clamps to 2.0")
	assert_almost_eq(low.sensitivity, 0.5, 0.0001, "below the range clamps to 0.5")
	assert_almost_eq(inside.sensitivity, 1.25, 0.0001, "a value inside the range is kept")
	assert_eq(not_a_dict.device, "", "an array falls back to defaults")
	assert_almost_eq(not_a_dict.sensitivity, 1.0, 0.0001, "an array falls back to the default sensitivity")
	assert_true(blank.listen_to_voices, "null falls back to defaults")
	assert_false(partial.listen_to_voices, "a missing field keeps its default and a present one is read")
	assert_eq(partial.device, "")
	assert_almost_eq(partial.sensitivity, 1.0, 0.0001)
	assert_eq(from_file.device, "", "a stored number device falls back to the default")
	assert_almost_eq(from_file.sensitivity, 2.0, 0.0001, "a stored 99 clamps to 2.0")
	assert_true(from_file.listen_to_voices, "a stored non-bool listen falls back to on")


func test_a_half_written_temp_file_leaves_the_old_settings_loadable() -> void:
	var folder: String = _folder("half_written")
	var store: SettingsStore = SettingsStore.new(folder)
	var good: Settings = Settings.new()
	good.device = "Desk USB Mic"
	good.sensitivity = 1.3
	good.listen_to_voices = false
	assert_true(store.save(good), "the first save succeeds")
	_write_text(store.temp_path(), "{\"device\": \"Half writ")
	var back: Settings = store.load_settings()
	var no_file_folder: String = _folder("missing_file")
	var no_file_store: SettingsStore = SettingsStore.new(no_file_folder)
	DirAccess.make_dir_recursive_absolute(no_file_folder)
	_write_text(no_file_store.temp_path(), "{\"device\": \"Half writ")
	var no_file: Settings = no_file_store.load_settings()
	var broken_folder: String = _folder("broken_file")
	var broken_store: SettingsStore = SettingsStore.new(broken_folder)
	DirAccess.make_dir_recursive_absolute(broken_folder)
	_write_text(broken_store.file_path(), "{ not json at all")
	var broken: Settings = broken_store.load_settings()
	print("settings: half-written temp with old save -> device '%s', sensitivity %.2f, listen %s; temp-only folder -> defaults device '%s' sensitivity %.2f; broken settings.json -> device '%s' sensitivity %.2f" % [back.device, back.sensitivity, str(back.listen_to_voices), no_file.device, no_file.sensitivity, broken.device, broken.sensitivity])
	assert_eq(back.device, "Desk USB Mic", "the old settings load beside a half-written temp file")
	assert_almost_eq(back.sensitivity, 1.3, 0.0001, "the old sensitivity loads")
	assert_false(back.listen_to_voices, "the old listen value loads")
	assert_eq(no_file.device, "", "a missing settings.json gives the defaults")
	assert_almost_eq(no_file.sensitivity, 1.0, 0.0001, "the default sensitivity loads")
	assert_true(no_file.listen_to_voices, "the default listen value loads")
	assert_eq(broken.device, "", "an unreadable settings.json gives the defaults")
	assert_almost_eq(broken.sensitivity, 1.0, 0.0001, "an unreadable file gives the default sensitivity")
	assert_true(broken.listen_to_voices, "an unreadable file gives the default listen value")
