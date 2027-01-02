extends GutTest
## P1.4: CloudModel. DESIGN 4: every row of the mood table, the mood bands,
## temper, the rain a cloud holds and what happens when it goes off
## (ARCHITECTURE 3, 5 and 6).

const NORMAL_DB: float = 0.0
const NEAR_M: float = 1.0
const STEP_S: float = 0.1

var _content: Content = null


func before_all() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	assert_true(result.is_ok(), "load errors: %s" % [result.messages()])
	_content = result.content


func _cloud(size_id: String = "m", element_id: String = "drizzle") -> CloudModel:
	return CloudModel.new(_content, size_id, element_id)


func _voices(relative_db: float, distance_m: float = NEAR_M) -> Array[CloudModel.Voice]:
	var voices: Array[CloudModel.Voice] = [CloudModel.Voice.new(relative_db, distance_m)]
	return voices


func _two_voices(first_db: float, second_db: float, distance_m: float = NEAR_M) -> Array[CloudModel.Voice]:
	var voices: Array[CloudModel.Voice] = [
		CloudModel.Voice.new(first_db, distance_m),
		CloudModel.Voice.new(second_db, distance_m),
	]
	return voices


func _no_voices() -> Array[CloudModel.Voice]:
	var voices: Array[CloudModel.Voice] = []
	return voices


func _no_events() -> Array[CloudModel.Event]:
	var events: Array[CloudModel.Event] = []
	return events


func _events_one(event: CloudModel.Event) -> Array[CloudModel.Event]:
	var events: Array[CloudModel.Event] = [event]
	return events


func _events_two(first: CloudModel.Event, second: CloudModel.Event) -> Array[CloudModel.Event]:
	var events: Array[CloudModel.Event] = [first, second]
	return events


func _events_three(first: CloudModel.Event, second: CloudModel.Event, third: CloudModel.Event) -> Array[CloudModel.Event]:
	var events: Array[CloudModel.Event] = [first, second, third]
	return events


## Steps a cloud with one voiced player and no events.
func _hear(cloud: CloudModel, relative_db: float, distance_m: float, delta_s: float) -> CloudModel.StepResult:
	return cloud.step(delta_s, _voices(relative_db, distance_m), _no_events())


## Steps a cloud while someone talks normally (level 0 dB, the middle of normal
## talking), so quiet never stacks on top of the events a test is measuring.
func _step_quietly_suppressed(cloud: CloudModel, delta_s: float, events: Array[CloudModel.Event]) -> CloudModel.StepResult:
	return cloud.step(delta_s, _voices(NORMAL_DB, NEAR_M), events)


## Puts a Drizzle cloud at a chosen mood with lightning (25 each, temper 1.0)
## while someone talks normally.
func _raise(cloud: CloudModel, strikes: int) -> void:
	var events: Array[CloudModel.Event] = []
	for index: int in strikes:
		events.append(CloudModel.Event.lightning(NEAR_M))
	_step_quietly_suppressed(cloud, STEP_S, events)


func test_temper_comes_from_the_element() -> void:
	var expected: Dictionary[String, float] = {
		"drizzle": 1.0, "breeze": 1.1, "sun": 0.7, "frost": 0.9, "fog": 0.6, "thunder": 1.5,
	}
	for element_id: String in expected:
		var cloud: CloudModel = _cloud("m", element_id)
		assert_eq(cloud.element_id, element_id)
		assert_almost_eq(cloud.temper, expected[element_id], 0.0001, "temper of %s" % element_id)


func test_volume_starts_at_the_size_rain_capacity() -> void:
	assert_almost_eq(_cloud("s").volume, 15.0, 0.0001, "S holds 15 s of rain")
	assert_almost_eq(_cloud("m").volume, 25.0, 0.0001, "M holds 25 s of rain")
	assert_almost_eq(_cloud("l").volume, 40.0, 0.0001, "L holds 40 s of rain")
	var cloud: CloudModel = _cloud("m")
	assert_eq(cloud.size_id, "m")
	assert_almost_eq(cloud.mood, 0.0, 0.0001)
	assert_eq(cloud.band().id, "calm")
	assert_false(cloud.is_going_off())


