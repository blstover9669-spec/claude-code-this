#!/bin/bash
# One picture of the game:  tools/test/shot.sh VIEW /somewhere/out.png [args...]
# (RES=1280x720; REAL=1: REAL SCRAMBLE, slow without a graphics card: add --frames=6)
v=$1; o=$2; shift 2; cd "$(dirname "$0")/../../quest"; G="${GODOT:-/opt/qtools/godot}"; h=$(mktemp -d); export XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h XR_RUNTIME_JSON=/nonexistent
m=gl_compatibility; x=(); [ -n "${REAL:-}" ] && { m=forward_plus; x=(--steamvr --real --slowsky --smallshadow --nowarm --nobots); }
timeout "${LIMIT:-150}" unshare -n xvfb-run -a -s "-screen 0 2560x1600x24" "$G" --path . --rendering-method $m --resolution "${RES:-1280x720}" -- --view="$v" --shot="$o" "${x[@]}" "$@" > "${o%.png}.log" 2>&1
rm -rf "$h"; grep -a "SCRIPT ERROR\|SHADER ERROR" -A2 "${o%.png}.log" | head -8; ls -la "$o" 2>/dev/null | cut -c24-120
