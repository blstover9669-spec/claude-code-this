#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): how the sky looks for every height of the sun,
worked out from how real air scatters light (Rayleigh, haze, ozone, and light
bouncing about in the air: Hillaire 2020's way), plus smooth noise for all the
materials. Usage: python3 tools/real/make_sky.py quest/data/real

  sky.bin     half floats: [air light][haze light], each SUN x UP x ROUND x rgb,
              then the sun's own colour through the air (SUN x rgb)
  noise3.bin  64^3 rgba bytes: smooth noise (repeats) and its slopes
  hair3.bin   64^3 bytes: fine, evenly spaced specks (where each hair grows)
  noise2.webp 512^2 rgba: cloud noises (repeat)
"""
import os
import sys

import numpy as np
from PIL import Image

OUT = sys.argv[1]
AZ, EL, SU = 32, 48, 48
RG, RT = 6360.0, 6460.0                       # km
BR = np.array([5.802e-3, 13.558e-3, 33.1e-3])  # per km
BMS, BMA = 3.996e-3, 4.40e-3
BO = np.array([0.650e-3, 1.881e-3, 0.085e-3])
EYE = RG + 1.6                                 # above a sea of clouds
GROUND = 0.75                                  # (clouds below: bright)
SMIN, SMAX = np.radians(-9.0), np.radians(75.0)


def dens(h):
    return np.exp(-h / 8.0), np.exp(-h / 1.2) * 0.55, np.maximum(0, 1 - np.abs(h - 25) / 15)


def ext(h):
    r, m, o = dens(h)
    return r[..., None] * BR + m[..., None] * (BMS + BMA) + o[..., None] * BO


def to_top(r, mu):
    return -r * mu + np.sqrt(np.maximum(r * r * (mu * mu - 1) + RT * RT, 0))


def hits_ground(r, mu):
    return (mu < 0) & (r * r * (mu * mu - 1) + RG * RG >= 0)


def to_ground(r, mu):
    return -r * mu - np.sqrt(np.maximum(r * r * (mu * mu - 1) + RG * RG, 0))


# light left after going from height r out of the air, in direction mu
NR, NM = 64, 256


def trans_table():
    r = np.linspace(RG + 0.001, RT, NR)[:, None]
    mu = np.linspace(-0.2, 1, NM)[None]
    L = to_top(r, mu)
    n = 200
    t = (np.arange(n) + 0.5) / n
    s = L[..., None] * t
    h = np.sqrt(r[..., None] ** 2 + s * s + 2 * r[..., None] * mu[..., None] * s) - RG
    od = (ext(np.maximum(h, 0)) * (L / n)[..., None, None]).sum(2)
    T = np.exp(-od)
    T[np.broadcast_to(hits_ground(r, mu), T.shape[:2])] = 0
    return T


TT = trans_table()


def trans(r, mu):
    x = np.clip((r - RG - 0.001) / (RT - RG - 0.001), 0, 1) * (NR - 1)
    y = np.clip((mu + 0.2) / 1.2, 0, 1) * (NM - 1)
    i, j = np.minimum(x.astype(int), NR - 2), np.minimum(y.astype(int), NM - 2)
    a, b = (x - i)[..., None], (y - j)[..., None]
    # (the horizon is soft: the sun sinks behind it bit by bit)
    return (TT[i, j] * (1 - a) + TT[i + 1, j] * a) * (1 - b) + (TT[i, j + 1] * (1 - a) + TT[i + 1, j + 1] * a) * b


def ms_table(n=32):
    """Light that has bounced twice or more (Hillaire)."""
    r = np.linspace(RG + 0.01, RT - 0.01, n)
    ms = np.linspace(-0.3, 1, n)
    out = np.zeros((n, n, 3))
    k = 64
    i = np.arange(k) + 0.5
    ph, ct = np.pi * (1 + 5 ** 0.5) * i, 1 - 2 * i / k
    st = np.sqrt(1 - ct * ct)
    D = np.stack([st * np.cos(ph), ct, st * np.sin(ph)], 1)
    for a in range(n):
        for b in range(n):
            sun = np.array([np.sqrt(max(0, 1 - ms[b] ** 2)), ms[b], 0])
            L2, F = np.zeros(3), np.zeros(3)
            mu = D[:, 1]
            hg = hits_ground(r[a], mu)
            L = np.where(hg, to_ground(r[a], mu), to_top(r[a], mu))
            N = 20
            t = (np.arange(N) + 0.5) / N * L[:, None]
            p = np.array([0, r[a], 0]) + D[:, None] * t[..., None]
            rr = np.linalg.norm(p, axis=2)
            h = np.maximum(rr - RG, 0)
            e = ext(h) * (L / N)[:, None, None]
            Tv = np.exp(-(np.cumsum(e, 1) - e * 0.5))
            dr, dm, _ = dens(h)
            sc = dr[..., None] * BR + dm[..., None] * BMS
            mus = (p @ sun) / rr
            Ts = trans(rr, mus)
            dl = (L / N)[:, None, None]
            L2 = (Tv * sc * Ts * dl).sum(1) / (4 * np.pi)
            F = (Tv * sc * dl).sum(1)
            # the ground (clouds) lights the air too
            q = p[:, -1] / rr[:, -1:]
            g = np.where(hg[:, None], np.exp(-e.sum(1)) * trans(np.full(k, RG + 0.01), q @ sun) * np.maximum(q @ sun, 0)[:, None] * GROUND / np.pi, 0)
            L2 = (L2 + g).mean(0)
            F = F.mean(0)
            out[a, b] = L2 / (1 - np.minimum(F, 0.95))
    return out


def lut2(T, r, mu, lo, hi):
    n = T.shape[0]
    x = np.clip((r - RG - 0.01) / (RT - RG - 0.02), 0, 1) * (n - 1)
    y = np.clip((mu - lo) / (hi - lo), 0, 1) * (n - 1)
    i, j = np.minimum(x.astype(int), n - 2), np.minimum(y.astype(int), n - 2)
    a, b = (x - i)[..., None], (y - j)[..., None]
    return (T[i, j] * (1 - a) + T[i + 1, j] * a) * (1 - b) + (T[i, j + 1] * (1 - a) + T[i + 1, j + 1] * a) * b


def sky():
    MS = ms_table()
    # up: 0 horizon, 1 straight up (more of them near the horizon)
    el = (np.linspace(0, 1, EL) ** 2) * np.pi / 2
    az = np.linspace(0, np.pi, AZ)
    su = np.linspace(SMIN, SMAX, SU)
    air, haze, direct = np.zeros((SU, EL, AZ, 3)), np.zeros((SU, EL, AZ, 3)), np.zeros((SU, 3))
    E, A = np.meshgrid(el, az, indexing="ij")
    D = np.stack([np.cos(E) * np.cos(A), np.sin(E), np.cos(E) * np.sin(A)], -1)
    mu = np.maximum(D[..., 1], 0.0005)
    L = to_top(EYE, mu)
    N = 48
    # (shorter steps close by)
    u = (np.arange(N + 1) / N) ** 2.0
    t0, t1 = u[:-1], u[1:]
    t = (t0 + t1) / 2 * L[..., None]
    dl = (t1 - t0) * L[..., None]
    p = np.array([0, EYE, 0]) + D[..., None, :] * t[..., None]
    rr = np.linalg.norm(p, axis=-1)
    h = np.maximum(rr - RG, 0)
    e = ext(h) * dl[..., None]
    Tv = np.exp(-(np.cumsum(e, 2) - e * 0.5))
    dr, dm, _ = dens(h)
    for s in range(SU):
        sun = np.array([np.cos(su[s]), np.sin(su[s]), 0])
        mus = (p @ sun) / rr
        Ts = trans(rr, mus)
        m2 = lut2(MS, rr, mus, -0.3, 1)
        c = D @ sun
        pr = (3 / (16 * np.pi) * (1 + c * c))[..., None]
        sr, sm = dr[..., None] * BR, dm[..., None] * BMS
        air[s] = pr * (Tv * sr * Ts * dl[..., None]).sum(2) + (Tv * (sr + sm) * m2 * dl[..., None]).sum(2)
        haze[s] = (Tv * sm * Ts * dl[..., None]).sum(2)
        direct[s] = trans(np.array([EYE]), np.array([np.sin(su[s])]))[0]
    print("blue sky overhead, sun at 45:", (air[int((np.radians(45) - SMIN) / (SMAX - SMIN) * (SU - 1)), -1, 0]).round(4))
    print("sun colours:", [(round(float(np.degrees(su[k]))), direct[k].round(3).tolist()) for k in range(0, SU, 6)])
    f = lambda q: q.astype(np.float16).tobytes()
    open(os.path.join(OUT, "sky.bin"), "wb").write(f(air) + f(haze) + f(direct))


def tile_noise(shape, beta, seed, lo=1.0, hi=1e9):
    """Noise that repeats: random waves, the big ones stronger."""
    rng = np.random.default_rng(seed)
    f = np.fft.fftn(rng.normal(size=shape))
    ks = np.meshgrid(*[np.fft.fftfreq(n) * n for n in shape], indexing="ij")
    k = np.sqrt(sum(q * q for q in ks))
    w = np.where((k >= lo) & (k <= hi), np.maximum(k, 1e-6) ** (-beta), 0)
    x = np.fft.ifftn(f * w).real
    return x / x.std()


def noises():
    n = 64
    v = tile_noise((n, n, n), 2.6, 1, 2, 26)
    x = np.clip(0.5 + v * 0.19, 0, 1)
    g = [np.roll(x, -1, a) - np.roll(x, 1, a) for a in range(3)]
    k = 1.0 / (np.abs(np.stack(g)).max() * 0.75)
    # texture axes: x is the last one
    rgba = np.stack([x, 0.5 + 0.5 * np.clip(g[2] * k, -1, 1), 0.5 + 0.5 * np.clip(g[1] * k, -1, 1), 0.5 + 0.5 * np.clip(g[0] * k, -1, 1)], -1)
    open(os.path.join(OUT, "noise3.bin"), "wb").write((rgba * 255 + 0.5).astype(np.uint8).tobytes())
    v = tile_noise((n, n, n), 0.0, 9, 13, 25)
    r = np.argsort(np.argsort(v.reshape(-1))) / v.size          # (every shade as common)
    open(os.path.join(OUT, "hair3.bin"), "wb").write((r.reshape(n, n, n) * 255 + 0.5).astype(np.uint8).tobytes())
    n = 512
    a = np.clip(0.5 + tile_noise((n, n), 1.75, 2, 3, 200) * 0.17, 0, 1)
    b = np.clip(0.5 + tile_noise((n, n), 1.35, 3, 6, 250) * 0.17, 0, 1)
    c = 1 - np.abs(tile_noise((n, n), 1.7, 4, 4, 120)) * 0.75
    # wispy: stretched along one way
    rng = np.random.default_rng(5)
    f = np.fft.fft2(rng.normal(size=(n, n)))
    kx, ky = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n)
    k = np.hypot(kx * 3.2, ky)
    w = np.where(np.hypot(kx, ky) >= 1, np.maximum(k, 3.0) ** -1.6, 0)
    d = np.fft.ifft2(f * w).real
    d = np.clip(0.5 + d / d.std() * 0.17, 0, 1)
    Image.fromarray((np.dstack([a, b, np.clip(c, 0, 1), d]) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "tex", "noise2.webp"), "WEBP", quality=90, alpha_quality=90, method=4, exact=True)


sky()
noises()
