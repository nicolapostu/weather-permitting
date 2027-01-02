extends GutTest
## P2.9: tuning panel and performance overlay. Headless, synthetic input only.
## Every test puts content/tuning.json back exactly as it found it.

const TUNING_PATH: String = "res://content/tuning.json"
const TEMP_PATH: String = "res://content/tuning.json.tmp"
const CONTENT_DIR: String = "res://content"
const CHANGED_PATH: String = "cloud_sizes[0].radius_m"

var _original_text: String = ""
var _content: Content = null
var _panel: TuningPanel = null
var _overlay: PerfOverlay = null


func before_all() -> void:
	_original_text = FileAccess.get_file_as_string(TUNING_PATH)
	assert_ne(_original_text, "", "could read %s" % TUNING_PATH)


func before_each() -> void:
	InputActions.register()
	_set_gut_overlay_visible(false)
	_clear_input()
	_write_file(_original_text)
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert_true(loaded.is_ok(), "content loads before the test: %s" % [loaded.messages()])
	_content = loaded.content
	PerfOverlay.last_ground_step_ms = -1.0
	_panel = TuningPanel.new()
	add_child_autofree(_panel)
	_panel.configure(_content)


func after_each() -> void:
	_clear_input()
	_restore_original()
	PerfOverlay.last_ground_step_ms = -1.0


func after_all() -> void:
	_restore_original()
	_set_gut_overlay_visible(true)
	PerfOverlay.last_ground_step_ms = -1.0


## The top-level keys of a tuning.json text that hold at least one number, in
## file order, read with JSON so the answer does not depend on TuningFile. A new
## block in content then needs no change here.
func _numeric_sections(text: String) -> Array[String]:
	var out: Array[String] = []
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return out
	if not (json.data is Dictionary):
		return out
	var root: Dictionary = json.data as Dictionary
	for key: Variant in root.keys():
		if _holds_number(root[key]):
			out.append(str(key))
	return out


func _holds_number(value: Variant) -> bool:
	var kind: int = typeof(value)
	if kind == TYPE_FLOAT or kind == TYPE_INT:
		return true
	if kind == TYPE_DICTIONARY:
		var dict: Dictionary = value as Dictionary
		for key: Variant in dict.keys():
			if _holds_number(dict[key]):
				return true
	if kind == TYPE_ARRAY:
		var array: Array = value as Array
		for item: Variant in array:
			if _holds_number(item):
				return true
	return false


func test_the_panel_holds_one_slider_per_numeric_leaf_and_prints_count_and_sections() -> void:
	var leaves: Array[TuningFile.Leaf] = TuningFile.new(_original_text).leaves()
	var sliders: Array[HSlider] = []
	_collect_sliders(_panel, sliders)
	var sections: Array[String] = _panel.sections()
	print("tuning panel: %d sliders for %d numeric leaves in %d sections: %s" % [sliders.size(), leaves.size(), sections.size(), ", ".join(sections)])
	assert_eq(sliders.size(), leaves.size(), "one slider per numeric leaf of content/tuning.json")
	assert_eq(_panel.leaf_count(), leaves.size(), "the panel lists every leaf")
	assert_eq(sections, _numeric_sections(_original_text), "sections in file order: %s" % [", ".join(sections)])
	for leaf: TuningFile.Leaf in leaves:
		var slider: HSlider = _panel.slider_for(leaf.path)
		assert_not_null(slider, "slider for %s" % leaf.path)
		if slider == null:
			continue
		var bounds: Vector2 = TuningPanel.range_for(leaf)
		assert_almost_eq(slider.min_value, bounds.x, 0.0001, "low for %s" % leaf.path)
		assert_almost_eq(slider.max_value, bounds.y, 0.0001, "high for %s" % leaf.path)
		assert_eq(_panel.value_text(leaf.path), leaf.text, "shown value matches the file for %s" % leaf.path)
		assert_almost_eq(slider.value, leaf.value, 0.001, "slider shows the value for %s" % leaf.path)
	var labels: Array[Label] = _panel.all_labels()
	assert_gt(labels.size(), leaves.size(), "the panel has labels beside the sliders")
	for label: Label in labels:
		assert_gte(label.get_theme_font_size("font_size"), 18, "text is at least 18 px on %s" % label.name)
	var negative: TuningFile.Leaf = TuningFile.new(_original_text).leaf("ground.temp_min")
	assert_not_null(negative)
	var negative_bounds: Vector2 = TuningPanel.range_for(negative)
	assert_almost_eq(negative_bounds.x, -200.0, 0.0001, "a negative starting value runs from twice itself")
	assert_almost_eq(negative_bounds.y, 1.0, 0.0001, "the high end is at least 1")


func test_every_path_can_be_set_and_read_back_on_the_live_tuning() -> void:
	var leaves: Array[TuningFile.Leaf] = TuningFile.new(_original_text).leaves()
	var checked: int = 0
	for leaf: TuningFile.Leaf in leaves:
		assert_true(_panel.has_live_setter(leaf.path), "live setter for %s" % leaf.path)
		var before: float = _live_get(_content.tuning, leaf.path)
		assert_almost_eq(before, leaf.value, 0.000001, "live value before for %s" % leaf.path)
		var step: float = TuningPanel.step_for(leaf.is_integer, before)
		var wanted: float = before + step
		var accepted: bool = _panel.set_value(leaf.path, wanted)
		assert_true(accepted, "set_value accepted for %s" % leaf.path)
		var read_back: float = _live_get(_content.tuning, leaf.path)
		assert_almost_eq(read_back, wanted, 0.000001, "live value read back for %s" % leaf.path)
		assert_eq(_panel.error_lines().size(), 0, "no loader error for %s: %s" % [leaf.path, _panel.error_lines()])
		checked += 1
	print("tuning panel: %d of %d paths set and read back on the live Content.tuning" % [checked, leaves.size()])
	assert_eq(checked, leaves.size())


