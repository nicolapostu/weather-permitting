class_name SteamLive
extends SteamService
## The real Steam client, through the GodotSteam 4.24 GDExtension in
## addons/godotsteam. Every GodotSteam call below was checked against the
## installed extension and godotsteam.com/classes/ (ARCHITECTURE 9).
##
## Phase 3 (lobbies), Phase 5 (stats and achievements) and Phase 7 (items) test
## these paths against a real client. The item methods return
## "not_available_yet" until content/wearables.json defines the ids they need.

## SpaceWar's App ID. Fine for lobbies, relays and voice until the game has its
## own; items, stats and achievements need that own App ID (ARCHITECTURE 9).
const APP_ID: int = 480
## The two Steam rich presence keys this game sets; "" as a value clears a key.
const RICH_PRESENCE_STATUS: String = "status"
const RICH_PRESENCE_GROUP: String = "steam_player_group"


## Starts Steam through GodotSteam and returns a live service, or null when
## Steam is not running or refuses to start. Never waits on a dialog.
static func try_start() -> SteamLive:
	if not Steam.isSteamRunning():
		return null
	var started: Dictionary = Steam.steamInitEx(APP_ID, true)
	var status: int = int(started.get("status", -1))
	if status != Steam.STEAM_API_INIT_RESULT_OK:
		push_warning("steam: init failed with status %d: %s" % [status, str(started.get("verbal", ""))])
		return null
	return SteamLive.new()


## Steam.getSteamID() and Steam.getPersonaName(): {"id": int, "name": String}.
func identity() -> Dictionary:
	var steam_id: int = Steam.getSteamID()
	if steam_id == 0:
		return SteamService.failed("no_identity", "Steam.getSteamID returned 0.")
	return SteamService.ok({"id": steam_id, "name": Steam.getPersonaName()})


## Steam.createLobby(lobby_type, max_members) is asynchronous: "lobby" is 0
## here, and the id arrives with Steam's lobby_created(connect, lobby_id) signal.
func lobby_create(max_members: int) -> Dictionary:
	if max_members <= 0:
		return SteamService.failed("bad_lobby", "max_members must be positive, got %d." % max_members)
	Steam.createLobby(Steam.LOBBY_TYPE_FRIENDS_ONLY, max_members)
	return SteamService.ok({"lobby": 0})


## Steam.joinLobby(lobby). The answer arrives with Steam's lobby_joined signal.
func lobby_join(lobby: int) -> Dictionary:
	if lobby <= 0:
		return SteamService.failed("bad_lobby", "Lobby id must be positive, got %d." % lobby)
	Steam.joinLobby(lobby)
	return SteamService.ok({"lobby": lobby})


## Steam.inviteUserToLobby(lobby, steam_id).
func lobby_invite(lobby: int, steam_id: int) -> Dictionary:
	if not Steam.inviteUserToLobby(lobby, steam_id):
		return SteamService.failed("invite_failed", "Steam.inviteUserToLobby refused lobby %d for %d." % [lobby, steam_id])
	return SteamService.ok({"lobby": lobby, "invited": steam_id})


## Steam.leaveLobby(lobby).
func lobby_leave(lobby: int) -> Dictionary:
	Steam.leaveLobby(lobby)
	return SteamService.ok({"lobby": lobby})


## SteamMultiplayerPeer.host_with_lobby(lobby), which returns an Error.
func peer_for_host(lobby: int) -> Dictionary:
	var peer: SteamMultiplayerPeer = SteamMultiplayerPeer.new()
	var err: int = peer.host_with_lobby(lobby)
	if err != OK:
		return SteamService.failed("peer", "SteamMultiplayerPeer.host_with_lobby returned error %d." % err)
	return SteamService.ok({"peer": peer, "lobby": lobby})


## SteamMultiplayerPeer.connect_to_lobby(lobby), which returns an Error.
func peer_for_guest(lobby: int) -> Dictionary:
	var peer: SteamMultiplayerPeer = SteamMultiplayerPeer.new()
	var err: int = peer.connect_to_lobby(lobby)
	if err != OK:
		return SteamService.failed("peer", "SteamMultiplayerPeer.connect_to_lobby returned error %d." % err)
	return SteamService.ok({"peer": peer, "lobby": lobby})


