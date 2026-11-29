#!/usr/bin/env python3
"""Synthesise the Christmas season's music loop: Jingle Bells (James Lord
Pierpont, 1857, public domain) as a music box with soft bass and sleigh
bells. Writes quest/data/sfx/xmas_music.wav (16-bit mono, 32 s loop).
Run from the repo root:  python3 tools/make_xmas_music.py
"""
import math
import random
import struct
import wave

RATE = 22050
BEAT = 0.5          # 120 bpm
TAU = math.tau
N = {"G4": 392.0, "A4": 440.0, "B4": 493.88, "C5": 523.25, "D5": 587.33, "G3": 196.0}
# (note, beats) for the chorus, 16 bars of 4/4
VERSE = [("B4", 1), ("B4", 1), ("B4", 2), ("B4", 1), ("B4", 1), ("B4", 2),
         ("B4", 1), ("D5", 1), ("G4", 1.5), ("A4", 0.5), ("B4", 4),
         ("C5", 1), ("C5", 1), ("C5", 1.5), ("C5", 0.5), ("C5", 1), ("B4", 1), ("B4", 1), ("B4", 0.5), ("B4", 0.5)]
END1 = [("B4", 1), ("A4", 1), ("A4", 1), ("B4", 1), ("A4", 2), ("D5", 2)]
END2 = [("D5", 1), ("D5", 1), ("C5", 1), ("A4", 1), ("G4", 4)]
MELODY = VERSE + END1 + VERSE + END2
# bass root per bar
BASS = [196.0, 196.0, 196.0, 196.0, 261.63 / 2, 196.0, 220.0 / 2 * 2, 146.83,
        196.0, 196.0, 196.0, 196.0, 261.63 / 2, 196.0, 146.83, 196.0]


def main():
    rng = random.Random(25)
    total_beats = sum(b for _, b in MELODY)
    n = int(RATE * total_beats * BEAT)
    out = [0.0] * n
    t0 = 0.0
    for note, beats in MELODY:  # music box: bright, quickly fading tones
        f = N[note]
        start = int(t0 * RATE)
        length = int(min(2.5, beats * BEAT + 1.2) * RATE)
        for i in range(length):
            j = start + i
            if j >= n:
                j -= n  # ring over the loop seam into the start
            t = i / RATE
            env = math.exp(-t * 3.2) * min(1.0, t * 400)
            out[j] += env * (math.sin(TAU * f * t) + 0.35 * math.sin(TAU * f * 2.0 * t) + 0.12 * math.sin(TAU * f * 3.01 * t))
        t0 += beats * BEAT
    for bar, f in enumerate(BASS):  # soft bass on beats 1 and 3
        for half in range(2):
            start = int((bar * 4 + half * 2) * BEAT * RATE)
            for i in range(int(0.9 * RATE)):
                t = i / RATE
                env = math.exp(-t * 4.0) * min(1.0, t * 200)
                out[(start + i) % n] += 0.35 * env * math.sin(TAU * f * t)
    for k in range(int(total_beats * 2)):  # sleigh bells on every eighth
        start = int(k * BEAT * 0.5 * RATE)
        loud = 0.22 if k % 2 == 0 else 0.12
        freqs = [rng.uniform(3800, 7200) for _ in range(4)]
        for i in range(int(0.12 * RATE)):
            t = i / RATE
            env = math.exp(-t * 45.0)
            s = sum(math.sin(TAU * fr * t) for fr in freqs) / 4 + rng.uniform(-0.5, 0.5)
            out[(start + i) % n] += loud * env * s
    peak = max(1e-9, max(abs(v) for v in out))
    pcm = b"".join(struct.pack("<h", int(v / peak * 0.75 * 32000)) for v in out)
    with wave.open("quest/data/sfx/xmas_music.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm)
    print("wrote", n, "frames,", total_beats, "beats")


if __name__ == "__main__":
    main()