func test_f1_opens_and_closes_the_panel_and_so_does_controller_back() -> void:
	assert_false(_panel.is_open(), "the panel starts closed")
	_tap_key(KEY_F1)
	await _settle(1)
	assert_true(_panel.is_open(), "F1 opens the panel")
	_tap_key(KEY_F1)
	await _settle(1)
	assert_false(_panel.is_open(), "F1 closes the panel")
	_tap_button(JOY_BUTTON_BACK)
	await _settle(1)
	assert_true(_panel.is_open(), "controller Back opens the panel")
	_tap_button(JOY_BUTTON_BACK)
	await _settle(1)
	assert_false(_panel.is_open(), "controller Back closes the panel")
	print("tuning panel: F1 and controller Back open and close it")


func test_a_key_press_moves_the_selection_and_changes_a_float_by_one_step() -> void:
	await _open_panel()
	assert_eq(_panel.selected_path(), CHANGED_PATH, "the first leaf is selected when the panel opens")
	_tap_key(KEY_DOWN)
	await _settle(1)
	assert_eq(_panel.selected_path(), "cloud_sizes[0].lift_n", "down chooses the next slider")
	_tap_key(KEY_UP)
	await _settle(1)
	assert_eq(_panel.selected_path(), CHANGED_PATH, "up chooses the previous slider")
	_send(_axis_event(JOY_AXIS_LEFT_Y, 1.0))
	_send(_axis_event(JOY_AXIS_LEFT_Y, 0.0))
	await _settle(1)
	assert_eq(_panel.selected_path(), "cloud_sizes[0].lift_n", "the left stick chooses the next slider")
	_send(_axis_event(JOY_AXIS_LEFT_Y, -1.0))
	_send(_axis_event(JOY_AXIS_LEFT_Y, 0.0))
	await _settle(1)
	assert_eq(_panel.selected_path(), CHANGED_PATH, "the left stick chooses the previous slider")
	var old_leaf: TuningFile.Leaf = TuningFile.new(_original_text).leaf(CHANGED_PATH)
	assert_not_null(old_leaf)
	if old_leaf == null:
		return
	assert_eq(old_leaf.text, "0.7")
	_tap_key(KEY_RIGHT)
	await _settle(1)
	assert_almost_eq(_content.tuning.cloud_sizes[0].radius_m, 0.8, 0.000001, "the live tuning has the new value at once")
	var on_disk: String = FileAccess.get_file_as_string(TUNING_PATH)
	var new_leaf: TuningFile.Leaf = TuningFile.new(on_disk).leaf(CHANGED_PATH)
	assert_not_null(new_leaf)
	if new_leaf == null:
		return
	assert_eq(new_leaf.text, "0.8", "the file on disk holds the new value")
	_check_only_number_changed(_original_text, on_disk, old_leaf, "0.8")
	assert_almost_eq(_panel.slider_for(CHANGED_PATH).value, 0.8, 0.0001, "the slider shows the new value")
	assert_eq(_panel.value_text(CHANGED_PATH), "0.8", "the value beside it shows the new value")
	var restarted: ContentLoadResult = ContentLoader.load_all()
	assert_true(restarted.is_ok(), "a fresh load reads the changed file: %s" % [restarted.messages()])
	assert_almost_eq(restarted.content.tuning.cloud_sizes[0].radius_m, 0.8, 0.000001, "a restart reads the new value")
	print("tuning panel: changed %s: old '%s' new '%s'" % [CHANGED_PATH, old_leaf.text, new_leaf.text])
	_print_git_diff(_original_text, on_disk)


func test_a_key_press_with_run_held_changes_by_ten_steps() -> void:
	await _open_panel()
	assert_eq(_panel.selected_path(), CHANGED_PATH)
	var old_leaf: TuningFile.Leaf = TuningFile.new(_original_text).leaf(CHANGED_PATH)
	assert_not_null(old_leaf)
	if old_leaf == null:
		return
	_send(_key_event(KEY_SHIFT, true))
	await _settle(1)
	assert_true(Input.is_action_pressed(InputActions.RUN), "shift holds run")
	_tap_key(KEY_RIGHT)
	_send(_key_event(KEY_SHIFT, false))
	await _settle(1)
	assert_almost_eq(_content.tuning.cloud_sizes[0].radius_m, 1.7, 0.000001, "0.7 plus ten steps of 0.1")
	assert_eq(_panel.value_text(CHANGED_PATH), "1.7")
	var on_disk: String = FileAccess.get_file_as_string(TUNING_PATH)
	var new_leaf: TuningFile.Leaf = TuningFile.new(on_disk).leaf(CHANGED_PATH)
	assert_not_null(new_leaf)
	if new_leaf == null:
		return
	assert_eq(new_leaf.text, "1.7", "ten steps written as one number")
	_check_only_number_changed(_original_text, on_disk, old_leaf, "1.7")
	print("tuning panel: with run held %s: old '%s' new '%s'" % [CHANGED_PATH, old_leaf.text, new_leaf.text])
	_tap_key(KEY_LEFT)
	await _settle(1)
	assert_almost_eq(_content.tuning.cloud_sizes[0].radius_m, 1.6, 0.000001, "one step left without run")
	assert_eq(_panel.value_text(CHANGED_PATH), "1.6")


