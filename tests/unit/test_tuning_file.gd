extends GutTest
## P2.9: TuningFile reads content/tuning.json as text and replaces one number
## without re-serialising anything else. Node-free.

const TUNING_PATH: String = "res://content/tuning.json"
const EXAMPLE_PATHS: Array[String] = [
	"cloud_sizes[1].radius_m",
	"player.walk_mps",
	"ground.wet_max",
	"pay.base",
	"reactions.breeze_dry_wet",
	"scripted_teams.teams[0].talk_share",
]

var _text: String = ""
var _file: TuningFile = null
var _parsed: Variant = null


func before_all() -> void:
	_text = FileAccess.get_file_as_string(TUNING_PATH)
	assert_ne(_text, "", "could read %s" % TUNING_PATH)
	_parsed = JSON.parse_string(_text)


func before_each() -> void:
	_file = TuningFile.new(_text)
	assert_true(_file.is_valid(), "the real tuning.json scans as valid JSON")


func test_every_numeric_leaf_of_the_real_file_is_found_with_its_value() -> void:
	var expected: Dictionary[String, float] = {}
	_collect_numbers(_parsed, "", expected)
	var leaves: Array[TuningFile.Leaf] = _file.leaves()
	assert_eq(leaves.size(), expected.size(), "one leaf per numeric value in the parsed file")
	var seen: Dictionary[String, bool] = {}
	for leaf: TuningFile.Leaf in leaves:
		assert_true(expected.has(leaf.path), "unexpected path %s" % leaf.path)
		assert_false(seen.has(leaf.path), "duplicate path %s" % leaf.path)
		seen[leaf.path] = true
		if not expected.has(leaf.path):
			continue
		assert_almost_eq(leaf.value, expected[leaf.path], 0.000001, "value at %s" % leaf.path)
		assert_eq(leaf.text, _text.substr(leaf.start, leaf.end - leaf.start), "span text at %s" % leaf.path)
		assert_almost_eq(leaf.text.to_float(), expected[leaf.path], 0.000001, "text at %s parses to the value" % leaf.path)
	for wanted: String in EXAMPLE_PATHS:
		assert_true(seen.has(wanted), "finds %s" % wanted)
	print("tuning file: %d numeric leaves found in the real content/tuning.json" % leaves.size())


func test_known_leaves_keep_their_exact_text_and_integer_kind() -> void:
	var examples: Dictionary[String, String] = {
		"cloud_sizes[1].radius_m": "1.1",
		"player.walk_mps": "4",
		"ground.wet_max": "255",
		"pay.base": "55",
		"reactions.breeze_dry_wet": "1",
		"scripted_teams.teams[0].talk_share": "0.25",
		"hearing.noise_floor_start_db": "-60",
		"hearing.interval_s": "0.05",
		"scripted_teams.teams[1].yelp_share": "0.4",
	}
	for path: String in examples:
		var leaf: TuningFile.Leaf = _file.leaf(path)
		assert_not_null(leaf, "leaf %s" % path)
		if leaf == null:
			continue
		assert_eq(leaf.text, examples[path], "text at %s" % path)
		assert_eq(_text.substr(leaf.start, leaf.end - leaf.start), examples[path], "span at %s" % path)
	assert_true(_file.leaf("player.walk_mps").is_integer, "4 is an integer token")
	assert_true(_file.leaf("ground.wet_max").is_integer, "255 is an integer token")
	assert_true(_file.leaf("hearing.noise_floor_start_db").is_integer, "-60 is an integer token")
	assert_false(_file.leaf("cloud_sizes[1].radius_m").is_integer, "1.1 is a float token")
	assert_false(_file.leaf("hearing.interval_s").is_integer, "0.05 is a float token")
	print("tuning file: examples %d, player.walk_mps '%s' (integer %s), cloud_sizes[1].radius_m '%s' (integer %s)" % [
		examples.size(),
		_file.leaf("player.walk_mps").text, str(_file.leaf("player.walk_mps").is_integer),
		_file.leaf("cloud_sizes[1].radius_m").text, str(_file.leaf("cloud_sizes[1].radius_m").is_integer)])


