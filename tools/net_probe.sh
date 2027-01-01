#!/usr/bin/env bash
# One host plus N clients as real processes on localhost. Exit 0 only if all agree.
# usage: tools/net_probe.sh [clients=3] [port=24555]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"
CLIENTS="${1:-3}"; PORT="${2:-24555}"
SCENE="res://spikes/net_probe.tscn"
pids=()
"$GODOT" --headless "$SCENE" -- --role=host --port="$PORT" --clients="$CLIENTS" & pids+=($!)
sleep 1
for _ in $(seq "$CLIENTS"); do
  "$GODOT" --headless "$SCENE" -- --role=client --port="$PORT" & pids+=($!)
done
fail=0
for pid in "${pids[@]}"; do wait "$pid" || fail=1; done
exit "$fail"
