extends GutTest
## P1.1: a mistake in a content file produces a readable error naming the file,
## the entry and the field, and never stops the process. Each fixture under
## tests/fixtures/content/ is a full copy of content/ with one or more mistakes.

const FIXTURES: String = "res://tests/fixtures/content"


func _load(name: String) -> ContentLoadResult:
	return ContentLoader.load_all(FIXTURES.path_join(name))


func _assert_error(result: ContentLoadResult, file_suffix: String, entry: String, field: String, phrase: String) -> void:
	for error: ContentError in result.errors:
		if error.file.ends_with(file_suffix) and error.entry == entry and error.field == field:
			var line: String = str(error)
			assert_true(line.contains(file_suffix), "names the file: %s" % line)
			assert_true(line.contains("entry '%s'" % entry), "names the entry: %s" % line)
			assert_true(line.contains("field '%s'" % field), "names the field: %s" % line)
			assert_true(error.message.contains(phrase), "says what is wrong: %s" % line)
			return
	assert_true(false, "no error for %s entry '%s' field '%s'; got %s" % [file_suffix, entry, field, str(result.messages())])


func test_missing_field_is_reported() -> void:
	var result: ContentLoadResult = _load("mistakes")
	assert_false(result.is_ok())
	_assert_error(result, "mistakes/addresses.json", "green", "name_key", "missing field")


func test_unknown_id_is_reported() -> void:
	var result: ContentLoadResult = _load("mistakes")
	assert_false(result.is_ok())
	_assert_error(result, "mistakes/blends.json", "squall", "elements[1]", "unknown element id 'storm'")


func test_wrong_type_is_reported() -> void:
	var result: ContentLoadResult = _load("mistakes")
	assert_false(result.is_ok())
	_assert_error(result, "mistakes/permits.json", "fog", "price", "expected a whole number, got string")


func test_duplicate_id_is_reported() -> void:
	var result: ContentLoadResult = _load("mistakes")
	assert_false(result.is_ok())
	_assert_error(result, "mistakes/upgrades.json", "yard", "id", "duplicate id 'yard'")


func test_mistakes_fixture_holds_exactly_those_four() -> void:
	var result: ContentLoadResult = _load("mistakes")
	assert_eq(result.errors.size(), 4, "unexpected errors: %s" % [result.messages()])
	if result.errors.size() == 4:
		assert_true(str(result.errors[0]).begins_with(FIXTURES.path_join("mistakes/addresses.json")))
		assert_true(str(result.errors[1]).begins_with(FIXTURES.path_join("mistakes/permits.json")))
		assert_true(str(result.errors[2]).begins_with(FIXTURES.path_join("mistakes/blends.json")))
		assert_true(str(result.errors[3]).begins_with(FIXTURES.path_join("mistakes/upgrades.json")))


func test_non_positive_wet_max_is_reported() -> void:
	var result: ContentLoadResult = _load("bad_ground")
	assert_false(result.is_ok())
	_assert_error(result, "bad_ground/tuning.json", "ground", "wet_max", "must be at least 1")


func test_inverted_temperature_range_is_reported() -> void:
	var result: ContentLoadResult = _load("bad_ground")
	assert_false(result.is_ok())
	_assert_error(result, "bad_ground/tuning.json", "ground", "temp_max", "must be greater than temp_min")


func test_bad_ground_fixture_holds_exactly_those_two() -> void:
	var result: ContentLoadResult = _load("bad_ground")
	assert_eq(result.errors.size(), 2, "unexpected errors: %s" % [result.messages()])
	print("content errors: bad_ground reports %s" % str(result.messages()))


func test_missing_string_key_is_reported() -> void:
	var result: ContentLoadResult = _load("missing_string")
	assert_eq(result.errors.size(), 1, "unexpected errors: %s" % [result.messages()])
	_assert_error(result, "missing_string/weather.json", "fog", "name_key", "no string 'element.fog.name'")


func test_missing_directory_reports_every_file() -> void:
	var result: ContentLoadResult = _load("does_not_exist")
	assert_eq(result.errors.size(), 9)
	var files: Array[String] = []
	for error: ContentError in result.errors:
		files.append(error.file.get_file())
		assert_eq(error.message, "missing file")
	var joined: String = ", ".join(files)
	for expected: String in ["weather.json", "blends.json", "tickets.json", "addresses.json", "upgrades.json", "permits.json", "wearables.json", "tuning.json", "en.csv"]:
		assert_true(joined.contains(expected), "mentions %s in %s" % [expected, joined])


func test_a_wearable_entry_loads_with_the_schema() -> void:
	var result: ContentLoadResult = _load("one_wearable")
	assert_eq(result.errors.size(), 0, "unexpected errors: %s" % [result.messages()])
	assert_true(result.is_ok())
	assert_eq(result.content.wearables.size(), 1)
	if result.content.wearables.size() == 1:
		var item: WearableDef = result.content.wearables[0]
		assert_eq(item.itemdef_id, 1001)
		assert_eq(item.id, "deckchair")
		assert_eq(item.slot, "umbrella")
		assert_eq(item.warning, "yellow")
		assert_eq(item.source, "windfall")
		assert_true(item.tradable)
		assert_true(item.marketable)
		assert_eq(result.content.text(item.name_key), "The Deckchair")
		assert_eq(result.content.text(item.tag_key), "Blew off the pier in 1974. The deckchair is still looking for it.")

