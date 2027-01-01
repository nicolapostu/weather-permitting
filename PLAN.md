# Build plan

## Now

- **Phase:** 2
- **Next task:** P2.2
- **Built ahead of order:** P2.3 and P2.4 are merged and ticked; P2.1 is merged unticked because its shot clause needs the developer; P2.2 is built and merges next, also unticked; P2.5 is built and in review; P2.9 is being built
- **Last green check:** `bash tools/check.sh` printed `check: OK` on 1 January 2027 (Windows, Godot 4.8.stable.official.6b1d9928d) with P2.1 merged in 62 s while the P2.5 and P2.9 builds ran Godot beside it: lint 87 files, unit 306 tests, scene 42 tests, net_probe OK, balance OK
- **Waiting on the developer:** `GODOT_BIN` set in your shell (`D:/PATH_Programs/Godot_v4.8-stable_win64_console.exe`), the rest of January in docs/YOUR_TASKS.md, and when the screenshot windows for P2.1 and P2.2 may open

## How to work this plan

- One task at a time, in order, with `/next`. Each is sized for one session: build it, prove it, tick it, commit it, update **Now**.
- **Done when** is the contract. Every line needs evidence you produced: a test name, a number, a picture you opened. Write one line of evidence under the task when you tick it.
- **GATE** lines belong to the developer. Prepare one with `/gate`, then stop. Never tick a gate. Do not start the next phase while one is open, except where this file says so.
- Numbers marked (tune) in the docs live in `content/`. Change them there and say why in `docs/DECISIONS.md`.
- If a task is bigger than it looked, split it here and carry on with the first half.
- A task may only use what earlier tasks built. If it needs something later, the plan is wrong: say so.

| Phase | Ends when | Target |
|---|---|---|
| 0 Toolchain | one command says whether the project is healthy | January 2027 |
| 1 Rules without a screen | 200 shifts can be played on paper | January |
| 2 Is one cloud fun? | **Gate A:** you want another go, alone | 31 January |
| 3 Together | **Gate B:** four friends laugh, over the internet | 28 February |
| 4 A slice that looks finished | **Gate C:** strangers understand it unaided | 18 April |
| 5 Reasons to come back | the Steam Playtest opens | 1 June |
| 6 The rest of the town | **Gate D:** enough of them are still here after 30 days | 9 July |
| 7 Things to wear | **Gate E:** items work between two real accounts | 22 August |
| 8 Demo and Next Fest | **Gate F:** the demo is submitted | 20 September |
| 9 Launch and first season | **Gate G:** you press the button | November |

Dates follow the market report's twelve-month outline and Steam's calendar. They are there to cut scope against (DESIGN 14), not to predict how long building takes.

---

## Phase 0: Toolchain

The kit already contains a working project skeleton, a test runner, a screenshot tool and the spikes. This phase proves them on the developer's machine and adds what needs accounts or a network.

- [x] **P0.1 Prove the kit here.** Run the checks, render the look target, export a build.
  - Done when: `bash tools/check.sh` ends in `check: OK`; `bash tools/shot.sh res://spikes/look/look_target.tscn reports/look.png` gives a picture you have opened and that matches `docs/look-target.png`; `bash tools/build.sh all` writes both builds, and the one this machine can run exits 0 when run with `--headless -- --smoke`.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `bash tools/check.sh` printed `check: OK` in 18 s (lint 14 files, unit 2 tests, net_probe 3 clients at 160/160 snapshots with ground matching host); `reports/look.png` opened and compared with `docs/look-target.png` (1280x800, mean difference 0.096 of 255, 38 of 1,024,000 pixels over 8); `bash tools/build.sh all` wrote `build/windows` (100M) and `build/linux` (73M); `build/windows/WeatherPermitting.exe --headless -- --smoke` printed `boot: Weather Permitting 0.0.1 on Godot 4.8-stable (official)` and exited 0.
