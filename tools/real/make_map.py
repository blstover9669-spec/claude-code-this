#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): builds the realistic map.

Every tree, rock, mushroom, deck and stone goes exactly where the normal map
has it (recipe.json, from dump_recipe.mjs), close to its collisions, so it
climbs the same. Writes <out>.bin/.json, which build_map.gd turns into Godot
meshes.
Usage: python3 tools/real/make_map.py <out> [--fast]
       python3 tools/real/make_map.py <out> --new <dir> [--fast]
(build 89) --new: the new map (recipe2.json and what tools/map2/run.sh left in
<dir>); its own things are in new_things.py.
"""
import json
import os
import sys
import time

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meshlib import *  # noqa: E402,F403

HERE = os.path.dirname(os.path.abspath(__file__))
Q = os.path.join(HERE, "../../quest/data/")
OUT = sys.argv[1]
FAST = "--fast" in sys.argv
NEW = sys.argv[sys.argv.index("--new") + 1] if "--new" in sys.argv else os.environ.get("REAL_NEW", "")
R = json.load(open(HERE + ("/recipe2.json" if NEW else "/recipe.json")))
LV = json.load(open(Q + ("level2.json" if NEW else "level.json")))
PL = json.load(open(HERE + "/plants.json"))
CALLS = R["calls"]
T0 = time.time()


def say(*a):
    print("%5.1fs" % (time.time() - T0), *a, flush=True)


# ------------------------------------------- which piece of the map is what
OBJ = {o["s"][0]: i for i, o in enumerate(LV["objects"])}
REG = [(r["cx"], r["cz"], r["r"], r["y"]) for r in R["regions"]]
FARS = [e["a"][:5] for e in CALLS if e["f"] == "island" and not e["solid"]]
parts = {}


def put(key, mat, m, V=None, g=None, b=None, a=None):
    """Add a piece to mesh `key` (an object's number, or a place) in material
    `mat`, with its four paint numbers (r is worked out later: how much sky it
    sees)."""
    k = len(m["p"])
    c = m.get("c")
    if c is None:
        c = np.ones((k, 4))
        c[:, 1:] = 0
    for ch, v in ((0, V), (1, g), (2, b), (3, a)):
        if v is not None:
            c[:, ch] = v
    m["c"] = c
    name = ("o%d" % key if isinstance(key, (int, np.integer)) else key) + "_" + mat
    parts.setdefault(name, Surf()).add(m)


def place(x, z):
    """The place (island) something static belongs to."""
    d = [np.hypot(x - r[0], z - r[1]) - r[2] for r in REG]
    k = int(np.argmin(d))
    return "s%d" % (k if d[k] < 12 else 0)


def subs(i):
    """The calls made inside call i."""
    d = CALLS[i]["d"]
    out = []
    for e in CALLS[i + 1:]:
        if e["d"] <= d:
            break
        out.append(e)
    return out


# --------------------------------------------- the web map's own noise (pond)
def ihash(ix, iy, iz):
    u = lambda v: np.asarray(v).astype(np.int64) & 0xFFFFFFFF
    m = lambda a, b: (u(a) * b) & 0xFFFFFFFF
    h = (m(ix, 374761393) + m(iy, 668265263) + m(iz, 1440662683)) & 0xFFFFFFFF
    h = m(h ^ (h >> 13), 1274126177)
    return (h ^ (h >> 16)) / 4294967296.0


def vnoise(x, y, z):
    x, y, z = np.broadcast_arrays(np.asarray(x, np.float64), np.asarray(y, np.float64), np.asarray(z, np.float64))
    i, j, k = np.floor(x), np.floor(y), np.floor(z)
    f = lambda t: t * t * (3 - 2 * t)
    ux, uy, uz = f(x - i), f(y - j), f(z - k)
    L = lambda a, b, t: a + (b - a) * t
    y1 = L(L(ihash(i, j, k), ihash(i + 1, j, k), ux), L(ihash(i, j + 1, k), ihash(i + 1, j + 1, k), ux), uy)
    y2 = L(L(ihash(i, j, k + 1), ihash(i + 1, j, k + 1), ux), L(ihash(i, j + 1, k + 1), ihash(i + 1, j + 1, k + 1), ux), uy)
    return L(y1, y2, uz)


# --------------------------------------------------------- the ground's shape
POND = R["pool"] if NEW else next(e["a"] for e in CALLS if e["f"] == "pond")  # x z ...
HILL = next((e["a"] for e in CALLS if e["f"] == "hill"), None)  # x z gy rx ry rz
PLAZA = next(e["a"] for e in CALLS if e["f"] == "plaza")        # cx cz gy R
STONES = np.array([e["a"][:5] for e in CALLS if e["f"] == "flatStone"])
## the pond's bed is part of a big round bowl: a ball of BOWL_R rolled along x
## for +-BOWL_L, its middle BOWL_H above the ground (the game carves the same
## shape out of the collisions)
BOWL_R, BOWL_H, BOWL_L, WATER_Y = 4.0, 3.15, 0.6, -0.10
## (build 93) the new map's is the deep pool you swim in (quest/scripts/pool.gd):
## its sides are too steep for the ground's grid, so it's a piece of its own
if NEW:
    BOWL_L, BOWL_R, BOWL_H = POND[2:5]
    WATER_Y = 0.05
RIM = np.sqrt(BOWL_R ** 2 - BOWL_H ** 2)
TREES = [e["a"] for e in CALLS if e["f"] == "tree"]
## (the new map) floors on the ground: the house's, and inside the great tree;
## the stream over it
FLOORS = []
STREAM = None
if NEW:
    TREES = TREES + [[e["a"][0], e["a"][1], e["a"][2], 12.6, 2.6, 6.5] for e in CALLS if e["f"] == "greatTree"]
    FLOORS = [(e["a"][0], e["a"][1], 5.75 if e["f"] == "house" else 1.95) for e in CALLS if e["f"] in ("house", "greatTree")]
    # (build 94) the stream you swim in: its trench, every 2 cm of its middle
    # line (x, z, how far along, how deep), and where it's only a thin film on
    # its way over the island's edge (tools/map2/dig.mjs)
    from scipy.spatial import cKDTree
    ST = R["stream"]
    LINE = np.array(ST["line"])
    fine = lambda L: np.stack([np.interp(np.linspace(0, len(L) - 1, len(L) * 13), np.arange(len(L)), L[:, k]) for k in range(4)], 1)
    STREAM, FILM = fine(LINE[:ST["last"] + 1]), fine(LINE[ST["last"] - 1:])
    STREAM_T, FILM_T = cKDTree(STREAM[:, :2]), cKDTree(FILM[:, :2])


def xz_(x, z):
    return np.stack([np.ravel(x), np.ravel(z)], 1)


def pool_out(x, z):
    """(the new map) How far outside the holes of the water a spot is."""
    q = np.hypot(np.maximum(np.abs(x - POND[0]) - BOWL_L, 0), z - POND[1]) - RIM
    return np.minimum(q, STREAM_T.query(xz_(x, z))[0].reshape(np.shape(x)) - ST["half"])


def pool_dry(x, z):
    """...and outside the water (it goes a bit further, and over the edge)."""
    d, k = FILM_T.query(xz_(x, z))
    t = np.clip((FILM[k, 2] - ST["stop"]) / (LINE[-1, 2] - ST["stop"]), 0, 1)
    return np.minimum(pool_out(x, z) - 0.17, (d - (ST["half"] + 0.17) * (1 - t) - 0.62 * t).reshape(np.shape(x)))


def pond_y(x, z):
    """The bowl's height at (x, z) (above 0 outside it)."""
    dx = np.maximum(np.abs(x - POND[0]) - BOWL_L, 0)
    q = np.hypot(dx, z - POND[1])
    if NEW:
        # (outside it: how far away the edge is, as if the ground went up from it)
        d, k = STREAM_T.query(xz_(x, z))
        d, dp = d.reshape(np.shape(x)), STREAM[k, 3].reshape(np.shape(x))
        r = (ST["half"] ** 2 + dp ** 2) / (2 * dp)
        bed = np.minimum(np.where(q < RIM, BOWL_H - np.sqrt(np.maximum(BOWL_R ** 2 - q * q, 0.0)), 0.0), np.where(d < ST["half"], r - dp - np.sqrt(np.maximum(r * r - d * d, 0.0)), 0.0))
        o = np.minimum(pool_out(x, z), pool_dry(x, z) + 0.17)
        return np.where(bed < 0, bed, 0.35 * np.maximum(o, 0.0) + np.where(o > 2.5, 9.0, 0.0))
    q = q + 0.10 * perlin(np.stack([x * 0.9, np.full_like(x, 3.3), z * 0.9], -1))
    return BOWL_H - np.sqrt(np.maximum(BOWL_R ** 2 - q * q, 0.0)) + np.where(q > BOWL_R, 9.0, 0.0)


def ground_y(x, z, reg=0, detail=True):
    """How high the ground is on island `reg`."""
    top = REG[reg][3] if reg >= 0 else 0.0
    p = np.stack([x, np.full_like(x, 1.7), z], -1)
    y = np.full_like(x, top, dtype=np.float64)
    if detail:
        y = y + 0.022 * fbm(p * 0.45, 3) + 0.008 * perlin(p * 2.6)
    if reg == 0:
        for fx, fz, fr in FLOORS:
            y = y - 0.09 * smooth(fr, fr - 0.25, np.hypot(x - fx, z - fz))
    if reg == 0 and HILL is not None:
        u, v = (x - HILL[0]) / HILL[3], (z - HILL[1]) / HILL[5]
        qq = 1 - u * u - v * v
        hy = HILL[2] + HILL[4] * 1.01 * np.sqrt(np.maximum(qq, 0)) + np.where(qq > 0, 0.03 * fbm(p * 0.9, 3), -0.5)
        # (a soft join between the hill and the ground round it)
        k = 0.10
        hh = np.clip(0.5 + 0.5 * (hy - y) / k, 0, 1)
        y = np.where(qq > -0.1, y + (hy - y) * hh + k * hh * (1 - hh), y)
    if reg == 0 and not NEW:
        py = pond_y(x, z)
        k = 0.05
        hh = np.clip(0.5 - 0.5 * (py - y) / k, 0, 1)
        y = np.where(py < 1.0, y * (1 - hh) + py * hh - k * hh * (1 - hh), y)
    return y


def ground_paint(x, z, reg):
    """(moss and leaves, path, wet mud and pebbles) from 0 to 1."""
    p = np.stack([x, np.full_like(x, 9.1), z], -1)
    n1, n2 = fbm(p * 0.22, 3), fbm(p * 1.1, 3)
    path = np.zeros_like(x)
    wet = np.zeros_like(x)
    moss = smooth(0.02, 0.32, n1 + 0.25 * n2)
    if reg == 0:
        d = np.hypot(x - PLAZA[0], z - PLAZA[1])
        path = np.maximum(path, 1 - smooth(PLAZA[3] - 0.4, PLAZA[3] + 0.5, d + 0.7 * n2))
        # trodden ground along the stepping stones
        from scipy.spatial import cKDTree
        dd = cKDTree(STONES[:, [0, 2]]).query(np.stack([x, z], 1))[0]
        path = np.maximum(path, 0.85 * (1 - smooth(0.30, 0.75, dd + 0.35 * n2)))
        py = pond_y(x, z)
        wet = 1 - smooth(-0.02, 0.22, py + 0.10 * n2)
        for fx, fz, fr in FLOORS:
            path = np.maximum(path, 1 - smooth(fr - 0.1, fr + 0.25, np.hypot(x - fx, z - fz)))
    # bare earth and old leaves round the trees' feet
    for t in TREES:
        if np.hypot(t[0] - REG[reg][0], t[1] - REG[reg][1]) > REG[reg][2] + 1:
            continue
        d = np.hypot(x - t[0], z - t[1])
        moss = np.maximum(moss, 1 - smooth(t[4] * 1.4, t[4] * 1.4 + 2.6, d + 0.9 * n2))
        path = np.maximum(path, 0.55 * (1 - smooth(t[4] * 1.3, t[4] * 1.3 + 1.0, d + 0.6 * n2)))
    path = np.maximum(path, 0.8 * smooth(0.42, 0.6, fbm(p * 0.35 + 40, 3) + 0.2 * n2))
    return np.clip(moss, 0, 1), np.clip(path, 0, 1), np.clip(wet, 0, 1)


# ----------------------------------------------------------------- islands
_under = None


def classic_under(D):
    """How far the normal map's lumpy underside of the Meadow is from its
    middle, in directions D, against a perfect bowl (digging goes by its old
    shape, so the real one keeps close to it)."""
    global _under
    import trimesh
    if _under is None:
        h = {q["name"]: q for q in json.load(open(Q + "meshes.json"))}["world_solid"]
        b = open(Q + "meshes.bin", "rb").read()
        P = np.frombuffer(b, np.float32, h["n"] * 3, h["off"]).reshape(-1, 3).astype(np.float64)
        s0, n = next(e for e in CALLS if e["f"] == "island")["s"]
        P = P[s0:s0 + n].reshape(-1, 3, 3)
        P = P[P.mean(1)[:, 1] < -1.95]
        # (as a ball: each corner against the perfect bowl)
        C, rad = np.array([0, -1.9, 0.0]), np.array([24 * 0.96, 15, 24 * 0.96])
        q = (P.reshape(-1, 3) - C) / rad
        _under = trimesh.ray.ray_pyembree.RayMeshIntersector(trimesh.Trimesh(q, np.arange(len(q)).reshape(-1, 3), process=False))
    out = np.ones(len(D))
    loc, ray, _ = _under.intersects_location(np.zeros_like(D), D, multiple_hits=False)
    out[ray] = np.linalg.norm(loc, axis=1)
    return out


def dig_pool(P, I):
    """(builds 93, 94) The ground with the water's holes: what's over them goes,
    and the corners next to them come to their edge (the bed's own edge)."""
    from scipy.spatial import cKDTree
    E = np.array(json.load(open(NEW + "/raw_bed_edge.json")))
    # (inside: a line from there to the side crosses the edge an odd number of times)
    a, b = E, np.roll(E, -1, axis=0)
    inn = np.zeros(len(P), bool)
    for u, v in zip(a, b):
        k = (u[1] > P[:, 2]) != (v[1] > P[:, 2])
        inn[k] ^= P[k, 0] < (v[0] - u[0]) * (P[k, 2] - u[1]) / (v[1] - u[1]) + u[0]
    I = I[~inn[I].all(1)]
    near = np.zeros(len(P), bool)
    near[np.unique(I)] = True
    k = near & inn
    F = np.concatenate([E[a] + (E[(a + 1) % len(E)] - E[a]) * np.linspace(0, 1, 20, endpoint=False)[:, None] for a in range(len(E))])
    P = P.copy()
    P[np.ix_(np.nonzero(k)[0], [0, 2])] = F[cKDTree(F).query(P[k][:, [0, 2]])[1]]
    a = np.linalg.norm(np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]), axis=1)
    return P, I[a > 1e-9]


