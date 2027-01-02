class_name CloudModel
extends RefCounted
## One cloud's rain and mood (DESIGN 4, ARCHITECTURE 3). Pure sim: the host
## feeds it each step's voices, at their distance, and the events the cloud can
## feel. It owns no clock and no randomness.

## A step shorter than this finishes whatever is left of a release, so float
## drift over many small steps never leaves a going-off unfinished.
const TIME_EPSILON: float = 0.000001


## One player's voice as the host measured it: the relative level in dB
## against that player's own baseline, and how far the player is from the
## cloud in metres. A player who is not voiced is left out of the list.
class Voice:
	extends RefCounted
	var relative_db: float = 0.0
	var distance_m: float = 0.0

	func _init(p_relative_db: float = 0.0, p_distance_m: float = 0.0) -> void:
		relative_db = p_relative_db
		distance_m = p_distance_m


## Something that changes mood (the mood table in DESIGN 4). A bump and a
## lightning strike are moments; a pat and a hum are held, so one event means
## one patting hand or one hummer during the step; a town noise sounds like a
## shout for the step.
class Event:
	extends RefCounted
	enum Kind { BUMP, LIGHTNING, TOWN_NOISE, PAT, HUM }

	var kind: Kind = Kind.PAT
	## Impact speed for a bump, in m/s.
	var speed_mps: float = 0.0
	## Level in dB relative to the speaker's own baseline, as for a voice: a
	## town noise is treated as a shout at that level.
	var level_db: float = 0.0
	## Distance from the cloud in m, for lightning and a town noise.
	var distance_m: float = 0.0

	static func bump(p_speed_mps: float) -> Event:
		var event: Event = Event.new()
		event.kind = Kind.BUMP
		event.speed_mps = p_speed_mps
		return event

	static func lightning(p_distance_m: float) -> Event:
		var event: Event = Event.new()
		event.kind = Kind.LIGHTNING
		event.distance_m = p_distance_m
		return event

	static func town_noise(p_level_db: float, p_distance_m: float) -> Event:
		var event: Event = Event.new()
		event.kind = Kind.TOWN_NOISE
		event.level_db = p_level_db
		event.distance_m = p_distance_m
		return event

	static func pat() -> Event:
		var event: Event = Event.new()
		event.kind = Kind.PAT
		return event

	static func hum() -> Event:
		var event: Event = Event.new()
		event.kind = Kind.HUM
		return event


## What one step gave back to the host. The model reuses one instance, so read
## it before the next step.
class StepResult:
	extends RefCounted
	## Rain emptied this step, in seconds of steady rain.
	var rain_released: float = 0.0
	## Thunder strikes this step.
	var thunder_strikes: int = 0
	## True on the step the cloud reached goes_off_at and started going off.
	var went_off: bool = false


var size_id: String = ""
var element_id: String = ""
## The element's temper: every gain from the mood table is multiplied by it.
var temper: float = 0.0
## Rain it holds, in seconds of steady rain. Starts at cloud_sizes[].rain_s.
var volume: float = 0.0
## Mood on the scale in weather.json, from min up to goes_off_at.
var mood: float = 0.0

var _mood_def: MoodDef = null
var _mood_tuning: TuningDef.Mood = null
var _hearing: TuningDef.HearingTuning = null
var _going_off: bool = false
var _going_off_left: float = 0.0
var _going_off_elapsed: float = 0.0
var _going_off_s: float = 0.0
var _trigger_volume: float = 0.0
var _release_total: float = 0.0
var _release_left: float = 0.0
var _release_rate: float = 0.0
var _strikes_total: int = 0
var _strikes_done: int = 0
var _result: StepResult = StepResult.new()


func _init(content: Content, p_size_id: String, p_element_id: String) -> void:
	var size: TuningDef.CloudSize = content.tuning.cloud_size(p_size_id)
	var element: ElementDef = content.weather.element(p_element_id)
	assert(size != null, "unknown cloud size '%s'" % p_size_id)
	assert(element != null, "unknown element '%s'" % p_element_id)
	assert(content.weather.mood != null, "weather.json has no mood scale")
	_mood_def = content.weather.mood
	_mood_tuning = content.tuning.mood
	_hearing = content.tuning.hearing
	size_id = p_size_id
	element_id = p_element_id
	temper = element.temper
	volume = size.rain_s
	mood = float(_mood_def.min_value)


## The mood band the cloud is in, or null while it is going off.
func band() -> MoodBandDef:
	if _going_off:
		return null
	return _mood_def.band_for(int(floor(mood)))


## Whether the cloud is emptying its share right now.
func is_going_off() -> bool:
	return _going_off


