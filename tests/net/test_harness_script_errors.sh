#!/usr/bin/env bash
# Network tests are judged by the harness from the log of real processes. Show
# that tools/check.sh rejects the log of a real Godot process that logged a
# SCRIPT ERROR and accepts a clean one, and that Log's counter agrees.
set -uo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT_BIN:-godot}"
mkdir -p reports && touch reports/.gdignore
FIXTURE="res://tests/net/fixtures/emit_error.gd"
GOOD="reports/net_process_good.log"
BAD="reports/net_process_bad.log"

"$GODOT" --headless -s "$FIXTURE" > "$GOOD" 2>&1 || { echo "net-harness: clean process failed"; tail -20 "$GOOD"; exit 1; }
"$GODOT" --headless -s "$FIXTURE" -- --error > "$BAD" 2>&1
[ -f "$BAD" ] || { echo "net-harness: error process wrote no log"; exit 1; }

grep -q 'log_script_errors=0' "$GOOD" || { echo "net-harness: Log counted an error in a clean process"; cat "$GOOD"; exit 1; }
grep -q 'SCRIPT ERROR' "$BAD" || { echo "net-harness: fixture did not log a real script error"; cat "$BAD"; exit 1; }
grep -q 'log_script_errors=1' "$BAD" || { echo "net-harness: Log did not count the script error"; cat "$BAD"; exit 1; }

bash tools/check.sh --scan-log "$GOOD" > /dev/null || { echo "net-harness: harness rejected a clean process log"; cat "$GOOD"; exit 1; }
if bash tools/check.sh --scan-log "$BAD" > /dev/null; then
  echo "net-harness: harness accepted a log with a script error"; exit 1
fi
echo "net-harness: clean process log accepted, script-error log rejected, Log counted 1"
