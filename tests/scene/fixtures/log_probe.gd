extends SceneTree
## Child process for tests/scene/test_log_script_errors.gd. Causes real engine
## errors on purpose and prints what Log counts. The errors live in helper
## functions because a GDScript error aborts only the function it happened in.


func _cause_script_error() -> void:
	var n: Node = null
	n.get_name()


func _initialize() -> void:
	Log.log_dir = "res://reports/test_logs/probe"
	Log.install()
	Log.reset_script_errors()
	print("count_reset=", Log.script_error_count())
	push_error("not a script error")
	push_warning("not a script error either")
	Log.error("probe", "our own error line")
	print("count_after_other_errors=", Log.script_error_count())
	_cause_script_error()
	print("count_after_one=", Log.script_error_count())
	_cause_script_error()
	print("count_after_two=", Log.script_error_count())
	quit(0)
