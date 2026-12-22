#!/usr/bin/env python3
"""REAL SCRAMBLE's sounds, cut out of real recordings (all public domain):
  SSE and Red Libraries (USC Hugh M. Hefner Moving Image Archive, CC0) and radio
  aporee field recordings (public domain mark), from archive.org; Yellowstone's
  sound library (National Park Service, public domain).
usage: python3 -I make_sounds.py RAWDIR OUTDIR [only names starting with ...]
"""
import glob
import os
import subprocess
import sys

import numpy as np
from scipy import ndimage, signal

SR = 44100
RAW, OUT = sys.argv[1], sys.argv[2]
ONLY = sys.argv[3:]
rng = np.random.default_rng(11)
made = []


def load(n, t0=0.0, t1=None, ch=1):
    p = glob.glob(os.path.join(RAW, n + ".*"))[0]
    a = ["ffmpeg", "-v", "error", "-ss", str(t0), "-i", p]
    if t1 is not None:
        a += ["-t", str(t1 - t0)]
    b = subprocess.run(a + ["-ac", str(ch), "-ar", str(SR), "-f", "f32le", "-"], capture_output=True).stdout
    x = np.frombuffer(b, np.float32).astype(np.float64)
    return x.reshape(-1, ch) if ch > 1 else x


def filt(x, kind, f, o=2):
    s = signal.butter(o, np.array(f) / (SR / 2), kind, output="sos")
    return signal.sosfiltfilt(s, x, axis=0)


def hp(x, f, o=2):
    return filt(x, "high", f, o)


def lp(x, f, o=2):
    return filt(x, "low", f, o)


def rms(x, sec):
    p = x ** 2 if x.ndim == 1 else (x ** 2).mean(1)
    n = max(1, int(sec * SR))
    return np.sqrt(np.maximum(ndimage.uniform_filter1d(p, n, mode="nearest"), 1e-14))


