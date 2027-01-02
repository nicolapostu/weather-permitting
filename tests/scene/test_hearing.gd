extends GutTest
## P2.7a: it can hear you. Microphone to LoudnessTracker to mood, the debug key
## that fakes any loudness, and the notice when there is no microphone.
## Headless with --fixed-fps 60; no real microphone is used.

const MICROPHONE_SCRIPT: String = "res://src/game/microphone.gd"
const CLOUD_SCENE: String = "res://src/game/cloud.tscn"
const SRC_ROOT: String = "res://src"
const STEP_S: float = 1.0 / 60.0
const TICKS_PER_SECOND: int = 60
const WEATHER_SEED: int = 20270107

var _content: Content = null
var _tuning: TuningDef = null
var _cloud_scene: PackedScene = null
var _world: Node3D = null
var _notices: Array[StringName] = []


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "content load errors: %s" % [result.messages()])
	_content = result.content
	_tuning = _content.tuning
	_cloud_scene = load(CLOUD_SCENE) as PackedScene


func before_each() -> void:
	InputActions.register()
	_notices = []
	_world = Node3D.new()
	add_child_autofree(_world)


func _make_hearing(with_content: bool) -> Hearing:
	var hearing: Hearing = Hearing.new()
	if with_content:
		hearing.configure(_content)
	hearing.notice.connect(_on_notice)
	return hearing


func _on_notice(key: StringName) -> void:
	_notices.append(key)


func _make_cloud(size_id: String, element_id: String, at: Vector3) -> CloudBody:
	var node: Node = _cloud_scene.instantiate()
	var cloud: CloudBody = node as CloudBody
	cloud.configure(_content, size_id, element_id)
	_world.add_child(cloud)
	cloud.global_position = at
	cloud.set_physics_process(false)
	return cloud


## The real stepper (P2.6): a Weather configured from a Town script node, fed
## this cloud. The Hearing node joins mood_sources itself in its _ready.
func _make_weather(cloud: CloudBody) -> Weather:
	var town: Town = Town.new()
	autofree(town)
	var weather: Weather = Weather.new()
	weather.configure(_content, town, null, WEATHER_SEED)
	_world.add_child(weather)
	weather.set_physics_process(false)
	weather.add_cloud(cloud)
	return weather


## Steps the real Weather by hand: one physics tick per 1/60 s, the same
## delta the hand-step helper used.
func _step_mood(weather: Weather, seconds: float) -> void:
	var ticks: int = int(round(seconds / STEP_S))
	for _tick: int in ticks:
		weather.physics_tick(STEP_S)


func _expected_shout_rise(cloud: CloudBody, relative_db: float, seconds: float) -> float:
	var gain: float = _tuning.mood.shout_gain_per_db_s * (relative_db - _tuning.hearing.shout_db)
	if gain > _tuning.mood.shout_gain_max_s:
		gain = _tuning.mood.shout_gain_max_s
	return gain * cloud.model.temper * seconds


func _settle(ticks: int) -> void:
	for _tick: int in ticks:
		await get_tree().physics_frame


