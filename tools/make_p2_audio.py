#!/usr/bin/env python3
"""Patch 2's sounds. Before, almost every sound was one single sound; now each
is several at once (a lava hit: a splash, the sizzle, bubbles and a deep boom),
and most have 3 or 4 versions, so the same thing never sounds the same twice
(Sfx picks one: name.ogg, name_1.ogg, name_2.ogg ...). All made here (numpy
synthesis, nothing recorded or borrowed). Every version is as loud as the V2.0
sound it takes the place of, so the game's volumes still fit.

Needs numpy and ffmpeg (with libvorbis). From the repo root:
    python3 tools/make_p2_audio.py [only names starting with ...]
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_v2_audio as v2  # noqa: E402
from make_v2_audio import SR, bell, env, filt, hold_env, n_of, osc, sweep, tt  # noqa: E402

R = np.random.default_rng(1)


def u(a, b):
    return float(R.uniform(a, b))


def noise(n):
    return R.standard_normal(n)


# ------------------------------------------------------------- what they're made of
def mix(dur, parts):
    out = np.zeros(n_of(dur))
    for at, gain, x in parts:
        i = n_of(at) if at > 0 else 0
        k = min(len(x), len(out) - i)
        if k > 0:
            # (every layer fades out at its end: no clicks)
            q = x[:k].copy()
            f = min(k, n_of(0.02))
            q[-f:] *= np.linspace(1, 0, f) ** 1.5
            out[i:i + k] += gain * q
    return out


def thump(f0, f1, dur, d, a=0.002):
    n = n_of(dur)
    return osc(sweep(f0, f1, n), n) * env(n, a, d)


def burst(lo, hi, dur, d, a=0.001):
    n = n_of(dur)
    x = filt(noise(n), lo, hi)
    return x / (np.std(x) * 3.0 + 1e-9) * env(n, a, d)


def modal(freqs, decays, dur, spread=0.03, a=0.0006):
    """a hard thing that's hit: its own tones, each dying away by itself"""
    n = n_of(dur)
    out = np.zeros(n)
    for i, (f, d) in enumerate(zip(freqs, decays)):
        out += osc(f * u(1 - spread, 1 + spread), n) * env(n, a, d * u(0.85, 1.2)) * u(0.7, 1.0) / (1 + 0.45 * i)
    return out


def bubbles(dur, count, lo, hi, first=0.0, d=(0.012, 0.045)):
    out = np.zeros(n_of(dur))
    for _ in range(count):
        m = n_of(u(0.03, 0.12))
        f = np.exp(u(np.log(lo), np.log(hi)))
        b = osc(f * (1.0 + u(1.5, 5.0) * tt(m)), m) * env(m, 0.004, u(*d)) * u(0.35, 1.0)
        i = n_of(first + u(0, 1) ** 1.3 * max(0.01, dur - first - 0.1))
        k = min(m, len(out) - i)
        out[i:i + k] += b[:k]
    return out


def grains(dur, count, lo, hi, d=0.004, fade=0.4):
    """little pieces: grit, crumbs, sparks, crackle"""
    out = np.zeros(n_of(dur))
    for _ in range(count):
        m = n_of(0.03)
        t = u(0, 1) ** 1.6
        g = filt(noise(m), lo * u(0.8, 1.2), hi * u(0.8, 1.1))
        g = g / (np.std(g) * 3 + 1e-9) * env(m, 0.0004, d * u(0.6, 1.8)) * u(0.2, 1.0) * (1 - t * fade)
        i = n_of(0.001 + t * max(0.0, dur - 0.035))
        k = min(m, len(out) - i)
        out[i:i + k] += g[:k]
    return out


def air(dur, c0, c1, c2, width=0.7, a=0.4):
    """moving air: noise through a hole that opens and closes"""
    n = n_of(dur)
    t = np.linspace(0, 1, n)
    c = np.where(t < a, c0 * (c1 / c0) ** (t / a), c1 * (c2 / c1) ** ((t - a) / (1 - a)))
    x = noise(n)
    out = np.zeros(n)
    # (a filter that moves: a few still ones, faded into each other)
    cs = np.geomspace(min(c0, c1, c2), max(c0, c1, c2), 9)
    for q in cs:
        w = np.exp(-(np.log(c / q) / 0.28) ** 2)
        out += filt(x, q * (1 - width * 0.45), min(q * (1 + width), 16000)) * w
    shape = np.sin(np.pi * np.clip(t, 0, 1) ** 0.8) ** 1.3
    return out / (np.std(out) * 3 + 1e-9) * shape


