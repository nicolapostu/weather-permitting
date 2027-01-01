# Architecture

How the game is built. Read the section a task points to, not the whole file. **Tested** means it ran on Godot 4.8 in a Linux sandbox with the code in `spikes/`. Everything else is design.

## 1. Stack

| Part | Choice | Notes |
|---|---|---|
| Engine | Godot 4.8 stable, standard build (not .NET) | pinned in `tools/godot-version.txt`; stock editor and export templates |
| Language | GDScript, statically typed | untyped declarations are compile errors in this project |
| Physics | Jolt, 60 ticks per second, physics interpolation on | |
| Renderer | Mobile | precompiles shader pipelines, which avoids most first-use stutter; falls back to Compatibility where Vulkan is missing |
| Steam | GodotSteam 4.24 **GDExtension**, for Godot 4.4 and later, Steamworks SDK 1.65 | `godotsteam-4.24-gdextension-plugin-4.4.zip`, tag `v4.24-gde`, on codeberg.org/godotsteam/godotsteam |
| Tests | GUT 9.7.1, in `addons/gut` | run only through `tools/check.sh` |

Use the GDExtension, not GodotSteam's own editor builds: it keeps the stock engine, stock templates and CI. It was **not** available in the sandbox, so `P0.3` proves it on your machine first.

## 2. Layers

```
src/sim/       rules. RefCounted only: no nodes, no scene tree, no clocks, no global randomness
src/data/      loads content/*.json into typed definitions
src/net/       transports, session, snapshots, interpolation
src/platform/  SteamService with SteamLive and SteamFake
src/game/      nodes that show and drive the sim: town, player, cloud, rope, umbrella
src/ui/        reads view data, sends intents, holds no rules
src/boot/      picks a run mode and wires the above together
content/       weather, tickets, addresses, upgrades, permits, wearables, strings, tuning
```

Dependencies point one way: `ui` and `game` may use `sim`, `data`, `net` and `platform`. `sim` uses nothing but `data`. If a rule needs a node to be tested, it is in the wrong layer.

## 3. Core classes

| Class | Layer | Job |
|---|---|---|
| `GroundGrid` | sim | wet, temperature, snow per cell; runoff; deltas |
| `Reactions` | sim | the table in DESIGN 6, as data and one function |
| `CloudModel` | sim | size, element, volume, mood, when it goes off |
| `LoudnessTracker` | sim | turns mic levels into "shouting", "soft" or "normal" per player |
| `TicketBook` | sim | makes, tracks and scores tickets |
| `ShiftModel` | sim | clock, phases, pay, fines, results |
| `Company` | sim | everything saved; purchases; migrations |
| `CloudBody`, `Rope` | game | Jolt body and spring forces around a `CloudModel` |
| `PlayerBody` | game | movement, external pull, umbrella |
| `Session` | net | who is here, what phase, who owns what |
| `SteamService` | platform | the only file pair that may touch the `Steam` singleton |

## 4. Ground simulation

96 by 96 cells of 1 m, stepped 5 times a second by the host only. Integer arithmetic, no floats, no dictionaries in the step.

- `wet` 0 to 255, `temp` −100 to 100, `snow` 0 to 255, each a packed array.
- `down[i]` is the lowest neighbour, or −1. Built once from the terrain.
- Step cells **lowest first**, so water moves one cell per step whatever the map.
- Only cells with something in them are stepped.

```
if wet > 120 and temp > -40 and down >= 0:
    move = min(((wet - 120) >> 1) + 4, 255 - wet[down])
if snow > 0 and temp > 0 and wet < 255: snow -= 1; wet += 1
if wet > 0 and temp >= 0, 1 step in 16: wet -= 1
if temp != 0, 1 step in 8:           temp moves 1 toward 0
```

| State | Rule |
|---|---|
| Damp | wet ≥ 40 |
| Soaked (tickets) | wet ≥ 100 |
| Puddle | wet > 120 |
| Ice | wet ≥ 60 and temp ≤ −40 |
| Snow | snow ≥ 60 |
| Dry (tickets) | wet < 40 and snow < 20 |

**Output (tune), per cell per second under the cloud:** Drizzle 20, 30, 40 wet for S, M, L over a radius of 1.2, 1.8, 2.5 m. An M cloud holds a little over twice what a 45-cell plot needs; an S cloud cannot do it alone.