- [x] **P0.2 Repository and CI.** First commit, then a GitHub Actions workflow on Ubuntu that installs the Godot version named in `tools/godot-version.txt`, `xvfb` and `mesa-vulkan-drivers`, runs `tools/check.sh`, renders one screenshot and uploads `reports/`.
  - Done when: CI is green on `main`, and red on a throwaway branch with one broken test. Ask before pushing.
  - Evidence (1 January 2027): workflow `.github/workflows/ci.yml`; green on `main` at `bae017c` (run 53175365606, seven steps, 65 s, https://github.com/nicolapostu/weather-permitting/actions/runs/53175365606); red on `ci/throwaway-broken-test` at `c5af1fd` with one broken test (run 53175618175, step "Check" failed and the screenshot step was skipped, https://github.com/nicolapostu/weather-permitting/actions/runs/53175618175); the same broken test fails locally (`check: FAILED at unit`, `["4.8"] expected to equal ["4.7"]`, exit 1).
- [x] **P0.3 Steam plugin and the fake.** Install the GodotSteam 4.24 GDExtension in `addons/godotsteam`, then deny edits there in `.claude/settings.json`, as for GUT. Write `SteamService` with `SteamLive` and `SteamFake` (ARCHITECTURE 9). Choose at boot; `--steam=fake` forces the fake.
  - Done when: with Steam closed, `--smoke` exits 0 and logs `steam: fake`; unit tests cover the fake's identity and inventory; the class name and the calls listed in ARCHITECTURE 9 are confirmed against the installed plugin and corrected there if wrong; the developer confirms that with Steam running and App ID 480 the log shows their persona name.
  - Evidence (1 January 2027): with Steam closed, `godot --headless --path . -- --smoke` printed `steam: fake` and exited 0 (also with `--steam=fake`, and from the exported Windows build); `tests/unit/test_steam_fake.gd` (11 tests) covers the fake's identity and inventory and `tests/unit/test_steam_service.gd` (6 tests) the choice of service, the flat 4.24 inventory rows and the rule that only `src/platform` names `Steam`; full check `lint: 19 files checked, 0 failed`, `unit: 19 tests in 3 of 3 files`, `net_probe: OK`, `check: OK`; ARCHITECTURE 9 was checked against the installed extension (ClassDB, the v4.24-gde source and the binaries) and corrected: `SteamMultiplayerPeer`, `virtual_port`, `steamInitEx(app_id, embed_callbacks)`, flat `getResultItems` and `getItemsWithPrices` rows, no `addStatInt` or `activateAchievement`; with Steam running and App ID 480 the log showed `steam: live Spectr`, and the developer confirmed that is their persona name.
- [x] **P0.4 Logs that tell the truth.** A `Log` helper with levels and a category, a rotating file in `user://logs`, and a counter of script errors that tests can read.
  - Done when: a scene or network test fails if any script error is logged during it, proved by a test that causes one on purpose.
  - Evidence (1 January 2027): `src/log/log.gd` writes `2027-01-01T12:00:00 [WARN] [unit_format] hello 123` to the console and to `user://logs/game.log`, which rotates to `game.1.log` to `game.3.log` at 64 KiB (`test_a_line_is_timestamp_level_category_message`, `test_rotation_keeps_the_folder_bounded`); the counter reads 0, 0, 1, 2 for no error, a `push_error`, one and two real script errors (`test_counter_sees_real_script_errors`); `tools/check.sh` fails any test step whose log holds `SCRIPT ERROR: `, proved on purpose by `tests/scene/test_error_harness.gd`, which runs GUT on a fixture whose four hooks each log a real script error (GUT exits 0 with its test passing, the harness exits 1), and by `tests/net/test_harness_script_errors.sh` with a real process; an independent review repeated it with its own hook error (`check: FAILED at scene (script errors in the log)`); full check on `main`: `lint: 28 files checked, 0 failed`, `unit: 25 tests in 4 of 4 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`.

## Phase 1: Rules without a screen

Everything in `src/sim`, test first, no nodes. `/goal` works well here: every result is a number.

- [x] **P1.1 Content loader.** Typed definitions in `src/data` from the JSON files in ARCHITECTURE 11, with the values from DESIGN. Errors name file, entry and field.
  - Done when: all files load; a fixture with each kind of mistake (missing field, unknown id, wrong type, duplicate id) produces a readable error; no gameplay number from DESIGN appears in `src/`.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): all nine content files load with no error in the project and in the exported Windows build (`test_content_loads_without_errors`; `build/windows/WeatherPermitting.exe --headless -- --smoke` printed `content: ok` with the text read from the imported translation, because the exported pack holds no CSV: `test_content_loads_from_the_imported_strings`, `test_imported_strings_answer_every_key`); the fixture `tests/fixtures/content/mistakes` gives exactly four errors, one of each kind: `mistakes/addresses.json: entry 'green': field 'name_key': missing field`, `mistakes/permits.json: entry 'fog': field 'price': expected a whole number, got string`, `mistakes/blends.json: entry 'squall': field 'elements[1]': unknown element id 'storm'`, `mistakes/upgrades.json: entry 'yard': field 'id': duplicate id 'yard'`; `test_no_design_number_appears_in_src` finds no DESIGN number in `src/`; full check: `lint: 49 files checked, 0 failed`, `unit: 62 tests in 7 of 7 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review repeated the check, the export and the four error strings and passed all three clauses.
- [x] **P1.2 Ground.** `GroundGrid` as in ARCHITECTURE 4. Use the spike for the algorithm, not the code.
  - Done when: water is conserved apart from what is added and evaporated; a large storm's runoff is 12 to 25 m below it after 20 s; two runs of 2,000 steps from one seed have equal hashes; applying the deltas to an old copy gives the new state; the cost of a step is printed in the test log.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `test_water_is_conserved_apart_from_what_is_added_and_evaporated` (start + what `add_water` stored = end + evaporated, with evaporation above zero); `test_large_storm_runoff_is_twelve_to_twentyfive_metres_after_20_s` printed `grid: after 20 s of storm, runoff reaches 17 m below its edge, 5 m wide`; `test_two_runs_of_2000_steps_from_one_seed_have_equal_hashes` printed `grid: hash after 2,000 steps from seed 7: first -7905841943068259359, second -7905841943068259359`; `test_applying_deltas_to_an_old_copy_gives_the_new_state` (wet, temp and snow equal cell for cell after 120 steps of storm, direct writes and steps); `test_step_cost_is_printed_and_fits_the_5_hz_budget` printed `grid: 96x96 one soaked patch, active cells only 0.76 ms per step` and `grid: 96x96 every cell wet 4.69 ms per step`; full check: `lint: 52 files checked, 0 failed`, `unit: 83 tests in 8 of 8 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review repeated all five with its own scenarios (12 conservation runs, 8 seeds for the runoff, two processes for the hashes, a 500-step delta fuzz with no missed cell) and passed.
- [x] **P1.3 Reactions and strikes.** The table in DESIGN 6 as data plus one function. Lightning floods through connected puddle cells, 200 at most.
  - Done when: one test for each of the 24 cells in the table; two puddles one dry cell apart do not connect; ice does not conduct.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/unit/test_reactions.gd` has one test for each of the 24 cells, from `test_dry_drizzle_wets_then_puddles` to `test_snow_thunder_leaves_a_small_crater`, and `test_table_has_twentyfour_entries_each_reachable` printed `reactions: table rows 24, reachable 24`; `test_two_puddles_one_dry_cell_apart_do_not_connect` printed `reactions: two puddles one dry cell apart: live 2, between live false, far puddle live false`; `test_ice_does_not_conduct` printed `reactions: puddle-ice-puddle: live 1, ice live false, far puddle live false`; `test_flood_stops_at_the_content_limit` printed `reactions: 20x20 puddle of 400 cells, limit 200, live returned 200`; full check: `lint: 54 files checked, 0 failed`, `unit: 119 tests in 9 of 9 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review repeated all three with its own probe (398 checks) and the fog cap with another (53 checks), and passed both times.