def clean(x, k=1.6, floor=0.06, q=12, n=1024):
    """Takes the tape's steady hiss and hum away (spectral gate)."""
    if x.ndim == 2:
        return np.stack([clean(x[:, c], k, floor, q, n) for c in range(x.shape[1])], 1)
    f, t, z = signal.stft(x, SR, nperseg=n, noverlap=n * 3 // 4)
    p = np.abs(z) ** 2
    noise = np.percentile(ndimage.uniform_filter1d(p, 5, axis=1), q, axis=1)[:, None]
    noise = ndimage.uniform_filter1d(noise, 3, axis=0)
    g = np.maximum(1.0 - k * k * noise / np.maximum(p, 1e-20), 0.0) ** 0.5
    g = ndimage.uniform_filter(g, (3, 3))
    g = floor + (1 - floor) * np.clip(g * 1.15, 0, 1)
    return signal.istft(z * g, SR, nperseg=n, noverlap=n * 3 // 4)[1][: len(x)]


def even(x, win=2.5, k=0.85):
    """Irons out its own gusts (the game's wind does those itself)."""
    e = rms(x, win)
    g = (np.median(e) / e) ** k
    return x * (g if x.ndim == 1 else g[:, None])


def loop(x, sec, fade=2.0):
    """`sec` seconds that go round with no seam."""
    n, f = int(sec * SR), int(fade * SR)
    x = x[: n + f].copy()
    n = len(x) - f
    t = np.linspace(0, 1, f)
    a, b = np.sin(t * np.pi / 2), np.cos(t * np.pi / 2)
    if x.ndim == 2:
        a, b = a[:, None], b[:, None]
    y = x[:n].copy()
    y[:f] = x[:f] * a + x[n : n + f] * b
    return y


def speed(x, k):
    """k > 1: faster and higher."""
    n = int(len(x) / k)
    i = np.arange(n) * k
    if x.ndim == 2:
        return np.stack([speed(x[:, c], k) for c in range(x.shape[1])], 1)
    y = lp(x, min(0.47 * SR / k, 0.47 * SR), 4) if k > 1.01 else x
    return np.interp(i, np.arange(len(y)), y)


def fades(x, a=0.002, b=0.05):
    x = x.copy()
    na, nb = int(a * SR), min(int(b * SR), len(x) - 1)
    x[:na] *= np.linspace(0, 1, na)
    x[-nb:] *= np.cos(np.linspace(0, np.pi / 2, nb)) ** 2
    return x


def hits(x, count, length, pre=0.006, gap=0.22, lo=0.0, band=300, decay=None, bad=()):
    """The cleanest single hits in x: quiet before, loud after."""
    e = rms(hp(x, band), 0.006)
    e2 = rms(x, 0.02)
    g = int(gap * SR)
    pk = signal.find_peaks(e, distance=g, height=np.percentile(e, 92))[0]
    out = []
    for p in pk:
        # (where it starts)
        a = p
        while a > 0 and p - a < int(0.05 * SR) and e[a] > e[p] * 0.12:
            a -= 1
        s, n = a - int(pre * SR), int(length * SR)
        if s < int(lo * SR) or s + n >= len(x) or any(b0 < s / SR < b1 for b0, b1 in bad):
            continue
        before = np.sqrt((x[max(0, s - int(0.06 * SR)) : s] ** 2).mean() + 1e-12)
        nxt = e2[s + int(gap * 0.8 * SR) : s + n]
        late = nxt.max() if len(nxt) else 0
        out.append((e2[p : p + int(0.03 * SR)].max() / (before + 0.4 * late + 1e-5), s, n))
    out.sort(reverse=True)
    r = []
    for q, s, n in sorted(out[:count], key=lambda v: v[1]):
        y = x[s : s + n].copy()
        if decay:
            t = np.arange(n) / SR
            y *= np.where(t < 0.03, 1.0, np.exp(-(t - 0.03) / decay))
        r.append(fades(y, 0.003, length * 0.35))
    return r


def mix(*parts):
    """[(sound, gain, start second)] on top of each other."""
    n = max(int(s * SR) + len(x) for x, g, s in parts)
    y = np.zeros(n)
    for x, g, s in parts:
        a = int(s * SR)
        y[a : a + len(x)] += x * g
    return y


def start(x, k=0.2):
    """Without the quiet before it."""
    e = rms(x, 0.004)
    a = int(np.argmax(e > e.max() * k))
    return fades(x[max(0, a - int(0.006 * SR)) :], 0.003, 0.05)


def lvl(x, r=0.12, sec=0.05):
    """As loud as the others: its loudest bit (as an ear hears it) at r."""
    y = hp(x, 90) + 0.6 * hp(x, 1800) if len(x) > 200 else x
    return x * (r / rms(y, min(sec, len(x) / SR / 2)).max())


def save(name, x, q=5):
    pk = np.abs(x).max()
    if pk > 0.89:
        # (softly rounded off, never clipped)
        k = 0.89
        y = x / k
        x = np.where(np.abs(y) > 0.7, np.sign(y) * (0.7 + 0.3 * np.tanh((np.abs(y) - 0.7) / 0.3)), y) * k
    ch = 1 if x.ndim == 1 else x.shape[1]
    p = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(q), p],
                   input=x.astype(np.float32).tobytes(), check=True)
    made.append((name, len(x) / SR, os.path.getsize(p)))


def want(name):
    return not ONLY or any(name.startswith(o) for o in ONLY)


def group(name, xs, r=0.12, q=5):
    for i, x in enumerate(xs):
        save("%s%d" % (name, i), lvl(x, r), q)


# ------------------------------------------------------------------- the wind
if want("wind"):
    # in your ears: low and close
    a = even(load("t_grass", 24, 60, 2), 1.2, 0.9)
    a = hp(lp(a, 1400, 1), 45)
    save("wind_ear", lvl(loop(a, 28, 3), 0.10, 1.0), 4)
    # in the leaves: three trees that never sound alike
    b = hp(even(load("t_birch", 2, 118), 2.0, 0.9), 220)
    c = hp(even(clean(load("t_strong", 2, 118), 1.0, 0.3), 2.0, 0.9), 200)
    d = hp(even(load("t_leaves", 5, 115), 2.0, 0.9), 200)
    s = int(24 * SR)
    for i, m in enumerate([b[3 * SR :] * 1.0 + c[: len(b) - 3 * SR] * 0.5, c[30 * SR :] + 0.6 * d[: len(c) - 30 * SR], b[62 * SR :][: 40 * SR] * 0.6 + d[60 * SR :][: 40 * SR] * 1.4]):
        save("wind_leaf%d" % i, lvl(loop(lp(m, 9500, 1), 23 + i * 2.7, 3), 0.10, 1.0), 4)
    # all the trees a long way off
    e = hp(lp(even(load("t_leaves", 5, 60, 2), 3.0, 0.8), 2600, 1), 160)
    save("wind_far", lvl(loop(e, 32, 4), 0.10, 1.0), 4)
    # falling: a roar past your ears
    f = load("w_gusty", 0.5, 21)
    g = b[8 * SR :][: len(f)]
    r = hp(even(f, 1.0, 0.9), 70)
    r = r / r.std() + 0.55 * g / g.std() + 0.35 * lp(r / r.std(), 260)
    save("wind_fall", lvl(loop(r, 16, 3), 0.13, 1.0), 4)
    # air past a quick hand
    h = hp(lp(even(b[20 * SR :][: 12 * SR], 0.5, 0.9), 3200, 2), 380)
    save("wind_hand", lvl(loop(h, 8, 1.5), 0.10, 1.0), 3)