def room(x, size=0.18, wet=0.18, extra=0.0):
    """the place around it: a short echo made of many"""
    n = n_of(size)
    ir = filt(noise(n), 250, 6500) * np.exp(-tt(n) / (size * 0.24))
    ir /= np.sqrt(np.sum(ir ** 2))
    x = np.concatenate([x, np.zeros(n_of(size * 0.7 + extra))])
    y = np.convolve(x, ir)[: len(x)]
    return x + wet * y


# ------------------------------------------------------------------ the sounds
def sizzle(v):
    hiss = burst(2100, 9500, 1.2, u(0.30, 0.42), 0.03)
    wob = np.interp(np.arange(len(hiss)), np.linspace(0, len(hiss), 26), R.uniform(0.45, 1.0, 26))
    return room(mix(1.45, [(0, 1.0, thump(u(82, 100), 34, 0.8, 0.26, 0.004)), (0, 0.85, burst(260, 2800, 0.4, 0.085, 0.003)), (0, 0.6, thump(u(200, 250), 75, 0.25, 0.07)),
                           (0.02, 0.62, hiss * wob), (0.03, 0.55, grains(1.1, 70, 1500, 7500, 0.003, 0.6)), (0.06, 0.60, bubbles(1.25, 13, 150, 720, 0.05, (0.02, 0.07)))]), 0.3, 0.16)


def tap_grass(v):
    return mix(0.2, [(0, 0.75, burst(170, 950, 0.1, 0.02, 0.002)), (0, 0.6, thump(u(125, 150), 80, 0.12, 0.03)), (0.0, 0.8, grains(0.12, 9, 1900, 8000, 0.006, 0.7)), (u(0.02, 0.05), 0.35, burst(2600, 9000, 0.07, 0.018, 0.006))])


def tap_wood(v):
    return room(mix(0.24, [(0, 0.9, modal([u(180, 215), 405, 770, 1230, 2150], [0.062, 0.05, 0.03, 0.018, 0.009], 0.2)), (0, 0.4, burst(2400, 8500, 0.02, 0.003, 0.0003)), (0, 0.5, thump(130, 86, 0.1, 0.028))]), 0.12, 0.14)


def tap_stone(v):
    return room(mix(0.2, [(0, 0.6, burst(2300, 9500, 0.03, 0.004, 0.0003)), (0, 0.55, modal([u(1080, 1280), 2260, 3700, 5250], [0.02, 0.014, 0.010, 0.007], 0.12)), (0, 0.65, thump(u(165, 190), 108, 0.1, 0.022)), (0.012, 0.4, grains(0.15, 8, 1800, 7000, 0.003, 0.8))]), 0.12, 0.13)


def tap_cap(v):
    n = n_of(0.2)
    f = sweep(u(235, 285), u(140, 165), n)
    squish = burst(380, 1700, 0.14, 0.03, 0.006)
    return mix(0.26, [(0, 1.0, (osc(f, n) + 0.28 * osc(2.0 * f, n)) * env(n, 0.002, 0.062)), (0.004, 0.32, squish * (1 + 0.7 * np.sin(2 * np.pi * u(34, 48) * tt(len(squish))))), (0, 0.25, thump(u(640, 780), 380, 0.05, 0.012)), (0, 0.35, thump(95, 62, 0.14, 0.04))])


def tap_leaf(v):
    n = n_of(0.17)
    x = filt(noise(n), 2500, 9500)
    x = x / (np.std(x) * 3) * env(n, 0.005, u(0.028, 0.04)) * (1.0 + 0.65 * np.sin(2 * np.pi * u(55, 88) * tt(n)))
    return mix(0.22, [(0, 0.8, x), (0.004, 0.55, grains(0.15, 8, 3200, 11000, 0.003, 0.7)), (0, 0.35, burst(200, 650, 0.1, 0.02, 0.003))])


def tap_crystal(v):
    base = [1318.5, 1568.0, 1760.0, 2093.0][v % 4]
    n = n_of(0.75)
    return room(mix(0.8, [(0, 0.8, bell(base, n, 0.30)), (0.012, 0.35, bell(base * 1.5, n, 0.22)), (0, 0.35, burst(5200, 13000, 0.02, 0.003, 0.0002)), (0.0, 0.08, burst(8000, 15000, 0.5, 0.13, 0.01)), (0.05, 0.12, bell(base * u(2.4, 3.1), n_of(0.4), 0.10))]), 0.35, 0.26)


