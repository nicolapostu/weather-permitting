extends GutTest
## SteamFake: identity and inventory are real now; methods that need
## content/wearables.json say so clearly.

## Under reports/ rather than user://: every project on this machine shares
## user://, and two check runs at once would overwrite each other's file.
const TEST_PATH: String = "res://reports/test_steam_fake.json"


func _fresh_fake() -> SteamFake:
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	return SteamFake.new(TEST_PATH)


func _assert_items(fake: SteamFake, expected: Array[int]) -> void:
	var result: Dictionary = fake.inventory_items()
	assert_true(result["ok"])
	var items: Array = result["items"]
	assert_eq(items.size(), expected.size())
	for i: int in range(expected.size()):
		assert_eq(int(items[i]), expected[i])


func test_identity_is_a_fake_steam_id_and_name() -> void:
	var fake: SteamFake = _fresh_fake()
	var who: Dictionary = fake.identity()
	assert_true(who["ok"])
	assert_ne(int(who["id"]), 0)
	assert_eq(int(who["id"]), SteamFake.FAKE_STEAM_ID)
	assert_eq(str(who["name"]), SteamFake.FAKE_PERSONA_NAME)


func test_fake_state_lives_under_user_dir() -> void:
	assert_true(SteamFake.DEFAULT_PATH.begins_with("user://"))


func test_new_inventory_is_empty() -> void:
	var fake: SteamFake = _fresh_fake()
	_assert_items(fake, [] as Array[int])


func test_inventory_add_and_remove() -> void:
	var fake: SteamFake = _fresh_fake()
	var added: Dictionary = fake.inventory_add(11)
	assert_true(added["ok"])
	fake.inventory_add(22)
	fake.inventory_add(11)
	_assert_items(fake, [11, 22, 11] as Array[int])
	var removed: Dictionary = fake.inventory_remove(11)
	assert_true(removed["ok"])
	_assert_items(fake, [22, 11] as Array[int])
	var missing: Dictionary = fake.inventory_remove(99)
	assert_false(missing["ok"])
	assert_eq(str(missing["error"]), "not_owned")
	_assert_items(fake, [22, 11] as Array[int])


func test_inventory_rejects_bad_item_ids() -> void:
	var fake: SteamFake = _fresh_fake()
	for bad: int in [0, -5]:
		var result: Dictionary = fake.inventory_add(bad)
		assert_false(result["ok"])
		assert_eq(str(result["error"]), "bad_item")
	_assert_items(fake, [] as Array[int])


func test_inventory_persists_across_instances() -> void:
	var first: SteamFake = _fresh_fake()
	first.inventory_add(11)
	first.inventory_add(22)
	var second: SteamFake = SteamFake.new(TEST_PATH)
	_assert_items(second, [11, 22] as Array[int])
	second.inventory_remove(11)
	var third: SteamFake = SteamFake.new(TEST_PATH)
	_assert_items(third, [22] as Array[int])


func test_missing_wearables_return_not_available_yet() -> void:
	var fake: SteamFake = _fresh_fake()
	var parts: Array[int] = [1, 2]
	var defs: Array[int] = [3]
	for result: Dictionary in [
		fake.request_windfall(),
		fake.mend(4, parts),
		fake.store_prices(),
		fake.buy(defs),
	]:
		assert_false(result["ok"])
		assert_eq(str(result["error"]), SteamService.ERROR_NOT_AVAILABLE_YET)
		assert_true(str(result["message"]).contains("wearables.json"))


func test_fake_has_no_steam_networking() -> void:
	var fake: SteamFake = _fresh_fake()
	for result: Dictionary in [fake.peer_for_host(1001), fake.peer_for_guest(1001)]:
		assert_false(result["ok"])
		assert_eq(str(result["error"]), SteamService.ERROR_NOT_AVAILABLE)
		assert_true(str(result["message"]).contains("ENet"))


func test_lobby_lifecycle_is_local() -> void:
	var fake: SteamFake = _fresh_fake()
	var created: Dictionary = fake.lobby_create(4)
	assert_true(created["ok"])
	var lobby: int = int(created["lobby"])
	assert_gt(lobby, 0)
	assert_true(fake.lobby_invite(lobby, 123)["ok"])
	var joined: Dictionary = fake.lobby_join(lobby)
	assert_true(joined["ok"])
	assert_eq(int(joined["lobby"]), lobby)
	assert_true(fake.lobby_leave(lobby)["ok"])
	assert_false(fake.lobby_join(0)["ok"])


func test_achievements_and_stats_persist() -> void:
	var first: SteamFake = _fresh_fake()
	assert_true(first.achievement("test_achievement")["ok"])
	assert_false(first.achievement("")["ok"])
	assert_eq(int(first.stat_add("shifts", 2)["value"]), 2)
	assert_eq(int(first.stat_add("shifts", 3)["value"]), 5)
	var second: SteamFake = SteamFake.new(TEST_PATH)
	assert_eq(int(second.stat_add("shifts", 0)["value"]), 5)
	assert_true(second.achievement("test_achievement")["ok"])
	assert_false(second.stat_add("", 1)["ok"])


func test_cloud_is_off_and_open_url_stays_offline() -> void:
	var fake: SteamFake = _fresh_fake()
	var cloud: Dictionary = fake.cloud_status()
	assert_true(cloud["ok"])
	assert_false(cloud["account"])
	assert_false(cloud["app"])
	assert_false(cloud["enabled"])
	var opened: Dictionary = fake.open_url("https://example.com")
	assert_true(opened["ok"])
	assert_eq(str(opened["url"]), "https://example.com")
	assert_false(opened["opened"])
	assert_false(fake.open_url("")["ok"])
	var presence: Dictionary = fake.rich_presence("Delivering", 1001)
	assert_true(presence["ok"])
	assert_eq(str(presence["text"]), "Delivering")
	assert_eq(int(presence["lobby"]), 1001)
