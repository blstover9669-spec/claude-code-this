#!/bin/bash
# The whole way to GUS, for real, without the internet: his program (gus.py, out
# of the Windows folder build_pc.py made) with /online and /key typed into it, a
# real message server (mosquitto, one of the rooms' three is one), the Worker's
# code (MF=folder with miniflare: in Cloudflare's own engine), and the game, which
# hears someone say "Hey Gus, how are you?".
#   whole.sh FOLDER_WITH_GUS_PY PYTHON [the game: godot]
# At the same time a friend the owner lets see him, and someone else; and then
# with GUS.cmd closed.
files=$1; py=$2; G="${3:-/opt/qtools/godot}"; t="$(cd "$(dirname "$0")" && pwd)"; d=$(mktemp -d /tmp/guswhole.XXXX); W=9911; P=9912; M=9913
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$d"' EXIT
S="ws://127.0.0.1:$M/mqtt"
printf "listener $M 127.0.0.1\nprotocol websockets\nallow_anonymous true\n" > "$d/m.conf"; mosquitto -c "$d/m.conf" > "$d/m.log" 2>&1 &
"$py" - "$files" "$d/say.f32" <<'PY' 2>/dev/null &
import sys, os, numpy as np, sherpa_onnx
v = os.path.join(sys.argv[1], "voice"); m = [f for f in os.listdir(v) if f.endswith(".onnx")][0]
a = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=v + "/" + m, tokens=v + "/tokens.txt", data_dir=v + "/espeak-ng-data")))).generate("Hey Gus, how are you?")
x = np.array(a.samples, np.float32); n = int(len(x) * 48000 / a.sample_rate)
np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x).astype("<f4").tofile(sys.argv[2])
PY
mkfifo "$d/typed"; ( GUS_KEEP="$d/keep" GUS_PORT=$P GUS_WORKER="http://127.0.0.1:$W" GUS_SERVERS="$S" "$py" -u "$files/gus.py" < "$d/typed" > "$d/gus.txt" 2>&1 ) & exec 7> "$d/typed"
for i in $(seq 1 120); do grep -q "Awake!" "$d/gus.txt" && break; sleep 0.25; done
echo "/online" >&7; echo "/key" >&7
for i in $(seq 1 40); do grep -q '"key"' "$d/keep/settings.json" 2>/dev/null && break; sleep 0.1; done
key=$("$py" -c "import json,sys; print(json.load(open(sys.argv[1]))['key'])" "$d/keep/settings.json")
node "$t/whole.mjs" $W "$key" "$d" > "$d/worker.txt" 2>&1 &
game() { XDG_DATA_HOME="$d/h$1" XDG_CONFIG_HOME="$d/h$1" XR_RUNTIME_JSON=/nonexistent timeout 60 "$G" --headless --path "$t/../../quest" -- --selftest --only=guslive --brokers=$S --worker=http://127.0.0.1:$W --ticket=$2 --say="$3" --name="$4" --guspass="$5" 2>&1 | grep -a "SELFTEST_GUS\|SCRIPT ERROR"; }
for i in $(seq 1 100); do grep -q "ONLINE!" "$d/gus.txt" && break; sleep 0.25; done
game 1 OWNERS-TICKET "$d/say.f32" SHRMONK > "$d/g1.txt" & a=$!; game 2 KIDS-TICKET "" KIDDY > "$d/g2.txt" & b=$!; game 4 FRIENDS-TICKET "$d/say.f32" PICKLES "$d/pass.json" > "$d/g4.txt" & c=$!; wait $a $b $c
echo "the owner:      $(cat "$d/g1.txt")"
echo "a friend who may: $(cat "$d/g4.txt")"
echo "someone else:   $(cat "$d/g2.txt")"
echo "/quit" >&7; sleep 1.5
echo "GUS.cmd closed: $(game 3 OWNERS-TICKET "")"
echo "--- his window"; sed "s/$key/(the key)/; s/\x1b\[[0-9;]*m//g" "$d/gus.txt" | grep -v "^ *$" | tail -20
echo "--- the Worker"; cat "$d/worker.txt"
