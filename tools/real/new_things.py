"""REAL SCRAMBLE (SteamVR copy): the new map's own things (tools/map2/props.mjs)
made real: the mushroom house, the great blossom tree, the Shroomship, bridges,
the slide, the hollow log, the geode, lamps, signs, the campfire. Used by
make_map.py --new <work dir of tools/map2/run.sh>.

What's round or grown is made anew; what's built of boards keeps every board
the normal map has, in real wood.
"""
import json
import os

import numpy as np

from meshlib import *  # noqa: F401,F403

M = None  # make_map
BARK, PLANK, STONE, CAP, STEM, SAND, LEAVES, GRASS, NONE = 2, 4, 5, 8, 9, 7, 1, 0, 15
UP = np.array([0.0, 1.0, 0.0])
VIOLET, RED, TAN = 2.0, 1.0, 0.0


def load(mod, raw):
    global M, SOLID, COLS, CLS, GLOW, GCOL
    M = mod
    h = {q["name"]: q for q in json.load(open(os.path.join(raw, "raw.json")))}
    b = open(os.path.join(raw, "raw.bin"), "rb").read()

    def arr(name, k):
        q = h[name]
        return np.frombuffer(b, np.float32, q["n"] * 3, q["off"] + k * q["n"] * 12).reshape(-1, 3, 3).astype(np.float64)
    # (Godot's way round there, the other way here)
    SOLID, COLS = arr("solid", 0)[:, [0, 2, 1]], arr("solid", 2).mean(1)
    GLOW, GCOL = arr("glow", 0)[:, [0, 2, 1]], arr("glow", 2).mean(1)
    CLS = np.fromfile(os.path.join(raw, "raw_cls.bin"), np.uint8)