# Mood table row: "Normal talking | nothing. Talking is free."
func test_mood_normal_talking_does_nothing() -> void:
	for level: float in [-3.9, -3.0, 0.0, 5.0, 8.5]:
		var cloud: CloudModel = _cloud()
		_raise(cloud, 2)
		assert_almost_eq(cloud.mood, 50.0, 0.0001)
		_hear(cloud, level, NEAR_M, 10.0)
		assert_almost_eq(cloud.mood, 50.0, 0.0001, "normal talk at %.1f dB changes nothing" % level)


# Mood table row: "Shouting within 8 m | +3 per second for each decibel past
# your own shouting point, up to +45 per second".
func test_mood_shouting_adds_per_db_per_second() -> void:
	var cloud: CloudModel = _cloud()
	_hear(cloud, 10.0, 4.0, 2.0)
	assert_almost_eq(cloud.mood, 6.0, 0.0001, "1 dB past the shouting point (9) gives 3/s for 2 s")
	var border: CloudModel = _cloud()
	_hear(border, 9.0, 1.0, 5.0)
	assert_almost_eq(border.mood, 0.0, 0.0001, "at the shouting point itself there is no gain")
	var louder: CloudModel = _cloud()
	_hear(louder, 20.0, 8.0, 0.5)
	assert_almost_eq(louder.mood, 16.5, 0.0001, "11 dB past gives 33/s for 0.5 s at 8 m")


# Mood table row: "Shouting within 8 m (fades to nothing at 14 m)".
func test_mood_shouting_fades_from_shout_in_m_to_nothing_at_shout_fade_m() -> void:
	# 19 dB is 10 dB past the shouting point: 30 per second without fade.
	var inside: CloudModel = _cloud()
	_hear(inside, 19.0, 8.0, 1.0)
	assert_almost_eq(inside.mood, 30.0, 0.0001, "at 8 m the shout is at full strength")
	var fading: CloudModel = _cloud()
	_hear(fading, 19.0, 10.0, 1.0)
	assert_almost_eq(fading.mood, 20.0, 0.0001, "at 10 m it is two thirds")
	var half: CloudModel = _cloud()
	_hear(half, 19.0, 11.0, 1.0)
	assert_almost_eq(half.mood, 15.0, 0.0001, "at 11 m it is half")
	var gone: CloudModel = _cloud()
	_hear(gone, 19.0, 14.0, 5.0)
	assert_almost_eq(gone.mood, 0.0, 0.0001, "at 14 m it is nothing")
	var far: CloudModel = _cloud()
	_hear(far, 19.0, 20.0, 5.0)
	assert_almost_eq(far.mood, 0.0, 0.0001, "past 14 m it is nothing")
	var near: CloudModel = _cloud()
	_hear(near, 19.0, 2.0, 1.0)
	assert_almost_eq(near.mood, 30.0, 0.0001, "inside 8 m distance does not fade it")


func test_mood_shouting_is_capped_at_gain_max() -> void:
	# 30 dB is 21 dB past, 3 * 21 = 63, capped at 45 per second.
	var drizzle: CloudModel = _cloud()
	_hear(drizzle, 30.0, 1.0, 1.0)
	assert_almost_eq(drizzle.mood, 45.0, 0.0001)
	# The cap applies before temper: Thunder's 1.5 gives 45 * 1.5.
	var thunder: CloudModel = _cloud("m", "thunder")
	_hear(thunder, 30.0, 1.0, 1.0)
	assert_almost_eq(thunder.mood, 67.5, 0.0001)
	# 24 dB is 15 dB past: exactly the cap with no excess lost.
	var at_cap: CloudModel = _cloud()
	_hear(at_cap, 24.0, 1.0, 1.0)
	assert_almost_eq(at_cap.mood, 45.0, 0.0001)