# ------------------------------------------------------------------- the birds
if want("bird"):
    def bird(n, t0, t1, lo=1500, k=2.0):
        x = load(n, max(0, t0 - 0.6), t1 + 0.6)
        x = clean(hp(x, lo, 4), k, 0.015, 30, 1024)
        a = int((min(t0, 0.6)) * SR)
        return fades(x[a : a + int((t1 - t0) * SR)], 0.03, 0.12)
    calls = [("robin", "y_robin", 8.0, 13.8, 1600), ("robin", "y_robin", 18.0, 23.3, 1600), ("robin", "y_robin", 26.4, 33.4, 1600),
             ("lark", "y_lark", 2.1, 3.8, 1300), ("lark", "y_lark", 11.8, 13.2, 1300), ("lark", "y_lark", 21.2, 22.8, 1300),
             ("vireo", "y_vireo", 1.8, 4.1, 1700), ("vireo", "y_vireo", 9.3, 11.3, 1700),
             ("wren", "b_wren", 1.9, 6.3, 1200), ("wren", "b_wren", 9.5, 14.1, 1200),
             ("tit", "b_small", 1.0, 3.9, 2000), ("tit", "b_small", 4.1, 7.2, 2000),
             ("chip", "b_call", 2.6, 4.4, 2200), ("chip", "b_call", 5.3, 6.5, 2200),
             ("sparrow", "y_sparrow", 3.8, 5.6, 2600), ("sparrow", "y_sparrow", 17.6, 19.6, 2600),
             ("throat", "y_throat", 2.1, 3.0, 2000), ("throat", "y_throat", 16.6, 18.2, 2000),
             ("raven", "y_raven", 3.8, 5.9, 450), ("raven", "y_raven", 6.5, 8.8, 450)]
    seen = {}
    for w, n, t0, t1, lo in calls:
        i = seen.get(w, 0)
        seen[w] = i + 1
        save("bird_%s%d" % (w, i), lvl(bird(n, t0, t1, lo), 0.12, 0.1), 4)
    # a lot of them, a long way off
    x = clean(hp(load("y_dawn", 0.5, 61), 1300, 3), 1.2, 0.2, 10)
    save("bird_far", lvl(loop(even(x, 4, 0.5), 50, 4), 0.09, 0.5), 3)
    x = load("b_wings", 1.0, 6.0)
    w = clean(hp(x, 180), 1.4, 0.05)
    save("bird_wings", lvl(fades(w[: int(1.7 * SR)], 0.01, 1.2), 0.12), 4)

# ----------------------------------------------- the shrmonks (a small animal)
if want("chirp"):
    x = clean(hp(load("b_small", 0.9, 11), 1500, 4), 2.0, 0.01, 30)
    y = clean(hp(load("b_rising", 0.2, 14), 900, 4), 2.0, 0.01, 30)
    c = [x[int(a * SR) : int(b * SR)] for a, b in ((0.02, 0.36), (2.05, 2.42), (3.25, 3.62))] + hits(y, 3, 0.34, gap=0.4, band=1500)
    group("chirp", [start(speed(fades(v, 0.01, 0.08), k)) for v, k in zip(c, (0.50, 0.56, 0.47, 0.62, 0.55, 0.60))], 0.11)

# ------------------------------------------------------------------- the night
if want("night"):
    x = hp(load("n_crickets", 6, 40, 2), 900)
    save("night_crickets", lvl(loop(x, 28, 3), 0.08, 0.5), 4)
    o = clean(lp(hp(load("n_owl", 2.3, 5.4), 160, 3), 1500, 3), 1.6, 0.02, 25)
    save("night_owl", lvl(fades(o, 0.05, 0.2), 0.12, 0.1), 4)
    f = clean(hp(load("y_frogs", 3, 38), 500, 3), 1.2, 0.05)
    save("night_frogs", lvl(loop(f, 28, 3), 0.08, 0.5), 3)

