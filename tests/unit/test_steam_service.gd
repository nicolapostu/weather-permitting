extends GutTest
## SteamService: choosing between the live service and the fake, and the rule
## that only src/platform may name the Steam singleton.

const SRC_ROOT: String = "res://src"
const PLATFORM_ROOT: String = "res://src/platform"


func test_forced_fake_wins_even_when_live_would_start() -> void:
	var service: SteamService = SteamService.choose(true, func() -> SteamService: return SteamLive.new())
	assert_true(service is SteamFake)


func test_live_is_used_when_it_starts() -> void:
	var service: SteamService = SteamService.choose(false, func() -> SteamService: return SteamLive.new())
	assert_true(service is SteamLive)


func test_fake_takes_over_when_live_does_not_start() -> void:
	var service: SteamService = SteamService.choose(false, func() -> SteamService: return null)
	assert_true(service is SteamFake)


func test_inventory_rows_are_flat() -> void:
	# getResultItems rows in 4.24 are {item_id, item_definition, flags, quantity}.
	var rows: Array = [
		{"item_id": 1, "item_definition": 1001, "flags": 0, "quantity": 1},
		{"item_id": 2, "item_definition": 0, "flags": 0, "quantity": 1},
		{"item_id": 3, "item_definition": 1002, "flags": 0, "quantity": 1},
	]
	var expected: Array[int] = [1001, 1002]
	assert_eq(SteamLive.owned_definitions(rows), expected)


func test_only_src_platform_names_the_steam_singleton() -> void:
	var pattern: RegEx = RegEx.new()
	assert_eq(pattern.compile("(^|[^A-Za-z0-9_])Steam\\."), OK)
	var offenders: PackedStringArray = PackedStringArray()
	var scanned: int = 0
	for path: String in _gd_files_under(SRC_ROOT):
		if path.begins_with(PLATFORM_ROOT):
			continue
		scanned += 1
		if pattern.search(FileAccess.get_file_as_string(path)) != null:
			offenders.append(path)
	assert_gt(scanned, 0)
	assert_eq(offenders.size(), 0, "names the Steam singleton outside src/platform: %s" % str(offenders))


func test_platform_files_name_the_steam_singleton() -> void:
	# Keeps the guard above honest: if the pattern stops matching, say so.
	var pattern: RegEx = RegEx.new()
	assert_eq(pattern.compile("(^|[^A-Za-z0-9_])Steam\\."), OK)
	var live_text: String = FileAccess.get_file_as_string(PLATFORM_ROOT.path_join("steam_live.gd"))
	assert_not_null(pattern.search(live_text))


func _gd_files_under(dir_path: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				out.append_array(_gd_files_under(full))
			elif entry.get_extension() == "gd":
				out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
	return out
