#!/usr/bin/env python3
"""Synthesise the ERROR world's ambience loop (the Hollow One's ending):
a low uneasy drone, wind that swells and fades, far-off metal scrapes and a
faint high whine. Writes quest/data/sfx/hollow_ambience.wav (16-bit mono).
Run from the repo root:  python3 tools/make_hollow_audio.py
"""
import math
import random
import struct
import wave

RATE = 22050
LOOP = 12.0
XFADE = 0.6
TAU = math.tau


def main():
    rng = random.Random(13)
    n = int(RATE * LOOP)
    x = int(RATE * XFADE)
    total = n + x
    out = [0.0] * total
    # wind: low-passed noise with slow swells
    lp = 0.0
    lp2 = 0.0
    # scrapes: resonant noise bursts at a few random moments
    scrapes = [(rng.uniform(0.5, LOOP - 1.0), rng.uniform(600, 1300)) for _ in range(3)]
    res = [[0.0, 0.0] for _ in scrapes]
    for i in range(total):
        t = i / RATE
        am = 0.75 + 0.25 * math.sin(TAU * 0.07 * t)
        drone = am * (0.45 * math.sin(TAU * 38 * t) + 0.32 * math.sin(TAU * 41.3 * t) + 0.16 * math.sin(TAU * 57 * t))
        noise = rng.uniform(-1.0, 1.0)
        lp += (noise - lp) * 0.02
        lp2 += (lp - lp2) * 0.05
        swell = 0.5 + 0.5 * math.sin(TAU * 0.11 * t) * math.sin(TAU * 0.05 * t + 1.0)
        wind = lp2 * 9.0 * swell
        scrape = 0.0
        for k, (st, f) in enumerate(scrapes):
            u = t - st
            if 0.0 <= u < 1.2:
                env = math.sin(math.pi * u / 1.2) ** 2
                # two-pole resonator driven by noise
                r = 0.995
                w = TAU * f * (1.0 + 0.05 * math.sin(TAU * 3.0 * u)) / RATE
                y0 = noise * 0.02 + 2 * r * math.cos(w) * res[k][0] - r * r * res[k][1]
                res[k][1] = res[k][0]
                res[k][0] = y0
                scrape += y0 * env
        whine = 0.05 * math.sin(TAU * (1900 + 12 * math.sin(TAU * 0.6 * t)) * t) * (0.5 + 0.5 * math.sin(TAU * 0.083 * t))
        out[i] = 0.55 * drone + 0.5 * wind + 0.35 * scrape + whine
    for i in range(x):  # fold the tail into the head so it loops smoothly
        k = i / x
        out[i] = out[i] * k + out[n + i] * (1 - k)
    out = out[:n]
    peak = max(1e-9, max(abs(v) for v in out))
    pcm = b"".join(struct.pack("<h", int(v / peak * 0.7 * 32000)) for v in out)
    with wave.open("quest/data/sfx/hollow_ambience.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm)
    print("wrote", n, "frames")


if __name__ == "__main__":
    main()
