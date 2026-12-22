#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): where every tuft of grass, fern, clover and
flower stands, on every island you can walk on (none on the plaza, the paths,
in the pond, or inside anything solid).
Usage: python3 tools/real/make_grass.py quest/data/real/grass.bin

grass.bin: "RGR1", how many chunks (u32), then per chunk: kind (u32), its
corner x, y, z (f32), how many (u32), then for each plant 12 bytes: x, z
(u16, 0 to 65535 = 0 to CHUNK m), y (i16, mm above the corner), turn (u8),
size (u8), hue (u8), how much sky it sees (u8), lean x, lean z (i8).
"""
import json
import os
import struct
import sys

import numpy as np
from scipy.spatial import cKDTree

OUT = sys.argv[1]
MAPFILE = sys.argv[2]
sys.argv = [sys.argv[0], "/dev/null"]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_map as M  # noqa: E402
from meshlib import fbm, perlin, smooth  # noqa: E402

CHUNK = 4.0
rng = np.random.default_rng(1212)
COL = [c for c in M.LV["colliders"] if c["tag"] == "" and c["m"] != "cloud"]


def sdf(p):
    """How far points are from anything solid that stands on the ground."""
    d = np.full(len(p), 9.0)
    for c in COL:
        cc, br, q = np.array(c["c"]), c["br"], c["p"]
        o = np.where(np.linalg.norm(p - cc, axis=1) < br + 0.6)[0]
        if len(o) == 0:
            continue
        v = p[o] - cc
        t = c["t"]
        if t == 0:
            r = np.linalg.norm(v, axis=1) - q[0]
        elif t == 1:
            B = np.array(q[4:13]).reshape(3, 3)
            l = np.abs(v @ B.T) - np.array(q[0:3])
            r = np.linalg.norm(np.maximum(l, 0), axis=1) + np.minimum(l.max(1), 0) - q[3]
        elif t == 2:
            a, ab = np.array(q[0:3]), np.array(q[3:6])
            pa = p[o] - a
            h = np.clip((pa @ ab) * q[6], 0, 1)
            r = np.linalg.norm(pa - ab * h[:, None], axis=1) - q[7]
        elif t == 3:
            a = np.hypot(v[:, 0], v[:, 2]) - q[0]
            b = np.abs(v[:, 1]) - q[1]
            r = np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0)) - q[2]
        else:
            rad = np.array(q[0:3])
            k0 = np.linalg.norm(v / rad, axis=1)
            k1 = np.linalg.norm(v / rad / rad, axis=1)
            r = np.where(k1 > 1e-9, k0 * (k0 - 1) / np.maximum(k1, 1e-9), -rad.min())
            if q[3] > 0:
                r = np.maximum(r, -v[:, 1])
            elif q[3] < 0:
                r = np.maximum(r, v[:, 1])
        d[o] = np.minimum(d[o], r)
    return d


# how much sky the ground sees, from the map just made
head = {h["name"]: h for h in json.load(open(MAPFILE + ".json"))}
raw = open(MAPFILE + ".bin", "rb").read()
sky = {}
for r in range(len(M.REG)):
    h = head["s%d_ground" % r]
    o = h["off"]
    P = np.frombuffer(raw, np.float32, h["verts"] * 3, o["p"][0]).reshape(-1, 3)
    C = np.frombuffer(raw, np.uint8, h["verts"] * 4, o["c"][0]).reshape(-1, 4)
    sky[r] = (cKDTree(P[:, [0, 2]]), C[:, 0] / 255.0)


def scatter(reg, dens):
    """Evenly spread random points on an island's top."""
    cx, cz, R, _ = M.REG[reg]
    s = 1 / np.sqrt(dens)
    n = int(2 * R / s) + 1
    g = np.stack(np.meshgrid(np.arange(n), np.arange(n), indexing="ij"), -1).reshape(-1, 2) * s
    g = g + rng.uniform(0, s, g.shape) + [cx - R, cz - R]
    return g[np.hypot(g[:, 0] - cx, g[:, 1] - cz) < R - 0.02]


