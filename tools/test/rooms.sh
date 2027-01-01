#!/bin/bash
# Rooms with the owner, PICKLES, FIN, spiritB and others in them: two or three
# copies of the game at once, through a message board on this computer (no
# internet). Each group has its own little network, so they don't meet.
#   tools/test/rooms.sh [groups]    e.g. "2 9 12"; without: all of them
# (J= how many groups at once, 4; the logs: T=, /tmp/shroomrooms)
# Says what isn't true. All of them take some minutes: run it in the background.
T="${T:-/tmp/shroomrooms}"; t="$(cd "$(dirname "$0")" && pwd)"; G="${GODOT:-/opt/qtools/godot}"
if [ -z "${GROUP_NR:-}" ]; then
  mkdir -p "$T"; s=$(date +%s)
  for g in ${1:-2 3 5 6 7 8 9 10 11 12 13 15 16 17}; do rm -rf "$T/$g"; echo "$g"; done | xargs -P "${J:-4}" -I{} env GROUP_NR={} T="$T" unshare -rn "$0"
  echo "ROOMS: $(( $(date +%s) - s )) s"; exit
fi
n=$GROUP_NR; d="$T/$n"; mkdir -p "$d"; cd "$t/../../quest" || exit 1
python3 - <<'PY'
import fcntl, socket, struct
s = socket.socket(); r = struct.pack("16sh", b"lo", 0x1 | 0x40); fcntl.ioctl(s, 0x8914, r)
PY
python3 "$t/broker.py" 8883 > "$d/broker.txt" 2>&1 & B=$!; trap 'kill $B 2>/dev/null' EXIT; sleep 0.5
one() { # who, key, more options
  local w=$1 k=$2; shift 2
  XDG_DATA_HOME="$d/home" XDG_CONFIG_HOME="$d/home" XR_RUNTIME_JSON=/nonexistent timeout "${LIMIT:-200}" "$G" --headless --path . -- --selftest --only="mp$n$w" \
    --brokers=ws://127.0.0.1:8883/mqtt --idkey="user://mp${n}_$k.pem" --ownerfile="$d/owner.txt" "$@" > "$d/$w.txt" 2>&1
}
case $n in
  9) who="host watch snoop";; 10) who="host dev late";; 11) who="pickles dev other";; 12) who="boss play dev";;
  13) who="host fin other";; 15) who="boss pickles watch"; rm -rf /tmp/mp15ids;; 16) who="host join friend";; 17) who="host dev late";; *) who="host join";;
esac
# everyone's stamp first: they look for each other's at the start
u="$d/home/godot/app_userdata/Shroom Scramble"; mkdir -p "$u"
for w in $who; do
  k=$w; [ "$n$w" = 11pickles ] && k=pk
  openssl genrsa -traditional -out "$u/mp${n}_$k.pem" 2048 2> /dev/null
done
# (SAME=1: everybody's the same account, like a Quest and a PC logged in with it)
if [ -n "${SAME:-}" ]; then for f in "$u"/mp${n}_*.pem; do cp "$u/mp${n}_host.pem" "$f.x"; mv "$f.x" "$f"; done; fi
p=()
for w in $who; do
  k=$w; [ "$n$w" = 11pickles ] && k=pk
  x=(); [ "$n$w" = 7host ] && x=(--nonsaver)
  # (12: the one who unbans comes along later)
  { [ "$n$w" = 12dev ] && sleep 25; one "$w" "$k" "${x[@]}"; } & p+=($!)
done
wait "${p[@]}"
python3 - "$d" "$n" $who <<'PY'
import json, sys
d, n = sys.argv[1:3]; out = []; bad = 0; checks = 0
for w in sys.argv[3:]:
    t = open("%s/%s.txt" % (d, w), errors="replace").read()
    r = [json.loads(l.split(" ", 1)[1]) for l in t.split("\n") if l.startswith("SELFTEST_MP")]
    no = [k for q in r for k, v in q.items() if v is False]
    err = [l for l in t.split("\n") if "SCRIPT ERROR" in l]
    checks += sum(isinstance(v, bool) for q in r for v in q.values())
    if no or err or not r:
        bad += 1; out.append("   %s: %s%s%s" % (w, no, " errors: %s" % err[:2] if err else "", "" if r else " NOTHING SAID: " + t[-300:].replace("\n", " | ")))
print("ROOM %s (%s): %d checks, %s" % (n, ", ".join(sys.argv[3:]), checks, "OK" if not bad else "NOT OK\n" + "\n".join(out)), flush=True)
PY