def tap_cloud(v):
    return mix(0.34, [(0, 0.9, burst(85, 820, 0.3, 0.065, 0.032)), (0.01, 0.22, burst(2000, 6500, 0.26, 0.06, 0.045)), (0, 0.35, thump(u(105, 125), 82, 0.25, 0.07, 0.03))])


def boing(v):
    n = n_of(0.5)
    t = tt(n)
    top = u(480, 570)
    lo = u(200, 240)
    w = u(17, 26)
    f = np.where(t < 0.1, lo * (top / lo) ** (t / 0.1), top * (1.0 + 0.085 * np.sin(2 * np.pi * w * t) * np.exp(-(t - 0.1) / 0.2)))
    spring = (osc(f, n) + 0.22 * osc(2 * f, n)) * env(n, 0.003, 0.17)
    twang = osc(f * 3.01, n, "tri") * env(n, 0.002, 0.045)
    return mix(0.55, [(0, 1.0, spring), (0, 0.16, twang), (0, 0.6, thump(u(150, 180), 66, 0.2, 0.05)), (0.02, 0.22, air(0.3, 500, 2600, 900))])


def chirp(v):
    def syl(a, b, dur):
        m = n_of(dur)
        f = sweep(a, b, m) * (1 + 0.018 * np.sin(2 * np.pi * 34 * tt(m)))
        return (osc(f, m, "tri") + 0.25 * osc(2 * f, m)) * hold_env(m, 0.005, dur * 0.55, dur * 0.35)
    k = u(0.93, 1.08)
    songs = [((1100, 2050), (1350, 2350)), ((1900, 1300), (1250, 2250)), ((1200, 1750), (1750, 2500)), ((1500, 2150), (2150, 1650))]
    (a, b), (c, d) = songs[v % 4]
    return room(mix(0.24, [(0, 0.8, syl(a * k, b * k, 0.058)), (u(0.08, 0.1), 0.85, syl(c * k, d * k, 0.066)), (0, 0.10, burst(3200, 9000, 0.16, 0.06, 0.01))]), 0.1, 0.10)


def tag_made(v):
    a, b = [(1046.5, 1568.0), (1174.7, 1760.0), (1318.5, 1975.5)][v % 3]
    n = n_of(0.6)
    m = n_of(0.06)
    spark = mix(0.5, [(0.10 + 0.045 * i, 0.22, bell(b * q, n_of(0.3), 0.09)) for i, q in enumerate(R.permutation([1.5, 2.0, 2.5, 3.0]))])
    return room(mix(0.75, [(0, 0.55, burst(800, 6500, 0.05, 0.012, 0.0004)), (0, 0.6, thump(200, 88, 0.16, 0.045)), (0, 0.35, osc(sweep(480, 1250, m), m) * hold_env(m, 0.003, 0.03, 0.025)),
                           (0.02, 0.75, bell(a, n, 0.26)), (0.10, 0.7, bell(b, n, 0.32)), (0.02, 1.0, spark)]), 0.25, 0.16)


def tag_got(v):
    f0, f1 = [(392, 262), (440, 277), (349, 233)][v % 3]
    n = n_of(0.6)
    f = sweep(f0, f1, n) * (1 + 0.035 * np.sin(2 * np.pi * u(8, 10) * tt(n)))
    womp = filt(osc(f, n, "square", 3000), None, 2300) * hold_env(n, 0.01, 0.32, 0.22)
    return room(mix(0.75, [(0, 0.8, thump(170, 55, 0.3, 0.09)), (0, 0.5, burst(500, 4500, 0.06, 0.014, 0.0004)), (0.03, 0.62, womp), (0.03, 0.3, osc(f * 0.5, n) * hold_env(n, 0.02, 0.32, 0.22)), (0.05, 0.22, bubbles(0.5, 6, 240, 700))]), 0.2, 0.12)


def tag_other(v):
    f = [659.3, 740.0, 587.3][v % 3]
    n = n_of(0.3)
    return room(mix(0.34, [(0, 0.4, burst(900, 6000, 0.04, 0.009, 0.0004)), (0, 0.45, thump(180, 95, 0.12, 0.03)), (0.008, 0.8, osc(f, n, "tri") * env(n, 0.002, 0.075)), (0.008, 0.28, osc(2 * f, n) * env(n, 0.002, 0.045))]), 0.15, 0.12)