# ------------------------------------------------------------------- the pond
if want("water"):
    x = hp(even(load("p_wood", 2, 47), 3, 0.6), 120)
    y = hp(even(load("p_slow", 1, 31), 3, 0.6), 200)
    n = min(len(x), len(y))
    save("water_pond", lvl(loop(clean(x[:n], 1.0, 0.2) * 0.5 + y[:n] * 0.6, 24, 3), 0.08, 1.0), 4)
    y = clean(load("p_under", 1.0, 14.6), 1.0, 0.2)
    m = load("p_bubble", 40, 60)[: len(y)]
    save("water_under", lvl(loop(lp(hp(y + 0.5 * lp(m, 700), 70), 900, 2), 11, 2), 0.09, 0.5), 3)
    s = clean(hp(load("p_splash", 0.8, 11.2), 160), 1.6, 0.03, 15)
    a = hits(s, 5, 0.75, gap=0.45, band=500, decay=0.24)
    s2 = clean(hp(load("p_spl15", 0.0, 9.6), 160), 1.6, 0.03, 15)
    a += hits(s2, 3, 0.75, gap=0.5, band=500, decay=0.24)
    group("water_hand", a, 0.12)
    j = clean(load("p_jump", 0.0, 8.9), 1.2, 0.04, 8)
    b = [fades(j[int(t * SR) : int((t + 2.3) * SR)], 0.004, 1.5) for t in (1.05, 4.72)]
    m = clean(hp(load("p_man", 0.2, 8.0), 90), 1.2, 0.05, 8)
    b.append(start(fades(m[: int(2.2 * SR)], 0.004, 1.4)))
    group("water_body", [mix((x, 1.0, 0), (lp(x, 260), 1.2, 0)) for x in b], 0.16)
    # single drops and bubbles
    p = clean(hp(load("p_bubble", 62, 112), 260), 1.8, 0.01, 20)
    group("water_drip", hits(p, 6, 0.22, gap=0.2, band=900, decay=0.05), 0.10)