**Tested** (`spikes/ground_grid_bench.gd`, 2.3 GHz Xeon): 0.6 ms a step with one soaked patch, 3 to 4 ms with every cell active. A large storm's runoff reached 17 m below it in 20 s. Identical runs match exactly. Spread a heavy step over several frames if it ever shows up in a profile.

Fog is not in the grid. It is a short list of circles with a radius and density that drift with the wind; coverage is the share of plot cells inside one.

**Showing it.** The grid is one 96 by 96 RGB texture (wet, temperature, snow) updated at 5 Hz and read by a single ground shader: `spikes/look/ground.gdshader`.

## 5. Clouds and ropes

A cloud is a `RigidBody3D` with gravity off, rotation locked and sleep off. Every physics tick, on the host:

```
lift   = up * LIFT * clamp(7 - height_above_ground, 0, 1)
drag   = -(velocity - wind) * DRAG
rope   = for each handler beyond REST: max(0, K * (dist - REST) - C * closing_speed) / handlers
```

The handler feels the equal and opposite pull as an acceleration on their own body, divided by 70 kg.

| | Mass kg | Lift N | K N/m | C N·s/m | Drag N·s/m |
|---|---|---|---|---|---|
| S | 6 | 120 | 90 | 18 | 9 |
| M | 14 | 320 | 200 | 40 | 20 |
| L | 30 | 820 | 420 | 90 | 42 |

Rest length 1.5 m, hand height 1.2 m. **(tune)**

**Tested** (`spikes/cloud_leash_probe.gd`): S and M stay with one walking handler, trailing about 1 m. L lifts a lone handler off the ground 96% of the time, up to about 3 m, and keeps two or more on their feet. Clouds settle within about 3 s of stopping. The same holds with 150 ms of delay each way on both the hand position and the pull, except that a lone handler hanging from an L never stops bobbing. That is the joke working, not a bug.

## 6. Hearing

Godot 4.8 reads the microphone directly. No audio bus, no Steam:

```gdscript
AudioServer.set_input_device_active(true)            # returns an Error; handle "no microphone"
var frames: PackedVector2Array = AudioServer.get_input_frames(AudioServer.get_input_frames_available())
```

`audio/driver/enable_input` is already on in `project.godot`. Every 50 ms, on each player's own machine:

1. Level in dBFS from the RMS of the frames.
2. Voiced if it is more than 8 dB above a slow noise floor.
3. Personal baseline: running median of voiced levels over the last 20 s, starting at −26 dBFS.
4. Relative level = level − baseline. Shouting is +9 dB or more. Soft talk is −12 to −4 dB.

Send the relative level as **one byte** inside the normal player packet. The host applies distance and mood (DESIGN 4). Audio itself goes nowhere unless voice chat is on.

**Scripted teams** for tuning and for `P1.4`. Levels are relative to the speaker's own baseline, and vary around these by 5 dB (3 dB in a burst). Bumps are 1 to 4.5 m/s.

| Team | Talks | Usual level | Sudden bursts | Bumps | Yelps when bumped |
|---|---|---|---|---|---|
| Careful | 25% of the time | −3 dB | every 200 s, +12 dB, 0.8 s | every 33 s | 10% |
| Ordinary | 45% | 0 dB | every 50 s, +15 dB, 1.2 s | every 18 s | 40% |
| Chaotic | 70% | +2 dB | every 20 s, +18 dB, 1.6 s | every 11 s | 70% |

Simulated over 4,000 hauls of 45 s each, they set off a Drizzle cloud 0%, 12% and 90% of the time, and a Thunder cloud 1%, 40% and 97% (`spikes/balance/mood.py`). These teams are invented. Gate A and Gate B replace them with real ones.

Feed `LoudnessTracker` levels, not frames, so it is testable with made-up numbers. Show a live meter and the shouting line in settings: players need to trust it.

## 7. Networking

One player hosts. **The host owns the world. Each player owns their own body.** There is no PvP, so movement needs no prediction, rollback or cheat checks, and it always feels local. Clouds lag slightly for guests, and the springy rope hides it.

Transports sit behind one factory that returns a `MultiplayerPeer`: `ENetMultiplayerPeer` for tests and LAN, `SteamMultiplayerPeer` for release. Game code never knows which.