# Mood table row: "Talking softly to it | -4 per second".
func test_mood_talking_softly_loses_per_second() -> void:
	var cloud: CloudModel = _cloud()
	_raise(cloud, 2)
	_hear(cloud, -8.0, 2.0, 2.0)
	assert_almost_eq(cloud.mood, 42.0, 0.0001, "soft talk loses 4/s for 2 s, with no quiet added")
	var lower_edge: CloudModel = _cloud()
	_raise(lower_edge, 2)
	_hear(lower_edge, -11.0, 1.0, 1.0)
	assert_almost_eq(lower_edge.mood, 46.0, 0.0001, "-11 dB is soft talk")
	var upper_edge: CloudModel = _cloud()
	_raise(upper_edge, 2)
	_hear(upper_edge, -5.0, 1.0, 1.0)
	assert_almost_eq(upper_edge.mood, 46.0, 0.0001, "-5 dB is soft talk")
	var top_of_band: CloudModel = _cloud()
	_raise(top_of_band, 2)
	_hear(top_of_band, -4.0, 1.0, 1.0)
	assert_almost_eq(top_of_band.mood, 46.0, 0.0001, "-4 dB is soft talk, the top of the band")
	var bottom_of_band: CloudModel = _cloud()
	_raise(bottom_of_band, 2)
	_hear(bottom_of_band, -12.0, 1.0, 1.0)
	assert_almost_eq(bottom_of_band.mood, 46.0, 0.0001, "-12 dB is soft talk, the bottom of the band")
	var normal: CloudModel = _cloud()
	_raise(normal, 2)
	_hear(normal, -3.9, 1.0, 2.0)
	assert_almost_eq(normal.mood, 50.0, 0.0001, "just above -4 dB is normal talking")
	var below: CloudModel = _cloud()
	_raise(below, 2)
	_hear(below, -12.1, 1.0, 2.0)
	assert_almost_eq(below.mood, 50.0, 0.0001, "just below -12 dB is not soft talk")


# Mood table row: "Quiet | -1.5 per second".
func test_mood_quiet_loses_per_second() -> void:
	var cloud: CloudModel = _cloud()
	_raise(cloud, 2)
	cloud.step(10.0, _no_voices(), _no_events())
	assert_almost_eq(cloud.mood, 35.0, 0.0001, "10 s of quiet loses 15")
	var floor_cloud: CloudModel = _cloud()
	floor_cloud.step(100.0, _no_voices(), _no_events())
	assert_almost_eq(floor_cloud.mood, 0.0, 0.0001, "mood never falls below 0")


# Mood table row: "Patting it (hold, within reach) | -10 per second".
func test_mood_patting_loses_per_second() -> void:
	var cloud: CloudModel = _cloud()
	_raise(cloud, 2)
	cloud.step(2.0, _no_voices(), _events_one(CloudModel.Event.pat()))
	assert_almost_eq(cloud.mood, 30.0, 0.0001, "patting loses 10/s for 2 s, and is not quiet on top")
	var held: CloudModel = _cloud()
	_raise(held, 2)
	held.step(1.0, _no_voices(), _events_one(CloudModel.Event.pat()))
	assert_almost_eq(held.mood, 40.0, 0.0001, "first held second")
	held.step(1.0, _no_voices(), _events_one(CloudModel.Event.pat()))
	assert_almost_eq(held.mood, 30.0, 0.0001, "second held second")


# Mood table row: "Humming (a button, no microphone needed) | -5 per second".
func test_mood_humming_loses_per_second() -> void:
	var cloud: CloudModel = _cloud()
	_raise(cloud, 2)
	cloud.step(2.0, _no_voices(), _events_one(CloudModel.Event.hum()))
	assert_almost_eq(cloud.mood, 40.0, 0.0001, "humming loses 5/s for 2 s, and is not quiet on top")
	var hummed: CloudModel = _cloud()
	_raise(hummed, 2)
	hummed.step(1.0, _no_voices(), _events_one(CloudModel.Event.hum()))
	assert_almost_eq(hummed.mood, 45.0, 0.0001, "one second of humming")
	# Humming replaces soft talk, as DESIGN 4 says: a soft-talker who is also
	# humming would otherwise stack, so keep them separate: hum alone is -5.
	var softly: CloudModel = _cloud()
	_raise(softly, 2)
	_hear(softly, -8.0, NEAR_M, 1.0)
	assert_almost_eq(softly.mood, 46.0, 0.0001, "soft talk is -4, hum is -5")