func test_replacing_one_span_leaves_every_other_byte_identical() -> void:
	var leaf: TuningFile.Leaf = _file.leaf("cloud_sizes[1].radius_m")
	assert_not_null(leaf)
	if leaf == null:
		return
	var edit: TuningFile.Edit = _file.replace("cloud_sizes[1].radius_m", 1.2)
	assert_true(edit.ok, edit.message)
	assert_eq(edit.text, _text.substr(0, leaf.start) + "1.2" + _text.substr(leaf.end), "only the number changed")
	assert_eq(edit.text.length(), _text.length() - leaf.text.length() + 3, "the length delta is the number's only")
	assert_ne(edit.text, _text)
	var changed: Variant = JSON.parse_string(edit.text)
	var changed_root: Dictionary = changed
	var changed_sizes: Array = changed_root["cloud_sizes"]
	var changed_medium: Dictionary = changed_sizes[1]
	assert_almost_eq(float(changed_medium["radius_m"]), 1.2, 0.000001, "the parsed value changed")
	var original: Variant = JSON.parse_string(_text)
	var original_root: Dictionary = original
	var original_sizes: Array = original_root["cloud_sizes"]
	var original_medium: Dictionary = original_sizes[1]
	assert_almost_eq(float(original_medium["radius_m"]), 1.1, 0.000001, "the original text still parses as before")
	var re_edit: TuningFile.Edit = TuningFile.new(edit.text).replace("cloud_sizes[1].radius_m", 1.3)
	assert_true(re_edit.ok, re_edit.message)
	var re_leaf: TuningFile.Leaf = TuningFile.new(edit.text).leaf("cloud_sizes[1].radius_m")
	assert_not_null(re_leaf)
	assert_eq(re_edit.text, edit.text.substr(0, re_leaf.start) + "1.3" + edit.text.substr(re_leaf.end), "a second edit finds the new span")
	var by_span: TuningFile.Edit = _file.replace_span(leaf.start, leaf.end, 1.2)
	assert_true(by_span.ok, by_span.message)
	assert_eq(by_span.text, edit.text, "replace_span gives the same text as replace")
	# A replacement that changes the length: 55 grows to 100.
	var base: TuningFile.Leaf = _file.leaf("pay.base")
	assert_not_null(base)
	if base == null:
		return
	var grow: TuningFile.Edit = _file.replace("pay.base", 100.0)
	assert_true(grow.ok, grow.message)
	assert_eq(grow.text, _text.substr(0, base.start) + "100" + _text.substr(base.end), "only the grown number differs")
	assert_eq(grow.text.length(), _text.length() + 1, "one character longer")
	# A replacement that shortens the text: 0.25 becomes 0.3.
	var share: TuningFile.Leaf = _file.leaf("scripted_teams.teams[0].talk_share")
	assert_not_null(share)
	if share == null:
		return
	var shrink: TuningFile.Edit = _file.replace("scripted_teams.teams[0].talk_share", 0.3)
	assert_true(shrink.ok, shrink.message)
	assert_eq(shrink.text, _text.substr(0, share.start) + "0.3" + _text.substr(share.end), "only the shortened number differs")
	assert_eq(shrink.text.length(), _text.length() - 1, "one character shorter")
	print("tuning file: replaced cloud_sizes[1].radius_m '%s' -> '1.2', pay.base '%s' -> '100', scripted_teams.teams[0].talk_share '%s' -> '0.3', every other byte identical" % [
		leaf.text, base.text, share.text])