def pool_bed(key):
    """The bed of the pool and the stream (tools/map2/dig.mjs made it): rock and
    mud at the sides, pebbles and sand below."""
    T = np.fromfile(NEW + "/raw_bed.bin", np.float32).reshape(-1, 3).astype(np.float64)
    P, I = np.unique(np.round(T, 5), axis=0, return_inverse=True)
    I = I.reshape(-1, 3)
    N = smooth_normals(P, I)
    if N[P[:, 1].argmin(), 1] < 0:
        I = I[:, ::-1].copy()
        N = -N
    edge = P[:, 1] > -1e-4
    deep = smooth(0.0, 0.45, -P[:, 1])
    P = P - N * ((0.030 * fbm(P * 1.6 + 3, 3) + 0.012 * perlin(P * 6.0)) * deep)[:, None]
    # (its edge lies on the ground)
    P[edge, 1] = ground_y(P[edge, 0], P[edge, 2], 0) + 0.008
    # (the pictures go down the sides instead of stretching)
    # (as long as the way down the round side really is)
    h = -N[:, [0, 2]] / np.maximum(np.linalg.norm(N[:, [0, 2]], axis=1), 1e-3)[:, None]
    an = np.arccos(np.clip(N[:, 1], -1, 1))
    R0 = np.where(np.hypot(np.maximum(np.abs(P[:, 0] - POND[0]) - BOWL_L, 0), P[:, 2] - POND[1]) < RIM + 0.05, BOWL_R, ST["half"])
    UV = P[:, [0, 2]] + h * (R0 * (an - np.sin(an)))[:, None]
    n2 = fbm(P * 1.1, 3)
    put(key, "ground", dict(p=P, n=smooth_normals(P, I), uv=UV, i=I), g=0.0, b=np.clip(0.3 * smooth(0.1, 0.4, n2), 0, 1), a=np.ones(len(P)))


def island(cx, topY, cz, rad, depth, reg, key, far=False):
    rng = np.random.default_rng(int(abs(cx) * 13 + abs(cz) * 7 + 5))
    step = 1.6 if far else (0.30 if reg == 0 else 0.34)
    seed = np.array([cx, 0, cz]) * 0.37

    def edge(th):
        """The rim wanders a little in and out."""
        q = np.stack([np.cos(th) * rad * 0.55, np.full_like(th, 4.0), np.sin(th) * rad * 0.55], -1) + seed
        return 0.10 * fbm(q, 3) + 0.02

    # the top, and the turf hanging over the edge
    nr = max(3, int(np.ceil(rad / step)))
    prof = [(rad * k / nr, 0.0) for k in range(nr)]
    lip = [(rad - 0.10, -0.0), (rad + 0.0, -0.03), (rad + 0.06, -0.12), (rad + 0.08, -0.24), (rad + 0.05, -0.36), (rad - 0.10, -0.42)] if not far else [(rad, -0.05), (rad + 0.05, -0.35)]
    flat = len(prof)
    P, I, th, ring = revolve(prof + lip, step if not far else 1.4, cx, cz)
    on = ring < flat
    r = np.hypot(P[:, 0] - cx, P[:, 2] - cz)
    e = edge(th)
    P2 = P.copy()
    k = smooth(rad * 0.86, rad, r)
    out = np.stack([np.cos(th), np.zeros_like(th), np.sin(th)], 1)
    P2 += out * (e * k)[:, None]
    # jiggle the grid (no rings to see), then lay it on the ground
    j = (~on == False) & (r < rad * 0.94) & (r > 0.01)
    P2[j, 0] += rng.uniform(-0.3, 0.3, j.sum()) * step
    P2[j, 2] += rng.uniform(-0.3, 0.3, j.sum()) * step
    gy = ground_y(P2[:, 0], P2[:, 2], reg) if not far else topY + 0.10 * fbm(P2 * 0.12 + seed, 3)
    drop = P[:, 1]
    # ragged bottom edge of the turf
    rag = 0.16 * fbm(np.stack([th * rad * 0.9, np.full_like(th, 1.0), np.zeros_like(th)], -1) + seed, 3)
    P2[:, 1] = gy + drop * (1.0 + np.where(drop < -0.2, rag * 2.2, 0.0)) - 0.05 * smooth(rad - 1.4, rad, r)
    if NEW and reg == 0 and not far:
        P2, I = dig_pool(P2, I)
    N = smooth_normals(P2, I)
    if reg >= 0 and not far:
        moss, path, wet = ground_paint(P2[:, 0], P2[:, 2], reg)
    else:
        moss = smooth(-0.1, 0.3, fbm(P2 * 0.12 + seed, 3))
        path = np.zeros(len(P2))
        wet = np.zeros(len(P2))
    path = path * (1 - smooth(rad - 0.6, rad, r))
    # (down the turf's side the picture keeps going instead of stretching)
    UV = np.stack([P2[:, 0] - out[:, 0] * np.minimum(drop, 0), P2[:, 2] - out[:, 2] * np.minimum(drop, 0)], 1)
    put(key, "ground", dict(p=P2, n=N, uv=UV, i=I), g=moss, b=path, a=wet)

    # the side and the underside: rock, with earth near the top
    s2 = 2.2 if far else (0.55 if reg == 0 else 0.45)
    ucy, ux = topY - 2.4 + 0.5, rad * 0.96
    prof = [(rad - 0.35, topY - 0.30), (rad - 0.10, topY - 0.42)]
    ys = np.arange(topY - 0.7, topY - 2.35, -(1.2 if far else 0.36))
    prof += [(rad, y) for y in ys] + [(rad * 0.985, topY - 2.5)]
    ln = np.pi / 2 * (ux + depth) / 2
    na = max(5, int(ln / s2))
    a0 = np.arcsin(0.62 / depth)
    prof += [(ux * np.cos(a), ucy - depth * np.sin(a)) for a in np.linspace(a0, np.pi / 2, na)][1:]
    prof[-1] = (0.0, ucy - depth)
    P, I, th, ring = revolve(prof, s2, cx, cz)
    N0 = smooth_normals(P, I)
    C = np.array([cx, ucy, cz])
    ell = P[:, 1] < topY - 2.45
    if reg == 0 and not far:
        D = norm((P - C) / np.array([ux, depth, ux]))
        kk = np.zeros(len(P))
        for dd in [(0, 0, 0), (0.02, 0, 0), (-0.02, 0, 0), (0, 0.02, 0), (0, -0.02, 0), (0, 0, 0.02), (0, 0, -0.02)]:
            kk += classic_under(norm(D + np.array(dd))) / 7
        kk = 1 + (kk - 1) * smooth(topY - 2.4, topY - 4.0, P[:, 1])
        P = np.where(ell[:, None], C + (P - C) * kk[:, None], P)
    amp = 1.7 if far else 1.0
    q = P * (0.35 / amp) + seed
    lump = fbm(q, 4)
    lay = fbm(np.stack([P[:, 0] * 0.22, P[:, 1] * 1.5, P[:, 2] * 0.22], 1) / amp + seed, 4)
    crk = np.clip(ridged(P * 0.55 / amp + seed, 4) - 0.6, 0, 1) / 0.4
    top = 1 - smooth(topY - 0.2, topY - 1.2, P[:, 1])
    big = (0.16 if reg == 0 else 0.24) * amp
    d = big * lump + 0.13 * amp * lay - 0.22 * amp * crk + 0.05
    d = d * (0.35 + 0.65 * top)
    P = P + N0 * d[:, None]
    N = smooth_normals(P, I)
    n3 = fbm(P * 0.8 + 3, 3)
    below = topY - P[:, 1]
    earth = 1 - smooth(0.7, 1.35, below + 0.9 * n3)
    mossy = np.clip(smooth(0.15, 0.6, N[:, 1] + 0.5 * n3) * (1 - smooth(3, 9, below)) + 0.7 * (1 - smooth(1.0, 2.6, below + 1.6 * n3)), 0, 1)
    put(key, "cliff", dict(p=P, n=N, i=I), g=mossy, b=earth, a=0.0)


def hanging_root(a, key, rng):
    x, y, z, ln = a
    t = np.linspace(0, 1, 9)
    w = 0.10 * perlin(np.stack([t * 3 + x, np.full_like(t, y), np.full_like(t, z)], 1))
    pts = np.stack([x + np.sin(t * 2.6 + x * 3) * 0.25 * t + w, y + 0.35 - (ln + 0.35) * t, z + np.cos(t * 2.1 + z * 3) * 0.25 * t - w], 1)
    put(key, "bark", tube(pts, 0.10 * (1 - t * 0.82), 7, tile=1.0, wraps=1, v0=rng.random(), close_end=True), b=0.6)
    for _ in range(3):
        k = rng.uniform(0.1, 0.7)
        j = int(k * 8)
        p0 = pts[j]
        an = rng.uniform(0, 6.28)
        d = np.array([np.cos(an), -1.4, np.sin(an)])
        L = ln * rng.uniform(0.18, 0.4)
        s = np.linspace(0, 1, 5)[:, None]
        q = p0 + d * s * L * 0.5 + np.array([0, -1, 0]) * s ** 2 * L * 0.4
        put(key, "bark", tube(q, 0.028 * (1 - s[:, 0] * 0.8), 4, tile=1.0, wraps=1), b=0.6)


# ------------------------------------------------------------------- trees
CANOPY = []         # every leafy ball: (centre, radii), for the shade later


def ell_dist(p, c, r):
    """About how far p is outside a leafy ball (below 0: inside)."""
    q = (p - c) / r
    k0 = np.linalg.norm(q, axis=1)
    k1 = np.linalg.norm(q / r, axis=1)
    return np.where(k1 > 1e-6, k0 * (k0 - 1) / np.maximum(k1, 1e-6), -np.min(r))


LEAF = "leaf"       # which leaves the next tree gets (the new map has pink ones)


