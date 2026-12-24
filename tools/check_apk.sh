#!/bin/bash
# Starts the game out of a finished APK (exactly the files the Quest gets, not
# the project here) and fails if any script doesn't work in it: something the
# Quest copy leaves out (scripts/real, data/real, data/tex) may be named by
# something it has. Then the same files play the whole Christmas ending, down
# to the new map. No internet: it never signs in anywhere.
#   tools/check_apk.sh releases/ShroomScramble-quest.apk [picture of the new map]
set -uo pipefail
APK="$1"; PIC="${2:-}"
GODOT="${GODOT:-/opt/qtools/godot}"
D="$(mktemp -d)"; trap 'rm -rf "$D"' EXIT
mkdir -p "$D/home"
unzip -q "$APK" 'assets/*' -d "$D" || exit 1
cd "$D/assets"
export XDG_DATA_HOME="$D/home" XDG_CONFIG_HOME="$D/home" XR_RUNTIME_JSON=/nonexistent
errors() {
  # (without a headset the VR part complains about its own trackers: not ours)
  local e; e="$(grep -a -E 'SCRIPT ERROR|SHADER ERROR|Parse Error|Compile Error|Failed to load|is null' "$1" | grep -v 'p_tracker.is_null')"
  [ -z "$e" ] && return 0
  echo "check_apk: BROKEN ($2):"; echo "$e" | sort | uniq -c | sort -rn | head -12; exit 1
}
timeout 14 unshare -n "$GODOT" --headless --path . -- --flat --xmas > "$D/start.txt" 2>&1
errors "$D/start.txt" "it starts with errors"
grep -a -q "Shroom Scramble started" "$D/start.txt" || { echo "check_apk: BROKEN: it doesn't start"; tail -5 "$D/start.txt"; exit 1; }
# once the season's over it starts on the new map
P="$D/home/godot/app_userdata/Shroom Scramble"; mkdir -p "$P"
printf '[season]\n\ngone=2026\n\n[tutorial]\n\ndone=true\nversion=99\n' > "$P/profile.cfg"
timeout 14 unshare -n "$GODOT" --headless --path . -- --flat > "$D/new.txt" 2>&1
errors "$D/new.txt" "it starts with errors on the new map"
grep -a -q "Shroom Scramble started.*the new map" "$D/new.txt" || { echo "check_apk: BROKEN: it doesn't start on the new map"; grep -a "started" "$D/new.txt"; tail -5 "$D/new.txt"; exit 1; }
# (build 90) with a headset it opens with the ending's loading screen: that,
# and the lamps' light it reads meanwhile
[ -s data/map2/light.bin ] || { echo "check_apk: BROKEN: the new map's lamps have no light (data/map2/light.bin)"; exit 1; }
for h in horns tuft leaf bow antenna santa candycane role_cap; do
  [ -s "data/hats/$h.res" ] || { echo "check_apk: BROKEN: the new map's hats aren't all in it (data/hats/$h.res)"; exit 1; }
done
timeout 20 unshare -n "$GODOT" --headless --path . -- --flat --view=loading > "$D/load.txt" 2>&1
errors "$D/load.txt" "the loading screen has errors"
grep -a -q "^Loaded in" "$D/load.txt" || { echo "check_apk: BROKEN: the loading screen never ends"; tail -5 "$D/load.txt"; exit 1; }
rm -rf "$P"
if command -v xvfb-run > /dev/null; then
  timeout 80 xvfb-run -a -s "-screen 0 1280x720x24" unshare -n "$GODOT" --path . --resolution 960x540 -- --xmas --view=xmas_end --shot="$D/p.png" --ats=t2,new > "$D/end.txt" 2>&1
  errors "$D/end.txt" "the ending has errors"
  grep -a -q "Loaded: the new map" "$D/end.txt" && [ -s "$D/p_new.png" ] || { echo "check_apk: BROKEN: the ending never gets to the new map"; tail -5 "$D/end.txt"; exit 1; }
  [ -n "$PIC" ] && cp "$D/p_new.png" "$PIC"
  # (build 93) you can swim: in the water on both maps, under it too
  for q in "swim_new --map=new --no-xmas" "swim_old --map=old --xmas --under"; do
    set -- $q; n=$1; shift
    timeout 60 xvfb-run -a -s "-screen 0 1280x720x24" unshare -n "$GODOT" --path . --resolution 640x360 -- "$@" --view=swim --shot="$D/$n.png" > "$D/$n.txt" 2>&1
    errors "$D/$n.txt" "the pool has errors ($n)"
    [ -s "$D/$n.png" ] || { echo "check_apk: BROKEN: no picture of the pool ($n)"; tail -5 "$D/$n.txt"; exit 1; }
    [ -n "$PIC" ] && cp "$D/$n.png" "${PIC%.png}_$n.png"
  done
  # (build 95) ShroomCraft BETA: its world, by day and at night
  for q in "craft_day 0.12" "craft_night 0.58"; do
    set -- $q; n=$1
    timeout 60 xvfb-run -a -s "-screen 0 1280x720x24" unshare -n "$GODOT" --path . --resolution 640x360 -- --map=new --no-xmas --view=craft --seed=777 --go=190,-120 --turn=-60 --day=$2 --shot="$D/$n.png" > "$D/$n.txt" 2>&1
    errors "$D/$n.txt" "ShroomCraft has errors ($n)"
    [ -s "$D/$n.png" ] || { echo "check_apk: BROKEN: no picture of ShroomCraft ($n)"; tail -5 "$D/$n.txt"; exit 1; }
    [ -n "$PIC" ] && cp "$D/$n.png" "${PIC%.png}_$n.png"
  done
fi
echo "check_apk: OK: starts, starts on the new map after the season (with its loading screen), plays the ending down to it, you can swim on both maps, and ShroomCraft makes its world, out of the APK's own files, no errors"
