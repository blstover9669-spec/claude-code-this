#!/bin/bash
# The PC game for everyone (Windows, SteamVR or keyboard and mouse), as a zip:
#   tools/build_pc.sh OUT.zip
# It's the same build as the APK: release both together. REAL SCRAMBLE's map,
# pictures and sounds aren't in it: the game gets them itself the first time
# (tools/real_pack.sh makes that file).
# Needs Python with pefile and Pillow (PY=...).
set -euo pipefail
R="$(cd "$(dirname "$0")/.." && pwd)"; G="${GODOT:-/opt/qtools/godot}"; PY="${PY:-python3}"; export XR_RUNTIME_JSON=/nonexistent
O="$(realpath -m "$1")"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; X="$T/ShroomScramble.exe"
"$G" --headless --path "$R/quest" --export-release WindowsPC "$X" > "$T/log" 2>&1 || { tail -5 "$T/log"; exit 1; }
"$PY" "$R/tools/exe_icon.py" "$X" "$R/quest/icon.png"
"$PY" - "$X" "$R" <<'P'
import re, struct, sys
d = open(sys.argv[1], 'rb').read()
# what's inside (the game's data is at the end of the .exe)
n = struct.unpack('<Q', d[-12:-4])[0]
at = len(d) - 12 - n
assert d[-4:] == b'GDPC' and d[at:at + 4] == b'GDPC', 'no game data in the .exe'
p = at + 96
names = {}
count = struct.unpack('<I', d[p:p + 4])[0]; p += 4
for _ in range(count):
    l = struct.unpack('<I', d[p:p + 4])[0]
    nm = d[p + 4:p + 4 + l].rstrip(b'\0').decode().replace('res://', ''); p += 4 + l
    names[nm] = struct.unpack('<QQ', d[p:p + 16]); p += 36
base = struct.unpack('<Q', d[at + 24:at + 32])[0]
bad = [x for x in names if x.startswith(('data/real/', 'tools/')) or re.search(r'keystore|\.pem$|\.key$|\.pass$', x)]
assert not bad, 'not for everyone: %s' % bad[:5]
pb = [x for x in names if x.endswith('project.binary')][0]
off, size = names[pb]
set_ = d[base + off:base + off + size] if d[base + off:base + off + 4] == b'ECFG' else d[at + base + off:at + base + off + size]
assert b'public' in set_ and b'owner_exe' not in set_, 'these are not the settings for everyone'
print('inside: %d files, %.0f MB' % (len(names), n / 1e6))
P
rm -f "$O"; (cd "$T" && zip -q -9 "$O" ShroomScramble.exe); ls -la "$O"
[ "$(stat -c %s "$O")" -lt 100000000 ] || { echo "build_pc: too big for GitHub (100 MB)"; exit 1; }
echo "build_pc: OK"
