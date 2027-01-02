class_name Microphone
extends Node
## P2.7a: the microphone, read the Godot 4.8 way (ARCHITECTURE 6): activate the
## input device, then poll AudioServer.get_input_frames() each physics tick.
## No audio bus, no capture effect, no AudioStreamMicrophone.
##
## Only a level leaves this class: signal level(db) carries one float, and
## level_of() turns frames into that float. Frames stay private, and no device
## name or device list is exposed.
##
## The input device is "open" once a frame has arrived. When the engine returns
## an error, the device list is empty, or no frame arrives within
## hearing.input_start_timeout_s (counted in whole physics ticks), is_open stays
## false and unavailable() is emitted once.

## One level in dBFS, every hearing.interval_s.
signal level(db: float)
## There is no microphone: the engine refused, listed none, or sent no frame.
signal unavailable()

## True from the first frame until close(), or a failed open/timeout.
var is_open: bool = false
## The last level emitted, in dBFS.
var level_db: float = 0.0

var _hearing: TuningDef.HearingTuning = null
var _active: bool = false
var _interval_ticks: int = 1
var _timeout_ticks: int = 1
var _ticks_since_level: int = 0
var _wait_ticks: int = 0
var _got_frame: bool = false
var _unavailable_emitted: bool = false
var _frames: PackedVector2Array = PackedVector2Array()


## The hearing numbers that set the interval and the first-frame timeout.
func configure(hearing: TuningDef.HearingTuning) -> void:
	assert(hearing != null, "Microphone needs TuningDef.HearingTuning")
	if hearing == null:
		return
	_hearing = hearing
	var tick_hz: int = Engine.physics_ticks_per_second
	_interval_ticks = maxi(1, int(round(hearing.interval_s * float(tick_hz))))
	_timeout_ticks = maxi(1, int(round(hearing.input_start_timeout_s * float(tick_hz))))


## Activates the input device. Fails at once on an engine error or an empty
## device list; otherwise waits input_start_timeout_s ticks for a first frame.
func open() -> void:
	if _active:
		return
	_ticks_since_level = 0
	_wait_ticks = 0
	_got_frame = false
	_unavailable_emitted = false
	_frames = PackedVector2Array()
	is_open = false
	level_db = 0.0
	if _hearing == null:
		_fail()
		return
	if AudioServer.get_input_device_list().is_empty():
		_fail()
		return
	var err: int = AudioServer.set_input_device_active(true)
	if err != OK:
		_fail()
		return
	_active = true


## Releases the input device and stops emitting levels.
func close() -> void:
	if _active:
		AudioServer.set_input_device_active(false)
	_active = false
	is_open = false
	_frames = PackedVector2Array()


func _exit_tree() -> void:
	close()


func _physics_process(_delta: float) -> void:
	if not _active:
		return
	_ticks_since_level += 1
	var available: int = AudioServer.get_input_frames_available()
	if available > 0:
		var frames: PackedVector2Array = AudioServer.get_input_frames(available)
		if frames.size() > 0:
			_got_frame = true
			is_open = true
			_frames.append_array(frames)
	if not _got_frame:
		_wait_ticks += 1
		if _wait_ticks >= _timeout_ticks:
			_fail()
			return
	if _ticks_since_level >= _interval_ticks:
		_ticks_since_level = 0
		if _frames.size() > 0:
			var db: float = level_of(_frames)
			_frames = PackedVector2Array()
			level_db = db
			level.emit(db)
		else:
			_frames = PackedVector2Array()


func _fail() -> void:
	if _active:
		AudioServer.set_input_device_active(false)
	_active = false
	is_open = false
	if _unavailable_emitted:
		return
	_unavailable_emitted = true
	unavailable.emit()


## The RMS over both channels of the frames, in dBFS. An empty buffer and
## digital silence are -INF; full scale is 0 dBFS.
static func level_of(frames: PackedVector2Array) -> float:
	if frames.is_empty():
		return -INF
	var sum: float = 0.0
	for frame: Vector2 in frames:
		sum += frame.x * frame.x + frame.y * frame.y
	var rms: float = sqrt(sum / float(frames.size() * 2))
	if rms <= 0.0:
		return -INF
	return linear_to_db(rms)