func test_integers_stay_integers_and_floats_stay_floats() -> void:
	var integer_edit: TuningFile.Edit = _file.replace("pay.base", 56.0)
	assert_true(integer_edit.ok, integer_edit.message)
	var integer_after: TuningFile = TuningFile.new(integer_edit.text)
	assert_eq(integer_after.leaf("pay.base").text, "56", "an integer token gains no decimal point")
	assert_true(integer_after.leaf("pay.base").is_integer, "it is still an integer")
	var rounded: TuningFile.Edit = _file.replace("pay.base", 56.4)
	assert_true(rounded.ok, rounded.message)
	assert_eq(TuningFile.new(rounded.text).leaf("pay.base").text, "56", "an integer leaf rounds to a whole number")
	var float_edit: TuningFile.Edit = _file.replace("cloud_sizes[0].radius_m", 0.8)
	assert_true(float_edit.ok, float_edit.message)
	var float_after: TuningFile = TuningFile.new(float_edit.text)
	assert_eq(float_after.leaf("cloud_sizes[0].radius_m").text, "0.8")
	assert_false(float_after.leaf("cloud_sizes[0].radius_m").is_integer, "a float stays a float")
	var whole_float: TuningFile.Edit = _file.replace("cloud_sizes[0].radius_m", 3.0)
	assert_true(whole_float.ok, whole_float.message)
	var whole_after: TuningFile = TuningFile.new(whole_float.text)
	assert_eq(whole_after.leaf("cloud_sizes[0].radius_m").text, "3.0", "a whole float keeps a decimal point")
	assert_false(whole_after.leaf("cloud_sizes[0].radius_m").is_integer)
	var long_float: TuningFile.Edit = _file.replace("cloud_sizes[0].radius_m", 12.34567)
	assert_true(long_float.ok, long_float.message)
	assert_eq(TuningFile.new(long_float.text).leaf("cloud_sizes[0].radius_m").text, "12.346", "at most three decimals")
	var noisy: TuningFile.Edit = _file.replace("pay.max_tip_share", 0.30000000000000004)
	assert_true(noisy.ok, noisy.message)
	assert_eq(TuningFile.new(noisy.text).leaf("pay.max_tip_share").text, "0.3", "float noise does not leak into the text")
	var negative: TuningFile.Edit = _file.replace("hearing.noise_floor_start_db", -59.0)
	assert_true(negative.ok, negative.message)
	assert_eq(TuningFile.new(negative.text).leaf("hearing.noise_floor_start_db").text, "-59", "a negative integer stays an integer")
	print("tuning file: 56.0 -> '56', 56.4 -> '56', 3.0 -> '3.0', 12.34567 -> '12.346', 0.30000000000000004 -> '0.3', -59.0 -> '-59'")


func test_the_same_key_in_another_array_element_is_not_touched() -> void:
	var first: TuningFile.Leaf = _file.leaf("cloud_sizes[0].radius_m")
	var second: TuningFile.Leaf = _file.leaf("cloud_sizes[1].radius_m")
	assert_not_null(first)
	assert_not_null(second)
	if first == null or second == null:
		return
	var edit: TuningFile.Edit = _file.replace("cloud_sizes[0].radius_m", 0.9)
	assert_true(edit.ok, edit.message)
	assert_eq(edit.text, _text.substr(0, first.start) + "0.9" + _text.substr(first.end), "only the first element changed")
	var after: TuningFile = TuningFile.new(edit.text)
	assert_eq(after.leaf("cloud_sizes[0].radius_m").text, "0.9")
	assert_eq(after.leaf("cloud_sizes[1].radius_m").text, "1.1", "the same key in the second cloud size is untouched")
	assert_eq(after.leaf("cloud_sizes[2].radius_m").text, "1.6", "the same key in the third cloud size is untouched")
	assert_eq(after.leaf("cloud_sizes[1].radius_m").start, second.start, "later spans keep their offsets when the length is unchanged")
	var teams: TuningFile.Edit = _file.replace("scripted_teams.teams[1].talk_share", 0.55)
	assert_true(teams.ok, teams.message)
	var teams_after: TuningFile = TuningFile.new(teams.text)
	assert_eq(teams_after.leaf("scripted_teams.teams[0].talk_share").text, "0.25")
	assert_eq(teams_after.leaf("scripted_teams.teams[1].talk_share").text, "0.55", "team 1 changed")
	assert_eq(teams_after.leaf("scripted_teams.teams[2].talk_share").text, "0.7", "team 2 is untouched")
	print("tuning file: cloud_sizes[0].radius_m '0.7' -> '0.9' left cloud_sizes[1] '1.1' and cloud_sizes[2] '1.6'; teams[1].talk_share '0.45' -> '0.55' left teams[0] '0.25' and teams[2] '0.7'")


