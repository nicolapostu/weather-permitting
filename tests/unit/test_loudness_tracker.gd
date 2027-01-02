extends GutTest
## P1.5: LoudnessTracker turns 50 ms level samples into a personal relative
## level, a loudness class and the one byte sent in the player packet
## (ARCHITECTURE 6). Every trace is made-up dBFS numbers, not audio frames.

var _result: ContentLoadResult = null
var _hearing: TuningDef.HearingTuning = null


func before_all() -> void:
	_result = ContentLoader.load_all()
	if _result.is_ok():
		_hearing = _result.content.tuning.hearing


func _tracker(p_floor_db: float = NAN) -> LoudnessTracker:
	assert_not_null(_hearing, "content loaded: %s" % [_result.messages()])
	return LoudnessTracker.new(_hearing, p_floor_db)


func _feed(tracker: LoudnessTracker, level_db: float, seconds: float) -> void:
	var samples: int = int(round(seconds / _hearing.interval_s))
	for _sample: int in samples:
		tracker.update(level_db)


func test_noise_floor_keys_are_in_content() -> void:
	assert_not_null(_hearing)
	if _hearing == null:
		return
	assert_almost_eq(_hearing.noise_floor_start_db, -60.0, 0.0001)
	assert_almost_eq(_hearing.noise_floor_steady_s, 1.0, 0.0001)
	assert_almost_eq(_hearing.noise_floor_steady_range_db, 3.0, 0.0001)
	assert_almost_eq(_hearing.noise_floor_memory_s, 120.0, 0.0001)
	assert_almost_eq(_hearing.noise_floor_dropout_s, 0.5, 0.0001)


func test_first_voiced_sample_sets_the_baseline() -> void:
	var tracker: LoudnessTracker = _tracker()
	assert_almost_eq(tracker.baseline_db, -26.0, 0.0001)
	assert_almost_eq(tracker.floor_db, -60.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)
	assert_eq(tracker.encoded_byte, 0)
	_feed(tracker, -100.0, 1.0)
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -26.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)
	tracker.update(-40.0)
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_eq(tracker.encoded_byte, 128)
	print("1 s at -100 dBFS then a first word at -40 dBFS: floor -60 -> %.2f dBFS, baseline -26 -> %.2f dBFS, relative %.2f dB" % [tracker.floor_db, tracker.baseline_db, tracker.relative_db])


func test_a_loud_first_sample_is_not_a_shout() -> void:
	var tracker: LoudnessTracker = _tracker()
	tracker.update(-10.0)
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.baseline_db, -10.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	print("first sample -10 dBFS: baseline %.2f dBFS, relative %.2f dB, shouting=%s" % [tracker.baseline_db, tracker.relative_db, tracker.loudness == LoudnessTracker.Loudness.SHOUTING])


func test_a_shout_14_db_over_normal_is_caught_within_150_ms() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 10.0)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	var elapsed_ms: int = -1
	for index: int in 10:
		tracker.update(-26.0)
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			elapsed_ms = (index + 1) * int(round(_hearing.interval_s * 1000.0))
			break
	print("shout 14 dB over -40 dBFS: caught in %d ms (limit 150), relative %.2f dB, byte %d" % [elapsed_ms, tracker.relative_db, tracker.encoded_byte])
	assert_eq(elapsed_ms, 50)
	assert_lte(elapsed_ms, 150)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.SHOUTING)
	assert_almost_eq(tracker.relative_db, 14.0, 0.0001)
	assert_eq(tracker.encoded_byte, 184)
	assert_almost_eq(LoudnessTracker.decode_db(tracker.encoded_byte), 14.0, 0.125)


func test_quiet_and_loud_speakers_trip_at_their_own_baseline_plus_shout_db() -> void:
	var offsets: Array[float] = [0.0, 30.0]
	for offset: float in offsets:
		var tracker: LoudnessTracker = _tracker()
		var normal: float = -45.0 + offset
		_feed(tracker, -100.0 + offset, 1.0)
		_feed(tracker, normal, 20.0)
		assert_almost_eq(tracker.baseline_db, normal, 0.0001)
		assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL, "normal at %.1f dBFS" % normal)
		_feed(tracker, normal + 8.0, 0.5)
		assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL, "normal+8 at %.1f dBFS" % (normal + 8.0))
		assert_almost_eq(tracker.relative_db, 8.0, 0.0001)
		var at_eight: float = tracker.relative_db
		_feed(tracker, normal + 9.0, 0.5)
		assert_eq(tracker.loudness, LoudnessTracker.Loudness.SHOUTING, "normal+9 at %.1f dBFS" % (normal + 9.0))
		assert_almost_eq(tracker.relative_db, 9.0, 0.0001)
		print("speaker normal %.1f dBFS: +8 dB (%.1f dBFS) relative %.2f normal, +9 dB (%.1f dBFS) relative %.2f shouting" % [normal, normal + 8.0, at_eight, normal + 9.0, tracker.relative_db])


