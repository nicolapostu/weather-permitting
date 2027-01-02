class_name ContentLoader
extends RefCounted
## Loads everything under content/ into typed definitions and validates it
## (ARCHITECTURE 11). Loading never stops the game: every problem comes back as
## a ContentError in the ContentLoadResult, so a test can read it. The boot
## script stops a development build when the result is not ok.

const CONTENT_DIR: String = "res://content"
const STRINGS_FILE: String = "strings/en.csv"
const STRINGS_LANGUAGE: String = "en"
const WEATHER_FILE: String = "weather.json"
const BLENDS_FILE: String = "blends.json"
const TICKETS_FILE: String = "tickets.json"
const ADDRESSES_FILE: String = "addresses.json"
const UPGRADES_FILE: String = "upgrades.json"
const PERMITS_FILE: String = "permits.json"
const WEARABLES_FILE: String = "wearables.json"
const TUNING_FILE: String = "tuning.json"
const GOALS: Array[String] = ["wet", "dry", "ice", "snow", "fog", "wind", "strike", "rainbow", "live", "collection"]
const UPGRADE_LEVELS: int = 3
const MAX_PLAYERS: int = 4
const FILE_ENTRY: String = "(file)"
const ROOT_FIELD: String = "(file)"
const URI_FIELD: String = "(entry)"


## One JSON object being read. Field readers add a ContentError naming this
## entry and field and return a harmless fallback, so one bad entry never stops
## the rest of the file from being checked.
class Entry:
	extends RefCounted

	var file: String = ""
	var label: String = ""
	var data: Dictionary = {}
	var errors: Array[ContentError] = []
	var bad_fields: Dictionary[String, bool] = {}

	func _init(p_file: String, p_label: String, p_data: Dictionary, p_errors: Array[ContentError]) -> void:
		file = p_file
		label = p_label
		data = p_data
		errors = p_errors


	func add(field: String, message: String) -> void:
		errors.append(ContentError.new(file, label, field, message))
		bad_fields[field] = true


	func ok(field: String) -> bool:
		return not bad_fields.has(field)


	func text(field: String) -> String:
		if not data.has(field):
			add(field, "missing field")
			return ""
		var value: Variant = data[field]
		if typeof(value) != TYPE_STRING:
			add(field, "expected a string, got %s" % type_name(value))
			return ""
		var found: String = value
		if found == "":
			add(field, "must not be empty")
		return found


	func text_or(field: String, fallback: String) -> String:
		if not data.has(field):
			return fallback
		var value: Variant = data[field]
		if typeof(value) != TYPE_STRING:
			add(field, "expected a string, got %s" % type_name(value))
			return fallback
		var found: String = value
		if found == "":
			return fallback
		return found


	func text_list(field: String) -> Array[String]:
		var out: Array[String] = []
		if not data.has(field):
			add(field, "missing field")
			return out
		var value: Variant = data[field]
		if typeof(value) != TYPE_ARRAY:
			add(field, "expected an array of strings, got %s" % type_name(value))
			return out
		var raw: Array = value
		for index: int in raw.size():
			var item: Variant = raw[index]
			if typeof(item) != TYPE_STRING:
				bad_fields[field] = true
				add("%s[%d]" % [field, index], "expected a string, got %s" % type_name(item))
				continue
			var item_text: String = item
			if item_text == "":
				bad_fields[field] = true
				add("%s[%d]" % [field, index], "must not be empty")
				continue
			out.append(item_text)
		return out


	func number(field: String) -> float:
		if not data.has(field):
			add(field, "missing field")
			return 0.0
		var value: Variant = data[field]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			add(field, "expected a number, got %s" % type_name(value))
			return 0.0
		return float(value)


	func number_or(field: String, fallback: float) -> float:
		if not data.has(field):
			return fallback
		var value: Variant = data[field]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			add(field, "expected a number, got %s" % type_name(value))
			return fallback
		return float(value)


	func positive(field: String) -> float:
		var value: float = number(field)
		if ok(field) and value <= 0.0:
			add(field, "must be greater than 0, got %s" % str(value))
		return value


	func non_negative(field: String) -> float:
		var value: float = number(field)
		if ok(field) and value < 0.0:
			add(field, "must not be negative, got %s" % str(value))
		return value


	func share(field: String) -> float:
		var value: float = number(field)
		if ok(field) and (value <= 0.0 or value > 1.0):
			add(field, "must be greater than 0 and at most 1, got %s" % str(value))
		return value


	func whole(field: String) -> int:
		if not data.has(field):
			add(field, "missing field")
			return 0
		var value: Variant = data[field]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			add(field, "expected a whole number, got %s" % type_name(value))
			return 0
		var as_float: float = float(value)
		if as_float != floor(as_float):
			add(field, "expected a whole number, got %s" % str(as_float))
			return 0
		return int(as_float)


	func whole_at_least(field: String, minimum: int) -> int:
		var value: int = whole(field)
		if ok(field) and value < minimum:
			add(field, "must be at least %d, got %d" % [minimum, value])
		return value


	func flag(field: String) -> bool:
		if not data.has(field):
			add(field, "missing field")
			return false
		var value: Variant = data[field]
		if typeof(value) != TYPE_BOOL:
			add(field, "expected true or false, got %s" % type_name(value))
			return false
		return bool(value)


	func items(field: String) -> Array:
		if not data.has(field):
			add(field, "missing field")
			return []
		var value: Variant = data[field]
		if typeof(value) != TYPE_ARRAY:
			add(field, "expected an array, got %s" % type_name(value))
			return []
		var raw: Array = value
		return raw


	func section(field: String) -> Entry:
		if not data.has(field):
			add(field, "missing field")
			return null
		var value: Variant = data[field]
		if typeof(value) != TYPE_DICTIONARY:
			add(field, "expected an object, got %s" % type_name(value))
			return null
		var nested: Dictionary = value
		return Entry.new(file, field, nested, errors)


	func number_list(field: String) -> Array[float]:
		var out: Array[float] = []
		if not data.has(field):
			add(field, "missing field")
			return out
		var value: Variant = data[field]
		if typeof(value) != TYPE_ARRAY:
			add(field, "expected an array of numbers, got %s" % type_name(value))
			return out
		var raw: Array = value
		for index: int in raw.size():
			var item: Variant = raw[index]
			if typeof(item) != TYPE_FLOAT and typeof(item) != TYPE_INT:
				bad_fields[field] = true
				add("%s[%d]" % [field, index], "expected a number, got %s" % type_name(item))
				continue
			out.append(float(item))
		return out


	func whole_list(field: String) -> Array[int]:
		var out: Array[int] = []
		if not data.has(field):
			add(field, "missing field")
			return out
		var value: Variant = data[field]
		if typeof(value) != TYPE_ARRAY:
			add(field, "expected an array of whole numbers, got %s" % type_name(value))
			return out
		var raw: Array = value
		for index: int in raw.size():
			var item: Variant = raw[index]
			if typeof(item) != TYPE_FLOAT and typeof(item) != TYPE_INT:
				bad_fields[field] = true
				add("%s[%d]" % [field, index], "expected a whole number, got %s" % type_name(item))
				continue
			var as_float: float = float(item)
			if as_float != floor(as_float):
				bad_fields[field] = true
				add("%s[%d]" % [field, index], "expected a whole number, got %s" % str(as_float))
				continue
			out.append(int(as_float))
		return out


	static func type_name(value: Variant) -> String:
		match typeof(value):
			TYPE_NIL:
				return "null"
			TYPE_BOOL:
				return "boolean"
			TYPE_INT, TYPE_FLOAT:
				return "number"
			TYPE_STRING:
				return "string"
			TYPE_ARRAY:
				return "array"
			TYPE_DICTIONARY:
				return "object"
			_:
				return "another type"