def info(reg, g):
    x, z = g[:, 0], g[:, 1]
    y = M.ground_y(x, z, reg)
    moss, path, wet = M.ground_paint(x, z, reg)
    d, i = sky[reg][0].query(g, k=3)
    w = 1 / np.maximum(d, 0.02)
    V = (sky[reg][1][i] * w).sum(1) / w.sum(1)
    s = sdf(np.stack([x, y + 0.05, z], 1))
    pond = M.pond_y(x, z) if reg == 0 else np.full(len(x), 9.0)
    return x, y, z, moss, path, wet, V, s, pond


chunks = []


def put(kind, x, y, z, size, hue, V, lean=None):
    """Into chunks, in a mixed-up order (far away only the first ones are drawn)."""
    if len(x) == 0:
        return 0
    lean = np.zeros((len(x), 2)) if lean is None else lean
    cx, cz = np.floor(x / CHUNK).astype(int), np.floor(z / CHUNK).astype(int)
    for k in np.unique(np.stack([cx, cz], 1), axis=0):
        o = np.where((cx == k[0]) & (cz == k[1]))[0]
        o = rng.permutation(o)
        base = np.array([k[0] * CHUNK, y[o].min(), k[1] * CHUNK])
        b = np.zeros(len(o), np.dtype([("x", "<u2"), ("z", "<u2"), ("y", "<i2"), ("t", "u1"), ("s", "u1"), ("h", "u1"), ("v", "u1"), ("lx", "i1"), ("lz", "i1")]))
        b["x"] = np.clip((x[o] - base[0]) / CHUNK * 65535, 0, 65535)
        b["z"] = np.clip((z[o] - base[2]) / CHUNK * 65535, 0, 65535)
        b["y"] = np.clip((y[o] - base[1]) * 1000, -32000, 32000)
        b["t"] = rng.integers(0, 256, len(o))
        b["s"] = np.clip(size[o] * 128, 1, 255)
        b["h"] = np.clip(hue[o] * 255, 0, 255)
        b["v"] = np.clip(V[o] * 255, 0, 255)
        b["lx"] = np.clip(lean[o, 0] * 127, -127, 127)
        b["lz"] = np.clip(lean[o, 1] * 127, -127, 127)
        chunks.append((kind, base, b.tobytes(), len(o)))
    return len(x)


