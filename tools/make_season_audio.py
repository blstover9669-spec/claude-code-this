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


# ------------------------------------------------------------- the season ends
d = 2.2
t = t_(d)
swell = sum(tone(f * (1 + 0.004 * np.sin(2 * np.pi * v * t)), d) for f, v in ((220, 0.7), (277.2, 0.9), (329.6, 1.1), (440, 1.3), (554.4, 0.8), (880, 1.7)))
air = filt(noise(d, 2), "band", (900, 7000))
save("end_rise", verb((np.stack([swell, swell], 1) * 0.12 + air * 0.35) * ((t / d) ** 2.2)[:, None], 1.6, 0.4), 0.7)

d = 4.2
t = t_(d)
v = np.interp(t, [0, 0.35, 2.7, 3.5, d], [0.05, 1.0, 1.0, 0.18, 0.0])
n = noise(d, 2)
lo = filt(n, "low", 500) * 1.4
hi = filt(n, "band", (700, 5200))
sweep = tone(60 + 190 * v, d, "saw") * 0.22 + tone(90 + 420 * v ** 2, d, "saw") * 0.10
flut = 1 + 0.35 * np.sin(2 * np.pi * np.cumsum(6 + 16 * v) / SR)
save("end_warp", (lo * v[:, None] + hi * (v ** 2)[:, None] * 0.8 + filt(sweep, "low", 1800)[:, None] * v[:, None]) * flut[:, None], 0.85)


def glitch(d, seed):
    r = np.random.default_rng(seed)
    y = np.zeros(int(SR * d))
    a = 0.0
    while a < d - 0.02:
        w = r.uniform(0.012, 0.06)
        f = r.choice([90, 140, 330, 700, 1500, 2600])
        k = r.integers(4)
        s = tone(f, w, "square") if k < 2 else (r.standard_normal(int(SR * w)) if k == 2 else tone(np.linspace(f, f * 3, int(SR * w)), w, "saw"))
        st = max(1, int(r.integers(1, 14)))
        s = np.repeat(s[::st], st)[:int(SR * w)]
        put(y, s, a, r.uniform(0.3, 1.0))
        a += w + r.choice([0, 0, 0.01, 0.03])
    return filt(np.round(y * 6) / 6, "low", 7000)


for i in range(3):
    save("end_glitch%d" % i, glitch(0.32 + 0.1 * i, 100 + i), 0.55)

d = 8.0
t = t_(d)
pad = np.zeros((len(t), 2))
for f in (65.4, 98, 130.8, 164.8, 196, 246.9, 329.6, 392):
    for c in range(2):
        pad[:, c] += tone(f * (1 + 0.0025 * np.sin(2 * np.pi * (0.11 + 0.03 * c) * t + f)), d, "tri") / (1 + f / 220) + 0.4 * tone(f * 1.003, d) / (1 + f / 220)
pad = filt(pad, "low", 1400) * env(d, 1.4, 2.4)[:, None]
for k, f in enumerate((784, 987.8, 1174.7, 1568, 1174.7, 987.8, 784, 587.3)):
    put(pad, np.stack([bell(f, 2.0), bell(f, 2.0)], 1), 0.6 + k * 0.62, 0.22)
save("end_text", verb(pad, 2.4, 0.4), 0.7)

d = 1.1
t = t_(d)
boom = np.sin(2 * np.pi * np.cumsum(38 + 90 * np.exp(-t / 0.05)) / SR) * np.exp(-t / 0.28)
hit = filt(noise(d), "low", 900) * np.exp(-t / 0.05) + filt(noise(d), "band", (1200, 5000)) * np.exp(-t / 0.015) * 0.5
save("end_land", boom + hit * 0.7, 0.9)

d = 1.0
y = np.zeros(int(SR * d))
for k in range(26):
    a = rng.uniform(0, 0.62) ** 1.4
    w = rng.uniform(0.01, 0.05)
    s = filt(noise(w), "band", (rng.uniform(300, 1200), rng.uniform(2500, 9000))) * np.exp(-t_(w) / (w * 0.25))
    put(y, s, a, rng.uniform(0.3, 1.0))
save("end_crack", y + 0.5 * filt(noise(d), "low", 300) * np.exp(-t_(d) / 0.2), 0.8)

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