func test_constant_fan_never_trips() -> void:
	var tracker: LoudnessTracker = _tracker()
	var total: int = int(round(60.0 / _hearing.interval_s))
	var shout_samples: int = 0
	var max_relative_db: float = -INF
	var first_voiced: bool = false
	for index: int in total:
		tracker.update(-30.0)
		if index == 0:
			first_voiced = tracker.voiced
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			shout_samples += 1
		max_relative_db = maxf(max_relative_db, tracker.relative_db)
	print("constant -30 dBFS fan for 60 s from a cold start: first voiced=%s, last voiced=%s, shout samples=%d/%d, max relative %.2f dB, baseline %.2f dBFS, floor %.2f dBFS" % [first_voiced, tracker.voiced, shout_samples, total, max_relative_db, tracker.baseline_db, tracker.floor_db])
	assert_eq(shout_samples, 0)
	assert_true(first_voiced)
	assert_true(tracker.voiced)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_almost_eq(tracker.baseline_db, -30.0, 0.0001)
	assert_almost_eq(tracker.floor_db, -60.0, 0.0001)
	assert_lte(max_relative_db, 0.0)


func test_a_calibrated_fan_is_never_voiced() -> void:
	var tracker: LoudnessTracker = _tracker(-30.0)
	var total: int = int(round(60.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	for _index: int in total:
		tracker.update(-30.0)
		if tracker.voiced:
			voiced_samples += 1
	tracker.update(-18.0)
	print("fan at -30 dBFS measured as the room at open: voiced %d of %d fan samples; a word at -18 dBFS then reads relative %.2f dB" % [voiced_samples, total, tracker.relative_db])
	assert_eq(voiced_samples, 0)
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.baseline_db, -18.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_20_s_of_silence_does_not_make_the_next_word_a_shout() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 20.0)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	_feed(tracker, -100.0, 20.0)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)
	assert_eq(tracker.encoded_byte, 0)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	tracker.update(-40.0)
	print("first word after 20 s silence: relative %.2f dB, baseline %.2f dBFS, shouting=%s" % [tracker.relative_db, tracker.baseline_db, tracker.loudness == LoudnessTracker.Loudness.SHOUTING])
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_a_talking_player_with_pauses_stays_voiced() -> void:
	var tracker: LoudnessTracker = _tracker(-50.0)
	var speech_samples: int = 0
	var voiced_samples: int = 0
	var gap_samples: int = 0
	var gap_voiced: int = 0
	var shout_samples: int = 0
	var total: int = int(round(60.0 / _hearing.interval_s))
	for index: int in total:
		# 1.5 s of speech at -25 dBFS, then a 0.1 s gap at the room's -50 dBFS.
		var in_gap: bool = index % 32 >= 30
		tracker.update(-50.0 if in_gap else -25.0)
		if in_gap:
			gap_samples += 1
			if tracker.voiced:
				gap_voiced += 1
		else:
			speech_samples += 1
			if tracker.voiced:
				voiced_samples += 1
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			shout_samples += 1
	print("60 s of speech at -25 dBFS over a -50 dBFS room measured at open: voiced %d of %d speech samples, gap frames voiced %d of %d, shout samples %d, baseline %.2f dBFS, floor %.2f dBFS" % [voiced_samples, speech_samples, gap_voiced, gap_samples, shout_samples, tracker.baseline_db, tracker.floor_db])
	assert_gt(speech_samples, 1000, "the trace is mostly speech")
	assert_eq(voiced_samples, speech_samples, "every speech frame is voiced")
	assert_eq(gap_voiced, 0, "no gap frame is voiced")
	assert_eq(shout_samples, 0)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)
	assert_almost_eq(tracker.floor_db, -50.0, 0.0001)


