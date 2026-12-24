"""The new map's hats: the building blocks. Every part is a dict:
  p points, n which way they face, c color, s (gloss, glow), i triangles.
Hats are made in the fuzz's body space: its ball sits at the middle (0.35
round, tufts up to 0.39), +Z is the face, +Y is up."""
import json
import struct

import numpy as np

HEAD = 0.35


def norm(v):
    v = np.asarray(v, np.float64)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[k:k + 2], 16) / 255.0 for k in (0, 2, 4)])


def mix(a, b, t):
    t = np.asarray(t, np.float64)
    if t.ndim:
        t = t[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def smooth(a, b, x):
    t = np.clip((np.asarray(x, np.float64) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(stops, x):
    """Colors along 0..1: [(where, "#hex"), ...]"""
    x = np.asarray(x, np.float64)
    xs = [s[0] for s in stops]
    cs = np.array([hexc(s[1]) if isinstance(s[1], str) else s[1] for s in stops])
    return np.stack([np.interp(x, xs, cs[:, k]) for k in range(3)], -1)


# ---------------------------------------------------------------- noise
_r = np.random.default_rng(11)
_P = np.concatenate([_r.permutation(256)] * 3).astype(np.int64)
_G = np.array([[1, 1, 0], [-1, 1, 0], [1, -1, 0], [-1, -1, 0], [1, 0, 1], [-1, 0, 1], [1, 0, -1], [-1, 0, -1],
               [0, 1, 1], [0, -1, 1], [0, 1, -1], [0, -1, -1], [1, 1, 0], [-1, 1, 0], [0, -1, 1], [0, -1, -1]], np.float64)


def perlin(p):
    p = np.asarray(p, np.float64)
    i = np.floor(p).astype(np.int64)
    f = p - i
    i &= 255
    u = f * f * f * (f * (f * 6 - 15) + 10)
    x, y, z = i[..., 0], i[..., 1], i[..., 2]

    def g(dx, dy, dz):
        d = _G[_P[_P[_P[x + dx] + y + dy] + z + dz] & 15]
        return d[..., 0] * (f[..., 0] - dx) + d[..., 1] * (f[..., 1] - dy) + d[..., 2] * (f[..., 2] - dz)

    lerp = lambda a, b, t: a + (b - a) * t
    a = lerp(lerp(g(0, 0, 0), g(1, 0, 0), u[..., 0]), lerp(g(0, 1, 0), g(1, 1, 0), u[..., 0]), u[..., 1])
    b = lerp(lerp(g(0, 0, 1), g(1, 0, 1), u[..., 0]), lerp(g(0, 1, 1), g(1, 1, 1), u[..., 0]), u[..., 1])
    return lerp(a, b, u[..., 2]) * 1.1


# ---------------------------------------------------------------- parts
def part(P, I, c, gloss=0.0, glow=0.0, crease=None, N=None):
    """crease: the angle (degrees) from which an edge is sharp (None: all smooth)."""
    P = np.asarray(P, np.float64).reshape(-1, 3)
    I = np.asarray(I, np.int64).reshape(-1, 3)
    C = np.broadcast_to(np.asarray(c, np.float64), (len(P), 3)).copy()
    S = np.zeros((len(P), 2))
    S[:, 0] = gloss
    S[:, 1] = glow
    a, b, d = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
    ok = np.linalg.norm(np.cross(b - a, d - a), axis=1) > 1e-10
    I = I[ok]
    if N is None and crease is not None:
        return sharp(P, I, C, S, crease)
    return dict(p=P, n=smooth_normals(P, I) if N is None else norm(N), c=C, s=S, i=I, o=np.ones(len(I), bool))


def smooth_normals(P, I, weld=1e-5):
    q = np.round(P / weld).astype(np.int64)
    _, inv = np.unique(q, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
    N = np.zeros((inv.max() + 1, 3))
    for k in range(3):
        np.add.at(N, inv[I[:, k]], fn)
    return norm(N)[inv]


def sharp(P, I, C, S, deg):
    """Smooth, but an edge sharper than this stays an edge."""
    q = np.round(P / 1e-5).astype(np.int64)
    _, inv = np.unique(q, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])
    fu = norm(fn)
    at = [[] for _ in range(inv.max() + 1)]
    for t, tri in enumerate(I):
        for k in range(3):
            at[inv[tri[k]]].append(t)
    lim = np.cos(np.radians(deg))
    NN = np.zeros((len(I) * 3, 3))
    for t, tri in enumerate(I):
        for k in range(3):
            o = np.array(at[inv[tri[k]]])
            o = o[fu[o] @ fu[t] > lim]
            NN[t * 3 + k] = fn[o].sum(0)
    j = I.reshape(-1)
    return dict(p=P[j], n=norm(NN), c=C[j], s=S[j], i=np.arange(len(j)).reshape(-1, 3), o=np.ones(len(I), bool))


def decal(m):
    """Something flat lying on something else (dots, veins): it doesn't make
    what it lies on darker."""
    return dict(m, o=np.zeros(len(m["i"]), bool))


def merge(ms):
    out = dict(p=[], n=[], c=[], s=[], i=[], o=[])
    k = 0
    for m in ms:
        for q in "pncso":
            out[q].append(m[q])
        out["i"].append(m["i"] + k)
        k += len(m["p"])
    return {q: np.concatenate(v) for q, v in out.items()}


def move(m, M=None, t=(0, 0, 0)):
    M = np.eye(3) if M is None else np.asarray(M, np.float64)
    r = dict(m)
    r["p"] = m["p"] @ M.T + np.asarray(t, np.float64)
    r["n"] = norm(m["n"] @ np.linalg.inv(M))
    if np.linalg.det(M) < 0:
        r["i"] = m["i"][:, ::-1]
    return r


def rot(axis, a):
    c, s = np.cos(a), np.sin(a)
    if axis == "x":
        return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    if axis == "y":
        return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def turn_to(y, x=None):
    """Axes with Y this way (and X about that way), as columns."""
    y = norm(y)
    x = np.array([1.0, 0, 0]) if x is None else np.asarray(x, np.float64)
    if abs(norm(x) @ y) > 0.98:
        x = np.array([0, 0, 1.0])
    x = norm(x - y * (x @ y))
    return np.stack([x, y, np.cross(x, y)], 1)


def bez(*pts, n=24):
    """A Bezier line through any number of control points."""
    P = np.array(pts, np.float64)
    t = np.linspace(0, 1, n)
    Q = np.repeat(P[None], n, 0)
    while Q.shape[1] > 1:
        Q = Q[:, :-1] * (1 - t)[:, None, None] + Q[:, 1:] * t[:, None, None]
    return Q[:, 0]


def spline(pts, n=32):
    """A smooth line through these points (evenly spaced)."""
    P = np.asarray(pts, np.float64)
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for k in range(1, len(Q) - 2):
        t = np.linspace(0, 1, 24, endpoint=k == len(Q) - 3)[:, None]
        a, b, c, d = Q[k - 1], Q[k], Q[k + 1], Q[k + 2]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    L = np.vstack(out)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(L, axis=0), axis=1))])
    u = np.linspace(0, s[-1], n)
    return np.stack([np.interp(u, s, L[:, k]) for k in range(3)], 1)


