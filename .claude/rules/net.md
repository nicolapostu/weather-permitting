---
paths:
  - "src/net/**"
  - "src/game/**"
  - "tests/net/**"
---

- Guests send intents; only the host changes the world. Check phase, reach and cost on the host, ignore what fails, log it.
- State that repeats goes unreliable. Anything that must arrive once goes reliable. Channels are in ARCHITECTURE 7.
- Encode by hand into a `PackedByteArray`. No Dictionaries or Variants in messages sent more than once a second.
- Every new message gets a case in `tests/net` under 100 ms each way and 2% loss.
