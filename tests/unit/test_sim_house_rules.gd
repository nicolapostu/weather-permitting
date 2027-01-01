extends GutTest
## The house rules for the pure simulation (.claude/rules/sim.md), checked over
## every script under src/sim and tests/unit. Nothing there names Node,
## SceneTree, Time, OS or Input, and nothing there calls the global randf() or
## randi(). A test may read Time.get_ticks_usec() to print how long something
## took; nothing else under these paths may name Time. Comments and string
## literals are blanked first, so a rule quoted in a comment is not a breach. A
## seeded generator's own randf() and randi() (rng.randf()) is the allowed
## randomness and is not flagged. P1.7's assert probe lives under tests/fixtures
## for this reason.

const SIM_ROOT: String = 'res://src/sim'
const UNIT_ROOT: String = 'res://tests/unit'
## Engine classes and singletons the simulation must not depend on.
const FORBIDDEN_NAMES: String = '\\b(Node|SceneTree|Time|OS|Input)\\b'
## The global random functions: randf( and randi( with no receiver in front.
const GLOBAL_RANDOM: String = '(?<![.\\w])rand[fi]\\s*\\('
## The one clock a test may read.
const TEST_CLOCK: String = 'Time.get_ticks_usec()'


func test_the_governed_scripts_are_found() -> void:
	var files: Array[String] = _governed_files()
	for wanted: String in ['res://src/sim/ground_grid.gd', 'res://src/sim/shift_model.gd', 'res://src/sim/ticket_book.gd', 'res://tests/unit/test_ground_grid.gd', 'res://tests/unit/test_shift_model.gd', 'res://tests/unit/test_sim_house_rules.gd']:
		assert_true(files.has(wanted), '%s is under a governed path' % wanted)
	for file: String in files:
		assert_ne(FileAccess.get_file_as_string(file), '', 'could read %s' % file)


func test_no_governed_script_names_the_engine_or_global_randomness() -> void:
	var files: Array[String] = _governed_files()
	var breaches: Array[String] = []
	for file: String in files:
		var is_test: bool = file.begins_with(UNIT_ROOT)
		for token: String in _breaches_in(FileAccess.get_file_as_string(file), is_test):
			breaches.append('%s: %s' % [file, token])
	assert_true(files.size() >= 20, 'expected the simulation and its tests, found %d files' % files.size())
	assert_eq(breaches.size(), 0, 'engine names or global randomness under src/sim or tests/unit: %s' % [breaches])
	print('house rules: %d scripts under src/sim and tests/unit, none names Node, SceneTree, Time, OS, Input, randf() or randi()' % files.size())


func test_every_governed_script_has_a_uid_file() -> void:
	var missing: Array[String] = []
	for file: String in _governed_files():
		if not FileAccess.file_exists(file + '.uid'):
			missing.append(file)
	assert_eq(missing.size(), 0, 'scripts without a .uid file: %s' % [missing])


func test_scanner_catches_each_forbidden_name_in_a_sim_script() -> void:
	var cases: Dictionary[String, String] = {
		'Node': 'var body: Node = null\n',
		'SceneTree': 'extends SceneTree\n',
		'Time': 'var now: int = Time.get_ticks_msec()\n',
		'OS': 'var code: int = OS.execute("x", PackedStringArray())\n',
		'Input': 'var down: bool = Input.is_action_pressed("go")\n',
	}
	for name: String in cases:
		var found: Array[String] = _breaches_in(cases[name], false)
		assert_eq(found.size(), 1, '%s is found once in a sim script' % name)
		assert_eq(found[0], name, '%s is the breach' % name)


func test_scanner_catches_the_global_random_functions() -> void:
	var roll: Array[String] = _breaches_in('var roll: float = randf()\n', false)
	assert_eq(roll.size(), 1, 'the global randf() is found once')
	assert_eq(roll[0], 'randf(', 'randf( is the breach')
	var pick: Array[String] = _breaches_in('var pick: int = randi() % 16\n', false)
	assert_eq(pick.size(), 1, 'the global randi() is found once')
	assert_eq(pick[0], 'randi(', 'randi( is the breach')


func test_scanner_allows_the_test_clock_only_in_a_test() -> void:
	assert_eq(_breaches_in('var before: int = Time.get_ticks_usec()\n', true).size(), 0, 'a test may read the clock to time something')
	assert_eq(_breaches_in('var before: int = Time.get_ticks_usec()\n', false).size(), 1, 'src/sim may not name Time at all')
	assert_eq(_breaches_in('var now: int = Time.get_ticks_msec()\n', true).size(), 1, 'a test may not read any other clock')


func test_scanner_allows_a_seeded_generator_and_ignores_comments_and_strings() -> void:
	var source: String = '# OS.execute, Time.get_ticks_msec(), randf() in a comment\nvar note: String = "OS SceneTree Input Node randf()"\nvar rng: RandomNumberGenerator = RandomNumberGenerator.new()\nvar roll: float = rng.randf()\nvar pick: int = rng.randi() % 16\nvar node3d: Node3D = null\nvar event: InputEvent = null\nvar time_s: float = 0.0\n'
	assert_eq(_breaches_in(source, false).size(), 0, 'seeded randomness, comments, strings and longer names are not breaches')


func _breaches_in(source: String, is_test: bool) -> Array[String]:
	var code: String = _code_only(source)
	if is_test:
		code = code.replace(TEST_CLOCK, ' '.repeat(TEST_CLOCK.length()))
	var found: Array[String] = []
	var names: RegEx = RegEx.create_from_string(FORBIDDEN_NAMES)
	for hit: RegExMatch in names.search_all(code):
		found.append(hit.get_string())
	var global_random: RegEx = RegEx.create_from_string(GLOBAL_RANDOM)
	for hit: RegExMatch in global_random.search_all(code):
		found.append(hit.get_string())
	return found


## The source with comments and string literals blanked out.
func _code_only(source: String) -> String:
	var out: String = ''
	var index: int = 0
	var total: int = source.length()
	while index < total:
		var ch: String = source[index]
		if ch == '#':
			while index < total and source[index] != '\n':
				index += 1
		elif ch == '"' or ch == "'":
			var quote_char: String = ch
			index += 1
			while index < total and source[index] != quote_char:
				if source[index] == '\\':
					index += 1
				index += 1
			index += 1
			out += ' '
		else:
			out += ch
			index += 1
	return out


func _governed_files() -> Array[String]:
	var out: Array[String] = []
	out.append_array(_gd_files(SIM_ROOT))
	out.append_array(_gd_files(UNIT_ROOT))
	return out


func _gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for sub: String in dir.get_directories():
		out.append_array(_gd_files(dir_path.path_join(sub)))
	for file: String in dir.get_files():
		if file.get_extension() == 'gd':
			out.append(dir_path.path_join(file))
	return out