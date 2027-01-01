# Decisions

Newest at the bottom. One line on what, one on why. "Report" is the market report this game was designed from.

| # | Decision | Why | Differs from the report? |
|---|---|---|---|
| 1 | Co-op job game with a persistent business, $9.99, free demo, cosmetics only | the report's recommendation; nothing found while designing argues against it | no |
| 2 | Godot 4.8, GDScript, GodotSteam | as the report says, and for one more reason: scenes are text and the engine runs without a window, so Claude Code can build, run, test and photograph its own work | no |
| 3 | GodotSteam as a GDExtension, not its custom editor builds | keeps the stock engine and templates; GodotSteam's own 4.8 builds were still being staggered out | refines it |
| 4 | The cargo can hear you | proximity voice is where this genre's comedy comes from. The report does not mention it. Loudness is measured locally so it works on Discord too | adds to it |
| 5 | Third person | the cargo is above your head, and you should see the umbrella you chose | not covered |
| 6 | No crate and no key; a windfall is granted already resolved | without a server the game cannot grant a chosen key, and a tradable crate can be bought, which makes it a paid random item | yes, section 7 |
| 7 | Mending gives an item you choose | buying commons to roll a random rare is a gamble by another route | yes, section 7 |
| 8 | Store and permit items are untradable at launch | limits card fraud; easy to relax later, painful to tighten | yes, sections 1 and 7 |
| 9 | No server; Steam's playtime rules are the only limit on farming | the report asks for both "verified by your server" and "no backend" | picks one |
| 10 | Workshop carries gameplay packs, never wearables | free skins would undercut the ones that fund updates | narrows it |
| 11 | October 2027 Next Fest | February 2027 was cancelled, and June comes before the persistent layer exists | yes, section 10 |
| 12 | Items are built after the 30-day gate, content before it | the playtest needs five weeks to answer, and content is useful whatever it says | reorders it |
| 13 | Stray storms from week one | the best thing in the game should not wait for the fourth permit | not covered |
| 14 | Steam's item calls (windfall, mend, store prices, buy) answer "not available yet" until `content/wearables.json` exists | the ids they take are content, and inventing them now would break "ids never change once shipped" | not covered |
| 15 | `tools/check.sh` fails a test step when that step's own log holds `SCRIPT ERROR: `; a test that starts a Godot child and keeps its output must assert on that output itself | a runner can only read the log it writes, and `Log` is not yet safe when several processes write it (fix with P3.1) | not covered |
| 16 | In an exported build the strings come from the imported translation: `Content.text(key)` and `Content.has_text(key)` answer, `Content.strings` stays empty | Godot does not ship an imported source file and an include filter cannot add it, so code that lists text must go through the keys, never walk `strings` | not covered |
| 17 | The design-number scanner guards the distinctive DESIGN values only (pay, lifts, rain held, mood thresholds and band edges, shift length, plot shares, shop prices, the hearing baseline) | small numbers DESIGN also uses (a 4 m/s walk, a shout heard at 8 m) are ordinary code as well; a scanner that matched them would fail good code, so each rule's own tests prove they came from `Content` | not covered |
| 18 | DESIGN numbers that are not in `content/` yet are added by the task that first needs them (the ground's size and step rate, permit weeks, Form 1 counts, blend effect amounts) | content grows with the rules that use it instead of one task guessing for all of them | not covered |
| 19 | A test may read `Time.get_ticks_usec()` to print how long something took; nothing else under `src/sim` or `tests/unit` may name `Time` | P1.2's contract asks for the cost of a ground step in the test log, and only a clock can measure it | not covered |
| 20 | `GroundGrid` takes one integer height per cell (higher is higher ground, the unit is the caller's), runs water to the lowest of the four side neighbours when it is strictly lower, and steps cells lowest first with ties by index | ARCHITECTURE 4 says "lowest neighbour" and leaves the rest open; flat ground therefore never drains, so the street of P2.1 needs a gradient | not covered |
| 21 | The seed sets only the per-cell drying phases, drawn once when the grid is made; `step(tick)` itself has no randomness, and callers pass a steady tick count | the same seed then gives the same state on every machine, and a shift can be replayed step by step | not covered |
| 22 | `take_delta()` reports every cell that changed since the last call (rain, direct writes and the step) with absolute values; `apply_delta()` writes them and does not advance that baseline or check the delta | applying deltas to an old copy then gives the new state whatever changed the grid; a guest only applies, so P3.5 must check what arrives over the network and split a delta at 400 cells | not covered |
| 23 | Ground state read order is snow, then ice, then puddle, then dry; a cell is ice only when it is wet enough and cold enough, and damp ground takes the dry row | DESIGN 6's table has one row per ground state and does not order them; the ticket word Dry (ARCHITECTURE 4, no dampness) is not the table's DRY row | not covered |
| 24 | Breeze on snow moves it to the grid's `down` neighbour, the only direction `GroundGrid` has; flat ground does not drift | DESIGN 6 says downwind, and wind arrives with P2.6 | not covered |
| 25 | Fog wets dry ground up to the puddle line and never past it; Drizzle is the only thing that crosses it | DESIGN 6 says fog damps slowly where Drizzle damps, then a puddle; uncapped, fog made a puddle after about 111 s | not covered |
| 26 | Sun and lightning on ice thaw or crack it by raising the cell to `ice_temp + 1`: a frozen puddle becomes a puddle, thin ice becomes wet ground | the table gives no amount | not covered |
| 27 | Water that steam and Breeze take off the grid is counted in `GroundGrid.evaporated`; puddle liveness lives in `Reactions` and is not in the grid or its deltas | the grid's conservation test needs every drop accounted for, and P3.5 must send liveness separately | not covered |
| 28 | Reaction amounts are per grid step at `ground.step_hz`; an unknown element id does nothing; lightning is the element id `thunder`; the table rows are code in `src/sim/reactions.gd` | a row is a rule, not a number, so only the amounts live in `content/tuning.json` | not covered |