func _key_event(physical_keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = physical_keycode
	event.keycode = physical_keycode
	event.pressed = pressed
	return event


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap_key(physical_keycode: Key) -> void:
	_send(_key_event(physical_keycode, true))
	_send(_key_event(physical_keycode, false))
	await get_tree().physics_frame


func _debug_label_of(hearing: Hearing) -> Label:
	for child: Node in hearing.get_children():
		if child is CanvasLayer:
			for inner: Node in child.get_children():
				if inner is Label:
					return inner as Label
	return null


func _loudness_word(value: LoudnessTracker.Loudness) -> String:
	match value:
		LoudnessTracker.Loudness.SHOUTING:
			return "shouting"
		LoudnessTracker.Loudness.SOFT:
			return "soft"
		LoudnessTracker.Loudness.NORMAL:
			return "normal"
		_:
			return "unvoiced"


func _count_lines(path: String, needle: String) -> int:
	var count: int = 0
	if not FileAccess.file_exists(path):
		return 0
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if line.contains(needle):
			count += 1
	return count


func _microphone_condition() -> String:
	if AudioServer.get_input_device_list().is_empty():
		return "empty_device_list"
	var err: int = AudioServer.set_input_device_active(true)
	if err != OK:
		return "activation_error(%d)" % err
	AudioServer.set_input_device_active(false)
	return "no_frames"


func _audio_server_calls(source: String) -> Array:
	var calls: Array = []
	var needle: String = "AudioServer."
	var index: int = source.find(needle)
	while index >= 0:
		var start: int = index + needle.length()
		var end: int = start
		while end < source.length():
			var code: int = source.unicode_at(end)
			var is_ident: bool = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95
			if not is_ident:
				break
			end += 1
		var call_name: String = source.substr(start, end - start)
		if call_name != "" and not calls.has(call_name):
			calls.append(call_name)
		index = source.find(needle, end)
	calls.sort()
	return calls


func _gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for sub: String in dir.get_directories():
		out.append_array(_gd_files(dir_path.path_join(sub)))
	for file: String in dir.get_files():
		if file.get_extension() == "gd":
			out.append(dir_path.path_join(file))
	return out


# 1. The only thing that leaves the microphone code is a level.
func test_the_only_thing_that_leaves_the_microphone_is_a_level() -> void:
	var script: Script = load(MICROPHONE_SCRIPT) as Script
	assert_not_null(script, "microphone script exists")
	if script == null:
		return
	var public_methods: Array[String] = []
	var return_types_ok: bool = true
	var no_device_names: bool = true
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = str(method["name"])
		if method_name.begins_with("_"):
			continue
		public_methods.append(method_name)
		if method_name.to_lower().contains("device") or method_name.to_lower().contains("frame"):
			no_device_names = false
		var ret: Dictionary = method["return"]
		var ret_type: int = int(ret["type"])
		if ret_type != TYPE_NIL and ret_type != TYPE_FLOAT:
			return_types_ok = false
	public_methods.sort()
	var signal_names: Array[String] = []
	var signals_ok: bool = true
	for sig: Dictionary in script.get_script_signal_list():
		var sig_name: String = str(sig["name"])
		signal_names.append(sig_name)
		var args: Array = sig["args"]
		if sig_name == "unavailable":
			if args.size() != 0:
				signals_ok = false
		elif sig_name == "level":
			if args.size() != 1:
				signals_ok = false
			else:
				var arg: Dictionary = args[0]
				if int(arg["type"]) != TYPE_FLOAT:
					signals_ok = false
		else:
			signals_ok = false
		signals_ok = signals_ok and not sig_name.to_lower().contains("device")
	signal_names.sort()
	var public_vars: Array[String] = []
	var var_types_ok: bool = true
	var exported: Array[String] = []
	for prop: Dictionary in script.get_script_property_list():
		var usage: int = int(prop["usage"])
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var pname: String = str(prop["name"])
		if (usage & PROPERTY_USAGE_EDITOR) != 0:
			exported.append(pname)
		if pname.begins_with("_"):
			continue
		public_vars.append(pname)
		var ptype: int = int(prop["type"])
		if pname == "is_open":
			if ptype != TYPE_BOOL:
				var_types_ok = false
		elif pname == "level_db":
			if ptype != TYPE_FLOAT:
				var_types_ok = false
		else:
			var_types_ok = false
	public_vars.sort()
	var frame_readers: Array[String] = []
	var audio_callers: Array[String] = []
	var device_activators: Array[String] = []
	var other_audio_calls: Dictionary[String, Array] = {}
	for file: String in _gd_files(SRC_ROOT):
		var source: String = FileAccess.get_file_as_string(file)
		if source.contains("get_input_frames"):
			frame_readers.append(file)
		if source.contains("set_input_device_active"):
			device_activators.append(file)
		if source.contains("AudioServer"):
			audio_callers.append(file)
			if file != MICROPHONE_SCRIPT:
				other_audio_calls[file] = _audio_server_calls(source)
	var silence: PackedVector2Array = PackedVector2Array()
	silence.resize(256)
	var silence_db: float = Microphone.level_of(silence)
	var square: PackedVector2Array = PackedVector2Array()
	for index: int in 1000:
		var sign_value: float = 1.0 if index % 2 == 0 else -1.0
		square.append(Vector2(sign_value, sign_value))
	var square_db: float = Microphone.level_of(square)
	var sine: PackedVector2Array = PackedVector2Array()
	for index: int in 4410:
		var sample: float = sin(TAU * 100.0 * float(index) / 4410.0) * 0.5
		sine.append(Vector2(sample, sample))
	var sine_db: float = Microphone.level_of(sine)
	var silence_text: String = "-INF" if is_inf(silence_db) else "%.2f" % silence_db
	print("hearing: microphone public methods %s, signals %s, vars %s, exported %s; get_input_frames only in %s, set_input_device_active only in %s, AudioServer in %s, other AudioServer calls %s; level_of silence %s, full-scale square %.2f dBFS, half-amplitude sine %.2f dBFS (want -9.03)" % [str(public_methods), str(signal_names), str(public_vars), str(exported), str(frame_readers), str(device_activators), str(audio_callers), str(other_audio_calls), silence_text, square_db, sine_db])
	assert_true(return_types_ok, "every public method returns void or a float level")
	assert_true(no_device_names, "no public method names a device or frames")
	assert_eq(signal_names, ["level", "unavailable"], "only the level and unavailable signals")
	assert_true(signals_ok, "level carries one float and unavailable carries nothing")
	assert_eq(public_vars, ["is_open", "level_db"], "only is_open and level_db are public variables")
	assert_true(var_types_ok, "is_open is bool and level_db is float")
	assert_eq(exported.size(), 0, "no exported variables: %s" % [str(exported)])
	assert_true(public_methods.has("open") and public_methods.has("close") and public_methods.has("level_of"), "open, close and level_of are public: %s" % [str(public_methods)])
	assert_eq(frame_readers.size(), 1, "only one file under src/ reads input frames: %s" % [str(frame_readers)])
	assert_true(frame_readers.has(MICROPHONE_SCRIPT), "the microphone reads the input frames")
	assert_eq(device_activators.size(), 1, "only one file under src/ activates the input device: %s" % [str(device_activators)])
	assert_true(device_activators.has(MICROPHONE_SCRIPT), "only Microphone activates the input device")
	assert_true(audio_callers.has(MICROPHONE_SCRIPT), "the microphone still names AudioServer")
	var allowed_other_calls: Array[String] = ["get_input_device_list", "set_input_device"]
	var bad_audio_calls: Array[String] = []
	for file: String in other_audio_calls.keys():
		var calls: Array = other_audio_calls[file]
		for call_name: Variant in calls:
			var call_text: String = str(call_name)
			if not allowed_other_calls.has(call_text):
				bad_audio_calls.append("%s: %s" % [file, call_text])
	assert_eq(bad_audio_calls.size(), 0, "other files naming AudioServer call only get_input_device_list or set_input_device: %s" % [str(bad_audio_calls)])
	assert_eq(silence_db, -INF, "digital silence is -INF")
	assert_almost_eq(square_db, 0.0, 0.01, "a full-scale square wave is about 0 dBFS")
	assert_almost_eq(sine_db, -9.0309, 0.02, "a half-amplitude sine is about -9.03 dBFS")


# 2. With no microphone the game says so once and carries on.
func test_with_no_microphone_the_game_says_so_once_and_carries_on() -> void:
	var timeout_s: float = _tuning.hearing.input_start_timeout_s
	var condition: String = _microphone_condition()
	var suite_dir: String = Log.log_dir
	Log.log_dir = "res://reports/test_hearing_logs"
	DirAccess.make_dir_recursive_absolute(Log.log_dir)
	var log_path: String = Log.file_path()
	var file: FileAccess = FileAccess.open(log_path, FileAccess.WRITE)
	if file != null:
		file.store_string("")
		file.close()
	_notices = []
	var hearing: Hearing = _make_hearing(false)
	_world.add_child(hearing)
	var timeout_ticks: int = int(round(timeout_s * float(TICKS_PER_SECOND)))
	await _settle(timeout_ticks + 30)
	var after_timeout_notices: int = _notices.size()
	var after_timeout_warns: int = _count_lines(log_path, "[WARN] [hearing]")
	await _settle(120)
	var later_notices: int = _notices.size()
	var later_warns: int = _count_lines(log_path, "[WARN] [hearing]")
	var still_in_tree: bool = hearing.is_inside_tree()
	var has_mic: bool = hearing.has_microphone
	var notice_key: String = str(_notices[0]) if _notices.size() > 0 else ""
	var cloud: CloudBody = _make_cloud("m", "drizzle", Vector3(5.0, 0.0, 0.0))
	hearing.global_position = Vector3.ZERO
	hearing.fake_enabled = true
	hearing.fake_db = 12.0
	var weather: Weather = _make_weather(cloud)
	var before_mood: float = cloud.model.mood
	_step_mood(weather, 2.0)
	var after_mood: float = cloud.model.mood
	var want_rise: float = _expected_shout_rise(cloud, 12.0, 2.0)
	Log.log_dir = suite_dir
	print("hearing: no microphone condition %s, timeout %.1f s (%d ticks): notices %d then %d, warns %d then %d, has_microphone %s, still in tree %s, notice %s, fake shout at 5 m mood %.2f -> %.2f (want +%.2f)" % [condition, timeout_s, timeout_ticks, after_timeout_notices, later_notices, after_timeout_warns, later_warns, str(has_mic), str(still_in_tree), notice_key, before_mood, after_mood, want_rise])
	assert_almost_eq(timeout_s, 2.0, 0.0001, "hearing.input_start_timeout_s is 2 s")
	assert_eq(after_timeout_notices, 1, "one notice after the timeout")
	assert_eq(after_timeout_warns, 1, "one hearing warn line after the timeout")
	assert_eq(later_notices, 1, "no second notice on later ticks")
	assert_eq(later_warns, 1, "no second warn line on later ticks")
	assert_eq(notice_key, "hearing.notice.no_microphone", "the notice carries the key")
	assert_false(has_mic, "has_microphone is false")
	assert_true(still_in_tree, "the hearing node stays in the tree")
	assert_almost_eq(after_mood, before_mood + want_rise, 0.001, "the fake still upsets a cloud at 5 m")


# 3. The debug key fakes any loudness.
func test_the_debug_key_fakes_any_loudness() -> void:
	var hearing: Hearing = _make_hearing(true)
	_world.add_child(hearing)
	var label: Label = _debug_label_of(hearing)
	assert_not_null(label, "the debug label exists under a CanvasLayer")
	if label == null:
		return
	var start_fake: bool = hearing.fake_enabled
	var start_visible: bool = label.visible
	await _tap_key(KEY_F3)
	var on_fake: bool = hearing.fake_enabled
	var on_visible: bool = label.visible
	var on_relative: float = hearing.relative_db()
	var on_voiced: bool = hearing.is_voiced()
	var on_loudness: LoudnessTracker.Loudness = hearing.loudness()
	var on_text: String = label.text
	await _tap_key(KEY_BRACKETRIGHT)
	var up_one: float = hearing.fake_db
	await _tap_key(KEY_BRACKETLEFT)
	await _tap_key(KEY_BRACKETLEFT)
	var down_one: float = hearing.fake_db
	for _i: int in 40:
		await _tap_key(KEY_BRACKETRIGHT)
	var high: float = hearing.fake_db
	var high_relative: float = hearing.relative_db()
	var high_loudness: LoudnessTracker.Loudness = hearing.loudness()
	for _i: int in 70:
		await _tap_key(KEY_BRACKETLEFT)
	var low: float = hearing.fake_db
	var low_relative: float = hearing.relative_db()
	var low_loudness: LoudnessTracker.Loudness = hearing.loudness()
	hearing.fake_db = 0.0
	for _i: int in 8:
		await _tap_key(KEY_BRACKETLEFT)
	var soft_db: float = hearing.fake_db
	var soft_loudness: LoudnessTracker.Loudness = hearing.loudness()
	var soft_text: String = label.text
	hearing.fake_db = 12.0
	var shout_relative: float = hearing.relative_db()
	var shout_voiced: bool = hearing.is_voiced()
	var shout_loudness: LoudnessTracker.Loudness = hearing.loudness()
	var shout_text: String = label.text
	await _tap_key(KEY_F3)
	var off_fake: bool = hearing.fake_enabled
	var off_visible: bool = label.visible
	var off_voiced: bool = hearing.is_voiced()
	var off_loudness: LoudnessTracker.Loudness = hearing.loudness()
	var want_on_text: String = _content.text("hearing.debug.fake") % [0.0, _content.text("hearing.loudness.normal")]
	var want_soft_text: String = _content.text("hearing.debug.fake") % [-8.0, _content.text("hearing.loudness.soft")]
	var want_shout_text: String = _content.text("hearing.debug.fake") % [12.0, _content.text("hearing.loudness.shouting")]
	print("hearing: F3 fake %s -> %s, label visible %s -> %s; ] +1 dB -> %.2f, [ [ -> %.2f; clamp high %.2f rel %.2f %s, low %.2f rel %.2f %s; -8 dB %s; +12 dB rel %.2f %s voiced %s; second F3 off fake %s label visible %s voiced %s %s; texts '%s' '%s' '%s'" % [str(start_fake), str(on_fake), str(start_visible), str(on_visible), up_one, down_one, high, high_relative, _loudness_word(high_loudness), low, low_relative, _loudness_word(low_loudness), _loudness_word(soft_loudness), shout_relative, _loudness_word(shout_loudness), str(shout_voiced), str(off_fake), str(off_visible), str(off_voiced), _loudness_word(off_loudness), on_text, soft_text, shout_text])
	assert_false(start_fake, "the fake starts off")
	assert_false(start_visible, "the label is hidden while the fake is off")
	assert_true(on_fake, "F3 turns the fake on")
	assert_true(on_visible, "the label is visible while the fake is on")
	assert_almost_eq(on_relative, 0.0, 0.001, "fake at 0 dB")
	assert_true(on_voiced, "the fake is voiced")
	assert_eq(on_loudness, LoudnessTracker.Loudness.NORMAL, "0 dB is normal")
	assert_almost_eq(up_one, 1.0, 0.001, "] adds 1 dB")
	assert_almost_eq(down_one, -1.0, 0.001, "[ subtracts 1 dB")
	assert_almost_eq(high, 31.75, 0.001, "fake_db clamps at the top of the encodable range")
	assert_almost_eq(high_relative, 31.75, 0.001, "relative_db follows the clamp")
	assert_eq(high_loudness, LoudnessTracker.Loudness.SHOUTING, "the top of the range is shouting")
	assert_almost_eq(low, -31.75, 0.001, "fake_db clamps at the bottom of the encodable range")
	assert_almost_eq(low_relative, -31.75, 0.001, "relative_db follows the lower clamp")
	assert_eq(low_loudness, LoudnessTracker.Loudness.NORMAL, "below the soft band is normal")
	assert_almost_eq(soft_db, -8.0, 0.001, "eight [ presses reach -8 dB")
	assert_eq(soft_loudness, LoudnessTracker.Loudness.SOFT, "-8 dB is soft talk")
	assert_almost_eq(shout_relative, 12.0, 0.001, "fake_db 12 is +12 dB relative")
	assert_eq(shout_loudness, LoudnessTracker.Loudness.SHOUTING, "+12 dB is shouting")
	assert_true(shout_voiced, "the fake shout is voiced")
	assert_false(off_fake, "a second F3 turns the fake off")
	assert_false(off_visible, "the label is hidden again")
	assert_false(off_voiced, "with the fake off and no microphone the player is not voiced")
	assert_eq(off_loudness, LoudnessTracker.Loudness.UNVOICED, "with the fake off the tracker is unvoiced")
	assert_eq(on_text, want_on_text, "the label shows the fake level and loudness")
	assert_eq(soft_text, want_soft_text, "the label shows soft talk")
	assert_eq(shout_text, want_shout_text, "the label shows shouting")


# 4. A shout upsets a cloud at 5 m and not at 20 m.
func test_a_shout_upsetting_a_cloud_at_5_m_and_not_at_20_m() -> void:
	var mood_def: MoodDef = _content.weather.mood
	var mood_tuning: TuningDef.Mood = _tuning.mood
	var hearing: Hearing = _make_hearing(true)
	_world.add_child(hearing)
	hearing.global_position = Vector3.ZERO
	var speaker: Node3D = Node3D.new()
	_world.add_child(speaker)
	hearing.speaker = speaker
	hearing.fake_enabled = true
	hearing.fake_db = 12.0
	var cloud: CloudBody = _make_cloud("m", "drizzle", Vector3.ZERO)
	var weather: Weather = _make_weather(cloud)
	var start_mood: float = float(mood_def.min_value)
	var want_rise: float = _expected_shout_rise(cloud, 12.0, 2.0)
	speaker.global_position = Vector3(5.0, 0.0, 0.0)
	cloud.model.mood = start_mood
	_step_mood(weather, 2.0)
	var mood_5: float = cloud.model.mood
	speaker.global_position = Vector3(20.0, 0.0, 0.0)
	cloud.model.mood = start_mood
	_step_mood(weather, 2.0)
	var mood_20: float = cloud.model.mood
	speaker.global_position = Vector3(mood_tuning.shout_in_m, 0.0, 0.0)
	cloud.model.mood = start_mood
	_step_mood(weather, 2.0)
	var mood_edge_in: float = cloud.model.mood
	speaker.global_position = Vector3(mood_tuning.shout_fade_m, 0.0, 0.0)
	cloud.model.mood = start_mood
	_step_mood(weather, 2.0)
	var mood_edge_out: float = cloud.model.mood
	print("hearing: shout +12 dB 2 s: 5 m mood %.2f -> %.2f (rise %.2f, want %.2f); 20 m %.2f -> %.2f (rise %.2f); edge at %.1f m rise %.2f, edge at %.1f m rise %.2f" % [start_mood, mood_5, mood_5 - start_mood, want_rise, start_mood, mood_20, mood_20 - start_mood, mood_tuning.shout_in_m, mood_edge_in - start_mood, mood_tuning.shout_fade_m, mood_edge_out - start_mood])
	assert_almost_eq(mood_5 - start_mood, want_rise, 0.001, "5 m: mood rises by shout_gain_per_db_s * (12 - shout_db) * temper * 2")
	assert_gt(want_rise, 0.0, "the expected rise is positive")
	assert_almost_eq(mood_20 - start_mood, 0.0, 0.001, "20 m: the mood does not rise")
	assert_almost_eq(mood_edge_in - start_mood, want_rise, 0.001, "at shout_in_m the shout has full effect")
	assert_almost_eq(mood_edge_out - start_mood, 0.0, 0.001, "at shout_fade_m the shout has no effect")


# 5. Soft talk and quiet reach the cloud.
func test_soft_talk_and_quiet_reach_the_cloud() -> void:
	var mood_tuning: TuningDef.Mood = _tuning.mood
	var hearing: Hearing = _make_hearing(true)
	_world.add_child(hearing)
	hearing.global_position = Vector3.ZERO
	var speaker: Node3D = Node3D.new()
	_world.add_child(speaker)
	speaker.global_position = Vector3(5.0, 0.0, 0.0)
	hearing.speaker = speaker
	var cloud: CloudBody = _make_cloud("m", "drizzle", Vector3.ZERO)
	var weather: Weather = _make_weather(cloud)
	var start_mood: float = 50.0
	cloud.model.mood = start_mood
	hearing.fake_enabled = true
	hearing.fake_db = -8.0
	_step_mood(weather, 1.0)
	var after_soft: float = cloud.model.mood
	cloud.model.mood = start_mood
	hearing.fake_enabled = false
	_step_mood(weather, 1.0)
	var after_quiet: float = cloud.model.mood
	print("hearing: fake -8 dB at 5 m 1 s mood %.2f -> %.2f (soft loss %.2f/s); fake off mood %.2f -> %.2f (quiet loss %.2f/s)" % [start_mood, after_soft, mood_tuning.soft_loss_s, start_mood, after_quiet, mood_tuning.quiet_loss_s])
	assert_almost_eq(after_soft, start_mood - mood_tuning.soft_loss_s, 0.001, "soft talk lowers the mood at soft_loss_s")
	assert_almost_eq(after_quiet, start_mood - mood_tuning.quiet_loss_s, 0.001, "quiet lowers the mood at quiet_loss_s")


# 6. listen_to_voices off adds nothing.
func test_listen_to_voices_off_adds_nothing() -> void:
	var mood_tuning: TuningDef.Mood = _tuning.mood
	var hearing: Hearing = _make_hearing(true)
	_world.add_child(hearing)
	hearing.global_position = Vector3.ZERO
	var speaker: Node3D = Node3D.new()
	_world.add_child(speaker)
	speaker.global_position = Vector3(5.0, 0.0, 0.0)
	hearing.speaker = speaker
	var cloud: CloudBody = _make_cloud("m", "drizzle", Vector3.ZERO)
	var weather: Weather = _make_weather(cloud)
	var start_mood: float = 50.0
	hearing.fake_enabled = true
	hearing.fake_db = 12.0
	hearing.listen_to_voices = false
	cloud.model.mood = start_mood
	var voices_off: Array[CloudModel.Voice] = []
	var events_off: Array[CloudModel.Event] = []
	hearing.mood_inputs(cloud, voices_off, events_off)
	_step_mood(weather, 1.0)
	var after_off: float = cloud.model.mood
	hearing.listen_to_voices = true
	cloud.model.mood = start_mood
	var voices_on: Array[CloudModel.Voice] = []
	var events_on: Array[CloudModel.Event] = []
	hearing.mood_inputs(cloud, voices_on, events_on)
	var on_relative: float = voices_on[0].relative_db if voices_on.size() > 0 else NAN
	var on_distance: float = voices_on[0].distance_m if voices_on.size() > 0 else NAN
	_step_mood(weather, 1.0)
	var after_on: float = cloud.model.mood
	var want_rise: float = _expected_shout_rise(cloud, 12.0, 1.0)
	print("hearing: listen_to_voices off adds %d voices (%d events), mood %.2f -> %.2f; on adds %d voices (+%.2f dB at %.2f m), mood %.2f -> %.2f (rise %.2f)" % [voices_off.size(), events_off.size(), start_mood, after_off, voices_on.size(), on_relative, on_distance, start_mood, after_on, after_on - start_mood])
	assert_eq(voices_off.size(), 0, "listen_to_voices off adds no voice")
	assert_eq(events_off.size(), 0, "listen_to_voices off adds no event")
	assert_almost_eq(after_off, start_mood - mood_tuning.quiet_loss_s, 0.001, "with no voice the cloud is quiet")
	assert_eq(voices_on.size(), 1, "listen_to_voices on adds one voice")
	assert_eq(events_on.size(), 0, "hearing adds no events")
	assert_almost_eq(on_relative, 12.0, 0.001, "the voice carries the fake relative level")
	assert_almost_eq(on_distance, 5.0, 0.001, "the voice carries the distance in metres")
	assert_almost_eq(after_on - start_mood, want_rise, 0.001, "the voice shouts at 5 m")


# 7. Made-up levels through feed_level reach the tracker.
func test_levels_fed_to_hearing_reach_the_tracker() -> void:
	var hearing_tuning: TuningDef.HearingTuning = _tuning.hearing
	var hearing: Hearing = _make_hearing(true)
	_world.add_child(hearing)
	var interval_s: float = hearing_tuning.interval_s
	var room_level: float = -30.0
	var floor_samples: int = int(round(hearing_tuning.noise_floor_steady_s / interval_s))
	for _i: int in floor_samples:
		hearing.feed_level(room_level)
	var tracker_floor: float = hearing._tracker.floor_db
	var room_voiced: bool = hearing.is_voiced()
	var room_relative: float = hearing.relative_db()
	var room_loudness: LoudnessTracker.Loudness = hearing.loudness()
	for _i: int in floor_samples:
		hearing.feed_level(room_level)
	var steady_voiced: bool = hearing.is_voiced()
	var normal_level: float = -20.0
	for _i: int in 40:
		hearing.feed_level(normal_level)
	var normal_voiced: bool = hearing.is_voiced()
	var normal_relative: float = hearing.relative_db()
	var normal_loudness: LoudnessTracker.Loudness = hearing.loudness()
	var shout_level: float = normal_level + 14.0
	for _i: int in 10:
		hearing.feed_level(shout_level)
	var shout_voiced: bool = hearing.is_voiced()
	var shout_relative: float = hearing.relative_db()
	var shout_loudness: LoudnessTracker.Loudness = hearing.loudness()
	print("hearing: fed room %.1f dBFS x %d -> tracker floor %.2f (room %.2f), voiced %s relative %.2f %s; steady room voiced %s; normal %.1f dBFS -> voiced %s relative %.2f %s; shout %.1f dBFS -> voiced %s relative %.2f %s" % [room_level, floor_samples, tracker_floor, room_level, str(room_voiced), room_relative, _loudness_word(room_loudness), str(steady_voiced), normal_level, str(normal_voiced), normal_relative, _loudness_word(normal_loudness), shout_level, str(shout_voiced), shout_relative, _loudness_word(shout_loudness)])
	assert_almost_eq(tracker_floor, room_level, 0.001, "the room level measured at the start becomes the floor")
	assert_false(room_voiced, "the quiet room is not voiced")
	assert_almost_eq(room_relative, room_level - hearing_tuning.baseline_start_db, 0.001, "the tracker's relative level starts against its starting baseline")
	assert_eq(room_loudness, LoudnessTracker.Loudness.UNVOICED, "the quiet room is unvoiced")
	assert_false(steady_voiced, "a steady room at the measured floor is still not voiced")
	assert_true(normal_voiced, "normal talk is voiced")
	assert_almost_eq(normal_relative, 0.0, 0.001, "normal talk is the baseline")
	assert_eq(normal_loudness, LoudnessTracker.Loudness.NORMAL, "normal talk is normal")
	assert_true(shout_voiced, "the shout is voiced")
	assert_almost_eq(shout_relative, 14.0, 0.001, "the shout is 14 dB over the baseline")
	assert_eq(shout_loudness, LoudnessTracker.Loudness.SHOUTING, "14 dB over the baseline is shouting")


# 8. P2.7b: the voice carries the byte-rounded level the label classifies.
func test_a_fake_level_at_the_top_of_the_soft_band_reaches_the_cloud_as_soft_talk() -> void:
	var mood_tuning: TuningDef.Mood = _tuning.mood
	var hearing: Hearing = _make_hearing(true)
	_world.add_child(hearing)
	hearing.global_position = Vector3.ZERO
	var speaker: Node3D = Node3D.new()
	_world.add_child(speaker)
	speaker.global_position = Vector3(5.0, 0.0, 0.0)
	hearing.speaker = speaker
	var cloud: CloudBody = _make_cloud("m", "drizzle", Vector3.ZERO)
	var weather: Weather = _make_weather(cloud)
	hearing.fake_enabled = true
	hearing.fake_db = -3.9
	var label: Label = _debug_label_of(hearing)
	var label_text: String = label.text if label != null else ""
	var word: String = _loudness_word(hearing.loudness())
	var heard: float = hearing.heard_db()
	var encoded_db: float = LoudnessTracker.decode_db(LoudnessTracker.encode_db(heard))
	var voices: Array[CloudModel.Voice] = []
	var events: Array[CloudModel.Event] = []
	hearing.mood_inputs(cloud, voices, events)
	var voice_db: float = voices[0].relative_db if voices.size() > 0 else NAN
	var start_mood: float = 50.0
	cloud.model.mood = start_mood
	_step_mood(weather, 1.0)
	var after: float = cloud.model.mood
	print("hearing: fake -3.90 dB at 5 m: heard %.2f dB, label '%s' (%s), voice %.2f dB (want encoded %.2f dB); mood %.2f -> %.2f (want soft %.2f/s -> %.2f)" % [heard, label_text, word, voice_db, encoded_db, start_mood, after, mood_tuning.soft_loss_s, start_mood - mood_tuning.soft_loss_s])
	assert_true(heard > -4.0 and heard < -3.75, "the fake level sits in (-4.0, -3.75) dB before encoding")
	assert_eq(word, "soft", "the label classifies the encoded level as soft")
	assert_true(label_text.contains(_content.text("hearing.loudness.soft")), "the debug label says soft")
	assert_eq(voices.size(), 1, "mood_inputs adds one voice")
	assert_almost_eq(voice_db, encoded_db, 0.0001, "the voice carries the encoded level the label classifies")
	assert_almost_eq(after, start_mood - mood_tuning.soft_loss_s, 0.001, "the cloud hears soft talk and loses soft_loss_s")


# 9. P2.7b: the notice is deferred, so a listener connected right after
# add_child hears it once, and a second open() adds none.
func test_a_notice_connected_after_add_child_hears_the_no_microphone_notice_once() -> void:
	var condition: String = _microphone_condition()
	var settle_ticks: int = 10
	if condition == "no_frames":
		settle_ticks = int(round(_tuning.hearing.input_start_timeout_s * float(TICKS_PER_SECOND))) + 30
	var hearing: Hearing = Hearing.new()
	hearing.configure(_content)
	_world.add_child(hearing)
	hearing.notice.connect(_on_notice)
	await _settle(settle_ticks)
	var after_connect_count: int = _notices.size()
	var first_key: String = str(_notices[0]) if _notices.size() > 0 else ""
	var microphone: Microphone = hearing._microphone
	var had_microphone: bool = microphone != null
	if microphone != null:
		microphone.open()
	await _settle(settle_ticks)
	var after_second_open_count: int = _notices.size()
	var has_mic: bool = hearing.has_microphone
	print("hearing: notice connected after add_child, microphone condition %s, %d frame(s): %d notice(s) (%s); after a second open() %d notice(s); has_microphone %s; microphone child %s" % [condition, settle_ticks, after_connect_count, first_key, after_second_open_count, str(has_mic), str(had_microphone)])
	assert_true(had_microphone, "the hearing node has a microphone child")
	assert_eq(after_connect_count, 1, "the deferred notice reaches a listener connected after add_child")
	assert_eq(first_key, "hearing.notice.no_microphone", "the notice carries the key")
	assert_eq(after_second_open_count, 1, "a second open() adds no second notice")
