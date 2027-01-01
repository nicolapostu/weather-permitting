#!/usr/bin/env bash
# The one command that says whether the project is healthy. Exit 0 = healthy.
# usage: tools/check.sh              lint, unit, scene, network tests and 200 shifts on paper
#        tools/check.sh --quick      lint and unit tests only (run by the Stop hook)
#        tools/check.sh --scan-log F exit 1 if log file F has a SCRIPT ERROR in it
set -uo pipefail
CALLER_PWD="$PWD"
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"
QUICK=0; [ "${1:-}" = "--quick" ] && QUICK=1
BALANCE_PID=""
fail() {
  # A failing step must not leave the paper shifts still writing reports/balance*:
  # the next run would start beside them and read their half-written files.
  [ -n "$BALANCE_PID" ] && wait "$BALANCE_PID" 2>/dev/null
  echo "check: FAILED at $1"; exit 1
}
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

# 4. P1.10 whole shifts on paper. The full run is one process per player count,
#    started together, and its rows are merged in player order, which gives the
#    same files as one process playing all four. Two more processes play the
#    same short run of all four player counts and their files must agree byte
#    for byte: that is the guard against anything a seed does not fix. The
#    step starts beside the unit tests and is collected at step 7. The unit
#    tests are the longest step and read nothing this one writes, so the six
#    processes cost no wall time of their own and the full check stays under a
#    minute. The full run writes reports/balance.csv and
#    reports/balance_shifts.csv. A missing, empty or short file fails.
hash_file() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}
run_balance() {
  local base="$1"; shift
  local tag; tag="$(basename "$base")"
  local tlim=(); command -v timeout >/dev/null && tlim=(timeout 120)
  local pids=() pid p code=0
  for p in 1 2 3 4; do
    rm -f "${base}_p${p}.csv" "${base}_p${p}_shifts.csv"
    ${tlim[@]+"${tlim[@]}"} "$GODOT" --headless -s res://tools/balance_run.gd -- "$@" --players="$p" --out="${base}_p$p.csv" > "reports/${tag}_p$p.log" 2>&1 &
    pids+=($!)
  done
  for pid in "${pids[@]}"; do wait "$pid" || code=1; done
  if [ "$code" -ne 0 ]; then tail -n 20 "reports/${tag}_p"*.log; fail "balance (a player count did not finish)"; fi
  for p in 1 2 3 4; do
    scan_script_errors "reports/${tag}_p$p.log" "balance"
    [ -s "${base}_p${p}.csv" ] || fail "balance (missing or empty ${base}_p${p}.csv)"
    [ -s "${base}_p${p}_shifts.csv" ] || fail "balance (missing or empty ${base}_p${p}_shifts.csv)"
  done
  head -1 "${base}_p1.csv" > "$base.csv"
  head -1 "${base}_p1_shifts.csv" > "${base}_shifts.csv"
  for p in 1 2 3 4; do
    tail -n +2 "${base}_p${p}.csv" >> "$base.csv"
    tail -n +2 "${base}_p${p}_shifts.csv" >> "${base}_shifts.csv"
  done
  [ -s "$base.csv" ] || fail "balance (missing or empty $base.csv)"
  [ -s "${base}_shifts.csv" ] || fail "balance (missing or empty ${base}_shifts.csv)"
  [ "$(wc -l < "$base.csv" | tr -d ' ')" -eq 5 ] || fail "balance ($base.csv does not have four player rows)"
  [ "$(wc -l < "${base}_shifts.csv" | tr -d ' ')" -eq 201 ] || fail "balance (${base}_shifts.csv does not have 200 shift rows)"
  rm -f "${base}_p"1.csv "${base}_p"2.csv "${base}_p"3.csv "${base}_p"4.csv
  rm -f "${base}_p"1_shifts.csv "${base}_p"2_shifts.csv "${base}_p"3_shifts.csv "${base}_p"4_shifts.csv
}
# One process plays all four player counts for a few shifts each: the short
# run whose two copies must agree.
run_short() {
  local out="$1"; shift
  local tlim=(); command -v timeout >/dev/null && tlim=(timeout 120)
  rm -f "$out" "${out%.csv}_shifts.csv"
  ${tlim[@]+"${tlim[@]}"} "$GODOT" --headless -s res://tools/balance_run.gd -- "$@" --out="$out" > "${out%.csv}.log" 2>&1
}
balance_fail() { echo "check: FAILED at balance $1"; exit 1; }
run_balance_step() {
  BALANCE_PID=""   # this is the background copy: it must not wait for itself
  local started=$SECONDS
  run_balance reports/balance &
  local full_pid=$!
  run_short reports/balance_a.csv --shifts=12 &
  local a_pid=$!
  run_short reports/balance_b.csv --shifts=12 &
  local b_pid=$!
  local full_code=0 a_code=0 b_code=0
  wait "$full_pid" || full_code=$?
  wait "$a_pid" || a_code=$?
  wait "$b_pid" || b_code=$?
  if [ "$full_code" -ne 0 ]; then
    tail -n 20 reports/balance_p*.log
    # run_balance has already said why when a process log held a script error.
    grep -q '^check: FAILED' reports/balance.log || balance_fail "(the full run did not finish)"
    exit 1
  fi
  if [ "$a_code" -ne 0 ]; then tail -n 20 reports/balance_a.log; balance_fail "(the first short run did not finish)"; fi
  if [ "$b_code" -ne 0 ]; then tail -n 20 reports/balance_b.log; balance_fail "(the second short run did not finish)"; fi
  for log in reports/balance_a.log reports/balance_b.log; do scan_script_errors "$log" balance; done
  for f in reports/balance_a.csv reports/balance_a_shifts.csv reports/balance_b.csv reports/balance_b_shifts.csv; do
    [ -s "$f" ] || balance_fail "(missing or empty $f)"
  done
  cmp -s reports/balance_a.csv reports/balance_b.csv || balance_fail "(two short runs differ: balance.csv)"
  cmp -s reports/balance_a_shifts.csv reports/balance_b_shifts.csv || balance_fail "(two short runs differ: balance_shifts.csv)"
  echo "balance: two runs of 12 shifts for each player count agree byte for byte (balance.csv sha256 $(hash_file reports/balance_a.csv), balance_shifts.csv sha256 $(hash_file reports/balance_a_shifts.csv))"
  rm -f reports/balance_a.csv reports/balance_a_shifts.csv reports/balance_b.csv reports/balance_b_shifts.csv
  echo "balance: $(head -1 reports/balance.csv)"
  sed -n '2,5p' reports/balance.csv | sed 's/^/balance: /'
  echo "balance: $(wc -l < reports/balance_shifts.csv | tr -d ' ') lines in reports/balance_shifts.csv (header and rows)"
  echo "balance: wrote reports/balance.csv sha256 $(hash_file reports/balance.csv)"
  echo "balance: wrote reports/balance_shifts.csv sha256 $(hash_file reports/balance_shifts.csv)"
  echo "balance: OK ($((SECONDS - started)) s beside the unit tests)"
}
if [ "$QUICK" -eq 0 ]; then
  run_balance_step > reports/balance.log 2>&1 &
  BALANCE_PID=$!
