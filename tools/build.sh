#!/usr/bin/env bash
# Export release builds. usage: tools/build.sh [Windows|Linux|all]
# Needs the 4.8 export templates installed (see docs/YOUR_TASKS.md).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"
WHICH="${1:-all}"
export_one() {
  local preset="$1" out="$2"
  rm -rf "$(dirname "$out")"; mkdir -p "$(dirname "$out")"
  "$GODOT" --headless --export-release "$preset" "$out" > "reports/export-$preset.log" 2>&1 || true
  # Godot can report success without writing the file, so check for it.
  [ -s "$out" ] || { tail -30 "reports/export-$preset.log"; echo "build: FAILED $preset"; exit 1; }
  echo "build: $preset $(du -sh "$(dirname "$out")" | cut -f1)"
}
mkdir -p reports build && touch reports/.gdignore build/.gdignore
case "$WHICH" in
  Windows) export_one Windows build/windows/WeatherPermitting.exe ;;
  Linux)   export_one Linux build/linux/WeatherPermitting.x86_64 ;;
  all)     export_one Windows build/windows/WeatherPermitting.exe; export_one Linux build/linux/WeatherPermitting.x86_64 ;;
  *) echo "usage: tools/build.sh [Windows|Linux|all]"; exit 2 ;;
esac
