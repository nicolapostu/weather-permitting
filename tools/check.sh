#!/usr/bin/env bash
# The one command that says whether the project is healthy. Exit 0 = healthy.
# usage: tools/check.sh              lint, unit, scene and network tests
#        tools/check.sh --quick      lint and unit tests only (run by the Stop hook)
#        tools/check.sh --scan-log F exit 1 if log file F has a SCRIPT ERROR in it
set -uo pipefail
CALLER_PWD="$PWD"
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"
QUICK=0; [ "${1:-}" = "--quick" ] && QUICK=1
fail() { echo "check: FAILED at $1"; exit 1; }
[ "$QUICK" -eq 1 ] && [ -n "${2:-}" ] && fail "usage (--quick takes no other argument)"
# Godot prints every script error as "SCRIPT ERROR: " and then a line "   at: ...".
# The colon and the space keep a message that only says the words apart from a
# real error. The text is not tied to the start of the line: a runner may have
# printed colour codes or a partial line just before it.
script_errors() { grep -A3 'SCRIPT ERROR: ' "$1" | head -20; }
# A step fails when its own log holds a script error. The log must be readable:
# grep calls an unreadable file "no match", which would pass a step in silence.
scan_script_errors() {
  [ -r "$1" ] || fail "$2 (cannot read the log $1)"
  if grep -q 'SCRIPT ERROR: ' "$1"; then script_errors "$1"; fail "$2 (script errors in the log)"; fi
}

# A log with a SCRIPT ERROR in it means the test failed, whoever logged it. This
# rule stands alone so a test can run it on a bad log made on purpose. It can
# only see what reaches the log it scans: a test that starts a Godot child and
# keeps its output must assert on that output itself.
if [ "${1:-}" = "--scan-log" ]; then
  scan="${2:-}"
  case "$scan" in /* | [A-Za-z]:* | \\*) ;; *) scan="$CALLER_PWD/$scan" ;; esac
  [ -f "$scan" ] || fail "--scan-log (no log file '${2:-}')"
  scan_script_errors "$scan" "--scan-log"
  echo "scan-log: clean (${2:-})"
  exit 0
fi
mkdir -p reports && touch reports/.gdignore   # keep Godot from importing what lands there

# 1. Pinned engine. A different version rewrites project files and breaks tests.
WANT="$(cat tools/godot-version.txt)"
HAVE="$("$GODOT" --version 2>/dev/null | tail -1)"
case "$HAVE" in "$WANT"*) ;; *) echo "check: need Godot $WANT, found '${HAVE:-nothing}'. Set GODOT_BIN."; exit 1 ;; esac

# 2. Import, so new class_name scripts and assets are known to the engine.
"$GODOT" --headless --import > reports/import.log 2>&1 || { tail -20 reports/import.log; fail import; }

# 3. Lint: every script, scene and resource must load.
"$GODOT" --headless -s tools/lint.gd > reports/lint.log 2>&1 || { grep -vE '^ +(at:|\[)|backtrace|^$' reports/lint.log | tail -40; fail lint; }
grep '^lint:' reports/lint.log

# 4. Tests. GUT exits 0 when a file fails to parse or nothing runs, so its exit
#    code alone proves nothing. Count what ran and compare it with the files.
run_gut() {
  local dir="$1" xml="reports/$2.xml" log="reports/$2.log"
  [ -d "$dir" ] || return 0
  local files; files="$(find "$dir" -name 'test_*.gd' | wc -l | tr -d ' ')"
  [ "$files" -gt 0 ] || return 0
  rm -f "$xml"
  "$GODOT" --headless -s addons/gut/gut_cmdln.gd -gdir="res://$dir" -ginclude_subdirs -gexit \
    -gjunit_xml_file="res://$xml" > "$log" 2>&1
  local code=$?
  [ -f "$xml" ] || { tail -30 "$log"; fail "$2 (no report written)"; }
  local suites tests; suites="$(grep -c '<testsuite ' "$xml")"; tests="$(grep -c '<testcase ' "$xml")"
  echo "$2: $tests tests in $suites of $files files"
  [ "$code" -eq 0 ] && [ "$suites" -eq "$files" ] && [ "$tests" -gt 0 ] || { grep -vE '^ +(at:|\[)|backtrace' "$log" | tail -60; fail "$2"; }
  # A test that asserts nothing passes in GUT. It does not pass here.
  if grep -q 'Did not assert' "$log"; then grep -B3 'Did not assert' "$log" | tail -20; fail "$2 (a test asserts nothing)"; fi
  # GUT only blames errors raised inside a test. A SCRIPT ERROR logged anywhere in
  # the run (before_all, before_each, after_each, after_all, cleanup) still fails it.
  scan_script_errors "$log" "$2"
}
run_gut tests/unit unit
[ "$QUICK" -eq 1 ] && { touch reports/.last-green; echo "check: OK (quick)"; exit 0; }
run_gut tests/scene scene

# 5. Network tests: real processes on localhost, no Steam needed.
LIMIT=(); command -v timeout >/dev/null && LIMIT=(timeout 300)   # macOS has no timeout
for t in tests/net/*.sh; do
  [ -e "$t" ] || continue
  name="$(basename "$t" .sh)"
  ${LIMIT[@]+"${LIMIT[@]}"} bash "$t" > "reports/$name.log" 2>&1 || { tail -40 "reports/$name.log"; fail "$name"; }
  scan_script_errors "reports/$name.log" "$name"
  echo "$name: OK"
done
touch reports/.last-green
echo "check: OK"
