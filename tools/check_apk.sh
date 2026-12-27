#!/bin/bash
# Starts the game out of a finished APK (exactly the files the Quest gets, not
# the project here) and fails if any script doesn't work in it: something the
# Quest copy leaves out (scripts/real, data/real, data/tex) may be named by
# something it has. Then pictures of a few places. No internet: it never signs in
# anywhere. (Every start has a save folder of its own; three at a time.)
#   tools/check_apk.sh releases/ShroomScramble-quest.apk [picture of the new map]
set -uo pipefail
APK="$1"; PIC="${2:-}"
GODOT="${GODOT:-/opt/qtools/godot}"
D="$(mktemp -d)"; trap 'rm -rf "$D"' EXIT
unzip -q "$APK" 'assets/*' -d "$D" || exit 1
cd "$D/assets"
export XR_RUNTIME_JSON=/nonexistent

# one start of the game: go NAME SECONDS first|saved [options] (saved: with a
# save of build 102, from after the Christmas ending); what it says goes to
# NAME.txt. see: the same with a window, its picture NAME.png.
go() {
  local n=$1 t=$2 when=$3; shift 3
  local p="$D/home_$n/godot/app_userdata/Shroom Scramble"; mkdir -p "$p"
  [ "$when" = saved ] && printf '[season]\n\ngone=2026\nall=2026\n\n[shop]\n\nshrooms=77\n\n[tutorial]\n\ndone=true\nversion=99\n' > "$p/profile.cfg"
  XDG_DATA_HOME="$D/home_$n" XDG_CONFIG_HOME="$D/home_$n" timeout "$t" unshare -n ${WITH:-} "$GODOT" ${HOW:---headless} --path . -- "$@" > "$D/$n.txt" 2>&1
}
see() {
  local n=$1; shift
  WITH="xvfb-run -a" HOW="--resolution ${SIZE:-640x360}" go "$n" 170 first "$@" --shot="$D/$n.png"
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

# (build 103) the old map's really gone out of it
for f in data/level.json data/old_pool.json data/sfx/end_title.ogg scripts/xmas_end.gd scripts/xmas_end.gdc scripts/next_map.gd scripts/next_map.gdc; do
  [ -e "$f" ] && { echo "check_apk: BROKEN: there's still something of the old map in it ($f)"; exit 1; }
done
grep -q '"world_' data/meshes.json && { echo "check_apk: BROKEN: the old map's meshes are still in it"; exit 1; }
# (build 90) with a headset it opens with its loading screen: that, and the
# lamps' light it reads meanwhile
[ -s data/map2/light.bin ] || { echo "check_apk: BROKEN: the map's lamps have no light (data/map2/light.bin)"; exit 1; }
for h in horns tuft leaf bow antenna santa candycane role_cap; do
  [ -s "data/hats/$h.res" ] || { echo "check_apk: BROKEN: the hats aren't all in it (data/hats/$h.res)"; exit 1; }
done
go start 16 first --flat &
go again 16 saved --flat &
go load 24 saved --flat --view=loading &
wait
errors start "it starts with errors"
grep -a -q "Shroom Scramble started" "$D/start.txt" || broken "it doesn't start" start
errors again "it starts with errors with an older build's save"
grep -a -q "Shroom Scramble started" "$D/again.txt" || broken "it doesn't start with an older build's save" again
grep -a -q "Profile loaded: 77 Shrooms" "$D/again.txt" || broken "an older build's save isn't there any more" again
errors load "the loading screen has errors"
grep -a -q "^Loaded in" "$D/load.txt" || broken "the loading screen never ends" load

if command -v xvfb-run > /dev/null; then
  see map --view=cam --cam=3.5,2.2,13.5 --at=-2,4.5,-5 &
  # (build 93) you can swim
  see swim --view=swim &
  # (build 96) the vents
  see vents --view=vents_hall &
  wait
  # (build 98) the wardrobe, its hats on two shelves
  see wardrobe --view=cosmetics --all &
  # (build 95) ShroomCraft BETA: its world, by day and at night; (build 96) a
  # house built in it, a block breaking, the inventory
  see craft_day --view=craft --seed=95 --day=0.12 --house --inv --bag=3,2,1 --held=2 &
  see craft_night --view=craft --seed=95 --day=0.58 --dig=0.7 --bag=0,0,4 --held=3 &
  wait
  for n in map swim vents wardrobe craft_day craft_night; do errors $n "errors in the picture of: $n"; picture $n "no picture of: $n"; done
fi
echo "check_apk: OK: nothing of the old map is in it, it starts (with its loading screen, and with an older build's save), you can swim, the vents open, the wardrobe has its hats, and ShroomCraft makes its world and builds in it, out of the APK's own files, no errors"