func test_a_key_inside_a_string_is_not_a_key() -> void:
	var sample: String = "{\"a\": 1, \"note\": \"b: 2, \\\"c\\\": 3, {\\\"d\\\": 4}\", \"b\": 5}"
	var parsed_sample: TuningFile = TuningFile.new(sample)
	assert_true(parsed_sample.is_valid(), "the sample scans as valid JSON")
	var paths: Array[String] = []
	for leaf: TuningFile.Leaf in parsed_sample.leaves():
		paths.append(leaf.path)
	assert_eq(",".join(paths), "a,b", "only the two real keys hold numbers")
	assert_eq(parsed_sample.leaf("a").text, "1")
	assert_eq(parsed_sample.leaf("b").text, "5")
	assert_null(parsed_sample.leaf("c"), "a key inside a string is not a key")
	assert_null(parsed_sample.leaf("d"), "a key inside a quoted object in a string is not a key")
	var edit: TuningFile.Edit = parsed_sample.replace("b", 6.0)
	assert_true(edit.ok, edit.message)
	assert_eq(edit.text, "{\"a\": 1, \"note\": \"b: 2, \\\"c\\\": 3, {\\\"d\\\": 4}\", \"b\": 6}", "the string is untouched")
	print("tuning file: key inside a string left alone; leaves: %s" % ", ".join(paths))


func test_the_scan_handles_escapes_exponents_negative_fractions_and_literals() -> void:
	var sample: String = "{\"nested\": {\"list\": [true, false, null, -1.5e2, 3E+2, 0.25, {\"x\": \"escaped \\\" } ]\"}]}, \"tail\": -7}"
	var parsed_sample: TuningFile = TuningFile.new(sample)
	assert_true(parsed_sample.is_valid(), "the sample scans as valid JSON")
	var paths: Array[String] = []
	for leaf: TuningFile.Leaf in parsed_sample.leaves():
		paths.append(leaf.path)
	assert_eq(",".join(paths), "nested.list[3],nested.list[4],nested.list[5],tail", "numbers inside literals and strings are not leaves")
	assert_almost_eq(parsed_sample.leaf("nested.list[3]").value, -150.0, 0.000001, "-1.5e2")
	assert_almost_eq(parsed_sample.leaf("nested.list[4]").value, 300.0, 0.000001, "3E+2")
	assert_almost_eq(parsed_sample.leaf("nested.list[5]").value, 0.25, 0.000001, "0.25")
	assert_almost_eq(parsed_sample.leaf("tail").value, -7.0, 0.000001, "tail")
	assert_false(parsed_sample.leaf("nested.list[3]").is_integer, "an exponent token is a float")
	assert_true(parsed_sample.leaf("tail").is_integer, "-7 is an integer token")
	var exponent_edit: TuningFile.Edit = parsed_sample.replace("nested.list[3]", 1.5)
	assert_true(exponent_edit.ok, exponent_edit.message)
	assert_eq(exponent_edit.text, "{\"nested\": {\"list\": [true, false, null, 1.5, 3E+2, 0.25, {\"x\": \"escaped \\\" } ]\"}]}, \"tail\": -7}")
	var tail_edit: TuningFile.Edit = parsed_sample.replace("tail", 8.0)
	assert_true(tail_edit.ok, tail_edit.message)
	assert_eq(TuningFile.new(tail_edit.text).leaf("tail").text, "8", "the integer tail stays an integer")
	print("tuning file: escapes, exponents, negative fractions and literals scanned: %s" % ", ".join(paths))


