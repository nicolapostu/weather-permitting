---
name: next
description: Work the next unticked task in PLAN.md from reading the spec to a proven, ticked, committed result.
argument-hint: "[task id, for example P2.4]"
---

Task: $ARGUMENTS (if empty, the first unticked task in the current phase of `PLAN.md`).

1. Read the **Now** block and the task. If the next open line is a GATE, stop and say that `/gate` comes next.
2. Run `bash tools/check.sh --quick`. If it is red before you start, fix that first and say so.
3. Read only the spec sections the task names. Say in a few lines what you will build and how each *Done when* line will be proved. If the spec is unclear or wrong, pick the smallest sensible reading, carry on, and record it in `docs/DECISIONS.md`.
4. Build it. Rules get their test first. Visible things get a shot, and you open it.
5. Prove every *Done when* line. Then run `bash tools/check.sh` in full.
6. Have the `reviewer` agent compare the diff with the task and its spec sections. Fix what affects correctness.
7. Tick the task with one line of evidence, update **Now**, commit.
8. Report three things: what works now and the command to try it, anything you decided that the developer might have decided differently, and what is next.

If a *Done when* line needs the developer (real Steam, a real Deck, a real voice), do everything else, leave the box open, and put the request under **Waiting on the developer**.
