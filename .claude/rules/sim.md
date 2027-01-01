---
paths:
  - "src/sim/**"
  - "tests/unit/**"
---

- `extends RefCounted`. No `Node`, `SceneTree`, `Time`, `OS`, `Input`, `randf()` or `randi()`.
- Time comes in as a parameter. Randomness comes in as a seeded generator.
- The ground is integers only.
- A test that only checks a value is not null proves nothing. Assert the number.
