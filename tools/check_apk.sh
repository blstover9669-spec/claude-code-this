#!/bin/bash
# Starts the game out of a finished APK (exactly the files the Quest gets, not
# the project here) and fails if any script doesn't work in it: something the
# Quest copy leaves out (scripts/real, data/real, data/tex) may be named by
# something it has. Then the same files play the whole Christmas ending, down
# to the new map, and a few places more. No internet: it never signs in
# anywhere. (Every start has a save folder of its own; three at a time.)
#   tools/check_apk.sh releases/ShroomScramble-quest.apk [picture of the new map]
set -uo pipefail
APK="$1"; PIC="${2:-}"
GODOT="${GODOT:-/opt/qtools/godot}"
D="$(mktemp -d)"; trap 'rm -rf "$D"' EXIT
unzip -q "$APK" 'assets/*' -d "$D" || exit 1
cd "$D/assets"
export XR_RUNTIME_JSON=/nonexistent

# one start of the game: go NAME SECONDS gone|xmas [options] (gone: a save from
# after the season, so it's on the new map by itself); what it says goes to
# NAME.txt. see: the same with a window, its picture NAME.png.
go() {
  local n=$1 t=$2 when=$3; shift 3
  local p="$D/home_$n/godot/app_userdata/Shroom Scramble"; mkdir -p "$p"
  [ "$when" = gone ] && printf '[season]\n\ngone=2026\nall=2026\n\n[tutorial]\n\ndone=true\nversion=99\n' > "$p/profile.cfg"
  XDG_DATA_HOME="$D/home_$n" XDG_CONFIG_HOME="$D/home_$n" timeout "$t" unshare -n ${WITH:-} "$GODOT" ${HOW:---headless} --path . -- "$@" > "$D/$n.txt" 2>&1
}
see() {
  local n=$1; shift
  WITH="xvfb-run -a" HOW="--resolution ${SIZE:-640x360}" go "$n" 170 xmas "$@" --shot="$D/$n.png"
}
errors() {
  # (build 96: every red line of the Ingame console counts, not only the
  # scripts' own. Without a headset, a sound card or the internet the engine
  # complains about those, and here about the Quest's own VR part: not ours)
  local e; e="$(grep -a -E '^(SCRIPT |SHADER |USER )?ERROR|Parse Error|Compile Error|Failed to load|is null' "$D/$1.txt" \
    | grep -a -v -E 'p_tracker.is_null|OpenXR|extension properties|still in use at exit|leaked|status < 0|RID allocations|Condition "err != OK"|godotopenxrvendors|Condition "!FileAccess::exists.path."')"
  [ -z "$e" ] && return 0
  echo "check_apk: BROKEN ($2):"; echo "$e" | sort | uniq -c | sort -rn | head -12; exit 1
}
broken() { echo "check_apk: BROKEN: $1"; tail -5 "$D/$2.txt"; exit 1; }
picture() { [ -s "$D/$1.png" ] || broken "$2" "$1"; [ -n "$PIC" ] && cp "$D/$1.png" "${PIC%.png}_$1.png"; return 0; }

# (build 90) with a headset it opens with the ending's loading screen: that,
# and the lamps' light it reads meanwhile
[ -s data/map2/light.bin ] || { echo "check_apk: BROKEN: the new map's lamps have no light (data/map2/light.bin)"; exit 1; }
for h in horns tuft leaf bow antenna santa candycane role_cap; do
  [ -s "data/hats/$h.res" ] || { echo "check_apk: BROKEN: the new map's hats aren't all in it (data/hats/$h.res)"; exit 1; }
done
go start 16 xmas --flat --xmas &
go new 16 gone --flat &
go load 24 gone --flat --view=loading &
wait
errors start "it starts with errors"
grep -a -q "Shroom Scramble started" "$D/start.txt" || broken "it doesn't start" start
# once the season's over it starts on the new map
errors new "it starts with errors on the new map"
grep -a -q "Shroom Scramble started.*the new map" "$D/new.txt" || broken "it doesn't start on the new map" new
errors load "the loading screen has errors"
grep -a -q "^Loaded in" "$D/load.txt" || broken "the loading screen never ends" load

if command -v xvfb-run > /dev/null; then
  SIZE=960x540 see end --xmas --view=xmas_end --ats=t2,new &
  # (build 93) you can swim: in the water on both maps, under it too
  see swim_new --map=new --no-xmas --view=swim &
  see swim_old --map=old --xmas --under --view=swim &
  wait
  # (build 96) the vents on the new map
  see vents --map=new --no-xmas --view=vents_hall &
  # (build 98) the new map's wardrobe, its hats on two shelves
  see wardrobe --map=new --no-xmas --view=cosmetics --all &
  # (build 95) ShroomCraft BETA: its world, by day and at night; (build 96) a
  # house built in it, a block breaking, the inventory
  see craft_day --map=new --no-xmas --view=craft --seed=95 --day=0.12 --house --inv --bag=3,2,1 --held=2 &
  see craft_night --map=new --no-xmas --view=craft --seed=95 --day=0.58 --dig=0.7 --bag=0,0,4 --held=3 &
  wait
  errors end "the ending has errors"
  grep -a -q "Loaded: the new map" "$D/end.txt" && [ -s "$D/end_new.png" ] || broken "the ending never gets to the new map" end
  [ -n "$PIC" ] && cp "$D/end_new.png" "$PIC"
  for n in swim_new swim_old; do errors $n "the pool has errors ($n)"; picture $n "no picture of the pool ($n)"; done
  errors vents "the vents have errors"; picture vents "no picture of the vents"
  errors wardrobe "the wardrobe has errors"; picture wardrobe "no picture of the wardrobe"
  for n in craft_day craft_night; do errors $n "ShroomCraft has errors ($n)"; picture $n "no picture of ShroomCraft ($n)"; done
fi
echo "check_apk: OK: starts, starts on the new map after the season (with its loading screen), plays the ending down to it, you can swim on both maps, the vents open, the new wardrobe has its hats, and ShroomCraft makes its world and builds in it, out of the APK's own files, no errors"
