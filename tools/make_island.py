#!/usr/bin/env python3
"""(build 86) The island the ending's loading bar loads (NextMap): only an
island, nothing on it. Grassy, a few soft hills on top, rock coming to a point
underneath.

It's made as a grid of numbers, like the SHROOM MINE island's ground: at every
grid point, how far that is from the island's surface (below 0: inside it).
The game builds what you see from the same numbers it climbs on.

    python3 tools/make_island.py            writes quest/data/island_ground.bin
    python3 tools/make_island.py --look OUT.png    a drawing of it, to check

The sizes here have to be the same as in quest/scripts/next_map.gd.
"""
import sys

import numpy as np

CELL = 0.75
HALF = 30.0        # the grid goes this far out from the middle (m)
LOW = -18.9        # ... from this far below the grass ...
HIGH = 3.6         # ... to this far above it (the flat grass is between two
                   # layers of the grid, not right on one)
R = 24.5           # about how big the island is, from the middle to the edge
DEEP = 15.5        # how far down the rock goes
OUT = "quest/data/island_ground.bin"


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise(x, y, z, seed):
    """Soft lumps, about -1 to 1 (gradient noise)."""
    rng = np.random.default_rng(seed)
    perm = rng.permutation(256)
    grads = rng.normal(size=(256, 3))
    grads /= np.linalg.norm(grads, axis=1)[:, None]
    ix, iy, iz = (np.floor(v).astype(int) for v in (x, y, z))
    fx, fy, fz = x - ix, y - iy, z - iz
    out = np.zeros(np.broadcast(x, y, z).shape)
    fade = lambda t: t * t * t * (t * (t * 6 - 15) + 10)
    u, v, w = fade(fx), fade(fy), fade(fz)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                g = grads[perm[(perm[(perm[(ix + dx) & 255] + iy + dy) & 255] + iz + dz) & 255]]
                dot = g[..., 0] * (fx - dx) + g[..., 1] * (fy - dy) + g[..., 2] * (fz - dz)
                out += dot * (u if dx else 1 - u) * (v if dy else 1 - v) * (w if dz else 1 - w)
    return out * 1.6


def rim(ang):
    """How far out the edge is, that way."""
    return R * (1.0 + 0.085 * np.sin(2 * ang + 0.7) + 0.060 * np.sin(3 * ang + 2.4)
                + 0.032 * np.sin(5 * ang + 4.1) + 0.016 * np.sin(9 * ang + 1.3))


def hills(x, z):
    """How high the grass is (0 in the middle, where you arrive)."""
    r = np.hypot(x, z)
    ang = np.arctan2(z, x)
    e = r / rim(ang)
    h = 1.15 * noise(x * 0.085 + 3.1, 0 * x, z * 0.085 + 7.7, 11) + 0.42 * noise(x * 0.20, 0 * x + 5.0, z * 0.20, 12)
    # one real hill, off to a side
    h += 2.1 * np.exp(-((x + 9.5) ** 2 + (z + 8.5) ** 2) / 46.0)
    h *= smooth(2.0, 9.0, r)
    # the ground sinks a little to the edge
    return h * (1.0 - 0.6 * smooth(0.72, 1.0, e)) - 0.45 * smooth(0.78, 1.02, e)


def profile():
    """How wide it is from the grass (0) to the bottom (1), no sharp corners."""
    t = np.linspace(-0.5, 1.5, 2001)
    p = np.interp(t, [0.0, 0.07, 0.13, 0.22, 0.36, 0.52, 0.70, 0.86, 1.0],
                  [1.0, 1.0, 0.975, 0.92, 0.79, 0.60, 0.385, 0.21, 0.10])
    k = np.exp(-0.5 * (np.arange(-250, 251) * 0.001 / 0.055) ** 2)
    return t[250:-250], np.convolve(p, k / k.sum(), mode="valid")


PROF_T, PROF_R = profile()


def shape(x, y, z):
    """Below 0 inside the island (roughly how far from its surface)."""
    r = np.hypot(x, z)
    ang = np.arctan2(z, x)
    top = hills(x, z)
    down = top - y
    # how wide it still is, that far down: grass and earth straight down, then
    # in under itself, then to a point
    t = np.clip(down / DEEP, 0.0, 1.0)
    prof = np.interp(t, PROF_T, PROF_R)
    side = r - rim(ang) * prof
    # lumpy rock (not the grass)
    k = smooth(0.9, 3.4, down)
    side += k * (1.75 * noise(x * 0.16, y * 0.13, z * 0.16, 21) + 0.50 * noise(x * 0.32, y * 0.26, z * 0.32, 22))
    # (it leans in on the way down, so sideways is further than straight out)
    side *= 0.78
    up = y - top
    # the top and the side meet in a round edge (round enough for this grid:
    # what you see and what's solid are the same there too)
    s = 1.7
    h = np.clip(0.5 + 0.5 * (up - side) / s, 0.0, 1.0)
    f = side * (1 - h) + up * h + s * h * (1 - h)
    # and a blunt, round end at the bottom
    low = down - DEEP
    h = np.clip(0.5 + 0.5 * (low - f) / 2.4, 0.0, 1.0)
    return f * (1 - h) + low * h + 2.4 * h * (1 - h)


