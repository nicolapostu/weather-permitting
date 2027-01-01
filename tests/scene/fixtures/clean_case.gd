extends GutTest
## A control fixture with no errors. Run on purpose by tests/scene/test_error_harness.gd.


func test_passes() -> void:
	assert_eq(2 + 2, 4)
