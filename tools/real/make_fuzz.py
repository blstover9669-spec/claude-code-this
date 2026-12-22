#!/usr/bin/env python3
"""REAL SCRAMBLE (SteamVR copy): sculpts the realistic fuzz: its body with a
muzzle, nose, cheeks and eye sockets, eyeballs with eyelids, a mouth, and paws
with pads and claws. The same size and places as the normal fuzz, so hats,
badges and hands still fit. Writes <out>.bin/.json for build_map.gd.
Usage: python3 tools/real/make_fuzz.py <out>

Points' paint: r how long the fur is there, g what it is (0 skin and fur,
0.33 pad, 0.66 claw, 1 nose), b lighter belly, a shade in the creases.
"""
import os
import sys

import fast_simplification
import numpy as np
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meshlib import Surf, face_normals, norm, perlin, smooth, smooth_normals, write  # noqa: E402

OUT = sys.argv[1]


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def ell(p, c, r):
    q = (p - np.array(c)) / np.array(r)
    k0 = np.linalg.norm(q, axis=-1)
    k1 = np.linalg.norm(q / np.array(r), axis=-1)
    return np.where(k1 > 1e-9, k0 * (k0 - 1) / np.maximum(k1, 1e-9), -min(r))


def cap(p, a, b, ra, rb):
    a, b = np.array(a), np.array(b)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - ab * t[..., None], axis=-1) - (ra + (rb - ra) * t)


def carve(f, lo, hi, step, faces):
    """A shape (how far each point is from it) as a mesh of about `faces`."""
    n = [int((hi[k] - lo[k]) / step) + 1 for k in range(3)]
    ax = [lo[k] + np.arange(n[k]) * step for k in range(3)]
    G = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    v = f(G.reshape(-1, 3)).reshape(n)
    P, I, _, _ = measure.marching_cubes(v, 0.0, spacing=(step,) * 3)
    P = P + np.array(lo)
    # (facing out)
    if (face_normals(P, I) * (P[I[:, 0]] - P.mean(0))).sum() < 0:
        I = I[:, ::-1]
    r = 1 - faces / len(I)
    if r > 0:
        P, I = fast_simplification.simplify(P.astype(np.float32), I.astype(np.int32), target_reduction=float(r))
    P, I = np.asarray(P, np.float64), np.asarray(I, np.int64)
    # back onto the shape, with its own exact directions
    e = 0.0006
    for _ in range(2):
        P = P - grad(f, P, e) * f(P)[:, None]
    return P, I, grad(f, P, e)


def grad(f, P, e):
    g = np.stack([f(P + np.eye(3)[k] * e) - f(P - np.eye(3)[k] * e) for k in range(3)], 1)
    return norm(g)


def hollow(f, P, N, d):
    """How closed-in a point is (creases): 0 deep in one, 1 out in the open."""
    return np.clip(f(P + N * d) / d, 0, 1)


parts = {}


def put(name, P, N, I, c, uv=None):
    s = Surf()
    s.add(dict(p=P, n=N, i=I, c=np.stack([np.broadcast_to(np.asarray(q, np.float64), (len(P),)) for q in c], 1), uv=np.zeros((len(P), 2)) if uv is None else uv))
    parts[name] = s.done()
    print("%-12s %6d points %6d triangles" % (name, len(P), len(I)))


# ------------------------------------------------------------------- body
EYE = [(0.112, 0.078, 0.276), (-0.112, 0.078, 0.276)]
EYE_R = 0.053
NOSE = (0.0, 0.004, 0.372)


def body(p):
    d = np.linalg.norm(p - np.array([0, -0.004, -0.006]), axis=-1) - 0.318
    d = d + 0.006 * perlin(p * 5.0)
    d = smin(d, ell(p, (0, -0.048, 0.262), (0.122, 0.088, 0.108)), 0.055)
    m = p * np.array([1, 1, 1.0])
    m = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
    d = smin(d, ell(m, (0.150, -0.062, 0.212), (0.085, 0.080, 0.090)), 0.06)
    # brows
    d = smin(d, ell(m, (0.108, 0.146, 0.262), (0.070, 0.026, 0.046)), 0.032)
    # sockets for the eyes
    d = smax(d, -(np.linalg.norm(m - np.array(EYE[0]), axis=-1) - (EYE_R + 0.0035)), 0.010)
    # the nose, its nostrils, and the line down to the mouth
    d = smin(d, nose(p), 0.007)
    d = smax(d, -cap(p, (0, -0.026, 0.392), (0, -0.074, 0.380), 0.0045, 0.0035), 0.006)
    # the mouth: a shallow smile
    x = p[..., 0]
    line = -0.082 + 1.9 * x * x
    s = np.sqrt((p[..., 1] - line) ** 2 + np.maximum(np.abs(x) - 0.058, 0) ** 2) - 0.0055
    s = np.where(p[..., 2] > 0.28, s, 0.05)
    d = smax(d, -s, 0.008)
    return d


