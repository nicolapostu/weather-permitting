class_name Hearing
extends Node3D
## P2.7a: hearing (ARCHITECTURE 6, DESIGN 4). Owns a Microphone and a
## LoudnessTracker built from content.tuning.hearing, and feeds the tracker
## levels only: the microphone's level signal, or a test's made-up levels.
##
## A mood source (group mood_sources): the stepper calls
## mood_inputs(cloud, voices, events) once per cloud per physics tick before
## cloud.model.step(). The local player's voice comes from speaker, or from
## this node's own position when speaker is null.
##
## The debug fake (F3 toggles it, [ and ] move it by 1 dB) replaces the
## tracker's relative level and voiced while it is on, and is never fed through
## the tracker's baseline, so a held fake shout stays a shout.
##
## With no microphone the node says so once through Log.warn and notice(), and
## carries on: the fake still works and made-up levels still feed the tracker.
## notice() is emitted deferred, so a listener connected right after add_child
## still hears the notice when the device failed at once in _ready.
##
## A voice carries the byte-rounded level the label classifies, so what the
## cloud hears matches what the debug label says.

## Emitted once when there is no microphone; key is a content/strings key.
signal notice(key: StringName)

const NOTICE_NO_MICROPHONE: StringName = &"hearing.notice.no_microphone"
const TEXT_DEBUG_FAKE: String = "hearing.debug.fake"
const TEXT_LOUDNESS_UNVOICED: String = "hearing.loudness.unvoiced"
const TEXT_LOUDNESS_NORMAL: String = "hearing.loudness.normal"
const TEXT_LOUDNESS_SOFT: String = "hearing.loudness.soft"
const TEXT_LOUDNESS_SHOUTING: String = "hearing.loudness.shouting"
const DEBUG_KEY_STEP_DB: float = 1.0
## The debug fake label's font size: every label the player can see is at
## least this big (P2.8a layout rule, 20 px).
const DEBUG_LABEL_FONT_SIZE: int = 20

## Whose position the voice comes from. Null means this node's own position.
var speaker: Node3D = null
## When false, mood_inputs adds nothing.
var listen_to_voices: bool = true
## Multiplies the tracker's relative level in heard_db() and leaves the fake
## alone. SettingsPanel keeps it within 0.5 to 2.0.
var sensitivity: float = 1.0
## The content shouting line in dB over the speaker's baseline, for the meter.
var shout_db: float = 0.0
## False once the microphone reported that there is none.
var has_microphone: bool = false
## Debug fake: when true it replaces the tracker's output.
var fake_enabled: bool = false:
	set(value):
		fake_enabled = value
		_refresh_debug_label()
## Debug fake level in dB relative to the speaker's baseline, clamped to the
## tracker's encodable range.
var fake_db: float = 0.0:
	set(value):
		fake_db = _clamp_fake_db(value)
		_refresh_debug_label()

var _content: Content = null
var _hearing: TuningDef.HearingTuning = null
var _tracker: LoudnessTracker = null
var _microphone: Microphone = null
var _floor_samples: int = 0
var _floor_levels: Array[float] = []
var _notice_emitted: bool = false
var _debug_layer: CanvasLayer = null
var _debug_label: Label = null
var _debug_label_position: Vector2 = Vector2(16.0, 16.0)
var _debug_layer_number: int = 1


## Uses the content this node reads its tuning and strings from.
func configure(content: Content) -> void:
	if content != null:
		_content = content
		if content.tuning != null and content.tuning.hearing != null:
			shout_db = content.tuning.hearing.shout_db


## Where the debug fake label sits and the CanvasLayer layer it is on. A scene
## keeps it clear of its own panels with this. Call it before or after the node
## enters the tree: an existing layer and label are moved to match.
func set_debug_label_layout(at: Vector2, layer_number: int) -> void:
	_debug_label_position = at
	_debug_layer_number = layer_number
	if _debug_layer != null:
		_debug_layer.layer = _debug_layer_number
	if _debug_label != null:
		_debug_label.position = _debug_label_position