| Message | From, to | Rate | Mode, channel | Size |
|---|---|---|---|---|
| Player state: tick, position in cm, yaw, pitch, flags, loudness | owner, everyone | 20 Hz | unreliable ordered, 1 | 14 bytes |
| World snapshot: clouds, awake props, rope pulls | host, everyone | 20 Hz | unreliable ordered, 2 | about 14 bytes a cloud |
| Ground delta: changed cells | host, everyone | 5 Hz | reliable, 3 | 5 bytes a cell, 400 cells at most, rest next time |
| Events: ticket, goes off, strike, pay, phase | host, everyone | as needed | reliable, 4 | small |
| Intents: grab, moor, pat, brew, buy, ready | player, host | as needed | reliable, 4 | small |
| Voice | speaker, everyone else | as captured | unreliable, 5 | Steam's compressed audio |

- Show other bodies 100 ms in the past and interpolate. Never extrapolate more than 100 ms.
- The host checks every intent: right phase, in reach, affordable. Ignore bad ones, log them, never crash.
- Joining: compare protocol version and a hash of `content/`, then send the full state (ground compressed) before the first snapshot counts.
- A player drops out: their ropes drop, their umbrella stays where it fell. The host drops out: the shift ends and everyone is paid for finished tickets. No host migration.

**Tested** (`tools/net_probe.sh`): one host and three clients as separate processes, 12 clouds at 20 Hz plus 150 changed cells at 5 Hz, came to 5 KB/s per client, and all four ended with identical ground. Target for the real thing, without voice: under 30 KB/s per guest.

## 8. Voice chat

Steam captures, compresses and decompresses. We move the bytes and play them in 3D.

| Step | GodotSteam call |
|---|---|
| Start, stop | `startVoiceRecording()`, `stopVoiceRecording()` |
| Each frame | `getAvailableVoice()` then `getVoice(8192)`, which returns `result`, `written`, `buffer` |
| On arrival | `decompressVoice(bytes, rate)`, which returns `result`, `size`, `uncompressed`: 16-bit mono PCM |
| Play | `AudioStreamGenerator` on an `AudioStreamPlayer3D` at the speaker's head, 60 to 100 ms buffer |

Keep calling `getVoice` after stopping until it reports that recording has ended. Muting someone is local. Push to talk is an option, open mic the default. Voice chat and hearing (section 6) are separate switches.

## 9. Steam service

Only `src/platform/` may name the `Steam` singleton. `SteamFake` must run the entire game, including items, from a local file, so that development, tests and CI never need Steam.

```
identity()  lobby_create/join/invite/leave   peer_for_host(lobby)/peer_for_guest(lobby)
inventory_items()  request_windfall()  mend(target, parts)  store_prices()  buy(defs)
achievement(id)  stat_add(id, n)  rich_presence(text, lobby)  cloud_status()  open_url(url)
```

Checked against the installed GodotSteam 4.24 GDExtension on 1 January 2027 (`P0.3`, its ClassDB metadata, the v4.24-gde source and godotsteam.com/classes/). The extension registers the singleton `Steam` and the class `SteamMultiplayerPeer` (extends `MultiplayerPeerExtension`); the docs page called MultiplayerPeer is that class.