def nose(p):
    d = ell(p, NOSE, (0.034, 0.024, 0.024))
    d = smin(d, ell(p, (0, -0.012, 0.374), (0.020, 0.018, 0.020)), 0.012)
    m = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
    d = smax(d, -ell(m, (0.0165, -0.004, 0.394), (0.0072, 0.0056, 0.010)), 0.004)
    return d


P, I, N = carve(body, (-0.37, -0.37, -0.37), (0.37, 0.37, 0.45), 0.0062, 15000)
m = np.stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]], 1)
dn = nose(P)
is_nose = smooth(0.0035, 0.0008, dn)
de = np.linalg.norm(m - np.array(EYE[0]), axis=1) - EYE_R
line = np.abs(P[:, 1] - (-0.082 + 1.9 * P[:, 0] ** 2)) + np.maximum(np.abs(P[:, 0]) - 0.062, 0)
lip = np.where(P[:, 2] > 0.27, smooth(0.020, 0.006, line), 0)
face = smooth(0.16, 0.34, P[:, 2]) * smooth(0.26, 0.10, np.hypot(P[:, 0], P[:, 1] + 0.01))
fur = 1.0 - 0.62 * face
fur = np.minimum(fur, 0.10 + 0.9 * smooth(0.004, 0.075, de))
fur = np.minimum(fur, 0.05 + 0.95 * smooth(0.004, 0.060, dn))
fur = np.minimum(fur, 0.12 + 0.88 * smooth(0.010, 0.050, line + (P[:, 2] < 0.27) * 0.2))
fur = fur * (1 - is_nose) * (1 - lip * 0.8)
belly = smooth(0.05, 0.30, P[:, 2]) * smooth(0.05, -0.22, P[:, 1])
muzzle = smooth(0.24, 0.33, P[:, 2]) * smooth(0.16, 0.06, np.hypot(P[:, 0], P[:, 1] + 0.05))
put("q2_fuzz", P, N, I, (fur, is_nose, np.maximum(belly * 0.8, muzzle * 0.95), 0.25 + 0.75 * hollow(body, P, N, 0.022)))

# -------------------------------------------------------------- an eyeball
seg, rows = 40, 26
u = np.linspace(0, 2 * np.pi, seg + 1)
v = np.linspace(0, np.pi, rows + 1)
V, U = np.meshgrid(v, u, indexing="ij")
D = np.stack([np.sin(V) * np.cos(U), np.sin(V) * np.sin(U), np.cos(V)], -1).reshape(-1, 3)
# (the clear front bulges out a little)
ang = np.arccos(np.clip(D[:, 2], -1, 1))
rr = EYE_R * (1 + 0.060 * smooth(0.72, 0.30, ang))
P = D * rr[:, None]
a = (np.arange(rows)[:, None] * (seg + 1) + np.arange(seg)[None]).reshape(-1)
I = np.concatenate([np.stack([a, a + seg + 1, a + seg + 2], 1), np.stack([a, a + seg + 2, a + 1], 1)])
I = I[np.linalg.norm(face_normals(P, I), axis=1) > 1e-12]
put("q3_eye", P, smooth_normals(P, I), I, (0.0, 0.0, 0.0, 1.0), uv=np.stack([D[:, 0], D[:, 1]], 1))


