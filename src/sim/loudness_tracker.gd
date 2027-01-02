class_name LoudnessTracker
extends RefCounted
## Turns 50 ms microphone levels into a personal relative level (ARCHITECTURE 6).
## Pure sim: feed dBFS numbers; no audio frames, nodes, clocks or global randomness.
##
## The noise floor follows a quieter room down, but not a lone frame far below
## it (a dropout), and never follows a voice up. It rises only onto a steady
## background: a sound that has stayed within noise_floor_steady_range_db for
## noise_floor_steady_s, lies below the soft-talk band against the speaker's
## baseline, and lies at least half the voiced margin below both the other
## voiced samples of the window and every baseline of the last
## noise_floor_memory_s of voiced samples. That memory is what keeps a player's
## own voice, returning after a long shout, from being taken for background.

enum Loudness { UNVOICED, NORMAL, SOFT, SHOUTING }

## One byte carries relative level in 0.25 dB steps from -31.75 to +31.75 dB.
## Byte 0 is kept for "no voice at all", so the host can tell it from a voice.
const BYTE_STEP_DB: float = 0.25
const BYTE_ZERO: int = 128
const BYTE_MAX_VALUE: int = 255
const BYTE_UNVOICED: int = 0

var level_db: float = 0.0
var relative_db: float = 0.0
var baseline_db: float = 0.0
var floor_db: float = 0.0
var voiced: bool = false
var loudness: Loudness = Loudness.UNVOICED
var encoded_byte: int = BYTE_UNVOICED

var _hearing: TuningDef.HearingTuning = null
var _window_samples: int = 1
var _steady_samples: int = 2
var _memory_samples: int = 1
var _dropout_samples: int = 2
var _below_floor_samples: int = 0
var _voiced_levels: Array[float] = []
var _baseline_history: Array[float] = []


## p_floor_db is the room level measured when the microphone opens (P2.7).
## Without it the floor starts at the content value.
func _init(hearing: TuningDef.HearingTuning, p_floor_db: float = NAN) -> void:
	assert(hearing != null, "LoudnessTracker needs TuningDef.HearingTuning")
	_hearing = hearing
	_window_samples = maxi(1, int(round(hearing.baseline_window_s / hearing.interval_s)))
	_steady_samples = maxi(2, int(round(hearing.noise_floor_steady_s / hearing.interval_s)))
	_memory_samples = maxi(1, int(round(hearing.noise_floor_memory_s / hearing.interval_s)))
	_dropout_samples = maxi(2, int(round(hearing.noise_floor_dropout_s / hearing.interval_s)))
	baseline_db = hearing.baseline_start_db
	floor_db = hearing.noise_floor_start_db
	if is_finite(p_floor_db):
		floor_db = p_floor_db


## Feeds one 50 ms level in dBFS and updates the fields above.
func update(level: float) -> void:
	var current: float = level
	if not is_finite(current):
		# Digital silence from an all-zero RMS buffer arrives as -infinity.
		current = floor_db
	var is_voiced: bool = false
	if current < floor_db:
		# A level within the voiced margin below the floor is a quieter room at
		# once; one further below is a dropout until it has lasted
		# noise_floor_dropout_s.
		_below_floor_samples += 1
		if current >= floor_db - _hearing.voiced_above_floor_db or _below_floor_samples >= _dropout_samples:
			floor_db = current
			_below_floor_samples = 0
	else:
		_below_floor_samples = 0
		if current > floor_db + _hearing.voiced_above_floor_db:
			is_voiced = true
			if _is_steady(current) and _try_absorb_background(current):
				is_voiced = false
			else:
				_remember_voiced(current)
	level_db = current
	voiced = is_voiced
	relative_db = level_db - baseline_db
	if voiced:
		encoded_byte = maxi(BYTE_UNVOICED + 1, encode_db(relative_db))
		loudness = _classify(decode_db(encoded_byte))
	else:
		encoded_byte = BYTE_UNVOICED
		loudness = Loudness.UNVOICED


