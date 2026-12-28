#!/bin/bash
# Do these scripts compile?  tools/test/chk.sh [-i] main level real/real_world ...
# (-i: import first, needed for new class names and sounds). Exit code 1 if not.
cd "$(dirname "$0")/../../quest"; G="${GODOT:-/opt/qtools/godot}"; T="${T:-/tmp/shroomtest}"; mkdir -p "$T"; export XR_RUNTIME_JSON=/nonexistent
if [ "${1:-}" = "-i" ]; then shift; timeout 100 "$G" --headless --path . --import > "$T/import.txt" 2>&1; grep -h "SCRIPT ERROR" -A2 "$T/import.txt" | head -12; fi
printf '%s\n' "$@" | xargs -P 4 -I{} bash -c 'n={}; timeout 60 "$0" --headless --path . --check-only --script "res://scripts/$n.gd" > "$1/chk_${n//\//_}.txt" 2>&1' "$G" "$T"
bad=0
for n in "$@"; do grep -h "Parse Error\|Compile Error" -A1 "$T/chk_${n//\//_}.txt" | grep -v "^--\|Could not resolve\|:0)" | sort -u | head -8 | grep . && { bad=1; echo "   ^ $n"; }; done
[ $bad = 0 ] && echo "scripts OK"; exit $bad