def lid(up):
    """An eyelid: part of a ball just over the eye; it turns to blink."""
    nu, nv = 28, 12
    P, uv, c = [], [], []
    for i in range(nu + 1):
        s = (i / nu * 2 - 1) * 0.985
        x = np.sin(s * np.radians(86))
        w = np.sqrt(max(0.0, 1 - x * x))
        f0 = np.radians(31) * np.sqrt(max(0.0, 1 - (s / 0.985) ** 2)) ** 0.85 if up else np.radians(33) * np.sqrt(max(0.0, 1 - (s / 0.985) ** 2)) ** 0.85
        for j in range(nv + 1):
            t = j / nv
            f = f0 + (np.radians(125) - f0) * t
            r = EYE_R * (1.045 + 0.085 * smooth(0.0, 0.30, t) + 0.018 * smooth(0.10, 0.0, t))
            P.append((x * r, (np.sin(f) if up else -np.sin(f)) * w * r, np.cos(f) * w * r))
            uv.append((s, t))
            c.append((0.10 + 0.25 * smooth(0.12, 0.6, t), 0.0, 0.0, smooth(0.0, 0.16, t)))
    P, uv, c = np.array(P), np.array(uv), np.array(c)
    w = nv + 1
    a = (np.arange(nu)[:, None] * w + np.arange(nv)[None]).reshape(-1)
    I = np.concatenate([np.stack([a, a + 1, a + w + 1], 1), np.stack([a, a + w + 1, a + w], 1)])
    if (face_normals(P, I) * P[I[:, 0]]).sum() < 0:
        I = I[:, ::-1]
    I = I[np.linalg.norm(face_normals(P, I), axis=1) > 1e-13]
    return P, smooth_normals(P, I), I.copy(), c, uv


for nm, up in (("q4_lid", True), ("q5_lid", False)):
    P, N, I, c, uv = lid(up)
    put(nm, P, N, I, (c[:, 0], c[:, 1], c[:, 2], c[:, 3]), uv)

# the open mouth (round its own middle; the game stretches it as they talk)
nu, nv = 30, 8
P, uv = [np.array([0, 0, 0.0])], [(0.0, 0.0)]
for j in range(1, nv + 1):
    for i in range(nu):
        a = i / nu * 2 * np.pi
        x, y = np.cos(a) * j / nv, np.sin(a) * j / nv
        P.append(np.array([x * 0.046, y * 0.013 + 1.9 * (x * 0.046) ** 2, 0.0]))
        uv.append((x, y))
P = np.array(P)
# (it lies on the muzzle)
at = np.array([0, -0.082, 0.0])
z = np.full(len(P), 0.42)
for _ in range(60):
    q = P + at
    q[:, 2] = z
    z = z - np.maximum(ell(q, (0, -0.048, 0.262), (0.122, 0.088, 0.108)), -0.02) * 0.7
P[:, 2] = z + 0.0012
I = [(0, 1 + i, 1 + (i + 1) % nu) for i in range(nu)]
for j in range(nv - 1):
    b0, b1 = 1 + j * nu, 1 + (j + 1) * nu
    I += [(b0 + i, b1 + i, b1 + (i + 1) % nu) for i in range(nu)] + [(b0 + i, b1 + (i + 1) % nu, b0 + (i + 1) % nu) for i in range(nu)]
I = np.array(I)
if face_normals(P, I)[:, 2].sum() < 0:
    I = I[:, ::-1].copy()
put("q6_mouth", P, smooth_normals(P, I), I, (0.0, 0.0, 0.0, 1.0), uv=np.array(uv))


# ------------------------------------------------------------------- paws
def paw(p, parts_only=None):
    """A right paw: its palm faces -X, three fingers hang down and curl in."""
    d = ell(p, (0.007, 0.012, 0.0), (0.040, 0.047, 0.057))
    d = smin(d, cap(p, (0.008, 0.030, 0.0), (0.010, 0.060, 0.002), 0.036, 0.030), 0.025)
    for i in range(3):
        z = -0.040 + i * 0.040
        dn = 0.030 - abs(i - 1) * 0.006
        a, b, c = (0.010, -0.014, z), (0.004, -0.030 - dn * 0.75, z * 1.16), (-0.022, -0.038 - dn * 1.55, z * 1.26)
        f = smin(cap(p, a, b, 0.0205, 0.0180), cap(p, b, c, 0.0182, 0.0150), 0.006)
        f = smin(f, np.linalg.norm(p - np.array(b) - np.array([0.003, 0, 0]), axis=-1) - 0.0185, 0.006)
        d = smin(d, f, 0.010)
    return smin(d, pads(p), 0.004)