## Loads and validates every content file under dir_path. Content that has an
## error is still returned as far as it could be read; only trust content when
## result.is_ok().
##
## The strings are read from the CSV file when it is on disk. When it is not,
## as in an exported build, they are read from the translation Godot imported
## from it. csv_on_disk = false takes the second path even where the file is
## there, so a test can prove it.
static func load_all(dir_path: String = CONTENT_DIR, csv_on_disk: bool = true) -> ContentLoadResult:
	var result: ContentLoadResult = ContentLoadResult.new()
	result.content = Content.new()
	var errors: Array[ContentError] = result.errors
	var strings_file: String = dir_path.path_join(STRINGS_FILE)
	if csv_on_disk and FileAccess.file_exists(strings_file):
		result.content.strings = _load_strings(strings_file, errors)
	else:
		result.content.imported_strings = _imported_strings(strings_file, errors)
	_load_tuning(dir_path.path_join(TUNING_FILE), result.content, errors)
	_load_weather(dir_path.path_join(WEATHER_FILE), result.content, errors)
	_load_addresses(dir_path.path_join(ADDRESSES_FILE), result.content, errors)
	_load_permits(dir_path.path_join(PERMITS_FILE), result.content, errors)
	_load_blends(dir_path.path_join(BLENDS_FILE), result.content, errors)
	_load_tickets(dir_path.path_join(TICKETS_FILE), result.content, errors)
	_load_upgrades(dir_path.path_join(UPGRADES_FILE), result.content, errors)
	_load_wearables(dir_path.path_join(WEARABLES_FILE), result.content, errors)
	return result


static func _read_object(file: String, errors: Array[ContentError]) -> Entry:
	if not FileAccess.file_exists(file):
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "missing file"))
		return null
	var handle: FileAccess = FileAccess.open(file, FileAccess.READ)
	if handle == null:
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "cannot open file: %s" % error_string(FileAccess.get_open_error())))
		return null
	var text: String = handle.get_as_text()
	handle.close()
	var json: JSON = JSON.new()
	var parsed: Error = json.parse(text)
	if parsed != OK:
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "not valid JSON: %s (line %d)" % [json.get_error_message(), json.get_error_line()]))
		return null
	var value: Variant = json.data
	if typeof(value) != TYPE_DICTIONARY:
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "expected an object at the top level, got %s" % Entry.type_name(value)))
		return null
	var data: Dictionary = value
	return Entry.new(file, FILE_ENTRY, data, errors)


static func _entry(file: String, index: int, value: Variant, errors: Array[ContentError]) -> Entry:
	if typeof(value) != TYPE_DICTIONARY:
		errors.append(ContentError.new(file, "[%d]" % index, URI_FIELD, "expected an object, got %s" % Entry.type_name(value)))
		return null
	var data: Dictionary = value
	var label: String = "[%d]" % index
	if data.has("id") and typeof(data["id"]) == TYPE_STRING:
		var raw_id: String = data["id"]
		if raw_id != "":
			label = raw_id
	return Entry.new(file, label, data, errors)


static func _is_id(id: String) -> bool:
	if id == "":
		return false
	var after_underscore: bool = true
	for index: int in id.length():
		var code: int = id.unicode_at(index)
		var is_letter: bool = code >= 97 and code <= 122
		if is_letter:
			after_underscore = false
		elif code == 95 and not after_underscore:
			after_underscore = true
		else:
			return false
	return not after_underscore


static func _read_id(entry: Entry, seen: Dictionary[String, String]) -> String:
	var id: String = entry.text("id")
	if id == "":
		return ""
	if not _is_id(id):
		entry.add("id", "'%s' is not lower-case words joined by underscores" % id)
		return ""
	if seen.has(id):
		entry.add("id", "duplicate id '%s'" % id)
		return ""
	seen[id] = entry.label
	return id


static func _check_key(entry: Entry, field: String, key: String, content: Content) -> void:
	if key == "":
		return
	if not content.has_text(key):
		entry.add(field, "no string '%s' in content/strings/en.csv" % key)