GRASS, TALL, CLOVER, FERN, DAISY, PINK, LITTER = range(7)
total = {}
for reg in range(len(M.REG)):
    cx, cz, R, top = M.REG[reg]
    # -------- the lawn: about 46 tufts a square metre, a dozen blades each
    g = scatter(reg, 46.0)
    x, y, z, moss, path, wet, V, s, pond = info(reg, g)
    p = np.stack([x, np.full_like(x, 5.5), z], 1)
    n1, n2 = fbm(p * 0.33, 3), fbm(p * 1.4, 2)
    keep = 1.0 - smooth(0.22, 0.60, path + 0.25 * n2)
    keep *= 1.0 - 0.62 * smooth(0.45, 1.0, moss) * smooth(-0.3, 0.2, n2)
    keep *= smooth(0.02, 0.10, s) * smooth(-0.04, 0.02, pond)
    keep *= 0.35 + 0.65 * smooth(0.10, 0.45, V)
    ok = rng.random(len(x)) < keep
    size = 0.62 + 0.38 * smooth(-0.35, 0.45, n1) + 0.10 * rng.normal(size=len(x)) + 0.30 * smooth(0.25, 0.05, s) * (s > 0.02)
    size *= 1.0 - 0.35 * smooth(0.1, 0.5, path)
    hue = np.clip(0.5 + 0.55 * n1 + 0.18 * rng.normal(size=len(x)), 0, 1)
    out = np.stack([x - cx, z - cz], 1) / R
    edge = smooth(0.90, 1.0, np.hypot(out[:, 0], out[:, 1]))
    lean = out * edge[:, None] * 0.9 + rng.normal(0, 0.10, (len(x), 2))
    total[GRASS] = total.get(GRASS, 0) + put(GRASS, x[ok], y[ok], z[ok], size[ok], hue[ok], V[ok], lean[ok])
    # -------- long grass with seed heads, in clumps and by the rocks
    g = scatter(reg, 5.0)
    x, y, z, moss, path, wet, V, s, pond = info(reg, g)
    p = np.stack([x, np.full_like(x, 15.5), z], 1)
    n1 = fbm(p * 0.24, 3)
    k = smooth(0.12, 0.42, n1) * 0.75 + smooth(0.55, 0.12, s) * 0.5
    k *= (path < 0.3) * (s > 0.03) * (pond > 0.02) * smooth(0.2, 0.45, V) * (np.hypot(x - 0.9, z - 15.6) > 7.0 if reg == 0 else 1.0)
    ok = rng.random(len(x)) < k
    total[TALL] = total.get(TALL, 0) + put(TALL, x[ok], y[ok], z[ok], rng.uniform(0.7, 1.25, ok.sum()), rng.random(ok.sum()), V[ok])
    # -------- clover in patches
    g = scatter(reg, 9.0)
    x, y, z, moss, path, wet, V, s, pond = info(reg, g)
    p = np.stack([x, np.full_like(x, 25.5), z], 1)
    k = smooth(0.18, 0.40, fbm(p * 0.42, 3)) * (path < 0.45) * (s > 0.04) * (pond > 0.03)
    ok = rng.random(len(x)) < k
    total[CLOVER] = total.get(CLOVER, 0) + put(CLOVER, x[ok], y[ok], z[ok], rng.uniform(0.65, 1.2, ok.sum()), rng.random(ok.sum()), V[ok])
    # -------- ferns: in the shade of trees and by rocks
    g = scatter(reg, 1.6)
    x, y, z, moss, path, wet, V, s, pond = info(reg, g)
    k = smooth(0.55, 0.25, V) * 0.40 + smooth(0.7, 0.25, s) * 0.16
    k *= (path < 0.75) * (s > 0.16) * (pond > 0.12) * (np.hypot(x - 0.9, z - 15.6) > 7.5 if reg == 0 else 1.0)
    ok = rng.random(len(x)) < k
    total[FERN] = total.get(FERN, 0) + put(FERN, x[ok], y[ok], z[ok], rng.uniform(0.55, 1.15, ok.sum()), rng.random(ok.sum()), V[ok])
    # -------- flowers: dandelions, and pink ones in little groups
    for kind, dens, seed in ((DAISY, 2.2, 35.5), (PINK, 3.2, 45.5)):
        g = scatter(reg, dens)
        x, y, z, moss, path, wet, V, s, pond = info(reg, g)
        p = np.stack([x, np.full_like(x, seed), z], 1)
        k = smooth(0.10, 0.45, fbm(p * 0.38, 3)) * (path < 0.35) * (s > 0.06) * (pond > 0.05) * smooth(0.3, 0.6, V)
        ok = rng.random(len(x)) < k
        total[kind] = total.get(kind, 0) + put(kind, x[ok], y[ok], z[ok], rng.uniform(0.75, 1.2, ok.sum()), rng.random(ok.sum()), V[ok])
    # -------- fallen leaves under the trees
    g = scatter(reg, 14.0)
    x, y, z, moss, path, wet, V, s, pond = info(reg, g)
    near = np.full(len(x), 99.0)
    for t in M.TREES:
        near = np.minimum(near, np.hypot(x - t[0], z - t[1]) / t[5])
    k = smooth(1.25, 0.45, near) * 0.75 * (s > 0.01) * (pond > 0.0)
    ok = rng.random(len(x)) < k
    total[LITTER] = total.get(LITTER, 0) + put(LITTER, x[ok], y[ok] + 0.008, z[ok], rng.uniform(0.6, 1.2, ok.sum()), rng.random(ok.sum()), V[ok])

with open(OUT, "wb") as f:
    f.write(b"RGR1" + struct.pack("<I", len(chunks)))
    for kind, base, b, n in chunks:
        f.write(struct.pack("<IfffI", kind, *base, n) + b)
names = ["grass tufts", "long grass", "clover", "ferns", "dandelions", "pink flowers", "fallen leaves"]
print("chunks:", len(chunks), {names[k]: v for k, v in total.items()}, "%.2f MB" % (os.path.getsize(OUT) / 1e6))