func test_an_integer_leaf_steps_by_one_and_stays_an_integer() -> void:
	await _open_panel()
	assert_true(_panel.select_path("pay.base"), "select pay.base")
	var old_leaf: TuningFile.Leaf = TuningFile.new(_original_text).leaf("pay.base")
	assert_not_null(old_leaf)
	if old_leaf == null:
		return
	assert_true(old_leaf.is_integer, "pay.base is an integer in the file")
	_tap_key(KEY_RIGHT)
	await _settle(1)
	assert_eq(_content.tuning.pay.base, 56, "an integer leaf steps by 1 on the live tuning")
	var on_disk: String = FileAccess.get_file_as_string(TUNING_PATH)
	var new_leaf: TuningFile.Leaf = TuningFile.new(on_disk).leaf("pay.base")
	assert_not_null(new_leaf)
	if new_leaf == null:
		return
	assert_eq(new_leaf.text, "56", "an integer stays an integer, no decimal point added")
	assert_true(new_leaf.is_integer, "it is still an integer token")
	assert_eq(_panel.value_text("pay.base"), "56")
	_check_only_number_changed(_original_text, on_disk, old_leaf, "56")
	assert_eq(TuningPanel.step_for(true, 4.0), 1.0, "an integer steps by 1")
	assert_eq(TuningPanel.step_for(false, 9.9), 0.1, "a float below 10 steps by 0.1")
	assert_eq(TuningPanel.step_for(false, 10.0), 1.0, "a float at 10 steps by 1")
	assert_eq(TuningPanel.step_for(false, 24.5), 1.0, "a float above 10 steps by 1")
	assert_eq(TuningPanel.step_for(false, -12.5), 1.0, "a negative float at or below -10 steps by 1")
	print("tuning panel: integer leaf pay.base: old '%s' new '%s' (one step, no decimal point)" % [old_leaf.text, new_leaf.text])


func test_page_keys_and_shoulders_jump_between_sections() -> void:
	await _open_panel()
	assert_eq(_panel.selected_section(), "cloud_sizes")
	_tap_key(KEY_PAGEDOWN)
	await _settle(1)
	assert_eq(_panel.selected_section(), "player", "Page Down jumps to the next section")
	assert_eq(_panel.selected_path(), "player.walk_mps", "jumping to a section selects its first slider")
	_tap_key(KEY_PAGEDOWN)
	await _settle(1)
	assert_eq(_panel.selected_section(), "rope", "Page Down again")
	_tap_key(KEY_PAGEUP)
	await _settle(1)
	assert_eq(_panel.selected_section(), "player", "Page Up jumps back")
	_tap_button(JOY_BUTTON_RIGHT_SHOULDER)
	await _settle(1)
	assert_eq(_panel.selected_section(), "rope", "the right shoulder jumps to the next section")
	_tap_button(JOY_BUTTON_LEFT_SHOULDER)
	await _settle(1)
	assert_eq(_panel.selected_section(), "player", "the left shoulder jumps to the previous section")
	print("tuning panel: Page Up/Page Down and shoulders jump sections: cloud_sizes -> player -> rope -> player")


func test_an_invalid_value_is_refused_with_the_loader_line_and_restores_everything() -> void:
	await _open_panel()
	assert_true(_panel.select_path("ground.wet_max"), "select ground.wet_max")
	assert_eq(_content.tuning.ground.wet_max, 255)
	var accepted: bool = _panel.set_value("ground.wet_max", 0.0)
	assert_false(accepted, "wet_max below 1 is refused")
	var expected_line: String = "res://content/tuning.json: entry 'ground': field 'wet_max': must be at least 1, got 0"
	var lines: Array[String] = _panel.error_lines()
	assert_eq(lines.size(), 1, "one loader error line: %s" % [lines])
	if lines.size() == 1:
		assert_eq(lines[0], expected_line, "the loader's own line is shown")
	assert_true(_panel.error_text().contains(expected_line), "the panel shows the loader's line: %s" % _panel.error_text())
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "the file is back as it was")
	assert_eq(_content.tuning.ground.wet_max, 255, "the live value is back as it was")
	assert_almost_eq(_panel.slider_for("ground.wet_max").value, 255.0, 0.0001, "the slider is back as it was")
	assert_eq(_panel.value_text("ground.wet_max"), "255", "the value beside the slider is back")
	assert_false(FileAccess.file_exists(TEMP_PATH), "the temporary file is cleaned up")
	print("tuning panel: refused ground.wet_max = 0 with the loader line: %s" % expected_line)
	var again: bool = _panel.set_value("ground.wet_max", 254.0)
	assert_true(again, "a valid value is accepted afterwards")
	assert_eq(_panel.error_lines().size(), 0, "the error lines clear after a valid change")
	assert_eq(TuningFile.new(FileAccess.get_file_as_string(TUNING_PATH)).leaf("ground.wet_max").text, "254")


func test_a_read_only_panel_says_so_and_changes_only_the_live_value() -> void:
	var read_only_panel: TuningPanel = TuningPanel.new()
	add_child_autofree(read_only_panel)
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert_true(loaded.is_ok(), "content loads: %s" % [loaded.messages()])
	read_only_panel.configure(loaded.content, true)
	read_only_panel.toggle()
	var note: String = read_only_panel.note_text()
	assert_true(note.contains("read-only"), "the panel says the file is read-only: %s" % note)
	assert_eq(note.find("\n"), -1, "the note is one line")
	assert_eq(loaded.content.tuning.cloud_sizes[0].radius_m, 0.7)
	var accepted: bool = read_only_panel.set_value("cloud_sizes[0].radius_m", 0.9)
	assert_true(accepted, "a read-only panel still changes the live value")
	assert_almost_eq(loaded.content.tuning.cloud_sizes[0].radius_m, 0.9, 0.000001, "the live value changed")
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "the file is not touched")
	assert_eq(read_only_panel.value_text("cloud_sizes[0].radius_m"), "0.9", "the slider shows the new live value")
	print("tuning panel: read-only: %s" % note)


