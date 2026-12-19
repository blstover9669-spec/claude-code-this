#!/usr/bin/env python3
"""Shroom Scramble (SteamVR copy): textures for everything on the map.

Makes two files in quest/data/tex/:
  world_tex.png      ten tileable 512x512 textures stacked top to bottom (a
                     texture array: grass, leaves, bark, dirt, planks, stone,
                     path stones, sand, mushroom cap, mushroom stem). They are
                     "tint" pictures around middle gray: the game multiplies
                     each surface's own color by them, so the map keeps its
                     colors and gets its texture on top.
  world_classes.bin  one byte per triangle of the map (world_solid): which
                     texture it gets (255: none), from what the triangle is
                     part of (a tree, a mushroom, a boulder, a deck...) and
                     its color.

Run from the repository root:  python3 tools/make_textures.py
"""
import json
import os

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "quest")
OUT = os.path.join(ROOT, "data", "tex")
SIZE = 512
LAYERS = ["grass", "leaves", "bark", "dirt", "planks", "stone", "cobble", "sand", "cap", "stem"]
CLS = {name: i for i, name in enumerate(LAYERS)}
NONE = 255

rng = np.random.default_rng(82)


# ---------------------------------------------------------------- noise

def value_noise(cells_x, cells_y, size=SIZE, seed=None):
    """Tileable smooth noise: a random grid, cubic-smoothed, wrapping."""
    g = np.random.default_rng(seed).random((cells_y, cells_x))
    ys = np.arange(size) * cells_y / size
    xs = np.arange(size) * cells_x / size
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = ys - y0
    fx = xs - x0
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % cells_y
    x1 = (x0 + 1) % cells_x
    a = g[y0][:, x0]
    b = g[y0][:, x1]
    c = g[y1][:, x0]
    d = g[y1][:, x1]
    top = a + (b - a) * fx[None, :]
    bot = c + (d - c) * fx[None, :]
    return top + (bot - top) * fy[:, None]


def fbm(base_x, base_y, octaves, seed, gain=0.5):
    out = np.zeros((SIZE, SIZE))
    amp = 1.0
    total = 0.0
    for o in range(octaves):
        out += value_noise(base_x * 2 ** o, base_y * 2 ** o, seed=seed + o) * amp
        total += amp
        amp *= gain
    return out / total


