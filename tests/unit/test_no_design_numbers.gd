extends GutTest
## P1.1: no gameplay number from docs/DESIGN.md is hard-coded in src/. Every
## value in FORBIDDEN lives in content/ and is read through Content.

const SRC_ROOT: String = "res://src"

# Gameplay numbers from docs/DESIGN.md: pay, cloud lifts and rain capacities,
# mood thresholds and band edges, pay multipliers, the shift length, the main
# ticket share thresholds and every price in the shops. A literal equal to one
# of these in src/ is a leak: it belongs in content/.
# Ordinary code numbers are left out on purpose: 0, 1, 2, 3, 4, 5, 6, 7, 8, 12,
# 16, 20, 60 (tick rate and closing bell), 75, 180, 360 (angles), 255, and
# fractions that are ordinary arithmetic or layout constants: 0.5, 0.6, 1.0,
# 1.1, 1.5, 1.6, 2.5 (elements' temper, cloud radii, rope rest and speeds).
# DESIGN uses some of those small numbers too (a 4 m/s walk, a shout heard at
# 8 m). A scanner that matched them would fail ordinary code, so the tests of
# each rule prove they came from Content instead.
const FORBIDDEN: Array[float] = [
	55.0,    # pay base, bob (DESIGN 7)
	22.0,    # pay per permit beyond the first two, bob (DESIGN 7)
	15.0,    # broken keep condition fine, bob (DESIGN 7); also S rain hold, s
	0.3,     # most tips, share (DESIGN 7)
	120.0,   # S cloud lift, N (DESIGN 4)
	320.0,   # M cloud lift, N (DESIGN 4)
	820.0,   # L cloud lift, N (DESIGN 4)
	25.0,    # M cloud rain hold, s (DESIGN 4)
	40.0,    # uneasy mood from; L rain hold, s (DESIGN 4)
	70.0,    # upset mood from (DESIGN 4)
	100.0,   # goes off at (DESIGN 4)
	30.0,    # mood after going off (DESIGN 4)
	0.4,     # share emptied when a cloud goes off (DESIGN 4)
	0.8,     # 3 player pay multiplier (DESIGN 3)
	0.75,    # 4 player pay multiplier (DESIGN 3)
	720.0,   # shift length, s (DESIGN 3)
	0.7,     # soak, freeze, snow and fog plot share (DESIGN 7)
	0.9,     # dry plot share (DESIGN 7)
	39.0,    # calm mood up to (DESIGN 4)
	69.0,    # uneasy mood up to (DESIGN 4)
	99.0,    # upset mood up to (DESIGN 4)
	26.0,    # hearing baseline starts at -26 dBFS (ARCHITECTURE 6)
	# Shop prices (DESIGN 9: six upgrades at three levels, four permits)
	100.0, 150.0, 200.0, 250.0, 300.0, 500.0, 700.0, 800.0, 900.0, 1000.0,
	1100.0, 1300.0, 1800.0, 2000.0, 2200.0, 2400.0, 2600.0, 3000.0, 3200.0,
]


func test_src_scripts_are_found() -> void:
	var files: Array[String] = _gd_files(SRC_ROOT)
	assert_true(files.has("res://src/data/content_loader.gd"), "the loader is under res://src")
	assert_true(files.has("res://src/boot/boot.gd"), "boot is under res://src")
	for file: String in files:
		assert_ne(FileAccess.get_file_as_string(file), "", "could read %s" % file)


func test_no_design_number_appears_in_src() -> void:
	var files: Array[String] = _gd_files(SRC_ROOT)
	var leaks: Array[String] = []
	for file: String in files:
		for token: String in _leaks_in(FileAccess.get_file_as_string(file)):
			leaks.append("%s: %s" % [file, token])
	assert_true(files.size() >= 19, "expected at least boot plus the data classes, found %d files" % files.size())
	assert_eq(leaks.size(), 0, "gameplay numbers from DESIGN hard-coded in src/: %s" % [leaks])


func test_scanner_catches_the_pay_base() -> void:
	var leaks: Array[String] = _leaks_in("func pay() -> int:\n\treturn 55\n")
	assert_eq(leaks.size(), 1)
	assert_eq(leaks[0], "55")


