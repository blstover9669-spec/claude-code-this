#!/usr/bin/env python3
"""A little message board (MQTT 3.1.1 over WebSocket, only what the game's
MqttClient speaks) on this computer, for tests with two copies of the game:
    python3 tools/test/broker.py [port]        ws://127.0.0.1:8883/mqtt
"""
import asyncio
import base64
import hashlib
import struct
import sys

clients = {}
retained = {}


def matches(sub, topic):
    a, b = sub.split("/"), topic.split("/")
    for i, p in enumerate(a):
        if p == "#":
            return True
        if i >= len(b) or (p != "+" and p != b[i]):
            return False
    return len(a) == len(b)


def pack(first, body):
    n, out = len(body), bytearray([first])
    while True:
        b, n = n % 128, n // 128
        out.append(b | (0x80 if n else 0))
        if not n:
            return bytes(out) + body


def frame(data, op=2):
    n = len(data)
    head = bytes([0x80 | op]) + (bytes([n]) if n < 126 else (b"\x7e" + struct.pack(">H", n) if n < 65536 else b"\x7f" + struct.pack(">Q", n)))
    return head + data


async def read_frame(r):
    a, b = await r.readexactly(2)
    n = b & 0x7F
    if n == 126:
        n = struct.unpack(">H", await r.readexactly(2))[0]
    elif n == 127:
        n = struct.unpack(">Q", await r.readexactly(8))[0]
    key = await r.readexactly(4) if b & 0x80 else b"\0\0\0\0"
    d = bytearray(await r.readexactly(n))
    for i in range(n):
        d[i] ^= key[i % 4]
    return a & 0x0F, bytes(d)


async def serve(r, w):
    head = (await r.readuntil(b"\r\n\r\n")).decode()
    key = [x.split(":", 1)[1].strip() for x in head.split("\r\n") if x.lower().startswith("sec-websocket-key")][0]
    ok = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
    w.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: %s\r\nSec-WebSocket-Protocol: mqtt\r\n\r\n" % ok).encode())
    subs, buf = set(), b""
    clients[w] = subs
    try:
        while True:
            op, d = await read_frame(r)
            if op == 8:
                break
            if op == 9:
                w.write(frame(d, 10))
                continue
            buf += d
            while len(buf) >= 2:
                n, m, i = 0, 1, 1
                while i < len(buf):
                    n += (buf[i] & 0x7F) * m
                    m *= 128
                    i += 1
                    if not buf[i - 1] & 0x80:
                        break
                if len(buf) < i + n:
                    break
                first, body, buf = buf[0], buf[i:i + n], buf[i + n:]
                kind = first >> 4
                if kind == 1:
                    w.write(frame(pack(0x20, b"\0\0")))
                elif kind == 3:
                    k = struct.unpack(">H", body[:2])[0]
                    topic, load = body[2:2 + k].decode(), body[2 + k:]
                    if first & 1:
                        if load:
                            retained[topic] = load
                        else:
                            retained.pop(topic, None)
                    msg = frame(pack(0x30, body))
                    for c, q in list(clients.items()):
                        if any(matches(s, topic) for s in q):
                            c.write(msg)
                elif kind == 8:
                    k = struct.unpack(">H", body[2:4])[0]
                    sub = body[4:4 + k].decode()
                    subs.add(sub)
                    w.write(frame(pack(0x90, body[:2] + b"\0")))
                    for t, load in list(retained.items()):
                        if matches(sub, t):
                            w.write(frame(pack(0x31, struct.pack(">H", len(t.encode())) + t.encode() + load)))
                elif kind == 10:
                    k = struct.unpack(">H", body[2:4])[0]
                    subs.discard(body[4:4 + k].decode())
                    w.write(frame(pack(0xB0, body[:2])))
                elif kind == 12:
                    w.write(frame(pack(0xD0, b"")))
                elif kind == 14:
                    return
    except (asyncio.IncompleteReadError, ConnectionError):
        pass
    finally:
        clients.pop(w, None)
        w.close()


async def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8883
    s = await asyncio.start_server(serve, "127.0.0.1", port)
    async with s:
        await s.serve_forever()


asyncio.run(main())
