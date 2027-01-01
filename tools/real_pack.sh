#!/bin/bash
# REAL SCRAMBLE's file for the PC game (releases/RealScramble-N.pack). Only
# when something in quest/data/real has changed: then N goes up in
# quest/scripts/real/real_pack.gd, and the numbers this prints go in there too.
#   tools/real_pack.sh OUT.pack
set -euo pipefail
R="$(cd "$(dirname "$0")/.." && pwd)"; G="${GODOT:-/opt/qtools/godot}"; PY="${PY:-python3}"; export XR_RUNTIME_JSON=/nonexistent
O="$(realpath -m "$1")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
"$G" --headless --path "$R/quest" --script res://tools/plain_map.gd -- "$T/map.scn" 2>/dev/null | grep PLAIN_MAP &
"$G" --headless --path "$R/quest" --export-pack WindowsSteamVR "$T/full.pck" > "$T/log" 2>&1 & wait
"$PY" "$R/tools/real_pack.py" "$T/full.pck" "$T/map.scn" "$O"; ls -la "$O"