func test_continuous_speech_is_never_swallowed() -> void:
	var tracker: LoudnessTracker = _tracker()
	var pattern: Array[float] = [-25.0, -23.0, -27.0, -24.0, -26.0]
	var total: int = int(round(120.0 / _hearing.interval_s))
	var unvoiced_samples: int = 0
	var shout_samples: int = 0
	for index: int in total:
		tracker.update(-25.0 if index < total / 2 else pattern[index % pattern.size()])
		if not tracker.voiced:
			unvoiced_samples += 1
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			shout_samples += 1
	print("120 s of speech (60 s flat at -25 dBFS, 60 s varying from -27 to -23 dBFS): unvoiced %d of %d, shout samples %d, floor %.2f dBFS, baseline %.2f dBFS" % [unvoiced_samples, total, shout_samples, tracker.floor_db, tracker.baseline_db])
	assert_eq(unvoiced_samples, 0)
	assert_eq(shout_samples, 0)
	assert_almost_eq(tracker.floor_db, -60.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)


func test_a_sustained_shout_stays_voiced() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 20.0)
	var total: int = int(round(30.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	var shout_samples: int = 0
	var first_not_shouting: int = -1
	for index: int in total:
		tracker.update(-26.0)
		if tracker.voiced:
			voiced_samples += 1
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			shout_samples += 1
		elif first_not_shouting < 0:
			first_not_shouting = index
	print("+14 dB shout held for 30 s: shouting %d samples (%.2f s), not shouting from sample %d, voiced %d of %d, floor %.2f dBFS" % [shout_samples, shout_samples * _hearing.interval_s, first_not_shouting, voiced_samples, total, tracker.floor_db])
	assert_eq(voiced_samples, total)
	assert_eq(shout_samples, 199)
	assert_eq(first_not_shouting, 199)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_almost_eq(tracker.baseline_db, -26.0, 0.0001)
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)


func test_a_steady_voice_after_a_long_shout_is_not_taken_for_background() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 20.0)
	_feed(tracker, -26.0, 25.0)
	var total: int = int(round(15.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	var first_relative_db: float = 0.0
	for index: int in total:
		tracker.update(-40.0)
		if index == 0:
			first_relative_db = tracker.relative_db
		if tracker.voiced:
			voiced_samples += 1
	print("normal voice again after 25 s of shouting: voiced %d of %d, first sample relative %.2f dB, last relative %.2f dB, baseline %.2f dBFS, floor %.2f dBFS" % [voiced_samples, total, first_relative_db, tracker.relative_db, tracker.baseline_db, tracker.floor_db])
	assert_eq(voiced_samples, total)
	assert_almost_eq(first_relative_db, -14.0, 0.0001, "the 20 s median has not moved back yet")
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_a_steady_background_below_the_voice_is_absorbed() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -25.0, 20.0)
	var total: int = int(round(10.0 / _hearing.interval_s))
	var voiced_fan_samples: int = 0
	for _index: int in total:
		tracker.update(-45.0)
		if tracker.voiced:
			voiced_fan_samples += 1
	print("fan at -45 dBFS under a -25 dBFS voice: heard as voice for %d samples (%.2f s), then floor %.2f dBFS, baseline %.2f dBFS" % [voiced_fan_samples, voiced_fan_samples * _hearing.interval_s, tracker.floor_db, tracker.baseline_db])
	assert_eq(voiced_fan_samples, 19)
	assert_almost_eq(tracker.floor_db, -45.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)
	tracker.update(-25.0)
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_a_background_that_wavers_is_not_absorbed() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -25.0, 20.0)
	var total: int = int(round(10.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	for index: int in total:
		tracker.update(-45.0 if index % 2 == 0 else -41.0)
		if tracker.voiced:
			voiced_samples += 1
	print("background wavering between -45 and -41 dBFS under a -25 dBFS voice: voiced %d of %d, floor %.2f dBFS" % [voiced_samples, total, tracker.floor_db])
	assert_eq(voiced_samples, total)
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)


func test_a_calibrated_room_tone_is_never_voiced() -> void:
	var tracker: LoudnessTracker = _tracker(-45.0)
	_feed(tracker, -45.0, 10.0)
	assert_eq(tracker.voiced, false)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)
	assert_eq(tracker.encoded_byte, 0)
	tracker.update(-25.0)
	print("room at -45 dBFS measured at open, then a word at -25 dBFS: relative %.2f dB, baseline %.2f dBFS, shouting=%s" % [tracker.relative_db, tracker.baseline_db, tracker.loudness == LoudnessTracker.Loudness.SHOUTING])
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_a_steady_voice_after_a_polluted_baseline_is_not_absorbed() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -25.0, 20.0)
	_feed(tracker, -10.0, 10.0)
	var total: int = int(round(15.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	for _index: int in total:
		tracker.update(-25.0)
		if tracker.voiced:
			voiced_samples += 1
	print("voice at -25 dBFS again after 10 s at -10 dBFS: voiced %d of %d, relative %.2f dB, baseline %.2f dBFS, floor %.2f dBFS" % [voiced_samples, total, tracker.relative_db, tracker.baseline_db, tracker.floor_db])
	assert_eq(voiced_samples, total)
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_a_steady_soft_talk_is_not_taken_for_background() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -25.0, 20.0)
	var total: int = int(round(5.0 / _hearing.interval_s))
	var soft_samples: int = 0
	for _index: int in total:
		tracker.update(-37.0)
		if tracker.loudness == LoudnessTracker.Loudness.SOFT:
			soft_samples += 1
	print("steady soft talk at -12 dB for 5 s: soft %d of %d, voiced=%s, floor %.2f dBFS" % [soft_samples, total, tracker.voiced, tracker.floor_db])
	assert_eq(soft_samples, total)
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)


