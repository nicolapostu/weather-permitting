extends GutTest
## Not named test_*.gd on purpose. Every hook here runs outside GUT's per-test
## error window, so the engine logs SCRIPT ERROR but GUT blames no test.


func before_all() -> void:
	_cause()


func before_each() -> void:
	_cause()


func after_each() -> void:
	_cause()


func after_all() -> void:
	_cause()


func _cause() -> void:
	var n: Node = null
	n.get_name()


func test_passes_despite_logged_errors() -> void:
	assert_eq(2 + 2, 4)
