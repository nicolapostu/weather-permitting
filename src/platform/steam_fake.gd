class_name SteamFake
extends SteamService
## The stand-in for Steam. It needs no client, app id or network: the inventory,
## achievements and stats it owns live in one JSON file under user://, so they
## survive across instances for tests, development and CI.
##
## Item-granting methods that need content/wearables.json (windfall, mend, store
## prices, buy) answer "not_available_yet" until that file exists. Peers are
## "not_available": the fake has no Steam networking; tests use ENet.

## Where the fake keeps its state when no other path is given.
const DEFAULT_PATH: String = "user://steam_fake.json"
const FILE_VERSION: int = 1
## A SteamID64 in the individual-account range, so code that expects one works.
const FAKE_STEAM_ID: int = 76561197960265729
const FAKE_PERSONA_NAME: String = "Fake Player"
const FIRST_LOBBY_ID: int = 1001

var _path: String = DEFAULT_PATH
var _items: Array[int] = []
var _achievements: Array[String] = []
var _stats: Dictionary = {}
var _lobby: int = 0
var _next_lobby: int = FIRST_LOBBY_ID


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	_load()


func identity() -> Dictionary:
	return SteamService.ok({"id": FAKE_STEAM_ID, "name": FAKE_PERSONA_NAME})


func lobby_create(max_members: int) -> Dictionary:
	if max_members <= 0:
		return SteamService.failed("bad_lobby", "max_members must be positive, got %d." % max_members)
	_lobby = _next_lobby
	_next_lobby += 1
	return SteamService.ok({"lobby": _lobby, "max_members": max_members})


func lobby_join(lobby: int) -> Dictionary:
	if lobby <= 0:
		return SteamService.failed("bad_lobby", "Lobby id must be positive, got %d." % lobby)
	_lobby = lobby
	return SteamService.ok({"lobby": _lobby})


func lobby_invite(lobby: int, steam_id: int) -> Dictionary:
	if lobby <= 0 or steam_id <= 0:
		return SteamService.failed("bad_invite", "Lobby id and Steam id must be positive, got %d and %d." % [lobby, steam_id])
	return SteamService.ok({"lobby": lobby, "invited": steam_id})


func lobby_leave(lobby: int) -> Dictionary:
	if _lobby == lobby:
		_lobby = 0
	return SteamService.ok({"lobby": lobby})


func peer_for_host(_lobby_id: int) -> Dictionary:
	return SteamService.not_available("peer_for_host()", "the fake has no Steam networking; tests and LAN use ENet (ARCHITECTURE 7)")


func peer_for_guest(_lobby_id: int) -> Dictionary:
	return SteamService.not_available("peer_for_guest()", "the fake has no Steam networking; tests and LAN use ENet (ARCHITECTURE 7)")


func inventory_items() -> Dictionary:
	return SteamService.ok({"items": _items_copy()})


func request_windfall() -> Dictionary:
	return SteamService.not_available_yet("request_windfall()")


func mend(_target: int, _parts: Array[int]) -> Dictionary:
	return SteamService.not_available_yet("mend()")


func store_prices() -> Dictionary:
	return SteamService.not_available_yet("store_prices()")


func buy(_defs: Array[int]) -> Dictionary:
	return SteamService.not_available_yet("buy()")


func achievement(id: String) -> Dictionary:
	if id.is_empty():
		return SteamService.failed("bad_achievement", "Achievement id is empty.")
	if id in _achievements:
		return SteamService.ok({"id": id})
	_achievements.append(id)
	if not _save():
		_achievements.pop_back()
		return SteamService.failed("save_failed", "Could not write %s." % _path)
	return SteamService.ok({"id": id})


func stat_add(id: String, n: int) -> Dictionary:
	if id.is_empty():
		return SteamService.failed("bad_stat", "Stat id is empty.")
	var had: bool = _stats.has(id)
	var old: int = int(_stats.get(id, 0))
	var value: int = old + n
	_stats[id] = value
	if not _save():
		if had:
			_stats[id] = old
		else:
			_stats.erase(id)
		return SteamService.failed("save_failed", "Could not write %s." % _path)
	return SteamService.ok({"id": id, "value": value})


func rich_presence(text: String, lobby: int) -> Dictionary:
	return SteamService.ok({"text": text, "lobby": lobby})


func cloud_status() -> Dictionary:
	return SteamService.ok({"account": false, "app": false, "enabled": false})


func open_url(url: String) -> Dictionary:
	if url.is_empty():
		return SteamService.failed("bad_url", "URL is empty.")
	return SteamService.ok({"url": url, "opened": false})


## Adds one owned item to the fake inventory and saves it.
func inventory_add(item_id: int) -> Dictionary:
	if item_id <= 0:
		return SteamService.failed("bad_item", "Item id must be positive, got %d." % item_id)
	_items.append(item_id)
	if not _save():
		_items.pop_back()
		return SteamService.failed("save_failed", "Could not write %s." % _path)
	return SteamService.ok({"items": _items_copy()})


## Removes one copy of an owned item and saves it.
func inventory_remove(item_id: int) -> Dictionary:
	var index: int = _items.find(item_id)
	if index < 0:
		return SteamService.failed("not_owned", "The fake inventory does not own item %d." % item_id)
	_items.remove_at(index)
	if not _save():
		_items.insert(index, item_id)
		return SteamService.failed("save_failed", "Could not write %s." % _path)
	return SteamService.ok({"items": _items_copy()})


func _items_copy() -> Array[int]:
	var copy: Array[int] = []
	copy.assign(_items)
	return copy


func _load() -> void:
	_items.clear()
	_achievements.clear()
	_stats.clear()
	if not FileAccess.file_exists(_path):
		return
	var file: FileAccess = FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary
	var raw_items: Variant = data.get("items", [])
	if raw_items is Array:
		for value: Variant in (raw_items as Array):
			var item_id: int = int(value)
			if item_id > 0:
				_items.append(item_id)
	var raw_achievements: Variant = data.get("achievements", [])
	if raw_achievements is Array:
		for value: Variant in (raw_achievements as Array):
			_achievements.append(str(value))
	var raw_stats: Variant = data.get("stats", {})
	if raw_stats is Dictionary:
		var stat_dict: Dictionary = raw_stats as Dictionary
		for key: Variant in stat_dict.keys():
			_stats[str(key)] = int(stat_dict[key])


func _save() -> bool:
	var data: Dictionary = {
		"version": FILE_VERSION,
		"items": _items,
		"achievements": _achievements,
		"stats": _stats,
	}
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "	"))
	file.close()
	return true