# Mood table row: "Bumping into something | +6 for each m/s of impact above
# 1.5 m/s". As in spikes/balance/mood.py, 1.5 m/s is the free threshold and an
# impact above it costs 6 per m/s of its speed.
func test_mood_bumping_adds_per_mps_for_impacts_above_free() -> void:
	var bump_4: CloudModel = _cloud()
	_step_quietly_suppressed(bump_4, 1.0, _events_one(CloudModel.Event.bump(4.0)))
	assert_almost_eq(bump_4.mood, 24.0, 0.0001, "4.0 m/s: 6 for each m/s of impact")
	var bump_2_5: CloudModel = _cloud()
	_step_quietly_suppressed(bump_2_5, 1.0, _events_one(CloudModel.Event.bump(2.5)))
	assert_almost_eq(bump_2_5.mood, 15.0, 0.0001, "2.5 m/s: 6 for each m/s of impact")
	var bump_max: CloudModel = _cloud()
	_step_quietly_suppressed(bump_max, 1.0, _events_one(CloudModel.Event.bump(4.5)))
	assert_almost_eq(bump_max.mood, 27.0, 0.0001, "4.5 m/s: 6 for each m/s of impact")
	var free_bump: CloudModel = _cloud()
	_step_quietly_suppressed(free_bump, 1.0, _events_one(CloudModel.Event.bump(1.5)))
	assert_almost_eq(free_bump.mood, 0.0, 0.0001, "at 1.5 m/s a bump is free")
	var slow_bump: CloudModel = _cloud()
	_step_quietly_suppressed(slow_bump, 1.0, _events_one(CloudModel.Event.bump(1.0)))
	assert_almost_eq(slow_bump.mood, 0.0, 0.0001, "below 1.5 m/s a bump costs nothing")
	# A bump is a moment, not a rate: a tenth of a second gives the same 24.
	var quick: CloudModel = _cloud()
	_step_quietly_suppressed(quick, STEP_S, _events_one(CloudModel.Event.bump(4.0)))
	assert_almost_eq(quick.mood, 24.0, 0.0001, "impact speed does not depend on step length")


# Mood table row: "Lightning within 12 m | +25".
func test_mood_lightning_within_range_adds_gain() -> void:
	var inside: CloudModel = _cloud()
	_step_quietly_suppressed(inside, STEP_S, _events_one(CloudModel.Event.lightning(4.0)))
	assert_almost_eq(inside.mood, 25.0, 0.0001, "lightning at 4 m adds 25")
	var on_the_line: CloudModel = _cloud()
	_step_quietly_suppressed(on_the_line, STEP_S, _events_one(CloudModel.Event.lightning(12.0)))
	assert_almost_eq(on_the_line.mood, 25.0, 0.0001, "at 12 m it is still within range")
	var just_out: CloudModel = _cloud()
	_step_quietly_suppressed(just_out, STEP_S, _events_one(CloudModel.Event.lightning(12.1)))
	assert_almost_eq(just_out.mood, 0.0, 0.0001, "at 12.1 m it is out of range")
	var far: CloudModel = _cloud()
	_step_quietly_suppressed(far, STEP_S, _events_one(CloudModel.Event.lightning(20.0)))
	assert_almost_eq(far.mood, 0.0, 0.0001, "at 20 m it is out of range")
	var thunder: CloudModel = _cloud("m", "thunder")
	_step_quietly_suppressed(thunder, STEP_S, _events_one(CloudModel.Event.lightning(1.0)))
	assert_almost_eq(thunder.mood, 37.5, 0.0001, "Thunder's temper 1.5 multiplies the gain")


# Mood table row: "Church bell, school playground, barking dog | like a shout,
# at marked places and times".
func test_mood_town_noise_acts_like_a_shout() -> void:
	var noise: CloudModel = _cloud()
	noise.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(19.0, 4.0)))
	assert_almost_eq(noise.mood, 30.0, 0.0001, "19 dB at 4 m for 1 s is the shout rate, no quiet added")
	var shout: CloudModel = _cloud()
	_hear(shout, 19.0, 4.0, 1.0)
	assert_almost_eq(noise.mood, shout.mood, 0.0001, "a town noise gives exactly what a shout gives")
	var fading: CloudModel = _cloud()
	fading.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(19.0, 11.0)))
	assert_almost_eq(fading.mood, 15.0, 0.0001, "a town noise fades with distance like a shout")
	var out_of_range: CloudModel = _cloud()
	out_of_range.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(19.0, 14.0)))
	assert_almost_eq(out_of_range.mood, 0.0, 0.0001, "a town noise 14 m away fades to nothing")
	var quiet_level: CloudModel = _cloud()
	quiet_level.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(9.0, 1.0)))
	assert_almost_eq(quiet_level.mood, 0.0, 0.0001, "at the shouting point a town noise adds nothing")
	var thunder: CloudModel = _cloud("m", "thunder")
	thunder.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(19.0, 4.0)))
	assert_almost_eq(thunder.mood, 45.0, 0.0001, "Thunder's temper 1.5 multiplies a town noise too")


