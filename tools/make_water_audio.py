#!/usr/bin/env python3
"""(build 93) The sounds of the water you can swim in: a small and a big
splash, a hand pulling at the water, and what it's like with your head under
it. All made here (numpy synthesis, nothing recorded or borrowed).

Needs numpy, scipy and ffmpeg (with libvorbis). From the repo root:
    python3 tools/make_water_audio.py
"""
import os
import subprocess
import tempfile
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "quest", "data", "sfx")
rng = np.random.default_rng(93)


def n_(d):
    return int(SR * d)


def filt(x, kind, f, o=2):
    return signal.sosfilt(signal.butter(o, np.array(f) / (SR / 2), kind, output="sos"), x)


def bubble(f, d=0.06, rise=1.5):
    """One air bubble: a short ringing tone that goes up."""
    t = np.arange(n_(d)) / SR
    p = np.cumsum(f * (1 + (rise - 1) * t / d)) / SR
    return np.sin(2 * np.pi * p) * np.exp(-t / (d * 0.28)) * np.clip(t / 0.002, 0, 1)


def put(y, x, at, g=1.0):
    a = n_(at)
    m = min(len(x), len(y) - a)
    if m > 0:
        y[a:a + m] += x[:m] * g


def moving_band(x, lo, hi):
    """Noise whose middle frequency moves along (lists of 5 points)."""
    k = 24
    n = len(x)
    y = np.zeros(n)
    w = np.linspace(0, len(lo) - 1, k)
    c = np.arange(n) / n * (k - 1)
    for i in range(k):
        a, b = np.interp(w[i], range(len(lo)), lo), np.interp(w[i], range(len(hi)), hi)
        y += filt(x, "band", [a, b]) * np.clip(1 - np.abs(c - i), 0, 1)
    return y


def splash(d, body, low, drops):
    n = n_(d)
    t = np.arange(n) / SR
    y = moving_band(rng.standard_normal(n), [700, 900, 1300, 1800, 2400], [3800, 5200, 6500, 7000, 7500]) * np.clip(t / 0.004, 0, 1) * np.exp(-t / body)
    y += 0.7 * moving_band(rng.standard_normal(n), [250, 300, 420, 500, 600], [900, 1200, 1500, 1700, 1800]) * np.clip(t / 0.012, 0, 1) * np.exp(-t / (body * 1.4))
    if low > 0:
        p = np.cumsum(np.interp(t, [0, 0.10, 0.4], [120, 62, 45])) / SR
        y += low * np.sin(2 * np.pi * p) * np.exp(-t / 0.13) * np.clip(t / 0.006, 0, 1)
    # the water that comes down again
    for _ in range(drops):
        at = body * 0.7 + rng.gamma(2.0, body * 0.55)
        put(y, bubble(rng.uniform(700, 2600), rng.uniform(0.02, 0.06), rng.uniform(1.2, 1.9)), at, rng.uniform(0.05, 0.22) * np.exp(-at / (d * 0.55)))
    return y


def swish():
    d = 0.42
    n = n_(d)
    t = np.arange(n) / SR
    e = np.sin(np.pi * np.clip(t / d, 0, 1) ** 0.7) ** 1.6
    y = moving_band(rng.standard_normal(n), [180, 260, 380, 300, 200], [600, 900, 1500, 1100, 700]) * e
    for _ in range(9):
        put(y, bubble(rng.uniform(260, 780), rng.uniform(0.04, 0.09), rng.uniform(1.3, 1.8)), rng.uniform(0.06, 0.32), rng.uniform(0.08, 0.2))
    return y


def under():
    """Loops: dull water all round, and a bubble now and then."""
    d, x = 7.0, 1.0
    n = n_(d + x)
    y = filt(filt(rng.standard_normal(n), "low", 170), "high", 40) * 3.0
    y *= 1 + 0.35 * np.sin(2 * np.pi * np.arange(n) / SR / 3.5)
    y += filt(rng.standard_normal(n), "band", [240, 520]) * 0.18
    for at in np.sort(rng.uniform(0.2, d - 0.5, 9)):
        for _ in range(rng.integers(1, 5)):
            put(y, bubble(rng.uniform(220, 620), rng.uniform(0.05, 0.1), rng.uniform(1.25, 1.7)), at + rng.uniform(0, 0.25), rng.uniform(0.08, 0.28))
    # (its end runs into its start)
    k = n_(x)
    f = np.sqrt(np.linspace(0, 1, k))
    out = y[:n_(d)].copy()
    out[:k] = out[:k] * f + y[n_(d):n_(d) + k] * f[::-1]
    return out


def save(name, x, peak, loop=False):
    x = x - np.mean(x)
    if not loop:
        k = n_(0.02)
        x[-k:] *= np.linspace(1, 0, k)
    x = np.tanh(x / np.max(np.abs(x)) * 1.6)
    x = x / np.max(np.abs(x)) * peak
    with tempfile.TemporaryDirectory() as tmp:
        w = os.path.join(tmp, "a.wav")
        with wave.open(w, "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes((x * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", w, "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, name + ".ogg")], check=True)
    print("%-11s %.2f s" % (name, len(x) / SR))


save("splash", splash(0.55, 0.055, 0.0, 10), 0.8)
save("splash_big", splash(1.25, 0.16, 0.9, 34), 0.95)
save("swish", swish(), 0.75)
save("loop_under", under(), 0.55, True)
