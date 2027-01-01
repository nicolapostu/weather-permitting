extends GutTest
## Log: levels, category on every call, a rotating file under user://logs.
## No Node, SceneTree, Time, OS, Input or randomness here.


func before_all() -> void:
	# Every project on this machine shares user://, so two check runs at once
	# would write the same game.log. This suite keeps its own folder, which
	# reports/.gdignore keeps out of the project's files.
	Log.log_dir = "res://reports/test_logs/unit"
	for file_name: String in _game_logs():
		DirAccess.remove_absolute(Log.log_dir.path_join(file_name))


func after_all() -> void:
	Log.log_dir = Log.DIR


func after_each() -> void:
	Log.min_level = Log.Level.DEBUG


func _last_line(path: String) -> String:
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.split("\n", false)
	assert_gt(lines.size(), 0, "log file has at least one line")
	return lines[lines.size() - 1]


func _game_logs() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for file_name: String in DirAccess.get_files_at(Log.log_dir):
		if file_name.begins_with("game") and file_name.ends_with(".log"):
			found.append(file_name)
	found.sort()
	return found


func test_live_file_sits_in_user_logs() -> void:
	var suite_dir: String = Log.log_dir
	Log.log_dir = Log.DIR
	assert_eq(Log.file_path(), "user://logs/game.log")
	assert_eq(Log.rotate_path(1), "user://logs/game.1.log")
	Log.log_dir = suite_dir


func test_every_level_and_category_is_written() -> void:
	Log.debug("unit_a", "d-msg")
	Log.info("unit_b", "i-msg")
	Log.warn("unit_c", "w-msg")
	Log.error("unit_d", "e-msg")
	var text: String = FileAccess.get_file_as_string(Log.file_path())
	assert_true(text.contains("[DEBUG] [unit_a] d-msg"))
	assert_true(text.contains("[INFO] [unit_b] i-msg"))
	assert_true(text.contains("[WARN] [unit_c] w-msg"))
	assert_true(text.contains("[ERROR] [unit_d] e-msg"))


func test_a_line_is_timestamp_level_category_message() -> void:
	Log.warn("unit_format", "hello 123")
	var line: String = _last_line(Log.file_path())
	var suffix: String = " [WARN] [unit_format] hello 123"
	assert_true(line.ends_with(suffix), line)
	# "2027-01-01T12:00:00" is 19 characters, then the space before the level.
	assert_eq(line.length() - suffix.length(), 19)
	assert_eq(line.split(" ")[0].length(), 19)


func test_min_level_drops_lower_lines() -> void:
	Log.min_level = Log.Level.WARN
	Log.info("unit_floor", "dropped-line")
	Log.warn("unit_floor", "kept-line")
	var text: String = FileAccess.get_file_as_string(Log.file_path())
	assert_false(text.contains("dropped-line"))
	assert_true(text.contains("[WARN] [unit_floor] kept-line"))


func test_rotation_keeps_the_folder_bounded() -> void:
	# Write more than the whole folder can hold: (KEEP + 2) files' worth.
	var chunk: String = "x".repeat(4000)
	var writes: int = int((Log.KEEP + 2) * Log.MAX_BYTES / 4000) + 10
	for i: int in writes:
		Log.info("rotate", chunk)
	# Exactly KEEP + 1 game logs exist: game.log and game.1.log .. game.KEEP.log.
	var expected: PackedStringArray = PackedStringArray()
	for index: int in Log.KEEP + 1:
		expected.append(Log.rotate_path(index).get_file())
		assert_true(FileAccess.file_exists(Log.rotate_path(index)), Log.rotate_path(index))
	assert_false(FileAccess.file_exists(Log.rotate_path(Log.KEEP + 1)))
	var found: PackedStringArray = _game_logs()
	expected.sort()
	assert_eq(found.size(), Log.KEEP + 1, "files: %s" % str(found))
	assert_eq(str(found), str(expected))
	# No file is over the cap, so the folder is over no more than (KEEP + 1) caps.
	var total: int = 0
	for index: int in Log.KEEP + 1:
		var size: int = FileAccess.get_file_as_bytes(Log.rotate_path(index)).size()
		assert_lte(size, Log.MAX_BYTES, "%s is %d bytes" % [Log.rotate_path(index), size])
		total += size
	assert_lte(total, (Log.KEEP + 1) * Log.MAX_BYTES)
	assert_gt(total, Log.MAX_BYTES, "writes really did roll the files over")


func test_script_error_counter_resets_to_zero() -> void:
	Log.reset_script_errors()
	assert_eq(Log.script_error_count(), 0)