def own(i):
    """The triangles call i made itself (not the calls inside it)."""
    e = M.CALLS[i]
    s0, n = e["s"][0] // 3, e["s"][1] // 3
    k = np.ones(n, bool)
    for s in M.subs(i):
        a, c = s["s"]
        k[a // 3 - s0:(a + c) // 3 - s0] = False
    return s0 + np.where(k)[0]


def pieces(T, weld=2e-3):
    """Which triangles hang together (a board, a stone...)."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    if len(T) == 0:
        return []
    _, v = np.unique(np.round(T.reshape(-1, 3) / weld).astype(np.int64), axis=0, return_inverse=True)
    v = v.reshape(-1, 3)
    n = v.max() + 1
    g = coo_matrix((np.ones(len(v) * 2), (np.r_[v[:, 0], v[:, 1]], np.r_[v[:, 1], v[:, 2]])), shape=(n, n))
    lab = connected_components(g, directed=False)[1][v[:, 0]]
    o = np.argsort(lab, kind="stable")
    return np.split(o, np.flatnonzero(np.diff(lab[o])) + 1)


def subdivide(T, edge):
    while len(T) < 90000:
        L = np.linalg.norm(T - np.roll(T, 1, axis=1), axis=2).max()
        if L <= edge * 1.6:
            break
        a, b, c = T[:, 0], T[:, 1], T[:, 2]
        ab, bc, ca = (a + b) / 2, (b + c) / 2, (c + a) / 2
        T = np.concatenate([np.stack(q, 1) for q in ((a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca))])
    return T


def corner_normals(P, I, deg):
    """Smooth where faces meet softly, sharp where they don't."""
    fn = face_normals(P, I)
    un = norm(fn)
    _, g = np.unique(np.round(P / 1e-3).astype(np.int64), axis=0, return_inverse=True)
    g = g.reshape(-1)
    face = np.zeros(len(P), np.int64)
    for k in range(3):
        face[I[:, k]] = np.arange(len(I))
    o = np.argsort(g, kind="stable")
    gs = g[o]
    start = np.flatnonzero(np.r_[True, gs[1:] != gs[:-1]])
    size = np.diff(np.r_[start, len(gs)])
    sz, st = np.repeat(size, size), np.repeat(start, size)
    A = np.repeat(np.arange(len(gs)), sz)
    B = st[A] + np.arange(len(A)) - np.repeat(np.cumsum(sz) - sz, sz)
    fa, fb = face[o[A]], face[o[B]]
    ok = (un[fa] * un[fb]).sum(1) > np.cos(np.radians(deg))
    N = np.zeros_like(P)
    np.add.at(N, o[A[ok]], fn[fb[ok]])
    return norm(N)


def compact(m):
    """Corners that are the same in every way are one."""
    row = [np.round(m["p"] * 2000), np.round(m["n"] * 120)]
    for k in ("uv", "uv2"):
        if k in m:
            row.append(np.round(m[k] * 800))
    if "c" in m:
        row.append(np.round(m["c"] * 255))
    _, first, inv = np.unique(np.concatenate(row, 1).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    out = {k: v[first] for k, v in m.items() if k != "i"}
    out["i"] = inv.reshape(-1)[m["i"]]
    d = out["i"]
    out["i"] = d[(d[:, 0] != d[:, 1]) & (d[:, 1] != d[:, 2]) & (d[:, 2] != d[:, 0])]
    return out


def corners(T):
    return T.reshape(-1, 3).copy(), np.arange(len(T) * 3).reshape(-1, 3)


# ---------------------------------------------------------------- materials
def wood(T, key, rng, tile=1.15, b=0.1, axis=None, deg=38, C=None):
    """Boards, posts and poles: the grain goes the long way of each."""
    for q in pieces(T):
        t = T[q]
        P, I = corners(t)
        g = axis
        if g is None:
            u = np.unique(np.round(P, 3), axis=0)
            c = u - u.mean(0)
            g = np.linalg.eigh(c.T @ c)[1][:, -1]
        g = norm(np.asarray(g, np.float64))
        N = corner_normals(P, I, deg)
        fn = np.repeat(norm(face_normals(P, I)), 3, 0)
        s = np.cross(fn, g)
        flat = np.linalg.norm(s, axis=1) < 0.35
        other = norm(np.cross(g, UP if abs(g[1]) < 0.9 else np.array([1.0, 0, 0])))
        s[flat] = np.cross(fn[flat], other)
        s = norm(s)
        d = np.cross(s, fn)
        o = rng.random(2) * 3
        uv = np.stack([(P * s).sum(1), -(P * d).sum(1)], 1) / tile + o
        M.put(key, "wood", with_tangents(compact(dict(p=P, n=N, uv=uv, i=I))), g=rng.random(), b=b)


def round_uv(T, A, D, R, tile):
    """Round a line through A along D: how far round, how far along."""
    D = norm(np.asarray(D, np.float64))
    S = norm(np.cross(UP if abs(D[1]) < 0.9 else np.array([1.0, 0, 0]), D))
    U = np.cross(D, S)
    q = T - np.asarray(A)
    y = q @ D
    a = np.arctan2(q @ S, q @ U)
    a = a[:, :1] + np.angle(np.exp(1j * (a - a[:, :1])))
    w = max(1, round(2 * np.pi * R / tile))
    return np.stack([a / (2 * np.pi) * w, -y / tile], -1)


def round_wood(T, key, A, D, R, rng, tile=1.15, b=0.2):
    """The inside of something round, lined with wood."""
    t = subdivide(T, 0.5)
    P, I = corners(t)
    uv = round_uv(t, A, D, R, tile).reshape(-1, 2)
    M.put(key, "wood", with_tangents(compact(dict(p=P, n=smooth_normals(P, I), uv=uv, i=I))), g=rng.random(), b=b)


def bark(T, key, A, D, R, edge=0.15, lift=0.05, tile=1.9, moss=0.0, foot=None):
    t = subdivide(T, edge)
    P, I = corners(t)
    uv = round_uv(t, A, D, R, tile).reshape(-1, 2)
    N = smooth_normals(P, I)
    k = np.array([1.2, 0.33, 1.2]) if abs(D[1]) > 0.7 else np.array([0.5, 1.2, 1.2])
    P = P + N * (lift * (ridged(P * k + 3.3, 3) - 0.40) + 0.6 * lift * fbm(P * k * 0.6 + 9.1, 2))[:, None]
    N = smooth_normals(P, I)
    g = np.full(len(P), moss)
    if foot is not None:
        g = np.maximum(g, smooth(2.8, 0.0, P[:, 1] - foot))
    c = np.ones((len(P), 4))
    c[:, 1], c[:, 2:] = np.clip(g, 0, 1), 0
    M.put(key, "bark", with_tangents(compact(dict(p=P, n=N, uv=uv, i=I, c=c))))


def stalk(T, key, A, R, sp, edge=0.18, lift=0.03, foot=0.0, high=3.6):
    """Mushroom flesh: fibres up it, earth at its foot (the house's walls)."""
    t = subdivide(T, edge)
    P, I = corners(t)
    uv = round_uv(t, A, UP, R, 1.0).reshape(-1, 2)
    N = smooth_normals(P, I)
    P = P + N * (lift * fbm(P * [1.6, 0.5, 1.6] + 2.2, 3))[:, None]
    N = smooth_normals(P, I)
    c = np.ones((len(P), 4))
    c[:, 1] = np.clip(smooth(0.55, 0.0, P[:, 1] - foot) * 0.9, 0, 1)
    c[:, 2], c[:, 3] = np.clip((P[:, 1] - foot) / high, 0.36, 1), 0
    M.put(key, "stem", compact(dict(p=P, n=N, uv=uv, uv2=np.tile([sp, R], (len(P), 1)), i=I, c=c)))


def stones(T, key, rng, edge=0.13, lift=0.035, moss=0.7):
    for q in pieces(T):
        t = subdivide(T[q], edge)
        P, v = np.unique(np.round(t.reshape(-1, 3), 4), axis=0, return_inverse=True)
        I = v.reshape(-1, 3)
        I = I[(I[:, 0] != I[:, 1]) & (I[:, 1] != I[:, 2]) & (I[:, 2] != I[:, 0])]
        N = smooth_normals(P, I)
        # (the edges a little rounder, then cracks and layers)
        P = P + N * (lift * (1.1 * fbm(P * 1.9 + 4.4, 4) - 1.3 * np.clip(ridged(P * 1.6 + 5.1, 4) - 0.62, 0, 1) / 0.38))[:, None]
        M.put(key, "rock", dict(p=P, n=smooth_normals(P, I), i=I), g=moss, b=rng.random())


def paint(T, C, key, gloss=0.6, deg=40):
    """Painted things and cloth: their own colors."""
    if len(T) == 0:
        return
    P, I = corners(T)
    c = np.repeat(np.clip(C, 0, 1) ** 2.2, 3, 0)
    col = np.ones((len(P), 4))
    col[:, 1], col[:, 2], col[:, 3] = c[:, 1], c[:, 2], 0
    M.put(key, "paint", compact(dict(p=P, n=corner_normals(P, I, deg), uv=np.zeros((len(P), 2)), uv2=np.stack([c[:, 0], np.full(len(P), gloss)], 1), i=I, c=col)))


def plaster(T, key, color=(0.93, 0.83, 0.66)):
    """Whitewashed clay, uneven like it was put on by hand."""
    t = subdivide(T, 0.22)
    P, I = corners(t)
    N = smooth_normals(P, I)
    P = P + N * (0.022 * fbm(P * 1.3 + 7.7, 3))[:, None]
    c = np.array(color) ** 2.2
    col = np.ones((len(P), 4))
    col[:, 1], col[:, 2], col[:, 3] = c[1], c[2], 0
    M.put(key, "wall", compact(dict(p=P, n=smooth_normals(P, I), uv=np.zeros((len(P), 2)), uv2=np.tile([c[0], 0.92], (len(P), 1)), i=I, c=col)))


def glow(T, C, key):
    if len(T) == 0:
        return
    for q in pieces(T):
        P, I = corners(T[q])
        cold = 7.0 if C[q].mean(0)[2] > C[q].mean(0)[0] else 6.0
        M.put(key, "glow", compact(dict(p=P, n=corner_normals(P, I, 60), uv=np.tile([0.0, 0.3], (len(P), 1)), uv2=np.tile([cold, 0.2], (len(P), 1)), i=I)), g=1.0, b=1.0)


def limb(a, key, rng, mat="bark"):
    p0, p1, r = np.array(a[0:3], np.float64), np.array(a[3:6], np.float64), a[6]
    L = np.linalg.norm(p1 - p0)
    t = np.linspace(-0.02, 1.03, max(4, int(L / 0.3)))
    d = norm(p1 - p0)
    sd = norm(np.cross(d, UP if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])))
    pts = p0 + (p1 - p0) * t[:, None] + sd * (r * 0.15 * np.sin(t * 6 + r * 40))[:, None]
    n = 18
    th = np.linspace(0, 2 * np.pi, n + 1)
    sh = 1 + 0.06 * fbm(np.stack([np.tile(np.cos(th) * 1.4, (len(t), 1)), np.tile(t[:, None] * L * 0.9, (1, n + 1)), np.tile(np.sin(th) * 1.4, (len(t), 1))], -1) + r * 50, 2)
    M.put(key, mat, tube(pts, r * np.interp(t, [0, 0.8, 1.03], [1.05, 0.98, 0.70]), n, tile=1.5, wraps=max(1, round(2 * np.pi * r / 1.5)), v0=rng.random(), shape=sh), g=0.15)