func test_gains_are_multiplied_by_temper_and_losses_are_not() -> void:
	var expected: Dictionary[String, float] = {
		"drizzle": 1.0, "breeze": 1.1, "sun": 0.7, "frost": 0.9, "fog": 0.6, "thunder": 1.5,
	}
	for element_id: String in expected:
		var temper: float = expected[element_id]
		var shout: CloudModel = _cloud("m", element_id)
		_hear(shout, 19.0, 4.0, 1.0)
		assert_almost_eq(shout.mood, 30.0 * temper, 0.0001, "%s shout gain scales by temper" % element_id)
		var bump: CloudModel = _cloud("m", element_id)
		_step_quietly_suppressed(bump, STEP_S, _events_one(CloudModel.Event.bump(4.0)))
		assert_almost_eq(bump.mood, 24.0 * temper, 0.0001, "%s bump gain scales by temper" % element_id)
		var bolt: CloudModel = _cloud("m", element_id)
		_step_quietly_suppressed(bolt, STEP_S, _events_one(CloudModel.Event.lightning(1.0)))
		assert_almost_eq(bolt.mood, 25.0 * temper, 0.0001, "%s lightning gain scales by temper" % element_id)
		var noise: CloudModel = _cloud("m", element_id)
		noise.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(19.0, 4.0)))
		assert_almost_eq(noise.mood, 30.0 * temper, 0.0001, "%s town noise gain scales by temper" % element_id)
		# One lightning strike (25 * temper, at least 15) leaves room to lose a row
		# without reaching 0, so a scaled loss would show.
		var base_mood: float = 25.0 * temper
		var soft: CloudModel = _cloud("m", element_id)
		_raise(soft, 1)
		_hear(soft, -8.0, NEAR_M, 1.0)
		assert_almost_eq(soft.mood, base_mood - 4.0, 0.0001, "%s soft talk loss is not scaled" % element_id)
		var quiet: CloudModel = _cloud("m", element_id)
		_raise(quiet, 1)
		quiet.step(1.0, _no_voices(), _no_events())
		assert_almost_eq(quiet.mood, base_mood - 1.5, 0.0001, "%s quiet loss is not scaled" % element_id)
		var pat: CloudModel = _cloud("m", element_id)
		_raise(pat, 1)
		pat.step(1.0, _no_voices(), _events_one(CloudModel.Event.pat()))
		assert_almost_eq(pat.mood, base_mood - 10.0, 0.0001, "%s pat loss is not scaled" % element_id)
		var hum: CloudModel = _cloud("m", element_id)
		_raise(hum, 1)
		hum.step(1.0, _no_voices(), _events_one(CloudModel.Event.hum()))
		assert_almost_eq(hum.mood, base_mood - 5.0, 0.0001, "%s hum loss is not scaled" % element_id)


func test_mood_bands_cover_the_scale() -> void:
	var calm_zero: CloudModel = _cloud()
	assert_eq(calm_zero.band().id, "calm", "0 is calm")
	# A bump at speed s adds 6 * s: 4.0 gives 24, 3.5 gives 21, 2.5 gives 15.
	var calm_top: CloudModel = _cloud()
	_step_quietly_suppressed(calm_top, STEP_S, _events_two(CloudModel.Event.bump(4.0), CloudModel.Event.bump(2.5)))
	assert_almost_eq(calm_top.mood, 39.0, 0.0001, "39 is the top of calm")
	assert_eq(calm_top.band().id, "calm")
	var uneasy_low: CloudModel = _cloud()
	_step_quietly_suppressed(uneasy_low, STEP_S, _events_two(CloudModel.Event.lightning(1.0), CloudModel.Event.bump(2.5)))
	assert_almost_eq(uneasy_low.mood, 40.0, 0.0001, "40 is the bottom of uneasy")
	assert_eq(uneasy_low.band().id, "uneasy")
	var uneasy_high: CloudModel = _cloud()
	_step_quietly_suppressed(uneasy_high, STEP_S, _events_three(CloudModel.Event.bump(4.0), CloudModel.Event.bump(4.0), CloudModel.Event.bump(3.5)))
	assert_almost_eq(uneasy_high.mood, 69.0, 0.0001, "69 is the top of uneasy")
	assert_eq(uneasy_high.band().id, "uneasy")
	var upset_low: CloudModel = _cloud()
	_step_quietly_suppressed(upset_low, STEP_S, _events_three(CloudModel.Event.lightning(1.0), CloudModel.Event.bump(4.0), CloudModel.Event.bump(3.5)))
	assert_almost_eq(upset_low.mood, 70.0, 0.0001, "70 is the bottom of upset")
	assert_eq(upset_low.band().id, "upset")
	var upset_high: CloudModel = _cloud()
	_step_quietly_suppressed(upset_high, STEP_S, _events_two(CloudModel.Event.lightning(1.0), CloudModel.Event.lightning(1.0)))
	_step_quietly_suppressed(upset_high, STEP_S, _events_two(CloudModel.Event.lightning(1.0), CloudModel.Event.bump(4.0)))
	assert_almost_eq(upset_high.mood, 99.0, 0.0001, "99 is the top of upset")
	assert_eq(upset_high.band().id, "upset")
	var goes_off: CloudModel = _cloud()
	var half_way: CloudModel.StepResult = _step_quietly_suppressed(
		goes_off,
		STEP_S,
		_events_two(CloudModel.Event.lightning(1.0), CloudModel.Event.lightning(1.0))
	)
	assert_false(half_way.went_off, "50 does not go off")
	var top: CloudModel.StepResult = _step_quietly_suppressed(
		goes_off,
		STEP_S,
		_events_two(CloudModel.Event.lightning(1.0), CloudModel.Event.lightning(1.0))
	)
	assert_almost_eq(goes_off.mood, 100.0, 0.0001, "100 goes off")
	assert_true(goes_off.is_going_off())
	assert_true(top.went_off, "the result reports the step that went off")
	assert_null(goes_off.band(), "going off is past the top band")