def orb(v):
    notes = [[1046.5, 1318.5, 1568.0, 2093.0], [1174.7, 1568.0, 1760.0, 2349.3], [1318.5, 1568.0, 2093.0, 2637.0], [1046.5, 1568.0, 1318.5, 2093.0]][v % 4]
    parts = [(i * 0.052, 0.8, bell(f, n_of(0.55), 0.18 + 0.05 * i)) for i, f in enumerate(notes)]
    parts += [(0.0, 0.22, air(0.4, 700, 4200, 2200)), (0.10, 0.10, burst(7500, 15000, 0.4, 0.09, 0.012)), (0, 0.35, thump(262, 262, 0.4, 0.12, 0.01)), (0.02, 0.3, grains(0.6, 9, 6000, 13000, 0.004, 0.5))]
    return room(mix(0.85, parts), 0.3, 0.20)


def click(v):
    return mix(0.1, [(0, 0.8, burst(2500, 9500, 0.02, 0.0022, 0.0002)), (0, 0.6, modal([u(1600, 1900), 3150], [0.007, 0.004], 0.04)), (0, 0.45, modal([u(400, 480)], [0.012], 0.06)), (u(0.032, 0.042), 0.35, burst(3000, 10500, 0.015, 0.0018, 0.0002)), (0.036, 0.25, modal([2150], [0.005], 0.03))])


def beep(v):
    n = n_of(0.2)
    return mix(0.24, [(0, 0.9, osc(880, n) * hold_env(n, 0.005, 0.1, 0.06)), (0, 0.22, osc(1760, n, "tri") * hold_env(n, 0.005, 0.07, 0.05)), (0, 0.15, osc(1320, n) * env(n, 0.003, 0.05)), (0, 0.25, burst(2500, 9000, 0.02, 0.003, 0.0003)), (0, 0.3, thump(220, 200, 0.1, 0.03))])


def beep_go(v):
    n = n_of(0.5)
    return room(mix(0.6, [(0, 0.8, osc(1318.5, n) * hold_env(n, 0.005, 0.3, 0.15)), (0, 0.35, osc(1760, n) * hold_env(n, 0.005, 0.28, 0.15)), (0, 0.35, bell(2637, n, 0.2)), (0, 0.4, thump(180, 80, 0.2, 0.06)), (0, 0.15, burst(5000, 14000, 0.4, 0.09, 0.003))]), 0.2, 0.14)


def horn(v):
    x = v2.s_horn()
    n = len(x)
    k = [1.0, 0.944][v % 2]
    x = np.interp(np.arange(0, n, k), np.arange(n), x)
    n = len(x)
    return room(mix(n / SR + 0.05, [(0, 1.0, x), (0, 0.35, osc(98 * k, n) * hold_env(n, 0.03, n / SR - 0.25, 0.18)), (0, 0.14, burst(1200, 6000, n / SR, 0.4, 0.03)), (0, 0.5, thump(110, 50, 0.3, 0.09))]), 0.45, 0.24)


def fanfare_win(v):
    x = v2.s_fanfare_win()
    d = len(x) / SR
    hits = [(q, 0.55, thump(150, 55, 0.25, 0.07)) for q in (0.0, d * 0.22, d * 0.44)]
    return room(mix(d + 0.4, [(0, 1.0, x), (d * 0.44, 0.35, burst(4000, 15000, 0.9, 0.3, 0.002)), (d * 0.4, 0.5, grains(0.9, 34, 6000, 14000, 0.006, 0.4))] + hits), 0.5, 0.22)


def fanfare_lose(v):
    x = v2.s_fanfare_lose()
    d = len(x) / SR
    return room(mix(d + 0.3, [(0, 1.0, x), (0, 0.5, thump(120, 48, 0.5, 0.14)), (d * 0.55, 0.6, thump(95, 38, 0.6, 0.18)), (d * 0.55, 0.12, burst(300, 2500, 0.5, 0.12, 0.02))]), 0.4, 0.2)


def whoosh(v):
    d = u(0.42, 0.52)
    n = n_of(d)
    tone = osc(sweep(u(170, 230), u(420, 560), n), n) * np.sin(np.pi * np.linspace(0, 1, n)) ** 2
    fl = air(d, u(280, 360), u(2000, 2900), u(420, 620))
    return room(mix(d + 0.05, [(0, 1.0, fl * (1 + 0.25 * np.sin(2 * np.pi * u(16, 24) * tt(len(fl))))), (0, 0.16, tone), (0.03, 0.35, air(d * 0.8, 4000, 9000, 5000))]), 0.2, 0.14)


