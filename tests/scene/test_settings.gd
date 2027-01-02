extends GutTest
## P2.7b: the settings panel and the live meter. The panel opens with the
## settings action, moves with Up/Down and Left/Right (keyboard and joypad),
## applies each change to Hearing and saves it at once, and a new store, panel
## and Hearing on the same folder read the same three values back. Headless
## with --fixed-fps 60; scratch files live under res://reports/, never user://.

const SCRATCH: String = "res://reports/test_settings_panel"
const PLAYER_SCENE: String = "res://src/game/player.tscn"
const METER_MIN_DB: float = -20.0
const METER_MAX_DB: float = 20.0
const ROW_IDS: Array[String] = ["device", "sensitivity", "listen"]
const STEP_S: float = 1.0 / 60.0

var _content: Content = null
var _tuning: TuningDef = null
var _world: Node3D = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "content load errors: %s" % [result.messages()])
	_content = result.content
	_tuning = _content.tuning


func before_each() -> void:
	InputActions.register()
	_world = Node3D.new()
	add_child_autofree(_world)


func after_each() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _folder(name: String) -> String:
	var folder: String = SCRATCH.path_join(name)
	_clean(folder)
	return folder


func _clean(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	_remove_tree(folder)


func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _make_hearing() -> Hearing:
	var hearing: Hearing = Hearing.new()
	hearing.configure(_content)
	_world.add_child(hearing)
	return hearing


func _make_panel(hearing: Hearing, store: SettingsStore) -> SettingsPanel:
	var panel: SettingsPanel = SettingsPanel.new()
	panel.configure(_content, hearing, store)
	_world.add_child(panel)
	return panel


func _prime_tracker(hearing: Hearing) -> bool:
	var samples: int = int(round(_tuning.hearing.noise_floor_steady_s / _tuning.hearing.interval_s))
	for _i: int in samples:
		hearing.feed_level(-30.0)
	return hearing._tracker != null


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _send_key(physical_keycode: Key, pressed: bool) -> void:
	_send(_key_event(physical_keycode, pressed))


func _button_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _send_button(button: JoyButton, pressed: bool) -> void:
	_send(_button_event(button, pressed))


func _axis_event(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _send_axis(axis: JoyAxis, value: float) -> void:
	_send(_axis_event(axis, value))
	if value != 0.0:
		_send(_axis_event(axis, 0.0))


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap_key(physical_keycode: Key) -> void:
	_send_key(physical_keycode, true)
	_send_key(physical_keycode, false)


func _tap_axis(axis: JoyAxis, value: float) -> void:
	_send_axis(axis, value)


func _tap_button(button: JoyButton) -> void:
	_send_button(button, true)
	_send_button(button, false)


func _settle(ticks: int) -> void:
	for _tick: int in ticks:
		await get_tree().physics_frame


func _make_player_with_floor() -> PlayerBody:
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	floor_shape.shape = box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_shape)
	_world.add_child(floor_body)
	var scene: PackedScene = load(PLAYER_SCENE) as PackedScene
	var player: PlayerBody = scene.instantiate() as PlayerBody
	player.configure(_content)
	player.position = Vector3(0.0, 0.05, 0.0)
	_world.add_child(player)
	return player


func _write_text(path: String, text: String) -> bool:
	var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		return false
	handle.store_string(text)
	var write_error: Error = handle.get_error()
	handle.close()
	return write_error == OK


func test_the_panel_opens_with_the_settings_action_and_consumes_movement() -> void:
	var folder: String = _folder("open_close")
	var store: SettingsStore = SettingsStore.new(folder)
	var hearing: Hearing = _make_hearing()
	var panel: SettingsPanel = _make_panel(hearing, store)
	var closed_at_start: bool = panel.is_open()
	var hidden_value_keys: Array[String] = panel.rows()
	_tap_key(KEY_ESCAPE)
	var open_with_key: bool = panel.is_open()
	var selected_at_open: String = panel.selected_row()
	_send_key(KEY_W, true)
	var forward_while_open: bool = Input.is_action_pressed(InputActions.MOVE_FORWARD)
	var vector_while_open: Vector2 = Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.MOVE_FORWARD, InputActions.MOVE_BACK)
	_send_key(KEY_W, false)
	_send_axis(JOY_AXIS_LEFT_Y, -1.0)
	var stick_while_open: bool = Input.is_action_pressed(InputActions.MOVE_FORWARD)
	var vector_after_stick: Vector2 = Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.MOVE_FORWARD, InputActions.MOVE_BACK)
	_tap_button(JOY_BUTTON_START)
	var closed_with_pad: bool = panel.is_open()
	_send_key(KEY_W, true)
	var forward_while_closed: bool = Input.is_action_pressed(InputActions.MOVE_FORWARD)
	_send_key(KEY_W, false)
	_tap_button(JOY_BUTTON_START)
	var open_with_pad: bool = panel.is_open()
	_tap_key(KEY_ESCAPE)
	var closed_with_key: bool = panel.is_open()
	print("settings panel: starts closed %s; Escape opens %s, selected '%s', rows %s; while open W held %s vector %s, stick held %s vector %s; Start closes %s; closed W held %s; Start opens %s; Escape closes %s; font %d px" % [str(closed_at_start), str(open_with_key), selected_at_open, str(hidden_value_keys), str(forward_while_open), str(vector_while_open), str(stick_while_open), str(vector_after_stick), str(closed_with_pad), str(forward_while_closed), str(open_with_pad), str(closed_with_key), SettingsPanel.FONT_SIZE])
	assert_false(closed_at_start, "the panel starts closed")
	assert_true(open_with_key, "Escape opens the panel")
	assert_eq(selected_at_open, "device", "the first row starts selected")
	assert_eq(hidden_value_keys, ROW_IDS, "rows are device, sensitivity, listen in order")
	assert_gte(SettingsPanel.FONT_SIZE, 18, "font size is at least 18 at 1280 by 800")
	assert_false(forward_while_open, "the open panel consumes W so the player does not walk")
	assert_eq(vector_while_open, Vector2.ZERO, "the movement vector is zero while the panel is open")
	assert_false(stick_while_open, "the open panel consumes the movement stick")
	assert_eq(vector_after_stick, Vector2.ZERO, "the movement vector stays zero after the stick")
	assert_false(closed_with_pad, "the controller Start closes the panel")
	assert_true(forward_while_closed, "a closed panel lets movement through")
	assert_true(open_with_pad, "the controller Start opens the panel")
	assert_false(closed_with_key, "Escape closes the panel again")


