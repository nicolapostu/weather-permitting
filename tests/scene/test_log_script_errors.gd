extends GutTest
## Log's script-error counter must see the engine's real SCRIPT ERRORs and
## nothing else. They are caused in a child process: causing one in this process
## would, rightly, fail this very test through GUT's error tracker.

const PROBE: String = "res://tests/scene/fixtures/log_probe.gd"


func test_counter_sees_real_script_errors() -> void:
	var out: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"-s", PROBE,
	]), out, true)
	assert_eq(code, 0, "probe process exits cleanly")
	var text: String = "\n".join(PackedStringArray(out))
	assert_true(text.contains("count_reset=0"), "reset starts at zero")
	assert_true(text.contains("count_after_other_errors=0"), "push_error, push_warning and Log.error are not script errors")
	assert_true(text.contains("count_after_one=1"), "one real SCRIPT ERROR counts one")
	assert_true(text.contains("count_after_two=2"), "a second real SCRIPT ERROR counts two")


func test_counter_is_still_zero_in_this_clean_process() -> void:
	Log.reset_script_errors()
	assert_eq(Log.script_error_count(), 0)