func _remember_voiced(current: float) -> void:
	_voiced_levels.append(current)
	while _voiced_levels.size() > _window_samples:
		_voiced_levels.pop_front()
	baseline_db = _median_of(_sorted(_voiced_levels))
	_baseline_history.append(baseline_db)
	while _baseline_history.size() > _memory_samples:
		_baseline_history.pop_front()


## True when the last noise_floor_steady_s of voiced levels, this one included,
## all lie within noise_floor_steady_range_db of each other.
func _is_steady(current: float) -> bool:
	var needed: int = _steady_samples - 1
	if _voiced_levels.size() < needed:
		return false
	var lowest: float = current
	var highest: float = current
	for index: int in range(_voiced_levels.size() - needed, _voiced_levels.size()):
		var value: float = _voiced_levels[index]
		lowest = minf(lowest, value)
		highest = maxf(highest, value)
	return highest - lowest <= _hearing.noise_floor_steady_range_db


## Takes a steady sound for background: the floor jumps to it and it leaves the
## window. Returns false, with the window as it was, when it could be the speaker.
func _try_absorb_background(current: float) -> bool:
	var run: int = _steady_samples - 1
	var popped: Array[float] = []
	for _index: int in run:
		popped.append(_voiced_levels.pop_back())
	var rest: Array[float] = _sorted(_voiced_levels)
	var rest_median: float = baseline_db
	var absorb: bool = false
	if not rest.is_empty():
		rest_median = _median_of(rest)
		var margin: float = _hearing.voiced_above_floor_db * 0.5
		# One steady period's worth of low samples is ignored, so that a breath
		# or a click does not stop a fan from being recognised.
		var rest_low: float = rest[mini(_steady_samples, rest.size() - 1)]
		absorb = (
			current - rest_median < _hearing.soft_min_db
			and current <= rest_low - margin
			and current <= _lowest_recent_baseline() - margin
		)
	if not absorb:
		for index: int in range(popped.size() - 1, -1, -1):
			_voiced_levels.append(popped[index])
		return false
	floor_db = current
	baseline_db = rest_median
	return true


func _lowest_recent_baseline() -> float:
	var lowest: float = baseline_db
	for value: float in _baseline_history:
		lowest = minf(lowest, value)
	return lowest


func _sorted(levels: Array[float]) -> Array[float]:
	var sorted: Array[float] = []
	for value: float in levels:
		sorted.append(value)
	sorted.sort()
	return sorted


func _median_of(sorted: Array[float]) -> float:
	var count: int = sorted.size()
	if count == 0:
		return baseline_db
	var middle: int = count >> 1
	if count % 2 == 1:
		return sorted[middle]
	return (sorted[middle - 1] + sorted[middle]) * 0.5


func _classify(relative: float) -> Loudness:
	if relative >= _hearing.shout_db:
		return Loudness.SHOUTING
	if relative >= _hearing.soft_min_db and relative <= _hearing.soft_max_db:
		return Loudness.SOFT
	return Loudness.NORMAL


## Encodes relative level as the one byte carried in the player packet. It rounds
## down, so the byte never claims more level than was measured. Anything below
## -31.75 dB comes out as 0, the unvoiced byte: ask is_voiced_byte(), or use the
## tracker's encoded_byte, which never returns 0 for a voiced sample.
static func encode_db(relative: float) -> int:
	var lowest: float = -float(BYTE_ZERO) * BYTE_STEP_DB
	var highest: float = float(BYTE_MAX_VALUE - BYTE_ZERO) * BYTE_STEP_DB
	var clamped: float = clampf(relative, lowest, highest)
	return clampi(int(floor(clamped / BYTE_STEP_DB)) + BYTE_ZERO, 0, BYTE_MAX_VALUE)


## Rebuilds the relative level in dB from the packet's one byte.
static func decode_db(encoded: int) -> float:
	return float(clampi(encoded, 0, BYTE_MAX_VALUE) - BYTE_ZERO) * BYTE_STEP_DB


## Byte 0 means the player was not heard; any other byte is a voiced level.
static func is_voiced_byte(encoded: int) -> bool:
	return encoded > BYTE_UNVOICED
