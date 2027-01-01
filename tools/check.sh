#!/usr/bin/env bash
# The one command that says whether the project is healthy. Exit 0 = healthy.
# usage: tools/check.sh           lint, unit, scene and network tests
#        tools/check.sh --quick   lint and unit tests only (run by the Stop hook)
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"
QUICK=0; [ "${1:-}" = "--quick" ] && QUICK=1
mkdir -p reports && touch reports/.gdignore   # keep Godot from importing what lands here
fail() { echo "check: FAILED at $1"; exit 1; }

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
  if grep -q 'SCRIPT ERROR' "reports/$name.log"; then grep -A3 'SCRIPT ERROR' "reports/$name.log" | head -20; fail "$name (script errors in the log)"; fi
  echo "$name: OK"
done
touch reports/.last-green
echo "check: OK"
