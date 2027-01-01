extends SceneTree
## Child-process probe for P1.7: begin_step() with an earlier time is refused by
## an assert and leaves the clock and the phase as they were. The assert logs
## a script error on purpose in this child process only; the unit test reads
## the child's captured output and asserts on it without printing it.


## Starts this probe in a child engine process and returns its exit code. This
## is the one place a test of the simulation touches the engine's process API,
## which is why the probe lives under tests/fixtures and not under tests/unit.
## The child's standard error is read with its standard output, so the script
## error its assert logs on purpose never reaches the test log.
static func run(output: Array) -> int:
	return OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless",
		"--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tests/fixtures/shift_time_probe.gd",
	]), output, true)


func _initialize() -> void:
	var result: ContentLoadResult = ContentLoader.load_all()
	if result.errors.size() != 0:
		print("shift-time-probe: content errors %s" % [result.messages()])
		quit(1)
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var permits: Array[String] = []
	for permit: PermitDef in result.content.permits:
		if permit.starts_owned:
			permits.append(permit.id)
	var shift: ShiftModel = ShiftModel.new(result.content, rng, 1, permits)
	shift.start()
	shift.begin_step(100.0)
	_go_back(shift)
	print("shift-time-probe: time_s=%.1f phase=%d tickets=%d" % [shift.time_s, shift.phase, shift.tickets.size()])
	quit(0)


func _go_back(shift: ShiftModel) -> void:
	shift.begin_step(50.0)
