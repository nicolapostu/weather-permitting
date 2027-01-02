class_name TuningPanel
extends CanvasLayer
## P2.9: the tuning panel (F1). One slider per numeric leaf of
## content/tuning.json, grouped by section, each bound to the live
## Content.tuning value it names. A change sets the live value at once, then
## saves by replacing that number's characters in the file and validates with
## ContentLoader.load_all(); a loader error puts the previous text, value and
## slider back and shows the loader's own lines.
##
## Sliders answer the mouse: clicking one selects its row, dragging previews
## the value on the slider and the label, and the change is applied once on
## release through set_value. A drag is not applied on every value_changed:
## one save plus reload costs about 12 ms, which would make dragging choppy.
## A mouse wheel notch over a slider selects that row and steps it like the
## Left/Right keys (times RUN_STEPS while Run is held), applies at once
## through set_value and is consumed so the slider itself does not also move
## by its fine display step.
##
## In an exported build res://content/tuning.json can be read but not written:
## the panel says so in one line and keeps working on the live values.

const TUNING_PATH: String = "res://content/tuning.json"
const TEMP_PATH: String = "res://content/tuning.json.tmp"

const FONT_SIZE: int = 18
const TITLE_FONT_SIZE: int = 20
const FRAME_MARGIN: float = 16.0
const PATH_COLUMN_WIDTH: float = 380.0
const SLIDER_COLUMN_WIDTH: float = 360.0
const VALUE_COLUMN_WIDTH: float = 90.0
const LAYER: int = 10

## Slider range conveniences: 0 (or twice the starting value when that is
## negative) to four times the starting value, at least 1.
const RANGE_AT_LEAST: float = 1.0
const NEGATIVE_MIN_FACTOR: float = 2.0
const MAX_FACTOR: float = 4.0
## Step conveniences: an integer steps by 1, a float by 0.1 below 10 and by 1
## at 10 and above. Run held changes by RUN_STEPS steps.
const INTEGER_STEP: float = 1.0
const FLOAT_STEP_SMALL: float = 0.1
const FLOAT_STEP_LARGE: float = 1.0
const FLOAT_STEP_SWITCH: float = 10.0
const RUN_STEPS: int = 10
## HSlider display granularity for float leaves: fine enough for the three
## decimals the file keeps, so a starting value like 0.05 is not snapped.
const FLOAT_SLIDER_STEP: float = 0.001

const NORMAL_COLOR: Color = Color(1.0, 1.0, 1.0)
const SELECTED_COLOR: Color = Color(1.0, 1.0, 0.5)
const SECTION_COLOR: Color = Color(0.5, 1.0, 1.0)
const NOTE_COLOR: Color = Color(1.0, 1.0, 0.5)
const ERROR_COLOR: Color = Color(1.0, 0.5, 0.5)
const BACKDROP_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)

const EXPORTED_NOTE: String = "exported build: res://content/tuning.json is read-only (it can be read but not written); changes stay in memory"
const MISSING_NOTE: String = "cannot read res://content/tuning.json; changes stay in memory"
const INVALID_FILE_NOTE: String = "res://content/tuning.json is not valid JSON; changes stay in memory"
const NO_CONTENT_NOTE: String = "no content loaded; the panel has nothing to edit"


class Row:
	extends RefCounted
	## One slider row: the leaf it edits plus its controls and range.
	var leaf: TuningFile.Leaf = null
	var section: String = ""
	var control: HBoxContainer = null
	var path_label: Label = null
	var slider: HSlider = null
	var value_label: Label = null
	var low: float = 0.0
	var high: float = 1.0


class PathPart:
	extends RefCounted
	## One step of a leaf path: a property key or an array index.
	var key: String = ""
	var index: int = -1


class Target:
	extends RefCounted
	## Where the live value of a path lives: an object property, or an array
	## element when the path ends in [n].
	var ok: bool = false
	var holder: Object = null
	var property: StringName = &""
	var array: Array = []
	var index: int = -1
	var current: Variant = null