fi

# 5. Tests. GUT exits 0 when a file fails to parse or nothing runs, so its exit
#    code alone proves nothing. Count what ran and compare it with the files.
#    --fixed-fps 60 stops the engine sleeping between physics ticks. A scene
#    test that waits on 450 ticks costs 7.5 s of wall time without it (the
#    player file took 32 s, 2 s with the flag and the same lines); every tick
#    is still 1/60 s.
run_gut() {
  local dir="$1" xml="reports/$2.xml" log="reports/$2.log"
  [ -d "$dir" ] || return 0
  local files; files="$(find "$dir" -name 'test_*.gd' | wc -l | tr -d ' ')"
  [ "$files" -gt 0 ] || return 0
  rm -f "$xml"
  "$GODOT" --headless --fixed-fps 60 -s addons/gut/gut_cmdln.gd -gdir="res://$dir" -ginclude_subdirs -gexit \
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

# 6. Network tests: real processes on localhost, no Steam needed.
LIMIT=(); command -v timeout >/dev/null && LIMIT=(timeout 300)   # macOS has no timeout
for t in tests/net/*.sh; do
  [ -e "$t" ] || continue
  name="$(basename "$t" .sh)"
  ${LIMIT[@]+"${LIMIT[@]}"} bash "$t" > "reports/$name.log" 2>&1 || { tail -40 "reports/$name.log"; fail "$name"; }
  scan_script_errors "reports/$name.log" "$name"
  echo "$name: OK"
done

# 7. The paper shifts that have been playing since the unit tests started.
if ! wait "$BALANCE_PID"; then
  cat reports/balance.log
  grep -q '^check: FAILED' reports/balance.log || echo "check: FAILED at balance"
  exit 1
fi
BALANCE_PID=""
cat reports/balance.log
touch reports/.last-green
echo "check: OK"
