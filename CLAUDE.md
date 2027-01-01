# Weather Permitting

Co-op weather-delivery game for one to four players. Godot 4.8, typed GDScript, Steam. One developer.

## Where things are

- `PLAN.md`: what to build next. Its **Now** block is the current state; keep it true.
- `docs/DESIGN.md`: rules, numbers, world, writing rules. It answers gameplay questions.
- `docs/ARCHITECTURE.md`: layers, algorithms, network messages, constants, budgets.
- `docs/ECONOMY.md`: anything a player can own. Read it before touching items, drops, prices or Steam inventory.
- `docs/DECISIONS.md`: why things are as they are. Add a line whenever you settle something the docs leave open.
- `docs/look-target.png`: what the game should look like. Compare your shots with it.
- `spikes/`: small programs that proved the risky parts. Reference only; nothing in `src/` may load from here.

Read the section a task points to, not whole files.

## Commands

- `bash tools/check.sh` proves the project is healthy: lint, unit, scene and network tests. `--quick` is lint and unit tests, and runs by itself when you finish a turn.
- `bash tools/shot.sh res://path/scene.tscn reports/name.png [frames] [WxH]` renders a scene to a picture. Open the picture.
- `bash tools/build.sh Windows|Linux|all` exports release builds.
- `godot --headless --fixed-fps 60 -s res://path/script.gd` runs a physics script faster than real time.
- One test file: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/unit/test_x.gd -gexit`

Set `GODOT_BIN` if the engine is not called `godot`. On Windows use the `_console.exe`, or it prints nothing.

## Things that will mislead you

- **GUT exits 0 when a test file does not parse or nothing runs.** Only `tools/check.sh` tells the truth. Never report a pass from GUT's exit code.
- A scene whose script is missing still loads without an error code. `tools/lint.gd` catches it.
- A new `class_name` is unknown until `godot --headless --import` has run. The check does this first.
- Godot 4.8 reads the microphone with `AudioServer.get_input_frames()`. Older tutorials use a bus and a capture effect; do not.
- GodotSteam's signatures change between releases. Open godotsteam.com/classes/ before calling anything.
- `unsafe_call_argument` is a warning, not an error, because GUT's untyped asserts trip it.
- Jolt sometimes warns "exceeded the maximum number of jobs" when a headless physics script starts. Results were the same with and without it. Ignore it.
- `.uid` files belong in git. Move them with their script.

## House rules

- `src/sim` is pure: no nodes, no engine time, no global randomness. Pass in a seeded `RandomNumberGenerator`.
- The host owns the world. Each player owns only their own body.
- Only `src/platform` may name the `Steam` singleton, and `SteamFake` must be able to run the whole game.
- Gameplay numbers, prices, tickets and names live in `content/`, not in code. Player-facing text is a key in `content/strings/en.csv`.
- Write the test before the rule. For anything visible, render it and look.
- Every shipped asset and string file gets a line in `assets/CREDITS.md` saying who or what made it. Steam asks.
- Nothing random is ever sold, and no wearable affects play. See ECONOMY 1.
- Gates are ticked by the developer and nobody else.
- Commit as `P2.4: cloud and rope`, one task to a commit. Ask before pushing.
