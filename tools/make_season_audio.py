#!/usr/bin/env python3
"""(build 84) The sounds of the Christmas season's end, the presents and the
64 controller's games. All made here (numpy synthesis, nothing recorded or
borrowed; Jingle Bells is from 1857, so it belongs to everyone).

Needs numpy, scipy and ffmpeg (with libvorbis). From the repo root:
    python3 tools/make_season_audio.py [only names starting with ...]
"""
import os
import subprocess
import sys

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "quest", "data", "sfx")
ONLY = sys.argv[1:]
rng = np.random.default_rng(84)
made = []


def t_(d):
    return np.arange(int(SR * d)) / SR


def filt(x, kind, f, o=2):
    return signal.sosfilt(signal.butter(o, np.array(f) / (SR / 2), kind, output="sos"), x, axis=0)


def noise(d, ch=1):
    return rng.standard_normal((int(SR * d), ch) if ch > 1 else int(SR * d))


def env(d, a, r, k=1.0):
    t = t_(d)
    return np.clip(t / a, 0, 1) ** k * np.clip((d - t) / r, 0, 1) ** 1.5


def tone(f, d, shape="sine"):
    f = np.broadcast_to(np.asarray(f, float), (int(SR * d),))
    p = np.cumsum(f) / SR
    if shape == "sine":
        return np.sin(2 * np.pi * p)
    if shape == "tri":
        return 2 * np.abs(2 * (p % 1) - 1) - 1
    if shape == "square":
        return np.tanh(6 * np.sin(2 * np.pi * p))
    return 2 * (p % 1) - 1


def put(y, x, at, g=1.0):
    a = int(at * SR)
    n = min(len(x), len(y) - a)
    if n > 0:
        y[a:a + n] += x[:n] * g
    return y


def verb(x, d=1.2, mix=0.25, hp=300):
    """A small bright room."""
    n = int(SR * d)
    ir = rng.standard_normal((n, 2)) * np.exp(-np.arange(n) / SR / (d * 0.28))[:, None]
    ir = filt(ir, "high", hp)
    ir /= np.sqrt((ir ** 2).sum(0))
    s = x if x.ndim == 2 else np.stack([x, x], 1)
    w = np.stack([signal.fftconvolve(s[:, c], ir[:, c]) for c in range(2)], 1)
    y = np.zeros((len(w), 2))
    y[:len(s)] = s * (1 - mix * 0.4)
    return y + w * mix


def save(name, x, peak=0.8, q=4):
    if ONLY and not any(name.startswith(o) for o in ONLY):
        return
    x = np.asarray(x, float)
    x = x * (peak / np.abs(x).max())
    k = int(SR * 0.004)
    e = np.ones(len(x))
    e[-k:] = np.linspace(1, 0, k)
    e[:32] = np.linspace(0, 1, 32)
    x = x * (e if x.ndim == 1 else e[:, None])
    p = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(1 if x.ndim == 1 else 2), "-i", "-", "-map_metadata", "-1",
                    "-c:a", "libvorbis", "-q:a", str(q), p], input=x.astype(np.float32).tobytes(), check=True)
    made.append((name, len(x) / SR, os.path.getsize(p)))


def bell(f, d, k=0.35):
    t = t_(d)
    y = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t / (k * r)) for m, a, r in ((1, 1, 1), (2.76, 0.45, 0.6), (5.4, 0.22, 0.35), (8.9, 0.1, 0.2)))
    return y * np.clip(t / 0.002, 0, 1)


# --------------------------------------------------------------- the presents
d = 1.5
y = np.zeros(int(SR * d))
put(y, np.sin(2 * np.pi * np.cumsum(np.linspace(260, 900, int(SR * 0.09))) / SR) * np.exp(-t_(0.09) / 0.03), 0, 1.0)
put(y, filt(noise(0.12), "band", (900, 6000)) * np.exp(-t_(0.12) / 0.025), 0, 0.8)
for k, f in enumerate((1046.5, 1318.5, 1568, 2093, 2637, 3136)):
    put(y, bell(f, 1.0, 0.25), 0.08 + k * 0.055, 0.32)
save("gift_open", verb(y, 1.0, 0.25), 0.8)
d = 0.42
save("gift_no", (tone(np.where(t_(d) < 0.19, 185, 147), d, "square") * 0.6 + tone(np.where(t_(d) < 0.19, 92, 73), d, "tri")) * env(d, 0.01, 0.1) * np.where((t_(d) > 0.165) & (t_(d) < 0.2), 0.0, 1.0), 0.5)
# ------------------------------------------------------- the 64 controller's games
def chip(f, d, duty=0.25, k=0.25):
    t = t_(d)
    p = (f * t) % 1
    return np.where(p < duty, 1.0, -1.0) * np.exp(-t / k) * np.clip(t / 0.003, 0, 1)


y = np.zeros(int(SR * 1.5))
for k, f in enumerate((392, 523.3, 659.3, 784, 1046.5)):
    put(y, tone(f, 0.9, "tri") * np.exp(-t_(0.9) / 0.3), k * 0.09, 0.6)
    put(y, bell(f * 2, 0.8, 0.2), k * 0.09, 0.18)
save("tv_on", verb(y, 1.2, 0.3), 0.55)
save("tv_blip", chip(880, 0.07, 0.5, 0.03), 0.3)
save("tv_jump", filt(tone(np.linspace(260, 780, int(SR * 0.17)), 0.17, "square"), "low", 3500) * env(0.17, 0.004, 0.08), 0.35)
y = np.zeros(int(SR * 0.3))
put(y, chip(988, 0.09, 0.5, 0.06), 0)
put(y, chip(1319, 0.22, 0.5, 0.1), 0.07)
save("tv_catch", y, 0.35)
save("tv_miss", filt(tone(np.linspace(300, 90, int(SR * 0.3)), 0.3, "square"), "low", 2200) * env(0.3, 0.004, 0.12), 0.38)
y = np.zeros(int(SR * 1.3))
for k, f in enumerate((523.3, 466.2, 415.3, 349.2)):
    put(y, filt(chip(f, 0.4, 0.25, 0.18), "low", 4000), k * 0.2, 0.8)
