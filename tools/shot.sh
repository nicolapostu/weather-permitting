#!/usr/bin/env bash
# Render one scene to a PNG so it can be looked at.
# usage: tools/shot.sh res://path/scene.tscn out.png [frames=12] [WxH=1280x800]
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT_BIN:-godot}"
SCENE="$1"; OUT="$2"; FRAMES="${3:-12}"; SIZE="${4:-1280x800}"
mkdir -p reports && touch reports/.gdignore
mkdir -p "$(dirname "$OUT")"
case "$OUT" in /*|?:*) ABS="$OUT" ;; *) ABS="$PWD/$OUT" ;; esac
RUN=("$GODOT" --resolution "$SIZE" --audio-driver Dummy res://tools/shot.tscn -- "--scene=$SCENE" "--out=$ABS" "--frames=$FRAMES")
# No display (CI, containers, SSH): use a virtual one. Needs xvfb and mesa-vulkan-drivers.
if [ "$(uname -s)" = "Linux" ] && [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
  xvfb-run -a -s "-screen 0 ${SIZE}x24" "${RUN[@]}"
else
  "${RUN[@]}"
fi
