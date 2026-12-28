#!/bin/bash
# Two copies of the game play together through a message board on this computer
# (no internet): one hosts, one joins (then a private room, by its code).
#   tools/test/two_players.sh [host's language] [joiner's language]
# Says what isn't true. (About a minute: they wait for each other, one goes
# quiet for a while, and so on.)
[ -z "${IN_NS:-}" ] && exec env IN_NS=1 unshare -rn "$0" "$@"
t="$(cd "$(dirname "$0")" && pwd)"; cd "$t/../../quest"; G="${GODOT:-/opt/qtools/godot}"; d=$(mktemp -d)
python3 - <<'PY'
import fcntl, socket, struct
s = socket.socket(); r = struct.pack("16sh", b"lo", 0x1 | 0x40); fcntl.ioctl(s, 0x8914, r)
PY
python3 "$t/broker.py" 8883 > "$d/broker.txt" 2>&1 & B=$!; trap 'kill $B 2>/dev/null; rm -rf "$d"' EXIT; sleep 0.5
one() { XDG_DATA_HOME="$d/$1" XDG_CONFIG_HOME="$d/$1" XR_RUNTIME_JSON=/nonexistent timeout 110 "$G" --headless --path . -- --selftest --only=$1 --brokers=ws://127.0.0.1:${PORT:-8883}/mqtt --codefile="$d/code.txt" --lang=$2 > "$d/$1.txt" 2>&1; }
one mphost "${1:-en}" & one mpjoin "${2:-en}" & one mpprivhost "${1:-en}" & one mpprivjoin "${2:-en}" & wait %2 %3 %4 %5
python3 - "$d" <<'PY'
import glob, json, sys
bad = 0
for f in sorted(glob.glob(sys.argv[1] + "/mp*.txt")):
    t = open(f, errors="replace").read()
    r = [json.loads(l.split(" ", 1)[1]) for l in t.split("\n") if l.startswith("SELFTEST_MP")]
    no = [k for q in r for k, v in q.items() if v is False]
    err = [l for l in t.split("\n") if "SCRIPT ERROR" in l]
    bad += len(no) + len(err) + (0 if r else 1)
    print(f.split("/")[-1][:-4], "checks:", sum(isinstance(v, bool) for q in r for v in q.values()), "false:", no, "errors:", err[:3], {k: v for q in r for k, v in q.items() if k in ("their_name", "room_name", "ping_ms", "after_s", "closed_after_s", "status")})
    if not r:
        print(t[-900:])
print("TWO PLAYERS:", "OK" if bad == 0 else "%d wrong" % bad)
PY