func test_going_off_empties_release_share_over_release_s_with_three_strikes() -> void:
	var cloud: CloudModel = _cloud("m", "drizzle")
	var trigger: CloudModel.StepResult = _step_quietly_suppressed(
		cloud,
		STEP_S,
		[
			CloudModel.Event.lightning(NEAR_M),
			CloudModel.Event.lightning(NEAR_M),
			CloudModel.Event.lightning(NEAR_M),
			CloudModel.Event.lightning(NEAR_M),
		]
	)
	assert_true(trigger.went_off, "100 sets the cloud off")
	assert_true(cloud.is_going_off())
	assert_almost_eq(cloud.mood, 100.0, 0.0001)
	assert_almost_eq(cloud.volume, 25.0, 0.0001, "no rain has left yet")
	assert_almost_eq(trigger.rain_released, 0.0, 0.0001)
	assert_eq(trigger.thunder_strikes, 0)
	var released: float = 0.0
	var strikes: int = 0
	for index: int in 40:
		var result: CloudModel.StepResult = cloud.step(STEP_S, _no_voices(), _no_events())
		released += result.rain_released
		strikes += result.thunder_strikes
		if index == 9:
			# 10 steps = 1 s of the 4 s release. 40% of 25 s is 10 s, so 2.5 a second.
			assert_almost_eq(released, 2.5, 0.00001, "1 s empties 2.5 of rain")
			assert_almost_eq(cloud.volume, 22.5, 0.00001)
			assert_eq(strikes, 0, "first strike is a third of the way through")
			assert_true(cloud.is_going_off())
			assert_almost_eq(cloud.mood, 100.0, 0.0001, "mood holds at the top while going off")
		if index == 19:
			assert_almost_eq(released, 5.0, 0.00001, "2 s empties half of the 40% share")
			assert_almost_eq(cloud.volume, 20.0, 0.00001)
			assert_eq(strikes, 1, "one strike by halfway")
			assert_true(cloud.is_going_off())
			assert_null(cloud.band())
	assert_almost_eq(released, 10.0, 0.00001, "40% of 25 s is 10 s of rain")
	assert_almost_eq(cloud.volume, 15.0, 0.00001, "40% of the cloud has rained out")
	assert_eq(strikes, 3, "thunder strikes three times")
	assert_false(cloud.is_going_off())
	assert_almost_eq(cloud.mood, 30.0, 0.0001, "after going off mood returns to 30")
	assert_eq(cloud.band().id, "calm")


