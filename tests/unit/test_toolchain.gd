extends GutTest


func test_engine_is_the_pinned_version() -> void:
	var v: Dictionary = Engine.get_version_info()
	assert_eq("%d.%d" % [v["major"], v["minor"]], "4.8")


func test_physics_engine_is_jolt() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")