func _ready() -> void:
	add_to_group(&"mood_sources")
	InputActions.register()
	if _content == null:
		var loaded: ContentLoadResult = ContentLoader.load_all()
		if not loaded.is_ok():
			Log.error("hearing", "content failed to load: %s" % str(loaded.messages()))
			return
		_content = loaded.content
	if _content.tuning == null or _content.tuning.hearing == null:
		return
	_hearing = _content.tuning.hearing
	shout_db = _hearing.shout_db
	_floor_samples = maxi(2, int(round(_hearing.noise_floor_steady_s / _hearing.interval_s)))
	_create_microphone()
	_create_debug_label()
	_refresh_debug_label()


## Feeds one 50 ms level in dBFS. The first noise_floor_steady_s levels are
## kept to measure the room: their median becomes the tracker's floor, and they
## are then fed to the tracker in order, so none is lost.
func feed_level(db: float) -> void:
	if _hearing == null:
		return
	if _tracker == null:
		_floor_levels.append(db)
		if _floor_levels.size() < _floor_samples:
			return
		var floor_db: float = _median_of_finite(_floor_levels)
		_tracker = LoudnessTracker.new(_hearing, floor_db)
		var pending: Array[float] = _floor_levels
		_floor_levels = []
		for level: float in pending:
			_tracker.update(level)
		return
	_tracker.update(db)


## The tracker's relative level, or the fake's while it is on.
func relative_db() -> float:
	if fake_enabled:
		return fake_db
	if _tracker != null:
		return _tracker.relative_db
	return 0.0


## The tracker's voiced flag, or true while the fake is on.
func is_voiced() -> bool:
	if fake_enabled:
		return true
	if _tracker != null:
		return _tracker.voiced
	return false


## The tracker's loudness class, or the fake's while it is on.
func loudness() -> LoudnessTracker.Loudness:
	if fake_enabled:
		return _classify_fake(fake_db)
	if _tracker != null:
		return _tracker.loudness
	return LoudnessTracker.Loudness.UNVOICED


## What the clouds and the live meter hear: the fake's level while the fake is
## on, otherwise the tracker's relative level times sensitivity, clamped to the
## tracker's encodable range.
func heard_db() -> float:
	if fake_enabled:
		return fake_db
	var lowest: float = LoudnessTracker.decode_db(LoudnessTracker.BYTE_UNVOICED + 1)
	var highest: float = LoudnessTracker.decode_db(LoudnessTracker.BYTE_MAX_VALUE)
	var relative: float = 0.0
	if _tracker != null:
		relative = _tracker.relative_db
	return clampf(relative * sensitivity, lowest, highest)


## Closes and reopens the microphone and lets it measure the room again: the
## tracker and the first noise-floor samples are dropped. The debug fake is
## left as it is.
func restart_input() -> void:
	_tracker = null
	_floor_levels = []
	has_microphone = false
	if _microphone != null:
		_microphone.close()
		_microphone.open()


## The mood source protocol: appends this player's voice for cloud when
## listen_to_voices is on and the player is voiced. The voice carries the
## level in its one-byte encoded form, the same value loudness() and the debug
## label classify, so the label and the cloud always agree.
func mood_inputs(cloud: CloudBody, out_voices: Array[CloudModel.Voice], out_events: Array[CloudModel.Event]) -> void:
	if out_voices == null or out_events == null:
		return
	if not listen_to_voices:
		return
	if cloud == null:
		return
	if not is_voiced():
		return
	var from: Vector3 = global_position
	if speaker != null:
		from = speaker.global_position
	var distance_m: float = from.distance_to(cloud.global_position)
	var level_db: float = LoudnessTracker.decode_db(LoudnessTracker.encode_db(heard_db()))
	out_voices.append(CloudModel.Voice.new(level_db, distance_m))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.FAKE_LOUDNESS):
		fake_enabled = not fake_enabled
	elif event.is_action_pressed(InputActions.FAKE_LOUDNESS_DOWN):
		fake_db = fake_db - DEBUG_KEY_STEP_DB
	elif event.is_action_pressed(InputActions.FAKE_LOUDNESS_UP):
		fake_db = fake_db + DEBUG_KEY_STEP_DB