def leaves(balls, key, rng, dens, size, base_y, top_y, mat=None, holes=True):
    """Leafy branches over a tree's balls of leaves (each a bent card)."""
    mat = mat or LEAF
    Cs = np.array([b[0] for b in balls])
    Rs = np.array([b[1] for b in balls])
    out = []
    for i in range(len(balls)):
        c, r = Cs[i], Rs[i]
        area = 4 * np.pi * (((r[0] * r[1]) ** 1.6 + (r[0] * r[2]) ** 1.6 + (r[1] * r[2]) ** 1.6) / 3) ** (1 / 1.6)
        n = int(area * dens)
        d = norm(rng.normal(size=(n, 3)))
        u = 1.04 - 0.42 * rng.random(n) ** 1.8
        p = c + d * r * u[:, None]
        keep = np.ones(n, bool)
        for j in range(len(balls)):
            if j != i:
                keep &= ell_dist(p, Cs[j], Rs[j]) > -0.38
        if holes:
            keep &= fbm(p * 0.75 + 3.1, 2) > -0.30 - 0.5 * np.clip(d[:, 1], -0.4, 1)
        out.append(np.concatenate([p, norm(d / r)], 1)[keep])
    A = np.concatenate(out)
    p, o = A[:, :3], A[:, 3:]
    n = len(p)
    mid = (Cs * (Rs[:, :1] ** 2)).sum(0) / (Rs[:, 0] ** 2).sum()
    wide = np.max(np.linalg.norm((Cs - mid)[:, [0, 2]], axis=1) + Rs[:, 0])
    # which way each card faces, and grows
    face = norm(o * 0.75 + UP * 0.45 + rng.normal(size=(n, 3)) * 0.34)
    grow = o * 0.55 + rng.normal(size=(n, 3)) * 0.55 + UP * 0.10
    grow = norm(grow - face * (grow * face).sum(1, keepdims=True))
    side = np.cross(grow, face)
    s = size * rng.uniform(0.82, 1.22, n)
    # two bent quads: stem end, middle, tip
    rows = np.array([-0.52, 0.02, 0.50])
    droop = np.array([-0.10, 0.03, -0.15])
    w = 0.47
    P = np.zeros((n, 6, 3))
    uv = np.zeros((n, 6, 2))
    q = rng.integers(0, 4, n)
    u0, v0 = (q % 2) * 0.5, (q // 2) * 0.5
    fl = np.where(rng.random(n) < 0.5, 1.0, -1.0)
    for k in range(3):
        for m, sg in enumerate((-1, 1)):
            P[:, k * 2 + m] = p + grow * (rows[k] * s)[:, None] + side * (sg * w * s * fl)[:, None] + face * (droop[k] * s)[:, None]
            uv[:, k * 2 + m, 0] = u0 + 0.25 + sg * w * 0.5
            uv[:, k * 2 + m, 1] = v0 + 0.5 - (rows[k] + 0.02) * 0.5 / 1.04 - 0.25 + 0.0
    ball_n = norm((p - mid) / np.array([wide, wide * 0.7, wide]))
    SN = norm(ball_n * 0.55 + o * 0.35 + face * 0.30 + UP * 0.12)
    T = side * fl[:, None]
    T = norm(T - SN * (T * SN).sum(1, keepdims=True))
    B = np.cross(SN, T)
    ws = np.where((B * grow).sum(1) < 0, -1.0, 1.0)
    # how deep inside the leaves: darker in there
    dd = np.full(n, 9.0)
    for j in range(len(balls)):
        dd = np.minimum(dd, ell_dist(p, Cs[j], Rs[j]))
    V = np.exp(-1.9 * np.maximum(-dd - 0.05, 0)) * (0.40 + 0.60 * smooth(-0.9, 0.55, SN[:, 1]))
    c = np.zeros((n, 6, 4))
    c[:, :, 0] = np.clip(V, 0.10, 1)[:, None]
    c[:, :, 1] = rng.random(n)[:, None]
    c[:, :, 2] = np.array([0.15, 0.15, 0.55, 0.55, 1.0, 1.0])[None]
    c[:, :, 3] = np.clip((p[:, 1] - base_y) / max(top_y - base_y, 1), 0, 1)[:, None]
    uv2 = np.repeat(np.stack([rng.random(n), rng.random(n)], 1)[:, None], 6, 1)
    b = np.arange(n)[:, None] * 6
    # (front faces out along `face`; drawn from both sides anyway)
    I = np.concatenate([b + np.array([0, 1, 3]), b + np.array([0, 3, 2]), b + np.array([2, 3, 5]), b + np.array([2, 5, 4])])
    put(key, mat, dict(p=P.reshape(-1, 3), n=np.repeat(SN, 6, 0), t=np.repeat(np.concatenate([T, ws[:, None]], 1), 6, 0),
                       uv=uv.reshape(-1, 2), uv2=uv2.reshape(-1, 2), c=c.reshape(-1, 4), i=I))
    return n


def tree(i, key, far):
    e = CALLS[i]
    x, z, gy, h, tr, cr = e["a"][:6]
    opts = e["a"][6] if len(e["a"]) > 6 and e["a"][6] else {}
    rng = np.random.default_rng(1000 + i)
    inside = [s for s in subs(i) if s["d"] == e["d"] + 1]
    blobs = [s for s in inside if s["f"] == "leafBlob"]
    first_blob = inside.index(blobs[0])
    roots = [s["a"] for s in inside[:first_blob] if s["f"] == "branch"]
    limbs = [s["a"] for s in inside[first_blob:] if s["f"] == "branch"]
    vines = [s["a"] for s in inside if s["f"] == "vine"]
    rB, rT = tr * 1.12, tr * 0.86
    yM, yT = min(1.5, h * 0.18), h * 0.62
    C = np.array([x, gy, z])
    # the trunk: its feet spread into the roots, ridges and burls up the bark
    ys = np.concatenate([np.linspace(-0.45, 0.6, 9), np.linspace(0.8, h + 0.2, 10 if far else int(h * 3.2))[0:]])
    segs = 10 if far else 44
    th = np.linspace(0, 2 * np.pi, segs + 1)
    r = np.interp(ys, [-0.5, 0, yM * 0.9, yM + 0.5, (yM + yT) / 2, yT + 0.4, h - 0.2, h + 0.2], [rB * 1.1, rB * 1.07, rB * 1.015, tr * 1.03, tr * 1.015, rT * 1.03, rT * 0.98, rT * 0.8])
    pts = np.stack([np.full_like(ys, x), gy + ys, np.full_like(ys, z)], 1)
    F, U, W = frames(pts)
    dirs = np.cos(th)[None, :, None] * U[:, None] + np.sin(th)[None, :, None] * W[:, None]
    lob = np.zeros((len(ys), segs + 1))
    ups = roots if far else roots[0::2]
    for a in ups:
        d = norm(np.array([a[3] - x, 0, a[5] - z]))
        lob += np.clip(dirs @ d, 0, 1) ** 5
    fl = np.exp(-np.maximum(ys, 0) / 0.42)[:, None]
    ring = np.stack([dirs[..., 0] * tr * 2.1, np.broadcast_to(ys[:, None] * 0.42, lob.shape), dirs[..., 2] * tr * 2.1], -1) + i * 3.7
    ridge = 0.030 * (ridged(ring, 3) - 0.35) + 0.035 * fbm(ring * np.array([0.5, 1.2, 0.5]), 2)
    rr = r[:, None] + lob * fl * 0.30 * rB + (0.0 if far else 1.0) * ridge
    if not far:
        for _ in range(5):
            a0, y0, s0 = rng.uniform(0, 6.28), rng.uniform(1.5, h - 2), rng.uniform(0.16, 0.30)
            da = np.angle(np.exp(1j * (th - a0))) * tr
            rr = rr + rng.uniform(0.04, 0.09) * np.exp(-(da[None] ** 2 + (ys[:, None] - y0) ** 2 * 0.7) / s0 ** 2)
    m = tube(pts, rr, segs, tile=1.9, wraps=max(1, round(2 * np.pi * tr / 1.9)), v0=rng.random())
    put(key, "bark", m, g=smooth(2.6, 0.0, m["p"][:, 1] - gy), b=0.0, a=0.0)
    # roots
    if far:
        for a in roots:
            put(key, "bark", tube(np.array([a[0:3], a[3:6], np.array(a[3:6]) + (np.array(a[3:6]) - np.array(a[0:3])) * [1, 0.6, 1]]), [a[6], a[6] * 0.7, a[6] * 0.3], 6, tile=1.9, wraps=1))
    else:
        for k in range(0, len(roots), 2):
            a, b = roots[k], roots[k + 1]
            p0, p1, p2 = np.array(a[0:3]), np.array(a[3:6]), np.array(b[3:6])
            out = norm((p2 - p0) * [1, 0, 1])
            t = np.linspace(0, 1, 9)
            pth = bezier(p0 + [0, 0.35, 0] - out * 0.1, p0 * 0.35 + p1 * 0.65 + [0, 0.12, 0], p1 * 0.7 + p2 * 0.3, p2 + out * 0.5 - [0, 0.12, 0], 11)
            t = np.linspace(0, 1, 11)
            pth += np.cross(out, UP) * (0.16 * perlin(np.stack([t * 2.2 + k, np.full_like(t, i), t], 1)) * t)[:, None]
            rad = np.interp(t, [0, 0.35, 0.7, 1], [a[6] * 1.3, a[6] * 1.0, b[6] * 0.95, b[6] * 0.35])
            m = tube(pth, rad, 14, tile=1.4, wraps=1, v0=rng.random(), u0=rng.random())
            put(key, "bark", m, g=0.75)
    # its balls of leaves
    balls = [(np.array(b["a"][0:3]), np.array(b["a"][3:6])) for b in blobs]
    big = balls[0]
    CANOPY.extend((c, q, 1.0) for c, q in balls)
    top = big[0][1] + big[1][1]
    limb_pts = []
    lead = C + [0, h * 0.98, 0]
    k = 0
    for c, q in balls[1:]:
        k += 1
        s = C + [0, h - rng.uniform(0.7, 1.5), 0]
        o = norm((c - s) * [1, 0, 1])
        pth = bezier(s, s + o * tr * 1.2 + [0, 0.5, 0], c - o * q[0] * 0.4 - [0, 0.45, 0], c + o * q[0] * 0.25 + [0, 0.25, 0], 7 if far else 13)
        pth[1:] += rng.normal(0, 0.05, (len(pth) - 1, 3))
        put(key, "bark", tube(pth, np.linspace(tr * 0.34, 0.05, len(pth)), 6 if far else 12, tile=1.5, wraps=1, v0=rng.random()))
        limb_pts.append(pth)
    for a0 in np.arange(3) * 2.1 + rng.uniform(0, 2):
        o = np.array([np.cos(a0), 0, np.sin(a0)])
        pth = bezier(lead - [0, 0.4, 0], lead + [0, 0.6, 0], big[0] + o * big[1][0] * 0.25 + [0, big[1][1] * 0.2, 0], big[0] + o * big[1][0] * 0.5 + [0, big[1][1] * 0.62, 0], 6 if far else 11)
        put(key, "bark", tube(pth, np.linspace(rT * 0.55, 0.05, len(pth)), 6 if far else 12, tile=1.5, wraps=1))
        limb_pts.append(pth)
    LP = np.concatenate(limb_pts)
    if not far:
        # smaller branches from the limbs to all over the leaves
        for c, q in balls:
            for _ in range(int(9 * q[0] / 2)):
                d = norm(rng.normal(size=3) + [0, 0.15, 0])
                e1 = c + d * q * 0.86
                j = np.argmin(np.linalg.norm(LP - (c * 0.5 + e1 * 0.5), axis=1))
                s = LP[j]
                L = np.linalg.norm(e1 - s)
                pth = bezier(s, s + (e1 - s) * 0.3 + UP * L * 0.14, s + (e1 - s) * 0.7 + UP * L * 0.12, e1, 6)
                pth[1:-1] += rng.normal(0, 0.04, (4, 3))
                put(key, "bark", tube(pth, np.linspace(0.045, 0.010, 6), 5, tile=1.2, wraps=1))
    nl = leaves(balls, key, rng, 0.9 if far else 6.2, 2.3 if far else 1.02, gy, top)
    # the bare branches you can hold, a bunch of leaves past the end of each
    for a in limbs:
        p0, p1 = np.array(a[0:3]), np.array(a[3:6])
        d = norm(p1 - p0)
        o = norm(d * [1, 0, 1])
        L = np.linalg.norm(p1 - p0)
        t = np.linspace(0, 1, 15)
        pth = p0 + (p1 + d * 0.35 - p0) * t[:, None]
        sd = np.cross(d, UP)
        pth += sd * (0.035 * np.sin(t * 7 + i))[:, None] + UP * (0.03 * np.sin(t * 5 + 2))[:, None]
        rad = np.interp(t, [0, tr / L, tr / L + 0.18, 0.9, 1.0], [0.42, 0.40, 0.305, 0.265, 0.16])
        nz = 1 + 0.05 * fbm(np.stack([np.tile(np.cos(np.linspace(0, 2 * np.pi, 19)) * 1.3, (15, 1)), np.tile(t[:, None] * L * 0.8, (1, 19)), np.tile(np.sin(np.linspace(0, 2 * np.pi, 19)) * 1.3, (15, 1))], -1) + i, 2)
        put(key, "bark", tube(pth, rad, 18, tile=1.5, wraps=1, shape=nz), g=0.15)
        tip = p1 + d * 0.3
        tc = tip + o * 0.45 + [0, 0.25, 0]
        for _ in range(9):
            q = norm(rng.normal(size=3) + o * 0.9 + [0, 0.35, 0])
            e1 = tip + q * rng.uniform(0.6, 1.0)
            put(key, "bark", tube(bezier(tip - d * 0.15, tip + d * 0.25, tip * 0.4 + e1 * 0.6, e1, 5), np.linspace(0.05, 0.010, 5), 5, tile=1.2, wraps=1))
        ball = (tc, np.array([0.80, 0.55, 0.80]))
        CANOPY.append((ball[0], ball[1], 0.6))
        leaves([ball], key, rng, 6.5, 0.80, gy, top, holes=False)
    for a in vines:
        ivy(a, key, rng)
    return nl


def card(p, up, face, w, h, rect, c, uv2=(0.0, 0.0), n=None, bend=0.0, rows=1):
    """A flat (or bent back by `bend`) picture from the plants sheet, standing
    on p and growing `up`."""
    side = np.cross(up, face)
    x0, y0, x1, y1 = rect
    P, UV, C = [], [], []
    for k in range(rows + 1):
        t = k / rows
        for sg in (-0.5, 0.5):
            P.append(p + up * h * t - face * bend * t * t * h + side * sg * w)
            UV.append((x0 + (x1 - x0) * (sg + 0.5), y1 + (y0 - y1) * t))
            q = list(c)
            q[2] = c[2] + (c[3] - c[2]) * t
            q[3] = c[2]
            C.append(q)
    I = []
    for k in range(rows):
        a = k * 2
        I += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
    m = dict(p=np.array(P, np.float64), uv=np.array(UV, np.float64), i=np.array(I))
    N = np.tile(norm(face if n is None else n), (len(P), 1))
    m["n"] = N
    T = norm(side - N * (N @ side)[:, None])
    m["t"] = np.concatenate([T, np.where((np.cross(N, T) @ up) < 0, -1.0, 1.0)[:, None]], 1)
    m["c"] = np.array(C, np.float64)
    m["uv2"] = np.tile(np.array(uv2, np.float64), (len(P), 1))
    return m


def ivy(a, key, rng):
    """A strand of ivy hanging out of the leaves."""
    x, y, z, ln = a
    t = np.linspace(0, 1, 10)
    pts = np.stack([x + np.sin(t * 3 + x) * 0.14 * t, y + 0.25 - (ln + 0.25) * t, z + np.cos(t * 2.5 + z) * 0.14 * t], 1)
    ph = rng.random()
    m = tube(pts, 0.011 * (1.2 - t * 0.7), 4, tile=0.5, wraps=1)
    m["uv2"] = np.tile([ph, 1.0], (len(m["p"]), 1))
    m["uv"][:] = [(PL["ivy0"][0] + PL["ivy0"][2]) / 2, PL["ivy0"][3] - 0.004]
    c = np.zeros((len(m["p"]), 4))
    c[:, 0] = 0.55
    c[:, 1] = 0.4
    tt = np.clip((y - m["p"][:, 1]) / ln, 0, 1)
    c[:, 2] = tt
    c[:, 3] = tt
    m["c"] = c
    put(key, "plant", m)
    n = int(ln * 15)
    for k in range(n):
        u = (k + 0.5) / n
        j = u * 9
        p = pts[int(j)] * (1 - j % 1) + pts[min(int(j) + 1, 9)] * (j % 1)
        an = k * 2.4 + rng.normal(0, 0.5)
        o = np.array([np.cos(an), 0, np.sin(an)])
        up = norm(o * 0.8 + [0, -0.75 + rng.normal(0, 0.2), 0])
        f = norm(np.cross(np.cross(up, o + [0, 0.9, 0]), up))
        f = f if f[1] > 0 else -f
        s = rng.uniform(0.09, 0.15) * (1.1 - 0.4 * u)
        rc = PL["ivy0" if rng.random() < 0.5 else "ivy1"]
        put(key, "plant", card(p, up, f, s * 0.84, s, rc, (0.62, rng.random(), u, u), (ph, 1.0), n=norm(f + o * 0.6)))


# --------------------------------------------------------------- mushrooms
SPECIES = {"tan": 0.0, "red": 1.0, "violet": 2.0, "bouncy": 3.0}


def cap(tx, y, tz, r, hh, stem_r, sp, key, rng, detail=1.0, warts=True, gills=True):
    """A mushroom's cap: dome, rolled edge, gills; the size of its collision."""
    n = int(np.clip(2 * np.pi * r / 0.16, 12, 150) * detail)
    n = max(n, 10)
    seed = np.array([tx, y, tz]) * 0.7
    rim = min(0.10, hh * 0.13, r * 0.10)
    gd = min(0.34, 0.10 * r + 0.05, hh * 0.45)
    ph = np.linspace(0, np.pi / 2, max(6, int(n / 5)))
    prof = [(np.sin(a), np.cos(a), 0.0, a / (np.pi / 2)) for a in ph]
    prof += [(1.004, 0.0, -0.45 * rim, 1.02), (0.996, 0.0, -0.95 * rim, 1.04), (0.975, 0.0, -1.10 * rim, 1.07), (0.955, 0.0, -0.75 * rim, 1.10)]
    th = np.arange(n + 1) / n * 2 * np.pi
    ct, st = np.cos(-th), np.sin(-th)
    wob = 1 + 0.016 * fbm(np.stack([ct * 1.4, np.full_like(th, 2.0), st * 1.4], 1) + seed, 3)
    dip = 0.05 * hh * fbm(np.stack([ct * 1.1, np.full_like(th, 5.0), st * 1.1], 1) + seed, 2)
    P, UV = [], []
    for (a, b, dy, v) in prof:
        k = smooth(0.35, 1.0, a)
        q = np.stack([tx + r * 1.008 * a * (1 + (wob - 1) * k) * ct, y + hh * 1.008 * b + dy + dip * k * (0.6 if v > 1 else 1), tz + r * 1.008 * a * (1 + (wob - 1) * k) * st], 1)
        if v <= 1:
            q[:, 1] += 0.012 * hh * fbm(q * 1.3 / max(r, 0.5) + seed, 3) * (1 - 0.5 * v)
        P.append(q)
        UV.append(np.stack([th / (2 * np.pi), np.full_like(th, v)], 1))
    P, UV = np.concatenate(P), np.concatenate(UV)
    w = n + 1
    a = (np.arange(len(prof) - 1)[:, None] * w + np.arange(n)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + w, a + w + 1], 1), np.stack([a, a + w + 1, a + 1], 1)])
    I = I[np.linalg.norm(face_normals(P, I), axis=1) > 1e-10]
    m = dict(p=P, n=smooth_normals(P, I), uv=UV, uv2=np.tile([sp, r], (len(P), 1)), i=I)
    put(key, "cap", m, g=rng.random())
    # underneath: a ceiling the gills hang from
    k1 = r * 0.955 * 1.008
    ce = [(k1, -0.75 * rim), (r * 0.80, gd * 0.55), (r * 0.5, gd), (max(stem_r * 1.3, r * 0.22), gd * 0.95), (stem_r * 0.9, gd * 0.5)]
    ng = max(n, 12)
    P, UV = [], []
    for j, (a, dy) in enumerate(ce):
        k = smooth(0.35, 1.0, a / r)
        P.append(np.stack([tx + a * (1 + (wob - 1) * k) * ct, y + dy + dip * 0.6 * k, tz + a * (1 + (wob - 1) * k) * st], 1))
        UV.append(np.stack([th / (2 * np.pi), np.full_like(th, a / r)], 1))
    P, UV = np.concatenate(P), np.concatenate(UV)
    a = (np.arange(len(ce) - 1)[:, None] * w + np.arange(n)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + w, a + w + 1], 1), np.stack([a, a + w + 1, a + 1], 1)])
    put(key, "gill", dict(p=P, n=smooth_normals(P, I), uv=UV, uv2=np.tile([sp, r], (len(P), 1)), i=I), g=0.0, b=0.25)
    if gills:
        nf = int(np.clip(2 * np.pi * r / 0.085, 40, 400) * detail)
        rows = 5
        for kind in (0, 1):
            t = np.linspace(0, 1, rows)
            r0 = stem_r * 1.0 if kind == 0 else r * 0.52
            rr = r0 + (r * 0.957 - r0) * t
            top = np.interp(rr, [q[0] for q in ce[::-1]], [q[1] for q in ce[::-1]]) + 0.01
            # their lower edges come down level with the collision
            low = np.interp(t, [0, 0.12, 0.55, 0.92, 1], [gd * 0.35, 0.02, -0.01, -0.02, -0.55 * rim]) if kind == 0 else np.interp(t, [0, 0.25, 0.92, 1], [gd * 0.7, 0.05, -0.01, -0.5 * rim])
            low = np.minimum(low, top - 0.004)
            for f in range(nf):
                an = -(f + 0.5 * kind) / nf * 2 * np.pi
                c, s = np.cos(an), np.sin(an)
                bend = 0.35 * (2 * np.pi / nf) * np.sin(t * 3 + f * 1.7)
                cs, ss = np.cos(an + bend), np.sin(an + bend)
                j = int(((-an) % (2 * np.pi)) / (2 * np.pi) * n)
                kk = 1 + (wob[j] - 1) * smooth(0.35, 1.0, rr / r)
                dd = dip[j] * 0.6 * smooth(0.35, 1.0, rr / r)
                A = np.stack([tx + rr * kk * cs, y + top + dd, tz + rr * kk * ss], 1)
                B = np.stack([tx + rr * kk * cs, y + low + dd, tz + rr * kk * ss], 1)
                GI.append((key, A, B, rr / r, sp, r, np.array([-s, 0, c])))
    if warts and sp in (1.0, 3.0) and detail > 0.5:
        wart_patches(tx, y, tz, r * 1.008, hh * 1.008, key, rng, sp)