- [x] **P1.4 Clouds and mood.** `CloudModel`: volume, mood bands, going off, temper (DESIGN 4).
  - Done when: every row of the mood table has a test; three scripted teams hauling Drizzle for 45 s set it off under 5%, 5 to 30% and over 70% of the time (careful, ordinary, chaotic, as defined in ARCHITECTURE 6), over 2,000 seeded hauls.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/unit/test_cloud_model.gd` has a test for every row of the mood table (`test_mood_normal_talking_does_nothing`, `test_mood_shouting_adds_per_db_per_second`, `test_mood_shouting_fades_from_shout_in_m_to_nothing_at_shout_fade_m`, `test_mood_shouting_is_capped_at_gain_max`, `test_mood_talking_softly_loses_per_second`, `test_mood_quiet_loses_per_second`, `test_mood_patting_loses_per_second`, `test_mood_humming_loses_per_second`, `test_mood_bumping_adds_per_mps_for_impacts_above_free`, `test_mood_lightning_within_range_adds_gain`, `test_mood_town_noise_acts_like_a_shout`), and tests for temper, bands and going off; `test_three_teams_hauling_drizzle_set_it_off_at_the_designed_rates` printed `P1.4 mood balance, 2000 seeded hauls of 45 s, M Drizzle (spike gave 0%, 12%, 90%): careful 0.00%, ordinary 9.35%, chaotic 88.95%`; full check: `lint: 59 files checked, 0 failed`, `unit: 145 tests in 12 of 12 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review repeated both clauses with its own probe and passed.
- [x] **P1.5 Hearing.** `LoudnessTracker` (ARCHITECTURE 6), fed levels every 50 ms.
  - Done when, with made-up level traces: a shout 14 dB over someone's normal voice is caught within 150 ms; a quiet speaker and a loud speaker each trip at their own level; a constant fan never trips; 20 s of silence does not make the next word a shout.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `test_a_shout_14_db_over_normal_is_caught_within_150_ms` printed `shout 14 dB over -40 dBFS: caught in 50 ms (limit 150), relative 14.00 dB, byte 184`; `test_quiet_and_loud_speakers_trip_at_their_own_baseline_plus_shout_db` printed `speaker normal -45.0 dBFS: +8 dB (-37.0 dBFS) relative 8.00 normal, +9 dB (-36.0 dBFS) relative 9.00 shouting` and `speaker normal -15.0 dBFS: +8 dB (-7.0 dBFS) relative 8.00 normal, +9 dB (-6.0 dBFS) relative 9.00 shouting`; `test_constant_fan_never_trips` printed `constant -30 dBFS fan for 60 s from a cold start: first voiced=true, last voiced=true, shout samples=0/1200, max relative 0.00 dB, baseline -30.00 dBFS, floor -60.00 dBFS`; `test_20_s_of_silence_does_not_make_the_next_word_a_shout` printed `first word after 20 s silence: relative 0.00 dB, baseline -40.00 dBFS, shouting=false`; `test_a_voice_returning_after_a_two_minute_shout_is_not_taken_for_background` printed `normal voice again after 120 s of shouting: voiced 600 of 600, first sample relative -14.00 dB, last relative 0.00 dB, shout samples 0, baseline -40.00 dBFS, floor -100.00 dBFS`; full check: `lint: 61 files checked, 0 failed`, `unit: 173 tests in 13 of 13 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; three independent reviews: the first failed the constant-fan clause, the second passed all four and found a voice swallowed after a 30 s shout, the third passed all four after both were fixed.