def ropes(i, key, rng):
    """Everything thin inside call i: ropes; thicker: poles."""
    for s in M.subs(i):
        if s["f"] != "capsuleVisual" or s["d"] != M.CALLS[i]["d"] + 1:
            continue
        a, r = s["a"], s["a"][6]
        p0, p1 = np.array(a[0:3]), np.array(a[3:6])
        if r < 0.055:
            n = max(2, int(np.linalg.norm(p1 - p0) / 0.4))
            M.rope(p0 + (p1 - p0) * np.linspace(0, 1, n + 1)[:, None], r * 1.05, key, 8, 0.10 + r)
        else:
            M.wood_round(p0, p1, r, key, rng, 16, mat="bark" if r > 0.1 else "wood")


def boards(i, key, rng, idx=None):
    """What's left: boards are wood, stones stone, the rest painted."""
    idx = own(i) if idx is None else idx
    c = CLS[idx]
    wood(SOLID[idx[(c == PLANK) | (c == BARK)]], key, rng)
    stones(SOLID[idx[c == STONE]], key, rng)
    rest = idx[~np.isin(c, [PLANK, BARK, STONE])]
    paint(SOLID[rest], COLS[rest], key)


# ------------------------------------------------------------------ things
def house(i, key, rng):
    x, z, gy = M.CALLS[i]["a"][:3]
    idx = own(i)
    T, c = SOLID[idx], CLS[idx]
    mid = T.mean(1)
    rr = np.hypot(mid[:, 0] - x, mid[:, 2] - z)
    fn = norm(face_normals(*corners(T)))
    roof = mid[:, 1] > gy + 3.45
    # the roof: a fly agaric's cap, its gills out over the wall
    # (and in over the room, to a round of wood in the middle)
    M.cap(x, gy + 3.62, z, 8.32, 4.55, 0.55, RED, key, rng, 1.0)
    M.wood_round([x, gy + 3.50, z], [x, gy + 4.05, z], 0.62, key, rng, 28)
    ins = roof & (rr > 4.4) & (rr < 5.5) & (mid[:, 1] < gy + 3.8) & np.isin(c, [PLANK, BARK])
    wood(T[ins], key, rng, b=0.2)
    chimney = roof & (mid[:, 1] > gy + 7.0) & (rr > 1.0) & (c != CAP) & (c != STEM)
    stones(T[chimney & (c == STONE)], key, rng, 0.2, 0.02, 0.3)
    paint(T[chimney & (c != STONE)], COLS[idx][chimney & (c != STONE)], key, 0.8)
    low = ~roof
    wall = low & np.isin(c, [SAND, GRASS, STEM])
    out = np.array([mid[:, 0] - x, np.zeros(len(mid)), mid[:, 2] - z]).T
    outside = (out * fn).sum(1) > 0
    stalk(T[wall & outside], key, [x, 0, z], 5.6, RED, foot=gy)
    plaster(T[wall & ~outside], key)
    wood(T[low & np.isin(c, [PLANK, BARK])], key, rng)
    rest = low & ~wall & ~np.isin(c, [PLANK, BARK])
    paint(T[rest], COLS[idx][rest], key, 0.95)