func test_f2_shows_the_four_overlay_lines_and_hides_them_again() -> void:
	_overlay = PerfOverlay.new()
	add_child_autofree(_overlay)
	assert_false(_overlay.visible, "the overlay starts hidden")
	_tap_key(KEY_F2)
	await _settle(2)
	assert_true(_overlay.visible, "F2 shows the overlay")
	await _settle(24)
	var lines: Array[String] = _overlay.lines()
	assert_eq(lines.size(), 4, "four lines")
	assert_true(lines[0].contains("frame ") and lines[0].contains(" ms") and lines[0].contains("fps"), "frame time in ms with fps beside it: %s" % lines[0])
	assert_true(lines[1].contains("not running"), "the ground step says not running until reported: %s" % lines[1])
	assert_true(lines[2].begins_with("awake bodies "), "awake bodies line: %s" % lines[2])
	assert_true(lines[3].begins_with("draw calls "), "draw calls line: %s" % lines[3])
	PerfOverlay.report_ground_step_ms(1.25)
	await _settle(24)
	var reported: Array[String] = _overlay.lines()
	assert_true(reported[1].contains("1.25") and reported[1].contains(" ms"), "the reported ground step is shown: %s" % reported[1])
	print("perf overlay: %s" % " | ".join(reported))
	_tap_key(KEY_F2)
	await _settle(2)
	assert_false(_overlay.visible, "F2 hides the overlay again")
	_tap_button(JOY_BUTTON_LEFT_STICK)
	await _settle(1)
	assert_true(_overlay.visible, "left stick click shows the overlay")
	_tap_button(JOY_BUTTON_LEFT_STICK)
	await _settle(1)
	assert_false(_overlay.visible, "left stick click hides it again")


func test_a_mouse_press_drag_and_release_changes_a_slider_and_selects_its_row() -> void:
	await _open_panel()
	await _settle(2)
	var path: String = "cloud_sizes[1].radius_m"
	var slider: HSlider = _panel.slider_for(path)
	assert_not_null(slider, "slider for %s" % path)
	if slider == null:
		return
	assert_ne(_panel.selected_path(), path, "another row is selected before the click")
	var old_leaf: TuningFile.Leaf = TuningFile.new(_original_text).leaf(path)
	assert_not_null(old_leaf)
	if old_leaf == null:
		return
	var before: float = _live_get(_content.tuning, path)
	assert_almost_eq(before, 1.1, 0.000001, "cloud_sizes[1].radius_m starts at 1.1")
	var rect: Rect2 = slider.get_global_rect()
	assert_gt(rect.size.x, 0.0, "the slider has a laid-out width")
	var press_at: Vector2 = _slider_track_point(slider, 0.3)
	var move_at: Vector2 = _slider_track_point(slider, 0.7)
	_push_mouse_button(press_at, true)
	await _settle(1)
	assert_eq(_panel.selected_path(), path, "pressing the slider selected its row")
	assert_null(get_viewport().gui_get_focus_owner(), "the slider did not take focus on press")
	_push_mouse_motion(move_at, move_at - press_at)
	await _settle(1)
	assert_almost_eq(_live_get(_content.tuning, path), before, 0.000001, "dragging previews without touching the live value yet")
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "nothing is written until release")
	assert_eq(_panel.value_text(path), TuningFile.format_number(slider.value, old_leaf.is_integer), "the label previews the dragged value")
	_push_mouse_button(move_at, false)
	await _settle(1)
	assert_eq(_panel.selected_path(), path, "the clicked row stays selected after release")
	assert_null(get_viewport().gui_get_focus_owner(), "the slider did not take focus on release")
	assert_false(slider.has_focus(), "the slider has no keyboard focus")
	var live: float = _live_get(_content.tuning, path)
	assert_gt(live, before, "dragging right raised the live tuning value")
	var expected_text: String = TuningFile.format_number(live, old_leaf.is_integer)
	assert_eq(_panel.value_text(path), expected_text, "the label shows the new value")
	assert_almost_eq(slider.value, live, 0.001, "the slider sits at the new value")
	var on_disk: String = FileAccess.get_file_as_string(TUNING_PATH)
	var new_leaf: TuningFile.Leaf = TuningFile.new(on_disk).leaf(path)
	assert_not_null(new_leaf)
	if new_leaf == null:
		return
	assert_eq(new_leaf.text, expected_text, "the file on disk holds the new value")
	_check_only_number_changed(_original_text, on_disk, old_leaf, expected_text)
	print("tuning panel: mouse press, drag and release changed %s: old '%s' new '%s' (row selected by the click)" % [path, old_leaf.text, new_leaf.text])
	_print_git_diff(_original_text, on_disk)
	var step: float = TuningPanel.step_for(old_leaf.is_integer, live)
	_tap_key(KEY_RIGHT)
	await _settle(1)
	var after_key: float = _live_get(_content.tuning, path)
	assert_almost_eq(after_key, live + step, 0.000001, "Right still steps the clicked row by one step")
	assert_eq(_panel.selected_path(), path, "the keyboard works on the row the mouse selected")
	assert_eq(_panel.value_text(path), TuningFile.format_number(after_key, old_leaf.is_integer), "the label shows the keyboard step")
	assert_almost_eq(slider.value, after_key, 0.001, "the slider follows the keyboard step")
	assert_null(get_viewport().gui_get_focus_owner(), "no focus owner after the keyboard step")
	print("tuning panel: after the mouse change Right stepped %s from '%s' to '%s'" % [path, expected_text, _panel.value_text(path)])