- [x] **P1.6 Tickets.** `TicketBook`: templates and addresses to tickets, keep conditions, scoring from ground and events (DESIGN 7).
  - Done when: 10,000 generated tickets contain none that needs an unlicensed element (Collection excepted), none that contradicts another at the same address, and none beyond what the team's largest cloud can do; each template has a test that passes it and one that fails it.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/unit/test_ticket_book.gd` (53 tests) printed `tickets 10,000: players 1-4 x 3 permit sets (starting, +sun+frost, all) -> drawn 10000; unlicensed 0, contradictions 0, beyond largest cloud 0, repeated line 0` and `largest cloud: 1-player m draws school_snow 0 times, 2-player l draws it 89 times in 200 shifts`; with its filters switched off against real content the book draws 650 unlicensed and 114 oversize tickets in 1,500, and with planted lines (`laundry_soak, pond_dry, laundry_snow`) an unfiltered draw contradicts 159 times while the book's draw contradicts 0 times; each template has a pass test and a fail test (`test_soak_passes_at_70_percent_soaked_for_5_s` and `test_soak_fails_below_70_percent_or_before_5_s`, and the same pair for dry, freeze, snow, fog_in, wind, strike, rainbow, live_delivery, collection); boundary tests print `soak boundary: wet 99 done false, wet 100 done true at 5.0 s`, `freeze boundary: wet 59 at temp -40 done false, wet 60 at temp -39 done false, wet 60 at temp -40 done true at 0.0 s`, `dry boundary: wet 40 done false, wet 39 done true; snow 20 done false, snow 19 done true`, `fog density: 31 of 45 at density 0 for 60 s -> done false quality 0.00; 32 of 45 at density 1 -> done true at 30.0 s`, `close seals: keep ticket done true finished 720.0 broken 0 after a wet step at 730 s`; eleven deliberately broken rules each fail a test cleanly, with no script error; full check on `main`: `lint: 67 files checked, 0 failed`, `unit: 260 tests in 16 of 16 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; two independent reviews passed all four clauses (the second judged 19,600 tickets by its own rules: 0 unlicensed, 0 contradictions, 0 beyond the largest cloud, all ten templates drawn).
- [x] **P1.7 The shift.** `ShiftModel`: phases, clock, bell, new tickets at 3:00 and 6:00, pay, tips, fines, results, and a log of what went wrong for the *Mizzling Echo*.
  - Done when: pay matches a worked example for each player count; ending early pays only finished tickets; the same seed and inputs always give the same results.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/unit/test_shift_model.gd` (34 tests) printed a worked example for each player count, `shift: 1 player, 2 permits (base 55 x1.5) -> pay 83+83, tips 19+49, fine 15, overhead 23, total 219; keep 10 s, wind speed 0.75, rainbow tip 49; headline echo.headline.ticket_unfinished at 720 s`, `shift: 2 players, 2 permits (base 55 x1.0) -> pay 193, tips 50, fine 15, overhead 24, total 228; open wind quality 0.5 pays 28; dry finished at arrival tip 17`, `shift: 3 players, 4 permits (base 99 x0.8) -> pay 474, tips 185, fine 40 docked from st_swithins_strike, overhead 66, total 619; rainbow tips 47 and 46; headline echo.headline.ticket_unfinished` and `shift: 4 players, 4 permits (base 99 x0.75) -> pay 518, tips 194, fine 37 docked from st_swithins_strike, overhead 71, total 675; live delivery finished under the rainbow at 180, rainbow at 200; headline echo.headline.ticket_unfinished`; ending early printed `shift: early end at 345 s -> wind open at quality 0.5 pays 0, collection finished pays 83 + tip 25, total 108; at the bell the same open wind ticket pays 41 by its quality, total 149` and `shift: early end at 20 s with a broken keep -> fine 15, pay 0, total -15, echo keep 15 at 10 s then unfinished 83 at 20 s`; `shift: determinism, seed 319 run twice on the 3-player worked example -> results digest 999444566, events digest 2407689230, identical=true`; full check on `main`: `lint: 70 files checked, 0 failed`, `unit: 294 tests in 17 of 17 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review recomputed every line of the four worked examples from content (totals 219, 228, 619, 675), ran its own early-end probe and got `hash=3243328904 lines=7 echo=21 events=8` in two processes, and passed all three clauses; its two Low findings (an unknown end-reason key was accepted, a non-finite time was accepted for a cloud going off) were fixed and each has a test; the assert probe was then moved to `tests/fixtures/shift_time_probe.gd` so that no script under `tests/unit` names the engine, and `tests/unit/test_sim_house_rules.gd` (7 tests) now checks that rule over all 29 scripts under `src/sim` and `tests/unit` (`house rules: 29 scripts under src/sim and tests/unit, none names Node, SceneTree, Time, OS, Input, randf() or randi()`).
- [x] **P1.8 Company and saves.** `Company` plus the save rules in ARCHITECTURE 10.
  - Done when: a save cut off half way through writing still leaves a loadable company; a corrupt newest file falls back to the previous one and says so; a version 0 sample migrates to version 1.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `test_save_cut_off_half_way_leaves_the_previous_company_loadable` printed `company_store: half-written temp 239 of 479 chars left; loaded company.json money 600 yard 1 sun true squall true depot 2 shifts 9; equals saved true`; `test_corrupt_newest_file_falls_back_to_the_previous_copy_and_says_so` printed `company_store: corrupt company.json -> used company.1.json, money 480, yard 1, used_backup true, notice_key save.notice.previous_copy`; `test_version_0_sample_migrates_to_version_1` printed `company: company_v0.json -> version 1, money 480, yard 1, still 2, rope_rack 0, sun true, frost false, almanac 2, depot 1, windmill 2, shifts_worked 9, inspections 0/0, forms 0`; `test_a_blocked_rotation_leaves_every_save_already_on_disk` printed `company_store: rotation blocked at company.3.json -> ok false, reason save.reason.write_failed; company.json still 440, company.1.json 330, company.2.json 220`; full check: `lint: 65 files checked, 0 failed`, `unit: 207 tests in 15 of 15 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review passed all three clauses, and a second review of the fixes passed again.
- [x] **P1.9 Progression budget.** A simulated company buys everything in price order, using real content files.
  - Done when: a test holds the results of DESIGN 11: 39 to 51 shifts at ordinary quality for one to four players, 30 to 70 across weak to excellent teams, never more than 7 shifts between purchases.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/unit/test_progression_budget.gd` (5 tests) plays a company through the real `Company` and content files and printed at ordinary quality `progression: 1 player, quality 0.80: 51 shifts (12.8 h), 7 purchases in the first 8, longest wait 6`, `progression: 2 players, quality 0.80: 46 shifts (11.5 h), 8 purchases in the first 8, longest wait 5`, `progression: 3 players, quality 0.80: 42 shifts (10.5 h), 9 purchases in the first 8, longest wait 5` and `progression: 4 players, quality 0.80: 39 shifts (9.8 h), 9 purchases in the first 8, longest wait 4`; weak teams took 66, 59, 50 and 47 shifts and excellent teams 43, 40, 36 and 34, the longest wait in any of the twelve runs was 7, and `progression: everything costs 25700 bob`; `test_a_price_change_leaves_the_band` printed `progression: permits doubled, 1 player, quality 0.80: 72 shifts (18.0 h), 7 purchases in the first 8, longest wait 8` (and 64, 60 and 52 shifts for two to four players); full check on `main`: `lint: 71 files checked, 0 failed`, `unit: 299 tests in 18 of 18 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `check: OK`; an independent review rebuilt the model in its own code from the raw content files, reproduced all twelve runs, and broke each clause on purpose with a price change (one permit at 2500, upgrade prices times 0.7, a yard and barrow price swap), each failing a test, the first of them through `tools/check.sh --quick`.