var _content: Content = null
var _tuning: TuningDef = null
var _forced_read_only: bool = false
var _text: String = ""
var _file: TuningFile = null
var _file_writable: bool = false
var _rows: Array[Row] = []
var _paths: Array[String] = []
var _sections: Array[String] = []
var _section_starts: Array[int] = []
var _selected: int = 0
## Row whose slider is being dragged with the mouse, or -1. A drag previews
## the value and applies once on release, through set_value.
var _drag_row: int = -1
var _error_lines: Array[String] = []
var _note: String = ""

var _root: Control = null
var _frame: PanelContainer = null
var _title_label: Label = null
var _note_label: Label = null
var _error_label: Label = null
var _scroll: ScrollContainer = null
var _list: VBoxContainer = null


func _ready() -> void:
	InputActions.register()
	layer = LAYER
	_ensure_shell()
	visible = false
	if _content != null and _rows.is_empty() and _paths.is_empty():
		_rebuild()


## Uses an already loaded Content. read_only emulates an exported build so a
## test can prove the read-only path: changes stay in memory and the file is
## never written (it is read, so the panel lists what the build packed).
func configure(content: Content, read_only: bool = false) -> void:
	_content = content
	_tuning = content.tuning if content != null else null
	_forced_read_only = read_only
	_rebuild()


## Opens or closes the panel. F1 calls this.
func toggle() -> void:
	visible = not visible
	_drag_row = -1
	if visible:
		_refresh_all_rows()
		if not _rows.is_empty() and _scroll != null:
			_scroll.ensure_control_visible(_rows[_selected].control)
	else:
		_refresh_all_rows()


func is_open() -> bool:
	return visible


## Every leaf path the panel lists, in file order.
func leaf_paths() -> Array[String]:
	var out: Array[String] = []
	for path: String in _paths:
		out.append(path)
	return out


## The top-level sections the panel lists, in file order.
func sections() -> Array[String]:
	var out: Array[String] = []
	for section: String in _sections:
		out.append(section)
	return out


func leaf_count() -> int:
	return _rows.size()


func slider_for(path: String) -> HSlider:
	var at: int = _paths.find(path)
	if at < 0:
		return null
	return _rows[at].slider


func value_text(path: String) -> String:
	var at: int = _paths.find(path)
	if at < 0:
		return ""
	return _rows[at].value_label.text


## The one-line note shown above the list (the exported-build line, or a
## missing-file line). Empty in a normal development run.
func note_text() -> String:
	return _note


## The loader's own lines after a refused change, or empty.
func error_lines() -> Array[String]:
	var out: Array[String] = []
	for line: String in _error_lines:
		out.append(line)
	return out


func error_text() -> String:
	if _error_label == null:
		return ""
	return _error_label.text


## Every Label in the panel, for font-size checks.
func all_labels() -> Array[Label]:
	var out: Array[Label] = []
	if _root != null:
		_collect_labels(_root, out)
	return out


## True when the loaded Content.tuning has a property or array element at path.
func has_live_setter(path: String) -> bool:
	return _resolve(path).ok


## The live Content.tuning value at path, or NAN when the path has no setter.
func live_value(path: String) -> float:
	var target: Target = _resolve(path)
	if not target.ok:
		return NAN
	return float(target.current)


func selected_index() -> int:
	return _selected


func selected_path() -> String:
	if _selected < 0 or _selected >= _rows.size():
		return ""
	return _rows[_selected].leaf.path


func selected_section() -> String:
	if _selected < 0 or _selected >= _rows.size():
		return ""
	return _rows[_selected].section


## Selects the row at path, if the panel lists it.
func select_path(path: String) -> bool:
	var at: int = _paths.find(path)
	if at < 0:
		return false
	_select(at)
	return true