func test_rows_change_with_key_and_joypad_events_and_reach_hearing_and_store_at_once() -> void:
	var folder: String = _folder("navigation")
	var store: SettingsStore = SettingsStore.new(folder)
	var initial: Settings = Settings.new()
	initial.device = "Imaginary Mic"
	initial.sensitivity = 1.0
	initial.listen_to_voices = true
	assert_true(store.save(initial), "the starting settings are saved")
	var hearing: Hearing = _make_hearing()
	var panel: SettingsPanel = _make_panel(hearing, store)
	_tap_key(KEY_ESCAPE)
	var device_kept: String = panel.value_text("device")
	var device_kept_store: String = store.load_settings().device
	var tracker_before_device: bool = _prime_tracker(hearing)
	_tap_key(KEY_RIGHT)
	var device_after_key: String = panel.value_text("device")
	var device_store_after_key: String = store.load_settings().device
	var restart_after_key: bool = hearing._tracker == null
	var tracker_before_pad: bool = _prime_tracker(hearing)
	_tap_axis(JOY_AXIS_LEFT_X, -1.0)
	var device_after_pad: String = panel.value_text("device")
	var device_store_after_pad: String = store.load_settings().device
	var restart_after_pad: bool = hearing._tracker == null
	_tap_key(KEY_DOWN)
	var on_sensitivity: String = panel.selected_row()
	var sensitivity_start: String = panel.value_text("sensitivity")
	_tap_key(KEY_RIGHT)
	var sens_key: float = hearing.sensitivity
	var sens_key_store: float = store.load_settings().sensitivity
	var sens_key_text: String = panel.value_text("sensitivity")
	_tap_axis(JOY_AXIS_LEFT_X, 1.0)
	var sens_pad_right: float = hearing.sensitivity
	var sens_pad_right_store: float = store.load_settings().sensitivity
	_tap_axis(JOY_AXIS_LEFT_X, -1.0)
	var sens_pad_left: float = hearing.sensitivity
	var sens_pad_left_store: float = store.load_settings().sensitivity
	_tap_key(KEY_LEFT)
	var sens_key_left: float = hearing.sensitivity
	var sens_key_left_store: float = store.load_settings().sensitivity
	_tap_axis(JOY_AXIS_LEFT_Y, 1.0)
	var on_listen: String = panel.selected_row()
	var listen_start: String = panel.value_text("listen")
	_tap_key(KEY_RIGHT)
	var listen_key_off: bool = hearing.listen_to_voices
	var listen_key_off_store: bool = store.load_settings().listen_to_voices
	var listen_key_off_text: String = panel.value_text("listen")
	_tap_axis(JOY_AXIS_LEFT_X, -1.0)
	var listen_pad_on: bool = hearing.listen_to_voices
	var listen_pad_on_store: bool = store.load_settings().listen_to_voices
	_tap_key(KEY_LEFT)
	var listen_key_left_off: bool = hearing.listen_to_voices
	var listen_key_left_store: bool = store.load_settings().listen_to_voices
	_tap_key(KEY_UP)
	var up_key_row: String = panel.selected_row()
	_tap_axis(JOY_AXIS_LEFT_Y, -1.0)
	var up_pad_row: String = panel.selected_row()
	print("settings panel: imaginary saved device shown '%s' (store '%s'); key Right -> device '%s' store '%s' tracker reset %s; pad Left -> device '%s' store '%s' tracker reset %s; Down key -> row '%s'; sensitivity '%s' key Right -> hearing %.2f store %.2f text '%s'; pad Right -> %.2f/%.2f, pad Left -> %.2f/%.2f, key Left -> %.2f/%.2f; pad Down -> row '%s' listen '%s'; key Right -> hearing %s store %s text '%s'; pad Left -> %s/%s; key Left -> %s/%s; key Up -> row '%s'; pad Up -> row '%s'" % [device_kept, device_kept_store, device_after_key, device_store_after_key, str(restart_after_key), device_after_pad, device_store_after_pad, str(restart_after_pad), on_sensitivity, sensitivity_start, sens_key, sens_key_store, sens_key_text, sens_pad_right, sens_pad_right_store, sens_pad_left, sens_pad_left_store, sens_key_left, sens_key_left_store, on_listen, listen_start, str(listen_key_off), str(listen_key_off_store), listen_key_off_text, str(listen_pad_on), str(listen_pad_on_store), str(listen_key_left_off), str(listen_key_left_store), up_key_row, up_pad_row])
	assert_eq(device_kept, "Imaginary Mic", "the saved device name is kept and shown even when the list does not have it")
	assert_eq(device_kept_store, "Imaginary Mic")
	assert_true(tracker_before_device, "the tracker was primed before the device changed")
	assert_eq(device_after_key, _content.text("settings.device.default"), "key Right cycles from the saved name to the default")
	assert_eq(device_store_after_key, "", "the device change is stored at once")
	assert_true(restart_after_key, "the device change restarts the input: the tracker was reset")
	assert_true(tracker_before_pad, "the tracker was primed again")
	assert_eq(device_after_pad, "Default", "pad Left cycles from the system default to the listed device")
	assert_eq(device_store_after_pad, "Default", "the pad device change is stored at once")
	assert_true(restart_after_pad, "the pad device change restarts the input")
	assert_eq(on_sensitivity, "sensitivity", "Down chooses sensitivity")
	assert_eq(sensitivity_start, "1.0")
	assert_almost_eq(sens_key, 1.1, 0.0001, "key Right raises sensitivity by 0.1")
	assert_almost_eq(sens_key_store, 1.1, 0.0001, "the sensitivity change is stored at once")
	assert_eq(sens_key_text, "1.1")
	assert_almost_eq(sens_pad_right, 1.2, 0.0001, "pad Right raises sensitivity by 0.1")
	assert_almost_eq(sens_pad_right_store, 1.2, 0.0001, "the pad change is stored at once")
	assert_almost_eq(sens_pad_left, 1.1, 0.0001, "pad Left lowers sensitivity by 0.1")
	assert_almost_eq(sens_pad_left_store, 1.1, 0.0001)
	assert_almost_eq(sens_key_left, 1.0, 0.0001, "key Left lowers sensitivity by 0.1")
	assert_almost_eq(sens_key_left_store, 1.0, 0.0001)
	assert_eq(on_listen, "listen", "pad Down chooses listen")
	assert_eq(listen_start, _content.text("settings.value.on"))
	assert_false(listen_key_off, "key Right turns listen off on Hearing at once")
	assert_false(listen_key_off_store, "key Right turns listen off in the store at once")
	assert_eq(listen_key_off_text, _content.text("settings.value.off"))
	assert_true(listen_pad_on, "pad Left turns listen on again")
	assert_true(listen_pad_on_store)
	assert_false(listen_key_left_off, "key Left turns listen off again")
	assert_false(listen_key_left_store)
	assert_eq(up_key_row, "sensitivity", "key Up moves up a row")
	assert_eq(up_pad_row, "device", "pad Up moves up a row")