GI = []


def flush_gills():
    """All the gills at once (thousands of thin blades)."""
    by = {}
    for g in GI:
        by.setdefault(g[0], []).append(g)
    for key, L in by.items():
        k = len(L[0][1])
        A, B = np.array([g[1] for g in L]), np.array([g[2] for g in L])
        n = len(L)
        P = np.stack([A, B], 2).reshape(n, -1, 3)
        N = np.repeat(np.array([g[6] for g in L])[:, None], 2 * k, 1)
        rr = np.repeat(np.array([g[3] for g in L])[:, :, None], 2, 2).reshape(n, -1)
        UV = np.stack([np.broadcast_to(np.arange(n)[:, None] / 7.0 % 1.0, rr.shape), rr], 2)
        c = np.zeros((n, 2 * k, 4))
        c[:, :, 0] = 1
        c[:, 0::2, 2] = 0.2
        c[:, 1::2, 2] = 1.0
        b = np.arange(n)[:, None] * 2 * k
        I = np.concatenate([np.concatenate([b + 2 * j + np.array([0, 1, 3]), b + 2 * j + np.array([0, 3, 2])]) for j in range(k - 1)])
        put(key, "gill", dict(p=P.reshape(-1, 3), n=N.reshape(-1, 3), uv=UV.reshape(-1, 2), uv2=np.repeat(np.array([[g[4], g[5]] for g in L]), 2 * k, 0), c=c.reshape(-1, 4), i=I))
    GI.clear()


def wart_patches(tx, y, tz, r, hh, key, rng, sp):
    """The white scraps on a fly agaric's cap (small and few on pink ones)."""
    # (a roof's worth of cap: fewer, bigger ones)
    big = r > 5
    n = 95 if big else int((34 + 16 * r * r) if sp == 1.0 else (14 + 6 * r * r))
    done = []
    D, I0 = icosphere(1 if r < 1.7 else 2)
    for k in range(n * 3):
        ph = np.arccos(rng.uniform(0.10, 1.0))
        th = rng.uniform(0, 2 * np.pi)
        d = np.array([np.sin(ph) * np.cos(th), np.cos(ph), np.sin(ph) * np.sin(th)])
        s = (0.028 + 0.075 * rng.random() ** 1.6) * min(1.9, 0.55 + r * 0.42) * (1.15 - 0.45 * np.sin(ph)) * (0.75 if sp == 3.0 else 1.0) * (4.6 if big else 1.0)
        c = d * [r, hh, r]
        if any(np.linalg.norm(c - q) < (s + t) * 0.95 for q, t in done):
            continue
        done.append((c, s))
        nn = norm(d / np.array([r, hh, r]))
        u = norm(np.cross(nn, [0.3, 0.2, 0.9]))
        v = np.cross(nn, u)
        a = rng.uniform(0, 6.28)
        u, v = u * np.cos(a) + v * np.sin(a), v * np.cos(a) - u * np.sin(a)
        el = rng.uniform(0.7, 1.3)
        q = D * [s * el, s * 0.42, s / el]
        q = q * (1 + 0.42 * perlin(D * 1.9 + k * 1.31 + tx)[:, None])
        q[:, 1] = np.maximum(q[:, 1], -s * 0.2)
        P = np.array([tx, y, tz]) + c + q[:, :1] * u + q[:, 1:2] * nn + q[:, 2:3] * v
        put(key, "cap", dict(p=P, n=smooth_normals(P, I0), uv=np.tile([0.5, 0.0], (len(P), 1)), uv2=np.tile([5.0, s], (len(P), 1)), i=I0.copy()), g=rng.random())
        if len(done) >= n:
            break


def stem(x, gy, z, r, hh, key, rng, sp, detail=1.0, foot=1.0):
    """A stalk: swollen foot, fibres up it."""
    ys = np.concatenate([[-0.25, -0.05, 0.06], np.linspace(0.2, 1.0, max(5, int(hh * 3 * detail))) * hh, [hh + 0.06]]) if hh > 0.5 else np.linspace(-0.1, 1.05, 5) * hh
    n = int(np.clip(2 * np.pi * r / 0.09, 8, 72) * detail)
    n = max(n, 6)
    f = np.interp(ys / hh, [-0.3, 0, 0.12, 0.45, 0.9, 1.05], [1.25 * foot, 1.20 * foot, 1.07, 1.02, 1.01, 1.12])
    th = np.linspace(0, 2 * np.pi, n + 1)
    q = np.stack([np.tile(np.cos(th) * 2.2, (len(ys), 1)), np.tile(ys[:, None] * 0.6, (1, n + 1)), np.tile(np.sin(th) * 2.2, (len(ys), 1))], -1) + x
    sh = 1 + 0.030 * fbm(q, 3) + 0.018 * fbm(q * [3.2, 0.35, 3.2], 2)
    pts = np.stack([np.full_like(ys, x), gy + ys, np.full_like(ys, z)], 1)
    m = tube(pts, r * f, n, tile=1.0, wraps=max(1, round(2 * np.pi * r)), shape=sh)
    m.pop("t")
    m["uv2"] = np.tile([sp, r], (len(m["p"]), 1))
    put(key, "stem", m, g=smooth(0.9, 0.0, (m["p"][:, 1] - gy) / max(0.25 * hh, 0.3)), b=np.clip((m["p"][:, 1] - gy) / hh, 0, 1))


def mushroom(i, key, far):
    x, z, gy, sh, cr, ch, kind = CALLS[i]["a"][:7]
    opts = CALLS[i]["a"][7] if len(CALLS[i]["a"]) > 7 and CALLS[i]["a"][7] else {}
    rng = np.random.default_rng(2000 + i)
    sr = opts.get("stemR") or max(0.2, cr * 0.19)
    sp = SPECIES[kind]
    det = 0.35 if far else 1.0
    stem(x, gy, z, sr, sh, key, rng, sp, det)
    cap(x, gy + sh, z, cr, ch, sr, sp, key, rng, det, gills=not far)
    if not far and not opts.get("noSkirt") and sh >= 2.5:
        # the ring round the stalk: thin skin, hanging in folds (you can hold it)
        sy = gy + sh * 0.58
        n = 48
        th = np.arange(n + 1) / n * 2 * np.pi
        ct, st = np.cos(-th), np.sin(-th)
        w = 0.035 * np.sin(-th * 7 + x) + 0.03 * fbm(np.stack([ct * 2, st * 2, np.full_like(th, x)], 1), 3)
        prof = [(0.99, 0.03, 0), (0.995, 0.012, 0.3), (0.80, 0.0, 0.8), (0.45, -0.012, 1.0)]
        P = [np.stack([x + (sr * 0.98) * ct, np.full_like(th, sy + 0.03), z + (sr * 0.98) * st], 1)]
        for a, dy, f in [(0.10, 0.012, 0.1), (0.19, 0.0, 0.4), (0.215, -0.035, 0.7), (0.225, -0.09, 1.0), (0.20, -0.15, 1.5), (0.17, -0.10, 0.9), (0.06, -0.06, 0.2), (-0.03, -0.06, 0)]:
            P.append(np.stack([x + (sr + a + w * f * 0.5) * ct, sy + dy + w * f, z + (sr + a + w * f * 0.5) * st], 1))
        k = len(P)
        P = np.concatenate(P)
        w1 = n + 1
        a = (np.arange(k - 1)[:, None] * w1 + np.arange(n)[None]).reshape(-1)
        I = np.concatenate([np.stack([a, a + w1, a + w1 + 1], 1), np.stack([a, a + w1 + 1, a + 1], 1)])
        put(key, "stem", dict(p=P, n=smooth_normals(P, I), uv=np.stack([np.tile(th * sr, k), np.repeat(np.arange(k) * 0.05, w1)], 1), uv2=np.tile([sp, sr], (len(P), 1)), i=I), g=0.0, b=0.9)