func test_a_mouse_drag_to_a_refused_value_restores_file_live_slider_and_label() -> void:
	await _open_panel()
	await _settle(2)
	var path: String = "cloud_sizes[0].radius_m"
	var slider: HSlider = _panel.slider_for(path)
	assert_not_null(slider, "slider for %s" % path)
	if slider == null:
		return
	var before: float = _live_get(_content.tuning, path)
	assert_almost_eq(before, 0.7, 0.000001, "cloud_sizes[0].radius_m starts at 0.7")
	var expected_line: String = "res://content/tuning.json: entry 's': field 'radius_m': must be greater than 0, got %s" % str(0.0)
	var press_at: Vector2 = _slider_track_point(slider, 0.6)
	var left_at: Vector2 = _slider_track_point(slider, 0.0) + Vector2(1.0, 0.0)
	_push_mouse_button(press_at, true)
	await _settle(1)
	_push_mouse_motion(left_at, left_at - press_at)
	await _settle(1)
	assert_almost_eq(slider.value, 0.0, 0.000001, "the drag reached the slider's low end")
	_push_mouse_button(left_at, false)
	await _settle(1)
	var lines: Array[String] = _panel.error_lines()
	assert_eq(lines.size(), 1, "one loader line: %s" % [lines])
	if lines.size() == 1:
		assert_eq(lines[0], expected_line, "the loader's own line is shown")
	assert_true(_panel.error_text().contains(expected_line), "the panel shows the loader's line: %s" % _panel.error_text())
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "the file is back as it was")
	assert_almost_eq(_live_get(_content.tuning, path), 0.7, 0.000001, "the live value is back as it was")
	assert_almost_eq(slider.value, 0.7, 0.000001, "the slider is back as it was")
	assert_eq(_panel.value_text(path), "0.7", "the label is back as it was")
	assert_false(FileAccess.file_exists(TEMP_PATH), "the temporary file is cleaned up")
	print("tuning panel: refused a mouse drag of %s to 0 with the loader line: %s" % [path, expected_line])


func test_a_mouse_change_in_a_read_only_panel_changes_only_the_live_value() -> void:
	var read_only_panel: TuningPanel = TuningPanel.new()
	add_child_autofree(read_only_panel)
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert_true(loaded.is_ok(), "content loads: %s" % [loaded.messages()])
	read_only_panel.configure(loaded.content, true)
	read_only_panel.toggle()
	await _settle(2)
	var path: String = "cloud_sizes[0].radius_m"
	var slider: HSlider = read_only_panel.slider_for(path)
	assert_not_null(slider, "slider for %s" % path)
	if slider == null:
		return
	var click_at: Vector2 = _slider_track_point(slider, 0.5)
	_push_mouse_button(click_at, true)
	await _settle(1)
	_push_mouse_button(click_at, false)
	await _settle(1)
	var live: float = _live_get(loaded.content.tuning, path)
	assert_gt(live, 0.7, "the mouse click raised the live value")
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "the file is not touched in a read-only panel")
	assert_eq(read_only_panel.value_text(path), TuningFile.format_number(live, false), "the label shows the live value")
	assert_false(FileAccess.file_exists(TEMP_PATH), "no temporary file is written in a read-only panel")
	assert_eq(read_only_panel.error_lines().size(), 0, "no error line in a read-only panel")
	print("tuning panel: read-only mouse click changed %s live to '%s', file unchanged" % [path, read_only_panel.value_text(path)])


func test_the_cost_of_one_save_plus_reload_is_printed() -> void:
	await _open_panel()
	var runs: int = 20
	var load_total: int = 0
	for i: int in runs:
		var started_load: int = Time.get_ticks_usec()
		var loaded: ContentLoadResult = ContentLoader.load_all()
		load_total += Time.get_ticks_usec() - started_load
		assert_true(loaded.is_ok(), "content loads on run %d" % i)
	var save_total: int = 0
	for i: int in runs:
		var value: float = 0.8 if i % 2 == 0 else 0.7
		var started_save: int = Time.get_ticks_usec()
		var accepted: bool = _panel.set_value(CHANGED_PATH, value)
		save_total += Time.get_ticks_usec() - started_save
		assert_true(accepted, "valid save %d is accepted" % i)
	var load_ms: float = float(load_total) / float(runs) / 1000.0
	var save_ms: float = float(save_total) / float(runs) / 1000.0
	print("tuning panel: one save plus reload costs %.2f ms on average (ContentLoader.load_all %.2f ms) over %d runs, so a change applies on release rather than on every drag step" % [save_ms, load_ms, runs])
	assert_gt(load_ms, 0.0, "load_all takes measurable time")
	assert_gt(save_ms, 0.0, "one save plus reload takes measurable time")
	assert_eq(_panel.error_lines().size(), 0, "all the measured saves were valid")