save("tv_over", y, 0.4)
y = np.zeros(int(SR * 1.5))
for k, f in enumerate((523.3, 659.3, 784, 1046.5, 784, 1046.5)):
    put(y, filt(chip(f, 0.45, 0.25, 0.2), "low", 5000), (0, 0.11, 0.22, 0.33, 0.5, 0.61)[k], 0.8)
save("tv_win", y, 0.4)
# (build 101) PICKLE KART and SPACE BLASTER: a laser, a bang, a turbo, an engine
r101 = np.random.default_rng(101)
n101 = lambda d: r101.standard_normal(int(SR * d))
save("tv_zap", (tone(np.geomspace(2300, 330, int(SR * 0.16)), 0.16, "square") * 0.6 + tone(np.geomspace(3100, 500, int(SR * 0.16)), 0.16) * 0.5) * np.exp(-t_(0.16) / 0.055), 0.32)
y = filt(n101(0.75), "low", 1500) * np.exp(-t_(0.75) / 0.16) + tone(np.geomspace(150, 38, int(SR * 0.75)), 0.75) * np.exp(-t_(0.75) / 0.2) * 0.9
save("tv_boom", np.tanh(y * 1.6), 0.5)
y = filt(n101(0.9), "band", [500, 4200]) * env(0.9, 0.05, 0.6) * 0.8 + filt(tone(np.geomspace(120, 620, int(SR * 0.9)), 0.9, "square"), "low", 1800) * env(0.9, 0.03, 0.5) * 0.35
save("tv_turbo", y, 0.42)
# (a whole number of turns, so it goes round without a click)
y = sum(np.sin(2 * np.pi * 62 * k * t_(1.0) + k * 0.7) / k ** 0.8 for k in range(1, 13)) * (1.0 + 0.35 * np.sin(2 * np.pi * 31 * t_(1.0)))
save("tv_engine", np.tanh(y * 0.5), 0.34)
# a bouncy loop: 8 bars at 132, bass, chords, lead and a light kit
bpm = 132.0
b = 60 / bpm
L = int(round(SR * b * 32))
mix = np.zeros((L + SR, 2))
note = lambda n: 440 * 2 ** ((n - 69) / 12)
chords = [(48, 64, 67, 72), (45, 64, 69, 72), (41, 65, 69, 72), (43, 62, 67, 71)] * 2
lead = [(0, 76, .5), (.5, 79, .5), (1, 84, 1), (2.5, 83, .5), (3, 79, 1), (4, 76, .5), (4.5, 81, .5), (5, 84, 1), (6.5, 83, .5), (7, 81, 1),
        (8, 77, .5), (8.5, 81, .5), (9, 84, 1), (10.5, 86, .5), (11, 84, 1), (12, 83, .5), (12.5, 79, .5), (13, 74, 1), (14, 79, .5), (14.5, 83, .5), (15, 86, 1)]
for bar, ch in enumerate(chords):
    for k in range(8):
        f = note(ch[0] - (12 if k % 4 == 2 else 0) + (7 if k % 4 == 3 else 0))
        s = filt(tone(f, b * 0.45, "tri") + 0.3 * tone(f, b * 0.45, "saw"), "low", 900) * env(b * 0.45, 0.004, 0.05)
        put(mix, np.stack([s, s], 1), (bar * 4 + k * 0.5) * b, 0.40)
    for k in (0.5, 1.5, 2.5, 3.5):
        for j, n in enumerate(ch[1:]):
            s = filt(tone(note(n), 0.16, "saw"), "low", 2600) * np.exp(-t_(0.16) / 0.06)
            put(mix, np.stack([s * (0.6 + 0.2 * j), s * (1.0 - 0.2 * j)], 1), (bar * 4 + k) * b, 0.10)
    for k in range(4):
        kick = np.sin(2 * np.pi * np.cumsum(48 + 120 * np.exp(-t_(0.16) / 0.02)) / SR) * np.exp(-t_(0.16) / 0.05)
        sn = filt(noise(0.12), "band", (1200, 7000)) * np.exp(-t_(0.12) / 0.035)
        s = kick if k % 2 == 0 else sn * 0.6
        put(mix, np.stack([s, s], 1), (bar * 4 + k) * b, 0.42)
    for k in range(8):
        h = filt(noise(0.04), "high", 7500) * np.exp(-t_(0.04) / 0.01)
        put(mix, np.stack([h * 0.8, h], 1), (bar * 4 + k * 0.5) * b, 0.12)
for rep in range(2):
    for a, n, ln in lead:
        d = ln * b * 0.95
        vib = note(n + (0 if rep == 0 else 0)) * (1 + 0.004 * np.sin(2 * np.pi * 5.5 * t_(d)))
        s = filt(tone(vib, d, "square") * 0.6 + tone(vib * 2, d) * 0.25, "low", 3800) * np.exp(-t_(d) / 0.4) * np.clip(t_(d) / 0.006, 0, 1)
        put(mix, np.stack([s, s * 0.9], 1), (rep * 16 + a) * b, 0.20)
mix[:SR] += mix[L:L + SR]
save("tv_music", mix[:L], 0.55, 3)

for n, s, b_ in made:
    print("%-14s %5.2f s %5.1f KB" % (n, s, b_ / 1024))
print("%d sounds, %.0f KB" % (len(made), sum(x[2] for x in made) / 1024))