def bracket(sx, y, sz, r, cx, cz, key, rng):
    """A shelf fungus growing out of a stalk: rings of colour, a pale wavy lip
    (flat enough to stand on, the size of its collision)."""
    n = 56
    back = np.arctan2(cz - sz, cx - sx)
    th = np.arange(n + 1) / n * 2 * np.pi
    ct, st = np.cos(-th), np.sin(-th)
    q = np.stack([ct * 1.6, st * 1.6, np.full_like(th, y)], 1)
    wob = 1 + 0.030 * fbm(q, 3) + 0.012 * np.sin(th * 9 + y)
    near = np.clip(np.cos(-th - back), 0, 1) ** 1.5
    prof = [(0.0, 0.085, 0.0), (0.2, 0.088, 0.2), (0.4, 0.090, 0.4), (0.55, 0.086, 0.55), (0.7, 0.090, 0.7), (0.82, 0.086, 0.82), (0.92, 0.080, 0.92), (0.98, 0.050, 0.98), (1.0, 0.0, 1.0), (0.975, -0.048, 1.1), (0.9, -0.070, 1.2), (0.6, -0.085, 1.3), (0.3, -0.10, 1.4), (0.0, -0.11, 1.5)]
    P, UV = [], []
    for a, dy, v in prof:
        down = -0.16 * near * (1 if v > 1 else 0) * (1 - abs(a - 0.6))
        und = 0.006 * np.sin(a * 40)
        P.append(np.stack([sx + r * a * wob * ct, y + dy + down + (und if v < 1 else 0) + 0.012 * fbm(q * 1.5 + a * 3, 2), sz + r * a * wob * st], 1))
        UV.append(np.stack([th / (2 * np.pi), np.full_like(th, v)], 1))
    P, UV = np.concatenate(P), np.concatenate(UV)
    w = n + 1
    a = (np.arange(len(prof) - 1)[:, None] * w + np.arange(n)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + w, a + w + 1], 1), np.stack([a, a + w + 1, a + 1], 1)])
    I = I[np.linalg.norm(face_normals(P, I), axis=1) > 1e-10]
    put(key, "cap", dict(p=P, n=smooth_normals(P, I), uv=UV, uv2=np.tile([4.0, r], (len(P), 1)), i=I), g=rng.random())


def tiny(x, y, z, s, glow, tint, key, rng, lean=0.12):
    """A little mushroom (glow: its cap shines at night)."""
    h, cr = 0.22 * s, 0.088 * s
    n = 9
    an = rng.uniform(0, 6.28)
    top = np.array([x + np.cos(an) * h * lean, y + h, z + np.sin(an) * h * lean])
    pts = np.stack([np.linspace(x, top[0], 4), np.linspace(y - 0.02, y + h, 4), np.linspace(z, top[2], 4)], 1)
    pts[1:3, 0] += rng.normal(0, 0.05 * h)
    m = tube(pts, np.array([0.026, 0.020, 0.018, 0.019]) * s, 7, tile=1.0, wraps=1)
    m.pop("t")
    sp = 6.0 + tint if glow else tint
    m["uv2"] = np.tile([sp, 0.02 * s], (len(m["p"]), 1))
    put(key, "glow" if glow else "stem", m, g=0.0, b=np.clip((m["p"][:, 1] - y) / h, 0, 1), a=0.0)
    ph = np.linspace(0, np.pi / 2, 5)
    prof = [(np.sin(a), np.cos(a) * 0.80, a / (np.pi / 2)) for a in ph] + [(0.94, -0.10, 1.08), (0.55, 0.10, 0.8), (0.18, 0.22, 0.2)]
    n = 14
    th = np.arange(n + 1) / n * 2 * np.pi
    ct, st = np.cos(-th), np.sin(-th)
    P = np.concatenate([np.stack([top[0] + cr * a * ct, np.full_like(ct, top[1] + cr * b), top[2] + cr * a * st], 1) for a, b, v in prof])
    UV = np.concatenate([np.stack([th / (2 * np.pi), np.full_like(th, v)], 1) for a, b, v in prof])
    w = n + 1
    a = (np.arange(len(prof) - 1)[:, None] * w + np.arange(n)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + w, a + w + 1], 1), np.stack([a, a + w + 1, a + 1], 1)])
    I = I[np.linalg.norm(face_normals(P, I), axis=1) > 1e-12]
    under = np.repeat(np.arange(len(prof)) >= 5, w).astype(float)
    m = dict(p=P, n=smooth_normals(P, I), uv=UV, uv2=np.tile([sp, cr], (len(P), 1)), i=I)
    put(key, "glow" if glow else "cap", m, g=rng.random(), b=1.0 if glow else 0.0, a=under)


# --------------------------------------------------------- rocks and stones
def stone_bit(x, y, z, r, key, rng, squash=0.6, sub=1, moss=0.0, mat="rock"):
    D, I = icosphere(sub)
    s = r * np.array([rng.uniform(0.8, 1.35), squash * rng.uniform(0.8, 1.2), rng.uniform(0.8, 1.2)])
    q = D * s * (1 + 0.24 * perlin(D * 1.4 + rng.uniform(0, 99))[:, None])
    q = q @ rot_y(rng.uniform(0, 6.28)).T
    P = q + [x, y, z]
    put(key, mat, dict(p=P, n=smooth_normals(P, I), i=I.copy()), g=moss, b=rng.random())


def boulder(i, key):
    x, y, z, rx, ry, rz = CALLS[i]["a"][:6]
    opts = CALLS[i]["a"][6] if len(CALLS[i]["a"]) > 6 and CALLS[i]["a"][6] else {}
    big = max(rx, ry, rz)
    sub = 2 if big < 0.3 else 4
    if big < 0.3:
        # the practice block's holds: little climbing stones
        m = rock([x, y, z], [rx * 1.03, ry * 1.03, rz * 1.03], i, 2, chisel=0.8, rough=0.7)
    else:
        m = rock([x, y, z], [rx * 1.02, ry * 1.02, rz * 1.02], i, sub)
    put(key, "rock", m, g=0.0 if opts.get("moss") is False else 1.0, b=(i * 0.37) % 1.0)
    if opts.get("pebbles") is False or big < 0.4:
        return
    reg = place(x, z)
    k = int(reg[1:])
    gy = REG[k][3]
    if y - ry > gy + 0.1 or np.hypot(x - REG[k][0], z - REG[k][1]) > REG[k][2] - 1:
        return
    rng = np.random.default_rng(3000 + i)
    for _ in range(11):
        a, d = rng.uniform(0, 6.28), rng.uniform(0.98, 1.6)
        px, pz = x + np.cos(a) * rx * d, z + np.sin(a) * rz * d
        pr = 0.03 + 0.11 * rng.random() ** 2.2
        g = float(ground_y(np.array([px]), np.array([pz]), k)[0])
        stone_bit(px, g + pr * 0.15, pz, pr, reg, rng, moss=0.6)


def flagstone(a, key, rng):
    """A flat stone set in the ground."""
    x, y, z, r, shade = a
    n = 18
    m0 = rng.integers(5, 8)
    an = np.sort((np.arange(m0) + rng.uniform(-0.28, 0.28, m0)) / m0 * 2 * np.pi)
    rr = r * rng.uniform(0.90, 1.12, m0)
    cor = np.stack([np.cos(an) * rr, np.sin(an) * rr], 1)
    # rounded outline through its corners
    t = np.arange(n) / n * 2 * np.pi
    pol = []
    for q in t:
        d = np.array([np.cos(q), np.sin(q)])
        best = 9
        for k in range(m0):
            p0, p1 = cor[k], cor[(k + 1) % m0]
            nn = np.array([p1[1] - p0[1], p0[0] - p1[0]])
            nn = nn / np.linalg.norm(nn)
            if nn @ d > 0.05:
                best = min(best, (nn @ p0) / (nn @ d))
        pol.append(min(best, r * 1.10))
    pol = np.array(pol)
    pol = 0.6 * pol + 0.2 * np.roll(pol, 1) + 0.2 * np.roll(pol, -1)
    tilt = rng.normal(0, 0.012, 2)
    rings = []
    for f, dy in [(0.0, 0.004), (0.45, 0.003), (0.80, 0.0), (0.94, -0.006), (1.0, -0.022), (1.025, -0.06), (1.03, -0.11)]:
        cnt = 1 if f == 0 else n
        tt = -t[:cnt]
        q = np.stack([np.cos(tt) * pol[(-np.arange(cnt)) % n] * f, np.full(cnt, dy), np.sin(tt) * pol[(-np.arange(cnt)) % n] * f], 1)
        if f in (0.45, 0.8):
            q[:, 1] += 0.007 * perlin(q * 6 + x)
        q[:, 1] += q[:, 0] * tilt[0] + q[:, 2] * tilt[1]
        rings.append(q + [x, y, z])
    P, I = rings_mesh(rings)
    N = smooth_normals(P, I)
    put(key, "rock", dict(p=P, n=N, i=I), g=0.35, b=0.15 + 0.7 * rng.random(), a=1.0)


# ------------------------------------------------------------------- wood
def wood_round(p0, p1, r, key, rng, segs=12, ends=True, mat="wood", taper=1.0, knots=0.02, tile=0.9):
    """A peeled log or pole."""
    p0, p1 = np.array(p0, np.float64), np.array(p1, np.float64)
    L = np.linalg.norm(p1 - p0)
    n = max(3, int(L / 0.35) + 1)
    t = np.linspace(0, 1, n)
    pts = p0 + (p1 - p0) * t[:, None]
    d = norm(p1 - p0)
    sd = norm(np.cross(d, UP if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])))
    if L > 1.0:
        pts = pts + sd * (r * 0.10 * np.sin(t * 5 + rng.uniform(0, 6)))[:, None]
    th = np.linspace(0, 2 * np.pi, segs + 1)
    sh = 1.01 + knots * fbm(np.stack([np.tile(np.cos(th) * 1.5, (n, 1)), np.tile(t[:, None] * L * 1.2, (1, segs + 1)), np.tile(np.sin(th) * 1.5, (n, 1))], -1) + rng.uniform(0, 50), 2)
    m = tube(pts, r * np.linspace(1, taper, n), segs, tile=tile, wraps=1, v0=rng.random(), u0=rng.random(), shape=sh)
    put(key, mat, m, g=rng.random(), b=0.0)
    if ends:
        for e, dd, rr in ((pts[0], -d, r), (pts[-1], d, r * taper)):
            cut_end(e, dd, rr * 1.0, key, rng, segs)


def cut_end(c, d, r, key, rng, segs=16, bulge=0.04):
    """A sawn end: rings (drawn from the middle outwards)."""
    u = norm(np.cross(d, UP if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])))
    v = np.cross(d, u)
    rings, uvs = [], []
    for f in (0.0, 0.35, 0.7, 0.93, 1.0):
        k = 1 if f == 0 else segs
        t = np.arange(k) / k * 2 * np.pi
        rings.append(c + d * r * bulge * (1 - f ** 6) + (np.cos(t)[:, None] * u + np.sin(t)[:, None] * v) * r * f)
        uvs.append(np.stack([np.cos(t) * f, np.sin(t) * f], 1))
    P, I = rings_mesh(rings)
    fn = face_normals(P, I)
    if (fn @ d).sum() < 0:
        I = I[:, ::-1].copy()
    put(key, "cut", dict(p=P, n=np.tile(d, (len(P), 1)), uv=np.concatenate(uvs), uv2=np.tile([rng.random(), r], (len(P), 1)), i=I), g=rng.random())


def rope(pts, r, key, segs=8, tile=0.12):
    m = tube(np.asarray(pts, np.float64), r, segs, tile=tile, wraps=1)
    put(key, "rope", m)


def lash(c, axis, r, w, key, rng, turns=4):
    """Rope wound round a joint."""
    axis = norm(np.asarray(axis, np.float64))
    u = norm(np.cross(axis, UP if abs(axis[1]) < 0.9 else np.array([1.0, 0, 0])))
    v = np.cross(axis, u)
    t = np.linspace(0, turns * 2 * np.pi, turns * 12 + 1)
    pts = np.asarray(c) + axis * ((t / t[-1] - 0.5) * w)[:, None] + (np.cos(t)[:, None] * u + np.sin(t)[:, None] * v) * (r + 0.010)
    rope(pts, 0.014, key, 5)


def ladder(a, key, rng):
    x, top, z, face, floor = a
    side = np.array([-face[2], 0, face[0]])
    n = int(np.floor((top - floor - 0.25) / 0.38))
    for s in (-1, 1):
        p = np.array([x, 0, z]) + side * s * 0.24
        ys = np.linspace(top + 0.05, floor - 0.02, max(4, int((top - floor) * 6)))
        rope(np.stack([np.full_like(ys, p[0]) + 0.006 * np.sin(ys * 9), ys, np.full_like(ys, p[2]) + 0.006 * np.cos(ys * 7)], 1), 0.021, key, 8)
    for i in range(1, n + 1):
        y = top - i * 0.38
        A, B = np.array([x, y, z]) - side * 0.30, np.array([x, y, z]) + side * 0.30
        wood_round(A, B, 0.035, key, rng, 9, knots=0.05)
        for s in (-1, 1):
            c = np.array([x, y, z]) + side * s * 0.24
            lash(c, side, 0.036, 0.05, key, rng, 2)