def voronoi(n_points, seed):
    """Tileable distances to the nearest and second nearest point (F1, F2)."""
    pts = np.random.default_rng(seed).random((n_points, 2)) * SIZE
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    f1 = np.full((SIZE, SIZE), 1e9, dtype=np.float32)
    f2 = np.full((SIZE, SIZE), 1e9, dtype=np.float32)
    cell = np.zeros((SIZE, SIZE), dtype=np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dy = np.abs(yy - py)
        dx = np.minimum(dx, SIZE - dx)
        dy = np.minimum(dy, SIZE - dy)
        dd = np.sqrt(dx * dx + dy * dy)
        closer = dd < f1
        f2 = np.where(closer, f1, np.minimum(f2, dd))
        cell = np.where(closer, i, cell)
        f1 = np.where(closer, dd, f1)
    return f1, f2, cell


def stamp(img, cx, cy, sprite):
    """Adds a small sprite onto img at (cx, cy), wrapping round the edges."""
    h, w = sprite.shape
    ys = (np.arange(h) + int(cy) - h // 2) % SIZE
    xs = (np.arange(w) + int(cx) - w // 2) % SIZE
    img[np.ix_(ys, xs)] += sprite


def blob(r, soft=1.0):
    s = int(r * 2 + 3)
    yy, xx = np.mgrid[0:s, 0:s] - s / 2.0
    d = np.sqrt(xx * xx + yy * yy) / max(r, 0.5)
    return np.clip(1.0 - d, 0.0, 1.0) ** soft


def stroke(length, angle, width=1.2):
    s = int(length + 4)
    yy, xx = np.mgrid[0:s, 0:s] - s / 2.0
    ca, sa = np.cos(angle), np.sin(angle)
    along = xx * ca + yy * sa
    across = -xx * sa + yy * ca
    k = np.clip(1.0 - np.abs(across) / width, 0, 1) * np.clip(1.0 - np.abs(along) / (length / 2.0), 0, 1)
    return k


# ---------------------------------------------------------- the textures

def tint(gray, rgb=(1.0, 1.0, 1.0), spread=None):
    """A gray picture (0..1) to a tint around middle gray: mean 0.5, kept in
    0.18..0.85, with a little color in it."""
    g = gray - gray.mean()
    if spread:
        g = g * spread / max(g.std(), 1e-6)
    g = np.clip(0.5 + g, 0.18, 0.85)
    out = np.stack([g * rgb[0], g * rgb[1], g * rgb[2]], -1)
    out *= 0.5 / out.mean()
    return np.clip(out, 0.0, 1.0)


def grass():
    base = fbm(8, 8, 5, 10) * 0.6 + fbm(32, 32, 2, 20) * 0.4
    img = (base - base.mean()) * 0.6
    for _ in range(5200):
        ln = rng.uniform(6, 15)
        ang = rng.normal(-np.pi / 2, 0.45)
        k = stroke(ln, ang, 1.1) * rng.choice([-1.0, 1.0]) * rng.uniform(0.15, 0.4)
        stamp(img, rng.uniform(0, SIZE), rng.uniform(0, SIZE), k)
    hue = fbm(4, 4, 3, 30)
    t = tint(img, spread=0.13)
    t[..., 0] *= 0.92 + 0.16 * hue
    return t


def leaves():
    img = fbm(6, 6, 3, 40) * 0.15 - 0.25
    for _ in range(900):
        r = rng.uniform(9, 18)
        s = int(r * 2.6)
        yy, xx = np.mgrid[0:s, 0:s] - s / 2.0
        a = rng.uniform(0, np.pi)
        u = xx * np.cos(a) + yy * np.sin(a)
        v = -xx * np.sin(a) + yy * np.cos(a)
        d = (u / r) ** 2 + (v / (r * 0.5)) ** 2
        leaf = np.clip(1.0 - d, 0, 1)
        shade = (0.35 + 0.65 * leaf) * (leaf > 0) - 0.08 * (np.abs(v) < 1.0) * (leaf > 0)
        h, w = leaf.shape
        ys = (np.arange(h) + int(rng.uniform(0, SIZE)) - h // 2) % SIZE
        xs = (np.arange(w) + int(rng.uniform(0, SIZE)) - w // 2) % SIZE
        sub = img[np.ix_(ys, xs)]
        img[np.ix_(ys, xs)] = np.where(leaf > 0.05, shade * rng.uniform(0.7, 1.0), sub)
    return tint(img, (0.96, 1.04, 0.92), spread=0.16)


def bark():
    fibers = value_noise(96, 6, seed=50) * 0.5 + value_noise(48, 3, seed=51) * 0.5
    img = fibers - 0.5
    cracks = value_noise(28, 4, seed=52)
    img -= np.clip((0.33 - np.abs(cracks - 0.5)) * 2.2 - 0.45, 0, 1) * 0.9
    img += (fbm(16, 16, 3, 53) - 0.5) * 0.3
    return tint(img, (1.04, 0.98, 0.94), spread=0.17)


def dirt():
    img = (fbm(10, 10, 5, 60) - 0.5) * 0.7
    for _ in range(1400):
        r = rng.uniform(1.2, 4.5)
        stamp(img, rng.uniform(0, SIZE), rng.uniform(0, SIZE), blob(r, 1.5) * rng.choice([-1, 1]) * rng.uniform(0.15, 0.4))
    return tint(img, (1.03, 0.99, 0.95), spread=0.13)


def planks():
    board = 64
    rows = np.arange(SIZE) // board
    yin = np.arange(SIZE) % board
    img = np.zeros((SIZE, SIZE))
    grain = value_noise(6, 96, seed=70) * 0.6 + value_noise(12, 192, seed=71) * 0.4
    img += (grain.T - 0.5) * 0.45
    shade = np.random.default_rng(72).uniform(-0.1, 0.1, SIZE // board)
    img += shade[rows][:, None]
    gap = (yin < 3) | (yin > board - 2)
    img[gap, :] = -0.5
    for r in range(SIZE // board):
        for j in rng.uniform(0, SIZE, 2):
            x0 = int(j)
            img[r * board:(r + 1) * board, [x0 % SIZE, (x0 + 1) % SIZE]] = -0.45
        for _ in range(2):
            cy = r * board + rng.uniform(16, board - 16)
            stamp(img, rng.uniform(0, SIZE), cy, blob(rng.uniform(3, 6), 1.2) * -0.35)
            stamp(img, rng.uniform(0, SIZE), r * board + 10, blob(1.5, 1) * -0.3)
    return tint(img, (1.05, 0.98, 0.92), spread=0.15)


def stone():
    f1, f2, cell = voronoi(60, 80)
    edge = np.clip(1.0 - (f2 - f1) / 6.0, 0, 1)
    img = (fbm(12, 12, 5, 81) - 0.5) * 0.5 - edge * 0.55
    img += (np.random.default_rng(82).random(60)[cell] - 0.5) * 0.18
    speck = np.random.default_rng(83).random((SIZE, SIZE))
    img += (speck > 0.985) * 0.25 - (speck < 0.012) * 0.25
    return tint(img, (0.99, 1.0, 1.02), spread=0.14)


def cobble():
    f1, f2, cell = voronoi(34, 90)
    dome = np.clip(1.0 - f1 / 34.0, 0, 1)
    mortar = (f2 - f1) < 5.0
    img = dome * 0.5 + (np.random.default_rng(91).random(34)[cell] - 0.5) * 0.25 + (fbm(16, 16, 3, 92) - 0.5) * 0.25
    img = np.where(mortar, -0.45, img)
    return tint(img, (1.02, 1.0, 0.97), spread=0.15)


def sand():
    grain = np.random.default_rng(100).random((SIZE, SIZE))
    xx = np.arange(SIZE)[None, :] * np.ones((SIZE, 1))
    warp = fbm(4, 4, 3, 101) * 40
    ripple = np.sin((xx + warp) * 2 * np.pi / 64.0) * 0.12
    img = (grain - 0.5) * 0.22 + ripple + (fbm(8, 8, 3, 102) - 0.5) * 0.25
    return tint(img, (1.02, 1.0, 0.96), spread=0.09)


def cap():
    img = (fbm(6, 6, 4, 110) - 0.5) * 0.35
    for _ in range(140):
        r = rng.uniform(6, 15)
        stamp(img, rng.uniform(0, SIZE), rng.uniform(0, SIZE), blob(r, 0.6) * rng.uniform(0.35, 0.6))
    return tint(img, spread=0.13)


def stem():
    fibers = value_noise(160, 5, seed=120) * 0.6 + value_noise(64, 3, seed=121) * 0.4
    img = (fibers - 0.5) * 0.6 + (fbm(10, 10, 3, 122) - 0.5) * 0.2
    return tint(img, (1.02, 1.0, 0.98), spread=0.08)


MAKERS = {"grass": grass, "leaves": leaves, "bark": bark, "dirt": dirt, "planks": planks,
          "stone": stone, "cobble": cobble, "sand": sand, "cap": cap, "stem": stem}


# ------------------------------------------------------- the map's parts

def classify():
    hdr = json.load(open(os.path.join(ROOT, "data", "meshes.json")))
    h = [x for x in hdr if x["name"] == "world_solid"][0]
    n, off = h["n"], h["off"]
    raw = open(os.path.join(ROOT, "data", "meshes.bin"), "rb").read()
    nor = np.frombuffer(raw[off + n * 12:off + n * 24], dtype="<f4").reshape(n, 3)
    col = np.frombuffer(raw[off + n * 24:off + n * 36], dtype="<f4").reshape(n, 3)
    level = json.load(open(os.path.join(ROOT, "data", "level.json")))
    kinds = {"boulder": 1, "mushroom": 2, "tree": 3, "shelf": 4, "deck": 5}
    kind = np.zeros(n, dtype=np.int8)
    for o in level["objects"]:
        s, c = o["s"]
        kind[s:s + c] = kinds[o["k"]]
    t = n // 3
    tc = col.reshape(t, 3, 3).mean(1)
    tn = nor.reshape(t, 3, 3).mean(1)
    tk = kind.reshape(t, 3)[:, 0]
    mx = tc.max(1)
    mn = tc.min(1)
    v = mx
    s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    r, g, b = tc[:, 0], tc[:, 1], tc[:, 2]
    d = np.maximum(mx - mn, 1e-6)
    hue = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
    hue = np.where(mx - mn < 1e-6, 0, hue)
    green = (hue >= 60) & (hue <= 170) & (s > 0.3)
    brown = (hue >= 8) & (hue <= 45) & (s >= 0.7)
    warm_pale = (hue >= 15) & (hue <= 55) & (s < 0.45)
    cool = (hue >= 190) & (hue <= 300)
    bright_red = ((hue <= 20) | (hue >= 300)) & (s >= 0.6) & (v > 0.5)
    out = np.full(t, NONE, dtype=np.uint8)
    # what it's part of first, then its color
    out[tk == 5] = CLS["planks"]
    out[tk == 4] = CLS["cap"]
    out[(tk == 3) & green] = CLS["leaves"]
    out[(tk == 3) & ~green] = CLS["bark"]
    out[(tk == 1) & green] = CLS["grass"]
    out[(tk == 1) & ~green] = CLS["stone"]
    out[(tk == 2) & (s >= 0.6)] = CLS["cap"]
    out[(tk == 2) & (s < 0.6)] = CLS["stem"]
    ter = tk == 0
    out[ter & green] = CLS["grass"]
    out[ter & brown & (v < 0.32)] = CLS["dirt"]
    out[ter & brown & (v >= 0.32) & (v <= 0.8)] = CLS["bark"]
    out[ter & warm_pale & (v > 0.8)] = CLS["sand"]
    out[ter & warm_pale & (v <= 0.8)] = CLS["cobble"]
    out[ter & cool & (v < 0.9)] = CLS["stone"]
    out[ter & bright_red & (out == NONE)] = CLS["cap"]
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    layers = []
    for name in LAYERS:
        t = MAKERS[name]()
        layers.append((np.clip(t, 0, 1) * 255 + 0.5).astype(np.uint8))
        print("made", name, "mean", round(float(t.mean()), 3))
    strip = np.concatenate(layers, 0)
    Image.fromarray(strip, "RGB").save(os.path.join(OUT, "world_tex.png"), optimize=True)
    cls = classify()
    cls.tofile(os.path.join(OUT, "world_classes.bin"))
    counts = {LAYERS[i] if i != NONE else "none": int((cls == i).sum()) for i in list(range(len(LAYERS))) + [NONE]}
    print("triangles per texture:", counts)


if __name__ == "__main__":
    main()