- [x] **P1.10 Whole shifts on paper.** A headless runner plays 200 seeded shifts with scripted teams and writes `reports/balance.csv`: income, tickets done, clouds gone off, by player count.
  - Done when: it runs as part of the full check in under a minute, the same seeds give the same file, and the first results are written into `docs/DECISIONS.md` as the baseline that later changes are compared with.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tools/check.sh` plays the 200 shifts with `tools/balance_run.gd` (seed 2027, 50 shifts for each player count, ordinary team, starting permits) beside the unit tests and printed `balance: OK (8 s beside the unit tests)` and `check: OK` in 53 s on `main`; the table `players,shifts,mean_income,mean_drawn,mean_done,done_share,mean_clouds_gone_off,mean_tips,mean_fines` with rows `1,50,304.66,3.00,3.00,1.0000,0.06,55.66,0.00`, `2,50,333.52,5.00,4.96,0.9920,0.26,61.32,0.60`, `3,50,318.42,6.00,6.00,1.0000,0.82,54.42,0.00`, `4,50,293.36,6.00,5.94,0.9900,0.92,50.72,0.90`; `reports/balance.csv` sha256 3bf2b9e4259acc38401b7ff7ac4354cb8afa907eda3646972be85939d14e328b and `reports/balance_shifts.csv` sha256 86f3bcf77b81aa8f6eb7ab15156aa2ac9b0ef12194d1c7f290f20de2395d8101 (201 lines), byte-identical in one process playing all 200 shifts, in the four-process merge and in every run since; the check compares two runs of 12 shifts for each player count byte for byte, and a seed changed in one of them fails it with `check: FAILED at balance (two short runs differ: balance.csv)`; full check on `main`: `lint: 73 files checked, 0 failed`, `unit: 306 tests in 19 of 19 files`, `scene: 5 tests in 2 of 2 files`, `net_probe: OK`, `test_harness_script_errors: OK`, `balance: OK`, `check: OK`; an independent review reproduced the table and both hashes in three runs and in two processes and proved each guard fails the step (a differing seed, a script error in a process log, a process that does not finish, a step that dies silently); its first round found the full check 0.8 to 1.7 s over the minute, which is why the paper shifts now run beside the unit tests (three idle runs after that: 54.24, 53.49 and 53.14 s); the baseline and what limits it are rows 68 to 72 of `docs/DECISIONS.md`.

## Phase 2: Is one cloud fun?

Grey boxes only. Spend nothing on looks. The question is whether hauling a nervous storm is funny.

- [ ] **P2.1 Greybox hillside.** The 96 by 96 m slope with collision, the street, and five plots in order down the hill: Depot, Allotments, Laundry, Bandstand, Pond. Bollards. World position to cell and back.
  - Done when: terrain height matches the collider within 2 cm at 50 points; `down` follows the real slope; runoff from the Allotments reaches the Laundry; you have looked at shots from three cameras.
  - Merged on 1 January 2027, not ticked: the last clause (shots from three cameras) waits for the developer's screenshots. The other three pass: `tests/scene/test_town.gd` (14 tests) printed `town: collider vs height_at at 50 points, largest error 0.188 cm at (-34.50, 3.21)`, `town: down checked on 9195 cells whose lowest neighbour is more than 2 cm lower; 9213 of 9216 cells have a lower neighbour; 0 wrong`, `runoff: allotments -> laundry reached damp_wet=40 at 2.20 s; wettest laundry cell 2916 at wet 102` (depot to allotments and laundry to bandstand in the same 2.20 s), `town: 200 of 200 seeded positions inside the slope round-trip through world_to_cell and cell_to_world, largest offset 0.4997 m`, `town: 10 bollards, largest height error 0.0000 cm, per plot: depot=2 allotments=2 laundry=2 bandstand=2 pond=2`, `town: real --camera= user arguments select any case: street, StReEt, CAMERAPLOT; the last of two wins` and `town: --camera=Bogus and --camera=Camera each print one line naming the argument and CameraOverview`; an independent review repeated the three clauses with its own probes (60,196 of 60,200 rays on `GroundBody`, largest error 0.2321 cm, none over 2 cm; 9,195 cells with no `down` disagreement measured on the collider itself; the flooded Allotments reaches the Laundry at 2.20 s on seven seeds, a realistic M Drizzle wets it to `damp_wet` at 11.60 s on five seeds, a 6-cell gap is never crossed in 60 s); full check on `main`: `lint: 87 files checked, 0 failed`, `unit: 306 tests in 19 of 19 files`, `scene: 42 tests in 5 of 5 files`, `net_probe: OK`, `test_harness_script_errors: OK`, balance table and both hashes unchanged, `check: OK` in 62 s.
- [ ] **P2.2 Ground you can read.** The spike's shader, fed by the live grid at 5 Hz.
  - Done when: a test scene shows dry, damp, puddle, ice, snow and live puddle side by side, and you can name each one in a greyscale copy of the shot.
- [x] **P2.3 Player.** Third-person body, camera that keeps a held cloud in frame, keyboard and mouse, controller. Accepts an outside pull.
  - Done when, headless with synthetic input: 4 m/s on the flat within 5%; stops within 0.3 m on dry ground and no sooner than 3 m on ice; 900 N of pull lifts the player and 600 N does not.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/scene/test_player_body.gd` (9 tests, headless, synthetic key, joypad and mouse events) printed `player: walk on the flat 4.00 m/s (want 4.0, 5%)`, `player: stop on dry ground 0.23 m (limit 0.3)`, `player: stop on ice 3.97 m (at least 3.0), on ice every one of 120 slide ticks`, `player: 900 N upward pull, peak 6.15 m above the floor` and `player: 600 N upward pull, peak 0.00 m above the floor`; the same file printed `player: keyboard walk 4.00 run 6.00 m/s, joypad walk 4.00 run 6.00 m/s` and `player: camera orbit mouse 0.566 rad, right stick -0.417 rad`, kept both the cloud and the body inside the frame in four poses (cloud at (640, 542), (640, 441), (794, 379) and (640, 234) of 1280 by 1280) and printed `player: walking with a trailing cloud, in frame 45 of 45 ticks`; guards printed `player: holding size S run 6.00, M 4.00, L 4.00, cleared 6.00, L of two cleared 6.00 m/s (walk 4.0, run 6.0)`, `player: non-finite pull ignored, speed 4.00 m/s, position and velocity finite true` and `player: mass 0 keeps the body put: moved 0.000 m, finite true, player error lines 1`; full check on `main`: `lint: 78 files checked, 0 failed`, `unit: 306 tests in 19 of 19 files`, `scene: 14 tests in 3 of 3 files`, `net_probe: OK`, `test_harness_script_errors: OK`, balance table and both hashes unchanged, `check: OK` in 84.5 s while the P2.1 and P2.2 builds ran Godot beside it (row 78 of `docs/DECISIONS.md`); an independent review passed all three clauses with its own probe (each non-finite component alone, an unknown size id, a negative and a NaN mass) after a fix round for four findings (running with M or L in hand, a non-finite pull, a zero mass, ice asserted on every slide tick).