func test_the_awake_bodies_line_counts_real_bodies() -> void:
	_overlay = PerfOverlay.new()
	add_child_autofree(_overlay)
	_overlay.refresh()
	var empty: String = _overlay.lines()[2]
	print("perf overlay: awake bodies with no bodies in the tree: %s" % empty)
	assert_eq(empty, "awake bodies 0", "no bodies reads 0")
	var falling: RigidBody3D = RigidBody3D.new()
	falling.name = "AwakeProbe"
	falling.position = Vector3(0.0, 40.0, 0.0)
	add_child_autofree(falling)
	for i: int in 10:
		await get_tree().physics_frame
	assert_false(falling.freeze, "the falling body is not frozen")
	assert_false(falling.sleeping, "the falling body is not sleeping")
	assert_lt(falling.position.y, 40.0, "the rigid body is falling (fell to %.2f)" % falling.position.y)
	_overlay.refresh()
	var one: String = _overlay.lines()[2]
	print("perf overlay: awake bodies with one falling RigidBody3D at y %.2f: %s" % [falling.position.y, one])
	assert_eq(one, "awake bodies 1", "a falling RigidBody3D counts as 1")
	falling.sleeping = true
	_overlay.refresh()
	var asleep: String = _overlay.lines()[2]
	print("perf overlay: awake bodies after the body was put to sleep: %s" % asleep)
	assert_eq(asleep, "awake bodies 0", "a sleeping RigidBody3D is not counted")
	falling.sleeping = false
	assert_false(falling.sleeping, "the body is awake again")
	falling.freeze = true
	_overlay.refresh()
	var frozen: String = _overlay.lines()[2]
	print("perf overlay: awake bodies after the awake body was frozen: %s" % frozen)
	assert_eq(frozen, "awake bodies 0", "a frozen RigidBody3D is not counted")
	falling.freeze = false
	falling.sleeping = false
	_overlay.refresh()
	assert_eq(_overlay.lines()[2], "awake bodies 1", "the unfrozen, awake RigidBody3D counts again")
	var walker: CharacterBody3D = CharacterBody3D.new()
	walker.name = "WalkerProbe"
	add_child_autofree(walker)
	_overlay.refresh()
	var still: String = _overlay.lines()[2]
	print("perf overlay: awake bodies with a CharacterBody3D at zero velocity: %s" % still)
	assert_eq(still, "awake bodies 1", "a CharacterBody3D with zero velocity is not counted")
	walker.velocity = Vector3(1.0, 0.0, 0.0)
	_overlay.refresh()
	var walking: String = _overlay.lines()[2]
	print("perf overlay: awake bodies with the CharacterBody3D moving at %.1f m/s: %s" % [walker.velocity.length(), walking])
	assert_eq(walking, "awake bodies 2", "a CharacterBody3D with non-zero velocity is counted")
	walker.velocity = Vector3.ZERO
	var second: RigidBody3D = RigidBody3D.new()
	second.name = "AwakeProbe2"
	second.position = Vector3(4.0, 40.0, 0.0)
	add_child_autofree(second)
	assert_false(second.freeze, "the second rigid body is not frozen")
	assert_false(second.sleeping, "the second rigid body is not sleeping")
	_overlay.refresh()
	var two: String = _overlay.lines()[2]
	print("perf overlay: awake bodies with a second awake RigidBody3D: %s" % two)
	assert_eq(two, "awake bodies 2", "a second awake rigid body counts 2")
	print("perf overlay: awake bodies line over the run: '%s' with none, '%s' with a falling body, '%s' asleep, '%s' frozen, '%s' with a moving CharacterBody3D, '%s' with two falling bodies" % [empty, one, asleep, frozen, walking, two])


func test_the_mouse_wheel_steps_a_slider_like_the_keys() -> void:
	var read_only_panel: TuningPanel = TuningPanel.new()
	add_child_autofree(read_only_panel)
	var loaded: ContentLoadResult = ContentLoader.load_all()
	assert_true(loaded.is_ok(), "content loads: %s" % [loaded.messages()])
	read_only_panel.configure(loaded.content, true)
	read_only_panel.toggle()
	await _settle(2)
	var ro_path: String = "cloud_sizes[0].radius_m"
	var ro_slider: HSlider = read_only_panel.slider_for(ro_path)
	assert_not_null(ro_slider, "slider for %s in the read-only panel" % ro_path)
	if ro_slider == null:
		return
	assert_eq(read_only_panel.selected_path(), ro_path, "the read-only panel starts on the first row")
	_push_mouse_wheel(_slider_track_point(ro_slider, 0.5), true)
	await _settle(1)
	var ro_live: float = _live_get(loaded.content.tuning, ro_path)
	assert_almost_eq(ro_live, 0.8, 0.000001, "the wheel steps a read-only panel's live value by one step")
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "the wheel writes nothing in a read-only panel")
	assert_false(FileAccess.file_exists(TEMP_PATH), "no temporary file is written in a read-only panel")
	assert_eq(read_only_panel.error_lines().size(), 0, "no error line in a read-only panel")
	print("tuning panel: read-only wheel notch stepped %s live from '0.7' to '%s', file unchanged" % [ro_path, read_only_panel.value_text(ro_path)])
	read_only_panel.toggle()
	await _settle(1)
	assert_false(read_only_panel.is_open(), "the read-only panel is closed before the main panel opens")
	_panel.toggle()
	await _settle(2)
	assert_true(_panel.is_open(), "the main panel is open")
	var path: String = "cloud_sizes[1].radius_m"
	var slider: HSlider = _panel.slider_for(path)
	assert_not_null(slider, "slider for %s" % path)
	if slider == null:
		return
	assert_eq(_panel.selected_path(), "cloud_sizes[0].radius_m", "another row is selected before the wheel")
	var old_leaf: TuningFile.Leaf = TuningFile.new(_original_text).leaf(path)
	assert_not_null(old_leaf)
	if old_leaf == null:
		return
	assert_almost_eq(_live_get(_content.tuning, path), 1.1, 0.000001, "cloud_sizes[1].radius_m starts at 1.1")
	var at: Vector2 = _slider_track_point(slider, 0.5)
	_push_mouse_wheel(at, true, true)
	await _settle(1)
	assert_eq(_panel.selected_path(), "cloud_sizes[0].radius_m", "the release half of a wheel event does not select a row")
	assert_almost_eq(_live_get(_content.tuning, path), 1.1, 0.000001, "the release half of a wheel event changes nothing")
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "the release half of a wheel event writes nothing")
	_push_mouse_wheel(at, true)
	await _settle(1)
	assert_eq(_panel.selected_path(), path, "the wheel selected the row it was over")
	assert_almost_eq(_live_get(_content.tuning, path), 1.2, 0.000001, "one wheel-up notch steps 1.1 to 1.2")
	var up_text: String = FileAccess.get_file_as_string(TUNING_PATH)
	var up_leaf: TuningFile.Leaf = TuningFile.new(up_text).leaf(path)
	assert_not_null(up_leaf)
	if up_leaf == null:
		return
	assert_eq(up_leaf.text, "1.2", "the file holds the wheel-stepped value")
	_check_only_number_changed(_original_text, up_text, old_leaf, "1.2")
	assert_eq(_panel.value_text(path), "1.2", "the label shows the wheel-stepped value")
	assert_almost_eq(slider.value, 1.2, 0.000001, "the slider sits at the wheel-stepped value, not a 0.001 nudge")
	assert_null(get_viewport().gui_get_focus_owner(), "the wheel took no focus")
	print("tuning panel: one wheel-up notch stepped %s from '1.1' to '%s' live and in the file" % [path, up_leaf.text])
	_push_mouse_wheel(at, false)
	await _settle(1)
	assert_almost_eq(_live_get(_content.tuning, path), 1.1, 0.000001, "one wheel-down notch steps 1.2 back to 1.1")
	var down_leaf: TuningFile.Leaf = TuningFile.new(FileAccess.get_file_as_string(TUNING_PATH)).leaf(path)
	assert_not_null(down_leaf)
	if down_leaf == null:
		return
	assert_eq(down_leaf.text, "1.1", "the file is back to 1.1 after the wheel-down notch")
	print("tuning panel: one wheel-down notch stepped %s back to '%s'" % [path, down_leaf.text])
	var wet_path: String = "ground.wet_max"
	var wet_slider: HSlider = _panel.slider_for(wet_path)
	assert_not_null(wet_slider, "slider for %s" % wet_path)
	if wet_slider == null:
		return
	assert_true(_panel.select_path(wet_path), "the panel can select %s" % wet_path)
	await _settle(2)
	var wet_at: Vector2 = _slider_track_point(wet_slider, 0.5)
	assert_true(get_viewport().get_visible_rect().has_point(wet_at), "the %s slider is on screen at %s after selecting it" % [wet_path, str(wet_at)])
	assert_almost_eq(_live_get(_content.tuning, wet_path), 255.0, 0.000001, "ground.wet_max starts at 255")
	_push_mouse_wheel(wet_at, false)
	await _settle(1)
	assert_eq(_panel.selected_path(), wet_path, "the wheel over ground.wet_max selected its row")
	assert_almost_eq(_live_get(_content.tuning, wet_path), 254.0, 0.000001, "one wheel-down notch on an integer leaf steps 255 to 254")
	var wet_leaf: TuningFile.Leaf = TuningFile.new(FileAccess.get_file_as_string(TUNING_PATH)).leaf(wet_path)
	assert_not_null(wet_leaf)
	if wet_leaf == null:
		return
	assert_eq(wet_leaf.text, "254", "the file holds the integer wheel step")
	print("tuning panel: one wheel-down notch on %s stepped 255 to '%s' with no decimal point" % [wet_path, wet_leaf.text])
	assert_true(_panel.select_path(path), "the panel can select %s again" % path)
	await _settle(2)
	var run_at: Vector2 = _slider_track_point(slider, 0.5)
	assert_true(get_viewport().get_visible_rect().has_point(run_at), "the %s slider is on screen at %s after selecting it" % [path, str(run_at)])
	Input.action_press(InputActions.RUN)
	_push_mouse_wheel(run_at, true)
	await _settle(1)
	Input.action_release(InputActions.RUN)
	assert_almost_eq(_live_get(_content.tuning, path), 2.1, 0.000001, "with Run held one wheel notch moves ten steps (1.1 to 2.1)")
	var run_leaf: TuningFile.Leaf = TuningFile.new(FileAccess.get_file_as_string(TUNING_PATH)).leaf(path)
	assert_not_null(run_leaf)
	if run_leaf == null:
		return
	assert_eq(run_leaf.text, "2.1", "the file holds the ten-step value")
	assert_eq(_panel.value_text(path), "2.1", "the label shows the ten-step value")
	print("tuning panel: with Run held one wheel-up notch moved ten steps, %s from '1.1' to '%s'" % [path, run_leaf.text])


