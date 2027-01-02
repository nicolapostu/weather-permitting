class_name SettingsPanel
extends CanvasLayer
## P2.7b: the settings panel (DESIGN 4 and 13). Opened and closed by the
## SETTINGS action (Escape, controller Start). Rows, in order: the input
## device, sensitivity (0.5 to 2.0, step 0.1) and Clouds listen to voices.
## Under them the live meter: a bar of Hearing.heard_db() from -20 to +20 dB
## with the soft band marked and a fixed line at Hearing.shout_db, the
## shouting line. Every change is applied to Hearing and saved at once.
##
## Up/Down choose a row and Left/Right change it (the movement actions, worn
## here as navigation). While the panel is open it consumes those inputs so
## the player does not walk. configure() loads the settings store and applies
## what it finds, including the saved device.

const FONT_SIZE: int = 20
const TITLE_FONT_SIZE: int = 24
const SENSITIVITY_STEP: float = 0.1
const METER_MIN_DB: float = -20.0
const METER_MAX_DB: float = 20.0

const ROW_DEVICE: String = "device"
const ROW_SENSITIVITY: String = "sensitivity"
const ROW_LISTEN: String = "listen"
const ROW_ORDER: Array[String] = [ROW_DEVICE, ROW_SENSITIVITY, ROW_LISTEN]
const ROW_TEXT_PREFIX: String = "settings.row."

const TEXT_TITLE: String = "settings.title"
const TEXT_VALUE_ON: String = "settings.value.on"
const TEXT_VALUE_OFF: String = "settings.value.off"
const TEXT_DEVICE_DEFAULT: String = "settings.device.default"
const TEXT_METER_LEVEL: String = "settings.meter.level"
const TEXT_METER_SHOUT: String = "settings.meter.shout"
const TEXT_METER_SOFT: String = "settings.meter.soft"

const PANEL_RECT_X: float = 48.0
const PANEL_RECT_Y: float = 48.0
const PANEL_RECT_W: float = 560.0
const PANEL_RECT_H: float = 520.0
const TITLE_X: float = 80.0
const TITLE_Y: float = 92.0
const ROW_TEXT_X: float = 80.0
const ROW_VALUE_X: float = 360.0
const ROWS_Y: float = 140.0
const ROW_STEP_Y: float = 48.0
const MARKER_X: float = 60.0
const MARKER_W: float = 10.0
const MARKER_H: float = 28.0
const MARKER_Y_OFFSET: float = 24.0
const METER_X: float = 80.0
const METER_Y: float = 316.0
const METER_W: float = 480.0
const METER_H: float = 28.0
const METER_LABEL_Y: float = 292.0
const METER_CAPTION_Y: float = 376.0
const SHOUT_TICK_PX: float = 8.0

var _content: Content = null
var _hearing: Hearing = null
var _store: SettingsStore = null
var _settings: Settings = Settings.new()
var _open: bool = false
var _selected: int = 0
var _surface: Control = null


## Takes the content for the panel text, the Hearing to apply to and the store
## to load from and save to. Loads the saved settings and applies them.
func configure(content: Content, hearing: Hearing, store: SettingsStore) -> void:
	_content = content
	_hearing = hearing
	_store = store
	_settings = store.load_settings() if store != null else Settings.new()
	_apply_all()


func _ready() -> void:
	InputActions.register()
	layer = 10
	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_surface.draw.connect(_on_surface_draw)
	visible = _open


## True while the panel is showing.
func is_open() -> bool:
	return _open


## The row ids, in the order they are shown.
func rows() -> Array[String]:
	var out: Array[String] = []
	for row_id: String in ROW_ORDER:
		out.append(row_id)
	return out


## The row the player has selected.
func selected_row() -> String:
	if _selected < 0 or _selected >= ROW_ORDER.size():
		return ""
	return ROW_ORDER[_selected]


## The text shown for a row's current value.
func value_text(row_id: String) -> String:
	match row_id:
		ROW_DEVICE:
			if _settings.device == "":
				return _text(TEXT_DEVICE_DEFAULT)
			return _settings.device
		ROW_SENSITIVITY:
			return str(_settings.sensitivity)
		ROW_LISTEN:
			return _text(TEXT_VALUE_ON if _settings.listen_to_voices else TEXT_VALUE_OFF)
		_:
			return ""