func test_every_setting_survives_a_restart() -> void:
	var folder: String = _folder("restart")
	var store: SettingsStore = SettingsStore.new(folder)
	var hearing: Hearing = _make_hearing()
	var panel: SettingsPanel = _make_panel(hearing, store)
	_tap_key(KEY_ESCAPE)
	_tap_key(KEY_RIGHT)
	_tap_key(KEY_DOWN)
	_tap_key(KEY_RIGHT)
	_tap_key(KEY_RIGHT)
	_tap_key(KEY_RIGHT)
	_tap_key(KEY_DOWN)
	_tap_key(KEY_RIGHT)
	var first_device: String = panel.value_text("device")
	var first_sensitivity: float = hearing.sensitivity
	var first_listen: bool = hearing.listen_to_voices
	var saved_device: String = store.load_settings().device
	var saved_sensitivity: float = store.load_settings().sensitivity
	var saved_listen: bool = store.load_settings().listen_to_voices
	var store_again: SettingsStore = SettingsStore.new(folder)
	var reloaded: Settings = store_again.load_settings()
	var hearing_again: Hearing = _make_hearing()
	var primed_before_configure: bool = _prime_tracker(hearing_again)
	var panel_again: SettingsPanel = SettingsPanel.new()
	panel_again.configure(_content, hearing_again, store_again)
	_world.add_child(panel_again)
	var tracker_reset_by_configure: bool = hearing_again._tracker == null
	var again_device: String = panel_again.value_text("device")
	var again_sensitivity: String = panel_again.value_text("sensitivity")
	var again_listen: String = panel_again.value_text("listen")
	print("settings panel restart: changed -> device '%s', hearing sensitivity %.2f, listen %s; store device '%s' sensitivity %.2f listen %s; new store reloaded device '%s' sensitivity %.2f listen %s; new panel shows '%s' / '%s' / '%s'; new hearing sensitivity %.2f listen %s tracker reset by configure %s" % [first_device, first_sensitivity, str(first_listen), saved_device, saved_sensitivity, str(saved_listen), reloaded.device, reloaded.sensitivity, str(reloaded.listen_to_voices), again_device, again_sensitivity, again_listen, hearing_again.sensitivity, str(hearing_again.listen_to_voices), str(tracker_reset_by_configure)])
	assert_eq(first_device, "Default", "the device was changed to a listed device")
	assert_almost_eq(first_sensitivity, 1.3, 0.0001, "sensitivity was raised three steps to 1.3")
	assert_false(first_listen, "listen was turned off")
	assert_eq(saved_device, "Default", "the store holds the device")
	assert_almost_eq(saved_sensitivity, 1.3, 0.0001, "the store holds the sensitivity")
	assert_false(saved_listen, "the store holds listen off")
	assert_eq(reloaded.device, "Default", "a new store reads the device back")
	assert_almost_eq(reloaded.sensitivity, 1.3, 0.0001, "a new store reads the sensitivity back")
	assert_false(reloaded.listen_to_voices, "a new store reads listen off back")
	assert_true(primed_before_configure, "the new hearing had a tracker before configure")
	assert_true(tracker_reset_by_configure, "configure applied the saved device through restart_input")
	assert_eq(again_device, "Default", "a new panel shows the saved device")
	assert_eq(again_sensitivity, "1.3", "a new panel shows the saved sensitivity")
	assert_eq(again_listen, _content.text("settings.value.off"), "a new panel shows listen off")
	assert_almost_eq(hearing_again.sensitivity, 1.3, 0.0001, "the saved sensitivity is applied to the new Hearing")
	assert_false(hearing_again.listen_to_voices, "the saved listen value is applied to the new Hearing")