func _open_panel() -> void:
	if _panel.is_open():
		return
	_tap_key(KEY_F1)
	await _settle(1)
	assert_true(_panel.is_open(), "F1 opened the panel")


func _check_only_number_changed(old_text: String, new_text: String, old_leaf: TuningFile.Leaf, new_raw: String) -> void:
	assert_eq(new_text, old_text.substr(0, old_leaf.start) + new_raw + old_text.substr(old_leaf.end), "the new text is the old text with exactly one number replaced")
	var old_file: TuningFile = TuningFile.new(old_text)
	var new_file: TuningFile = TuningFile.new(new_text)
	assert_eq(new_file.leaves().size(), old_file.leaves().size(), "the same number of numeric leaves")
	var differing: int = 0
	for i: int in old_file.leaves().size():
		if old_file.leaves()[i].text != new_file.leaves()[i].text:
			differing += 1
	assert_eq(differing, 1, "exactly one number differs from the original")


func _print_git_diff(old_text: String, new_text: String) -> void:
	var old_lines: PackedStringArray = old_text.split("\n")
	var new_lines: PackedStringArray = new_text.split("\n")
	var total: int = mini(old_lines.size(), new_lines.size())
	for i: int in total:
		if old_lines[i] != new_lines[i]:
			print("tuning panel: git diff as it would show for content/tuning.json:")
			print("--- a/content/tuning.json")
			print("+++ b/content/tuning.json")
			print("@@ -%d,1 +%d,1 @@" % [i + 1, i + 1])
			print("-%s" % old_lines[i])
			print("+%s" % new_lines[i])
			return


func _live_get(root: TuningDef, path: String) -> float:
	var current: Variant = root
	var index: int = 0
	var total: int = path.length()
	while index < total:
		if path[index] == ".":
			index += 1
			continue
		if path[index] == "[":
			var close: int = path.find("]", index)
			var at: int = path.substr(index + 1, close - index - 1).to_int()
			var arr: Array = current
			current = arr[at]
			index = close + 1
		else:
			var start: int = index
			while index < total and path[index] != "." and path[index] != "[":
				index += 1
			var key: String = path.substr(start, index - start)
			var obj: Object = current
			current = obj.get(key)
	return float(current)


