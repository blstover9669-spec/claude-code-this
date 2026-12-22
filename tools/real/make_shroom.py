#!/usr/bin/env python3
"""REAL SCRAMBLE's glowshroom, the one you pick and eat: a curved cap with a
rolled edge, thin gills under it, a bent stalk with a torn ring.
usage: make_shroom.py OUT   (OUT.bin/.json for build_map.gd)
paint: r = how open to the sky, g = 0 cap, 0.25 its underside, 0.5 gill, 0.75
stalk, 1 ring; b = how far out (cap, gills) or up (stalk); a = its own shade"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meshlib import norm, perlin, smooth, tangents_uv, write  # noqa: E402

rng = np.random.default_rng(77)
R, H, CAP_Y = 0.074, 0.040, 0.104
P, N, C, U, I = [], [], [], [], []
count = 0


def add(p, n, c, u, i):
    global count
    P.append(p); N.append(n); C.append(c); U.append(u); I.append(np.asarray(i) + count)
    count += len(p)


def grid(rows, cols, wrap=False):
    r, c = np.meshgrid(np.arange(rows - 1), np.arange(cols - 1), indexing="ij")
    a = (r * cols + c).ravel()
    return np.concatenate([np.stack([a, a + 1, a + cols], 1), np.stack([a + 1, a + cols + 1, a + cols], 1)])


def paint(n, r, g, b, a):
    return np.stack([np.broadcast_to(np.asarray(v, float), (n,)) for v in (r, g, b, a)], 1)


# where the stalk goes: it bends a little under the cap
def mid(t):
    t = np.asarray(t, float)
    return np.stack([0.010 * np.sin(t * 2.2) - 0.0195 * t ** 2 * 0.45, t * CAP_Y, 0.006 * np.sin(t * 3.0 + 0.4) - 0.0024], -1)


top = mid(1.0)
SEG = 72
th = np.linspace(0, 2 * np.pi, SEG + 1)
ring = np.stack([np.cos(th), np.zeros_like(th), np.sin(th)], 1)
w1 = perlin(ring * 1.7 + 5.2)
w2 = perlin(ring * 4.3 + 9.1)
edge = R * (1 + 0.055 * w1 + 0.030 * w2)
lift = 0.0050 * w1 + 0.0035 * w2
# the cap from the middle, over the rolled edge, and in underneath
k = np.linspace(0, 1, 17)
prof = [(np.sin(v * np.pi / 2 * 0.98), 1 - v ** 2.3 * 0.93 - 0.05 * np.exp(-(v / 0.18) ** 2) * -1.0, 0, v) for v in k]
prof += [(1.008, 0.020, 0, 1.0), (1.000, -0.055, 0, 1.0), (0.975, -0.085, 0.12, 1.0), (0.945, -0.055, 0.25, 0.95)]
prof += [(v, -0.055 + 0.30 * (1 - v) ** 1.2, 0.25, v) for v in np.linspace(0.86, 0.13, 8)]
rows = len(prof)
pp = np.zeros((rows, SEG + 1, 3))
cc = np.zeros((rows, SEG + 1, 4))
uu = np.zeros((rows, SEG + 1, 2))
for j, (rr, yy, kind, t) in enumerate(prof):
    pp[j, :, 0] = ring[:, 0] * rr * edge
    pp[j, :, 2] = ring[:, 2] * rr * edge
    pp[j, :, 1] = yy * H + lift * rr ** 2
    q = pp[j] * 60
    pp[j] += np.stack([np.zeros(SEG + 1), 0.0011 * perlin(q + 3.0) * (kind == 0) * (1 - t ** 4 * 0.5), np.zeros(SEG + 1)], 1)
    under = smooth(0.0, 0.25, kind)
    cc[j] = paint(SEG + 1, 1.0 - under * (0.45 + 0.35 * (1 - rr)), kind, t, 0.5)
    uu[j] = np.stack([th / (2 * np.pi), np.full(SEG + 1, t)], 1)
pp[0, :, [0, 2]] = 0
pp[:, SEG] = pp[:, 0]
cap = pp + top
F = grid(rows, SEG + 1)


def normals(p, f):
    n = np.zeros_like(p)
    fn = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    for c in range(3):
        np.add.at(n, f[:, c], fn)
    return n


V = cap.reshape(-1, 3)
n = normals(V, F).reshape(rows, SEG + 1, 3)
n[:, 0] += n[:, SEG]
n[:, SEG] = n[:, 0]
n[0] = n[0].sum(0)
n = norm(n.reshape(-1, 3))
if n[0, 1] < 0:
    F = F[:, [0, 2, 1]]
    n = -n
add(V, n, cc.reshape(-1, 4), uu.reshape(-1, 2), F)

# the gills: thin blades from the stalk to the edge, every other one shorter
G = 96
for g in range(G):
    a = 2 * np.pi * (g + 0.25 * rng.uniform(-1, 1)) / G
    d = np.array([np.cos(a), 0, np.sin(a)])
    side = np.array([-np.sin(a), 0, np.cos(a)])
    e = np.interp(a % (2 * np.pi), th, edge)
    lf = np.interp(a % (2 * np.pi), th, lift)
    r0 = 0.17 if g % 4 == 0 else (0.34 if g % 2 == 0 else 0.62)
    s = np.linspace(r0, 0.955, 7)
    depth = np.sin(np.clip((s - r0) / (0.955 - r0), 0, 1) ** 0.6 * np.pi) ** 0.6 * 0.0078 * (0.8 + 0.4 * (g % 2 == 0)) + 0.0004
    root = (-0.055 + 0.30 * np.maximum(1 - s, 0) ** 1.2) * H + lf * s ** 2 + 0.0006
    wob = 0.0007 * np.sin(s * 19 + g * 1.7)
    base = d * (s * e)[:, None] + side * wob[:, None]
    hi = base + np.stack([np.zeros(7), root, np.zeros(7)], 1)
    lo = base + side * (0.0006 * np.sin(s * 11 + g))[:, None] + np.stack([np.zeros(7), root - depth, np.zeros(7)], 1)
    p = np.concatenate([hi, lo]) + top
    nn = np.tile(side, (14, 1))
    sh = np.concatenate([np.full(7, 0.22), np.full(7, 0.62)])
    add(p, nn, paint(14, sh, 0.5, np.concatenate([s, s]), rng.random()), np.stack([np.concatenate([s, s]), np.repeat([0.0, 1.0], 7)], 1), grid(2, 7))

# the stalk: fibres, a fat foot
S, T = 22, 26
t = np.concatenate([[0.0, 0.004], np.linspace(0.03, 1.03, T - 2)])
c = mid(t)
dc = norm(np.gradient(c, axis=0))
rad = 0.0102 + 0.0035 * (1 - t) + 0.0080 * np.exp(-((t - 0.05) / 0.13) ** 2) + 0.0030 * smooth(0.86, 1.03, t)
rad[0] *= 0.02
rad[1] *= 0.80
sa = np.linspace(0, 2 * np.pi, S + 1)
x = norm(np.cross(dc, [0, 0, 1.0]))
z = np.cross(x, dc)
p = np.zeros((T, S + 1, 3))
rib = 1 + 0.035 * np.sin(sa * 9)[None] + 0.05 * perlin(np.stack([np.cos(sa), np.sin(sa), np.zeros_like(sa)], 1) * 2.0)[None]
for j in range(T):
    p[j] = c[j] + (x[j] * np.cos(sa)[:, None] + z[j] * np.sin(sa)[:, None]) * (rad[j] * rib[0])[:, None]
p[:, S] = p[:, 0]
F = grid(T, S + 1)
V = p.reshape(-1, 3)
n = normals(V, F).reshape(T, S + 1, 3)
n[:, 0] += n[:, S]
n[:, S] = n[:, 0]
n = norm(n.reshape(-1, 3))
out = V - np.repeat(c, S + 1, 0)
if (n * out).sum() < 0:
    F = F[:, [0, 2, 1]]
    n = -n
tt = np.repeat(t, S + 1)
add(V, n, paint(len(V), 1 - 0.55 * smooth(0.72, 1.0, tt) - 0.35 * smooth(0.12, 0.0, tt), 0.75, np.clip(tt, 0, 1), 0.5), np.stack([np.tile(sa / (2 * np.pi), T), tt], 1), F)

# the ring: a scrap of the skin that covered the gills
sa = np.linspace(0, 2 * np.pi, 41)
rows = 6
at = mid(0.70)
p = np.zeros((rows, 41, 3))
rip = 1 + 0.30 * perlin(np.stack([np.cos(sa), np.sin(sa), 0 * sa], 1) * 2.3 + 4.0)
for j in range(rows):
    q = j / (rows - 1)
    r = 0.0098 + q * 0.0125 * rip
    y = -0.0022 * q - 0.0125 * q ** 2 * rip + 0.0012 * np.sin(sa * 7 + 1.0) * q
    p[j] = at + np.stack([np.cos(sa) * r, y, np.sin(sa) * r], 1)
p[:, 40] = p[:, 0]
F = grid(rows, 41)
V = p.reshape(-1, 3)
n = norm(normals(V, F))
if n[:, 1].sum() < 0:
    F = F[:, [0, 2, 1]]
    n = -n
add(V, n, paint(len(V), 0.75, 1.0, np.repeat(np.linspace(0, 1, rows), 41), 0.5), np.stack([np.tile(sa / (2 * np.pi), rows), np.repeat(np.linspace(0, 1, rows), 41)], 1), F)

m = dict(p=np.concatenate(P), n=np.concatenate(N), c=np.concatenate(C), uv=np.concatenate(U), i=np.concatenate(I))
m["uv2"] = np.zeros_like(m["uv"])
m["t"] = np.zeros((len(m["p"]), 4))
m["has_t"] = False
print("%d corners, %d triangles, %.2f MB" % (len(m["p"]), len(m["i"]), write(sys.argv[1], {"q10_shroom": m}) / 1e6))