static func _check_size(entry: Entry, field: String, size_id: String, tuning: TuningDef) -> void:
	if size_id == "" or tuning == null:
		return
	if tuning.cloud_size(size_id) == null:
		entry.add(field, "unknown cloud size '%s'" % size_id)


static func _load_strings(file: String, errors: Array[ContentError]) -> Dictionary[String, String]:
	var table: Dictionary[String, String] = {}
	if not FileAccess.file_exists(file):
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "missing file"))
		return table
	var handle: FileAccess = FileAccess.open(file, FileAccess.READ)
	if handle == null:
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "cannot open file: %s" % error_string(FileAccess.get_open_error())))
		return table
	var text: String = handle.get_as_text()
	handle.close()
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	var rows: Array[PackedStringArray] = _parse_csv(text)
	if rows.is_empty():
		errors.append(ContentError.new(file, FILE_ENTRY, "keys", "empty strings file"))
		return table
	var header: PackedStringArray = rows[0]
	if header.size() != 2 or header[0] != "keys" or header[1] != STRINGS_LANGUAGE:
		errors.append(ContentError.new(file, FILE_ENTRY, "keys", "header must be: keys,%s" % STRINGS_LANGUAGE))
		return table
	for index: int in range(1, rows.size()):
		var row: PackedStringArray = rows[index]
		var label: String = "(row %d)" % (index + 1)
		if row.size() > 0 and row[0] != "":
			label = row[0]
		if row.size() != 2:
			errors.append(ContentError.new(file, label, "en", "expected 2 columns, got %d" % row.size()))
			continue
		var key: String = row[0]
		var value: String = row[1]
		if key == "":
			errors.append(ContentError.new(file, label, "keys", "missing key"))
			continue
		if table.has(key):
			errors.append(ContentError.new(file, key, "keys", "duplicate key"))
			continue
		if value == "":
			errors.append(ContentError.new(file, key, "en", "missing text"))
			continue
		table[key] = value
	return table


## The strings as Godot imported them from the CSV, or null after an error.
## Used when the CSV file is not on disk, as in an exported build: Godot ships
## the imported translation and not the source file, and an export filter cannot
## add it. A CSV cannot be loaded under its own path, so this loads the file its
## import wrote beside it: one translation per language column, named
## <csv name>.<language>.translation.
static func _imported_strings(file: String, errors: Array[ContentError]) -> Translation:
	var translation_path: String = "%s.%s.translation" % [file.get_basename(), STRINGS_LANGUAGE]
	if not ResourceLoader.exists(translation_path):
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "missing file"))
		return null
	var resource: Resource = ResourceLoader.load(translation_path)
	if resource == null:
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "cannot load %s" % translation_path))
		return null
	if not (resource is Translation):
		errors.append(ContentError.new(file, FILE_ENTRY, ROOT_FIELD, "not a strings file: expected a translation, got %s" % resource.get_class()))
		return null
	return resource as Translation


static func _parse_csv(text: String) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	var row: PackedStringArray = PackedStringArray()
	var cell: String = ""
	var in_quotes: bool = false
	var index: int = 0
	var total: int = text.length()
	while index < total:
		var ch: String = text[index]
		if in_quotes:
			if ch == '"':
				if index + 1 < total and text[index + 1] == '"':
					cell += '"'
					index += 1
				else:
					in_quotes = false
			else:
				cell += ch
		elif ch == '"':
			in_quotes = true
		elif ch == ",":
			row.append(cell)
			cell = ""
		elif ch == "\n":
			row.append(cell)
			cell = ""
			if row.size() > 1 or row[0] != "":
				rows.append(row)
			row = PackedStringArray()
		elif ch == "\r":
			pass
		else:
			cell += ch
		index += 1
	if cell != "" or row.size() > 0:
		row.append(cell)
		rows.append(row)
	return rows