def whoosh_up(v):
    d = 0.7
    n = n_of(d)
    return room(mix(d + 0.05, [(0, 1.0, air(d, 260, u(3200, 4200), 3000, a=0.8)), (0, 0.24, osc(sweep(u(150, 185), u(700, 900), n), n) * np.linspace(0, 1, n) ** 1.5 * hold_env(n, 0.05, d - 0.18, 0.12)), (0.1, 0.3, grains(0.55, 16, 5000, 13000, 0.004, 0.0))]), 0.25, 0.16)


def splash(v):
    return mix(0.75, [(0, 0.7, burst(600, 5500, 0.12, 0.028, 0.001)), (0, 0.9, burst(150, 1000, 0.4, u(0.09, 0.13), 0.008)), (0.01, 0.4, burst(2200, 8500, 0.35, 0.08, 0.012)), (0, 0.4, thump(u(170, 210), 75, 0.2, 0.05)),
                      (0.05, 0.42, bubbles(0.65, 11, 850, 2700, 0.05, (0.006, 0.018))), (0.08, 0.4, bubbles(0.6, 5, 240, 620, 0.03, (0.02, 0.05)))])


def splash_big(v):
    return room(mix(1.25, [(0, 0.9, burst(500, 5500, 0.2, 0.05, 0.001)), (0, 1.0, burst(110, 900, 0.8, u(0.17, 0.23), 0.012)), (0.02, 0.5, burst(2000, 9000, 0.8, 0.18, 0.03)), (0, 0.9, thump(130, 42, 0.5, 0.14)),
                           (0.12, 0.42, bubbles(1.05, 22, 800, 2700, 0.05, (0.006, 0.02))), (0.12, 0.5, bubbles(1.05, 11, 170, 560, 0.05, (0.025, 0.07)))]), 0.3, 0.14)


def swish(v):
    d = u(0.42, 0.55)
    return mix(d + 0.1, [(0, 1.0, air(d, 260, u(900, 1250), 380)), (0.02, 0.35, air(d * 0.9, 1500, 4200, 1800)), (0.08, 0.5, bubbles(d, 5, 300, 900, 0.02, (0.015, 0.04)))])


def clink(v):
    m = u(0.94, 1.08)
    return room(mix(0.5, [(0, 0.8, modal([2100 * m, 3350 * m, 4870 * m, 6900 * m], [0.09, 0.07, 0.045, 0.03], 0.35, 0.012)), (0, 0.6, burst(1500, 9000, 0.04, 0.007, 0.0002)), (0, 0.7, thump(210, 90, 0.14, 0.035)),
                          (0.02, 0.5, grains(0.38, 15, 1400, 6500, 0.004, 0.75)), (0, 0.35, modal([720, 1280], [0.03, 0.02], 0.12))]), 0.22, 0.17)


def dig_earth(v):
    return mix(0.42, [(0, 0.9, burst(130, 850, 0.2, 0.045, 0.002)), (0, 0.8, thump(u(140, 170), 62, 0.2, 0.05)), (0.01, 0.65, grains(0.36, 22, 600, 3800, 0.007, 0.8)), (0, 0.3, burst(1500, 5000, 0.05, 0.01, 0.0006))])


def sword(v):
    m = u(0.95, 1.06)
    return room(mix(0.7, [(0, 0.8, modal([1480 * m, 2530 * m, 3910 * m, 5620 * m, 7400 * m], [0.17, 0.14, 0.10, 0.06, 0.04], 0.6, 0.008)), (0, 0.55, burst(3000, 13000, 0.04, 0.006, 0.0002)), (0, 0.5, thump(260, 120, 0.12, 0.03)),
                          (0.0, 0.3, air(0.22, 1800, 7000, 3500, a=0.25)), (0.015, 0.35, grains(0.3, 14, 6500, 14000, 0.003, 0.5))]), 0.3, 0.2)