## The range of a leaf's slider: low and high in x and y.
static func range_for(leaf: TuningFile.Leaf) -> Vector2:
	var start: float = leaf.value
	var low: float = 0.0
	if start < 0.0:
		low = start * NEGATIVE_MIN_FACTOR
	var high: float = maxf(start * MAX_FACTOR, RANGE_AT_LEAST)
	return Vector2(low, high)


## One step of the panel for a value: integers by 1, floats by 0.1 below 10
## (in magnitude) and by 1 at 10 and above.
static func step_for(is_integer: bool, value: float) -> float:
	if is_integer:
		return INTEGER_STEP
	if absf(value) >= FLOAT_STEP_SWITCH:
		return FLOAT_STEP_LARGE
	return FLOAT_STEP_SMALL


## Changes the value at path as a slider change does: the live Content.tuning
## value is set at once, then the file is saved and reloaded. Returns false and
## restores everything when the loader refuses the new file. In a read-only
## (exported) panel the live value changes and the file is not touched.
func set_value(path: String, value: float) -> bool:
	var row_index: int = _paths.find(path)
	if row_index < 0:
		return false
	if not is_finite(value):
		return false
	var row: Row = _rows[row_index]
	var target: Target = _resolve(path)
	if not target.ok:
		_error_lines = ["no live setter for %s" % path]
		_show_messages()
		return false
	var old_number: float = float(target.current)
	var wanted: float = clampf(value, row.low, row.high)
	if row.leaf.is_integer:
		wanted = roundf(wanted)
	var raw: String = TuningFile.format_number(wanted, row.leaf.is_integer)
	var new_number: float = raw.to_float()
	if new_number == old_number:
		_refresh_row(row)
		return true
	# 1. The live value changes at once, so the running game reads it next tick.
	_write_live(target, new_number, row.leaf.is_integer)
	_refresh_row(row)
	if not _file_writable or _file == null:
		_error_lines.clear()
		_show_messages()
		return true
	var old_text: String = _file.source()
	var edit: TuningFile.Edit = _file.replace(path, new_number)
	if not edit.ok:
		_revert(row, target, old_number, [edit.message])
		return false
	# 2. Saved by replacing that number's characters: temp file, then rename.
	if not _write_text_atomic(edit.text):
		_revert(row, target, old_number, ["could not write %s" % TUNING_PATH])
		return false
	# 3. Reload. Any loader error puts the previous text, value and slider back.
	var loaded: ContentLoadResult = ContentLoader.load_all()
	if not loaded.is_ok():
		var restored: bool = _write_text_atomic(old_text)
		var lines: Array[String] = loaded.messages()
		if not restored:
			lines.append("could not restore %s" % TUNING_PATH)
		_revert(row, target, old_number, lines)
		return false
	_file = TuningFile.new(edit.text)
	_text = edit.text
	_update_row_leaves()
	_error_lines.clear()
	_show_messages()
	return true


func _revert(row: Row, target: Target, old_number: float, lines: Array[String]) -> void:
	_write_live(target, old_number, row.leaf.is_integer)
	_refresh_row(row)
	_error_lines = []
	for line: String in lines:
		_error_lines.append(line)
	_show_messages()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.TUNING_PANEL):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed:
			if key_event.physical_keycode == KEY_PAGEUP or key_event.keycode == KEY_PAGEUP:
				_jump_section(-1)
				get_viewport().set_input_as_handled()
				return
			if key_event.physical_keycode == KEY_PAGEDOWN or key_event.keycode == KEY_PAGEDOWN:
				_jump_section(1)
				get_viewport().set_input_as_handled()
				return
	if event is InputEventJoypadButton:
		var button_event: InputEventJoypadButton = event as InputEventJoypadButton
		if button_event.pressed:
			if button_event.button_index == JOY_BUTTON_LEFT_SHOULDER:
				_jump_section(-1)
				get_viewport().set_input_as_handled()
				return
			if button_event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				_jump_section(1)
				get_viewport().set_input_as_handled()
				return
	var multiplier: int = 1
	if Input.is_action_pressed(InputActions.RUN):
		multiplier = RUN_STEPS
	if event.is_action_pressed(InputActions.MOVE_FORWARD, true):
		_move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(InputActions.MOVE_BACK, true):
		_move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(InputActions.MOVE_LEFT, true):
		_adjust_selected(-1, multiplier)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(InputActions.MOVE_RIGHT, true):
		_adjust_selected(1, multiplier)
		get_viewport().set_input_as_handled()