def deck(i, key):
    e = CALLS[i]
    x, y, z, hx, hz, rot = e["a"][:6]
    posts = e["a"][6] if len(e["a"]) > 6 and e["a"][6] is not None else True
    floor = e["a"][7] if len(e["a"]) > 7 and e["a"][7] is not None else 0
    opts = e["a"][8] if len(e["a"]) > 8 and e["a"][8] else {}
    rng = np.random.default_rng(4000 + i)
    B = rot_y(rot)
    ax, az = B[:, 0], B[:, 2]
    c = np.array([x, y, z])
    th = 0.13
    n = max(3, round(hz / 0.25))
    pw = 2 * hz / n
    for k in range(n):
        o = -hz + pw * (k + 0.5)
        Bk = rot_y(rot + rng.normal(0, 0.004))
        m = beam(c + az * o + ax * rng.normal(0, 0.012) - UP * (th - rng.uniform(-0.004, 0.003)), [hx * rng.uniform(0.992, 1.012), th, pw * 0.485], Bk, rng, tile=1.15, bevel=0.016)
        put(key, "wood", m, g=rng.random(), b=0.0)
        # nails, two at each end
        for s in (-1, 1):
            for w in (-0.28, 0.28):
                nail(c + az * (o + w * pw) + ax * s * (hx - 0.18) + UP * 0.002, UP, key)
    for s in (-1, 1):
        m = beam(c + ax * s * (hx - 0.18) - UP * (th * 2 + 0.1), [0.11, 0.1, hz], B, rng, tile=1.15, long_axis=2)
        put(key, "wood", m, g=rng.random(), b=0.35)
    if posts:
        for sx in (-1, 1):
            for sz in (-1, 1):
                p = c + ax * sx * (hx - 0.2) + az * sz * (hz - 0.2)
                ph = y - th * 2 - floor
                m = beam([p[0], floor + ph / 2 - 0.1, p[2]], [0.12, ph / 2 + 0.1, 0.12], B, rng, tile=1.15, long_axis=1, bevel=0.02)
                put(key, "wood", m, g=rng.random(), b=0.2)
    if opts.get("rails"):
        for s in (-1, 1):
            r0 = c + az * s * (hz - 0.06)
            m = beam(r0 + UP * 0.56, [hx - 0.02, 0.045, 0.048], B, rng, tile=0.8, bevel=0.016)
            put(key, "wood", m, g=rng.random(), b=0.1)
            nb = max(3, round(hx / 0.42))
            for k in range(nb + 1):
                u = -hx + 0.1 + (2 * hx - 0.2) * k / nb
                m = beam(r0 + ax * u + UP * 0.27, [0.034, 0.275, 0.034], B, rng, tile=0.8, long_axis=1, bevel=0.010)
                put(key, "wood", m, g=rng.random(), b=0.1)
    for s in subs(i):
        if s["f"] == "ladder":
            ladder(s["a"], key, rng)


def nail(p, n, key, r=0.011):
    t = np.arange(6) / 6 * 2 * np.pi
    u = norm(np.cross(n, [0.9, 0.1, 0.3]))
    v = np.cross(n, u)
    P = np.vstack([p + n * 0.004, p + (np.cos(t)[:, None] * u + np.sin(t)[:, None] * v) * r])
    I = np.array([(0, 1 + k, 1 + (k + 1) % 6) for k in range(6)])
    if (face_normals(P, I) @ n).sum() < 0:
        I = I[:, ::-1].copy()
    N = norm(np.vstack([n, n * 0.7 + (P[1:] - p) / r * 0.7]))
    put(key, "metal", dict(p=P, n=N, i=I))


def log(a, key, rng, i):
    p0, p1, r = np.array(a[0:3]), np.array(a[3:6]), a[6]
    d = norm(p1 - p0)
    L = np.linalg.norm(p1 - p0)
    n = max(5, int(L / 0.22))
    t = np.linspace(-r * 0.55 / L, 1 + r * 0.55 / L, n)
    pts = p0 + (p1 - p0) * t[:, None]
    segs = 34
    th = np.linspace(0, 2 * np.pi, segs + 1)
    q = np.stack([np.tile(np.cos(th) * r * 2.2, (n, 1)), np.tile(t[:, None] * L * 0.5, (1, segs + 1)), np.tile(np.sin(th) * r * 2.2, (n, 1))], -1) + i
    sh = 1.02 + 0.035 * fbm(q, 3) + 0.03 * (ridged(q * [1.6, 0.7, 1.6], 2) - 0.4)
    sh = sh * np.interp(np.abs(t - 0.5), [0.42, 0.5 + r * 0.55 / L], [1.0, 1.0])[:, None]
    m = tube(pts, np.full(n, r), segs, tile=1.7, wraps=max(1, round(2 * np.pi * r / 1.7)), v0=rng.random(), shape=sh)
    put(key, "bark", m, g=np.clip(smooth(0.1, 0.9, m["n"][:, 1]) * 1.0, 0, 1))
    for e, s in ((0, -1), (-1, 1)):
        cut_end(pts[e], d * s, r * 1.0, key, rng, 34, bulge=0.02)
    # broken-off twigs
    for _ in range(int(L / 1.6)):
        u = rng.uniform(0.1, 0.9)
        an = rng.uniform(-1.2, 1.2)
        sd = norm(np.cross(d, UP))
        up = np.cross(sd, d)
        o = norm(up * np.cos(an) + sd * np.sin(an))
        b = p0 + (p1 - p0) * u + o * r * 0.85
        s = rng.uniform(0.05, 0.13)
        put(key, "bark", tube(np.array([b, b + o * s * 0.7, b + o * s * 1.4]), [r * 0.13, r * 0.11, r * 0.10], 8, tile=1.0, wraps=1))
        cut_end(b + o * s * 1.4, o, r * 0.10, key, rng, 8)


def stump(a, key, rng, i):
    x, z, gy, r, h = a
    ys = np.concatenate([[-0.25, 0.0, 0.10, 0.25], np.linspace(0.4, h - 0.05, max(3, int(h * 3))), [h]]) if h > 0.6 else np.linspace(-0.2, h, 6)
    segs = 56 if r > 2 else 40
    th = np.linspace(0, 2 * np.pi, segs + 1)
    pts = np.stack([np.full_like(ys, x), gy + ys, np.full_like(ys, z)], 1)
    F, U, W = frames(pts)
    dirs = np.cos(th)[None, :, None] * U[:, None] + np.sin(th)[None, :, None] * W[:, None]
    q = np.stack([dirs[..., 0] * r * 1.8, np.broadcast_to(ys[:, None] * 0.4, dirs.shape[:2]), dirs[..., 2] * r * 1.8], -1) + i * 1.9
    lob = np.zeros(dirs.shape[:2])
    ra = np.arange(5) / 5 * 2 * np.pi + rng.uniform(-0.3, 0.3, 5)
    for k in ra:
        lob += np.clip(dirs @ np.array([np.cos(k), 0, np.sin(k)]), 0, 1) ** 6
    rr = r * 1.005 + 0.035 * (ridged(q, 3) - 0.4) + 0.03 * fbm(q * 0.6, 2) + lob * (np.exp(-np.maximum(ys, 0) / (0.16 * h + 0.12)) * 0.22 * r)[:, None]
    m = tube(pts, rr, segs, tile=1.8, wraps=max(1, round(2 * np.pi * r / 1.8)), v0=rng.random())
    put(key, "bark", m, g=smooth(h * 0.8, 0.0, m["p"][:, 1] - gy))
    top = m["p"][(len(ys) - 1) * (segs + 1):(len(ys) - 1) * (segs + 1) + segs]
    c = np.array([x, gy + h, z])
    rings, uvs = [], []
    for f in (0.0, 0.25, 0.5, 0.75, 0.92, 1.0):
        q = top if f == 1 else c + (top - c) * f
        q = q.copy() if f > 0 else c[None].copy()
        if 0 < f < 1:
            q[:, 1] += 0.012 * fbm(q * 2.5, 2)
        rings.append(q)
        uvs.append((q - c)[:, [0, 2]] / r)
    P, I = rings_mesh(rings)
    if (face_normals(P, I)[:, 1]).sum() < 0:
        I = I[:, ::-1].copy()
    put(key, "cut", dict(p=P, n=smooth_normals(P, I), uv=np.concatenate(uvs), uv2=np.tile([rng.random(), r], (len(P), 1)), i=I), g=rng.random())
    for k in ra:
        o = np.array([np.cos(k), 0, np.sin(k)])
        b = np.array([x, gy, z])
        pth = bezier(b + o * r * 0.75 + [0, 0.24 * min(h, 1.2), 0], b + o * r * 1.1 + [0, 0.10, 0], b + o * (r + 0.35) + [0, 0.02, 0], b + o * (r + 0.85) - [0, 0.20, 0], 8)
        put(key, "bark", tube(pth, np.linspace(r * 0.20, 0.03, 8), 12, tile=1.2, wraps=1, v0=rng.random()), g=0.7)


def lookout(a, key, rng):
    """The lookout tower: poles, lashed with rope, under a red cap."""
    x, z, gy, rot = a
    B = rot_y(rot)
    ax, az = B[:, 0], B[:, 2]
    at = lambda u, v, y: np.array([x, 0, z]) + ax * u + az * v + UP * y
    H, foot, topH = 6.2, 1.35, 1.05
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for u, v in legs:
        wood_round(at(u * foot, v * foot, gy - 0.3), at(u * topH, v * topH, gy + H + 1.9), 0.15, key, rng, 16, tile=1.1, taper=0.94, knots=0.05)
    k = lambda y: foot + (topH - foot) * ((y - gy) / (H + 1.9))
    for i in range(4):
        (u0, v0), (u1, v1) = legs[i], legs[(i + 1) % 4]
        for ry in (gy + 2.2, gy + 4.4):
            p, q = at(u0 * k(ry), v0 * k(ry), ry), at(u1 * k(ry), v1 * k(ry), ry)
            d = norm(q - p)
            wood_round(p - d * 0.22, q + d * 0.22, 0.07, key, rng, 10, knots=0.05)
            lash(p, norm(at(u0 * topH, v0 * topH, gy + H + 1.9) - at(u0 * foot, v0 * foot, gy)), 0.155, 0.16, key, rng, 5)
        if i in (1, 3):
            for ya, yb in ((gy + 0.2, gy + 2.2), (gy + 2.2, gy + 4.4), (gy + 4.4, gy + H - 0.2)):
                wood_round(at(u0 * k(ya), v0 * k(ya), ya), at(u1 * k(yb), v1 * k(yb), yb), 0.06, key, rng, 9, knots=0.05)
                wood_round(at(u1 * k(ya), v1 * k(ya), ya), at(u0 * k(yb), v0 * k(yb), yb), 0.06, key, rng, 9, knots=0.05)
    ph, th = 1.3, 0.13
    for i in range(6):
        o = -ph + (2 * ph / 6) * (i + 0.5)
        put(key, "wood", beam(at(0, o, gy + H - th + rng.uniform(-0.003, 0.003)), [ph * rng.uniform(0.995, 1.01), th, ph / 6 * 0.965], B, rng, tile=1.15, bevel=0.016), g=rng.random())
    for u, v, du, dv in ((0, -1, 1, 0), (1, 0, 0, 1), (0, 1, 1, 0)):
        c = at(u * (ph - 0.06), v * (ph - 0.06), gy + H + 0.58)
        L = ph - 0.05
        Bq = B if du else rot_y(rot + np.pi / 2)
        put(key, "wood", beam(c, [L, 0.045, 0.045], Bq, rng, tile=0.8, bevel=0.014), g=rng.random())
        for i in range(6):
            w = -L + 2 * L * i / 5
            put(key, "wood", beam(at(u * (ph - 0.06) + du * w, v * (ph - 0.06) + dv * w, gy + H + 0.29), [0.034, 0.29, 0.034], B, rng, tile=0.8, long_axis=1, bevel=0.010), g=rng.random())
    ry = gy + H + 1.95
    cap(x, ry, z, 1.95, 0.8, 0.12, 1.0, key, rng)


# ------------------------------------------------------ crystals and plants
def crystal(a, key, rng):
    x, y, z, h, w, rx, ry, rz, tint = a[:9]
    B = rot_euler(rx, ry, rz)
    b = np.array([x, y, z])
    # quartz: six flat sides, uneven, round the square collision; a slanted tip
    an = np.arange(6) / 6 * 2 * np.pi + np.pi / 6
    rr = w * np.array([1.18, 1.06, 1.16, 1.20, 1.05, 1.15]) * rng.uniform(0.97, 1.03, 6)
    ring = np.stack([np.cos(an) * rr, np.zeros(6), np.sin(an) * rr], 1)
    tip = np.array([rng.normal(0, 0.18) * w, h + w * rng.uniform(1.9, 2.5), rng.normal(0, 0.18) * w])
    sh = h + rng.uniform(-0.45, 0.25, 6) * w
    P, N, UV, C, I = [], [], [], [], []

    def quad(v):
        v = np.array(v)
        nn = norm(np.cross(v[1] - v[0], v[2] - v[0]))
        if nn @ (v.mean(0) - [0, v.mean(0)[1], 0]) < 0:
            nn = -nn
            v = v[::-1]
        k = len(P)
        for q in v:
            P.append(q)
            N.append(nn)
            UV.append((0, q[1]))
        I.extend([(k, k + 1, k + 2)] + ([(k, k + 2, k + 3)] if len(v) == 4 else []))

    for k in range(6):
        k2 = (k + 1) % 6
        p, q = ring[k], ring[k2]
        quad([p, q, [q[0] * 0.96, sh[k2], q[2] * 0.96], [p[0] * 0.96, sh[k], p[2] * 0.96]])
        quad([[p[0] * 0.96, sh[k], p[2] * 0.96], [q[0] * 0.96, sh[k2], q[2] * 0.96], tip])
    P, N = np.array(P) @ B.T + b, np.array(N) @ B.T
    put(key, "crystal", dict(p=P, n=N, uv=np.array(UV, np.float64), uv2=np.tile([float(tint), w], (len(P), 1)), i=np.array(I)), g=rng.random(), b=np.clip(np.array(UV)[:, 1] / h, 0, 1))


def big_leaf(b, d, up, L, w, key, sp, bend=0.35, rows=9, cols=4, cup=0.25):
    """A leaf or petal as a curved sheet, from b outwards along d."""
    d, up = norm(np.asarray(d, np.float64)), norm(np.asarray(up, np.float64))
    side = norm(np.cross(d, up))
    up = np.cross(side, d)
    t = np.linspace(0, 1, rows)
    wid = w * np.sin(np.clip(t * 0.94 + 0.05, 0, 1) ** 0.75 * np.pi) ** 0.75
    s = np.linspace(-1, 1, cols * 2 + 1)
    P, UV = [], []
    for k in range(rows):
        for u in s:
            P.append(b + d * L * (t[k] - 0.10 * bend * t[k] ** 2) + side * u * wid[k] + up * (cup * abs(u) ** 1.7 * wid[k] - bend * L * t[k] ** 2 * 0.5 + 0.012 * L * np.sin(u * 5 + t[k] * 9)))
            UV.append((u * 0.5 + 0.5, t[k]))
    n = len(s)
    a = (np.arange(rows - 1)[:, None] * n + np.arange(n - 1)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + 1, a + n + 1], 1), np.stack([a, a + n + 1, a + n], 1)])
    P = np.array(P)
    if (face_normals(P, I) @ up).sum() < 0:
        I = I[:, ::-1].copy()
    put(key, "petal", dict(p=P, n=smooth_normals(P, I), uv=np.array(UV), uv2=np.tile([sp, L], (len(P), 1)), i=I), g=hash((round(b[0], 2), sp)) % 97 / 97, b=np.repeat(t, n))


