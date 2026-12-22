#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): makes the real map's textures from scans.

All the scans are CC0 (free for anyone to use): polyhaven.com and ambientcg.com.
Usage: python3 tools/real/make_textures.py <folder with the downloads> quest/data/real/tex

For each ground/rock/wood material:
  <name>_a  colour
  <name>_n  the bumps: normal x, normal y, roughness, height
(the leaves and plants are in make_leaves.py)
"""
import os
import sys
from multiprocessing import Pool

import cv2
import numpy as np
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3].split(",")) if len(sys.argv) > 3 else None
os.makedirs(OUT, exist_ok=True)


def rd(path, size=None, gray=False):
    im = cv2.imread(path, cv2.IMREAD_UNCHANGED)
    if im is None:
        raise SystemExit("can't read " + path)
    if im.dtype == np.uint16:
        im = (im / 257).astype(np.uint8)
    if gray and im.ndim == 3:
        im = im[:, :, 0]
    if not gray and im.ndim == 3:
        im = im[:, :, :3]
    if size and im.shape[0] != size:
        im = cv2.resize(im, (size, size), interpolation=cv2.INTER_AREA if im.shape[0] > size else cv2.INTER_CUBIC)
    return im


def save(name, rgb, q=82):
    # (exact: keep the colours where the alpha is 0, it isn't see-through here)
    Image.fromarray(rgb).save(os.path.join(OUT, name + ".webp"), "WEBP", quality=q, alpha_quality=75, method=4, exact=True)


def lin(c):
    c = c.astype(np.float32) / 255
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def grade(bgr, mean=None, sat=1.0, flat=0.0):
    """Colour: `mean` (sRGB r,g,b 0-1) shifts the average there, sat scales the
    colourfulness, flat takes out big light and dark blotches (they'd repeat)."""
    c = lin(bgr)
    if flat > 0:
        n = c.shape[0]
        lum = c.mean(axis=2)
        # (wraps round, like the texture does)
        pad = np.tile(lum, (3, 3))
        small = cv2.resize(pad, (96, 96), interpolation=cv2.INTER_AREA)
        small = cv2.GaussianBlur(small, (0, 0), 5)
        big = cv2.resize(small, (n * 3, n * 3), interpolation=cv2.INTER_CUBIC)[n:2 * n, n:2 * n]
        k = (lum.mean() / np.maximum(big, 1e-3)) ** flat
        c = c * k[:, :, None]
    if sat != 1.0:
        g = c.mean(axis=2, keepdims=True)
        c = np.maximum(g + (c - g) * sat, 0)
    if mean is not None:
        want = lin(np.array([[[mean[2], mean[1], mean[0]]]], np.float32) * 255)[0, 0]
        have = c.reshape(-1, 3).mean(axis=0)
        c = c * (want / np.maximum(have, 1e-4))
    return (srgb(c) * 255 + 0.5).astype(np.uint8)


def material(name, d, size, mean=None, sat=1.0, flat=0.6, files=None, rough=(0.0, 1.0), qa=82, qn=84):
    if ONLY and name not in ONLY:
        return
    f = {"a": "albedo.jpg", "n": "normal.jpg", "ao": "ao.jpg", "r": "rough.jpg", "h": "height.jpg"}
    f.update(files or {})
    p = lambda k: os.path.join(SRC, d, f[k])
    col = grade(rd(p("a"), size), mean, sat, flat)
    h = rd(p("h"), size, True).astype(np.float32)
    lo, hi = np.percentile(h, 1), np.percentile(h, 99)
    h = np.clip((h - lo) / max(hi - lo, 1), 0, 1)
    save(name + "_a", col[:, :, ::-1].copy(), qa)
    n = rd(p("n"), size)
    r = rd(p("r"), size, True).astype(np.float32) / 255
    r = rough[0] + r * (rough[1] - rough[0])
    # the cracks: where the scan says it's shaded, the height is a bit lower too
    ao = rd(p("ao"), size, True).astype(np.float32) / 255
    h = np.clip(h * (0.55 + 0.45 * ao), 0, 1)
    save(name + "_n", np.dstack([n[:, :, 2], n[:, :, 1], (np.clip(r, 0, 1) * 255).astype(np.uint8), (h * 255).astype(np.uint8)]), qn)
    print(name, size, "mean", srgb(lin(col).reshape(-1, 3).mean(axis=0))[::-1].round(2), "rough", r.mean().round(2))


M = "Moss002_1K-JPG_"
JOBS = [
    dict(name="grass", d="src/leafy_grass", size=2048, mean=(0.33, 0.36, 0.17), sat=1.05),
    dict(name="moss", d="src/forrest_ground_01", size=1024, mean=(0.34, 0.36, 0.20), sat=1.1),
    dict(name="path", d="src/grass_path_2", size=1024, mean=(0.46, 0.42, 0.34)),
    dict(name="soil", d="src/forest_ground_04", size=1024, mean=(0.33, 0.26, 0.19), sat=1.1),
    dict(name="rock", d="src/rock_boulder_dry", size=2048, mean=(0.50, 0.48, 0.45), sat=0.9),
    dict(name="cliff", d="src/rock_face_03", size=1024, mean=(0.44, 0.40, 0.36), sat=0.55),
    dict(name="bark", d="src/bark_brown_02", size=2048, mean=(0.36, 0.31, 0.25), flat=0.35),
    dict(name="bark2", d="src/tree_bark_03", size=1024, mean=(0.42, 0.38, 0.31), sat=0.8, flat=0.5),
    dict(name="wood", d="src/rough_wood", size=2048, mean=(0.45, 0.37, 0.28), flat=0.5),
    dict(name="pebbles", d="src/ganges_river_pebbles", size=1024, mean=(0.42, 0.40, 0.37), sat=1.1),
    dict(name="snow", d="src/snow_02", size=1024, mean=(0.90, 0.92, 0.95), sat=0.4, flat=1.0, rough=(0.35, 0.95)),
    dict(name="green", d="acgdl/Moss002", size=1024, mean=(0.27, 0.33, 0.10), files={"a": M + "Color.jpg", "n": M + "NormalGL.jpg",
        "ao": M + "AmbientOcclusion.jpg", "r": M + "Roughness.jpg", "h": M + "Displacement.jpg"}),
]


def run(j):
    cv2.setNumThreads(1)
    material(**j)


if __name__ == "__main__":
    with Pool(4) as pool:
        pool.map(run, JOBS, chunksize=1)
