# Weather Permitting: start here

*The sky's permit expired. You deliver the weather now.*

This folder is a working Godot 4.8 project plus the plan for turning it into a game. Claude Code builds it; you judge it.

## Set up once

1. Install **Godot 4.8**, the standard build, not .NET. In the editor, install its export templates (*Editor, Manage Export Templates*).
2. Make it reachable as `godot`, or set `GODOT_BIN` to its full path. On Windows point it at the file ending in `_console.exe`.
3. Install git and [Claude Code](https://code.claude.com/docs/en/overview).
4. In this folder: `git init`, then `claude`.

## Then

| You type | It does |
|---|---|
| `/next` | the next task in `PLAN.md`: builds it, proves it, ticks it, commits it |
| `/next P2.4` | that task |
| `/gate` | gets a build and a one-page test script ready for you to judge |

Use `/clear` between tasks. To let it run through a stretch without you:

```
/goal Phase 1 in PLAN.md is fully ticked with evidence and the last "bash tools/check.sh" printed "check: OK". Use the next skill for each task. Stop before any GATE, or after 40 turns.
```

## What needs you

`docs/YOUR_TASKS.md` has the paperwork, the dates and the seven gates. Start the Steam paperwork in January: it has waiting periods nothing can shorten.

## What was already tested

On Godot 4.8 under Linux: the checks (and that they fail when they should), Windows and Linux exports, screenshots with the Mobile renderer, the ground simulation, the cloud on its rope with network delay, and four processes staying in step. Not tested: anything involving Steam, a real microphone, a Steam Deck, Windows or macOS. `docs/ARCHITECTURE.md` section 14 says which task proves each.
