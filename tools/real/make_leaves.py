#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): sheets of leafy branches and small plants,
put together from scanned leaves (polyhaven.com, all CC0: free for anyone).
Usage: python3 tools/real/make_leaves.py <folder with the downloads> quest/data/real/tex

  leaves_a / leaves_n   4 leafy branches (2 x 2) for the trees
  plants_a / plants_n   fern fronds, clover, flowers, ivy, reeds... (plants.json
                        says where each one is: x0, y0, x1, y1 from 0 to 1)
*_a: colour + see-through; *_n: bumps x, y and how shaded each spot is.
"""
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

SRC, OUT = sys.argv[1] + "/src/", sys.argv[2]
os.makedirs(OUT, exist_ok=True)


def lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


_c = {}


def sheet(name):
    if name not in _c:
        a = cv2.imread(SRC + name + "/albedo.jpg")[:, :, ::-1].astype(np.float32) / 255
        m = cv2.imread(SRC + name + "/alpha.png", cv2.IMREAD_UNCHANGED)
        if m.dtype == np.uint16:
            m = (m / 257).astype(np.uint8)
        if m.ndim == 3:
            m = m[:, :, 0]
        n = cv2.imread(SRC + name + "/normal.jpg")[:, :, ::-1].astype(np.float32) / 255
        _c[name] = (lin(a), m.astype(np.float32) / 255, n[:, :, :2] * 2 - 1)
    return _c[name]


def cut(name, box, open_px=3, mean=None, sat=1.0):
    """One leaf: (colour in linear light, alpha, normal x y), stray bits gone."""
    a, m, n = sheet(name)
    x0, y0, x1, y1 = box
    A, M, N = a[y0:y1, x0:x1].copy(), m[y0:y1, x0:x1].copy(), n[y0:y1, x0:x1].copy()
    if open_px:
        core = ndi.binary_opening(M > 0.5, iterations=open_px)
    else:
        core = M > 0.5
    lab, k = ndi.label(core)
    if k > 1:
        big = 1 + int(np.argmax(ndi.sum(core, lab, range(1, k + 1))))
        core = lab == big
    M *= ndi.binary_dilation(core, iterations=max(open_px * 3, 2))
    ys, xs = np.where(M > 0.4)
    A, M, N = [q[ys.min():ys.max() + 1, xs.min():xs.max() + 1] for q in (A, M, N)]
    w = M[:, :, None]
    if sat != 1.0:
        g = A.mean(axis=2, keepdims=True)
        A = np.maximum(g + (A - g) * sat, 0)
    if mean is not None:
        have = (A * w).sum(axis=(0, 1)) / w.sum()
        A = A * (lin(np.array(mean, np.float32)) / np.maximum(have, 1e-4))
    return A, M, N


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.col = np.zeros((h, w, 3), np.float32)
        self.a = np.zeros((h, w), np.float32)
        self.n = np.zeros((h, w, 2), np.float32)
        self.ao = np.ones((h, w), np.float32)

    def leaf(self, L, x, y, ang, length, squash=1.0, tilt=0.0, tint=(1, 1, 1), shade=0.35, base=(0.5, 1.0), flip=False, pitch=0.0):
        """Lay a leaf on: its stem end at (x, y), growing towards `ang` (0 = up,
        clockwise), `length` pixels long; squash = how narrow it looks (turned
        about its middle line by `tilt`, which leans its bumps too)."""
        A, M, N = L
        if flip:
            A, M, N = A[:, ::-1], M[:, ::-1], N[:, ::-1] * np.array([-1, 1], np.float32)
        h0, w0 = M.shape
        s = length / h0
        # shrink first (clean edges), then turn
        tw, th = max(2, int(w0 * s * squash)), max(2, int(length))
        A = cv2.resize(A * M[:, :, None], (tw, th), interpolation=cv2.INTER_AREA)
        N = cv2.resize(N * M[:, :, None], (tw, th), interpolation=cv2.INTER_AREA)
        M = cv2.resize(M, (tw, th), interpolation=cv2.INTER_AREA)
        c, sn = np.cos(ang), np.sin(ang)
        bx, by = base[0] * tw, base[1] * th
        # source (u, v) -> canvas
        T = np.array([[c, -sn, x - c * bx + sn * by], [sn, c, y - sn * bx - c * by]], np.float32)
        cs = np.array([[0, 0, 1], [tw, 0, 1], [0, th, 1], [tw, th, 1]], np.float32) @ T.T
        rx0, ry0 = int(max(0, np.floor(cs[:, 0].min()) - 12)), int(max(0, np.floor(cs[:, 1].min()) - 12))
        rx1, ry1 = int(min(self.w, np.ceil(cs[:, 0].max()) + 12)), int(min(self.h, np.ceil(cs[:, 1].max()) + 12))
        if rx1 <= rx0 or ry1 <= ry0:
            return
        T2 = T.copy()
        T2[:, 2] -= (rx0, ry0)
        sz = (rx1 - rx0, ry1 - ry0)
        wp = lambda q: cv2.warpAffine(q, T2, sz, flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
        A, N, M = wp(A), wp(N), np.clip(wp(M), 0, 1)
        nn = N / np.maximum(M, 1e-3)[:, :, None]
        # lean: about its long line (tilt) and towards/away from us (pitch)
        nx = nn[:, :, 0] + np.sin(tilt)
        ny = nn[:, :, 1] + np.sin(pitch)
        # (turning clockwise on the picture: up (0, 1) goes to (sin, cos))
        rxn = nx * c + ny * sn
        ryn = -nx * sn + ny * c
        nn = np.dstack([rxn, ryn])
        ln = np.sqrt((nn ** 2).sum(axis=2))
        nn = nn * np.where(ln > 0.93, 0.93 / np.maximum(ln, 1e-3), 1.0)[:, :, None]
        sl = (slice(ry0, ry1), slice(rx0, rx1))
        # what's under it gets darker near it
        if shade > 0:
            sh = cv2.GaussianBlur(M, (0, 0), max(2.0, length * 0.05))
            self.ao[sl] *= 1.0 - shade * sh * (1.0 - M)
            self.ao[sl] = self.ao[sl] * (1 - M) + 1.0 * M
        k = M[:, :, None]
        self.col[sl] = self.col[sl] * (1 - k) + A * np.array(tint, np.float32)
        self.n[sl] = self.n[sl] * (1 - k) + nn * k
        self.a[sl] = self.a[sl] * (1 - M) + M

    def stem(self, pts, w0, w1, c0, c1):
        """A thin round twig along the points."""
        pts = np.array(pts, np.float32)
        n = len(pts) - 1
        for i in range(n):
            t = i / max(n - 1, 1)
            w = w0 + (w1 - w0) * t
            p, q = pts[i], pts[i + 1]
            d = q - p
            L = np.hypot(*d) + 1e-3
            x0, y0 = np.floor(np.minimum(p, q) - w - 3).astype(int)
            x1, y1 = np.ceil(np.maximum(p, q) + w + 3).astype(int)
            x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, self.w), min(y1, self.h)
            if x1 <= x0 or y1 <= y0:
                continue
            Y, X = np.mgrid[y0:y1, x0:x1].astype(np.float32) + 0.5
            u = np.clip(((X - p[0]) * d[0] + (Y - p[1]) * d[1]) / (L * L), 0, 1)
            ox, oy = X - (p[0] + d[0] * u), Y - (p[1] + d[1] * u)
            dist = np.hypot(ox, oy)
            M = np.clip(w + 0.5 - dist, 0, 1)
            side = np.clip(dist / max(w, 0.5), 0, 0.92)
            nx = ox / np.maximum(dist, 1e-3) * side
            ny = -oy / np.maximum(dist, 1e-3) * side
            c = np.array(c0, np.float32) * (1 - t) + np.array(c1, np.float32) * t
            sl = (slice(y0, y1), slice(x0, x1))
            k = M[:, :, None]
            self.col[sl] = self.col[sl] * (1 - k) + c * k
            self.n[sl] = self.n[sl] * (1 - k) + np.dstack([nx, ny]) * k
            self.a[sl] = self.a[sl] * (1 - M) + M
            self.ao[sl] = self.ao[sl] * (1 - M) + M

    def half(self):
        """Twice the size down to size (smooth edges)."""
        r = Canvas(self.w // 2, self.h // 2)
        f = lambda q: cv2.resize(q, (r.w, r.h), interpolation=cv2.INTER_AREA)
        r.col, r.a = f(self.col), f(self.a)
        r.n, r.ao = f(self.n), f(self.ao)
        return r


def finish(name, c, qa=86, qn=84):
    """Colours spread out under the see-through part (no dark edges)."""
    a = c.a
    col = c.col / np.maximum(a, 1e-3)[:, :, None]
    n = c.n / np.maximum(a, 1e-3)[:, :, None]
    solid = a > 0.35
    idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    col = np.where(solid[:, :, None], col, col[idx[0], idx[1]])
    n = np.where(solid[:, :, None], n, n[idx[0], idx[1]])
    ao = np.where(solid, c.ao, c.ao[idx[0], idx[1]])
    # far out: fade to the average (small copies of the sheet stay clean)
    rgb = (srgb(col) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(np.dstack([rgb, (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)])).save(
        os.path.join(OUT, name + "_a.webp"), "WEBP", quality=qa, alpha_quality=90, method=4, exact=True)
    nn = np.clip(n * 0.5 + 0.5, 0, 1)
    Image.fromarray((np.dstack([nn, np.clip(ao, 0, 1)]) * 255 + 0.5).astype(np.uint8)).save(
        os.path.join(OUT, name + "_n.webp"), "WEBP", quality=qn, method=4)


# ------------------------------------------------------------ the tree leaves
GREEN = (0.30, 0.40, 0.13)
TREE = [("island_tree_01", b, GREEN) for b in
        [(33, 41, 298, 830), (337, 41, 691, 803), (739, 62, 989, 740), (1059, 101, 1330, 744), (1421, 41, 1671, 848), (444, 1180, 727, 2048), (865, 1234, 1150, 2048), (35, 1289, 373, 2048)]]


def branch(cv, leaves, rng, S):
    """One leafy branch, growing up the middle of its square."""
    twig0, twig1 = lin(np.array([0.30, 0.23, 0.16])), lin(np.array([0.36, 0.40, 0.18]))
    # the main stem, a little bent
    bend = rng.uniform(-0.12, 0.12)
    main = [(S * (0.5 + bend * np.sin(t * 2.4) * t), S * (1.0 - 0.80 * t)) for t in np.linspace(0, 1, 14)]
    twigs = [(main, 0.0085 * S, 0.0028 * S, 0)]
    side = 1 if rng.random() < 0.5 else -1
    for i, t in enumerate(np.linspace(0.07, 0.86, 11)):
        j = t * 13
        k = int(j)
        p = np.array(main[k]) * (1 - (j - k)) + np.array(main[min(k + 1, 13)]) * (j - k)
        side = -side
        a0 = side * np.radians(rng.uniform(48, 66) - 14 * t)
        ln = S * (0.49 - 0.28 * t) * rng.uniform(0.86, 1.1)
        cur = side * np.radians(rng.uniform(-26, -8))
        pts = [p]
        for q in range(1, 9):
            a = a0 + cur * q / 8
            pts.append(pts[-1] + np.array([np.sin(a), -np.cos(a)]) * ln / 8)
        twigs.append((pts, 0.0045 * S, 0.0018 * S, 1))
    items = []
    for pts, w0, w1, lvl in twigs:
        pts = np.array(pts)
        seg = np.hypot(*(pts[1:] - pts[:-1]).T)
        tot = seg.sum()
        n = max(4, int(tot / (0.041 * S)))
        s2 = 1
        for i in range(n + 1):
            t = i / n
            if lvl == 0 and t < 0.12 or lvl == 1 and t < 0.10:
                continue
            d = t * tot
            k = int(np.searchsorted(np.cumsum(seg), d))
            k = min(k, len(seg) - 1)
            before = np.cumsum(seg)[k] - seg[k]
            u = np.clip((d - before) / seg[k], 0, 1)
            p = pts[k] * (1 - u) + pts[k + 1] * u
            dr = pts[k + 1] - pts[k]
            ang = np.arctan2(dr[0], -dr[1])
            end = i == n
            s2 = -s2
            la = ang + (0 if end else s2 * np.radians(rng.uniform(34, 72))) + np.radians(rng.normal(0, 7))
            L = S * rng.uniform(0.135, 0.195) * (0.86 if lvl == 0 else 1.0) * (0.92 + 0.16 * (1 - t))
            tl = rng.normal(0, 0.45)
            v = rng.uniform(0.80, 1.22)
            warm = rng.normal(0, 0.07)
            old = rng.random() < 0.04
            tint = np.array([v * (1 + warm * 1.3), v, v * (1 - warm)]) if not old else np.array([1.9, 1.2, 0.7]) * v
            items.append((rng.random() + (0.35 if lvl == 0 else 0), p, la, L, tl, tint, rng.integers(len(leaves)), rng.random() < 0.5, rng.normal(-0.1, 0.28)))
    items.sort(key=lambda q: q[0])
    half = len(items) // 2
    for z, p, la, L, tl, tint, src, fl, pt in items[:half]:
        cv.leaf(leaves[src], p[0], p[1], la, L, squash=0.62 + 0.38 * np.cos(tl), tilt=tl * 0.8, tint=tint * 0.86, flip=fl, pitch=pt)
    for pts, w0, w1, lvl in twigs[::-1]:
        cv.stem(pts, w0, w1, twig0 if lvl == 0 else twig0 * 0.5 + twig1 * 0.5, twig1)
    for z, p, la, L, tl, tint, src, fl, pt in items[half:]:
        cv.leaf(leaves[src], p[0], p[1], la, L, squash=0.62 + 0.38 * np.cos(tl), tilt=tl * 0.8, tint=tint, flip=fl, pitch=pt)


def tree_sheet():
    leaves = [cut(n, b, 3, mean=m, sat=1.05) for n, b, m in TREE]
    S = 2048
    full = Canvas(2048, 2048)
    for i in range(4):
        cv = Canvas(S, S)
        branch(cv, leaves, np.random.default_rng(100 + i * 7), S)
        h = cv.half()
        # keep a clear edge round each branch
        yy, xx = np.mgrid[0:1024, 0:1024]
        edge = np.minimum(np.minimum(xx, 1023 - xx), np.minimum(yy, 1023 + 40 - yy))
        k = np.clip((edge - 3) / 6, 0, 1).astype(np.float32)
        x, y = (i % 2) * 1024, (i // 2) * 1024
        full.col[y:y + 1024, x:x + 1024] = h.col * k[:, :, None]
        full.a[y:y + 1024, x:x + 1024] = h.a * k
        full.n[y:y + 1024, x:x + 1024] = h.n * k[:, :, None]
        full.ao[y:y + 1024, x:x + 1024] = h.ao
        print("branch", i, "covers", (h.a > 0.5).mean().round(2))
    finish("leaves", full)


# -------------------------------------------------------- the small plants
def plant_sheet():
    """Cut-outs packed on one sheet; where each is goes in plants.json."""
    want = {
        # name: (scan, box, turn (quarter turns clockwise), height on the sheet, mean colour)
        "fern0": ("fern_02", (640, 40, 934, 1566), 0, 980, (0.24, 0.36, 0.13)),
        "fern1": ("fern_02", (1462, 222, 1714, 1835), 0, 980, (0.24, 0.36, 0.13)),
        "fern2": ("fern_02", (180, 228, 482, 1944), 0, 980, (0.24, 0.36, 0.13)),
        "clover0": ("shrub_sorrel_01", (10, 36, 797, 740), 0, 330, (0.27, 0.40, 0.17)),
        "clover1": ("shrub_sorrel_01", (929, 40, 1765, 798), 0, 330, (0.27, 0.40, 0.17)),
        "clover2": ("shrub_sorrel_01", (37, 876, 873, 1634), 0, 330, (0.27, 0.40, 0.17)),
        "pink0": ("periwinkle_plant", (591, 504, 1077, 999), 0, 330, None),
        "pink1": ("periwinkle_plant", (1631, 1225, 1979, 1581), 0, 260, None),
        "leaf0": ("periwinkle_plant", (1239, 1633, 1793, 1987), 0, 260, (0.24, 0.37, 0.12)),
        "leaf1": ("periwinkle_plant", (649, 1638, 1248, 1985), 0, 260, (0.24, 0.37, 0.12)),
        "yellow0": ("dandelion_01", (1182, 44, 1612, 523), 0, 330, None),
        "yellow1": ("dandelion_01", (1650, 39, 2048, 499), 0, 330, None),
        "dleaf0": ("dandelion_01", (40, 452, 350, 1910), 0, 700, (0.27, 0.37, 0.13)),
        "dleaf1": ("dandelion_01", (400, 380, 800, 1640), 0, 640, (0.27, 0.37, 0.13)),
        "ivy0": ("shrub_03", (63, 636, 637, 1327), 0, 330, (0.22, 0.35, 0.12)),
        "ivy1": ("shrub_03", (978, 1236, 1534, 1932), 0, 330, (0.24, 0.36, 0.12)),
        "blade0": ("grass_medium_02", (1759, 47, 2007, 2048), 0, 1020, (0.36, 0.42, 0.20)),
        "blade1": ("grass_medium_02", (65, 34, 355, 1977), 0, 1020, (0.38, 0.42, 0.21)),
        "blade2": ("grass_medium_02", (736, 474, 835, 1488), 0, 760, (0.34, 0.41, 0.19)),
        "seed0": ("grass_medium_01", (1905, 400, 2010, 1160), 0, 640, (0.55, 0.50, 0.33)),
        "seed1": ("grass_medium_01", (990, 620, 1200, 1250), 0, 640, (0.55, 0.50, 0.33)),
    }
    items = []
    for k, (src, box, turn, hh, mean) in want.items():
        A, M, N = cut(src, box, 0 if k.startswith(("seed", "fern")) else 3, mean=mean)
        s = hh / M.shape[0]
        w = max(4, int(M.shape[1] * s))
        q = lambda im: cv2.resize(im, (w, hh), interpolation=cv2.INTER_AREA)
        items.append((k, q(A * M[:, :, None]), q(M), q(N * M[:, :, None])))
    # shelves: tallest first
    items.sort(key=lambda i: -i[2].shape[0])
    S = 2048
    cv = Canvas(S, S)
    where, x, y, row, pad = {}, 8, 8, 0, 12
    for k, A, M, N in items:
        h, w = M.shape
        if x + w + pad > S:
            x, y, row = 8, y + row + pad, 0
        if y + h > S:
            raise SystemExit("the plants don't fit: " + k)
        cv.col[y:y + h, x:x + w] = A
        cv.a[y:y + h, x:x + w] = M
        cv.n[y:y + h, x:x + w] = N
        where[k] = [round(v / S, 5) for v in (x, y, x + w, y + h)]
        x += w + pad
        row = max(row, h)
    print("plants use", round((y + row) / S, 2), "of the sheet")
    finish("plants", cv)
    json.dump(where, open(os.path.join(os.path.dirname(__file__), "plants.json"), "w"), indent=0)


tree_sheet()
plant_sheet()