def frames(pts, up=None):
    d = np.gradient(pts, axis=0)
    F = norm(d)
    ref = np.array([0, 0, 1.0]) if up is None else np.asarray(up, np.float64)
    if abs(F[0] @ ref) > 0.95:
        ref = np.array([1.0, 0, 0])
    U = [norm(np.cross(ref, F[0]))]
    for k in range(1, len(pts)):
        U.append(norm(U[-1] - F[k] * (U[-1] @ F[k])))
    U = np.array(U)
    return F, U, np.cross(F, U)


def grid(nu, nv, wrap):
    """Triangles of a grid of nu rows and nv columns (round: wrap)."""
    a = (np.arange(nu - 1)[:, None] * nv + np.arange(nv if wrap else nv - 1)[None]).reshape(-1)
    b = np.where((a % nv) == nv - 1, a - nv + 1, a + 1) if wrap else a + 1
    c, d = a + nv, b + nv
    return np.concatenate([np.stack([a, b, d], 1), np.stack([a, d, c], 1)])


def tube(pts, rad, segs, col, gloss=0.0, glow=0.0, flat=(1.0, 1.0), shape=None, twist=None, tip=0.6, foot=0.0, up=None, crease=None, angles=None):
    """Round along a line. rad: one or one per point; flat: how wide along its
    two sides; shape: a factor per (ring, angle); col: one color, per ring, or
    per (ring, angle); tip, foot: how round the ends close (0: open)."""
    pts = np.asarray(pts, np.float64)
    n = len(pts)
    rad = np.broadcast_to(np.asarray(rad, np.float64), (n,)).copy()
    F, U, V = frames(pts, up)
    th = np.arange(segs) * 2 * np.pi / segs if angles is None else np.asarray(angles, np.float64)
    A = th[None] + (0 if twist is None else np.asarray(twist, np.float64)[:, None])
    R = rad[:, None] * (1.0 if shape is None else shape)
    R = np.broadcast_to(R, (n, segs))
    P = pts[:, None] + (np.cos(A)[..., None] * U[:, None] * flat[0] + np.sin(A)[..., None] * V[:, None] * flat[1]) * R[..., None]
    col = np.asarray(col, np.float64)
    if col.ndim == 1:
        C = np.broadcast_to(col, (n, segs, 3))
    elif col.ndim == 2:
        C = np.broadcast_to(col[:, None], (n, segs, 3))
    else:
        C = col
    P = P.reshape(-1, 3)
    C = C.reshape(-1, 3)
    I = grid(n, segs, True)
    for end, how in ((n - 1, tip), (0, foot)):
        if how <= 0.0:
            continue
        s = 1.0 if end else -1.0
        # (a rounded end: one more ring, then a point)
        mid = pts[end] + F[end] * s * rad[end] * how * 0.62
        ring = mid + (P[end * segs:(end + 1) * segs] - pts[end]) * 0.68
        top = pts[end] + F[end] * s * rad[end] * how
        k0 = len(P)
        P = np.vstack([P, ring, top[None]])
        ce = C[end * segs:(end + 1) * segs]
        C = np.vstack([C, ce, ce.mean(0)[None]])
        a = end * segs + np.arange(segs)
        b = end * segs + (np.arange(segs) + 1) % segs
        c, d = k0 + np.arange(segs), k0 + (np.arange(segs) + 1) % segs
        q = np.concatenate([np.stack([a, b, d], 1), np.stack([a, d, c], 1), np.stack([c, d, np.full(segs, k0 + segs)], 1)])
        I = np.vstack([I, q if end else q[:, ::-1]])
    if angles is not None and angles[1] < angles[0]:
        I = I[:, ::-1]
    return part(P, I, C, gloss, glow, crease)