static func _load_tuning(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var tuning: TuningDef = TuningDef.new()
	var seen: Dictionary[String, String] = {}
	var size_list: Array = root.items("cloud_sizes")
	for index: int in size_list.size():
		var entry: Entry = _entry(file, index, size_list[index], errors)
		if entry == null:
			continue
		var size_def: TuningDef.CloudSize = TuningDef.CloudSize.new()
		size_def.id = _read_id(entry, seen)
		if size_def.id == "":
			continue
		size_def.radius_m = entry.positive("radius_m")
		size_def.lift_n = entry.positive("lift_n")
		size_def.rain_s = entry.positive("rain_s")
		size_def.mass_kg = entry.positive("mass_kg")
		size_def.spring_n_per_m = entry.positive("spring_n_per_m")
		size_def.damping_ns_per_m = entry.positive("damping_ns_per_m")
		size_def.drag_ns_per_m = entry.positive("drag_ns_per_m")
		size_def.drizzle_wet_per_s = entry.positive("drizzle_wet_per_s")
		size_def.drizzle_radius_m = entry.positive("drizzle_radius_m")
		tuning.cloud_sizes.append(size_def)
	var player_entry: Entry = root.section("player")
	if player_entry != null:
		var player: TuningDef.Player = TuningDef.Player.new()
		player.walk_mps = player_entry.positive("walk_mps")
		player.run_mps = player_entry.positive("run_mps")
		player.jump_mps = player_entry.positive("jump_mps")
		player.mass_kg = player_entry.positive("mass_kg")
		player.grip_dry_mps2 = player_entry.positive("grip_dry_mps2")
		player.grip_ice_mps2 = player_entry.positive("grip_ice_mps2")
		player.grip_air_mps2 = player_entry.positive("grip_air_mps2")
		player.wind_drift = player_entry.non_negative("wind_drift")
		tuning.player = player
	var rope_entry: Entry = root.section("rope")
	if rope_entry != null:
		var rope: TuningDef.RopeTuning = TuningDef.RopeTuning.new()
		rope.rest_m = rope_entry.positive("rest_m")
		rope.hand_height_m = rope_entry.positive("hand_height_m")
		rope.dropped_rise_m = rope_entry.positive("dropped_rise_m")
		rope.max_hand_mps = rope_entry.positive("max_hand_mps")
		tuning.rope = rope
	var umbrella_entry: Entry = root.section("umbrella")
	if umbrella_entry != null:
		var umbrella: TuningDef.UmbrellaTuning = TuningDef.UmbrellaTuning.new()
		umbrella.fall_speed_mps = umbrella_entry.positive("fall_speed_mps")
		umbrella.hook_reach_m = umbrella_entry.positive("hook_reach_m")
		umbrella.length_m = umbrella_entry.positive("length_m")
		umbrella.wind_drift = umbrella_entry.non_negative("wind_drift")
		tuning.umbrella = umbrella
	var weather_entry: Entry = root.section("weather")
	if weather_entry != null:
		var weather: TuningDef.WeatherTuning = TuningDef.WeatherTuning.new()
		weather.breeze_range_m = weather_entry.positive("breeze_range_m")
		weather.thunder_strike_every_s = weather_entry.positive("thunder_strike_every_s")
		weather.thunder_range_m = weather_entry.positive("thunder_range_m")
		tuning.weather = weather
	var mood_entry: Entry = root.section("mood")
	if mood_entry != null:
		var mood: TuningDef.Mood = TuningDef.Mood.new()
		mood.shout_in_m = mood_entry.positive("shout_in_m")
		mood.shout_fade_m = mood_entry.positive("shout_fade_m")
		mood.shout_gain_per_db_s = mood_entry.positive("shout_gain_per_db_s")
		mood.shout_gain_max_s = mood_entry.positive("shout_gain_max_s")
		mood.soft_loss_s = mood_entry.positive("soft_loss_s")
		mood.quiet_loss_s = mood_entry.positive("quiet_loss_s")
		mood.pat_loss_s = mood_entry.positive("pat_loss_s")
		mood.hum_loss_s = mood_entry.positive("hum_loss_s")
		mood.bump_gain_per_mps = mood_entry.positive("bump_gain_per_mps")
		mood.bump_free_mps = mood_entry.non_negative("bump_free_mps")
		mood.lightning_in_m = mood_entry.positive("lightning_in_m")
		mood.lightning_gain = mood_entry.positive("lightning_gain")
		mood.hands_reach_m = mood_entry.positive("hands_reach_m")
		if mood_entry.ok("shout_in_m") and mood_entry.ok("shout_fade_m") and mood.shout_fade_m < mood.shout_in_m:
			mood_entry.add("shout_fade_m", "must not be nearer than shout_in_m")
		tuning.mood = mood
	var hearing_entry: Entry = root.section("hearing")
	if hearing_entry != null:
		var hearing: TuningDef.HearingTuning = TuningDef.HearingTuning.new()
		hearing.interval_s = hearing_entry.positive("interval_s")
		hearing.input_start_timeout_s = hearing_entry.positive("input_start_timeout_s")
		hearing.voiced_above_floor_db = hearing_entry.positive("voiced_above_floor_db")
		hearing.noise_floor_start_db = hearing_entry.number("noise_floor_start_db")
		hearing.noise_floor_steady_s = hearing_entry.positive("noise_floor_steady_s")
		hearing.noise_floor_steady_range_db = hearing_entry.positive("noise_floor_steady_range_db")
		hearing.noise_floor_memory_s = hearing_entry.positive("noise_floor_memory_s")
		hearing.noise_floor_dropout_s = hearing_entry.positive("noise_floor_dropout_s")
		hearing.baseline_window_s = hearing_entry.positive("baseline_window_s")
		hearing.baseline_start_db = hearing_entry.number("baseline_start_db")
		hearing.shout_db = hearing_entry.positive("shout_db")
		hearing.soft_min_db = hearing_entry.number("soft_min_db")
		hearing.soft_max_db = hearing_entry.number("soft_max_db")
		if hearing_entry.ok("soft_min_db") and hearing_entry.ok("soft_max_db") and hearing.soft_max_db < hearing.soft_min_db:
			hearing_entry.add("soft_max_db", "must not be below soft_min_db")
		tuning.hearing = hearing
	var ground_entry: Entry = root.section("ground")
	if ground_entry != null:
		var ground: TuningDef.Ground = TuningDef.Ground.new()
		ground.wet_min = ground_entry.whole_at_least("wet_min", 0)
		ground.wet_max = ground_entry.whole_at_least("wet_max", 1)
		ground.temp_min = ground_entry.whole("temp_min")
		ground.temp_max = ground_entry.whole("temp_max")
		ground.snow_min = ground_entry.whole_at_least("snow_min", 0)
		ground.snow_max = ground_entry.whole_at_least("snow_max", 1)
		ground.damp_wet = ground_entry.whole_at_least("damp_wet", 0)
		ground.soaked_wet = ground_entry.whole_at_least("soaked_wet", 0)
		ground.puddle_wet = ground_entry.whole_at_least("puddle_wet", 0)
		ground.ice_wet = ground_entry.whole_at_least("ice_wet", 0)
		ground.ice_temp = ground_entry.whole("ice_temp")
		ground.snow_cover = ground_entry.whole_at_least("snow_cover", 0)
		ground.dry_wet_below = ground_entry.whole_at_least("dry_wet_below", 0)
		ground.dry_snow_below = ground_entry.whole_at_least("dry_snow_below", 0)
		ground.runoff_mps = ground_entry.positive("runoff_mps")
		ground.step_hz = ground_entry.whole_at_least("step_hz", 1)
		ground.live_puddle_s = ground_entry.positive("live_puddle_s")
		ground.live_puddle_sit_s = ground_entry.positive("live_puddle_sit_s")
		ground.stop_dry_m = ground_entry.non_negative("stop_dry_m")
		ground.stop_ice_m = ground_entry.positive("stop_ice_m")
		if ground_entry.ok("temp_min") and ground_entry.ok("temp_max") and ground.temp_max <= ground.temp_min:
			ground_entry.add("temp_max", "must be greater than temp_min, got %d <= %d" % [ground.temp_max, ground.temp_min])
		tuning.ground = ground
	var town_entry: Entry = root.section("town")
	if town_entry != null:
		var town: TuningDef.TownTuning = TuningDef.TownTuning.new()
		town.looks = town_entry.whole_at_least("looks", 1)
		tuning.town = town
	var pay_entry: Entry = root.section("pay")
	if pay_entry != null:
		var pay: TuningDef.Pay = TuningDef.Pay.new()
		pay.base = pay_entry.whole_at_least("base", 1)
		pay.per_permit_beyond = pay_entry.whole_at_least("per_permit_beyond", 0)
		pay.free_permits = pay_entry.whole_at_least("free_permits", 0)
		pay.max_tip_share = pay_entry.share("max_tip_share")
		pay.broken_keep_ticket_share = pay_entry.share("broken_keep_ticket_share")
		pay.broken_keep_fine = pay_entry.whole_at_least("broken_keep_fine", 0)
		pay.rainbow_tip_multiplier = pay_entry.positive("rainbow_tip_multiplier")
		pay.overhead_share = pay_entry.share("overhead_share")
		tuning.pay = pay
	var reactions_entry: Entry = root.section("reactions")
	if reactions_entry != null:
		var reactions: TuningDef.ReactionTuning = TuningDef.ReactionTuning.new()
		reactions.sun_warm_temp = reactions_entry.whole_at_least("sun_warm_temp", 0)
		reactions.sun_melt_snow = reactions_entry.whole_at_least("sun_melt_snow", 0)
		reactions.sun_steam_wet = reactions_entry.whole_at_least("sun_steam_wet", 0)
		reactions.frost_snow = reactions_entry.whole_at_least("frost_snow", 0)
		reactions.frost_thicken_wet = reactions_entry.whole_at_least("frost_thicken_wet", 0)
		reactions.breeze_dry_wet = reactions_entry.whole_at_least("breeze_dry_wet", 0)
		reactions.breeze_dry_every_steps = reactions_entry.whole_at_least("breeze_dry_every_steps", 1)
		reactions.breeze_drift_snow = reactions_entry.whole_at_least("breeze_drift_snow", 0)
		reactions.fog_damp_wet = reactions_entry.whole_at_least("fog_damp_wet", 0)
		reactions.fog_damp_every_steps = reactions_entry.whole_at_least("fog_damp_every_steps", 1)
		reactions.fog_patch_radius_m = reactions_entry.positive("fog_patch_radius_m")
		reactions.fog_patch_density = reactions_entry.whole_at_least("fog_patch_density", 0)
		reactions.thunder_flood_max_cells = reactions_entry.whole_at_least("thunder_flood_max_cells", 1)
		reactions.thunder_crater_snow = reactions_entry.whole_at_least("thunder_crater_snow", 0)
		tuning.reactions = reactions
	var teams_entry: Entry = root.section("scripted_teams")
	if teams_entry != null:
		var scripted: TuningDef.ScriptedTeams = TuningDef.ScriptedTeams.new()
		scripted.step_s = teams_entry.positive("step_s")
		scripted.haul_s = teams_entry.positive("haul_s")
		scripted.talk_hold_s = teams_entry.positive("talk_hold_s")
		scripted.level_spread_db = teams_entry.non_negative("level_spread_db")
		scripted.burst_spread_db = teams_entry.non_negative("burst_spread_db")
		scripted.yelp_s = teams_entry.positive("yelp_s")
		scripted.bump_min_mps = teams_entry.non_negative("bump_min_mps")
		scripted.bump_max_mps = teams_entry.positive("bump_max_mps")
		if teams_entry.ok("bump_min_mps") and teams_entry.ok("bump_max_mps") and scripted.bump_max_mps < scripted.bump_min_mps:
			teams_entry.add("bump_max_mps", "must not be below bump_min_mps")
		var seen_teams: Dictionary[String, String] = {}
		var team_list: Array = teams_entry.items("teams")
		for index: int in team_list.size():
			var team_entry: Entry = _entry(file, index, team_list[index], errors)
			if team_entry == null:
				continue
			var team_def: TuningDef.TeamDef = TuningDef.TeamDef.new()
			team_def.id = _read_id(team_entry, seen_teams)
			if team_def.id == "":
				continue
			team_def.talk_share = team_entry.share("talk_share")
			team_def.usual_db = team_entry.number("usual_db")
			team_def.burst_every_s = team_entry.positive("burst_every_s")
			team_def.burst_db = team_entry.number("burst_db")
			team_def.burst_s = team_entry.positive("burst_s")
			team_def.bump_every_s = team_entry.positive("bump_every_s")
			team_def.yelp_share = team_entry.share("yelp_share")
			scripted.teams.append(team_def)
		tuning.scripted_teams = scripted
	content.tuning = tuning


static func _load_weather(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var weather: WeatherDef = WeatherDef.new()
	var seen: Dictionary[String, String] = {}
	var element_list: Array = root.items("elements")
	for index: int in element_list.size():
		var entry: Entry = _entry(file, index, element_list[index], errors)
		if entry == null:
			continue
		var element: ElementDef = ElementDef.new()
		element.id = _read_id(entry, seen)
		if element.id == "":
			continue
		element.name_key = entry.text("name_key")
		_check_key(entry, "name_key", element.name_key, content)
		element.temper = entry.positive("temper")
		element.wind_mps = entry.non_negative("wind_mps")
		weather.elements.append(element)
	var mood_entry: Entry = root.section("mood")
	if mood_entry != null:
		var mood: MoodDef = MoodDef.new()
		mood.min_value = mood_entry.whole("min")
		mood.max_value = mood_entry.whole("max")
		mood.goes_off_at = mood_entry.whole("goes_off_at")
		mood.release_share = mood_entry.share("release_share")
		mood.release_s = mood_entry.positive("release_s")
		mood.thunder_strikes = mood_entry.whole_at_least("thunder_strikes", 1)
		mood.after_goes_off = mood_entry.whole("after_goes_off")
		if mood_entry.ok("min") and mood_entry.ok("max") and mood.max_value <= mood.min_value:
			mood_entry.add("max", "must be greater than min")
		if mood_entry.ok("goes_off_at") and mood_entry.ok("max") and mood.goes_off_at > mood.max_value:
			mood_entry.add("goes_off_at", "must not be above max")
		if mood_entry.ok("after_goes_off") and mood_entry.ok("min") and mood.after_goes_off < mood.min_value:
			mood_entry.add("after_goes_off", "must not be below min")
		var band_ids: Dictionary[String, String] = {}
		var band_list: Array = mood_entry.items("bands")
		for index: int in band_list.size():
			var band_entry: Entry = _entry(file, index, band_list[index], errors)
			if band_entry == null:
				continue
			var band: MoodBandDef = MoodBandDef.new()
			band.id = _read_id(band_entry, band_ids)
			if band.id == "":
				continue
			band.name_key = band_entry.text("name_key")
			_check_key(band_entry, "name_key", band.name_key, content)
			band.low = band_entry.whole("low")
			band.high = band_entry.whole("high")
			if band_entry.ok("low") and band_entry.ok("high") and band.high < band.low:
				band_entry.add("high", "must not be below low")
			mood.bands.append(band)
		weather.mood = mood
	content.weather = weather


static func _load_addresses(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var seen: Dictionary[String, String] = {}
	var list: Array = root.items("addresses")
	for index: int in list.size():
		var entry: Entry = _entry(file, index, list[index], errors)
		if entry == null:
			continue
		var address: AddressDef = AddressDef.new()
		address.id = _read_id(entry, seen)
		if address.id == "":
			continue
		address.name_key = entry.text("name_key")
		_check_key(entry, "name_key", address.name_key, content)
		address.who_key = entry.text("who_key")
		_check_key(entry, "who_key", address.who_key, content)
		address.wants_key = entry.text("wants_key")
		_check_key(entry, "wants_key", address.wants_key, content)
		address.goes_wrong_key = entry.text("goes_wrong_key")
		_check_key(entry, "goes_wrong_key", address.goes_wrong_key, content)
		address.slice = entry.flag("slice")
		content.addresses.append(address)


static func _load_permits(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var seen: Dictionary[String, String] = {}
	var seen_elements: Dictionary[String, String] = {}
	var list: Array = root.items("permits")
	for index: int in list.size():
		var entry: Entry = _entry(file, index, list[index], errors)
		if entry == null:
			continue
		var permit: PermitDef = PermitDef.new()
		permit.id = _read_id(entry, seen)
		if permit.id == "":
			continue
		permit.name_key = entry.text("name_key")
		_check_key(entry, "name_key", permit.name_key, content)
		permit.element_id = entry.text("element")
		if permit.element_id != "" and content.weather != null:
			if content.weather.element(permit.element_id) == null:
				entry.add("element", "unknown element id '%s'" % permit.element_id)
			elif seen_elements.has(permit.element_id):
				entry.add("element", "element '%s' already has a permit (entry '%s')" % [permit.element_id, seen_elements[permit.element_id]])
			else:
				seen_elements[permit.element_id] = permit.id
		permit.price = entry.whole_at_least("price", 0)
		permit.starts_owned = entry.flag("starts_owned")
		content.permits.append(permit)


static func _pair_key(first: String, second: String) -> String:
	if second < first:
		return second + "+" + first
	return first + "+" + second


static func _load_blends(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var seen: Dictionary[String, String] = {}
	var seen_pairs: Dictionary[String, String] = {}
	var list: Array = root.items("blends")
	for index: int in list.size():
		var entry: Entry = _entry(file, index, list[index], errors)
		if entry == null:
			continue
		var blend: BlendDef = BlendDef.new()
		blend.id = _read_id(entry, seen)
		if blend.id == "":
			continue
		blend.name_key = entry.text("name_key")
		_check_key(entry, "name_key", blend.name_key, content)
		blend.quirk_key = entry.text("quirk_key")
		_check_key(entry, "quirk_key", blend.quirk_key, content)
		var pair: Array[String] = entry.text_list("elements")
		if entry.ok("elements"):
			if pair.size() != 2:
				entry.add("elements", "a blend needs exactly 2 element ids, got %d" % pair.size())
			elif pair[0] == pair[1]:
				entry.add("elements", "a blend needs two different elements, got '%s' twice" % pair[0])
		blend.elements = pair
		blend.launch = entry.flag("launch")
		if entry.ok("elements") and pair.size() == 2 and pair[0] != pair[1]:
			var all_known: bool = true
			if content.weather != null:
				for slot: int in pair.size():
					if content.weather.element(pair[slot]) == null:
						entry.add("elements[%d]" % slot, "unknown element id '%s'" % pair[slot])
						all_known = false
			if all_known:
				var key: String = _pair_key(pair[0], pair[1])
				if seen_pairs.has(key):
					entry.add("elements", "duplicate blend of '%s' and '%s' (already in entry '%s')" % [pair[0], pair[1], seen_pairs[key]])
				else:
					seen_pairs[key] = blend.id
		content.blends.append(blend)


static func _load_tickets(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var tickets: TicketDefs = TicketDefs.new()
	var seen_templates: Dictionary[String, String] = {}
	var template_list: Array = root.items("templates")
	for index: int in template_list.size():
		var entry: Entry = _entry(file, index, template_list[index], errors)
		if entry == null:
			continue
		var template: TicketTemplateDef = TicketTemplateDef.new()
		template.id = _read_id(entry, seen_templates)
		if template.id == "":
			continue
		template.name_key = entry.text("name_key")
		_check_key(entry, "name_key", template.name_key, content)
		template.goal = entry.text("goal")
		if template.goal != "" and not GOALS.has(template.goal):
			entry.add("goal", "unknown goal '%s'" % template.goal)
		else:
			match template.goal:
				"wet", "fog":
					template.share = entry.share("share")
					template.hold_s = entry.positive("hold_s")
				"dry", "ice", "snow":
					template.share = entry.share("share")
					template.hold_s = entry.number_or("hold_s", 0.0)
				"wind", "rainbow":
					template.hold_s = entry.positive("hold_s")
				"strike":
					template.strikes_min = entry.whole_at_least("strikes_min", 1)
					template.strikes_max = entry.whole_at_least("strikes_max", 1)
					if entry.ok("strikes_min") and entry.ok("strikes_max") and template.strikes_max < template.strikes_min:
						entry.add("strikes_max", "must not be below strikes_min")
				"collection":
					template.stray_solo = entry.text("stray_solo")
					_check_size(entry, "stray_solo", template.stray_solo, content.tuning)
					template.stray_coop = entry.text("stray_coop")
					_check_size(entry, "stray_coop", template.stray_coop, content.tuning)
				_:
					pass
		template.needs = _read_needs(entry, content)
		tickets.templates.append(template)
	var seen_keeps: Dictionary[String, String] = {}
	var keep_list: Array = root.items("keeps")
	for index: int in keep_list.size():
		var entry: Entry = _entry(file, index, keep_list[index], errors)
		if entry == null:
			continue
		var keep: KeepConditionDef = KeepConditionDef.new()
		keep.id = _read_id(entry, seen_keeps)
		if keep.id == "":
			continue
		keep.name_key = entry.text("name_key")
		_check_key(entry, "name_key", keep.name_key, content)
		tickets.keeps.append(keep)
	var seen_lines: Dictionary[String, String] = {}
	var line_list: Array = root.items("lines")
	for index: int in line_list.size():
		var entry: Entry = _entry(file, index, line_list[index], errors)
		if entry == null:
			continue
		var line: TicketLineDef = TicketLineDef.new()
		line.id = _read_id(entry, seen_lines)
		if line.id == "":
			continue
		line.address_id = entry.text("address")
		if line.address_id != "" and content.address(line.address_id) == null:
			entry.add("address", "unknown address id '%s'" % line.address_id)
		line.template_id = entry.text_or("template", "")
		line.keep_id = entry.text_or("keep", "")
		if line.template_id == "" and line.keep_id == "":
			if entry.ok("template") and entry.ok("keep"):
				entry.add("template", "a line needs a template or a keep condition")
		elif line.template_id != "" and line.keep_id != "":
			entry.add("keep", "a line belongs to a template or a keep condition, not both")
		if line.template_id != "" and not seen_templates.has(line.template_id):
			entry.add("template", "unknown template id '%s'" % line.template_id)
		if line.keep_id != "" and not seen_keeps.has(line.keep_id):
			entry.add("keep", "unknown keep id '%s'" % line.keep_id)
		line.min_cloud = entry.text("min_cloud")
		_check_size(entry, "min_cloud", line.min_cloud, content.tuning)
		line.text_key = entry.text("text_key")
		_check_key(entry, "text_key", line.text_key, content)
		tickets.lines.append(line)
	var shift_entry: Entry = root.section("shift")
	if shift_entry != null:
		var shift: TicketDefs.Shift = TicketDefs.Shift.new()
		shift.length_s = shift_entry.positive("length_s")
		shift.closing_bell_s = shift_entry.positive("closing_bell_s")
		shift.results_max_s = shift_entry.non_negative("results_max_s")
		shift.shifts_per_week = shift_entry.whole_at_least("shifts_per_week", 1)
		shift.inspection_shift = shift_entry.whole_at_least("inspection_shift", 1)
		var arrivals: Array[float] = shift_entry.number_list("ticket_arrivals_s")
		shift.ticket_arrivals_s = arrivals
		for slot: int in arrivals.size():
			if shift_entry.ok("ticket_arrivals_s") and arrivals[slot] <= 0.0:
				shift_entry.add("ticket_arrivals_s[%d]" % slot, "must be after the start of the shift")
			if shift_entry.ok("length_s") and arrivals[slot] >= shift.length_s:
				shift_entry.add("ticket_arrivals_s[%d]" % slot, "must be before the end of the shift")
		if shift_entry.ok("closing_bell_s") and shift_entry.ok("length_s") and shift.closing_bell_s > shift.length_s:
			shift_entry.add("closing_bell_s", "must not be longer than the shift")
		if shift_entry.ok("inspection_shift") and shift_entry.ok("shifts_per_week") and shift.inspection_shift > shift.shifts_per_week:
			shift_entry.add("inspection_shift", "must not be after the last shift of the week")
		tickets.shift = shift
	var seen_players: Dictionary[int, String] = {}
	var player_list: Array = root.items("players")
	for index: int in player_list.size():
		var entry: Entry = _entry(file, index, player_list[index], errors)
		if entry == null:
			continue
		var rules: TicketDefs.PlayerRules = TicketDefs.PlayerRules.new()
		rules.players = entry.whole_at_least("players", 1)
		if entry.ok("players") and rules.players > MAX_PLAYERS:
			entry.add("players", "must be at most %d, got %d" % [MAX_PLAYERS, rules.players])
		if entry.ok("players"):
			if seen_players.has(rules.players):
				entry.add("players", "duplicate row for %d player(s)" % rules.players)
			else:
				seen_players[rules.players] = entry.label
		rules.tickets = entry.whole_at_least("tickets", 1)
		rules.pay_multiplier = entry.positive("pay_multiplier")
		rules.largest_cloud = entry.text("largest_cloud")
		_check_size(entry, "largest_cloud", rules.largest_cloud, content.tuning)
		tickets.players.append(rules)
	content.tickets = tickets


## Reads a template's needs: a list of alternatives, each a list of element ids
## that together can do the template. Unknown element ids are content errors.
static func _read_needs(entry: Entry, content: Content) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var raw: Array = entry.items("needs")
	for alt_index: int in raw.size():
		var alt_value: Variant = raw[alt_index]
		if typeof(alt_value) != TYPE_ARRAY:
			entry.add("needs[%d]" % alt_index, "expected an array of element ids, got %s" % Entry.type_name(alt_value))
			continue
		var alt_raw: Array = alt_value
		if alt_raw.is_empty():
			entry.add("needs[%d]" % alt_index, "must name at least one element")
			continue
		var elements: PackedStringArray = PackedStringArray()
		for index: int in alt_raw.size():
			var value: Variant = alt_raw[index]
			if typeof(value) != TYPE_STRING:
				entry.add("needs[%d][%d]" % [alt_index, index], "expected a string, got %s" % Entry.type_name(value))
				continue
			var element_id: String = value
			if content.weather == null or content.weather.element(element_id) == null:
				entry.add("needs[%d][%d]" % [alt_index, index], "unknown element id '%s'" % element_id)
				continue
			elements.append(element_id)
		out.append(elements)
	return out


static func _load_upgrades(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var seen: Dictionary[String, String] = {}
	var list: Array = root.items("upgrades")
	for index: int in list.size():
		var entry: Entry = _entry(file, index, list[index], errors)
		if entry == null:
			continue
		var upgrade: UpgradeDef = UpgradeDef.new()
		upgrade.id = _read_id(entry, seen)
		if upgrade.id == "":
			continue
		upgrade.name_key = entry.text("name_key")
		_check_key(entry, "name_key", upgrade.name_key, content)
		upgrade.does_key = entry.text("does_key")
		_check_key(entry, "does_key", upgrade.does_key, content)
		upgrade.prices = entry.whole_list("prices")
		if entry.ok("prices"):
			if upgrade.prices.size() != UPGRADE_LEVELS:
				entry.add("prices", "expected %d prices, got %d" % [UPGRADE_LEVELS, upgrade.prices.size()])
			for level: int in upgrade.prices.size():
				if upgrade.prices[level] <= 0:
					entry.add("prices[%d]" % level, "must be greater than 0, got %d" % upgrade.prices[level])
		content.upgrades.append(upgrade)


static func _check_wearable(entry: Entry, item: WearableDef) -> void:
	if not entry.ok("source") or not entry.ok("itemdefid"):
		return
	match item.source:
		"windfall":
			if not WearableDef.WARNINGS.has(item.warning):
				entry.add("warning", "a windfall item needs a warning: yellow, amber or red")
			else:
				var limits: Array[int] = WearableDef.warning_ids(item.warning)
				if limits.size() == 2 and (item.itemdef_id < limits[0] or item.itemdef_id > limits[1]):
					entry.add("itemdefid", "a %s item needs an id from %d to %d, got %d" % [item.warning, limits[0], limits[1], item.itemdef_id])
			if not item.tradable:
				entry.add("tradable", "a windfall item is tradable")
			if not item.marketable:
				entry.add("marketable", "a windfall item is marketable")
		"store":
			_check_fixed_source(entry, item, WearableDef.STORE_IDS, "store")
		"permit":
			_check_fixed_source(entry, item, WearableDef.PERMIT_IDS, "permit")
		_:
			pass


static func _check_fixed_source(entry: Entry, item: WearableDef, limits: Array[int], source_name: String) -> void:
	if item.warning != "":
		entry.add("warning", "a %s item has no warning" % source_name)
	if item.itemdef_id < limits[0] or item.itemdef_id > limits[1]:
		entry.add("itemdefid", "a %s item needs an id from %d to %d, got %d" % [source_name, limits[0], limits[1], item.itemdef_id])
	if item.tradable:
		entry.add("tradable", "a %s item is not tradable" % source_name)
	if item.marketable:
		entry.add("marketable", "a %s item is not marketable" % source_name)


static func _load_wearables(file: String, content: Content, errors: Array[ContentError]) -> void:
	var root: Entry = _read_object(file, errors)
	if root == null:
		return
	var seen: Dictionary[String, String] = {}
	var seen_item_ids: Dictionary[int, String] = {}
	var list: Array = root.items("items")
	for index: int in list.size():
		var entry: Entry = _entry(file, index, list[index], errors)
		if entry == null:
			continue
		var item: WearableDef = WearableDef.new()
		item.id = _read_id(entry, seen)
		if item.id == "":
			continue
		item.itemdef_id = entry.whole_at_least("itemdefid", 1)
		if entry.ok("itemdefid"):
			if seen_item_ids.has(item.itemdef_id):
				entry.add("itemdefid", "duplicate itemdefid %d (already in entry '%s')" % [item.itemdef_id, seen_item_ids[item.itemdef_id]])
			else:
				seen_item_ids[item.itemdef_id] = item.id
		item.name_key = entry.text("name_key")
		_check_key(entry, "name_key", item.name_key, content)
		item.tag_key = entry.text("tag_key")
		_check_key(entry, "tag_key", item.tag_key, content)
		item.slot = entry.text("slot")
		if item.slot != "" and not WearableDef.SLOTS.has(item.slot):
			entry.add("slot", "unknown slot '%s'" % item.slot)
		item.source = entry.text("source")
		if item.source != "" and not WearableDef.SOURCES.has(item.source):
			entry.add("source", "unknown source '%s'" % item.source)
		item.warning = entry.text_or("warning", "")
		item.tradable = entry.flag("tradable")
		item.marketable = entry.flag("marketable")
		_check_wearable(entry, item)
		content.wearables.append(item)