func test_the_meter_follows_heard_db_and_its_shouting_line_sits_at_shout_db() -> void:
	var folder: String = _folder("meter")
	var store: SettingsStore = SettingsStore.new(folder)
	var hearing: Hearing = _make_hearing()
	var panel: SettingsPanel = _make_panel(hearing, store)
	_tap_key(KEY_ESCAPE)
	var bar: Rect2 = panel.meter_bar_rect()
	var meter_open: bool = panel.is_open()
	hearing.fake_enabled = true
	hearing.fake_db = 12.0
	var meter_12: float = panel.meter_level()
	var heard_12: float = hearing.heard_db()
	var x_12: float = panel.meter_level_x()
	hearing.fake_db = -8.0
	var meter_soft: float = panel.meter_level()
	var x_soft: float = panel.meter_level_x()
	hearing.fake_db = 31.0
	var meter_high: float = panel.meter_level()
	var x_high: float = panel.meter_level_x()
	hearing.fake_enabled = false
	hearing.sensitivity = 1.5
	var samples: int = int(round(_tuning.hearing.noise_floor_steady_s / _tuning.hearing.interval_s))
	for _i: int in samples:
		hearing.feed_level(-30.0)
	for _i: int in 40:
		hearing.feed_level(-20.0)
	for _i: int in 10:
		hearing.feed_level(-6.0)
	var heard_tracker: float = hearing.heard_db()
	var relative_tracker: float = hearing.relative_db()
	var meter_tracker: float = panel.meter_level()
	var shout_db: float = panel.meter_shout_db()
	var shout_x: float = panel.meter_shout_line_x()
	var want_shout_x: float = bar.position.x + (hearing.shout_db - METER_MIN_DB) / (METER_MAX_DB - METER_MIN_DB) * bar.size.x
	var want_x_12: float = bar.position.x + (12.0 - METER_MIN_DB) / (METER_MAX_DB - METER_MIN_DB) * bar.size.x
	var soft_rect: Rect2 = panel.meter_soft_band_rect()
	var soft_min: float = _tuning.hearing.soft_min_db
	var soft_max: float = _tuning.hearing.soft_max_db
	var want_soft_left: float = bar.position.x + (soft_min - METER_MIN_DB) / (METER_MAX_DB - METER_MIN_DB) * bar.size.x
	var want_soft_right: float = bar.position.x + (soft_max - METER_MIN_DB) / (METER_MAX_DB - METER_MIN_DB) * bar.size.x
	print("settings meter: open %s, bar x %.1f w %.1f, range %.0f..%.0f dB; fake +12 -> meter %.2f heard %.2f x %.2f (want %.2f); fake -8 -> %.2f x %.2f; fake +31 -> %.2f x %.2f (bar end %.2f); tracker relative %.2f x sensitivity 1.5 -> heard %.2f meter %.2f; shouting line at %.2f dB x %.2f (want %.2f); soft band x %.2f..%.2f (want %.2f..%.2f)" % [str(meter_open), bar.position.x, bar.size.x, METER_MIN_DB, METER_MAX_DB, meter_12, heard_12, x_12, want_x_12, meter_soft, x_soft, meter_high, x_high, bar.position.x + bar.size.x, relative_tracker, heard_tracker, meter_tracker, shout_db, shout_x, want_shout_x, soft_rect.position.x, soft_rect.position.x + soft_rect.size.x, want_soft_left, want_soft_right])
	assert_true(meter_open, "the panel is open so the meter is drawn")
	assert_gt(bar.size.x, 0.0, "the meter bar has a width")
	assert_almost_eq(meter_12, 12.0, 0.001, "the meter follows heard_db: fake +12 dB")
	assert_almost_eq(heard_12, 12.0, 0.001, "heard_db reports the fake")
	assert_almost_eq(x_12, want_x_12, 0.001, "+12 dB sits where the -20..+20 bar puts it")
	assert_almost_eq(meter_soft, -8.0, 0.001, "the meter follows heard_db: fake -8 dB")
	assert_lt(x_soft, x_12, "-8 dB sits left of +12 dB on the bar")
	assert_almost_eq(meter_high, 31.0, 0.001, "the meter follows heard_db: fake +31 dB")
	assert_almost_eq(x_high, bar.position.x + bar.size.x, 0.001, "above +20 dB the meter pins to the end of the bar")
	assert_almost_eq(relative_tracker, 14.0, 0.01, "the tracker's relative level is 14 dB")
	assert_almost_eq(heard_tracker, clampf(relative_tracker * 1.5, -31.75, 31.75), 0.001, "heard_db multiplies the tracker level by sensitivity and clamps")
	assert_almost_eq(meter_tracker, heard_tracker, 0.001, "the meter follows heard_db with the tracker and sensitivity")
	assert_almost_eq(shout_db, hearing.shout_db, 0.001, "the shouting line is at hearing.shout_db")
	assert_almost_eq(hearing.shout_db, _tuning.hearing.shout_db, 0.001, "hearing.shout_db is the content shouting line")
	assert_almost_eq(shout_x, want_shout_x, 0.001, "the shouting line sits at shout_db on the -20..+20 bar")
	assert_almost_eq(soft_rect.position.x, want_soft_left, 0.001, "the soft band starts at soft_min_db")
	assert_almost_eq(soft_rect.position.x + soft_rect.size.x, want_soft_right, 0.001, "the soft band ends at soft_max_db")
	assert_gt(soft_rect.size.x, 0.0, "the soft band is marked")