def icosphere(sub):
    t = (1 + 5 ** 0.5) / 2
    V = [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]
    F = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
         [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
    V = [list(norm(v)) for v in V]
    for _ in range(sub):
        seen, G = {}, []

        def half(a, b):
            k = (min(a, b), max(a, b))
            if k not in seen:
                V.append(list(norm(np.array(V[a]) + np.array(V[b]))))
                seen[k] = len(V) - 1
            return seen[k]
        for a, b, c in F:
            x, y, z = half(a, b), half(b, c), half(c, a)
            G += [[a, x, z], [b, y, x], [c, z, y], [x, y, z]]
        F = G
    return np.array(V), np.array(F)


def ball(at, r, col, sub=2, gloss=0.0, glow=0.0, bump=None):
    D, I = icosphere(sub)
    r = np.broadcast_to(np.asarray(r, np.float64), (3,))
    k = 1.0 if bump is None else bump(D)
    P = D * r * (k[:, None] if np.ndim(k) else k)
    c = col(D) if callable(col) else col
    return part(P + np.asarray(at, np.float64), I, c, gloss, glow)


def fluff(at, r, sub=3, seed=0.0, lump=0.22, freq=3.4, col=("#d9dde6", "#ffffff")):
    """A fluffy white ball (a pompom, snow): soft lumps all over."""
    def h(D):
        a = np.abs(perlin(D * freq + seed)) * 1.7
        b = np.abs(perlin(D * freq * 2.1 + seed * 1.7 + 5.0)) * 1.4
        return np.clip(1.0 - a, 0, 1) * 0.65 + np.clip(1.0 - b, 0, 1) * 0.35
    return ball(at, r, lambda D: mix(hexc(col[0]), hexc(col[1]), np.clip(h(D) * 1.35 - 0.1, 0, 1)), sub, bump=lambda D: 1.0 - lump + lump * 2.0 * h(D))


def revolve(prof, segs, col, gloss=0.0, glow=0.0, crease=40, at=(0, 0, 0), M=None):
    """Turned round the Y axis: prof [(radius, y), ...] from the bottom up."""
    prof = np.asarray(prof, np.float64)
    th = np.arange(segs) * 2 * np.pi / segs
    n = len(prof)
    P = np.stack([np.cos(th)[None] * prof[:, :1], np.broadcast_to(prof[:, 1:2], (n, segs)), -np.sin(th)[None] * prof[:, :1]], -1)
    col = np.asarray(col, np.float64)
    C = np.broadcast_to(col if col.ndim == 1 else col[:, None], (n, segs, 3))
    m = part(P.reshape(-1, 3), grid(n, segs, True), C.reshape(-1, 3), gloss, glow, crease)
    return move(m, M, at)


def sheet(P, C, thick, edge=None, gloss=0.0, back=None, wrap=False):
    """A cloth or leaf from a grid of points (rows, columns), this thick: both
    faces and its edges. Its front is where columns x rows points."""
    nu, nv = P.shape[:2]
    I = grid(nu, nv, wrap)
    Q = P.reshape(-1, 3)
    N = smooth_normals(Q, I)
    C = np.broadcast_to(np.asarray(C, np.float64) if np.ndim(C) > 1 else np.broadcast_to(np.asarray(C), (nu, nv, 3)), (nu, nv, 3)).reshape(-1, 3)
    B = C * 0.72 if back is None else np.broadcast_to(back, C.shape) if np.ndim(back) == 1 else back.reshape(-1, 3)
    th = np.broadcast_to(np.asarray(thick, np.float64), (nu, nv)).reshape(-1, 1)
    top = part(Q + N * th * 0.5, I, C, gloss, N=N)
    bot = part(Q - N * th * 0.5, I[:, ::-1], B, gloss, N=-N)
    idx = np.arange(nu * nv).reshape(nu, nv)
    rim = [idx[0], idx[-1][::-1]] if wrap else [np.concatenate([idx[0], idx[1:, -1], idx[-1, -2::-1], idx[-2:0:-1, 0]])]
    out = [top, bot]
    for line in rim:
        nxt = np.roll(line, -1)
        k = len(line)
        ec = C[line] * 0.9 if edge is None else np.broadcast_to(edge, (k, 3))
        E = np.concatenate([Q[line] + N[line] * th[line] * 0.5, Q[line] - N[line] * th[line] * 0.5])
        a, b = np.arange(k), (np.arange(k) + 1) % k
        J = np.concatenate([np.stack([a, a + k, b], 1), np.stack([b, a + k, b + k], 1)])
        out.append(part(E, J, np.concatenate([ec, ec]), gloss))
    return merge(out)


# ------------------------------------------------- soft shadows, file
def head_ball():
    D, I = icosphere(4)
    return D * (HEAD + 0.008), I


def bake(m, low=0.5, far=0.3, rays=160, gain=1.0):
    """Where things are close together it's darker: written into the colors."""
    import trimesh
    H, HI = head_ball()
    V = np.concatenate([m["p"], H])
    J = np.concatenate([m["i"][m["o"]], HI + len(m["p"])])
    mesh = trimesh.Trimesh(V, J, process=False)
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    ri = RayMeshIntersector(mesh)
    P, N = m["p"], m["n"]
    k = np.arange(rays) + 0.5
    r = np.sqrt(k / rays)
    a = k * 2.399963
    L = np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - k / rays)], 1)
    x = norm(np.cross(N, np.where(np.abs(N[:, :1]) > 0.8, np.array([[0, 1.0, 0]]), np.array([[1.0, 0, 0]]))))
    y = np.cross(N, x)
    occ = np.zeros(len(P))
    step = max(1, 1500000 // rays)
    for s in range(0, len(P), step):
        e = min(len(P), s + step)
        D = L[None, :, 0, None] * x[s:e, None] + L[None, :, 1, None] * y[s:e, None] + L[None, :, 2, None] * N[s:e, None]
        O = np.repeat(P[s:e, None] + N[s:e, None] * 0.0025, rays, 1).reshape(-1, 3)
        D = D.reshape(-1, 3)
        hit, ray, _ = ri.intersects_location(O, D, multiple_hits=False)
        d = np.linalg.norm(hit - O[ray], axis=1)
        w = np.zeros(len(O))
        w[ray] = np.clip(1 - d / far, 0, 1) ** 0.7
        occ[s:e] = w.reshape(e - s, rays).mean(1)
    ao = np.clip(1 - occ * gain, 0, 1)
    # (sitting on a ball it's never quite open: that counts as open)
    k = low + (1 - low) * smooth(0.0, 1.0, np.clip(ao * 1.22, 0, 1)) ** 0.8
    # (shade is a little bluer and deeper, not just gray)
    tint = np.stack([k ** 1.12, k ** 1.06, k ** 0.94], 1)
    lit = np.clip(m["s"][:, 1:2], 0, 1)
    r = dict(m)
    r["c"] = m["c"] * (tint * (1 - lit) + lit)
    r["ao"] = ao
    return r


def tidy(m, inside=0.318):
    """Without what's inside the head (nobody sees it), and no lonely points."""
    I = m["i"]
    d = np.linalg.norm(m["p"], axis=1)
    keep = ~(d[I] < inside).all(1)
    I, o = I[keep], m["o"][keep]
    use = np.unique(I)
    to = np.full(len(m["p"]), -1)
    to[use] = np.arange(len(use))
    r = {q: v[use] for q, v in m.items() if q not in "io"}
    r["i"] = to[I]
    # (the same point twice counts once)
    key = np.round(np.concatenate([r["p"] * 1e5, r["n"] * 200, r["c"] * 255, r["s"] * 255], 1)).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    r = {q: (v[first] if q != "i" else inv[v]) for q, v in r.items()}
    I = r["i"]
    ok = (I[:, 0] != I[:, 1]) & (I[:, 1] != I[:, 2]) & (I[:, 0] != I[:, 2])
    r["i"], r["o"] = I[ok], o[ok]
    return r


def write(path, hats):
    """raw floats and ints, one after the other, and a list of what's where"""
    info, at = [], 0
    with open(path + ".bin", "wb") as f:
        for name, m in hats.items():
            nv, nt = len(m["p"]), len(m["i"])
            c = np.clip(m["c"], 0, 1)
            for a in (m["p"], m["n"], c, m["s"]):
                f.write(a.astype("<f4").tobytes())
            # (Godot's front: the side where the corners go clockwise)
            f.write(m["i"][:, ::-1].astype("<i4").tobytes())
            info.append(dict(name=name, points=nv, tris=nt, at=at))
            at += nv * 11 * 4 + nt * 12
    json.dump(info, open(path + ".json", "w"))
    return info
