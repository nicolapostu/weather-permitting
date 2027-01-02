extends GutTest
## P2.8c: the in-build self-test's driver. The driver plays the whole first
## shift through joypad events only; this file runs it in the editor project so
## the normal check covers it, checks the figures match the P2.8a loop bot's
## run, and guards the driver's source against keyboard, mouse and action
## presses. Headless with --fixed-fps 60.

const FOLDER: String = "res://reports/test_shift_selftest"
const DRIVER_SOURCE: String = "res://src/selftest/shift_selftest.gd"
const RUN_SEED: int = 2027
const WANT_PAY: int = 249
const WANT_TIPS: int = 48
const WANT_FINES: int = 0
const WANT_OVERHEAD: int = 30
const WANT_TOTAL: int = 297
const WANT_HEADLINE: String = "echo.headline.all_well"
const WANT_SOAK_S: float = 28.0
const WANT_WIND_S: float = 210.2
const CLEANUP_FRAMES: int = 3

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_eq(result.errors.size(), 0, "content load errors: %s" % [result.messages()])
	_content = result.content


func before_each() -> void:
	InputActions.register()
	_neutral_pad()


func after_each() -> void:
	_neutral_pad()


## Returns the pad to rest through joypad events only, so the test itself never
## presses or releases an action directly.
func _neutral_pad() -> void:
	var axes: Array[JoyAxis] = [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]
	for axis: JoyAxis in axes:
		var motion: InputEventJoypadMotion = InputEventJoypadMotion.new()
		motion.axis = axis
		motion.axis_value = 0.0
		Input.parse_input_event(motion)
	var buttons: Array[JoyButton] = [JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_START]
	for button: JoyButton in buttons:
		var press: InputEventJoypadButton = InputEventJoypadButton.new()
		press.button_index = button
		press.pressed = false
		Input.parse_input_event(press)
	Input.flush_buffered_events()


func _frames(count: int) -> void:
	for _tick: int in count:
		await get_tree().physics_frame


func _clear_folder() -> void:
	var folders: Array[String] = [FOLDER, FOLDER.path_join("settings")]
	for folder: String in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		var dir: DirAccess = DirAccess.open(folder)
		if dir == null:
			continue
		for file_name: String in dir.get_files():
			if file_name.begins_with("company") and file_name.ends_with(".json"):
				DirAccess.remove_absolute(folder.path_join(file_name))
			if file_name.begins_with("settings.json"):
				DirAccess.remove_absolute(folder.path_join(file_name))


func test_the_driver_plays_the_first_shift_with_joypad_events_only() -> void:
	_clear_folder()
	var scene: ShiftScene = Boot.build_shift(_content, RUN_SEED, FOLDER)
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return
	scene.settings_folder = FOLDER.path_join(ShiftSelfTest.SETTINGS_SUBFOLDER)
	add_child(scene)
	var driver: ShiftSelfTest = ShiftSelfTest.new()
	driver.scene = scene
	driver.folder = FOLDER
	add_child(driver)
	var started_usec: int = Time.get_ticks_usec()
	var ok: bool = await driver.run()
	var elapsed_s: float = float(Time.get_ticks_usec() - started_usec) / 1000000.0
	assert_true(ok, "the driver succeeds: %s" % driver.failure)
	assert_eq(driver.failure, "", "no failure reason")
	assert_true(driver.results_matched, "the results screen equals the model's results line for line")
	assert_true(driver.keep_done, "the Laundry keep dry ticket is done")
	assert_eq(driver.pay_bob, WANT_PAY, "pay matches the P2.8a bot's run")
	assert_eq(driver.tips_bob, WANT_TIPS, "tips match the P2.8a bot's run")
	assert_eq(driver.fines_bob, WANT_FINES, "no fines, as in the P2.8a bot's run")
	assert_eq(driver.overhead_bob, WANT_OVERHEAD, "overhead matches the P2.8a bot's run")
	assert_eq(driver.total_bob, WANT_TOTAL, "total matches the P2.8a bot's run")
	assert_eq(driver.headline_key, WANT_HEADLINE, "headline matches the P2.8a bot's run")
	assert_almost_eq(driver.soak_done_s, WANT_SOAK_S, 0.0001, "soak done at 28.0 s")
	assert_almost_eq(driver.wind_done_s, WANT_WIND_S, 0.0001, "wind done at 210.2 s")
	assert_true(driver.settings_written, "the settings file was written under the self-test folder")
	assert_eq(driver.banked_money, WANT_TOTAL, "a fresh company banks the shift total")
	assert_eq(driver.save_money, driver.banked_money, "the saved company reads back the banked money")
	var company_path: String = FOLDER.path_join(CompanyStore.FILE_NAME)
	var settings_path: String = FOLDER.path_join(ShiftSelfTest.SETTINGS_SUBFOLDER).path_join(SettingsStore.FILE_NAME)
	assert_true(FileAccess.file_exists(company_path), "company.json landed in the self-test folder")
	assert_true(FileAccess.file_exists(settings_path), "settings.json landed in the self-test folder's settings subfolder")
	print("shift_selftest: joypad run in %.1f s wall | %s" % [elapsed_s, driver.signature])
	remove_child(driver)
	driver.free()
	remove_child(scene)
	scene.free()
	_neutral_pad()
	await _frames(CLEANUP_FRAMES)


