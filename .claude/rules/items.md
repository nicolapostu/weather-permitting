---
paths:
  - "content/wearables.json"
  - "src/platform/**"
  - "tools/itemdefs.gd"
  - "tests/unit/test_itemdefs.gd"
---

- The five rules in `docs/ECONOMY.md` section 1 have no exceptions. If a request needs one, stop and ask the developer.
- Item ids are forever. Never reuse or renumber.
- Never edit `build/itemdefs.json` by hand.
- Call `destroyResult` on every inventory handle, including on failure.