func _move_selection(delta: int) -> void:
	if _rows.is_empty():
		return
	_select(_selected + delta)


func _select(index: int) -> void:
	if _rows.is_empty():
		_selected = 0
		return
	_selected = clampi(index, 0, _rows.size() - 1)
	for i: int in _rows.size():
		var row: Row = _rows[i]
		var chosen: bool = i == _selected
		row.path_label.text = ("> " if chosen else "  ") + row.leaf.path
		row.path_label.add_theme_color_override("font_color", SELECTED_COLOR if chosen else NORMAL_COLOR)
	if _scroll != null:
		_scroll.ensure_control_visible(_rows[_selected].control)


func _jump_section(delta: int) -> void:
	if _sections.is_empty() or _section_starts.is_empty():
		return
	var current: int = _section_index_for_row(_selected)
	var target: int = clampi(current + delta, 0, _sections.size() - 1)
	_select(_section_starts[target])


func _section_index_for_row(row_index: int) -> int:
	var found: int = 0
	for i: int in _section_starts.size():
		if _section_starts[i] <= row_index:
			found = i
	return found


func _adjust_selected(direction: int, multiplier: int) -> void:
	_step_row(_selected, direction, multiplier)


## Steps the row at row_index by one step in direction (times multiplier),
## through set_value: the keys and the mouse wheel both come here.
func _step_row(row_index: int, direction: int, multiplier: int) -> void:
	if _rows.is_empty() or row_index < 0 or row_index >= _rows.size():
		return
	var row: Row = _rows[row_index]
	var current: float = _live_number(row.leaf.path, row.leaf)
	var step: float = step_for(row.leaf.is_integer, current)
	var wanted: float = current + float(direction) * step * float(multiplier)
	set_value(row.leaf.path, wanted)


func _on_slider_gui_input(event: InputEvent, row_index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if not mouse_button.pressed:
		return
	_select(row_index)
	if row_index < 0 or row_index >= _rows.size():
		return
	var wheel_up: bool = mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP
	var wheel_down: bool = mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN
	if not wheel_up and not wheel_down:
		return
	var multiplier: int = 1
	if Input.is_action_pressed(InputActions.RUN):
		multiplier = RUN_STEPS
	_step_row(row_index, 1 if wheel_up else -1, multiplier)
	# Consumed, so the slider does not also move by its fine display step.
	_rows[row_index].slider.accept_event()


func _on_slider_drag_started(row_index: int) -> void:
	_drag_row = row_index


func _on_slider_value_changed(value: float, row_index: int) -> void:
	if row_index < 0 or row_index >= _rows.size():
		return
	var row: Row = _rows[row_index]
	if _drag_row == row_index:
		# Dragging previews the value; it is applied once on release.
		row.value_label.text = TuningFile.format_number(value, row.leaf.is_integer)
		return
	# Any other change outside a drag is applied at once. The mouse wheel is
	# consumed in _on_slider_gui_input and steps through _step_row instead.
	_select(row_index)
	set_value(row.leaf.path, value)


func _on_slider_drag_ended(_value_changed: bool, row_index: int) -> void:
	if _drag_row == row_index:
		_drag_row = -1
	if row_index < 0 or row_index >= _rows.size():
		return
	var row: Row = _rows[row_index]
	# One path: set_value sets the live value, saves atomically, reloads, reverts.
	set_value(row.leaf.path, row.slider.value)


func _ensure_shell() -> void:
	if _root != null:
		return
	_root = Control.new()
	_root.name = "TuningRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var background: ColorRect = ColorRect.new()
	background.color = BACKDROP_COLOR
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)
	_frame = PanelContainer.new()
	_frame.name = "TuningFrame"
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.offset_left = FRAME_MARGIN
	_frame.offset_top = FRAME_MARGIN
	_frame.offset_right = -FRAME_MARGIN
	_frame.offset_bottom = -FRAME_MARGIN
	_root.add_child(_frame)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "TuningColumn"
	_frame.add_child(column)
	_title_label = Label.new()
	_title_label.name = "TuningTitle"
	_title_label.text = "Tuning: Up/Down choose, Left/Right change (run = x10), Page Up/Page Down section, F1 close"
	_title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	column.add_child(_title_label)
	_note_label = Label.new()
	_note_label.name = "TuningNote"
	_note_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_note_label.add_theme_color_override("font_color", NOTE_COLOR)
	_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_note_label)
	_error_label = Label.new()
	_error_label.name = "TuningErrors"
	_error_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_error_label.add_theme_color_override("font_color", ERROR_COLOR)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_error_label)
	_scroll = ScrollContainer.new()
	_scroll.name = "TuningScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "TuningList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)