# ------------------------------------------- the white map, and joining back
# the particles' hum: a loop, buzzing and stuttering
d = 4.0
t = t_(d)
hum = np.zeros((len(t), 2))
for f, a in ((55, 1.0), (110, 0.7), (165, 0.35), (220, 0.4), (330, 0.18)):
    # (whole numbers of waves, so it goes round without a click)
    for c in range(2):
        hum[:, c] += a * np.sin(2 * np.pi * f * t + 0.6 * c + 0.8 * np.sin(2 * np.pi * (0.5 + 0.25 * c) * t))
hum = np.tanh(hum * 1.4) * (0.72 + 0.28 * np.sin(2 * np.pi * 1.0 * t))[:, None]
r = np.random.default_rng(851)
for k in range(34):
    a = r.uniform(0, d - 0.2)
    w = r.uniform(0.02, 0.09)
    f = r.choice([420, 640, 900, 1300, 1900])
    b = tone(f, w, "square") * np.clip(np.minimum(t_(w), w - t_(w)) / 0.004, 0, 1)
    p_ = r.uniform(0.15, 0.85)
    put(hum[:, 0], b, a, 0.35 * (1 - p_))
    put(hum[:, 1], b, a, 0.35 * p_)
loop_out = filt(np.concatenate([hum, hum, hum]), "low", 3200)[len(hum):2 * len(hum)]
# (no fades at its ends: it's a loop)
if not ONLY or any("end_portal".startswith(o) for o in ONLY):
    q_ = os.path.join(OUT, "end_portal.ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "3", q_],
                   input=(loop_out / np.abs(loop_out).max() * 0.6).astype(np.float32).tobytes(), check=True)
    made.append(("end_portal", d, os.path.getsize(q_)))
# going in: sucked up, then dark
d = 2.4
t = t_(d)
f = np.interp(t, [0, 0.45, 1.0, d], [180, 1500, 260, 38])
y = tone(f, d, "saw") * 0.4 + tone(f * 1.505, d) * 0.5
y = filt(y, "low", 2600) * np.interp(t, [0, 0.4, 0.9, d], [0.2, 1.0, 0.7, 0.0])
n = filt(noise(d, 2), "band", (300, 6000)) * np.interp(t, [0, 0.4, 0.75, d], [0.0, 1.0, 0.35, 0.0])[:, None]
b = np.sin(2 * np.pi * np.cumsum(34 + 70 * np.exp(-np.maximum(t - 0.42, 0) / 0.08)) / SR) * np.exp(-np.maximum(t - 0.42, 0) / 0.5) * (t > 0.42)
save("end_enter", verb(np.stack([y, y], 1) * 0.6 + n * 0.5 + b[:, None] * 0.9, 1.4, 0.3), 0.85)
# the title: a big warm chord with bells on it
d = 5.0
t = t_(d)
pad = np.zeros((len(t), 2))
for f in (65.4, 130.8, 196.0, 261.6, 329.6, 392.0, 523.3):
    for c in range(2):
        pad[:, c] += tone(f * (1 + 0.002 * np.sin(2 * np.pi * (0.2 + 0.07 * c) * t + f)), d, "saw") / (1 + f / 160)
pad = filt(pad, "low", 1700) * (np.clip(t / 0.03, 0, 1) * np.exp(-t / 2.4))[:, None]
for k, f in enumerate((523.3, 659.3, 784.0, 1046.5, 1318.5)):
    q = bell(f, 2.4, 0.5)
    put(pad, np.stack([q, q], 1), 0.05 + k * 0.10, 0.55)
save("end_title", verb(pad, 2.0, 0.35), 0.75)
# a bite of a mushroom, and chewing
d = 0.62
y = np.zeros(int(SR * d))
for a, g, lo, hi, w in ((0.0, 1.0, 500, 5200, 0.05), (0.03, 0.7, 250, 2400, 0.07), (0.20, 0.35, 180, 1500, 0.06), (0.34, 0.30, 180, 1300, 0.06), (0.48, 0.22, 160, 1200, 0.06)):
    put(y, filt(noise(w), "band", (lo, hi)) * np.exp(-t_(w) / (w * 0.35)) * np.clip(t_(w) / 0.003, 0, 1), a, g)
save("end_munch", y, 0.6)

for n, s, b_ in made:
    print("%-14s %5.2f s %5.1f KB" % (n, s, b_ / 1024))
print("%d sounds, %.0f KB" % (len(made), sum(x[2] for x in made) / 1024))