## P2.7b: a movement key held as the panel opens is released, so the player
## stops within the dry limit instead of walking on behind the panel.
func test_a_held_w_key_does_not_move_the_player_after_the_panel_opens() -> void:
	var folder: String = _folder("held_open")
	var store: SettingsStore = SettingsStore.new(folder)
	var hearing: Hearing = _make_hearing()
	var panel: SettingsPanel = _make_panel(hearing, store)
	var player: PlayerBody = _make_player_with_floor()
	await _settle(30)
	var resting: Vector3 = player.global_position
	_send_key(KEY_W, true)
	await _settle(30)
	var walking: Vector3 = player.global_position
	var walked_before_open: float = Vector2(walking.x - resting.x, walking.z - resting.z).length()
	var action_before_open: bool = Input.is_action_pressed(InputActions.MOVE_FORWARD)
	_tap_key(KEY_ESCAPE)
	var open_ok: bool = panel.is_open()
	var action_after_open: bool = Input.is_action_pressed(InputActions.MOVE_FORWARD)
	var at_open: Vector3 = player.global_position
	await _settle(30)
	var after: Vector3 = player.global_position
	var moved_after_open: float = Vector2(after.x - at_open.x, after.z - at_open.z).length()
	_send_key(KEY_W, false)
	var limit: float = _tuning.ground.stop_dry_m
	print("settings panel held key: W held 30 frames walked %.2f m (action pressed %s); Escape opens %s, action after open %s; 30 frames after open moved %.2f m (limit %.1f); player at (%.2f, %.2f) -> (%.2f, %.2f)" % [walked_before_open, str(action_before_open), str(open_ok), str(action_after_open), moved_after_open, limit, at_open.x, at_open.z, after.x, after.z])
	assert_true(action_before_open, "W is being held as the panel opens")
	assert_gt(walked_before_open, 0.0, "the player walked while W was held before the panel opened")
	assert_true(open_ok, "Escape opens the panel")
	assert_false(action_after_open, "opening the panel releases the held movement action")
	assert_lte(moved_after_open, limit, "after opening the player moves no more than ground.stop_dry_m")