def true_distance(f, cell):
    """The same surface, but every number the real distance to it."""
    phi = f.copy()
    g0 = np.gradient(f, cell)
    g = np.sqrt(sum(q * q for q in g0))
    near = f / np.maximum(g, 0.35)
    phi = np.where(np.abs(near) < 1.2 * cell, near, f)
    fixed = np.abs(near) < 1.2 * cell
    s = np.sign(phi)
    for _ in range(90):
        p = np.pad(phi, 1, mode="edge")
        c = p[1:-1, 1:-1, 1:-1]
        tot = 0.0
        for a in range(3):
            sl = [slice(1, -1)] * 3
            lo, hi = list(sl), list(sl)
            lo[a], hi[a] = slice(0, -2), slice(2, None)
            m = (c - p[tuple(lo)]) / cell
            q = (p[tuple(hi)] - c) / cell
            out = np.maximum(np.maximum(m, 0) ** 2, np.minimum(q, 0) ** 2)
            inn = np.maximum(np.minimum(m, 0) ** 2, np.maximum(q, 0) ** 2)
            tot = tot + np.where(s > 0, out, inn)
        step = 0.45 * cell * s * (np.sqrt(tot) - 1.0)
        phi = np.where(fixed, phi, phi - step)
    return phi


def main():
    n = int(np.ceil(2 * HALF / CELL)) + 1
    ny = int(np.ceil((HIGH - LOW) / CELL)) + 1
    xs = -HALF + np.arange(n) * CELL
    ys = LOW + np.arange(ny) * CELL
    # (z, y, x: the order the game reads them in)
    z, y, x = np.meshgrid(xs, ys, xs, indexing="ij")
    d = true_distance(shape(x, y, z), CELL)
    # nothing of it touches the outside of the grid
    for a in range(3):
        for i in (0, -1):
            sl = [slice(None)] * 3
            sl[a] = i
            assert d[tuple(sl)].min() > 0.0, "the island doesn't fit in its grid"
    d.astype("<f4").tofile(OUT)
    inside = d < 0
    g = np.sqrt(sum(q * q for q in np.gradient(d, CELL)))
    band = np.abs(d) < 1.0
    print(f"{OUT}: {n} x {ny} x {n} = {d.size} points, {d.size * 4 / 1024:.0f} KB")
    print(f"across {xs[inside.any(axis=(0, 1))].min():.1f}..{xs[inside.any(axis=(0, 1))].max():.1f} (x), "
          f"{xs[inside.any(axis=(1, 2))].min():.1f}..{xs[inside.any(axis=(1, 2))].max():.1f} (z), "
          f"from {ys[inside.any(axis=(0, 2))].min():.1f} up to {ys[inside.any(axis=(0, 2))].max():.1f} m")
    print(f"how true the distances are near the surface: {g[band].mean():.3f} on average, {np.percentile(g[band], 2):.2f} to {np.percentile(g[band], 98):.2f}")
    a = np.linspace(-24, 24, 400)
    gx, gz = np.meshgrid(a, a)
    h = hills(gx, gz)
    ok = np.hypot(gx, gz) < rim(np.arctan2(gz, gx)) * 0.92
    s = np.degrees(np.arctan(np.hypot(*np.gradient(h, a[1] - a[0]))))
    print(f"grass from {h[ok].min():.2f} to {h[ok].max():.2f} m, steepest {s[ok].max():.0f} degrees")
    if "--look" in sys.argv:
        from PIL import Image
        top = np.where(ok, 90 + h * 45, 0).clip(0, 255).astype(np.uint8)
        cut = np.where(d[n // 2] < 0, 200, 20).astype(np.uint8)[::-1]
        Image.fromarray(top).resize((600, 600)).save(sys.argv[sys.argv.index("--look") + 1])
        Image.fromarray(cut).resize((n * 8, ny * 8), 0).save(sys.argv[sys.argv.index("--look") + 1].replace(".png", "_cut.png"))


if __name__ == "__main__":
    main()