func test_a_short_burst_does_not_drag_the_baseline_up() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 20.0)
	var baseline_before: float = tracker.baseline_db
	var burst_samples: int = int(round(1.5 / _hearing.interval_s))
	var burst_shouts: int = 0
	for _sample: int in burst_samples:
		tracker.update(-26.0)
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			burst_shouts += 1
	print("1.5 s +14 dB burst: baseline %.2f -> %.2f dBFS, shout samples %d/%d, last relative %.2f dB" % [baseline_before, tracker.baseline_db, burst_shouts, burst_samples, tracker.relative_db])
	assert_eq(burst_shouts, burst_samples)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 14.0, 0.0001)
	_feed(tracker, -40.0, 1.0)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)


func test_a_naturally_loud_voice_is_not_reported_as_shouting() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	var total: int = int(round(20.0 / _hearing.interval_s))
	var shout_samples: int = 0
	for _sample: int in total:
		tracker.update(-10.0)
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			shout_samples += 1
	print("naturally loud -10 dBFS speaker for 20 s: baseline %.2f dBFS, relative %.2f dB, shout samples %d/%d" % [tracker.baseline_db, tracker.relative_db, shout_samples, total])
	assert_eq(shout_samples, 0)
	assert_almost_eq(tracker.baseline_db, -10.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.voiced, true)


func test_loudness_class_thresholds() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -35.0, 20.0)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	_assert_reading(tracker, -39.0, -4.0, LoudnessTracker.Loudness.SOFT, "soft upper bound -4")
	_assert_reading(tracker, -38.0, -3.0, LoudnessTracker.Loudness.NORMAL, "above soft")
	_assert_reading(tracker, -47.0, -12.0, LoudnessTracker.Loudness.SOFT, "soft lower bound -12")
	_assert_reading(tracker, -34.0, 1.0, LoudnessTracker.Loudness.NORMAL, "normal")
	_assert_reading(tracker, -26.0, 9.0, LoudnessTracker.Loudness.SHOUTING, "shout bound 9")
	_assert_reading(tracker, -26.5, 8.5, LoudnessTracker.Loudness.NORMAL, "below shout")
	print("class thresholds at baseline -35 dBFS: -12 and -4 soft, -3 and +8.5 normal, +9 shouting")


func _assert_reading(tracker: LoudnessTracker, level_db: float, expected_relative_db: float, expected: LoudnessTracker.Loudness, label: String) -> void:
	tracker.update(level_db)
	assert_almost_eq(tracker.relative_db, expected_relative_db, 0.0001, label)
	assert_eq(tracker.loudness, expected, label)
	assert_eq(tracker.encoded_byte, LoudnessTracker.encode_db(tracker.relative_db), label)


