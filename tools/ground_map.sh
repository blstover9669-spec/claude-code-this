#!/bin/bash
# Makes quest/data/ground.bin again (the ground GPU bots look at), from the
# real map, and a picture of it:  tools/ground_map.sh /somewhere/ground.png
cd "$(dirname "$0")/../quest"; h=$(mktemp -d)
XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h XR_RUNTIME_JSON=/nonexistent timeout 170 "${GODOT:-/opt/qtools/godot}" --headless --path . -- --view=groundmap --shot="${1:-/tmp/ground.png}" 2>&1 | grep -a "GROUND MAP\|ERROR" -A2 | head -12
rm -rf "$h"