## P2.7b: a sensitivity saved as 1.25, which is not a multiple of the 0.1 step,
## is shown as stored rather than rounded to one decimal.
func test_a_saved_sensitivity_that_is_not_a_multiple_of_a_tenth_is_shown_as_stored() -> void:
	var folder: String = _folder("stored_sensitivity")
	DirAccess.make_dir_recursive_absolute(folder)
	var saved: Dictionary = {"device": "", "sensitivity": 1.25, "listen_to_voices": true}
	var wrote: bool = _write_text(folder.path_join("settings.json"), JSON.stringify(saved))
	var store: SettingsStore = SettingsStore.new(folder)
	var loaded: Settings = store.load_settings()
	var hearing: Hearing = _make_hearing()
	var panel: SettingsPanel = _make_panel(hearing, store)
	var text: String = panel.value_text("sensitivity")
	var applied: float = hearing.sensitivity
	print("settings panel sensitivity display: settings.json sensitivity 1.25 -> store %.2f, hearing %.2f, panel shows '%s'" % [loaded.sensitivity, applied, text])
	assert_true(wrote, "settings.json holding sensitivity 1.25 was written")
	assert_almost_eq(loaded.sensitivity, 1.25, 0.0001, "the store reads the saved sensitivity 1.25 back")
	assert_almost_eq(applied, 1.25, 0.0001, "the panel applies the stored sensitivity to Hearing")
	assert_eq(text, "1.25", "the panel shows the stored sensitivity without rounding")
