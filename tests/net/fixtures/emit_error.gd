extends SceneTree
## Real process for tests/net/test_harness_script_errors.sh. With "-- --error" it
## causes one engine SCRIPT ERROR; otherwise it is clean. Prints what Log counted.


func _cause_script_error() -> void:
	var n: Node = null
	n.get_name()


func _initialize() -> void:
	Log.install()
	Log.reset_script_errors()
	if "--error" in OS.get_cmdline_user_args():
		_cause_script_error()
	print("log_script_errors=", Log.script_error_count())
	quit(0)