def giant_flower(a, key, rng):
    x, z, gy, h, petal, rot = a
    sp = 0.0 if petal[0] > 0.9 and petal[1] < 0.5 else (1.0 if petal[2] > petal[0] + 0.1 else 2.0)
    top = np.array([x + np.cos(rot) * 0.35, gy + h, z + np.sin(rot) * 0.35])
    mid = np.array([x + np.cos(rot) * 0.05, gy + h * 0.5, z + np.sin(rot) * 0.05])
    b = np.array([x, gy - 0.25, z])
    t = np.linspace(0, 1, 16)
    pts = np.array([b + (mid - b) * min(q * 2, 1) + (top - mid) * max(q * 2 - 1, 0) for q in t])
    m = tube(pts, np.interp(t, [0, 0.5, 1], [0.145, 0.125, 0.115]), 14, tile=0.6, wraps=2)
    m.pop("t")
    m["uv2"] = np.tile([4.0, 0.13], (len(m["p"]), 1))
    put(key, "petal", m, g=0.5, b=np.clip((m["p"][:, 1] - gy) / h, 0, 1))
    for s in (-1, 1):
        la = rot + s * 1.7
        o = np.array([np.cos(la), 0, np.sin(la)])
        c = np.array([x, gy + h * (0.3 if s > 0 else 0.45), z])
        big_leaf(c + o * 0.08, o + [0, 0.35, 0], UP, 1.15, 0.27, key, 3.0, bend=0.5, rows=12)
    for i in range(8):
        an = (i / 8) * 2 * np.pi + rot
        o = np.array([np.cos(an), 0, np.sin(an)])
        for ring in (0, 1):
            a2 = an + ring * np.pi / 8
            o = np.array([np.cos(a2), 0, np.sin(a2)])
            big_leaf(top + o * 0.30 + [0, 0.045 + 0.035 * ring, 0], o + [0, 0.10 - 0.10 * ring, 0], UP, 1.06 + 0.03 * ring, 0.31, key, sp, bend=0.10 + 0.06 * ring, rows=10, cup=0.10)
    # the middle (bouncy): hundreds of tiny florets, drawn in its material
    D, I = icosphere(4)
    q = D * [0.505, 0.20, 0.505]
    keep = D[I].mean(1)[:, 1] > -0.5
    P = q + top + [0, 0.08, 0]
    put(key, "petal", dict(p=P, n=smooth_normals(P, I), uv=np.stack([D[:, 0], D[:, 2]], 1), uv2=np.tile([5.0, 0.5], (len(P), 1)), i=I[keep]), g=sp / 3, b=1.0)


# ==================================================================== build
def build():
    global LEAF
    if NEW:
        import new_things
        new_things.load(sys.modules[__name__], NEW)
    regs = 0
    n_leaf = 0
    fars = -1
    for i, e in enumerate(CALLS):
        f, a, solid = e["f"], e["a"], e["solid"]
        rng = np.random.default_rng(5000 + i)
        if f == "island":
            if solid:
                island(a[0], a[1], a[2], a[3], a[4], regs, "s%d" % regs)
                regs += 1
            else:
                fars += 1
                island(a[0], a[1], a[2], a[3], a[4], -1, "f%d" % fars, True)
            continue
        key = ("f%d" % fars) if not solid else None
        LEAF = {"pink": "leafp", "gold": "leafg", "teal": "leaft"}.get(e.get("pal"), "leaf")
        if NEW and new_things.make(i, key, rng):
            continue
        if f == "hangingRoot":
            if not solid:
                hanging_root(a, key, rng)
            else:
                hanging_root(a, place(a[0], a[2]), rng)
        elif f == "tree":
            n_leaf += tree(i, OBJ[e["s"][0]], not solid)
        elif f == "mushroom":
            mushroom(i, OBJ[e["s"][0]], not solid)
        elif f == "boulder":
            boulder(i, OBJ[e["s"][0]])
        elif f == "deck":
            deck(i, OBJ[e["s"][0]])
        elif f == "shelfSteps":
            cx, cz, gy, out, r, steps = a
            for k, (h, an) in enumerate(steps):
                bracket(cx + np.cos(an) * out, gy + h, cz + np.sin(an) * out, r, cx, cz, OBJ[e["s"][0] + 168 * k], rng)
        elif f == "log":
            log(a, place(a[0], a[2]), rng, i)
        elif f == "stump":
            stump(a, place(a[0], a[1]), rng, i)
        elif f == "lookoutTower":
            here = place(a[0], a[1])
            lookout(a, here, rng)
            for s in subs(i):
                if s["f"] == "ladder":
                    ladder(s["a"], here, rng)
        elif f == "flatStone":
            flagstone(a, place(a[0], a[2]), rng)
        elif f == "crystalPiece":
            crystal(a, place(a[0], a[2]), rng)
        elif f == "giantFlower":
            giant_flower(a, place(a[0], a[1]), rng)
        elif f == "tinyShroom":
            x, y, z, s, colr, glow = a
            if glow:
                tint = 0.0 if colr[0] > 0.9 else 1.0
                tiny(x, y, z, s, True, tint, place(x, z), rng)
            else:
                tiny(x, y, z, s * 1.1, False, 1.0 if colr[1] < 0.2 else 0.0, place(x, z), rng)
        elif f == "lantern":
            x, z, gy, s, tint = a
            tiny(x, gy, z, s * 1.5, True, 1.0 if tint else 0.0, place(x, z), rng, 0.2)
    flush_gills()
    # the practice block: squared timbers stacked crosswise
    rng = np.random.default_rng(77)
    B = rot_y(0.35)
    for lay in range(0 if NEW else 6):
        cross = lay % 2
        Bk = B if not cross else rot_y(0.35 + np.pi / 2)
        for k in range(5):
            o = (-1.05 + 0.42 * (k + 0.5))
            m = beam(np.array([6.2, 0.2 + 0.4 * lay, 12.2]) + Bk[:, 2] * o, [1.05 * rng.uniform(0.985, 1.004), 0.199, 0.207], Bk, rng, tile=1.15, bevel=0.02)
            put("s0", "wood", m, g=rng.random(), b=0.1)
    pond_things()
    plants()
    fish = os.path.join(os.path.dirname(OUT), "../fish/fish.npz")
    if os.path.exists(fish):
        q = np.load(fish)
        put("q1", "fish", dict(p=q["p"], n=q["n"], t=q["t"], uv=q["uv"], i=q["i"]))
    say("built:", len(parts), "meshes,", n_leaf, "leafy branches")


def pond_things():
    """Stones round the water, lily pads, reeds and cattails."""
    rng = np.random.default_rng(91)
    x, z = POND[0], POND[1]
    wl = np.sqrt(BOWL_R ** 2 - (BOWL_H - WATER_Y) ** 2)
    if NEW:
        pool_bed("s0")
    ring = lambda a, k: (x + np.sign(np.cos(a)) * BOWL_L * min(1, abs(np.cos(a)) * 1.6) + np.cos(a) * (wl + k), z + np.sin(a) * (wl + k))
    a = 0.0
    while a < 2 * np.pi:
        r = 0.10 + 0.26 * rng.random() ** 1.6
        px, pz = ring(a, rng.uniform(-0.05, 0.28))
        # (the new map: they're the normal map's own, see new_things)
        if not NEW and not (1.55 < a < 2.9 and rng.random() < 0.6):
            gy = float(ground_y(np.array([px]), np.array([pz]), 0)[0])
            stone_bit(px, gy + r * 0.18, pz, r, "s0", rng, 0.62, 2, moss=0.8)
        a += (r * 1.5 + rng.uniform(0.0, 0.16)) / (wl + 0.4)
    for _ in range(90):
        an, k = rng.uniform(0, 2 * np.pi), rng.uniform(-1.9, 0.5)
        if NEW:
            # (down on the sand, of the stream too)
            k = -wl + np.sqrt(rng.random()) * wl * 0.62
        px, pz = ring(an, k)
        if NEW and _ % 2:
            q = STREAM[rng.integers(0, len(STREAM))]
            px, pz = q[0] + rng.uniform(-0.5, 0.5), q[1] + rng.uniform(-0.5, 0.5)
        r = 0.02 + 0.06 * rng.random() ** 2
        gy = float(ground_y(np.array([px]), np.array([pz]), 0)[0])
        if NEW:
            gy = float(pond_y(np.array([px]), np.array([pz]))[0])
            if gy > -0.05:
                continue
        stone_bit(px, gy + r * 0.25, pz, r, "s0", rng, 0.7, 1, moss=0.2)
    # lily pads: notched discs lying on the water, two with a flower
    pads = []
    for k in range(400):
        an, d = rng.uniform(0, 2 * np.pi), np.sqrt(rng.random()) * 0.80
        if NEW:
            # (near the sides, out of your way when you swim)
            d = rng.uniform(0.74, 0.90)
        px, pz = x + np.cos(an) * d * (wl + BOWL_L), z + np.sin(an) * d * wl
        r = rng.uniform(0.13, 0.25)
        if any(np.hypot(px - q[0], pz - q[1]) < r + q[2] + 0.02 for q in pads) or np.hypot(px - x + 0.3, pz - z) < 0.75:
            continue
        pads.append((px, pz, r))
        if len(pads) >= 13:
            break
    for k, (px, pz, r) in enumerate(pads):
        cutw = 0.16
        t = np.linspace(cutw, 2 * np.pi - cutw, 25)
        t0 = rng.uniform(0, 6.28)
        rings, uvs = [np.array([[px, WATER_Y + 0.012, pz]])], [np.array([[0.5, 0.5]])]
        P, UV, C = [np.array([px, WATER_Y + 0.010, pz])], [(0.0, 0.0)], [0]
        for f, dy in ((0.35, 0.011), (0.7, 0.012), (0.93, 0.013), (1.0, 0.024)):
            for q in t:
                w = r * f * (1 + 0.03 * np.sin(q * 5 + k))
                P.append(np.array([px + np.cos(q + t0) * w, WATER_Y + dy + 0.003 * np.sin(q * 3 + k), pz + np.sin(q + t0) * w]))
                UV.append((np.cos(q) * f, np.sin(q) * f))
        n = len(t)
        I = [(0, 1 + j + 1, 1 + j) for j in range(n - 1)]
        for g in range(3):
            b0, b1 = 1 + g * n, 1 + (g + 1) * n
            I += [(b0 + j, b0 + j + 1, b1 + j + 1) for j in range(n - 1)] + [(b0 + j, b1 + j + 1, b1 + j) for j in range(n - 1)]
        P, I = np.array(P), np.array(I)
        if face_normals(P, I)[:, 1].sum() < 0:
            I = I[:, ::-1].copy()
        put("s0", "petal", dict(p=P, n=smooth_normals(P, I), uv=np.array(UV), uv2=np.tile([6.0, r], (len(P), 1)), i=I), g=rng.random(), b=0.0, a=1.0)
        if k in (1, 6, 10):
            c = np.array([px + 0.02, WATER_Y + 0.03, pz])
            for lay, (m, L, lift) in enumerate(((9, 0.13, 0.35), (8, 0.115, 0.85), (6, 0.09, 1.7))):
                for j in range(m):
                    an = j / m * 2 * np.pi + lay * 0.4
                    o = np.array([np.cos(an), 0, np.sin(an)])
                    big_leaf(c + o * 0.012 + UP * 0.01 * lay, o + UP * lift, UP - o * lift * 0.5, L, 0.030, "s0", 7.0, bend=-0.25, rows=6, cols=2, cup=0.5)
            tiny_dome(c + UP * 0.035, 0.022, "s0")
    # reeds and cattails along one side
    for k in range(46):
        an = 2.2 + rng.normal(0, 0.55)
        px, pz = ring(an, rng.uniform(-0.45, 0.22))
        if NEW:
            # (on the bank, behind the stones, in two clumps)
            while True:
                q, u, w = ([-15.35, -7.05] if k % 9 < 5 else [-12.75, -4.6]), rng.uniform(0, 6.283), 0.95 * np.sqrt(rng.random())
                px, pz = q[0] + np.cos(u) * w, q[1] + np.sin(u) * w
                if 0.30 < float(pool_dry(np.array([px]), np.array([pz]))[0]) < 1.0:
                    break
        gy = float(ground_y(np.array([px]), np.array([pz]), 0)[0])
        h = rng.uniform(0.75, 1.45)
        ln = norm(np.array([rng.normal(0, 0.16), 1.0, rng.normal(0, 0.16)]))
        for q in range(3):
            aa = rng.uniform(0, 6.28)
            f = norm(np.array([np.cos(aa), 0.0, np.sin(aa)]))
            up = norm(ln + f * rng.uniform(-0.12, 0.12))
            f = norm(f - up * (f @ up))
            put("s0", "plant", card(np.array([px, gy - 0.05, pz]) + f * 0.02, up, f, 0.050 * h, h * rng.uniform(0.85, 1.1), PL["blade%d" % rng.integers(0, 3)], (0.8, rng.random(), 0.0, 1.0), (rng.random(), 0.5), bend=rng.uniform(0.05, 0.35), rows=4))
        if k % 3 == 0:
            top = np.array([px, gy, pz]) + ln * h * 1.12
            t = np.linspace(0, 1, 5)[:, None]
            stalk = tube(np.array([px, gy - 0.05, pz]) * (1 - t) + top * t, 0.006, 5, tile=0.5, wraps=1)
            stalk["uv"][:] = [(PL["dleaf0"][0] + PL["dleaf0"][2]) / 2, PL["dleaf0"][3] - 0.02]
            c = np.zeros((len(stalk["p"]), 4))
            c[:, 0], c[:, 1] = 0.9, 0.5
            c[:, 2] = np.clip((stalk["p"][:, 1] - gy) / h, 0, 1)
            stalk["c"] = c
            stalk["uv2"] = np.tile([rng.random(), 0.5], (len(c), 1))
            put("s0", "plant", stalk)
            q0 = top - ln * 0.24
            hd = tube(np.array([q0, q0 + ln * 0.015, q0 + ln * 0.08, q0 + ln * 0.15, q0 + ln * 0.165]), [0.004, 0.017, 0.019, 0.017, 0.004], 10, tile=0.1, wraps=1)
            hd.pop("t")
            hd["uv2"] = np.tile([8.0, 0.02], (len(hd["p"]), 1))
            put("s0", "petal", hd, g=0.5, b=1.0)