func _rebuild() -> void:
	_ensure_shell()
	for child: Node in _list.get_children():
		child.queue_free()
	_rows.clear()
	_paths.clear()
	_sections.clear()
	_section_starts.clear()
	_selected = 0
	_drag_row = -1
	_error_lines.clear()
	_note = ""
	_file = null
	_text = ""
	var leaves: Array[TuningFile.Leaf] = []
	var exported: bool = OS.has_feature("template") or _forced_read_only
	_text = _read_tuning_text()
	if _text != "":
		var scanned: TuningFile = TuningFile.new(_text)
		if scanned.is_valid():
			_file = scanned
			leaves = scanned.leaves()
		else:
			_text = ""
	_file_writable = not exported and _file != null
	if exported:
		_note = EXPORTED_NOTE
		if _file == null and _tuning != null:
			leaves = _leaves_from_live(_tuning, "")
	elif _file == null:
		_note = INVALID_FILE_NOTE if FileAccess.file_exists(TUNING_PATH) else MISSING_NOTE
		if _tuning != null:
			leaves = _leaves_from_live(_tuning, "")
	if _tuning == null:
		_note = NO_CONTENT_NOTE
		leaves.clear()
	var last_section: String = ""
	for item: TuningFile.Leaf in leaves:
		if _tuning != null and not _resolve(item.path).ok:
			_error_lines.append("no live setter for %s" % item.path)
			continue
		var section: String = _section_of(item.path)
		if section != last_section:
			_add_section_header(section)
			_sections.append(section)
			_section_starts.append(_rows.size())
			last_section = section
		_add_row(item, section)
	_show_messages()
	if not _rows.is_empty():
		_select(0)


func _read_tuning_text() -> String:
	if not FileAccess.file_exists(TUNING_PATH):
		return ""
	var handle: FileAccess = FileAccess.open(TUNING_PATH, FileAccess.READ)
	if handle == null:
		return ""
	var content_text: String = handle.get_as_text()
	handle.close()
	return content_text


func _add_section_header(section: String) -> void:
	var header: Label = Label.new()
	header.name = "Section_" + section
	header.text = section
	header.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	header.add_theme_color_override("font_color", SECTION_COLOR)
	_list.add_child(header)


