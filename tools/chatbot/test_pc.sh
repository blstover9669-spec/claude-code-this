#!/bin/bash
# GUS's PC program, tried out with real message servers (mosquitto, what
# test.mosquitto.org runs): test_pc.sh [FOLDER_WITH_GUS_PY [PYTHON COMMAND...]]
# (for the Windows Python: test_pc.sh 'Z:\opt\gus\win\GUS\files' w2.sh -- python.exe)
t="$(cd "$(dirname "$0")" && pwd)"; f="${1:-$t/pc}"; shift; d=$(mktemp -d /tmp/gustest.XXXX); chmod 755 "$d"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$d"' EXIT
cd "$d" || exit 1
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=GUS test" -addext "keyUsage=critical,keyCertSign,cRLSign" -keyout ca.key -out ca.pem 2> /dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=localhost" -keyout key.pem -out c.csr 2> /dev/null
openssl x509 -req -in c.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 30 -extfile <(printf "subjectAltName=DNS:localhost\nauthorityKeyIdentifier=keyid\nbasicConstraints=CA:FALSE\nkeyUsage=digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n") -out cert.pem 2> /dev/null
chmod 644 ./*
cat > m.conf <<END
per_listener_settings true
listener 19001 127.0.0.1
protocol websockets
allow_anonymous true
listener 19443 127.0.0.1
protocol websockets
allow_anonymous true
certfile $d/cert.pem
keyfile $d/key.pem
listener 8883 127.0.0.1
allow_anonymous true
certfile $d/cert.pem
keyfile $d/key.pem
END
mosquitto -c m.conf > m.log 2>&1 &
sleep 0.7
cp "$t/test_pc.py" "$d/"
if [ $# = 0 ]; then python3 test_pc.py "$f" "$d"; else "$@" "Z:${d//\//\\}\\test_pc.py" "$f" "Z:${d//\//\\}"; fi
c=$?; [ $c = 0 ] || tail -5 m.log; exit $c
