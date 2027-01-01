#!/usr/bin/env bash
# Runs each time Claude Code tries to end a turn (.claude/settings.json).
# Exit 2 sends it back to work with the output below as the reason.
cd "$(dirname "$0")/.." || exit 0
command -v "${GODOT_BIN:-godot}" >/dev/null 2>&1 || exit 0   # engine not installed yet
STAMP=reports/.last-green
# Nothing changed since the last green run: nothing to prove.
if [ -f "$STAMP" ] && [ -z "$(find src tests content tools spikes project.godot -newer "$STAMP" ! -name '*.uid' ! -name '*.import' 2>/dev/null | head -1)" ]; then
  exit 0
fi
if bash tools/check.sh --quick > reports/stop-hook.log 2>&1; then exit 0; fi
{ echo "tools/check.sh --quick is red. Fix this before finishing:"; tail -40 reports/stop-hook.log; } >&2
exit 2