def pads(p):
    d = ell(p, (-0.0285, 0.004, 0.0), (0.0125, 0.027, 0.036))
    d = smin(d, ell(p, (-0.0285, -0.018, 0.0), (0.011, 0.012, 0.030)), 0.008)
    for i in range(3):
        z = -0.040 + i * 0.040
        dn = 0.030 - abs(i - 1) * 0.006
        d = np.minimum(d, ell(p, (-0.0330, -0.037 - dn * 1.52, z * 1.26), (0.0085, 0.0125, 0.0115)))
        d = np.minimum(d, ell(p, (-0.0135, -0.026 - dn * 0.70, z * 1.14), (0.0075, 0.0100, 0.0115)))
    return d


def claws(p):
    d = np.full(p.shape[:-1], 9.0)
    for i in range(3):
        z = -0.040 + i * 0.040
        dn = 0.030 - abs(i - 1) * 0.006
        a = np.array([-0.012, -0.050 - dn * 1.55, z * 1.28])
        d = np.minimum(d, smin(cap(p, a, a + [-0.013, -0.0085, z * 0.02], 0.0056, 0.0040), cap(p, a + [-0.013, -0.0085, z * 0.02], a + [-0.0235, -0.0100, z * 0.03], 0.0040, 0.0008), 0.003))
    return d


def finish_paw(f, pad, claw, lo, hi, step, faces, name, mirror):
    P, I, N = carve(lambda q: np.minimum(f(q), claw(q)), lo, hi, step, faces)
    dp, dc = pad(P), claw(P)
    df = f(P)
    is_claw = smooth(0.0006, -0.0002, dc - np.minimum(df, 9))
    is_pad = smooth(0.0022, 0.0004, dp) * (1 - is_claw)
    fur = smooth(0.0010, 0.0125, dp) * (1 - is_claw) * smooth(0.0, 0.012, dc)
    g = np.maximum(is_pad * 0.33, is_claw * 0.66)
    sh = 0.3 + 0.7 * hollow(f, P, N, 0.009)
    put(name, P, N, I, (fur, g, 0.0, sh))
    if mirror:
        put(mirror, P * [-1, 1, 1], N * [-1, 1, 1], I[:, ::-1].copy(), (fur, g, 0.0, sh))


finish_paw(paw, pads, claws, (-0.075, -0.115, -0.085), (0.065, 0.105, 0.085), 0.00165, 9000, "q7_pawr", "q8_pawl")


def bpaw(p):
    """A shrmonk's bigger paw: the palm faces down, the fingers point to +Z."""
    d = ell(p, (0, 0.004, -0.008), (0.078, 0.052, 0.074))
    for i in range(3):
        x = -0.050 + i * 0.050
        L = 0.012 - abs(i - 1) * 0.004
        a, b, c = (x, 0.004, 0.030), (x * 1.06, 0.002, 0.072 + L), (x * 1.10, -0.026, 0.094 + L)
        f = smin(cap(p, a, b, 0.0265, 0.0235), cap(p, b, c, 0.0235, 0.0195), 0.008)
        d = smin(d, f, 0.014)
    t = smin(cap(p, (-0.062, 0.004, -0.004), (-0.088, 0.0, 0.030), 0.024, 0.021), cap(p, (-0.088, 0.0, 0.030), (-0.088, -0.012, 0.054), 0.021, 0.017), 0.008)
    d = smin(d, t, 0.016)
    return smin(d, bpads(p), 0.005)


def bpads(p):
    d = ell(p, (0, -0.040, 0.004), (0.046, 0.0145, 0.036))
    for i in range(3):
        x = -0.050 + i * 0.050
        L = 0.012 - abs(i - 1) * 0.004
        d = np.minimum(d, ell(p, (x * 1.10, -0.043, 0.093 + L), (0.0145, 0.0095, 0.0155)))
    return np.minimum(d, ell(p, (-0.088, -0.028, 0.052), (0.0125, 0.0085, 0.0135)))


def bclaws(p):
    d = np.full(p.shape[:-1], 9.0)
    for i in range(3):
        x = -0.050 + i * 0.050
        L = 0.012 - abs(i - 1) * 0.004
        a = np.array([x * 1.11, -0.014, 0.106 + L])
        d = np.minimum(d, smin(cap(p, a, a + [0, -0.010, 0.012], 0.0072, 0.0050), cap(p, a + [0, -0.010, 0.012], a + [0, -0.024, 0.018], 0.0050, 0.0010), 0.004))
    return d


finish_paw(bpaw, bpads, bclaws, (-0.125, -0.075, -0.095), (0.100, 0.075, 0.150), 0.0024, 9000, "q9_bpaw", None)
print("%.2f MB" % (write(OUT, parts) / 1e6))