func test_scanner_catches_a_cloud_lift() -> void:
	var leaks: Array[String] = _leaks_in("func lift() -> float:\n\treturn 820.0\n")
	assert_eq(leaks.size(), 1)
	assert_eq(leaks[0], "820.0")


func test_scanner_catches_mood_thresholds() -> void:
	var leaks: Array[String] = _leaks_in("func mood_band(mood: int) -> int:\n\tif mood >= 40:\n\t\treturn 1\n\tif mood >= 70:\n\t\treturn 2\n\tif mood >= 100:\n\t\treturn 3\n\treturn 0\n")
	assert_eq(leaks.size(), 3)
	assert_eq(leaks[0], "40")
	assert_eq(leaks[1], "70")
	assert_eq(leaks[2], "100")


func test_scanner_catches_a_price() -> void:
	var leaks: Array[String] = _leaks_in("const COST: int = 3200\n")
	assert_eq(leaks.size(), 1)
	assert_eq(leaks[0], "3200")


func test_scanner_catches_band_edges_and_the_hearing_baseline() -> void:
	var leaks: Array[String] = _leaks_in("const CALM_HIGH: int = 39\nconst UNEASY_HIGH: int = 69\nconst UPSET_HIGH: int = 99\nconst BASELINE_START: float = -26.0\n")
	assert_eq(leaks.size(), 4)
	assert_eq(leaks[0], "39")
	assert_eq(leaks[1], "69")
	assert_eq(leaks[2], "99")
	assert_eq(leaks[3], "26.0")


func test_scanner_allows_ordinary_code_numbers() -> void:
	var source: String = "func f() -> int:\n\tvar total: int = 0\n\tvar limit: int = 60\n\tfor i: int in 60:\n\t\tvar half: float = 0.5\n\t\tvar turn: float = 180.0\n\t\tvar circle: int = 360\n\t\tvar full: int = 255\n\treturn 1 + 2 + 3 + 4 + 5 + 6 + 7 + 8 + 12 + 16 + 20 + 75 + 0.6 + 1.0 + 1.1 + 1.5 + 1.6 + 2.5\n"
	assert_eq(_leaks_in(source).size(), 0)


func test_scanner_ignores_comments_strings_and_identifiers() -> void:
	var source: String = "# pay base 55, lift 320, mood 40\nvar note: String = \"pay 55, lift 820, price 3200\"\nvar item55: int = 0\nvar tile320: int = 0\nvar _820: int = 0\n"
	assert_eq(_leaks_in(source).size(), 0)


func _leaks_in(source: String) -> Array[String]:
	var leaks: Array[String] = []
	for token: String in _number_tokens(source):
		var value: float = token.to_float()
		for forbidden: float in FORBIDDEN:
			if is_equal_approx(value, forbidden):
				leaks.append(token)
				break
	return leaks


func _number_tokens(source: String) -> Array[String]:
	var tokens: Array[String] = []
	var index: int = 0
	var total: int = source.length()
	while index < total:
		var ch: String = source[index]
		if ch == "#":
			while index < total and source[index] != "\n":
				index += 1
		elif ch == '"' or ch == "'":
			var quote_char: String = ch
			index += 1
			while index < total and source[index] != quote_char:
				if source[index] == "\\":
					index += 1
				index += 1
			index += 1
		elif _is_digit(ch) and (index == 0 or not _is_ident_char(source[index - 1])):
			var start: int = index
			while index < total and _is_digit(source[index]):
				index += 1
			if index + 1 < total and source[index] == "." and _is_digit(source[index + 1]):
				index += 1
				while index < total and _is_digit(source[index]):
					index += 1
			tokens.append(source.substr(start, index - start))
		else:
			index += 1
	return tokens


func _is_digit(ch: String) -> bool:
	var code: int = ch.unicode_at(0)
	return code >= 48 and code <= 57


func _is_ident_char(ch: String) -> bool:
	var code: int = ch.unicode_at(0)
	var digit: bool = code >= 48 and code <= 57
	var upper: bool = code >= 65 and code <= 90
	var lower: bool = code >= 97 and code <= 122
	return digit or upper or lower or code == 95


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
