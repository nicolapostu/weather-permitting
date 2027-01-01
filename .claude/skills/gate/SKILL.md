---
name: gate
description: Prepare the current gate in PLAN.md for the developer - a fresh build, a short test script and a page to record the verdict.
disable-model-invocation: true
---

1. Find the next GATE line in `PLAN.md`. List any unticked task before it and stop if one blocks the gate.
2. Run `bash tools/check.sh`, then `bash tools/soak.sh` and `bash tools/perf.sh` if they exist yet, then `bash tools/build.sh all`. Stop on red.
3. Write `docs/gates/<gate letter>.md`, one page at most:
   - how to start the build, and what each person needs
   - what to do, as a numbered list a friend could follow
   - what to watch for, from the gate's own questions, each with a space for the answer
   - the numbers you already have: check, soak, performance, known problems
   - the verdict: **go**, **fix and repeat**, or **rethink**, with a space for why
4. Put it under **Waiting on the developer** in `PLAN.md` and stop. Do not tick the gate.

When the developer comes back with answers: copy the verdict and the three most important findings into `docs/DECISIONS.md`, turn each problem into a task in the right phase, and only then move **Now** forward.