## The level the meter follows, in dB: Hearing.heard_db().
func meter_level() -> float:
	if _hearing == null:
		return 0.0
	return _hearing.heard_db()


## The bar the meter is drawn across.
func meter_bar_rect() -> Rect2:
	return Rect2(METER_X, METER_Y, METER_W, METER_H)


## Where a level in dB sits across the meter bar, clamped to the bar's range.
func meter_x_for_db(db: float) -> float:
	var bar: Rect2 = meter_bar_rect()
	var clamped: float = clampf(db, METER_MIN_DB, METER_MAX_DB)
	var fraction: float = (clamped - METER_MIN_DB) / (METER_MAX_DB - METER_MIN_DB)
	return bar.position.x + fraction * bar.size.x


## Where the current meter level sits across the bar.
func meter_level_x() -> float:
	return meter_x_for_db(meter_level())


## The shouting line's level in dB: Hearing.shout_db.
func meter_shout_db() -> float:
	if _hearing == null:
		return 0.0
	return _hearing.shout_db


## Where the fixed shouting line is drawn.
func meter_shout_line_x() -> float:
	return meter_x_for_db(meter_shout_db())


## The band on the meter marked as soft talk.
func meter_soft_band_rect() -> Rect2:
	var bar: Rect2 = meter_bar_rect()
	if _content == null or _content.tuning == null or _content.tuning.hearing == null:
		return Rect2(bar.position.x, bar.position.y, 0.0, bar.size.y)
	var hearing_tuning: TuningDef.HearingTuning = _content.tuning.hearing
	var left: float = meter_x_for_db(hearing_tuning.soft_min_db)
	var right: float = meter_x_for_db(hearing_tuning.soft_max_db)
	return Rect2(left, bar.position.y, maxf(0.0, right - left), bar.size.y)


func _process(_delta: float) -> void:
	if _open and _surface != null:
		_surface.queue_redraw()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.SETTINGS):
		_set_open(not _open)
		_consume_input(InputActions.SETTINGS)
		return
	if not _open:
		return
	if event.is_action_pressed(InputActions.MOVE_FORWARD):
		_move_selection(-1)
		_consume_input(InputActions.MOVE_FORWARD)
	elif event.is_action_pressed(InputActions.MOVE_BACK):
		_move_selection(1)
		_consume_input(InputActions.MOVE_BACK)
	elif event.is_action_pressed(InputActions.MOVE_LEFT):
		_change_row(-1)
		_consume_input(InputActions.MOVE_LEFT)
	elif event.is_action_pressed(InputActions.MOVE_RIGHT):
		_change_row(1)
		_consume_input(InputActions.MOVE_RIGHT)


func _set_open(value: bool) -> void:
	_open = value
	visible = value
	if value:
		_release_movement_actions()
	if _surface != null:
		_surface.queue_redraw()


## Releases the movement actions when the panel opens, so a key or stick held
## as it opens is not still pressed behind the panel.
func _release_movement_actions() -> void:
	Input.action_release(InputActions.MOVE_LEFT)
	Input.action_release(InputActions.MOVE_RIGHT)
	Input.action_release(InputActions.MOVE_FORWARD)
	Input.action_release(InputActions.MOVE_BACK)


func _consume_input(action: StringName) -> void:
	Input.action_release(action)
	var viewport: Viewport = get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


func _move_selection(direction: int) -> void:
	_selected = posmod(_selected + direction, ROW_ORDER.size())


func _change_row(direction: int) -> void:
	match selected_row():
		ROW_DEVICE:
			_cycle_device(direction)
		ROW_SENSITIVITY:
			_step_sensitivity(direction)
		ROW_LISTEN:
			_settings.listen_to_voices = not _settings.listen_to_voices
			_apply_listen()
			_save()


func _cycle_device(direction: int) -> void:
	var choices: Array[String] = _device_choices()
	if choices.is_empty():
		return
	var index: int = choices.find(_settings.device)
	if index < 0:
		index = 0 if direction > 0 else choices.size() - 1
	else:
		index = posmod(index + direction, choices.size())
	_settings.device = choices[index]
	_apply_device()
	_save()