func test_an_unvoiced_sample_is_byte_zero_and_says_so() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	tracker.update(-100.0)
	assert_eq(tracker.voiced, false)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)
	assert_almost_eq(tracker.relative_db, -74.0, 0.0001)
	assert_eq(tracker.encoded_byte, 0)
	assert_false(LoudnessTracker.is_voiced_byte(tracker.encoded_byte))
	assert_false(LoudnessTracker.is_voiced_byte(0))
	assert_true(LoudnessTracker.is_voiced_byte(1))
	assert_true(LoudnessTracker.is_voiced_byte(128))
	tracker.update(-26.0)
	assert_eq(tracker.encoded_byte, 128)
	assert_true(LoudnessTracker.is_voiced_byte(tracker.encoded_byte))
	var quiet: LoudnessTracker = _tracker()
	_feed(quiet, -100.0, 1.0)
	_feed(quiet, -35.0, 20.0)
	quiet.update(-67.0)
	assert_eq(quiet.encoded_byte, 1, "a voiced sample at the bottom of the range is byte 1, never 0")
	assert_true(LoudnessTracker.is_voiced_byte(quiet.encoded_byte))
	print("unvoiced sample: byte 0, is_voiced_byte false; a voiced -32 dB sample: byte 1; a voiced 0 dB sample: byte 128")


func test_one_byte_encoding_round_trips_relative_levels() -> void:
	assert_eq(LoudnessTracker.encode_db(0.0), 128)
	assert_eq(LoudnessTracker.encode_db(9.0), 164)
	assert_eq(LoudnessTracker.encode_db(-12.0), 80)
	assert_eq(LoudnessTracker.encode_db(14.0), 184)
	assert_eq(LoudnessTracker.encode_db(-1000.0), 0)
	assert_eq(LoudnessTracker.encode_db(1000.0), 255)
	assert_eq(LoudnessTracker.encode_db(8.9), 163)
	assert_eq(LoudnessTracker.encode_db(9.1), 164)
	assert_eq(LoudnessTracker.encode_db(-4.1), 111)
	assert_almost_eq(LoudnessTracker.decode_db(128), 0.0, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(164), 9.0, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(80), -12.0, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(184), 14.0, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(163), 8.75, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(111), -4.25, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(0), -32.0, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(255), 31.75, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(300), 31.75, 0.0001)
	assert_almost_eq(LoudnessTracker.decode_db(-5), -32.0, 0.0001)
	print("one-byte encoding: 0 dB -> 128, +9 dB -> 164, -12 dB -> 80, +14 dB -> 184; +8.9 -> 163 (8.75), +9.1 -> 164 (9.00); range -32.00 to +31.75 dB in 0.25 dB steps")


func test_the_byte_never_claims_more_than_was_measured() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -35.0, 20.0)
	tracker.update(-26.1)
	print("measured +%.2f dB -> byte %d (%.2f dB), normal; " % [tracker.relative_db, tracker.encoded_byte, LoudnessTracker.decode_db(tracker.encoded_byte)])
	assert_eq(tracker.encoded_byte, 163)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)
	assert_lte(LoudnessTracker.decode_db(tracker.encoded_byte), tracker.relative_db)
	tracker.update(-25.9)
	print("measured +%.2f dB -> byte %d (%.2f dB), shouting" % [tracker.relative_db, tracker.encoded_byte, LoudnessTracker.decode_db(tracker.encoded_byte)])
	assert_eq(tracker.encoded_byte, 164)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.SHOUTING)
	assert_lte(LoudnessTracker.decode_db(tracker.encoded_byte), tracker.relative_db)