func _add_row(leaf: TuningFile.Leaf, section: String) -> void:
	var row_index: int = _rows.size()
	var row: Row = Row.new()
	row.leaf = leaf
	row.section = section
	var bounds: Vector2 = range_for(leaf)
	row.low = bounds.x
	row.high = bounds.y
	var start_value: float = _live_number(leaf.path, leaf)
	var control: HBoxContainer = HBoxContainer.new()
	control.name = "TuneRow"
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var path_label: Label = Label.new()
	path_label.text = "  " + leaf.path
	path_label.custom_minimum_size = Vector2(PATH_COLUMN_WIDTH, 0.0)
	path_label.clip_text = true
	path_label.add_theme_font_size_override("font_size", FONT_SIZE)
	control.add_child(path_label)
	var slider: HSlider = HSlider.new()
	slider.min_value = row.low
	slider.max_value = row.high
	slider.step = FLOAT_SLIDER_STEP if not leaf.is_integer else INTEGER_STEP
	slider.editable = true
	slider.focus_mode = Control.FOCUS_NONE
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.custom_minimum_size = Vector2(SLIDER_COLUMN_WIDTH, 0.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.set_value_no_signal(clampf(start_value, row.low, row.high))
	slider.gui_input.connect(_on_slider_gui_input.bind(row_index))
	slider.drag_started.connect(_on_slider_drag_started.bind(row_index))
	slider.drag_ended.connect(_on_slider_drag_ended.bind(row_index))
	slider.value_changed.connect(_on_slider_value_changed.bind(row_index))
	control.add_child(slider)
	var value_label: Label = Label.new()
	value_label.text = TuningFile.format_number(start_value, leaf.is_integer)
	value_label.custom_minimum_size = Vector2(VALUE_COLUMN_WIDTH, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", FONT_SIZE)
	control.add_child(value_label)
	_list.add_child(control)
	row.control = control
	row.path_label = path_label
	row.slider = slider
	row.value_label = value_label
	_rows.append(row)
	_paths.append(leaf.path)


func _refresh_row(row: Row) -> void:
	var live: float = _live_number(row.leaf.path, row.leaf)
	row.slider.set_value_no_signal(clampf(live, row.slider.min_value, row.slider.max_value))
	row.value_label.text = TuningFile.format_number(live, row.leaf.is_integer)


func _refresh_all_rows() -> void:
	for row: Row in _rows:
		_refresh_row(row)


func _update_row_leaves() -> void:
	if _file == null:
		return
	for row: Row in _rows:
		var found: TuningFile.Leaf = _file.leaf(row.leaf.path)
		if found != null:
			row.leaf = found


func _live_number(path: String, leaf: TuningFile.Leaf) -> float:
	var target: Target = _resolve(path)
	if target.ok and (typeof(target.current) == TYPE_INT or typeof(target.current) == TYPE_FLOAT):
		return float(target.current)
	return leaf.value


func _show_messages() -> void:
	if _note_label != null:
		_note_label.text = _note
	if _error_label != null:
		var lines: Array[String] = []
		for line: String in _error_lines:
			lines.append(line)
		_error_label.text = "\n".join(lines)


func _write_text_atomic(content_text: String) -> bool:
	var handle: FileAccess = FileAccess.open(TEMP_PATH, FileAccess.WRITE)
	if handle == null:
		_clean_temp()
		return false
	handle.store_string(content_text)
	handle.flush()
	handle.close()
	var renamed: Error = DirAccess.rename_absolute(TEMP_PATH, TUNING_PATH)
	_clean_temp()
	if renamed != OK:
		return false
	return true


func _clean_temp() -> void:
	if FileAccess.file_exists(TEMP_PATH):
		DirAccess.remove_absolute(TEMP_PATH)


static func _section_of(path: String) -> String:
	var stop: int = path.length()
	for i: int in path.length():
		var ch: String = path[i]
		if ch == "." or ch == "[":
			stop = i
			break
	return path.substr(0, stop)


func _resolve(path: String) -> Target:
	var target: Target = Target.new()
	if _tuning == null:
		return target
	var parts: Array[PathPart] = _path_parts(path)
	if parts.is_empty():
		return target
	var current: Variant = _tuning
	for i: int in parts.size():
		var part: PathPart = parts[i]
		var last: bool = i == parts.size() - 1
		if part.index >= 0:
			if typeof(current) != TYPE_ARRAY:
				return target
			var arr: Array = current
			if part.index >= arr.size():
				return target
			if last:
				target.ok = true
				target.array = arr
				target.index = part.index
				target.current = arr[part.index]
				return target
			current = arr[part.index]
		else:
			if typeof(current) != TYPE_OBJECT:
				return target
			var obj: Object = current
			if not _property_exists(obj, part.key):
				return target
			var value: Variant = obj.get(part.key)
			if last:
				target.ok = true
				target.holder = obj
				target.property = StringName(part.key)
				target.current = value
				return target
			current = value
	return target


static func _property_exists(obj: Object, property_name: String) -> bool:
	for entry: Dictionary in obj.get_property_list():
		var entry_name: Variant = entry.get("name", "")
		if str(entry_name) != property_name:
			continue
		var usage_value: Variant = entry.get("usage", 0)
		var usage: int = int(usage_value)
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 or (usage & PROPERTY_USAGE_STORAGE) != 0:
			return true
	return false


static func _path_parts(path: String) -> Array[PathPart]:
	var parts: Array[PathPart] = []
	var index: int = 0
	var total: int = path.length()
	while index < total:
		var ch: String = path[index]
		if ch == ".":
			index += 1
			continue
		if ch == "[":
			var close: int = path.find("]", index)
			if close < 0:
				return []
			var part: PathPart = PathPart.new()
			part.key = ""
			part.index = path.substr(index + 1, close - index - 1).to_int()
			parts.append(part)
			index = close + 1
			continue
		var start: int = index
		while index < total and path[index] != "." and path[index] != "[":
			index += 1
		var key_part: PathPart = PathPart.new()
		key_part.key = path.substr(start, index - start)
		parts.append(key_part)
	return parts


func _write_live(target: Target, value: float, is_integer: bool) -> void:
	if not target.ok:
		return
	var converted: Variant = float(value)
	if typeof(target.current) == TYPE_INT or (typeof(target.current) != TYPE_FLOAT and is_integer):
		converted = int(roundf(value))
	if target.holder != null:
		target.holder.set(target.property, converted)
	elif not target.array.is_empty():
		target.array[target.index] = converted
	target.current = converted


func _leaves_from_live(root: Object, prefix: String) -> Array[TuningFile.Leaf]:
	var out: Array[TuningFile.Leaf] = []
	if root == null:
		return out
	for entry: Dictionary in root.get_property_list():
		var usage_value: Variant = entry.get("usage", 0)
		var usage: int = int(usage_value)
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var raw_name: Variant = entry.get("name", "")
		var property_name: String = str(raw_name)
		if property_name == "":
			continue
		var path: String = property_name if prefix == "" else prefix + "." + property_name
		var value: Variant = root.get(property_name)
		_collect_live(value, path, out)
	return out


func _collect_live(value: Variant, path: String, out: Array[TuningFile.Leaf]) -> void:
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			var leaf: TuningFile.Leaf = TuningFile.Leaf.new()
			leaf.path = path
			leaf.is_integer = typeof(value) == TYPE_INT
			leaf.value = float(value)
			leaf.text = TuningFile.format_number(leaf.value, leaf.is_integer)
			leaf.start = -1
			leaf.end = -1
			out.append(leaf)
		TYPE_ARRAY:
			var arr: Array = value
			for i: int in arr.size():
				_collect_live(arr[i], "%s[%d]" % [path, i], out)
		TYPE_OBJECT:
			var obj: Object = value
			var nested: Array[TuningFile.Leaf] = _leaves_from_live(obj, path)
			out.append_array(nested)


func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node as Label)
	for child: Node in node.get_children():
		_collect_labels(child, out)