- [x] **P2.4 Cloud and rope.** `CloudBody` and `Rope` with the constants in ARCHITECTURE 5. Take, hand over, moor, drop, second rope.
  - Done when: a scene test reproduces the spike's table within 15%; a dropped cloud rises to the ceiling and drifts with the wind; a moored cloud stays within rope length in a Breeze.
  - Evidence (1 January 2027, Windows, Godot 4.8.stable.official.6b1d9928d): `tests/scene/test_cloud_rope.gd` (14 tests) printed the spike's nine rows with all six columns equal to the spike, from `cloud: S x1 rise held 4.03 m (spike 4.03), lag at walk 0.98 m (spike 0.98), peak tension 145 N (spike 145), settle 2.9 s (spike 2.9 s), off ground 0% (spike 0%), peak height 0.0 m (spike 0.0)` to `cloud: L x4 rise held 4.56 m (spike 4.56), lag at walk 2.15 m (spike 2.15), peak tension 304 N (spike 304), settle 2.6 s (spike 2.6 s), off ground 0% (spike 0%), peak height 0.0 m (spike 0.0)`; `test_dropped_cloud_rises_to_the_ceiling_and_drifts_with_the_wind` printed `dropped: S settled 7.14 m (ground 0.0 + dropped_rise_m 7.0 m), drift 2.81 m/s (wind 3.00 m/s)`, `dropped: M settled 9.03 m (ground 2.0 + dropped_rise_m 7.0 m), drift 2.80 m/s (wind 3.00 m/s)`, `dropped: L settled 10.84 m (ground 4.0 + dropped_rise_m 7.0 m), drift 2.79 m/s (wind 3.00 m/s)`; `test_moored_cloud_stays_within_rope_length_in_a_breeze` printed `moored: S largest 2.91 m (limit 3.63 m), steady tension 123 N`, `moored: M largest 3.20 m (limit 3.90 m), steady tension 326 N`, `moored: L largest 3.57 m (limit 4.25 m), steady tension 830 N`; full check on `main`: `lint: 83 files checked, 0 failed`, `unit: 306 tests in 19 of 19 files`, `scene: 28 tests in 4 of 4 files`, `net_probe: OK`, `test_harness_script_errors: OK`, balance table and both hashes unchanged, `check: OK` in 57 s; an independent review passed all four clauses with its own probes (0.0000% deviation in every column, 39 dropped runs all settling 7.000 m above their ground within 0.005 m, moored maxima 2.915, 3.202 and 3.568 m) and found nothing.
- [ ] **P2.5 Umbrella.** Open and closed uses from DESIGN 5.
  - Done when: open, falling is 2.5 m/s or slower; rain on an open umbrella does not wet the player; a closed umbrella hooks a rope 5 m away and not 6 m.
- [ ] **P2.6 Weather that falls.** Drizzle, Breeze and Thunder act on the ground, people and other clouds. Simple pooled particles.
  - Done when: one M Drizzle cloud is enough to finish the Allotments ticket; lightning picks the tallest thing within range; a strike on a puddle sits down everyone standing in it.
- [ ] **P2.7 It can hear you.** Microphone to `LoudnessTracker` to mood. Patting and humming. Ring on the HUD for the held cloud. Settings: device, live meter with the shouting line, sensitivity, *Clouds listen to voices*.
  - Done when: a debug key can fake any loudness, and a scene test shows a shout upsetting a cloud at 5 m and not at 20 m; with no microphone the game says so once and carries on; the only thing that leaves the microphone code is a level, proved by its interface.
- [ ] **P2.8 One whole shift, alone.** Board, ticket, instant brew, haul, deliver, bell, results, again. A stray storm on the second shift.
  - Done when: a scripted bot finishes a shift headless; the exported build can be played start to finish with only a controller.
- [ ] **P2.9 Tuning panel.** F1: a slider for every (tune) value, saved to `content/tuning.json`. F2: frame time, ground step, awake bodies, draw calls.
  - Done when: a value changed in the panel survives a restart and shows up in `git diff`.
- [ ] **GATE A (developer): alone.** Haul five storms across town. Do you want a sixth? Is shouting at one funny? If not, change the cloud, the rope or the mood and try again. Nothing after this phase can rescue a dull cloud.

## Phase 3: Together

- [ ] **P3.1 Transports.** The factory, the ENet transport, and `LaggyTransport`, which adds seeded delay, jitter and loss to any other.
  - Done when: the net harness from `tools/net_probe.sh` runs through `LaggyTransport` at 100 ms each way and 2% loss and still agrees.
- [ ] **P3.2 Joining, leaving, dropping out.** `Session`: version and content check, roster, ready, full state on join (ARCHITECTURE 7).
  - Done when, with four processes: one leaves mid-shift and the rope they held drops; one rejoins and its ground matches within 3 s; a mismatched version is refused with a reason; the host quits and every guest gets a results screen.
- [ ] **P3.3 Bodies.** Owner sends, everyone else interpolates.
  - Done when, under lag: other players are drawn within 0.35 m of the path they really walked, and never jump more than 1 m unless teleported.
- [ ] **P3.4 Clouds and ropes.** Host simulates, sends snapshots and rope pulls; guests feel the pull on their own body.
  - Done when, under lag: S and M never lift a grounded guest; guests see clouds within 0.3 m of the host's path; two guests can carry an L across town.
- [ ] **P3.5 Ground.** Deltas, plus the whole grid on joining.
  - Done when: all four machines have equal ground hashes at the end of a full shift; average traffic is under 30 KB/s per guest.
- [ ] **P3.6 The shift, shared.** Tickets, clock, pay, results. Everyone banks full pay in their own company.
  - Done when: four companies hold the right money after a shift, including one player who left early.
- [ ] **P3.7 Bots that play.** Scripted guests press real inputs: take a rope, haul, deliver. This becomes the main regression test.
  - Done when: a full shift with one host and three bots passes under lag inside `tools/check.sh`, using a two-minute shift.
- [ ] **P3.8 Steam lobbies.** Create, invite, join from the friends list, leave. Steam relays only.
  - Done when: it all runs against `SteamFake` in tests, and the developer confirms that a friend on another network can join from an invite using App ID 480.
- [ ] **P3.9 Voice chat.** ARCHITECTURE 8: capture, send, play from the speaker's head. Open mic or push to talk, volume and mute for each player.
  - Done when: a fake codec test carries speech-shaped noise end to end under lag without growing delay; voice chat and *Clouds listen* work in all four on and off combinations; the developer confirms real voices.
