"""The way from the game to GUS, from anywhere (1.2): over the same free message
servers the game's online rooms use (MQTT over WebSockets). Both sides only call
out, so there's no tunnel and nothing on this PC has to be opened.

Anybody can use those servers, so nobody there may read or fake anything: every
letter is locked (AES-256) and signed (HMAC-SHA256) with keys made from the
owner's key. Only this PC, the owner's Cloudflare and the owner's own game (which
gets them from there, signed in) have those.

(1.4) Whoever the owner lets see GUS (SEE GUS in the role giver) gets a key of
their own from Cloudflare: nobody can read what someone else says to him. In
front of their letters is their mark, 8 bytes, that says whose key it is.

The game's half of this is quest/scripts/chat_way.gd."""
import base64
import collections
import hashlib
import hmac
import json
import os
import secrets
import select
import socket
import ssl
import struct
import threading
import time

import numpy as np
from Crypto.Cipher import AES

SERVERS = [u for u in os.environ.get("GUS_SERVERS", "wss://broker.emqx.io:8084/mqtt,wss://broker.hivemq.com:8884/mqtt,wss://test.mosquitto.org:8081/mqtt").split(",") if u]
PREFIX = "shroomscramble/gus/"
PART = 12000  # a long letter goes in parts: those servers don't like big ones
MOST_PARTS = 60
NOTE, LETTER = 0, 1  # a quick note ("got it"), and what it's about


# ------------------------------------------------------ sound, a quarter as big

STEPS = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143,
    157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707,
    1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
    15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
MOVE = [-1, -1, -1, -1, 2, 4, 6, 8]
# (every step and code: how far it goes, and the next step)
GOES = [[((s >> 3) + (s if n & 4 else 0) + (s >> 1 if n & 2 else 0) + (s >> 2 if n & 1 else 0)) * (-1 if n & 8 else 1) for n in range(16)] for s in STEPS]
NEXT = [[min(88, max(0, i + MOVE[n & 7])) for n in range(16)] for i in range(89)]