## Advances the cloud by delta_s seconds. voices holds the players who are
## voiced this step; events holds what touched the cloud this step. Returns
## the model's one StepResult, reused on the next call.
func step(delta_s: float, voices: Array[Voice], events: Array[Event]) -> StepResult:
	_result.rain_released = 0.0
	_result.thunder_strikes = 0
	_result.went_off = false
	if delta_s <= 0.0:
		return _result
	if _going_off:
		_advance_going_off(delta_s)
		return _result
	var rate: float = 0.0
	var one_off: float = 0.0
	var sound: bool = false
	var soothing: bool = false
	for voice: Voice in voices:
		sound = true
		if voice.relative_db > _hearing.shout_db:
			rate += _shout_rate(voice.relative_db, voice.distance_m)
		elif voice.relative_db >= _hearing.soft_min_db and voice.relative_db <= _hearing.soft_max_db:
			# Soft talk carries as far as a shout: full at shout_in_m, nothing at
			# shout_fade_m. The voice is still sound, so quiet never stacks on it.
			rate -= _mood_tuning.soft_loss_s * _distance_fade(voice.distance_m)
	for event: Event in events:
		match event.kind:
			Event.Kind.BUMP:
				# Bumps at or below bump_free_mps are free; above it every m/s of
				# the impact counts, as in spikes/balance/mood.py.
				if event.speed_mps > _mood_tuning.bump_free_mps:
					one_off += _mood_tuning.bump_gain_per_mps * event.speed_mps * temper
			Event.Kind.LIGHTNING:
				if event.distance_m <= _mood_tuning.lightning_in_m:
					one_off += _mood_tuning.lightning_gain * temper
			Event.Kind.TOWN_NOISE:
				sound = true
				if event.level_db > _hearing.shout_db:
					rate += _shout_rate(event.level_db, event.distance_m)
			Event.Kind.PAT:
				soothing = true
				rate -= _mood_tuning.pat_loss_s
			Event.Kind.HUM:
				soothing = true
				rate -= _mood_tuning.hum_loss_s
	if not sound and not soothing:
		rate -= _mood_tuning.quiet_loss_s
	var next_mood: float = mood + rate * delta_s + one_off
	if next_mood < float(_mood_def.min_value):
		next_mood = float(_mood_def.min_value)
	mood = next_mood
	if mood >= float(_mood_def.goes_off_at):
		_start_going_off()
	return _result


## The straight-line distance fade a shout and soft talk share: 1 at or inside
## shout_in_m, 0 at or beyond shout_fade_m, and linear between.
func _distance_fade(distance_m: float) -> float:
	if distance_m >= _mood_tuning.shout_fade_m:
		return 0.0
	if distance_m <= _mood_tuning.shout_in_m:
		return 1.0
	return (_mood_tuning.shout_fade_m - distance_m) / (_mood_tuning.shout_fade_m - _mood_tuning.shout_in_m)


## A shout's gain per second, already faded by distance and scaled by temper.
## The cap applies before temper, so a hot element can gain more than the cap.
func _shout_rate(relative_db: float, distance_m: float) -> float:
	var fade: float = _distance_fade(distance_m)
	if fade <= 0.0:
		return 0.0
	var gain: float = _mood_tuning.shout_gain_per_db_s * (relative_db - _hearing.shout_db)
	if gain > _mood_tuning.shout_gain_max_s:
		gain = _mood_tuning.shout_gain_max_s
	return gain * fade * temper


func _start_going_off() -> void:
	mood = float(_mood_def.goes_off_at)
	_going_off = true
	_going_off_s = _mood_def.release_s
	_going_off_left = _mood_def.release_s
	_going_off_elapsed = 0.0
	_trigger_volume = volume
	_release_total = volume * _mood_def.release_share
	_release_left = _release_total
	_release_rate = _release_total / _mood_def.release_s
	_strikes_total = _mood_def.thunder_strikes
	_strikes_done = 0
	_result.went_off = true


func _advance_going_off(delta_s: float) -> void:
	var finishing: bool = delta_s >= _going_off_left - TIME_EPSILON
	var used: float = _going_off_left if finishing else delta_s
	var released: float = _release_left if finishing else minf(_release_rate * used, _release_left)
	_release_left -= released
	volume -= released
	_result.rain_released = released
	_going_off_elapsed += used
	_going_off_left = 0.0 if finishing else _going_off_left - used
	while _strikes_done < _strikes_total:
		var strike_at: float = _going_off_s * float(_strikes_done + 1) / float(_strikes_total)
		if not finishing and _going_off_elapsed + TIME_EPSILON < strike_at:
			break
		_strikes_done += 1
		_result.thunder_strikes += 1
	if finishing:
		volume = maxf(0.0, _trigger_volume - _release_total)
		_going_off = false
		mood = float(_mood_def.after_goes_off)
