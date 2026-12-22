#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): four puffs of cloud, worked out in 3D (how
light gets through real mist), and pictures of each lit from the right, the
left, above, below, the front and behind. The game mixes them by where the sun
is, so the clouds are lit right at any time of day.
Usage: python3 tools/real/make_clouds.py quest/data/real/tex

  clouds_a  how thick; lit from: right, above, behind   (r g b), thick (a)
  clouds_n  lit from: left, below, in front              (r g b)
"""
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meshlib import perlin, smooth  # noqa: E402

OUT = sys.argv[1]
N, D, SIZE = 224, 112, 512


def fbm(p, oct, gain=0.55):
    s, a, t = 0.0, 1.0, 0.0
    for k in range(oct):
        s = s + a * perlin(p * 2.07 ** k + 11.3 * k)
        t += a
        a *= gain
    return s / t


def puff(seed):
    rng = np.random.default_rng(seed)
    x = (np.arange(N) + 0.5) / N * 2 - 1
    z = (np.arange(D) + 0.5) / D * 2 - 1
    # (y up the picture, x across, z towards us)
    Y, X, Z = np.meshgrid(-x, x, z, indexing="ij")
    # a heap of round lumps, flatter below
    d = np.full(X.shape, 9.0, np.float32)
    n = 11
    for k in range(n):
        r = rng.uniform(0.24, 0.44) if k else 0.52
        a, h = rng.uniform(0, 6.28), rng.uniform(-0.25, 0.32)
        q = rng.uniform(0.10, 0.44) if k else 0.0
        c = (np.cos(a) * q, h if k else -0.05, np.sin(a) * q)
        e = np.sqrt((X - c[0]) ** 2 + ((Y - c[1]) * np.where(Y < c[1], 1.25, 1.0)) ** 2 + (Z - c[2]) ** 2) - r
        kk = 0.10
        hh = np.clip(0.5 + 0.5 * (d - e) / kk, 0, 1)
        d = d * (1 - hh) + e * hh - kk * hh * (1 - hh)
    P = np.stack([X, Y, Z], -1) + seed * 3.7
    # billows bite into it, finer and finer
    big = fbm(P * 2.3, 2)
    fine = fbm(P * 6.5 + 5, 3)
    bil = np.abs(fbm(P * 4.2 + 9, 2)) * 1.6
    e = d + 0.13 * big + 0.13 * (bil - 0.35) + 0.075 * fine
    den = smooth(0.03, -0.20, e) * 1.0
    edge = np.maximum(np.maximum(np.abs(X), np.abs(Y)), np.abs(Z))
    den = den * smooth(0.98, 0.86, edge)
    return den.astype(np.float32)


def shot(seed):
    den = puff(seed)
    sig = 11.0
    dx, dz = 2.0 / N, 2.0 / D
    # light left after coming in from each side (and light that's bounced
    # about in there: it gets deeper, softly)
    def lit(axis, back, step):
        q = np.flip(den, axis) if back else den
        tau = np.cumsum(q, axis) * step * sig
        t = 0.60 * np.exp(-tau) + 0.27 * np.exp(-tau * 0.25) + 0.13 * np.exp(-tau * 0.06)
        return np.flip(t, axis) if back else t
    # y goes down the first axis: index 0 is the top
    L = {"top": lit(0, False, dx), "bottom": lit(0, True, dx), "left": lit(1, False, dx), "right": lit(1, True, dx), "back": lit(2, False, dz), "front": lit(2, True, dz)}
    # look through it from the front (z = +1 side)
    f = np.flip(den, 2)
    tau = np.cumsum(f, 2) * dz * sig
    Tv = np.exp(-(tau - f * dz * sig * 0.5))
    w = Tv * (1 - np.exp(-f * dz * sig))
    al = w.sum(2)
    out = {}
    for k, v in L.items():
        out[k] = (w * np.flip(v, 2)).sum(2) / np.maximum(al, 1e-3)
    return al, out


def one(seed):
    al, o = shot(seed)
    im = lambda a: np.array(Image.fromarray((np.clip(a, 0, 1) * 65535).astype(np.uint16)).resize((SIZE, SIZE), Image.BICUBIC), np.float32) / 65535
    a = np.dstack([im(o["right"]), im(o["top"]), im(o["back"]), im(np.clip(al * 1.02, 0, 1))])
    b = np.dstack([im(o["left"]), im(o["bottom"]), im(o["front"])])
    return a, b


if __name__ == "__main__":
    with Pool(4) as p:
        r = p.map(one, [3, 8, 14, 21])
    A = np.vstack([np.hstack([r[0][0], r[1][0]]), np.hstack([r[2][0], r[3][0]])])
    B = np.vstack([np.hstack([r[0][1], r[1][1]]), np.hstack([r[2][1], r[3][1]])])
    Image.fromarray((np.clip(A, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT + "/clouds_a.webp", "WEBP", quality=90, alpha_quality=95, method=4, exact=True)
    Image.fromarray((np.clip(B, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT + "/clouds_n.webp", "WEBP", quality=90, method=4)
    print("clouds", A.shape, "thick", A[..., 3].mean().round(2))