- [ ] **P3.10 Soak.** Four processes, ten short shifts in a row.
  - Done when: memory after shift ten is within 50 MB of shift two, and the logs hold no errors. Keep it as `tools/soak.sh`, run before every gate.
- [ ] **GATE B (developer): together.** Four people, three evenings, over the internet, at least one evening on Discord instead of in-game voice. Did somebody laugh at something the game did? Did anyone ask to play again? Write down every moment that confused them.

## Phase 4: A slice that looks finished

Five addresses, four elements (Drizzle, Breeze, Sun, stray Thunder), six tickets. This is what goes in the trailer.

- [ ] **P4.1 Mesh kit.** Turn the builders in `spikes/look/look_target.gd` into `tools/bake_meshes.gd`, which writes meshes to `assets/baked/`. One palette texture, six materials at most for the town.
  - Done when: a second bake leaves `git status` clean; the look-target scene rebuilt from baked parts matches `docs/look-target.png`; the town draws in 500 calls or fewer.
- [ ] **P4.2 People.** Raincoat figures animated in code: walk, run, slip, sit, dangle, hold, pat. Hands find the rope and the umbrella. Places for a hat and a canopy.
  - Done when: a contact sheet shows every pose from two angles; it reads at 15 m; an animation never moves the physics body.
- [ ] **P4.3 Sun and rainbows.** The slice's fourth element, and the Dry, Rainbow and Live delivery tickets that need it.
  - Done when: Sun dries the Laundry and melts ice; Drizzle beside Sun makes a rainbow that doubles tips under it; all six slice tickets can be finished by a bot.
- [ ] **P4.4 Clouds with a temper.** Colour, face and shake follow mood; each element is recognisable at a distance.
  - Done when: a contact sheet of four elements by four moods can be told apart in greyscale.
- [ ] **P4.5 Five addresses.** Depot, Allotments, Laundry, Bandstand, Pond, dressed, each with a customer who waits, cheers or complains. Town noises from DESIGN 4 at marked places.
  - Done when: each address has a shot you have compared with DESIGN 8, and a stranger could tell from the picture what weather it wants.
- [ ] **P4.6 Sound.** Buses, a small pool of voices, cloud hum and grumble, rain on different surfaces, the bell, customer mumbles. Synthesised or CC0 placeholders, each with its line in `assets/CREDITS.md`.
  - Done when: every mood band and ticket result can be told apart with the screen off, by file list and by the developer's ear at the gate.
- [ ] **P4.7 Screens.** Tickets, clock, results with the *Mizzling Echo*, main menu, pause, invite. View data in, intents out.
  - Done when: a headless test walks every screen using only controller actions; no text is under 18 px at 1280 by 800; a front page is generated from a real shift.
- [ ] **P4.8 A first shift that teaches.** Soak, Wind, Keep dry, then a stray storm. Prompts appear only when a player is stuck for 20 s.
  - Done when: a bot that does nothing sees each prompt once; no screen has more than 14 words of instruction.
- [ ] **P4.9 Settings and access.** Everything in DESIGN 13.
  - Done when: every action can be remapped on both devices and is saved; text at 150% breaks no screen (shots to prove it); each held action has a toggle.
- [ ] **P4.10 Performance gate.** `tools/perf.sh` runs the worst case in ARCHITECTURE 12 and prints median and 99th percentile frame times, draw calls, triangles, bodies and memory.
  - Done when: it fails the build when a budget is broken, and the developer has recorded Deck numbers in `docs/DECISIONS.md`.
- [ ] **P4.11 Capture mode.** Hide the HUD, free camera, slow motion, fixed seeds, 4K stills.
  - Done when: ten store-ready stills come from one command. Point out the best five.
- [ ] **GATE C (developer): strangers.** 20 to 50 people who do not know you, no help from you. Most should finish the first shift unaided and be able to say what went wrong. The store page goes up after this, with real screenshots.

## Phase 5: Reasons to come back

- [ ] **P5.1 The depot.** The place you stand between shifts: board, Still, rope rack, wardrobe door (locked), Clement's yard, the gate. Friends walk around in it.
  - Done when: it is the lobby, and starting a shift from it takes under 5 s.
- [ ] **P5.2 Upgrades.** Six tracks, three levels, each with its effect and its new look (DESIGN 9).
  - Done when: each of the 18 levels has a test for its effect and a shot of its look.
- [ ] **P5.3 Frost and Fog.** The last two elements, with all their reactions.
  - Done when: every row and column of the table in DESIGN 6 can be seen in the town, one shot each.
- [ ] **P5.4 The Still and the first blends.** Take a cutting of Clement, add one or two elements, wait, catch the cloud. Sun Shower, Squall, Downpour and Mizzle.
  - Done when: a wrong brew is funny and never a dead end; each blend's quirk has a test.
- [ ] **P5.5 Inspections and Inspector Vane.** Week structure, one inspection for each permit, buying permits, Vane's walk and his written reasons.
  - Done when: a bot company earns all four permits in order; Vane fines an unlicensed cloud he can see and not one hidden by Fog.
- [ ] **P5.6 Clement, the Almanac and the town.** Clement's growth, 21 Almanac entries, four looks for each address.
  - Done when: a save at 0, 25, 50 and 100% produces four clearly different towns.
- [ ] **P5.7 Working at someone else's depot.** Host's upgrades apply; guests bank pay and discoveries at home; nothing of the host's can be spent by a guest.
  - Done when: tests cover a guest who is ahead of the host and one who is behind.
- [ ] **P5.8 Retention counters.** No backend: Steam stats marked as aggregated, one for players who first launched, and one each for having played on day 1, 7 and 30 after that. A local copy for tests.
  - Done when: a fake clock walks a player through 30 days and sets the right counters once; `tools/retention.gd` turns daily totals into D1, D7 and D30. Check the global stats calls in the Steamworks docs first.
- [ ] **P5.9 Playtest build.** Version on screen, *Send feedback* in the pause menu with a log bundle the player can inspect first, crash notes on next launch.
  - Done when: the soak passes on this build and the developer has uploaded it to Steam Playtest.