def chomp(v):
    bite = mix(0.2, [(0, 0.9, grains(0.1, 17, 700, 4500, 0.005, 0.4)), (0, 0.8, thump(140, 72, 0.12, 0.03)), (0.01, 0.4, burst(350, 1500, 0.12, 0.03, 0.006))])
    chew = mix(0.16, [(0, 0.6, grains(0.12, 9, 500, 2600, 0.006, 0.4)), (0, 0.5, thump(120, 80, 0.1, 0.025)), (0.0, 0.4, burst(300, 1200, 0.12, 0.03, 0.01))])
    g = n_of(0.13)
    gulp = osc(np.interp(np.linspace(0, 1, g), [0, 0.4, 1], [230, 120, 260]), g) * hold_env(g, 0.02, 0.05, 0.05)
    return mix(0.95, [(0, 1.0, bite), (u(0.22, 0.26), 0.6, chew), (u(0.42, 0.47), 0.5, chew[::1]), (0.68, 0.5, gulp)])


def fatal(v):
    n = n_of(1.2)
    t = tt(n)
    buzz = filt(osc(92.5, n, "square", 4000) + 0.8 * osc(98.0, n, "square", 4000) + 0.35 * osc(311.1, n, "square", 5000), None, 3200)
    gate = np.where((t < 0.42) | ((t % 0.09) < 0.045), 1.0, 0.0) * hold_env(n, 0.004, 0.75, 0.4)
    gate = filt(gate, None, 700)
    return room(mix(1.4, [(0, 1.0, thump(120, 33, 0.9, 0.3)), (0, 0.42, buzz * gate), (0, 0.6, burst(700, 9000, 0.08, 0.02, 0.0003)), (0.42, 0.4, grains(0.7, 24, 1200, 9000, 0.008, 0.3))]), 0.5, 0.22)


# name -> [how many versions, how loud (None: like the file that's there now)]
SOUNDS = {"sizzle": [4, None], "tap_grass": [4, None], "tap_wood": [4, None], "tap_stone": [4, None], "tap_cap": [4, None], "tap_leaf": [4, None], "tap_crystal": [4, None], "tap_cloud": [3, None], "boing": [4, None],
          "chirp": [4, None], "tag_made": [3, None], "tag_got": [3, None], "tag_other": [3, None], "orb": [4, None], "click": [4, None], "beep": [1, None], "beep_go": [1, None], "horn": [2, None], "fanfare_win": [1, None],
          "fanfare_lose": [1, None], "whoosh": [3, None], "whoosh_up": [2, None], "splash": [4, None], "splash_big": [3, None], "swish": [3, None], "clink": [4, 0.22], "dig_earth": [3, 0.22], "sword": [4, 0.22], "chomp": [3, 0.24], "fatal": [1, 0.26]}
KEEP = os.path.join(os.path.dirname(os.path.abspath(__file__)), "p2_loudness.json")


def main():
    import json
    os.makedirs(v2.TMP, exist_ok=True)
    only = sys.argv[1:]
    # (how loud V2.0's were: written down once, before they're replaced)
    was = json.load(open(KEEP)) if os.path.exists(KEEP) else {}
    total = 0
    for name, (count, loud) in SOUNDS.items():
        if name not in was:
            was[name] = round(loud if loud is not None else v2.loudness(v2.read_ogg(os.path.join(v2.SFX_DIR, name + ".ogg"))), 4)
        if only and not any(name.startswith(o) for o in only):
            continue
        said = []
        for v in range(count):
            global R
            R = np.random.default_rng(sum(map(ord, name)) * 101 + v)
            v2.RNG = R
            x = globals()[name](v)
            assert np.isfinite(x).all(), name
            x = v2.tail(x - np.mean(x), 12)
            x = filt(x, 28, None)
            x *= was[name] / max(v2.loudness(x), 1e-9)
            x = np.tanh(x * 1.05) / 1.05 if np.max(np.abs(x)) > 0.95 else x
            p = np.max(np.abs(x))
            if p > 0.95:
                x *= 0.95 / p
            f = name + ("_%d" % v if v else "")
            wav = os.path.join(v2.TMP, f + ".wav")
            v2.write_wav(wav, x)
            ogg = os.path.join(v2.SFX_DIR, f + ".ogg")
            v2.to_ogg(wav, ogg, 5)
            total += os.path.getsize(ogg)
            said.append("%.2fs loud %.2f peak %.2f" % (len(x) / SR, v2.loudness(x), np.max(np.abs(x))))
        print("%-13s x%d  %s" % (name, count, " | ".join(said)))
    json.dump(was, open(KEEP, "w"), indent=1)
    print("%d KB" % (total // 1024))


if __name__ == "__main__":
    main()