## Steam.getAllItems() returns a handle; Steam.getResultItems(handle) lists each
## owned item as a flat row {item_id, item_definition, flags, quantity}.
## destroyResult is called on the handle before returning, success or not.
func inventory_items() -> Dictionary:
	var handle: int = Steam.getAllItems()
	if handle == 0:
		return SteamService.failed("inventory_handle", "Steam.getAllItems returned no inventory handle.")
	var rows: Array = Steam.getResultItems(handle)
	Steam.destroyResult(handle)
	return SteamService.ok({"items": owned_definitions(rows)})


## The item definition ids in getResultItems rows, in order, skipping rows that
## carry none. Rows are flat in 4.24 (ARCHITECTURE 9).
static func owned_definitions(rows: Array) -> Array[int]:
	var items: Array[int] = []
	for row: Dictionary in rows:
		var definition: int = int(row.get("item_definition", 0))
		if definition > 0:
			items.append(definition)
	return items


## Not available yet: Steam.triggerItemDrop takes the windfall item definition
## from content/wearables.json, which is not written. Phase 7 adds it, reading
## the handle from Steam's inventory_result_ready(result, handle) signal and
## ending with destroyResult(handle).
func request_windfall() -> Dictionary:
	return SteamService.not_available_yet("request_windfall()")


## Not available yet: Steam.exchangeItems(output_items, output_quantity,
## input_items, input_quantity) is confirmed, but the recipe and the eight
## Yellow ids come from content/wearables.json. Phase 7 adds it and calls
## destroyResult on the returned handle.
func mend(_target: int, _parts: Array[int]) -> Dictionary:
	return SteamService.not_available_yet("mend()")


## Not available yet: Steam.requestPrices() and Steam.getItemsWithPrices() are
## confirmed, but which definitions are sold comes from content/wearables.json.
func store_prices() -> Dictionary:
	return SteamService.not_available_yet("store_prices()")


## Not available yet: Steam.startPurchase(items, quantity) is confirmed, but the
## store's item definition ids come from content/wearables.json.
func buy(_defs: Array[int]) -> Dictionary:
	return SteamService.not_available_yet("buy()")


## Steam.setAchievement(id) then Steam.storeStats().
func achievement(id: String) -> Dictionary:
	if id.is_empty():
		return SteamService.failed("bad_achievement", "Achievement id is empty.")
	if not Steam.setAchievement(id):
		return SteamService.failed("achievement", "Steam.setAchievement failed for '%s'." % id)
	if not Steam.storeStats():
		return SteamService.failed("store_stats", "Steam.storeStats failed after unlocking '%s'." % id)
	return SteamService.ok({"id": id})


## getStatInt + setStatInt + storeStats: the installed 4.24 extension has no
## add-stat call, and setStatInt sets an absolute value.
func stat_add(id: String, n: int) -> Dictionary:
	if id.is_empty():
		return SteamService.failed("bad_stat", "Stat id is empty.")
	var value: int = Steam.getStatInt(id) + n
	if not Steam.setStatInt(id, value):
		return SteamService.failed("set_stat", "Steam.setStatInt failed for '%s'." % id)
	if not Steam.storeStats():
		return SteamService.failed("store_stats", "Steam.storeStats failed after setting '%s'." % id)
	return SteamService.ok({"id": id, "value": value})


## setRichPresence("status", text) and setRichPresence("steam_player_group", lobby).
## An empty value clears the group key when the player is not in a lobby.
func rich_presence(text: String, lobby: int) -> Dictionary:
	if not Steam.setRichPresence(RICH_PRESENCE_STATUS, text):
		return SteamService.failed("rich_presence", "Steam.setRichPresence failed for \"%s\"." % RICH_PRESENCE_STATUS)
	var group: String = "" if lobby == 0 else str(lobby)
	if not Steam.setRichPresence(RICH_PRESENCE_GROUP, group):
		return SteamService.failed("rich_presence", "Steam.setRichPresence failed for \"%s\"." % RICH_PRESENCE_GROUP)
	return SteamService.ok({"text": text, "lobby": lobby})


## Steam.isCloudEnabledForAccount() and Steam.isCloudEnabledForApp().
func cloud_status() -> Dictionary:
	var account: bool = Steam.isCloudEnabledForAccount()
	var app: bool = Steam.isCloudEnabledForApp()
	return SteamService.ok({"account": account, "app": app, "enabled": account and app})


## Steam.activateGameOverlayToWebPage(url) opens the URL in Steam's browser.
func open_url(url: String) -> Dictionary:
	if url.is_empty():
		return SteamService.failed("bad_url", "URL is empty.")
	Steam.activateGameOverlayToWebPage(url)
	return SteamService.ok({"url": url})