func test_going_off_empties_the_same_share_of_each_size() -> void:
	var capacities: Dictionary[String, float] = {"s": 15.0, "m": 25.0, "l": 40.0}
	for size_id: String in capacities:
		var cloud: CloudModel = _cloud(size_id, "drizzle")
		_step_quietly_suppressed(
			cloud,
			STEP_S,
			[
				CloudModel.Event.lightning(NEAR_M),
				CloudModel.Event.lightning(NEAR_M),
				CloudModel.Event.lightning(NEAR_M),
				CloudModel.Event.lightning(NEAR_M),
			]
		)
		assert_true(cloud.is_going_off(), "%s goes off" % size_id)
		var released: float = 0.0
		var strikes: int = 0
		for index: int in 40:
			var result: CloudModel.StepResult = cloud.step(STEP_S, _no_voices(), _no_events())
			released += result.rain_released
			strikes += result.thunder_strikes
		assert_almost_eq(released, capacities[size_id] * 0.4, 0.00001, "%s empties 40%%" % size_id)
		assert_almost_eq(cloud.volume, capacities[size_id] * 0.6, 0.00001, "%s keeps 60%%" % size_id)
		assert_eq(strikes, 3, "%s strikes three times" % size_id)
		assert_almost_eq(cloud.mood, 30.0, 0.0001)
		assert_false(cloud.is_going_off())


func test_inputs_are_ignored_while_going_off() -> void:
	var cloud: CloudModel = _cloud("m", "drizzle")
	_step_quietly_suppressed(
		cloud,
		STEP_S,
		[
			CloudModel.Event.lightning(NEAR_M),
			CloudModel.Event.lightning(NEAR_M),
			CloudModel.Event.lightning(NEAR_M),
			CloudModel.Event.lightning(NEAR_M),
		]
	)
	assert_true(cloud.is_going_off())
	var loud: Array[CloudModel.Voice] = [CloudModel.Voice.new(30.0, NEAR_M)]
	var events: Array[CloudModel.Event] = [CloudModel.Event.bump(4.5), CloudModel.Event.lightning(NEAR_M)]
	var result: CloudModel.StepResult = cloud.step(1.0, loud, events)
	assert_false(result.went_off, "a cloud already going off does not go off again")
	assert_almost_eq(cloud.mood, 100.0, 0.0001, "shouts and bumps do not move mood during the release")
	assert_almost_eq(result.rain_released, 2.5, 0.0001, "the release runs at its own rate")
	assert_almost_eq(cloud.volume, 22.5, 0.0001)
	assert_true(cloud.is_going_off())


func test_town_noise_and_quiet() -> void:
	# A town noise at a distance that fades it to zero still counts as sound: it
	# is not silence, so quiet does not also take 1.5.
	var far_noise: CloudModel = _cloud()
	_raise(far_noise, 2)
	far_noise.step(1.0, _no_voices(), _events_one(CloudModel.Event.town_noise(19.0, 20.0)))
	assert_almost_eq(far_noise.mood, 50.0, 0.0001, "a town noise out of earshot is not quiet")
	# A bump does not stop quiet: quiet is about sound, and the bump is a moment.
	var bumped: CloudModel = _cloud()
	_raise(bumped, 2)
	_step_quietly_suppressed(bumped, STEP_S, _events_one(CloudModel.Event.bump(4.0)))
	assert_almost_eq(bumped.mood, 74.0, 0.0001, "a bump at 4.0 m/s while talking normally adds 24")
	bumped.step(1.0, _no_voices(), _events_one(CloudModel.Event.bump(4.0)))
	assert_almost_eq(bumped.mood, 96.5, 0.0001, "a bump while quiet adds 24 and quiet takes 1.5")


