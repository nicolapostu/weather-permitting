extends GutTest
## Proves the harness fails a scene test run when a SCRIPT ERROR was logged in
## it, while this suite stays green. Each case runs GUT in a child process on a
## fixture that is not named test_*.gd, so the normal scene run skips it, and
## then asks the real tools/check.sh rule (--scan-log) about that run's log.

const FIXTURE_DIR: String = "res://tests/scene/fixtures/"
## Under reports/ rather than user://: every project on this machine shares
## user://, and two check runs at once would overwrite each other's logs.
const TMP_DIR: String = "res://reports/test_harness"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)


func _run_gut(fixture: String, tag: String) -> Dictionary:
	var log_path: String = TMP_DIR.path_join(tag + ".log")
	var xml_path: String = TMP_DIR.path_join(tag + ".xml")
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"-s", "addons/gut/gut_cmdln.gd",
		"-gtest=" + FIXTURE_DIR + fixture + ".gd",
		"-gexit",
		"-gjunit_xml_file=" + xml_path,
	]), out, true)
	var text: String = "\n".join(PackedStringArray(out))
	var file: FileAccess = FileAccess.open(log_path, FileAccess.WRITE)
	assert_ne(file, null, "wrote " + log_path)
	file.store_string(text)
	file.close()
	return {"code": code, "text": text, "log": log_path, "xml": xml_path}


## How many lines of a child's output hold an engine script error, counted as
## tools/check.sh counts them. The harness cannot see a child's output, so each
## case asserts the exact number it meant to cause: one more or one fewer fails.
func _script_error_lines(text: String) -> int:
	var count: int = 0
	for line: String in text.split("\n"):
		if line.contains("SCRIPT ERROR: "):
			count += 1
	return count


func _bash() -> String:
	for candidate: String in [
		"C:/Program Files/Git/bin/bash.exe",
		"/bin/bash",
		"/usr/bin/bash",
		"/usr/local/bin/bash",
	]:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


func _scan_log(log_path: String) -> int:
	var bash: String = _bash()
	assert_ne(bash, "", "bash is available to run tools/check.sh")
	var out: Array = []
	var check_sh: String = ProjectSettings.globalize_path("res://tools/check.sh")
	var global_log: String = ProjectSettings.globalize_path(log_path)
	return OS.execute(bash, PackedStringArray([check_sh, "--scan-log", global_log]), out, true)


func test_clean_scene_run_passes_and_its_log_is_clean() -> void:
	var run: Dictionary = _run_gut("clean_case", "clean")
	assert_eq(int(run["code"]), 0, "control fixture passes")
	assert_eq(_script_error_lines(str(run["text"])), 0, "control run logged no script error")
	assert_eq(_scan_log(str(run["log"])), 0, "the harness accepts a clean log")


func test_script_error_in_a_test_fails_the_scene_run() -> void:
	var run: Dictionary = _run_gut("script_error_case", "in_test")
	assert_ne(int(run["code"]), 0, "GUT exits non-zero when a test logs a script error")
	var text: String = str(run["text"])
	assert_true(text.contains("Unexpected Errors"), "GUT blames the test")
	assert_eq(_script_error_lines(text), 3, "one error in a test, one in a helper, one deferred")
	assert_true(text.contains("Cannot call method 'get_name' on a null value."))
	var xml: String = FileAccess.get_file_as_string(str(run["xml"]))
	assert_true(xml.contains("status=\"fail\""), "XML marks the test failed")
	assert_eq(_scan_log(str(run["log"])), 1, "the harness rejects the run")


func test_script_error_outside_a_test_still_fails_the_harness() -> void:
	# GUT only blames errors raised inside a test, so SCRIPT ERRORs logged in
	# before_all, before_each, after_each or after_all pass GUT with exit 0.
	# tools/check.sh must not call such a scene run green.
	var run: Dictionary = _run_gut("untracked_error_case", "hooks")
	assert_eq(int(run["code"]), 0, "GUT alone passes this fixture")
	var text: String = str(run["text"])
	assert_eq(_script_error_lines(text), 4, "one error in each of the four hooks")
	assert_false(text.contains("Unexpected Errors"), "GUT blamed no test")
	assert_eq(_scan_log(str(run["log"])), 1, "the harness rejects the run anyway")
