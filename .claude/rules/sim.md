---
paths:
  - "src/sim/**"
  - "tests/unit/**"
---

- `src/sim` is `extends RefCounted`. No `Node`, `SceneTree`, `Time`, `OS`, `Input`, `randf()` or `randi()`.
- Time comes in as a parameter. Randomness comes in as a seeded generator.
- A test may read `Time.get_ticks_usec()` to print how long something took. Nothing else under these paths may name `Time`.
- A test that must prove an assert fires runs a probe in a child engine process through a script under `tests/fixtures`, which is where the engine's process API is allowed. `tests/unit/test_sim_house_rules.gd` fails the check on any breach of these rules.
- The ground is integers only.
- A test that only checks a value is not null proves nothing. Assert the number.