def frond(L, w, rect, an, lift, key, rng, hue):
    """One fern frond: up and out from the middle, drooping at its end."""
    rows = 8
    o = np.array([np.cos(an), 0.0, np.sin(an)])
    side = np.array([-o[2], 0.0, o[0]])
    a = lift
    p = o * 0.015
    pts, ups = [p], []
    for k in range(rows):
        d = o * np.cos(a) + UP * np.sin(a)
        ups.append(d)
        p = p + d * L / rows
        pts.append(p)
        a -= (1.25 + 0.35 * rng.random()) * lift / rows * (0.6 + 1.1 * k / rows)
    ups.append(ups[-1])
    x0, y0, x1, y1 = rect
    P, UV, C, N, T = [], [], [], [], []
    for k in range(rows + 1):
        t = k / rows
        n = norm(np.cross(ups[k], side) * (1 if np.cross(ups[k], side)[1] > 0 else -1))
        for sg in (-1, 0, 1):
            q = pts[k] + side * sg * w * 0.5 - n * (0.10 * w * abs(sg))
            P.append(q)
            UV.append((x0 + (x1 - x0) * (sg * 0.5 + 0.5), y1 + (y0 - y1) * t))
            C.append((0.35 + 0.65 * min(1, t * 2.5), hue, t, 0))
            N.append(norm(n + side * sg * 0.35))
            T.append(np.append(side, 1.0))
    I = []
    for k in range(rows):
        b = k * 3
        for j in (0, 1):
            I += [(b + j, b + j + 1, b + j + 4), (b + j, b + j + 4, b + j + 3)]
    N, T = np.array(N), np.array(T)
    T[:, :3] = norm(T[:, :3] - N * (T[:, :3] * N).sum(1, keepdims=True))
    B = np.cross(N, T[:, :3])
    U2 = np.repeat(np.array(ups), 3, 0)
    T[:, 3] = np.where((B * U2).sum(1) < 0, -1.0, 1.0)
    put(key, "plant", dict(p=np.array(P), n=N, t=T, uv=np.array(UV), uv2=np.tile([rng.random(), rng.random()], (len(P), 1)), c=np.array(C, np.float64), i=np.array(I)))


def plants():
    """One of each small plant, standing at the middle (the game puts them
    everywhere): p1 long grass, p2 clover, p3 fern, p4 dandelion, p5 pink
    flowers, p6 a fallen leaf."""
    rng = np.random.default_rng(404)
    o = lambda a: np.array([np.cos(a), 0.0, np.sin(a)])
    for k in range(11):
        a = rng.uniform(0, 6.28)
        up = norm(UP + o(a) * rng.uniform(0.05, 0.38))
        f = norm(o(a + rng.uniform(-0.8, 0.8)))
        f = norm(f - up * (f @ up))
        h = rng.uniform(0.28, 0.55)
        put("p1", "plant", card(o(a) * rng.uniform(0, 0.05), up, f, h * 0.075, h, PL["blade%d" % (k % 3)], (0.75, rng.random(), 0.0, 1.0), (rng.random(), rng.random()), n=norm(f + UP * 0.8), bend=-rng.uniform(0.15, 0.55), rows=4))
    for k in range(3):
        a = k * 2.1 + rng.uniform(-0.4, 0.4)
        up = norm(UP + o(a) * rng.uniform(0.10, 0.25))
        for q in (0, 1.5708):
            f = norm(o(a + q))
            f = norm(f - up * (f @ up))
            h = 0.62 + 0.08 * k
            put("p1", "plant", card(o(a) * 0.01, up, f, h * 0.17, h, PL["seed%d" % (k % 2)], (0.95, 0.9, 0.0, 1.0), (k * 0.3, 0.5), n=norm(f + UP), bend=-0.12, rows=4))
    for k in range(9):
        a = k * 2.4
        r = 0.018 + 0.095 * np.sqrt(k / 9)
        c = o(a) * r + UP * rng.uniform(0.030, 0.075)
        up = norm(o(a + rng.uniform(-0.8, 0.8)) + UP * rng.uniform(-0.15, 0.25))
        n = norm(UP - up * (up @ UP))
        s = rng.uniform(0.045, 0.068)
        put("p2", "plant", card(c - up * s * 0.5, up, n, s, s, PL["clover%d" % (k % 3)], (0.9, rng.random(), 0.35, 0.6), (rng.random(), rng.random()), n=norm(n + o(a) * 0.3), bend=0.1))
    for k in range(13):
        L = rng.uniform(0.40, 0.72)
        frond(L, L * 0.215, PL["fern%d" % (k % 3)], k * 2.4 + rng.uniform(-0.2, 0.2), rng.uniform(0.85, 1.40), "p3", rng, rng.random())
    for k in range(7):
        a = k * 0.9 + rng.uniform(-0.2, 0.2)
        up = norm(o(a) + UP * rng.uniform(0.12, 0.45))
        f = norm(UP - up * (up @ UP))
        h = rng.uniform(0.10, 0.17)
        put("p4", "plant", card(o(a) * 0.006 + UP * 0.006, up, f, h * 0.24, h, PL["dleaf%d" % (k % 2)], (0.8, rng.random(), 0.0, 0.35), (rng.random(), 0.3), n=norm(f + o(a) * 0.2), bend=0.35, rows=3))
    for k in range(2):
        a = k * 2.7 + 0.4
        top = o(a) * 0.035 + UP * (0.13 + 0.05 * k)
        t = np.linspace(0, 1, 5)[:, None]
        st = tube(o(a) * 0.004 * (1 - t) + top * t, 0.0021, 4, tile=0.5, wraps=1)
        st["uv"][:] = [PL["dleaf0"][0] * 0.5 + PL["dleaf0"][2] * 0.5, PL["dleaf0"][3] - 0.03]
        cc = np.zeros((len(st["p"]), 4))
        cc[:, 0], cc[:, 1], cc[:, 2] = 0.9, 0.9, np.clip(st["p"][:, 1] / 0.2, 0, 1)
        st["c"] = cc
        st["uv2"] = np.tile([0.4 * k, 0.4], (len(cc), 1))
        put("p4", "plant", st)
        up = norm(o(a + 1) + UP * 0.1)
        n = norm(UP - up * (up @ UP) + o(a) * 0.3)
        n = norm(n - up * (n @ up))
        put("p4", "plant", card(top - up * 0.0225, up, n, 0.045, 0.045, PL["yellow%d" % k], (1.0, 0.5, 0.7, 0.8), (0.4 * k, 0.4), n=norm(n + UP * 0.5), bend=0.15))
    for k in range(4):
        a = k * 1.6 + rng.uniform(-0.3, 0.3)
        h = rng.uniform(0.09, 0.16)
        top = o(a) * h * 0.55 + UP * h
        for j in range(4):
            t = (j + 0.6) / 4.2
            b = top * t
            for sg in (-1, 1):
                d = norm(np.cross(o(a), UP) * sg + UP * 0.25 + o(a) * rng.uniform(-0.2, 0.4))
                n = norm(UP - d * (d @ UP))
                s = rng.uniform(0.030, 0.046)
                put("p5", "plant", card(b, d, n, s * 0.62, s, PL["leaf%d" % (j % 2)], (0.55 + 0.4 * t, rng.random(), 0.3 * t, 0.7 * t), (rng.random(), 0.4), n=norm(n + d * 0.3), bend=0.2))
        up = norm(o(a + 1.3) + UP * 0.2)
        n = norm(UP + o(a) * 0.5)
        n = norm(n - up * (n @ up))
        s = 0.040 if k % 2 == 0 else 0.032
        put("p5", "plant", card(top + UP * 0.008 - up * s * 0.5, up, n, s, s, PL["pink%d" % (k % 2)], (1.0, 0.5, 0.7, 0.8), (rng.random(), 0.4), n=n, bend=-0.10))
    put("p6", "plant", card(np.array([0, 0.002, -0.045]), np.array([0, 0.0, 1.0]), UP, 0.055, 0.09, PL["leaf0"], (0.9, 0.5, 0.0, 0.0), (0.5, 0.5), n=UP, bend=-0.10, rows=3))


def tiny_dome(c, r, key):
    D, I = icosphere(1)
    P = c + D * r
    put(key, "petal", dict(p=P, n=D.copy(), uv=np.stack([D[:, 0], D[:, 2]], 1), uv2=np.tile([5.0, r], (len(P), 1)), i=I.copy()), g=0.9, b=1.0)


# ------------------------------------------- how much sky every point sees
_RT = None


def _seen(job):
    """How much sky each point of one mesh sees (0 none, 1 all of its side)."""
    p, N, rays, seed = job
    k = np.arange(rays)
    u = (k + 0.5) / rays
    ph = k * 2.399963
    # directions spread over a half ball, more of them near the middle
    base = np.stack([np.sqrt(u) * np.cos(ph), np.sqrt(u) * np.sin(ph), np.sqrt(1 - u)], 1)
    rng = np.random.default_rng(seed)
    Cc = np.array([c for c, r, o in CANOPY])
    Cr = np.array([r for c, r, o in CANOPY]) * 0.93
    # (only the leaves that could be in the way)
    near = np.linalg.norm(Cc[:, None] - np.array([p.min(0), p.max(0), (p.min(0) + p.max(0)) / 2])[None], axis=2).min(1) < 60 + np.linalg.norm(p.max(0) - p.min(0)) / 2
    Cc, Cr = Cc[near], Cr[near]
    up = np.where(np.abs(N[:, 1:2]) < 0.9, UP, np.array([1.0, 0, 0]))
    U = norm(np.cross(up, N))
    W = np.cross(N, U)
    a = rng.uniform(0, 6.28, len(p))
    U2 = U * np.cos(a)[:, None] + W * np.sin(a)[:, None]
    W2 = W * np.cos(a)[:, None] - U * np.sin(a)[:, None]
    V = np.zeros(len(p))
    for b in base:
        d = U2 * b[0] + W2 * b[1] + N * b[2]
        o = p + N * 0.02 + d * 0.01
        free = ~_RT.intersects_any(o, d)
        s = free.astype(np.float64)
        # through leaves only some of it gets by
        if free.any() and len(Cc):
            oo, dv = o[free], d[free]
            tr = np.ones(len(oo))
            for c, r in zip(Cc, Cr):
                q, dq = (oo - c) / r, dv / r
                Bq = (q * dq).sum(1)
                Cq = (q * q).sum(1) - 1
                ok = np.where((Bq < 0) | (Cq < 0))[0]
                if len(ok) == 0:
                    continue
                Bq, Cq = Bq[ok], Cq[ok]
                A = (dq[ok] ** 2).sum(1)
                D = Bq * Bq - A * Cq
                sq = np.sqrt(np.maximum(D, 0))
                t1 = (-Bq + sq) / A
                t0 = np.maximum((-Bq - sq) / A, 0)
                tr[ok] *= np.where((D > 0) & (t1 > 0), np.exp(-0.75 * np.maximum(t1 - t0, 0)), 1.0)
            s[free] = 0.10 + 0.90 * tr
        V += s
    return V / rays


def sky_seen(meshes, rays):
    global _RT
    import multiprocessing as mp
    import trimesh
    solid = [m for n, m in meshes.items() if n.split("_")[1] [:4] not in ("leaf", "plan", "meta", "rope", "fish")]
    P = np.concatenate([m["p"] for m in solid])
    off = np.cumsum([0] + [len(m["p"]) for m in solid])[:-1]
    I = np.concatenate([m["i"].astype(np.int64) + o for m, o in zip(solid, off)])
    say("shade: %d points, %d triangles" % (len(P), len(I)))
    _RT = trimesh.ray.ray_pyembree.RayMeshIntersector(trimesh.Trimesh(P, I, process=False, validate=False))
    _RT.intersects_any(np.zeros((1, 3)), np.array([[0, 1.0, 0]]))
    # (leaves and small plants have theirs already)
    names = [n for n in meshes if n.split("_")[1] [:4] not in ("leaf", "meta", "plan", "fish")]
    jobs, where = [], []
    for name in names:
        m = meshes[name]
        for s in range(0, len(m["p"]), 6000):
            jobs.append((m["p"][s:s + 6000].astype(np.float64), norm(m["n"][s:s + 6000].astype(np.float64)), rays, len(jobs)))
            where.append((name, s))
    with mp.get_context("fork").Pool(4) as pool:
        for (name, s), V in zip(where, pool.imap(_seen, jobs, chunksize=4)):
            meshes[name]["c"][s:s + len(V), 0] = V.astype(np.float32)


def main():
    build()
    meshes = {n: s.done() for n, s in parts.items()}
    tris = {}
    for n, m in meshes.items():
        tris[n.split("_")[1]] = tris.get(n.split("_")[1], 0) + len(m["i"])
    say("triangles:", sum(tris.values()), tris)
    sky_seen(meshes, 12 if FAST else 40)
    say("shade done")
    size = write(OUT, meshes)
    say("wrote %.1f MB" % (size / 1e6))


if __name__ == "__main__":
    main()