# ------------------------------------------------------------ hands on things
if want("tap"):
    slap = clean(load("h_slaps", 0.8, 11.9), 1.8, 0.01, 20)
    pats = [lp(x, 2600, 1) for x in hits(slap, 6, 0.20, gap=0.6, band=400, decay=0.045)]
    punch = clean(load("h_punch", 0.0, 9.6), 1.8, 0.01, 15)
    thuds = [lp(x, 700, 2) for x in hits(punch, 6, 0.24, gap=0.5, band=200, decay=0.06)]
    P = lambda i, r=0.12: lvl(pats[i % len(pats)], r)
    T = lambda i, r=0.12: lvl(thuds[i % len(thuds)], r)
    # grass and earth: a soft thud and blades
    lv = hp(clean(load("f_leaves", 8, 40), 1.0, 0.1), 900)
    st = hp(clean(load("l_straw", 0, 24), 1.4, 0.05), 1200)
    gr = hits(st, 6, 0.26, gap=0.3, band=1500, decay=0.07)
    deep = clean(load("f_deep", 0.4, 23), 1.6, 0.03, 15)
    dr = hits(deep, 6, 0.30, gap=0.45, band=250, decay=0.08)
    group("tap_grass", [mix((T(i), 1.0, 0), (lvl(gr[i]), 0.55, 0.004), (lvl(speed(lv[int((2 + i * 4.3) * SR) :][: int(0.3 * SR)], 1.0) * np.exp(-np.arange(int(0.3 * SR)) / SR / 0.07)), 0.35, 0.01), (P(i), 0.35, 0)) for i in range(6)], 0.12)
    group("tap_dirt", [mix((T(i + 2), 0.9, 0), (lvl(dr[i]), 0.9, 0), (P(i + 1), 0.4, 0)) for i in range(6)], 0.12)
    # leaves
    cr = hp(clean(load("l_crush", 5.2, 17.2), 1.5, 0.02), 500)
    lf = hits(cr, 6, 0.34, gap=0.35, band=1500, decay=0.10)
    group("tap_leaf", [mix((lvl(x), 1.0, 0), (P(i), 0.45, 0)) for i, x in enumerate(lf)], 0.12)
    # snow: it packs under your paw
    sn = clean(load("f_snow", 0.5, 63), 1.5, 0.03, 15)
    ss = hits(sn, 6, 0.36, gap=0.55, band=400, decay=0.13)
    group("tap_snow", [mix((lvl(x), 1.0, 0), (T(i), 0.5, 0)) for i, x in enumerate(ss)], 0.11)
    # stone: a slap and the claws' click
    fs = clean(hp(load("f_stone", 0.2, 32), 700), 1.8, 0.01, 25)
    ck = hits(fs, 6, 0.14, gap=0.4, band=1200, decay=0.03)
    group("tap_stone", [mix((P(i), 1.0, 0), (lvl(ck[i]), 0.45, 0.002), (T(i), 0.45, 0)) for i in range(6)], 0.12)
    # planks: hollow; a trunk: a dull knock on bark
    ho = clean(load("h_hollow", 0.2, 6.6), 1.6, 0.01, 20)
    ho2 = clean(load("h_hollow", 8.0, 15.4), 1.6, 0.01, 20)
    w = hits(ho, 3, 0.36, gap=0.5, band=120, decay=0.11) + hits(ho2, 3, 0.36, gap=0.5, band=120, decay=0.11)
    tb = clean(load("h_table", 8, 118), 1.7, 0.01, 25)
    kn = hits(tb, 8, 0.26, gap=0.5, band=200, decay=0.06)
    group("tap_wood", [mix((lvl(w[i % len(w)]), 0.9, 0), (P(i), 0.6, 0), (lvl(kn[i]), 0.45, 0.001)) for i in range(6)], 0.12)
    group("tap_bark", [mix((lvl(speed(kn[i + 2], 0.72)), 0.8, 0), (P(i + 2), 0.8, 0), (lvl(gr[i]), 0.25, 0.004)) for i in range(6)], 0.12)
    # a mushroom: firm, a bit rubbery
    group("tap_cap", [mix((lvl(speed(thuds[i % len(thuds)], 0.85)), 1.0, 0), (lvl(speed(pats[(i + 3) % len(pats)], 0.8)), 0.75, 0.003)) for i in range(6)], 0.12)
    # crystal: a small glassy ring under the pat
    bell = clean(load("g_bell", 8.0, 12.5), 1.4, 0.005, 10)
    a = np.argmax(np.abs(bell) > np.abs(bell).max() * 0.25)
    bell = bell[max(0, a - int(0.002 * SR)) :]
    e = np.exp(-np.arange(int(0.9 * SR)) / SR / 0.16)
    group("tap_crystal", [mix((lvl(fades(speed(bell, k)[: len(e)] * e, 0.001, 0.3)), 0.40, 0), (P(i), 0.8, 0), (lvl(ck[i]), 0.35, 0)) for i, k in enumerate((1.0, 1.19, 1.35, 0.89, 1.5, 1.06))], 0.11)

# ------------------------------------------------------------------- the ropes
if want("rope"):
    b = clean(hp(load("r_boat", 0.0, 11.6), 220), 1.3, 0.02, 12)
    c = clean(hp(load("r_closer", 0.2, 4.6), 220), 1.3, 0.02, 12)
    l = clean(hp(load("r_leather", 24, 41), 260), 1.5, 0.02, 15)
    cut = lambda x, a, n: fades(x[int(a * SR) : int((a + n) * SR)], 0.05, n * 0.45)
    group("rope", [cut(b, 1.3, 0.9), cut(b, 2.4, 0.8), cut(b, 4.0, 1.0), cut(b, 5.0, 0.8), cut(c, 2.3, 0.8), cut(c, 3.1, 0.9), cut(l, 3.0, 0.7), cut(l, 7.5, 0.7)], 0.10)
    # a hand closing on one
    group("grip", [mix((x, 1.0, 0), (lvl(y, 0.05), 1.0, 0.01)) for x, y in zip([lvl(v) for v in hits(l, 4, 0.22, gap=0.3, band=700, decay=0.06)], hits(l, 4, 0.30, gap=0.25, band=900, decay=0.10))], 0.10)
    # big trees and planks groaning in a gust
    g = clean(hp(load("r_big", 5.5, 35), 110), 1.7, 0.01, 25)
    group("groan", [speed(x, 0.8) for x in hits(g, 6, 0.9, pre=0.05, gap=1.2, band=200)], 0.11)

