class_name SteamService
extends RefCounted
## The game's only door to Steam (ARCHITECTURE 9).
##
## SteamLive talks to the Steam client through the GodotSteam 4.24 extension in
## addons/godotsteam. SteamFake keeps what it can in a local file under user://,
## so development, tests and CI never need Steam. Only src/platform may name the
## Steam singleton.
##
## Every method returns a Dictionary with "ok": bool. On success the other keys
## are listed on the method. On failure "error" is a short code and "message"
## says in a sentence what happened.

## A live call the installed GodotSteam extension does not provide, or that the
## fake cannot make at all.
const ERROR_NOT_AVAILABLE: String = "not_available"
## A call whose content (content/wearables.json) is not written yet.
const ERROR_NOT_AVAILABLE_YET: String = "not_available_yet"


## Picks the implementation for this run. --steam=fake forces the fake; otherwise
## SteamLive is tried and the fake takes over when Steam is not running.
## live_factory stands in for SteamLive.try_start() in tests.
static func choose(force_fake: bool, live_factory: Callable = Callable()) -> SteamService:
	if force_fake:
		return SteamFake.new()
	var live: SteamService = null
	if live_factory.is_valid():
		live = live_factory.call() as SteamService
	else:
		live = SteamLive.try_start() as SteamService
	if live == null:
		return SteamFake.new()
	return live


## A successful result carrying extra fields.
static func ok(extra: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"ok": true}
	result.merge(extra)
	return result


## A failed result with a short code and a readable sentence.
static func failed(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}


## A call this implementation cannot make. why says what to use instead.
static func not_available(what: String, why: String) -> Dictionary:
	return failed(ERROR_NOT_AVAILABLE, "%s is not available: %s" % [what, why])


## A call whose content does not exist yet. Do not invent the missing ids.
static func not_available_yet(what: String) -> Dictionary:
	return failed(ERROR_NOT_AVAILABLE_YET, "%s is not available yet: it needs content/wearables.json, which is not written" % what)


## Who is playing: {"id": int, "name": String}.
func identity() -> Dictionary:
	return not_available("identity()", "no implementation")


## Creates a lobby for max_members: {"lobby": int}. Successful lobby_create is
## asynchronous on Steam, so "lobby" is 0 until the id arrives.
func lobby_create(_max_members: int) -> Dictionary:
	return not_available("lobby_create()", "no implementation")


## Joins an existing lobby: {"lobby": int}.
func lobby_join(_lobby: int) -> Dictionary:
	return not_available("lobby_join()", "no implementation")


## Invites steam_id into lobby: {"lobby": int, "invited": int}.
func lobby_invite(_lobby: int, _steam_id: int) -> Dictionary:
	return not_available("lobby_invite()", "no implementation")


## Leaves lobby: {"lobby": int}.
func lobby_leave(_lobby: int) -> Dictionary:
	return not_available("lobby_leave()", "no implementation")


## A MultiplayerPeer hosting lobby: {"peer": MultiplayerPeer, "lobby": int}.
func peer_for_host(_lobby_id: int) -> Dictionary:
	return not_available("peer_for_host()", "no implementation")


## A MultiplayerPeer joining lobby as a guest: {"peer": MultiplayerPeer, "lobby": int}.
func peer_for_guest(_lobby_id: int) -> Dictionary:
	return not_available("peer_for_guest()", "no implementation")


## The item definition ids the player owns: {"items": Array[int]}.
func inventory_items() -> Dictionary:
	return not_available("inventory_items()", "no implementation")


## Asks Steam for a windfall drop: {"result": int, "handle": int} when granted.
func request_windfall() -> Dictionary:
	return not_available_yet("request_windfall()")


## Exchanges parts for the chosen Amber target: {"target": int, "parts": Array[int]}.
func mend(_target: int, _parts: Array[int]) -> Dictionary:
	return not_available_yet("mend()")


## Store prices in the player's currency: {"currency": String, "prices": Dictionary}.
func store_prices() -> Dictionary:
	return not_available_yet("store_prices()")


## Opens Steam's purchase window for the given item definition ids.
func buy(_defs: Array[int]) -> Dictionary:
	return not_available_yet("buy()")


## Unlocks an achievement: {"id": String}.
func achievement(_id: String) -> Dictionary:
	return not_available("achievement()", "no implementation")


## Adds n to an integer stat: {"id": String, "value": int}.
func stat_add(_id: String, _n: int) -> Dictionary:
	return not_available("stat_add()", "no implementation")


## Shows text to friends and groups this player under lobby: {"text": String, "lobby": int}.
func rich_presence(_text: String, _lobby: int) -> Dictionary:
	return not_available("rich_presence()", "no implementation")


## Whether Steam Cloud is on: {"account": bool, "app": bool, "enabled": bool}.
func cloud_status() -> Dictionary:
	return not_available("cloud_status()", "no implementation")


## Opens url in Steam's overlay browser: {"url": String}.
func open_url(_url: String) -> Dictionary:
	return not_available("open_url()", "no implementation")