func _create_microphone() -> void:
	_microphone = Microphone.new()
	_microphone.configure(_hearing)
	add_child(_microphone)
	_microphone.level.connect(_on_microphone_level)
	_microphone.unavailable.connect(_on_microphone_unavailable)
	_microphone.open()


func _on_microphone_level(db: float) -> void:
	has_microphone = true
	feed_level(db)


func _on_microphone_unavailable() -> void:
	has_microphone = false
	if _notice_emitted:
		return
	_notice_emitted = true
	Log.warn("hearing", "no microphone found")
	call_deferred("_emit_notice_deferred", NOTICE_NO_MICROPHONE)


## Emits the no-microphone notice on the next idle step, so a listener connected
## right after add_child still hears the notice the device's failure caused in
## _ready.
func _emit_notice_deferred(key: StringName) -> void:
	notice.emit(key)


func _create_debug_label() -> void:
	_debug_layer = CanvasLayer.new()
	_debug_layer.layer = _debug_layer_number
	add_child(_debug_layer)
	_debug_label = Label.new()
	_debug_label.position = _debug_label_position
	_debug_label.add_theme_font_size_override("font_size", DEBUG_LABEL_FONT_SIZE)
	_debug_label.visible = false
	_debug_layer.add_child(_debug_label)


func _refresh_debug_label() -> void:
	if _debug_label == null:
		return
	_debug_label.visible = fake_enabled
	if not fake_enabled:
		return
	if _content == null:
		_debug_label.text = "%+.1f dB" % fake_db
		return
	var loudness_key: String = _loudness_text_key(loudness())
	_debug_label.text = _content.text(TEXT_DEBUG_FAKE) % [fake_db, _content.text(loudness_key)]


func _loudness_text_key(value: LoudnessTracker.Loudness) -> String:
	match value:
		LoudnessTracker.Loudness.SHOUTING:
			return TEXT_LOUDNESS_SHOUTING
		LoudnessTracker.Loudness.SOFT:
			return TEXT_LOUDNESS_SOFT
		LoudnessTracker.Loudness.NORMAL:
			return TEXT_LOUDNESS_NORMAL
		_:
			return TEXT_LOUDNESS_UNVOICED


func _clamp_fake_db(value: float) -> float:
	if not is_finite(value):
		return fake_db
	var lowest: float = LoudnessTracker.decode_db(LoudnessTracker.BYTE_UNVOICED + 1)
	var highest: float = LoudnessTracker.decode_db(LoudnessTracker.BYTE_MAX_VALUE)
	return clampf(value, lowest, highest)


func _classify_fake(relative: float) -> LoudnessTracker.Loudness:
	if _hearing == null:
		return LoudnessTracker.Loudness.NORMAL
	var decoded: float = LoudnessTracker.decode_db(LoudnessTracker.encode_db(relative))
	if decoded >= _hearing.shout_db:
		return LoudnessTracker.Loudness.SHOUTING
	if decoded >= _hearing.soft_min_db and decoded <= _hearing.soft_max_db:
		return LoudnessTracker.Loudness.SOFT
	return LoudnessTracker.Loudness.NORMAL


func _median_of_finite(levels: Array[float]) -> float:
	var finite: Array[float] = []
	for value: float in levels:
		if is_finite(value):
			finite.append(value)
	if finite.is_empty():
		return NAN
	finite.sort()
	var count: int = finite.size()
	var middle: int = count >> 1
	if count % 2 == 1:
		return finite[middle]
	return (finite[middle - 1] + finite[middle]) * 0.5