def squeeze(pcm):
    """16 bit sound -> half a byte a sample, like the game's voice chat (IMA
    ADPCM, the first one low)."""
    x = np.frombuffer(pcm[:len(pcm) // 2 * 2], "<i2").tolist()
    if len(x) % 2:
        x.append(0)
    at, i, codes = 0, 0, bytearray(len(x))
    for k, s in enumerate(x):
        d = s - at
        n = min(7, (d << 2) // STEPS[i]) if d >= 0 else 8 | min(7, (-d << 2) // STEPS[i])
        at += GOES[i][n]
        at = 32767 if at > 32767 else -32768 if at < -32768 else at
        i = NEXT[i][n]
        codes[k] = n
    c = np.frombuffer(codes, np.uint8)
    return (c[0::2] | (c[1::2] << 4)).tobytes()


def unsqueeze(b, at=0, i=0):
    """And back, from where the talking started (the last sample, the step)."""
    b = np.frombuffer(b, np.uint8)
    c = np.empty(len(b) * 2, np.uint8)
    c[0::2], c[1::2] = b & 15, b >> 4
    at, i, out = int(at), min(88, max(0, int(i))), []
    for n in c.tolist():
        at += GOES[i][n]
        at = 32767 if at > 32767 else -32768 if at < -32768 else at
        i = NEXT[i][n]
        out.append(at)
    return np.array(out, "<i2").tobytes()


# ----------------------------------------------------------- locked and signed

def way_of(key):
    """What the game gets of the key (Cloudflare makes the same out of it)."""
    return hmac.new(key.encode(), b"shroom-scramble gus way 1", hashlib.sha256).digest()


def person_of(way, mark):
    """The key of whoever has this mark (Cloudflare makes the same one)."""
    return hmac.new(way, b"person " + mark.hex().encode(), hashlib.sha256).digest()


class Box:
    """Closes and opens letters. Two sides: b"q" to GUS, b"a" to the game."""

    def __init__(self, way):
        def k(what):
            return hmac.new(way, what, hashlib.sha256).digest()
        self.topic = PREFIX + k(b"topic").hex()[:32]
        self.lock, self.sign = k(b"lock"), k(b"sign")

    def close(self, side, name, d, sound=b"", kind=LETTER):
        """A letter -> its parts, ready to send."""
        j = json.dumps(d, separators=(",", ":")).encode()
        whole = struct.pack("<I", len(j)) + j + sound
        n = max(1, -(-len(whole) // PART))
        if n > MOST_PARTS:
            raise ValueError("too long")
        out = []
        for i in range(n):
            p = name + bytes([kind, i, n]) + whole[i * PART:(i + 1) * PART]
            fill = 16 - len(p) % 16
            iv = os.urandom(16)
            c = iv + AES.new(self.lock, AES.MODE_CBC, iv).encrypt(p + bytes([fill]) * fill)
            out.append(c + hmac.new(self.sign, side + c, hashlib.sha256).digest())
        return out

    def open(self, side, b):
        """One part -> (name, kind, which, of how many, bytes); None: not ours."""
        if len(b) < 64 or len(b) > PART + 200 or len(b) % 16:
            return None
        if not hmac.compare_digest(hmac.new(self.sign, side + b[:-32], hashlib.sha256).digest(), b[-32:]):
            return None
        p = AES.new(self.lock, AES.MODE_CBC, b[:16]).decrypt(b[16:-32])
        p = p[:-p[-1]]
        return p[:8], p[8], p[9], p[10], p[11:]


def unpack(whole):
    n = struct.unpack("<I", whole[:4])[0]
    return json.loads(whole[4:4 + n]), whole[4 + n:]


# ------------------------------------------------------------------ the servers

def tls(strict=True):
    c = ssl.create_default_context()
    try:
        import certifi  # (a new Windows doesn't know everybody yet)
        c.load_verify_locations(certifi.where())
    except (ImportError, OSError):
        pass
    if not strict:
        c.check_hostname = False
        c.verify_mode = ssl.CERT_NONE
    return c


class Line(threading.Thread):
    """One server. It counts as good only when a letter he sent himself over it
    came back: then the game's letters get here, too."""

    def __init__(self, url, way, side="q"):
        super().__init__(daemon=True)
        self.url, self.way = url, way
        self.side, self.hears = side.encode(), way.box.topic + "/" + side
        self.host = url.split("://")[1].split("/")[0].rsplit(":", 1)[0]
        self.good = 0.0
        self.why = "still connecting"
        self.strict = True
        self.sock = None
        self.out = collections.deque()
        self.off = threading.Event()
        self.wake_r, self.wake_w = socket.socketpair()
        self.wake_r.setblocking(False)

    # --- from other threads

    def put(self, topic, packet):
        self.out.append(self.mqtt(0x30, self.text(topic) + packet))
        self.wake()

    def wake(self):
        try:
            self.wake_w.send(b"x")
        except OSError:
            pass

    def stop(self):
        self.off.set()
        self.wake()

    # --- its own thread

    def run(self):
        # (some networks only let one of the two doors through)
        doors = [self.url] + (["mqtts://%s:8883" % self.host] if self.url.startswith("wss:") else [])
        n, wait = 0, 1.0
        while not self.off.is_set():
            t = time.time()
            try:
                self.connect(doors[n % len(doors)])
                self.listen()
            except ssl.SSLCertVerificationError as e:
                # (a virus scanner in between, or this PC's clock is wrong. The
                # letters are locked by ourselves, so it's safe anyway)
                self.why = "certificate: %s" % (e.verify_message or e)
                if self.strict:
                    self.strict = False
                    continue
            except (OSError, ValueError, IndexError) as e:
                self.why = str(e) or type(e).__name__
            was, self.good = self.good, 0.0
            self.out.clear()  # (too late for those: the game asks again)
            try:
                if self.sock:
                    self.sock.close()
            except OSError:
                pass
            self.sock = None
            if not was:
                n += 1
            wait = 1.0 if was and time.time() - t > 30 else min(30.0, wait * 1.7)
            self.off.wait(wait)

    def connect(self, url):
        kind, rest = url.split("://")
        spot, _, path = rest.partition("/")
        host, port = spot.rsplit(":", 1)
        s = socket.create_connection((host, int(port)), timeout=10)
        self.sock = s
        s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        if kind in ("wss", "mqtts"):
            s = self.sock = tls(self.strict).wrap_socket(s, server_hostname=host)
        self.web, left = kind in ("ws", "wss"), b""
        if self.web:
            s.sendall(("GET /%s HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: %s\r\n"
                "Sec-WebSocket-Version: 13\r\nSec-WebSocket-Protocol: mqtt\r\n\r\n" % (path, spot, base64.b64encode(os.urandom(16)).decode())).encode())
            while b"\r\n\r\n" not in left:
                b = s.recv(4096)
                if not b or len(left) > 16384:
                    raise OSError("hung up")
                left += b
            head, left = left.split(b"\r\n\r\n", 1)
            first = head.split(b"\r\n")[0].decode("latin-1")
            if " 101" not in first:
                raise OSError("said " + first[:60])
        self.raw, self.buf = bytearray(left), bytearray()
        self.heard = self.pinged = time.time()
        self.trying = None  # (his own letter: its name, when)
        self.ready = False
        self.send(self.mqtt(0x10, self.text("MQTT") + bytes([4, 2]) + struct.pack(">H", 60) + self.text("gus-" + secrets.token_hex(8))))

    def listen(self):
        s = self.sock
        while not self.off.is_set():
            now = time.time()
            while self.ready and self.out:
                self.send(self.out.popleft())
            if now - self.pinged > 20:
                self.pinged = now
                self.send(self.mqtt(0xC0, b""))
            if now - self.heard > 50:
                raise OSError("went quiet")
            if self.ready and (self.trying is None or now - self.trying[1] > 45):
                self.try_out(now)
            elif self.trying and self.good < self.trying[1] and now - self.trying[1] > 12:
                raise OSError("nothing comes back")
            if not (isinstance(s, ssl.SSLSocket) and s.pending()):
                r = select.select([s, self.wake_r], [], [], 1.0)[0]
                if self.wake_r in r:
                    self.wake_r.recv(4096)
                if s not in r:
                    continue
            s.settimeout(0.5)
            try:
                b = s.recv(65536)
            except (TimeoutError, ssl.SSLWantReadError):
                continue  # (only a bit of it is here yet)
            if not b:
                raise OSError("hung up")
            self.heard = time.time()
            if self.web:
                self.raw += b
                self.frames()
            else:
                self.buf += b
            self.packets()

    def try_out(self, now):
        name = secrets.token_bytes(8)
        self.trying = (name, now)
        self.send(self.mqtt(0x30, self.text(self.hears) + self.way.box.close(self.side, name, {"t": "probe"})[0]))

    def send(self, b):
        if self.web:
            b = self.frame(2, b)
        self.sock.settimeout(20)
        self.sock.sendall(b)

    @staticmethod
    def frame(op, d):
        n, key = len(d), os.urandom(4)
        head = bytes([0x80 | op]) + (bytes([0x80 | n]) if n < 126 else b"\xfe" + struct.pack(">H", n) if n < 65536 else b"\xff" + struct.pack(">Q", n))
        over = (key * (n // 4 + 1))[:n]
        return head + key + (int.from_bytes(d, "big") ^ int.from_bytes(over, "big")).to_bytes(n, "big")

    @staticmethod
    def text(s):
        b = s.encode()
        return struct.pack(">H", len(b)) + b

    @staticmethod
    def mqtt(first, d):
        n, out = len(d), bytearray([first])
        while True:
            b, n = n % 128, n // 128
            out.append(b | (128 if n else 0))
            if not n:
                return bytes(out) + d

    def frames(self):
        r = self.raw
        while len(r) >= 2:
            n, i = r[1] & 127, 2
            if n == 126:
                n, i = int.from_bytes(r[2:4], "big"), 4
            elif n == 127:
                n, i = int.from_bytes(r[2:10], "big"), 10
            if n > 4000000:
                raise OSError("nonsense")
            if len(r) < i or len(r) < i + n:
                return
            op, d = r[0] & 15, bytes(r[i:i + n])
            del r[:i + n]
            if op <= 2:
                self.buf += d
            elif op == 8:
                raise OSError("hung up")
            elif op == 9:
                self.sock.settimeout(20)
                self.sock.sendall(self.frame(10, d))

    def packets(self):
        b = self.buf
        while len(b) >= 2:
            n, i = 0, 1
            while True:
                if i >= len(b):
                    return
                n |= (b[i] & 127) << (7 * (i - 1))
                i += 1
                if not b[i - 1] & 128:
                    break
                if i > 4:
                    raise OSError("nonsense")
            if n > 4000000:
                raise OSError("nonsense")
            if len(b) < i + n:
                return
            first, d = b[0], bytes(b[i:i + n])
            del b[:i + n]
            kind = first >> 4
            if kind == 2:  # connected
                if d[1]:
                    raise OSError("said no (%d)" % d[1])
                self.send(self.mqtt(0x82, b"\0\1" + self.text(self.hears) + b"\0"))
            elif kind == 9:  # listening
                if d[2] > 2:
                    raise OSError("doesn't let him listen")
                self.ready = True
            elif kind == 3:
                k = 2 + struct.unpack(">H", d[:2])[0] + (2 if first & 6 else 0)
                self.way.got(self, d[k:])


class Way:
    """All the servers at once, and what's said over them.
    answer(d, sound, mark) -> (d, sound) thinks of an answer (it may take a while);
    awake() -> (is he, why not); found(d, mark): a game asked for him. mark: who
    it is (b"" is the owner)."""

    def __init__(self, key, answer, awake, found, servers=None):
        self.key, self.answer, self.awake, self.found = key, answer, awake, found
        self.box = Box(way_of(key))
        self.boxes = collections.OrderedDict()  # everybody else's, by their mark
        self.session = secrets.token_hex(6)
        self.opened = time.time()
        self.lock = threading.Lock()
        self.coming, self.busy, self.done = {}, {}, collections.OrderedDict()
        self.lines = [Line(u, self) for u in (servers or SERVERS)]
        for l in self.lines:
            l.start()

    def good(self):
        now = time.time()
        return [l for l in self.lines if now - l.good < 75]

    def close(self):
        for l in self.lines:
            l.stop()

    def box_of(self, mark):
        if not mark:
            return self.box
        if mark not in self.boxes:
            self.boxes[mark] = Box(person_of(way_of(self.key), mark))
            while len(self.boxes) > 40:
                self.boxes.popitem(last=False)
        return self.boxes[mark]

    def note(self, line, who, d):
        box = self.box_of(who[0])
        for p in box.close(b"a", who[1], d, kind=NOTE):
            line.put(box.topic + "/a", p)

    def got(self, line, packet):
        """A part of a letter from a game (or his own, to try the line out)."""
        mark = b""
        o = self.box.open(b"q", packet)
        if o is None and len(packet) % 16 == 8:
            mark = packet[:8]
            o = Box(person_of(way_of(self.key), mark)).open(b"q", packet[8:]) if mark not in self.boxes else self.boxes[mark].open(b"q", packet[8:])
        if o is None or not 0 < o[3] <= MOST_PARTS or o[2] >= o[3]:
            return
        name, _, i, n, b = o
        who, now = (mark, name), time.time()
        with self.lock:
            for k in [k for k, v in self.coming.items() if now - v[0] > 40]:
                del self.coming[k]
            parts = self.coming.setdefault(who, (now, {}))[1]
            parts[i] = b
            if any(k not in parts for k in range(n)):
                return
            del self.coming[who]
            whole = b"".join(parts[k] for k in range(n))
        try:
            d, sound = unpack(whole)
        except (ValueError, struct.error):
            return
        t = d.get("t")
        if t == "probe":
            if line.trying and name == line.trying[0]:
                line.good = now
                line.why = ""
        elif t == "hello":
            up, why = self.awake()
            self.note(line, who, {"t": "hello", "on": up, "why": why, "s": self.session})
            self.found(d, mark)
        elif t == "talk":
            if d.get("s") != self.session:
                # (he was started again since: the game asks with the new one)
                return self.note(line, who, {"t": "old", "s": self.session})
            with self.lock:
                had, new = self.done.get(who), who not in self.done and who not in self.busy
                if not had:
                    self.busy[who] = line  # (the answer goes where it was asked last)
            self.note(line, who, {"t": "got"})
            if had:
                self.tell(line, mark, had)
            elif new:
                threading.Thread(target=self.think, args=(who, d, sound), daemon=True).start()

    def think(self, who, d, sound):
        try:
            a, s = self.answer(d, sound, who[0])
        except Exception as e:  # (he stays up, whatever it was)
            a, s = {"t": "no", "why": "GUS GOT CONFUSED", "oops": str(e)[:100]}, b""
        parts = self.box_of(who[0]).close(b"a", who[1], a, s)
        with self.lock:
            line = self.busy.pop(who)
            self.done[who] = parts
            while len(self.done) > 12:
                self.done.popitem(last=False)
        good = self.good()
        self.tell(line if line in good or not good else good[0], who[0], parts)

    def tell(self, line, mark, parts):
        for p in parts:
            line.put(self.box_of(mark).topic + "/a", p)