- Peer: `host_with_lobby(lobby_id) -> Error`, `connect_to_lobby(lobby_id) -> Error`, `create_host(virtual_port = 0) -> Error`, `create_client(steam_id, virtual_port = 0) -> Error`. The argument is `virtual_port`, not `port`.
- Inventory: `getAllItems() -> handle`, `getResultItems(this_inventory_handle = 0) -> Array` of flat rows `{item_id, item_definition, flags, quantity}`, `destroyResult(this_inventory_handle = 0)`, `triggerItemDrop(definition) -> handle`, `exchangeItems(output_items, output_quantity, input_items, input_quantity) -> handle`, `addPromoItem(item) -> handle`, `requestPrices()`, `getItemsWithPrices() -> Array` of flat rows `{item, price, base_price}`, `startPurchase(items, quantity)`, `serializeResult(this_inventory_handle = 0) -> PackedByteArray`, `deserializeResult(buffer) -> handle`, `checkResultSteamID(steam_id_expected, this_inventory_handle = 0) -> bool`. The rows are flat in the installed 4.24 extension: godotsteam.com/classes still shows them wrapped in `item_info` and `price_group`, which the extension does not do.
- Inventory signals: `inventory_result_ready(result, inventory_handle)`, `inventory_full_update(inventory_handle)`, `inventory_request_prices_result(result, currency)`, `inventory_start_purchase_result(result, order_id, transaction_id)`.
- Boot, identity and lobbies: `steamInitEx(app_id = 0, embed_callbacks = false) -> {status, verbal}`, `isSteamRunning() -> bool`, `getSteamID() -> int`, `getPersonaName() -> String`, `createLobby(lobby_type, max_members)`, `joinLobby(steam_lobby_id)`, `inviteUserToLobby(steam_lobby_id, steam_id_invitee) -> bool`, `leaveLobby(steam_lobby_id)`; signals `lobby_created(connect, lobby_id)`, `lobby_joined(lobby, permissions, locked, response)`.
- No `addStatInt` and no `activateAchievement` in 4.24: `stat_add` is `getStatInt` + `setStatInt` + `storeStats`; `achievement` is `setAchievement` + `storeStats`. Presence, cloud and URLs: `setRichPresence(key, value) -> bool` (keys `status` and `steam_player_group`), `isCloudEnabledForAccount() -> bool`, `isCloudEnabledForApp() -> bool`, `activateGameOverlayToWebPage(url, webpage_mode = 0)`.

Signatures shift between releases, so check the installed extension or godotsteam.com/classes/ before calling anything and do not write these from memory.

App ID 480 is fine for lobbies, relays and voice. Items, stats and achievements need your own App ID.

## 10. Saves

`user://company.json`, schema version inside. Write to a temporary file, flush, rename over the old one, keep three older copies. On load, try the newest readable copy and tell the player if it was not the first. Migrations are small functions from version n to n+1, each with a sample file in `tests/fixtures/`. Steam Auto-Cloud syncs the folder. Saves are not protected against editing: nothing in them is worth money, because everything that is lives on Steam.

## 11. Content files

JSON in `content/`, validated at load and in tests. A bad file names the file, the entry and the field, and stops the game in development builds.

`weather.json`, `blends.json`, `tickets.json`, `addresses.json`, `upgrades.json`, `permits.json`, `wearables.json`, `tuning.json`, `strings/en.csv`. Ids are lower-case words and never change once shipped. Every player-facing string is a key in `strings/`, including ticket lines and item tags.

## 12. Budgets

Targets, to be measured at the gates. Steam Deck at 1280 by 800 is the reference machine.

| | Normal play | Worst case: 4 players, 12 clouds, all weather |
|---|---|---|
| Frame time on Deck | 16.6 ms (60 fps) | never above 33 ms (30 fps) |
| Draw calls | 500 | 900 |
| Visible triangles | 150,000 | 300,000 |
| Awake physics bodies | 15 | 40 |
| Memory | 1.0 GB | 1.3 GB |
| Download | | 400 MB. An empty export is 73 MB on Linux, 100 MB on Windows (**tested**) |

Transparent overdraw is the likely trap: rain, fog and clouds stack up. Pool particles, cap them per cloud, and keep clouds opaque.

## 13. What to test, and where

| Folder | For | Rule of thumb |
|---|---|---|
| `tests/unit` | everything in `src/sim` and `src/data` | written first; no scene tree |
| `tests/scene` | bodies, forces, input, UI flows | headless, synthetic input, numbers with tolerances |
| `tests/net` | anything two machines must agree on | real processes through `LaggyTransport`; 100 ms each way, 2% loss, fixed seed |
| `tools/shot.sh` | anything visible | render it, open the PNG, compare with the spec |
| Developer | fun, feel, Deck, real Steam | at gates only |

Balance is tested too: prices, odds and mood have tests that fail when a change pushes them out of the range written in DESIGN.

## 14. Not proven yet

- GodotSteam 4.24 GDExtension loading in Godot 4.8, and behaving when Steam is not running (`P0.3`).
- The microphone API with real microphones and noisy rooms (`P2.7`). Here it only ran without an audio device, where it fails politely.
- Frame times on a real Deck (`GATE A` onward).
- Whether Steam's inventory service behaves as its documentation describes (`P7.4`).