func test_voices_and_soothing_hands_stack() -> void:
	var two_shouts: CloudModel = _cloud()
	two_shouts.step(1.0, _two_voices(19.0, 19.0), _no_events())
	assert_almost_eq(two_shouts.mood, 60.0, 0.0001, "two identical shouters add up")
	var mixed: CloudModel = _cloud()
	mixed.step(1.0, _two_voices(19.0, -8.0), _no_events())
	assert_almost_eq(mixed.mood, 26.0, 0.0001, "one shouts 30 and one talks softly -4")
	var two_soft: CloudModel = _cloud()
	_raise(two_soft, 2)
	two_soft.step(1.0, _two_voices(-8.0, -8.0), _no_events())
	assert_almost_eq(two_soft.mood, 42.0, 0.0001, "two soft talkers lose 8")
	var two_pats: CloudModel = _cloud()
	_raise(two_pats, 2)
	two_pats.step(1.0, _no_voices(), _events_two(CloudModel.Event.pat(), CloudModel.Event.pat()))
	assert_almost_eq(two_pats.mood, 30.0, 0.0001, "two patting hands lose 20")
	var two_hums: CloudModel = _cloud()
	_raise(two_hums, 2)
	two_hums.step(1.0, _no_voices(), _events_two(CloudModel.Event.hum(), CloudModel.Event.hum()))
	assert_almost_eq(two_hums.mood, 40.0, 0.0001, "two hummers lose 10")
	var pat_and_hum: CloudModel = _cloud()
	_raise(pat_and_hum, 2)
	pat_and_hum.step(1.0, _no_voices(), _events_two(CloudModel.Event.pat(), CloudModel.Event.hum()))
	assert_almost_eq(pat_and_hum.mood, 35.0, 0.0001, "one pat and one hum lose 15")
	var soft_and_pat: CloudModel = _cloud()
	_raise(soft_and_pat, 2)
	soft_and_pat.step(1.0, _voices(-8.0), _events_one(CloudModel.Event.pat()))
	assert_almost_eq(soft_and_pat.mood, 36.0, 0.0001, "soft talk -4 and pat -10 add up")


## The mood a Drizzle cloud (temper 1.0) loses in one second of soft talk at
## distance_m. Losses are not scaled by temper (row 31); Drizzle's temper is 1.
func _soft_loss_at(distance_m: float, seconds: float) -> float:
	var cloud: CloudModel = _cloud()
	_raise(cloud, 2)
	var before: float = cloud.mood
	_hear(cloud, -8.0, distance_m, seconds)
	return before - cloud.mood


func _two_soft_loss_at(distance_m: float, seconds: float) -> float:
	var cloud: CloudModel = _cloud()
	_raise(cloud, 2)
	var before: float = cloud.mood
	cloud.step(seconds, _two_voices(-8.0, -8.0, distance_m), _no_events())
	return before - cloud.mood


# Ruling (P2.7a): soft talk carries no further than a shout. Its loss is full at
# or inside mood.shout_in_m, falls in a straight line to nothing at
# mood.shout_fade_m, and beyond that a soft voice is merely sound: no loss and
# no quiet loss either.
func test_mood_soft_talk_fades_from_shout_in_m_to_nothing_at_shout_fade_m() -> void:
	var mood_tuning: TuningDef.Mood = _content.tuning.mood
	var full_loss: float = mood_tuning.soft_loss_s * _cloud().temper
	var halfway_m: float = (mood_tuning.shout_in_m + mood_tuning.shout_fade_m) * 0.5
	var loss_0: float = _soft_loss_at(0.0, 1.0)
	var loss_in: float = _soft_loss_at(mood_tuning.shout_in_m, 1.0)
	var loss_halfway: float = _soft_loss_at(halfway_m, 1.0)
	var loss_fade: float = _soft_loss_at(mood_tuning.shout_fade_m, 1.0)
	var loss_far: float = _soft_loss_at(30.0, 1.0)
	var loss_two: float = _two_soft_loss_at(mood_tuning.shout_in_m, 1.0)
	print("cloud: soft talk 1 s: 0 m loses %.2f, at shout_in_m %.1f m loses %.2f, halfway %.1f m loses %.2f, at shout_fade_m %.1f m loses %.2f, at 30 m loses %.2f; two talkers at %.1f m lose %.2f (soft_loss_s %.2f, temper %.2f)" % [loss_0, mood_tuning.shout_in_m, loss_in, halfway_m, loss_halfway, mood_tuning.shout_fade_m, loss_fade, loss_far, mood_tuning.shout_in_m, loss_two, mood_tuning.soft_loss_s, _cloud().temper])
	assert_almost_eq(loss_0, full_loss, 0.0001, "at 0 m soft talk loses the full soft_loss_s per second")
	assert_almost_eq(loss_in, full_loss, 0.0001, "at shout_in_m soft talk still loses the full amount")
	assert_almost_eq(loss_halfway, full_loss * 0.5, 0.0001, "halfway between shout_in_m and shout_fade_m it loses half")
	assert_almost_eq(loss_fade, 0.0, 0.0001, "at shout_fade_m soft talk changes nothing and does not add the quiet loss")
	assert_almost_eq(loss_far, 0.0, 0.0001, "one soft talker at 30 m leaves the mood where it was, with no quiet loss")
	assert_almost_eq(loss_two, full_loss * 2.0, 0.0001, "two soft talkers in range lose twice as much")