func test_the_driver_source_uses_only_joypad_events() -> void:
	var source: String = FileAccess.get_file_as_string(DRIVER_SOURCE)
	assert_ne(source, "", "the driver source is readable")
	var banned: Array[String] = ["Input.action_press", "Input.action_release", "InputEventKey", "InputEventMouse", "InputEventAction", "KEY_"]
	for token: String in banned:
		assert_false(source.contains(token), "the driver source does not name %s" % token)
	var needed: Array[String] = ["InputEventJoypadMotion", "InputEventJoypadButton", "Input.parse_input_event"]
	for token: String in needed:
		assert_true(source.contains(token), "the driver uses %s" % token)
	print("shift_selftest: source scan found no keyboard, mouse or action press calls in %s" % DRIVER_SOURCE)


func test_selftest_arguments_and_the_absolute_folder_rule() -> void:
	assert_false(Boot.has_selftest(PackedStringArray([])), "no argument asks for no self-test")
	assert_false(Boot.has_selftest(PackedStringArray(["--smoke", "--shift-seed=7"])), "other arguments are not a self-test")
	assert_true(Boot.has_selftest(PackedStringArray(["--steam=fake", "--selftest=shift"])), "--selftest=shift asks for the self-test")
	assert_eq(Boot.parse_selftest(PackedStringArray(["--selftest=shift"])), "shift", "the self-test name is read")
	assert_eq(Boot.parse_selftest(PackedStringArray(["--selftest=one", "--selftest=shift"])), "shift", "the last --selftest= wins")
	assert_eq(Boot.parse_selftest(PackedStringArray(["--selftest="])), "", "an empty name reads empty")
	assert_eq(Boot.parse_selftest_folder(PackedStringArray([])), "", "no folder argument gives no folder")
	assert_eq(Boot.parse_selftest_folder(PackedStringArray(["--selftest-folder=user://selftest"])), "", "user:// is refused")
	assert_eq(Boot.parse_selftest_folder(PackedStringArray(["--selftest-folder=res://reports/selftest"])), "", "res:// is refused")
	assert_eq(Boot.parse_selftest_folder(PackedStringArray(["--selftest-folder=reports/selftest"])), "", "a relative path is refused")
	var absolute: String = ProjectSettings.globalize_path("res://reports/selftest_abs")
	assert_eq(Boot.parse_selftest_folder(PackedStringArray(["--selftest-folder=" + absolute])), absolute, "an absolute path is taken as it is")
	assert_eq(Boot.parse_selftest_folder(PackedStringArray(["--selftest-folder=/first", "--selftest-folder=" + absolute])), absolute, "the last --selftest-folder= wins")
	print("shift_selftest: arguments: --selftest=shift reads shift; --selftest-folder refuses user://, res:// and relative paths and takes absolute '%s'" % absolute)