func test_a_voice_returning_after_a_two_minute_shout_is_not_taken_for_background() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 20.0)
	_feed(tracker, -26.0, 120.0)
	var total: int = int(round(30.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	var shout_samples: int = 0
	var first_relative_db: float = 0.0
	for index: int in total:
		tracker.update(-40.0)
		if index == 0:
			first_relative_db = tracker.relative_db
		if tracker.voiced:
			voiced_samples += 1
		if tracker.loudness == LoudnessTracker.Loudness.SHOUTING:
			shout_samples += 1
	print("normal voice again after 120 s of shouting: voiced %d of %d, first sample relative %.2f dB, last relative %.2f dB, shout samples %d, baseline %.2f dBFS, floor %.2f dBFS" % [voiced_samples, total, first_relative_db, tracker.relative_db, shout_samples, tracker.baseline_db, tracker.floor_db])
	assert_eq(voiced_samples, total)
	assert_eq(shout_samples, 0)
	assert_almost_eq(first_relative_db, -14.0, 0.0001, "the 20 s median has not moved back yet")
	assert_almost_eq(tracker.floor_db, -100.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -40.0, 0.0001)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_a_shout_longer_than_the_memory_becomes_the_voice() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -40.0, 20.0)
	_feed(tracker, -26.0, 150.0)
	var total: int = int(round(30.0 / _hearing.interval_s))
	var voiced_samples: int = 0
	for _index: int in total:
		tracker.update(-40.0)
		if tracker.voiced:
			voiced_samples += 1
	print("normal voice again after 150 s of shouting, past the %.0f s memory: voiced %d of %d, floor %.2f dBFS, baseline %.2f dBFS" % [_hearing.noise_floor_memory_s, voiced_samples, total, tracker.floor_db, tracker.baseline_db])
	assert_eq(voiced_samples, 19)
	assert_almost_eq(tracker.floor_db, -40.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -26.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.UNVOICED)


func test_a_fan_that_was_the_speaker_is_heard_until_the_memory_runs_out() -> void:
	var tracker: LoudnessTracker = _tracker()
	_feed(tracker, -100.0, 1.0)
	_feed(tracker, -45.0, 20.0)
	assert_almost_eq(tracker.baseline_db, -45.0, 0.0001, "with no voice yet the fan is the speaker")
	_feed(tracker, -25.0, 20.0)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)
	var fan_samples: int = int(round(2.0 / _hearing.interval_s))
	var voiced_fan_samples: int = 0
	for _spell: int in 8:
		for _sample: int in fan_samples:
			tracker.update(-45.0)
			if tracker.voiced:
				voiced_fan_samples += 1
		_feed(tracker, -25.0, 20.0)
	print("fan at -45 dBFS taken for the speaker at the start, then 2 s of fan after every 20 s of voice at -25 dBFS: heard as voice for %d samples (%.2f s) over the %.0f s memory, then floor %.2f dBFS, baseline %.2f dBFS" % [voiced_fan_samples, voiced_fan_samples * _hearing.interval_s, _hearing.noise_floor_memory_s, tracker.floor_db, tracker.baseline_db])
	assert_eq(voiced_fan_samples, 219)
	assert_almost_eq(tracker.floor_db, -45.0, 0.0001)
	assert_almost_eq(tracker.baseline_db, -25.0, 0.0001)


func test_a_lone_frame_far_below_the_floor_is_not_a_quieter_room() -> void:
	var tracker: LoudnessTracker = _tracker(-50.0)
	tracker.update(-90.0)
	assert_almost_eq(tracker.floor_db, -50.0, 0.0001, "one frame far below the measured room is a dropout")
	_feed(tracker, -45.0, 10.0)
	assert_eq(tracker.voiced, false, "the room 5 dB over the measured floor is not a voice")
	assert_almost_eq(tracker.baseline_db, -26.0, 0.0001)
	tracker.update(-25.0)
	print("room measured at -50 dBFS, one frame at -90 dBFS, 10 s at -45 dBFS, then a word at -25 dBFS: relative %.2f dB, baseline %.2f dBFS, shouting=%s, floor %.2f dBFS" % [tracker.relative_db, tracker.baseline_db, tracker.loudness == LoudnessTracker.Loudness.SHOUTING, tracker.floor_db])
	assert_eq(tracker.voiced, true)
	assert_almost_eq(tracker.relative_db, 0.0, 0.0001)
	assert_eq(tracker.loudness, LoudnessTracker.Loudness.NORMAL)


func test_the_floor_follows_a_quieter_room() -> void:
	var tracker: LoudnessTracker = _tracker(-50.0)
	tracker.update(-52.0)
	assert_almost_eq(tracker.floor_db, -52.0, 0.0001, "within the voiced margin the floor follows at once")
	var total: int = int(round(_hearing.noise_floor_dropout_s / _hearing.interval_s))
	for index: int in total:
		tracker.update(-90.0)
		if index < total - 1:
			assert_almost_eq(tracker.floor_db, -52.0, 0.0001, "frame %d of a level far below the floor" % (index + 1))
	assert_almost_eq(tracker.floor_db, -90.0, 0.0001, "after noise_floor_dropout_s the floor follows")
	tracker.update(-110.0)
	assert_almost_eq(tracker.floor_db, -90.0, 0.0001, "the count starts again: one frame far below is a dropout")
	print("floor -50 -> -52 dBFS at once, then -90 dBFS after %.2f s; one frame at -110 dBFS leaves it at %.2f dBFS" % [_hearing.noise_floor_dropout_s, tracker.floor_db])