# ------------------------------------------------------------------- eating
if want("eat"):
    x = clean(hp(load("e_chew", 0.0, 9.0), 170), 1.9, 0.01, 25)
    save("eat_bite", lvl(mix((lvl(fades(x[int(0.11 * SR) : int(0.60 * SR)], 0.004, 0.25)), 1.0, 0), (lvl(hits(hp(clean(load("l_crush", 5.2, 17.2), 1.5, 0.02), 500), 2, 0.25, gap=0.35, band=1500, decay=0.06)[0]), 0.35, 0.0)), 0.13))
    group("eat_chew", [fades(x[int(a * SR) : int(b * SR)], 0.02, 0.15) for a, b in ((1.7, 3.4), (3.45, 5.3), (5.35, 7.3))], 0.12)
    m = clean(hp(load("y_mud", 4, 100), 90), 1.6, 0.01, 30)
    pl = hits(m, 14, 0.30, gap=0.4, band=120, decay=0.08)
    save("eat_gulp", lvl(mix((lvl(lp(pl[0], 900)), 1.0, 0), (lvl(lp(speed(pl[1], 1.25), 1100)), 0.8, 0.13)), 0.12))
    # a tummy that isn't happy: slow bubbles through a wall
    def tummy(seed, sec):
        r = np.random.default_rng(seed)
        parts, t = [], 0.0
        while t < sec:
            k = r.uniform(0.38, 0.85)
            a = np.sin(np.pi * min(1, (t + 0.15) / sec)) ** 0.7
            parts.append((lvl(speed(pl[r.integers(len(pl))], k)), a * r.uniform(0.35, 1.0), t))
            t += r.uniform(0.03, 0.17)
        y = mix(*parts)
        return fades(lp(hp(y, 75), 620, 2) + 0.25 * lp(hp(y, 300), 1500), 0.03, 0.3)
    group("eat_tummy", [tummy(3, 1.6), tummy(8, 2.3), tummy(21, 1.1), tummy(34, 1.9)], 0.13)
    # breath in, and a long one out
    y = clean(hp(load("e_yawn", 7.8, 14.2), 160), 1.8, 0.02, 25)
    c = lambda a, b: y[int((a - 7.8) * SR) : int((b - 7.8) * SR)]
    save("eat_yawn", mix((lvl(fades(speed(c(8.36, 8.99), 0.72), 0.25, 0.15)), 0.55, 0), (lvl(fades(speed(c(9.50, 9.72), 0.62), 0.05, 0.2)), 0.35, 0.84), (lvl(fades(speed(c(12.99, 13.85), 0.66), 0.06, 0.75)), 0.9, 0.95)))

# ------------------------------------------------------------------- the mine
if want("mine"):
    a = clean(load("m_break", 2.6, 62), 1.6, 0.01, 25)
    hv = clean(load("m_heavy", 0.0, 10), 1.3, 0.01, 15)
    ti = clean(load("m_tools", 1.5, 25), 1.6, 0.01, 25)
    x = hits(a, 6, 0.5, gap=1.0, band=400, decay=0.13, bad=((29.5, 34.5),))
    y = hits(ti, 6, 0.30, gap=0.8, band=1500, decay=0.07)
    group("mine_hit", [mix((lvl(p), 1.0, 0), (lvl(q), 0.7, 0)) for p, q in zip(x, y)], 0.14)
    group("mine_fall", [start(fades(hv[int(t * SR) : int((t + 1.0) * SR)], 0.004, 0.7)) for t in (0.13, 2.62, 4.55)], 0.13)
    d = clean(load("m_dig", 0, 5.8), 1.3, 0.02, 20)
    group("mine_dig", hits(d, 5, 0.42, gap=0.35, band=500, decay=0.13), 0.12)
    db = clean(hp(load("m_debris", 0.2, 28), 200), 1.4, 0.05, 15)
    group("mine_crumble", [fades(db[int(t * SR) : int((t + 1.3) * SR)], 0.05, 0.9) for t in (0.4, 2.0, 5.2)], 0.11)

# ------------------------------------------------------------------- hot rock
if want("lava"):
    m = clean(hp(load("y_mud", 2, 60), 70), 1.2, 0.05, 20)
    v = lp(hp(even(load("l_volcano", 0.5, 25), 2, 0.7), 40), 500)
    n = min(len(m), int(30 * SR))
    v = np.concatenate([loop(v, 20, 3)] * 2)[:n]
    save("lava", lvl(loop(lvl(speed(m[:n], 0.8), 0.12, 0.2)[: int(24 * SR)] + lvl(v, 0.05, 1.0)[: int(24 * SR)], 21, 2.5), 0.12, 0.3), 4)

for n, s, b in made:
    print("%-16s %6.2f s %5.1f KB" % (n, s, b / 1024))
print("%d sounds, %.2f MB" % (len(made), sum(b for _, _, b in made) / 1e6))