func test_an_unknown_path_is_refused_and_the_text_is_unchanged() -> void:
	var edit: TuningFile.Edit = _file.replace("player.no_such_value", 1.0)
	assert_false(edit.ok, "an unknown path is refused")
	assert_true(edit.message.contains("player.no_such_value"), "the message names the path: %s" % edit.message)
	assert_eq(edit.text, _text, "the text comes back unchanged")
	var outside: TuningFile.Edit = _file.replace("cloud_sizes[9].radius_m", 1.0)
	assert_false(outside.ok, "an out-of-range array index is refused")
	assert_eq(outside.text, _text, "the text comes back unchanged")
	assert_true(outside.message.contains("cloud_sizes[9].radius_m"), "the message names the path: %s" % outside.message)
	var not_a_leaf: TuningFile.Edit = _file.replace("cloud_sizes[0].id", 1.0)
	assert_false(not_a_leaf.ok, "a string leaf is not a numeric leaf")
	assert_eq(not_a_leaf.text, _text, "the text comes back unchanged")
	var not_finite: TuningFile.Edit = _file.replace("player.walk_mps", NAN)
	assert_false(not_finite.ok, "a non-finite value is refused")
	assert_eq(not_finite.text, _text, "the text comes back unchanged")
	print("tuning file: unknown path refused: %s" % edit.message)


func test_a_span_that_no_longer_holds_a_number_is_refused() -> void:
	var leaf: TuningFile.Leaf = _file.leaf("cloud_sizes[0].radius_m")
	assert_not_null(leaf)
	if leaf == null:
		return
	var key_start: int = _text.find("\"radius_m\"")
	assert_gt(key_start, 0, "found the key text")
	var on_key: TuningFile.Edit = _file.replace_span(key_start, key_start + 10, 1.0)
	assert_false(on_key.ok, "a span over a key is refused")
	assert_eq(on_key.text, _text, "the text comes back unchanged")
	assert_true(on_key.message.contains("no longer holds a number"), "the message is readable: %s" % on_key.message)
	var partial: TuningFile.Edit = _file.replace_span(leaf.start + 1, leaf.end, 1.0)
	assert_false(partial.ok, "a span over part of a number is refused")
	assert_eq(partial.text, _text, "the text comes back unchanged")
	var outside: TuningFile.Edit = _file.replace_span(-1, 3, 1.0)
	assert_false(outside.ok, "a span outside the text is refused")
	assert_eq(outside.text, _text, "the text comes back unchanged")
	var empty: TuningFile.Edit = _file.replace_span(leaf.start, leaf.start, 1.0)
	assert_false(empty.ok, "an empty span is refused")
	assert_eq(empty.text, _text, "the text comes back unchanged")
	var other: TuningFile = TuningFile.new("{\"a\": 1}")
	var stale: TuningFile.Leaf = other.leaf("a")
	var stale_edit: TuningFile.Edit = _file.replace_span(stale.start, stale.end, 2.0)
	assert_false(stale_edit.ok, "a span from another text no longer holds a number here")
	assert_eq(stale_edit.text, _text, "the text comes back unchanged")
	print("tuning file: span refusals: %s" % on_key.message)


func _collect_numbers(value: Variant, path: String, out: Dictionary[String, float]) -> void:
	match typeof(value):
		TYPE_DICTIONARY:
			var dict: Dictionary = value
			var keys: Array = dict.keys()
			for i: int in keys.size():
				var key_text: String = str(keys[i])
				var child_path: String = key_text if path == "" else path + "." + key_text
				_collect_numbers(dict[keys[i]], child_path, out)
		TYPE_ARRAY:
			var arr: Array = value
			for i: int in arr.size():
				_collect_numbers(arr[i], "%s[%d]" % [path, i], out)
		TYPE_INT, TYPE_FLOAT:
			out[path] = float(value)