The playtest needs at least five weeks to say anything about day 30. **Carry on into Phase 6 while it runs.**

## Phase 6: The rest of the town

- [ ] **P6.1 Seven more addresses.** The rest of DESIGN 8, in hill order, each with its own way of going wrong.
  - Done when: as P4.5, and the town still meets its budgets.
- [ ] **P6.2 All ten tickets, and days with a twist.** The remaining templates. Shift modifiers from data: wind turns at half time, market day, school holiday, wedding.
  - Done when: the generator tests in P1.6 pass with everything switched on.
- [ ] **P6.3 Nine blends.** Hail, Thermal, Haar, Diamond Dust and Thundersnow join the first four.
  - Done when: each has its quirk tested, an Almanac entry and a shot.
- [ ] **P6.4 Form 1.** Filing it, the one shift under a real sky, and the stamp returning with a new date.
  - Done when: a bot company goes from an empty save to a filed form without a human.
- [ ] **P6.5 Achievements, cloud saves, Deck.** Achievements that mark firsts and disasters, rich presence with *Join*, Auto-Cloud, controller glyphs, the Deck checklist in the Steamworks docs.
  - Done when: each Deck requirement is listed with evidence, and two machines agree on a save.
- [ ] **P6.6 Strings and translation.** All text in `strings/en.csv`, a pseudo-language that is 40% longer, notes for translators on the jokes.
  - Done when: the pseudo-language breaks no screen and a test finds no literal text in `src/ui`.
- [ ] **P6.7 Workshop packs.** Tickets, blends and town dressing as JSON and images. Never scripts, never scenes, never wearables.
  - Done when: a pack with a mistake is refused with a reason, a pack containing a script is refused outright, and guests receive the host's pack list.
- [ ] **GATE D (developer): do they come back?** Of the players from the playtest's first week, how many played on day 30? **At 10% or more, go on.** Under that, stop: read the feedback, fix the loop in Phases 2 to 5, and run the measure again. Do not build Phase 7 to compensate. You need about 300 first-week players; with that many, a true 10% shows up as anything from 7 to 13%.

## Phase 7: Things to wear

Read `docs/ECONOMY.md` before any task here.

- [ ] **P7.1 Wardrobe.** Try on, wear, remember. Runs on `SteamFake`.
  - Done when: three slots work on every body pose, and with the inventory unreachable everyone wears what was cached.
- [ ] **P7.2 Patterns and the photo booth.** A pattern generator for canopies (panels, rings, dots, checks, pictures) and a scene that renders 200 and 2048 pixel icons with transparent backgrounds.
  - Done when: one command renders every item in `wearables.json`, and two runs match.
- [ ] **P7.3 Item definitions.** `tools/itemdefs.gd` builds the upload file. Tests for the five rules in ECONOMY 1.
  - Done when: each rule has a test that fails on a deliberately bad entry, and weights, ids and icon links are validated.
- [ ] **P7.4 Live inventory.** `SteamLive` inventory calls, with retries and a cache.
  - Done when: tests cover slow, failed and empty answers through a stub, and the developer sees their real (private) inventory in the wardrobe.
- [ ] **P7.5 Windfalls.** Ask once after a completed shift. If Steam grants something, it falls on the lawn and everyone watches it open.
  - Done when: the results screen is complete with and without a grant; quitting during the animation loses nothing.
- [ ] **P7.6 Mending.** Choose eight, choose the result, confirm, exchange.
  - Done when: it is impossible to use up a worn item without a second confirmation.
- [ ] **P7.7 Store and odds page.** Real prices from Steam, purchases through the overlay, an odds page generated from the same data as the drops.
  - Done when: cancel, failure and success are all handled, and a test compares the odds page with the itemdef weights.
- [ ] **P7.8 Seen by others.** Signed proof of what each player is wearing.
  - Done when: a tampered proof shows the plain black umbrella and never an error.
- [ ] **P7.9 The 44.** All launch items from ECONOMY 2, with tags written to the rules in DESIGN 2.
  - Done when: a contact sheet of all 44 has been looked at and no two canopies are confusable at 10 m. The developer approves the art and the words.
- [ ] **GATE E (developer): two real accounts.** Earn, mend, buy, refund, trade, list and sell between two accounts with items still private. Fill in ECONOMY 10.

If Gate E slips, carry on with Phase 8: the demo has no items in it.

## Phase 8: Demo and Next Fest

- [ ] **P8.1 Demo flavour.** One codebase, a feature flag, the demo column of DESIGN 14, its own App ID. Saves carry into the full game.
  - Done when: the demo build contains no full-game content files, and a demo save opens in the full game.
- [ ] **P8.2 Hard to break.** 100 bot shifts under lag, odd resolutions, Steam closing mid-shift, sleep and wake, pulling the network cable, a full disk.
  - Done when: each has a written result and none loses a company.
- [ ] **P8.3 Ask for the wishlist.** At the end of the demo and in the menu, once, politely, through the Steam overlay.
  - Done when: it never interrupts a shift.
- [ ] **P8.4 Steam uploads.** SteamPipe scripts for demo, playtest and full game on separate branches. The developer signs in and runs them.
  - Done when: a dry run succeeds and the steps are written in `docs/RELEASE.md`.
- [ ] **GATE F (developer): demo submitted**, in time for the October 2027 Next Fest. A game can take part in one fest, ever.

## Phase 9: Launch and the first season

- [ ] **P9.1 What the demo taught us.** Read the logs and feedback, list the ten most common problems, fix them in that order.
- [ ] **P9.2 Release candidate.** Full check, soak, perf and Deck run on the exact build to be released. Item visibility public only if Gate E passed. `docs/RELEASE.md` ticked line by line. The AI section of Steam's content survey answered from `assets/CREDITS.md`.
- [ ] **GATE G (developer): release.**
- [ ] **P9.3 First month.** Hotfix branch, daily read of logs and reviews into a short list, no new features for two weeks.
- [ ] **P9.4 Season one.** The six held-back blends in three updates, 12 new wearables with their own generator, and the form to file again.