## The selectable devices: the system default ("") first, then the devices the
## audio server lists, then the saved name when the list does not have it, so
## it is kept and shown.
func _device_choices() -> Array[String]:
	var choices: Array[String] = [""]
	var listed: PackedStringArray = AudioServer.get_input_device_list()
	for index: int in listed.size():
		var device_name: String = listed[index]
		if device_name != "" and not choices.has(device_name):
			choices.append(device_name)
	if _settings.device != "" and not choices.has(_settings.device):
		choices.append(_settings.device)
	return choices


func _step_sensitivity(direction: int) -> void:
	var next: float = _settings.sensitivity + float(direction) * SENSITIVITY_STEP
	next = snappedf(next, SENSITIVITY_STEP)
	_settings.sensitivity = clampf(next, Settings.MIN_SENSITIVITY, Settings.MAX_SENSITIVITY)
	_apply_sensitivity()
	_save()


func _apply_all() -> void:
	_apply_sensitivity()
	_apply_listen()
	_apply_device()


func _apply_sensitivity() -> void:
	if _hearing != null:
		_hearing.sensitivity = _settings.sensitivity


func _apply_listen() -> void:
	if _hearing != null:
		_hearing.listen_to_voices = _settings.listen_to_voices


func _apply_device() -> void:
	AudioServer.set_input_device(_settings.device)
	if _hearing != null:
		_hearing.restart_input()


func _save() -> void:
	if _store != null:
		_store.save(_settings)


func _text(key: String) -> String:
	if _content == null:
		return ""
	return _content.text(key)


func _on_surface_draw() -> void:
	if not _open or _surface == null:
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	_surface.draw_rect(Rect2(PANEL_RECT_X, PANEL_RECT_Y, PANEL_RECT_W, PANEL_RECT_H), Color(0.08, 0.09, 0.11, 0.92))
	_surface.draw_string(font, Vector2(TITLE_X, TITLE_Y), _text(TEXT_TITLE), HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_FONT_SIZE, Color(1.0, 1.0, 1.0))
	for index: int in ROW_ORDER.size():
		var row_id: String = ROW_ORDER[index]
		var row_y: float = ROWS_Y + float(index) * ROW_STEP_Y
		if index == _selected:
			_surface.draw_rect(Rect2(MARKER_X, row_y - MARKER_Y_OFFSET, MARKER_W, MARKER_H), Color(1.0, 0.85, 0.35))
		_surface.draw_string(font, Vector2(ROW_TEXT_X, row_y), _text(ROW_TEXT_PREFIX + row_id), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1.0, 1.0, 1.0))
		_surface.draw_string(font, Vector2(ROW_VALUE_X, row_y), value_text(row_id), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(0.85, 0.85, 0.85))
	_draw_meter(font)


func _draw_meter(font: Font) -> void:
	if _surface == null:
		return
	var bar: Rect2 = meter_bar_rect()
	_surface.draw_rect(bar, Color(0.18, 0.18, 0.2, 1.0))
	var soft: Rect2 = meter_soft_band_rect()
	if soft.size.x > 0.0:
		_surface.draw_rect(soft, Color(0.2, 0.65, 0.35, 0.35))
	var level_x: float = meter_x_for_db(meter_level())
	if level_x > bar.position.x:
		_surface.draw_rect(Rect2(bar.position.x, bar.position.y, level_x - bar.position.x, bar.size.y), Color(0.85, 0.85, 0.95, 0.55))
	_surface.draw_rect(bar, Color(0.85, 0.85, 0.95, 0.85), false, 2.0)
	var shout_x: float = meter_shout_line_x()
	_surface.draw_line(Vector2(shout_x, bar.position.y - SHOUT_TICK_PX), Vector2(shout_x, bar.position.y + bar.size.y + SHOUT_TICK_PX), Color(1.0, 0.45, 0.35), 3.0)
	_surface.draw_string(font, Vector2(METER_X, METER_LABEL_Y), _text(TEXT_METER_LEVEL), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1.0, 1.0, 1.0))
	_surface.draw_string(font, Vector2(soft.position.x, METER_CAPTION_Y), _text(TEXT_METER_SOFT), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(0.65, 0.85, 0.72))
	_surface.draw_string(font, Vector2(shout_x - SHOUT_TICK_PX, METER_CAPTION_Y), _text(TEXT_METER_SHOUT), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1.0, 0.65, 0.65))
