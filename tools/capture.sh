#!/usr/bin/env bash
# Screenshot of the snow test section from a fixed camera position (see
# tools/capture/capture.gd for the options), rendered with the Compatibility
# renderer at 1920x1080. Works headless on Linux through xvfb-run (software
# OpenGL: fine for pictures, not for frame rates).
#   tools/capture.sh out=$PWD/after.png
#   tools/capture.sh out=$PWD/before.png plain=1
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$(command -v godot4 || echo "$HOME/bin/godot4")}"
RES="${RES:-1920x1080}"
RUN=()
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run > /dev/null; then
	RUN=(xvfb-run -a -s "-screen 0 ${RES}x24")
fi
"${RUN[@]}" "$GODOT" --path . --rendering-driver opengl3 --resolution "$RES" --fixed-fps 60 \
	res://tools/capture/Capture.tscn -- "$@"
