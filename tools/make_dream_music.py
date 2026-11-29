#!/usr/bin/env python3
"""Synthesise the four weird-place music loops (one per glowshroom place) and
write them as raw 16-bit mono PCM for the Quest build:
  quest/data/dream_music.bin   (all tracks back to back)
  quest/data/dream_music.json  ([{name, offset, frames, rate}, ...])
Run from the repo root:  python3 tools/make_dream_music.py
"""
import json
import math
import random
import struct

RATE = 22050
LOOP = 9.6          # seconds per loop
XFADE = 0.5         # seconds blended over the seam so it loops smoothly
TAU = math.tau


def note(semitones_from_a4):
    return 440.0 * 2 ** (semitones_from_a4 / 12.0)


def render(fn):
    n = int(RATE * LOOP)
    x = int(RATE * XFADE)
    out = [fn(i / RATE) for i in range(n + x)]
    for i in range(x):  # fold the tail into the head
        k = i / x
        out[i] = out[i] * k + out[n + i] * (1 - k)
    out = out[:n]
    peak = max(1e-9, max(abs(v) for v in out))
    return [v / peak * 0.8 for v in out]


def env_decay(t, start, decay):
    u = t - start
    return 0.0 if u < 0 else math.exp(-u / decay) * min(1.0, u * 200)


def maze():
    """Buzzing ceiling lights + a slow, slightly out-of-tune music box."""
    rng = random.Random(1)
    seq = [0, 3, 7, 5, 3, 2, -1, 0, 7, 8, 7, 3]          # A minor-ish, a bit off
    notes = [(i * 0.8, note(seq[i % len(seq)] + rng.uniform(-0.18, 0.18))) for i in range(12)]

    def f(t):
        hum = 0.18 * (math.sin(TAU * 120 * t) + 0.35 * math.sin(TAU * 360 * t) + 0.15 * math.sin(TAU * 600 * t))
        hum *= 0.8 + 0.2 * math.sin(TAU * 0.37 * t)
        box = 0.0
        for (s, fr) in notes:
            e = env_decay(t, s, 0.9)
            if e > 1e-4:
                box += e * (math.sin(TAU * fr * t) + 0.3 * math.sin(TAU * fr * 2.01 * t))
        return hum + 0.55 * box
    return f


def tilted():
    """A wobbling, beating drone and stray wind chimes."""
    rng = random.Random(2)
    chimes = [(rng.uniform(0, LOOP), rng.uniform(1800, 3600)) for _ in range(9)]

    def f(t):
        w = 1.0 + 0.03 * math.sin(TAU * 0.3 * t)
        drone = math.sin(TAU * 110 * w * t) + math.sin(TAU * 112.5 * w * t) + 0.5 * math.sin(TAU * 165 * w * t)
        ch = 0.0
        for (s, fr) in chimes:
            e = env_decay(t, s, 0.5)
            if e > 1e-4:
                ch += e * math.sin(TAU * fr * t)
        return 0.35 * drone + 0.4 * ch
    return f


def upside():
    """Backwards-sounding swells on a whole-tone scale, and a tick-tock clock."""
    rng = random.Random(3)
    whole = [-9, -7, -5, -3, -1, 1]
    swells = [(i * 1.6, note(rng.choice(whole))) for i in range(6)]
    ticks = [(i * 0.5, 2400 if i % 2 == 0 else 1700) for i in range(int(LOOP / 0.5) + 1)]

    def f(t):
        s = 0.0
        for (st, fr) in swells:
            u = t - st
            if 0 <= u < 1.4:
                e = (u / 1.4) ** 2          # rises, then cuts off: sounds reversed
                s += e * (math.sin(TAU * fr * t) + 0.4 * math.sin(TAU * fr * 1.5 * t))
        tk = 0.0
        for (st, fr) in ticks:
            u = t - st
            if 0 <= u < 0.03:
                tk += math.exp(-u * 220) * math.sin(TAU * fr * t)
        return 0.6 * s + 0.5 * tk
    return f


def void():
    """A deep machine drone, gear clanks, and a high eerie hum."""
    rng = random.Random(4)
    clanks = [i * 1.2 + rng.uniform(-0.05, 0.05) for i in range(8)]

    def f(t):
        trem = 0.75 + 0.25 * math.sin(TAU * 0.25 * t)
        drone = trem * (math.sin(TAU * 41 * t) + 0.6 * math.sin(TAU * 82 * t) + 0.2 * math.sin(TAU * 123 * t))
        cl = 0.0
        for st in clanks:
            u = t - st
            if 0 <= u < 1.0:
                e = math.exp(-u * 6)
                cl += e * (math.sin(TAU * 523 * t) + 0.7 * math.sin(TAU * 1187 * t) + 0.5 * math.sin(TAU * 1879 * t))
                cl += math.exp(-u * 30) * math.sin(TAU * 60 * t) * 2.0
        swell = 0.5 + 0.5 * math.sin(TAU * 0.104 * t)
        pad = swell * (math.sin(TAU * 659 * t) + math.sin(TAU * 662 * t))
        return 0.5 * drone + 0.25 * cl + 0.18 * pad
    return f


def main():
    tracks = [("maze", maze()), ("tilted", tilted()), ("upside", upside()), ("void", void())]
    blob = bytearray()
    header = []
    for name, fn in tracks:
        pcm = render(fn)
        header.append({"name": name, "offset": len(blob), "frames": len(pcm), "rate": RATE})
        blob += b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32000)) for v in pcm)
    with open("quest/data/dream_music.bin", "wb") as f:
        f.write(blob)
    with open("quest/data/dream_music.json", "w") as f:
        json.dump(header, f)
    print("wrote", len(tracks), "tracks,", len(blob), "bytes")


if __name__ == "__main__":
    main()