## GUT shows its own output panel on CanvasLayer 128 even in a headless run,
## above the panel's layer 10, and it takes the mouse hits near the top of the
## screen. Hidden while the panel's rows are clicked, as GUT does for
## show_gui = false.
func _set_gut_overlay_visible(shown: bool) -> void:
	var gut_layer: CanvasLayer = get_tree().root.get_node_or_null("GutRunner/GutLayer") as CanvasLayer
	if gut_layer != null:
		gut_layer.visible = shown


func _collect_sliders(node: Node, out: Array[HSlider]) -> void:
	if node is HSlider:
		out.append(node as HSlider)
	for child: Node in node.get_children():
		_collect_sliders(child, out)


func _write_file(content_text: String) -> void:
	var handle: FileAccess = FileAccess.open(TUNING_PATH, FileAccess.WRITE)
	assert_not_null(handle, "opened %s for writing" % TUNING_PATH)
	if handle == null:
		return
	handle.store_string(content_text)
	handle.close()


func _restore_original() -> void:
	if _original_text == "":
		return
	if FileAccess.get_file_as_string(TUNING_PATH) != _original_text:
		_write_file(_original_text)
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(TEMP_PATH)
	assert_eq(FileAccess.get_file_as_string(TUNING_PATH), _original_text, "content/tuning.json is back to its original text")
	assert_false(FileAccess.file_exists(TEMP_PATH), "no temporary file was left beside content/tuning.json")
	assert_eq(_extra_tuning_files(), 0, "no temporary tuning file is left in content/")


func _extra_tuning_files() -> int:
	var dir: DirAccess = DirAccess.open(CONTENT_DIR)
	if dir == null:
		return -1
	var count: int = 0
	for file_name: String in dir.get_files():
		if file_name.begins_with("tuning.json."):
			count += 1
	return count


func _clear_input() -> void:
	for action: StringName in InputActions.ALL:
		Input.action_release(action)


func _settle(ticks: int) -> void:
	for i: int in ticks:
		await get_tree().process_frame


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _axis_event(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	return event


func _button_event(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap_key(physical_keycode: Key) -> void:
	_send(_key_event(physical_keycode, true))
	_send(_key_event(physical_keycode, false))


func _tap_button(button: JoyButton) -> void:
	_send(_button_event(button, true))
	_send(_button_event(button, false))


func _slider_track_point(slider: HSlider, fraction: float) -> Vector2:
	var rect: Rect2 = slider.get_global_rect()
	return Vector2(rect.position.x + rect.size.x * fraction, rect.position.y + rect.size.y * 0.5)


func _push_mouse_button(at: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	get_viewport().push_input(event, true)


func _push_mouse_motion(at: Vector2, relative: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(event, true)


## One mouse wheel notch at at, as press then release (or the release alone).
func _push_mouse_wheel(at: Vector2, up: bool, release_only: bool = false) -> void:
	var button: MouseButton = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	if not release_only:
		var press: InputEventMouseButton = InputEventMouseButton.new()
		press.button_index = button
		press.pressed = true
		press.factor = 1.0
		press.position = at
		press.global_position = at
		get_viewport().push_input(press, true)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = button
	release.pressed = false
	release.factor = 1.0
	release.position = at
	release.global_position = at
	get_viewport().push_input(release, true)


## P2.9: F2's ground-step line must show a real number in the real game. The
## weather stepper times GroundGrid.step and reports it; before that nothing
## called the report and the line read "not running" for ever.
func test_the_weather_stepper_reports_its_ground_step_cost() -> void:
	PerfOverlay.last_ground_step_ms = -1.0
	var town: Town = Town.new()
	autofree(town)
	var weather: Weather = Weather.new()
	weather.configure(_content, town, null, 2027)
	add_child_autofree(weather)
	weather.set_physics_process(false)
	weather.run_step()
	var overlay: PerfOverlay = PerfOverlay.new()
	add_child_autofree(overlay)
	overlay.refresh()
	var ground_line: String = overlay.lines()[1]
	print("perf overlay: after one weather step the ground line reads '%s' (reported %.3f ms)" % [ground_line, PerfOverlay.last_ground_step_ms])
	assert_gte(PerfOverlay.last_ground_step_ms, 0.0, "the weather stepper reported the cost of its ground step")
	assert_true(is_finite(PerfOverlay.last_ground_step_ms), "the reported cost is a finite number")
	assert_false(ground_line.contains(PerfOverlay.NOT_RUNNING), "the ground line no longer reads not running: %s" % ground_line)


## P2.9: the tuning panel is a menu for the shift scene as well: while it is
## open the player's controls are locked, as under the settings panel, the
## brew menu and the results; closing it gives them back.
func test_an_open_tuning_panel_locks_the_player_controls_in_the_shift_scene() -> void:
	var scene: ShiftScene = Boot.build_shift(_content, 2027, "res://reports/test_tuning_lock")
	assert_not_null(scene, "Boot.build_shift returns a ShiftScene")
	if scene == null:
		return
	scene.settings_folder = "res://reports/test_tuning_lock/settings"
	add_child_autofree(scene)
	scene.tuning_panel = _panel
	await _settle(3)
	var player: PlayerBody = scene.player
	assert_not_null(player, "the shift scene has a player")
	if player == null:
		return
	var closed_before: bool = player.are_controls_locked()
	_panel.toggle()
	await _settle(3)
	var open_locked: bool = player.are_controls_locked()
	_panel.toggle()
	await _settle(3)
	var closed_after: bool = player.are_controls_locked()
	print("tuning panel: controls locked with the panel closed %s, open %s, closed again %s" % [str(closed_before), str(open_locked), str(closed_after)])
	assert_false(closed_before, "with the panel closed the player's controls are free")
	assert_true(open_locked, "with the panel open the player's controls are locked")
	assert_false(closed_after, "closing the panel gives the controls back")