def great_tree(i, key, rng):
    x, z, gy = M.CALLS[i]["a"][:3]
    here = M.place(x, z)
    idx = own(i)
    T, c = SOLID[idx], CLS[idx]
    mid = T.mean(1)
    rr = np.hypot(mid[:, 0] - x, mid[:, 2] - z)
    bark(T[c == BARK], key, [x, 0, z], UP, 2.55, 0.16, 0.075, foot=gy)
    round_wood(T[(c == PLANK)], key, [x, 0, z], UP, 1.8, rng)
    for q in pieces(T[c == CAP]):
        t = T[c == CAP][q].reshape(-1, 3)
        a, b = t.min(0), t.max(0)
        # (thick slices of wood, set into the wall)
        cx, cz, r = (a[0] + b[0]) / 2, (a[2] + b[2]) / 2, (b[0] - a[0]) / 2
        M.wood_round([cx, a[1], cz], [cx, b[1] - 0.012, cz], r, key, rng, 30, mat="bark", tile=1.2)
    balls = []
    for s in M.subs(i):
        if s["d"] != M.CALLS[i]["d"] + 1:
            continue
        a = s["a"]
        if s["f"] == "branch":
            limb(a, key, rng)
        elif s["f"] == "leafBlob":
            balls.append((np.array(a[0:3]), np.array(a[3:6])))
        elif s["f"] == "vine":
            M.ivy(a[0:4], here, rng)
    M.CANOPY.extend((p, q, 1.0) for p, q in balls)
    top = max(p[1] + q[1] for p, q in balls)
    # twigs all through the blossoms
    big = [b for b in balls if b[1][0] > 2]
    core = np.array([x, gy + 13.6, z])
    for p, q in balls:
        s0 = core if q[0] > 2 else p + (core - p) * [0.25, 0.12, 0.25] - UP * 0.3
        for _ in range(int(7 * q[0])):
            e1 = p + norm(rng.normal(size=3) + [0, 0.2, 0]) * q * 0.86
            L = np.linalg.norm(e1 - s0)
            pth = bezier(s0 * 0.35 + p * 0.65, s0 * 0.2 + p * 0.8 + UP * L * 0.05, p * 0.4 + e1 * 0.6 + UP * L * 0.08, e1, 6)
            pth[1:-1] += rng.normal(0, 0.05, (4, 3))
            M.put(here, "bark", tube(pth, np.linspace(0.055, 0.010, 6), 5, tile=1.2, wraps=1))
    M.leaves(balls, here, rng, 6.4, 1.0, gy, top, mat="leafp")
    g = M.CALLS[i]["g"]
    glow(GLOW[g[0] // 3:(g[0] + g[1]) // 3], GCOL[g[0] // 3:(g[0] + g[1]) // 3], key)


def ship(i, key, rng):
    x, y, z = M.CALLS[i]["a"][:3]
    idx = own(i)
    T, c, C = SOLID[idx], CLS[idx], COLS[idx]
    mid = T.mean(1)
    air = mid[:, 1] > y + 6.2
    ps = pieces(T)
    hull = max(ps, key=lambda q: np.ptp(T[q].reshape(-1, 3), axis=0).prod() if not air[q].any() else 0)
    done = np.zeros(len(T), bool)
    # the hull and the deck: planks from bow to stern
    for q in ps:
        s = np.ptp(T[q].reshape(-1, 3), axis=0)
        if s[2] > 12 and not air[q].any():
            done[q] = True
            gold = c[q] == NONE
            t = T[q][~gold]
            if len(t):
                P, I = corners(t)
                fn = np.repeat(norm(face_normals(P, I)), 3, 0)
                up = np.abs(fn[:, 1]) > 0.8
                r = np.hypot(P[:, 0] - x, P[:, 1] - y)
                an = np.arctan2(P[:, 1] - y - 0.4, P[:, 0] - x)
                uv = np.where(up[:, None], np.stack([P[:, 0], -P[:, 2]], 1), np.stack([an * 2.4, -P[:, 2]], 1)) / 1.15
                M.put(key, "wood", with_tangents(compact(dict(p=P, n=corner_normals(P, I, 45), uv=uv, i=I))), g=0.35, b=0.15)
            paint(T[q][gold], C[q][gold], key, 0.35)
    # the balloon: a violet webcap
    # (build 92: no cut-off stem hanging out of it; the lamp hangs from two beams)
    M.cap(x, y + 9.4, z, 6.22, 3.62, 0.03, VIOLET, key, rng, 1.0)
    low = ~done & ~air
    wood(T[low & np.isin(c, [PLANK, BARK])], key, rng)
    rest = low & ~np.isin(c, [PLANK, BARK])
    paint(T[rest], C[rest], key, 0.4)
    # (up there only the landings on the ladder and the lamp are boards)
    land = air & (np.abs(mid[:, 2] - z) > 6.3) & np.isin(c, [PLANK, BARK])
    land |= air & (np.hypot(mid[:, 0] - x, mid[:, 2] - z) < 2.2) & (np.abs(mid[:, 1] - (y + 9.04)) < 0.16) & np.isin(c, [PLANK, BARK])
    wood(T[land], key, rng)
    ropes(i, key, rng)
    for s in M.subs(i):
        if s["f"] == "ladder":
            M.ladder(s["a"], key, rng)


def lamp(i, key, rng):
    a = M.CALLS[i]["a"]
    x, z, gy, h = a[0], a[1], a[2], a[3]
    t = a[4] if len(a) > 4 else 0
    sp = 7.0 if t else 6.0
    g, q = M.CALLS[i]["g"], M.CALLS[i]["s"]
    T = np.concatenate([GLOW[g[0] // 3:(g[0] + g[1]) // 3], SOLID[q[0] // 3:(q[0] + q[1]) // 3]])
    # as big as the normal one, glowing cap and all
    P = T.reshape(-1, 3)
    top = P[P[:, 1] > gy + h * 0.8]
    r = max(np.ptp(top[:, 0]), np.ptp(top[:, 2])) / 2
    M.stem(x, gy, z, 0.065, h, key, rng, RED)
    y0, y1 = gy + h, max(P[:, 1].max(), top[:, 1].max())
    dome(np.array([x, y0 - 0.02, z]), r, max(0.12, y1 - y0), key, rng, sp)


def dome(c, r, hh, key, rng, sp):
    ph = np.linspace(0, np.pi / 2, 9)
    prof = [(np.sin(a), np.cos(a), a / (np.pi / 2)) for a in ph] + [(1.0, -0.06, 1.05), (0.92, -0.04, 1.08), (0.55, 0.10, 0.8), (0.15, 0.18, 0.2)]
    n = 36
    th = np.arange(n + 1) / n * 2 * np.pi
    ct, st = np.cos(-th), np.sin(-th)
    P = np.concatenate([np.stack([c[0] + r * a * ct, np.full_like(ct, c[1] + hh * b), c[2] + r * a * st], 1) for a, b, v in prof])
    UV = np.concatenate([np.stack([th / (2 * np.pi), np.full_like(th, v)], 1) for a, b, v in prof])
    w = n + 1
    a = (np.arange(len(prof) - 1)[:, None] * w + np.arange(n)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + w, a + w + 1], 1), np.stack([a, a + w + 1, a + 1], 1)])
    I = I[np.linalg.norm(face_normals(P, I), axis=1) > 1e-12]
    under = np.repeat(np.arange(len(prof)) >= 9, w).astype(float)
    M.put(key, "glow", dict(p=P, n=smooth_normals(P, I), uv=UV, uv2=np.tile([sp, r], (len(P), 1)), i=I), g=1.0, b=1.0, a=under)


def geode(i, key, rng):
    idx = own(i)
    stones(SOLID[idx], key, rng, 0.17, 0.05, 0.8)
    g = M.CALLS[i]["g"]
    G, C = GLOW[g[0] // 3:(g[0] + g[1]) // 3], GCOL[g[0] // 3:(g[0] + g[1]) // 3]
    for q in pieces(G):
        P, I = corners(G[q])
        u = np.unique(np.round(P, 3), axis=0)
        ax = np.linalg.eigh((u - u.mean(0)).T @ (u - u.mean(0)))[1][:, -1]
        h = (P - P.mean(0)) @ ax
        h = (h - h.min()) / max(np.ptp(h), 1e-3)
        cc = C[q].mean(0)
        M.put(key, "crystal", dict(p=P, n=norm(np.repeat(face_normals(P, I), 3, 0)), uv=np.stack([np.zeros(len(P)), h], 1), uv2=np.tile([0.0 if cc[1] > cc[0] else 1.0, 0.14], (len(P), 1)), i=I), g=rng.random(), b=h)


def hollow_log(i, key, rng):
    a = M.CALLS[i]["a"]
    A, B = np.array(a[0]), np.array(a[1])
    D = norm(B - A)
    idx = own(i)
    T, c = SOLID[idx], CLS[idx]
    mid = T.mean(1)
    q = mid - A
    r = np.linalg.norm(q - (q @ D)[:, None] * D, axis=1)
    fn = norm(face_normals(*corners(T)))
    outw = (fn * norm(q - (q @ D)[:, None] * D)).sum(1)
    outside = (outw > 0.3) & (r > 1.1)
    inside = (outw < -0.3) & (r < 1.2)
    bark(T[outside], key, A, D, 1.3, 0.14, 0.06, 1.7)
    round_wood(T[inside], key, A, D, 1.02, rng, b=0.35)
    wood(T[~outside & ~inside], key, rng, b=0.1)
    for s in M.subs(i):
        if s["f"] == "branch":
            limb(s["a"], key, rng)


def make(i, key, rng):
    """Makes call i if it's one of the new map's own things."""
    e = M.CALLS[i]
    f, a = e["f"], e["a"]
    at = SOLID[e["s"][0] // 3].mean(0) if e["s"][1] else (GLOW[e["g"][0] // 3].mean(0) if e["g"][1] else None)
    if at is None:
        return False
    here = key or M.place(at[0], at[2])
    ob = M.OBJ.get(e["s"][0], here)
    if f == "house":
        house(i, ob, rng)
    elif f == "greatTree":
        great_tree(i, ob, rng)
    elif f == "ship":
        ship(i, ob, rng)
    elif f == "geode":
        geode(i, ob, rng)
    elif f == "cave":
        # (build 90) the tunnel the waterfall comes out of, its floor
        stones(SOLID[own(i)], ob, rng, 0.17, 0.04, 0.25)
    elif f == "hollowLog":
        hollow_log(i, ob, rng)
    elif f in ("ringDeck", "bridge", "dock", "signpost"):
        boards(i, here, rng)
        ropes(i, here, rng)
    elif f == "slide":
        idx = own(i)
        w = np.isin(CLS[idx], [PLANK, BARK])
        paint(SOLID[idx[~w]], COLS[idx[~w]], here, 0.28, 50)
        wood(SOLID[idx[w]], here, rng)
        ropes(i, here, rng)
    elif f == "campfire":
        idx = own(i)
        st = CLS[idx] == STONE
        stones(SOLID[idx[st]], here, rng, 0.08, 0.02, 0.0)
        boards(i, here, rng, idx[~st])
        ropes(i, here, rng)
    elif f == "banks":
        stones(SOLID[own(i)], here, rng, 0.09, 0.02, 0.8)
    elif f == "water":
        # (build 94) the stones all along the pool and the stream
        idx = own(i)
        stones(SOLID[idx[CLS[idx] == STONE]], here, rng, 0.09, 0.02, 0.8)
    elif f == "lamp":
        lamp(i, here, rng)
    elif f == "logPost":
        M.wood_round(a[0:3], a[3:6], a[6], here, rng, 18, mat="bark")
    elif f == "hangLamp":
        idx = own(i)
        paint(SOLID[idx], COLS[idx], here, 0.5)
        ropes(i, here, rng)
        g = e["g"]
        glow(GLOW[g[0] // 3:(g[0] + g[1]) // 3], GCOL[g[0] // 3:(g[0] + g[1]) // 3], here)
    else:
        return False
    return True
