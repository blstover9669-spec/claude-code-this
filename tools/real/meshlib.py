"""REAL SCRAMBLE's map maker: the building blocks (noise, tubes, rocks, wood
beams, surfaces turned round an axis) and the file it writes for Godot."""
import json

import numpy as np

UP = np.array([0.0, 1.0, 0.0])


def norm(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# -------------------------------------------------------------------- noise
_r = np.random.default_rng(7)
_P = np.concatenate([_r.permutation(256)] * 3).astype(np.int64)
_G = np.array([[1, 1, 0], [-1, 1, 0], [1, -1, 0], [-1, -1, 0], [1, 0, 1], [-1, 0, 1], [1, 0, -1], [-1, 0, -1],
               [0, 1, 1], [0, -1, 1], [0, 1, -1], [0, -1, -1], [1, 1, 0], [-1, 1, 0], [0, -1, 1], [0, -1, -1]], np.float64)


def perlin(p):
    """Smooth noise about -1 to 1 at points (..., 3)."""
    p = np.asarray(p, np.float64)
    i = np.floor(p).astype(np.int64)
    f = p - i
    i &= 255
    u = f * f * f * (f * (f * 6 - 15) + 10)
    x, y, z = i[..., 0], i[..., 1], i[..., 2]

    def g(dx, dy, dz):
        h = _P[_P[_P[x + dx] + y + dy] + z + dz] & 15
        d = _G[h]
        return d[..., 0] * (f[..., 0] - dx) + d[..., 1] * (f[..., 1] - dy) + d[..., 2] * (f[..., 2] - dz)

    lerp = lambda a, b, t: a + (b - a) * t
    a = lerp(lerp(g(0, 0, 0), g(1, 0, 0), u[..., 0]), lerp(g(0, 1, 0), g(1, 1, 0), u[..., 0]), u[..., 1])
    b = lerp(lerp(g(0, 0, 1), g(1, 0, 1), u[..., 0]), lerp(g(0, 1, 1), g(1, 1, 1), u[..., 0]), u[..., 1])
    return lerp(a, b, u[..., 2]) * 1.1


def fbm(p, oct=4, gain=0.5):
    p = np.asarray(p, np.float64)
    s, a, t = 0.0, 1.0, 0.0
    for k in range(oct):
        s = s + a * perlin(p * 2.03 ** k + 17.3 * k)
        t += a
        a *= gain
    return s / t


def ridged(p, oct=4, gain=0.5):
    p = np.asarray(p, np.float64)
    s, a, t = 0.0, 1.0, 0.0
    for k in range(oct):
        s = s + a * (1 - np.abs(perlin(p * 2.03 ** k + 31.7 * k)) * 2)
        t += a
        a *= gain
    return s / t


# ------------------------------------------------------------------- pieces
class Surf:
    """One mesh: what's been added so far."""

    def __init__(self):
        self.p, self.n, self.t, self.uv, self.uv2, self.c, self.i = [], [], [], [], [], [], []
        self.count = 0
        self.has_t = False

    def add(self, m):
        k = len(m["p"])
        if k == 0:
            return
        self.p.append(m["p"])
        self.n.append(m["n"])
        self.t.append(m.get("t", np.tile([1.0, 0, 0, 1.0], (k, 1))))
        self.has_t = self.has_t or "t" in m
        self.uv.append(m.get("uv", np.zeros((k, 2))))
        self.uv2.append(m.get("uv2", np.zeros((k, 2))))
        self.c.append(m.get("c", np.ones((k, 4))))
        self.i.append(m["i"] + self.count)
        self.count += k

    def done(self):
        f = lambda q, d: np.concatenate(q).astype(np.float32) if q else np.zeros((0, d), np.float32)
        return dict(p=f(self.p, 3), n=f(self.n, 3), t=f(self.t, 4), uv=f(self.uv, 2), uv2=f(self.uv2, 2), c=f(self.c, 4),
                    i=np.concatenate(self.i).astype(np.uint32), has_t=self.has_t)


def merge(ms):
    s = Surf()
    for m in ms:
        s.add(m)
    d = s.done()
    if not d.pop("has_t"):
        d.pop("t")
    return d


def face_normals(P, I):
    a, b, c = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
    return np.cross(b - a, c - a)


def smooth_normals(P, I, weld=1e-4):
    """Even normals over the faces that meet at each point (points in the same
    place count as one, so seams don't show)."""
    q = np.round(P / weld).astype(np.int64)
    _, inv = np.unique(q, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    fn = face_normals(P, I)
    N = np.zeros((inv.max() + 1, 3))
    for k in range(3):
        np.add.at(N, inv[I[:, k]], fn)
    return norm(N)[inv]


def tangents_uv(P, N, UV, I):
    """Tangents from the texture coordinates (Godot's way round: the bitangent
    points up the picture)."""
    a, b, c = I[:, 0], I[:, 1], I[:, 2]
    e1, e2 = P[b] - P[a], P[c] - P[a]
    d1, d2 = UV[b] - UV[a], UV[c] - UV[a]
    r = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(r) < 1e-12, 1e-12, r)[:, None]
    tu = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / r
    tv = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / r
    T, B = np.zeros_like(P), np.zeros_like(P)
    for k in (a, b, c):
        np.add.at(T, k, tu)
        np.add.at(B, k, tv)
    T = norm(T - N * (T * N).sum(1, keepdims=True))
    w = np.where((np.cross(N, T) * -B).sum(1) < 0, -1.0, 1.0)
    return np.concatenate([T, w[:, None]], axis=1)


def with_tangents(m):
    m["t"] = tangents_uv(m["p"], m["n"], m["uv"], m["i"])
    return m


def rings_mesh(rings, closed=True):
    """Stitch rings of points (each (n_k, 3), any counts, same way round) into a
    surface; returns points and triangles (facing out when each ring turns
    anticlockwise seen from the end it starts at)."""
    P = np.concatenate(rings)
    starts = np.cumsum([0] + [len(r) for r in rings])
    tris = []
    for k in range(len(rings) - 1):
        s0, n0, s1, n1 = starts[k], len(rings[k]), starts[k + 1], len(rings[k + 1])
        if n0 == n1 and n0 > 1:
            j = np.arange(n0)
            j2 = (j + 1) % n0
            tris.append(np.stack([s0 + j, s1 + j, s1 + j2], 1))
            tris.append(np.stack([s0 + j, s1 + j2, s0 + j2], 1))
            continue
        out = []
        if n0 == 1:
            out = [(s0, s1 + j, s1 + (j + 1) % n1) for j in range(n1)]
        elif n1 == 1:
            out = [(s0 + j, s1, s0 + (j + 1) % n0) for j in range(n0)]
        else:
            a = b = 0
            while a < n0 or b < n1:
                ta, tb = (a + 1) / n0, (b + 1) / n1
                if b >= n1 or (a < n0 and ta < tb):
                    out.append((s0 + a % n0, s1 + b % n1, s0 + (a + 1) % n0))
                    a += 1
                else:
                    out.append((s0 + a % n0, s1 + b % n1, s1 + (b + 1) % n1))
                    b += 1
        tris.append(np.array(out, np.int64))
    return P, np.concatenate(tris)


def revolve(profile, step, cx, cz, nmin=8, nmax=100000):
    """Rings round the up axis at (cx, cz): profile = [(radius, height)...]
    (from the top going down for a surface facing out), each ring with as many
    points as its size needs."""
    rings, ths, ks = [], [], []
    for k, (r, y) in enumerate(profile):
        n = 1 if r < 1e-6 else int(np.clip(round(2 * np.pi * r / step), nmin, nmax))
        th = np.arange(n) / n * 2 * np.pi
        # (clockwise from above, so that faces point out)
        rings.append(np.stack([cx + r * np.cos(-th), np.full(n, y), cz + r * np.sin(-th)], 1))
        ths.append(-th)
        ks.append(np.full(n, k))
    P, I = rings_mesh(rings)
    return P, I, np.concatenate(ths), np.concatenate(ks)


def frames(pts):
    """Smoothly turning axes along a line of points: (forward, side, other)."""
    d = np.gradient(pts, axis=0)
    F = norm(d)
    ref = UP if abs(F[0] @ UP) < 0.95 else np.array([1.0, 0, 0])
    u = norm(np.cross(F[0], ref))
    U = [u]
    for k in range(1, len(pts)):
        v = U[-1] - F[k] * (U[-1] @ F[k])
        U.append(norm(v))
    U = np.array(U)
    return F, U, np.cross(F, U)


def tube(pts, rad, segs, tile=1.6, wraps=None, v0=0.0, u0=0.0, close_end=False, shape=None):
    """A round (or `shape`d: factor per ring and angle) tube along points, with
    the texture running along it. Bark: up the picture = along the tube."""
    pts = np.asarray(pts, np.float64)
    n = len(pts)
    rad = np.broadcast_to(np.asarray(rad, np.float64), (n,)) if np.ndim(rad) < 2 else np.asarray(rad)
    F, U, V = frames(pts)
    th = np.linspace(0, 2 * np.pi, segs + 1)
    R = rad[:, None] if rad.ndim == 1 else rad
    if shape is not None:
        R = R * shape
    R = np.broadcast_to(R, (n, segs + 1))
    P = pts[:, None] + (np.cos(th)[None, :, None] * U[:, None] + np.sin(th)[None, :, None] * V[:, None]) * R[:, :, None]
    ln = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    if wraps is None:
        wraps = max(1, round(2 * np.pi * float(np.mean(rad)) / tile))
    # (going round this way the picture isn't mirrored seen from outside)
    uu = u0 - th / (2 * np.pi) * wraps
    vv = v0 - ln / tile
    UV = np.stack(np.broadcast_arrays(uu[None, :], vv[:, None]), 2)
    P = P.reshape(-1, 3)
    UV = UV.reshape(-1, 2)
    a = (np.arange(n - 1)[:, None] * (segs + 1) + np.arange(segs)[None, :]).reshape(-1)
    b = a + 1
    c, d = a + segs + 1, b + segs + 1
    I = np.concatenate([np.stack([a, b, d], 1), np.stack([a, d, c], 1)])
    if close_end:
        k0 = len(P)
        tip = pts[-1] + F[-1] * float(np.mean(rad[-1])) * 0.6
        P = np.vstack([P, tip])
        UV = np.vstack([UV, [uu.mean(), vv[-1] - float(np.mean(rad[-1])) / tile]])
        e = (n - 1) * (segs + 1) + np.arange(segs)
        I = np.vstack([I, np.stack([e, e + 1, np.full(segs, k0)], 1)])
    N = smooth_normals(P, I)
    return with_tangents(dict(p=P, n=N, uv=UV, i=I))


def bezier(a, b, c, d, n):
    t = np.linspace(0, 1, n)[:, None]
    return a * (1 - t) ** 3 + b * 3 * t * (1 - t) ** 2 + c * 3 * t * t * (1 - t) + d * t ** 3


def beam(center, half, basis, rng, tile=1.0, bevel=0.012, wob=0.004, long_axis=0):
    """A sawn timber: half sizes along the basis' columns (x, y, z), its grain
    along `long_axis`, soft edges, a little bit crooked."""
    ax = [np.asarray(basis)[:, k] for k in range(3)]
    L = half[long_axis]
    o = [k for k in range(3) if k != long_axis]
    hu, hv = half[o[0]], half[o[1]]
    F, U, V = ax[long_axis], ax[o[0]], ax[o[1]]
    if np.dot(np.cross(U, V), F) < 0:
        U, V, hu, hv = V, U, hv, hu
    b = min(bevel, hu * 0.3, hv * 0.3)
    # the outline, anticlockwise seen from the far end; two points per edge
    q = np.array([[hu, -hv + b], [hu, hv - b], [hu - b, hv], [-hu + b, hv], [-hu, hv - b], [-hu, -hv + b], [-hu + b, -hv], [hu - b, -hv], [hu, -hv + b]])
    qn = np.array([[1, 0], [1, 0], [0, 1], [0, 1], [-1, 0], [-1, 0], [0, -1], [0, -1], [1, 0]], np.float64)
    per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    rows = max(2, int(np.ceil(2 * L / 0.6)) + 1)
    s = np.linspace(-L, L, rows)
    du, dv = rng.random(2)
    ph = rng.random(2) * 9
    w1, w2 = wob * np.sin(s * 1.7 + ph[0]), wob * np.sin(s * 1.3 + ph[1])
    P = np.asarray(center) + s[:, None, None] * F + (q[None, :, 0:1] + w1[:, None, None]) * U + (q[None, :, 1:2] + w2[:, None, None]) * V
    N = np.broadcast_to(qn[None, :, 0:1] * U + qn[None, :, 1:2] * V, P.shape)
    UV = np.stack(np.broadcast_arrays((du + per / tile)[None, :], (dv - s / tile)[:, None]), 2)
    m = q.shape[0]
    P, N, UV = P.reshape(-1, 3), N.reshape(-1, 3), UV.reshape(-1, 2)
    a = (np.arange(rows - 1)[:, None] * m + np.arange(m - 1)[None, :]).reshape(-1)
    I = np.concatenate([np.stack([a, a + 1, a + m + 1], 1), np.stack([a, a + m + 1, a + m], 1)])
    body = with_tangents(dict(p=P, n=N, uv=UV, i=I))
    # the sawn ends
    ends = []
    for sg in (-1, 1):
        k = 0 if sg < 0 else rows - 1
        ring = P[k * m:k * m + 8]
        e = np.vstack([ring, ring.mean(0) + F * sg * 0.001])
        idx = np.stack([np.arange(8), (np.arange(8) + 1) % 8, np.full(8, 8)], 1)
        if sg < 0:
            idx = idx[:, ::-1]
        uv = np.stack([(e - center) @ U, (e - center) @ V], 1) / tile * 0.7 + (du, dv)
        ends.append(with_tangents(dict(p=e, n=np.tile(F * sg, (9, 1)), uv=uv, i=idx.copy())))
    return merge([body] + ends)


_ico = {}


def icosphere(sub):
    if sub in _ico:
        return _ico[sub]
    t = (1 + 5 ** 0.5) / 2
    P = [np.array(v, np.float64) for v in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
    P = norm(np.array(P))
    I = np.array([(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)])
    for _ in range(sub):
        e = np.sort(np.concatenate([I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]]), axis=1)
        u, inv = np.unique(e, axis=0, return_inverse=True)
        inv = inv.reshape(-1) + len(P)
        P = np.vstack([P, norm(P[u[:, 0]] + P[u[:, 1]])])
        k = len(I)
        ab, bc, ca = inv[:k], inv[k:2 * k], inv[2 * k:]
        I = np.concatenate([np.stack([I[:, 0], ab, ca], 1), np.stack([I[:, 1], bc, ab], 1), np.stack([I[:, 2], ca, bc], 1), np.stack([ab, bc, ca], 1)])
    _ico[sub] = (P, I)
    return P, I


def rock(center, radii, seed, sub=4, chisel=1.0, rough=1.0):
    """A boulder about the size of an ellipsoid (it stays within a few percent,
    so hands rest on it): broken faces, worn edges, cracks and layers."""
    rng = np.random.default_rng(seed)
    D, I = icosphere(sub)
    radii = np.asarray(radii, np.float64)
    r = np.ones(len(D))
    # broken faces: planes cutting a little off the round shape
    nf = 26
    ns = norm(rng.normal(size=(nf, 3)))
    ds = rng.uniform(0.90, 1.0, nf) + 0.02
    f = D @ ns.T
    cut = np.where(f > 0.15, ds[None] / np.maximum(f, 0.15), 9.0)
    k = 26.0
    soft = -np.log(np.exp(-cut * k).sum(1) + np.exp(-1.045 * k)) / k
    r = r * (1 - chisel) + chisel * soft
    P = np.asarray(center) + D * radii * r[:, None]
    m = float(np.min(radii))
    # layers and cracks (in the world's own noise, so stones that touch match)
    q = P / max(m, 0.35)
    N0 = norm(D / radii)
    lay = fbm(q * np.array([0.7, 3.2, 0.7]) + seed * 0.37, 3)
    crk = ridged(q * 1.7 + 5.1, 4)
    bump = 0.030 * lay + 0.022 * fbm(q * 2.3 + 9, 4) - 0.055 * np.clip(crk - 0.62, 0, 1) / 0.38
    P = P + N0 * (bump * m * rough)[:, None]
    return dict(p=P, n=smooth_normals(P, I), i=I.copy())


def rot_y(a):
    c, s = np.cos(a), np.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_euler(x, y, z):
    """three.js 'XYZ' order."""
    cx, sx, cy, sy, cz, sz = np.cos(x), np.sin(x), np.cos(y), np.sin(y), np.cos(z), np.sin(z)
    Rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Rx @ Ry @ Rz


# --------------------------------------------------------------------- file
def write(path, meshes):
    """meshes: {name: mesh}. A plain binary the Godot tool turns into its own
    meshes (Godot's front faces go the other way round)."""
    head, off = [], 0
    with open(path + ".bin", "wb") as f:
        for name in sorted(meshes):
            m = meshes[name]
            n, k = len(m["p"]), len(m["i"])
            e = dict(name=name, verts=n, tris=k, tangents=bool(m.get("has_t", "t" in m)), off={})
            idx = m["i"][:, [0, 2, 1]]
            c = (np.clip(m["c"], 0, 1) * 255 + 0.5).astype(np.uint8)
            for key, arr in [("p", m["p"].astype(np.float32)), ("n", m["n"].astype(np.float32)), ("t", m["t"].astype(np.float32)),
                             ("uv", m["uv"].astype(np.float32)), ("uv2", m["uv2"].astype(np.float32)), ("c", c), ("i", idx.astype(np.int32))]:
                b = arr.tobytes()
                e["off"][key] = [off, len(b)]
                f.write(b)
                off += len(b)
            head.append(e)
    json.dump(head, open(path + ".json", "w"))
    return off
