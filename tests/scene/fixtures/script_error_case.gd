extends GutTest
## Not named test_*.gd on purpose: GUT's directory run skips it. It is run on
## purpose, by tests/scene/test_* proof tests, to see how a script error is
## reported.


func test_a_error_in_method() -> void:
	var n: Node = null
	n.get_name()
	assert_true(true)


func test_b_error_in_helper() -> void:
	_helper_boom()
	assert_true(true)


func _helper_boom() -> void:
	var d: Dictionary = {}
	var v: Variant = d["missing"]
	print(v)


func test_c_error_in_deferred() -> void:
	_spawn_boom_node()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(true)


class BoomNode extends Node:
	func _process(_delta: float) -> void:
		var arr: Array[int] = [1]
		var w: int = arr[7]
		print(w)
		queue_free()


func _spawn_boom_node() -> void:
	add_child_autofree(BoomNode.new())
