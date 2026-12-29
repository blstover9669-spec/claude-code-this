#!/bin/bash
# The whole way to GUS, for real, without the internet: his program (gus.py, out
# of the Windows folder build_pc.py made) with /online and /key typed into it, the
# Worker's code, and the game, which hears someone say "Hey Gus, how are you?".
#   whole.sh FOLDER_WITH_GUS_PY PYTHON [the game: godot]
# Then once more with someone else's sign-in, and with the PC off.
files=$1; py=$2; G="${3:-/opt/qtools/godot}"; t="$(cd "$(dirname "$0")" && pwd)"; d=$(mktemp -d); W=9911; P=9912
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$d"' EXIT
OWNER="WN3K7Q9X4RT8ZB3WP6HD"
printf '#!/bin/bash\necho "INF |  https://moss-rain-hat.trycloudflare.com  |"\nexec sleep 1000\n' > "$d/tunnel"; chmod +x "$d/tunnel"
"$py" - "$files" "$d/say.f32" <<'PY' 2>/dev/null
import sys, os, numpy as np, sherpa_onnx
v = os.path.join(sys.argv[1], "voice"); m = [f for f in os.listdir(v) if f.endswith(".onnx")][0]
a = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=v + "/" + m, tokens=v + "/tokens.txt", data_dir=v + "/espeak-ng-data")))).generate("Hey Gus, how are you?")
x = np.array(a.samples, np.float32); n = int(len(x) * 48000 / a.sample_rate)
np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x).astype("<f4").tofile(sys.argv[2])
PY
mkfifo "$d/typed"; ( GUS_KEEP="$d/keep" GUS_PORT=$P GUS_WORKER="http://127.0.0.1:$W" GUS_TUNNEL="$d/tunnel" "$py" -u "$files/gus.py" < "$d/typed" > "$d/gus.txt" 2>&1 ) & exec 7> "$d/typed"
for i in $(seq 1 120); do grep -q "Awake!" "$d/gus.txt" && break; sleep 0.5; done
echo "/online" >&7; echo "/key" >&7
for i in $(seq 1 40); do [ -s "$d/keep/settings.json" ] && break; sleep 0.25; done
key=$("$py" -c "import json,sys; print(json.load(open(sys.argv[1]))['key'])" "$d/keep/settings.json")
node "$t/whole.mjs" $W $P "$key" "$OWNER" > "$d/worker.txt" 2>&1 &
game() { XDG_DATA_HOME="$d/h$1" XDG_CONFIG_HOME="$d/h$1" XR_RUNTIME_JSON=/nonexistent timeout 100 "$G" --headless --path "$t/../../quest" -- --selftest --only=guslive --worker=http://127.0.0.1:$W --ticket=$2 --say="$3" 2>&1 | grep -a "SELFTEST_GUS\|SCRIPT ERROR"; }
for i in $(seq 1 100); do grep -q "ONLINE!" "$d/gus.txt" && break; sleep 0.5; done
echo "the owner:    $(game 1 OWNERS-TICKET "$d/say.f32")"
echo "someone else: $(game 2 KIDS-TICKET "")"
echo "/quit" >&7; sleep 2
echo "the PC off:   $(game 3 OWNERS-TICKET "")"
echo "--- his window"; sed "s/$key/(the key)/; s/\x1b\[[0-9;]*m//g" "$d/gus.txt" | tail -32
echo "--- the Worker"; cat "$d/worker.txt"
