#!/usr/bin/env bash
# P2.8c: export the Windows build and play one whole shift from board to
# results through the in-build self-test, headless, driven only by controller
# events. Not part of tools/check.sh: it exports a build and plays 3,600 ground
# steps, so it takes about a minute.
# usage: bash tools/export_selftest.sh
# Needs GODOT_BIN set (as tools/check.sh does) and the 4.8 export templates.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p reports build && touch reports/.gdignore build/.gdignore
# The self-test's save and settings land inside the worktree, never in the
# shared user:// folder. Git Bash's pwd -W gives C:/...; on Linux pwd -W fails
# and plain pwd is already absolute.
ROOT="$(pwd -W 2>/dev/null || pwd)"
FOLDER="$ROOT/reports/export_selftest"
LOG="reports/export_selftest.log"
EXE="build/windows/WeatherPermitting.exe"
rm -rf "$FOLDER"
if ! bash tools/build.sh Windows; then
  echo "export_selftest: FAILED at the export"
  exit 1
fi
[ -s "$EXE" ] || { echo "export_selftest: FAILED no $EXE"; exit 1; }
# A driver error inside an awaited call would leave the build running for
# ever; 300 s is far above the 25 s a shift takes. macOS has no timeout.
LIMIT=(); command -v timeout >/dev/null && LIMIT=(timeout 300)
START=$SECONDS
${LIMIT[@]+"${LIMIT[@]}"} "$EXE" --headless --fixed-fps 60 -- --steam=fake --selftest=shift --selftest-folder="$FOLDER" > "$LOG" 2>&1
CODE=$?
ELAPSED=$((SECONDS - START))
grep '^selftest: ' "$LOG" || true
if [ "$CODE" -ne 0 ]; then
  tail -40 "$LOG"
  echo "export_selftest: FAILED exit code $CODE"
  exit 1
fi
if ! grep -q 'selftest: OK' "$LOG"; then
  tail -40 "$LOG"
  echo "export_selftest: FAILED output does not hold 'selftest: OK'"
  exit 1
fi
[ -s "$FOLDER/company.json" ] || { echo "export_selftest: FAILED no company.json in $FOLDER"; exit 1; }
[ -s "$FOLDER/settings/settings.json" ] || { echo "export_selftest: FAILED no settings/settings.json in $FOLDER"; exit 1; }
echo "export_selftest: files under $FOLDER:"
find "$FOLDER" -type f | sed "s|^$FOLDER/|  |" | sort
echo "export_selftest: OK (exit 0, ${ELAPSED} s wall, log $LOG)"
