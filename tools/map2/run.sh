#!/bin/bash
# Builds the new map: tools/map2/run.sh [work dir]. Needs node and the "three"
# package (0.170) in <work dir>/node_modules.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${1:-/tmp/map2}"
mkdir -p "$WORK"
cp "$HERE"/*.mjs "$WORK/"
cd "$WORK"
SRC="$HERE/../../src" node lib.mjs
SRC="$HERE/../../src" node build.mjs
