"""The new map's hats (build 91): horns, hair, leaf, bow, antenna, Santa hat,
candy cane and the roles' cap. Each one is a single solid thing that sits on
the fuzz's head. (The shroom hat stays the old one, only bigger: Level.)

  python3 tools/hats/make_hats.py OUT        writes OUT.bin and OUT.json
  then tools/hats/pack.gd makes quest/data/hats/*.res out of them"""
import sys

import numpy as np

from hatlib import *

GOLD = hexc("#f5b730")
RNG = np.random.default_rng(5)


def on_head(d, r):
    return norm(np.asarray(d, np.float64)) * r


# ------------------------------------------------------------------ horns
def horns():
    """Two big ridged horns growing out of gold rings on a leather band."""
    out = []
    lean = 0.27
    mid, side = np.array([0, np.cos(lean), np.sin(lean)]), np.array([1.0, 0, 0])
    arc = lambda a: np.cos(a)[:, None] * mid + np.sin(a)[:, None] * side
    A = 0.74
    a = np.linspace(-A, A, 23)
    D = arc(a)
    fwd = norm(np.cross(D, np.gradient(D, axis=0)))
    # the band: leather, a gold edge on each side
    v = np.linspace(-1, 1, 5)
    P = D[:, None] * (0.396 + 0.006 * (1 - v[None, :, None] ** 2)) + fwd[:, None] * v[None, :, None] * 0.036
    out.append(sheet(P[:, ::-1], hexc("#8a5431"), 0.024, back=hexc("#5b341c")))
    for s in (-1, 1):
        out.append(tube(D * 0.4 + fwd * 0.038 * s, 0.0085, 6, GOLD, gloss=0.8, tip=0, foot=0))
    # studs along it, and a gem in the middle
    for b in (-0.46, -0.24, 0.24, 0.46):
        d = arc(np.array([b]))[0]
        out.append(ball(d * 0.41, (0.012, 0.012, 0.012), GOLD, 1, gloss=0.8))
    M = turn_to(mid, side)
    out.append(revolve([(0.0, -0.01), (0.034, -0.01), (0.036, 0.008), (0.029, 0.014)], 12, GOLD, gloss=0.8, at=mid * 0.408, M=M))
    out.append(revolve([(0.029, 0.008), (0.027, 0.02), (0.017, 0.032), (0.0, 0.034)], 8, np.array([hexc(c) for c in ("#0ca678", "#20c997", "#63e6be", "#96f2d7")]), gloss=1.0, glow=0.15, crease=20, at=mid * 0.408, M=M))
    for s in (1, -1):
        d = arc(np.array([A * 0.97]))[0]
        pts = spline([d * 0.30, d * 0.42, (0.372, 0.43, 0.105), (0.405, 0.555, 0.085), (0.365, 0.675, 0.075), (0.265, 0.745, 0.095), (0.185, 0.735, 0.125)], 46)
        t = np.linspace(0, 1, 46)
        r = 0.083 * (1 - t) ** 0.72 + 0.004
        # ridges: fat rings with a groove between them, flatter towards the tip
        w = t * 9.6
        ridge = np.abs(np.sin(np.pi * w)) ** 0.6 * (1 - smooth(0.6, 0.86, t))
        r = r * (0.915 + 0.13 * ridge)
        col = ramp([(0, "#f3dfb6"), (0.35, "#f6e6c4"), (0.6, "#e2b77c"), (0.82, "#9a5f35"), (1, "#4c2b1b")], t)
        col = mix(col * np.array([0.72, 0.6, 0.46]), col, np.clip(ridge + smooth(0.55, 0.8, t), 0, 1))
        # (they turn a little: the ridges run round at a slant)
        th = np.arange(10) * 2 * np.pi / 10
        slant = 1 + 0.02 * np.cos(th)[None]
        h = tube(pts, r, 10, col, gloss=0.28, tip=1.0, foot=0, shape=np.repeat(slant, 46, 0))
        k = int(np.argmin(np.abs(np.linalg.norm(pts, axis=1) - 0.402)))
        F = norm(np.gradient(pts, axis=0))[k]
        ring = revolve([(0.079, -0.026), (0.1, -0.02), (0.106, 0.0), (0.1, 0.016), (0.084, 0.02), (0.074, 0.012)], 16, GOLD, gloss=0.8, at=pts[k], M=turn_to(F, side))
        both = merge([h, ring])
        out.append(both if s > 0 else move(both, np.diag([-1.0, 1, 1])))
    return merge(out)


# ------------------------------------------------------------------- hair
def lock(d, tip, wide, high, tone):
    """One thick lock of hair: from the head at d, up over a bend, to its tip."""
    d, tip = norm(d), np.asarray(tip, np.float64)
    n = 7
    p1 = d * (0.41 + high)
    p2 = p1 * 0.42 + tip * 0.58 + norm(p1 + tip) * high * 0.7
    L = bez(d * 0.31, p1, p2, tip, n=n)
    t = np.linspace(0, 1, n)
    r = wide * (0.8 + 0.3 * np.sin(np.pi * np.clip(t * 1.15, 0, 1))) * np.clip(1 - t, 0, 1) ** 0.6 + 0.002
    # (flat like a blade, with a ridge along its back)
    F, U, V = frames(L, up=d)
    # which side of it looks away from the head
    away = np.sign(np.sum(V * norm(L), 1).mean())
    # (strands: grooves along the side you see)
    deg = np.array([0, 38, 65, 90, 115, 142, 180, 270]) * away
    segs = len(deg)
    th = np.radians(deg)
    deep = np.array([1.0, 1.0, 0.9, 1.1, 0.9, 1.0, 1.0, 0.8])
    dark = np.array([0.88, 1.03, 0.8, 1.08, 0.8, 1.03, 0.88, 0.8])
    base = ramp([(0, "#cf5a12"), (0.3, "#f47a1c"), (0.68, "#ff9a34"), (1, "#ffd07a")], t) * tone
    col = np.clip(base[:, None] * dark[None, :, None], 0, 1)
    return tube(L, r, segs, col, gloss=0.2, flat=(1.0, 0.54), shape=np.repeat(deep[None], n, 0), tip=0, foot=0, up=d, angles=th)


def polar(theta, phi):
    """down from the top, and round (0: the front, 90: its left, +X)"""
    a, b = np.radians(theta), np.radians(phi)
    return np.array([np.sin(a) * np.sin(b), np.cos(a), np.sin(a) * np.cos(b)])


def hair():
    """A whole head of wild ginger hair."""
    out = []
    # the skin of hair under it all
    nr, ns = 9, 28
    P, C = [], []
    for i in range(nr):
        for j in range(ns):
            f = 360.0 * j / ns
            edge = 55 + 5.5 * np.sin(np.radians(f * 5)) + 3 * np.sin(np.radians(f * 8 + 40)) - 14 * np.exp(-((((f + 180) % 360) - 180) / 55.0) ** 2)
            t = i / (nr - 1)
            P.append(polar(max(0.05, edge * t), f) * (0.4 - 0.054 * t ** 5))
            C.append(mix(hexc("#b84c0c"), hexc("#e06a14"), t))
    out.append(part(np.array(P), grid(nr, ns, True)[:, ::-1], np.array(C), 0.1))
    for (a, f), tip, w, h in (
            # the back and the sides lie on the head, only their tips flick out
            ((34, 155), (0.21, 0.035, -0.405), 0.108, 0.0), ((34, -160), (-0.2, 0.025, -0.41), 0.108, 0.0), ((28, 178), (0.01, 0.095, -0.465), 0.108, 0.01),
            ((36, 120), (0.415, 0.06, -0.17), 0.102, 0.0), ((36, -118), (-0.41, 0.055, -0.15), 0.102, 0.0),
            ((32, 86), (0.44, 0.115, 0.045), 0.1, 0.0), ((32, -82), (-0.44, 0.115, 0.07), 0.1, 0.0),
            ((30, 135), (0.32, 0.05, -0.31), 0.1, 0.004), ((30, -138), (-0.32, 0.05, -0.3), 0.1, 0.004),
            ((33, 104), (0.45, 0.07, -0.06), 0.098, 0.0), ((33, -100), (-0.445, 0.07, -0.04), 0.098, 0.0),
            # a second layer over them
            ((20, 178), (0.03, 0.27, -0.47), 0.112, 0.02), ((20, 125), (0.42, 0.33, -0.21), 0.108, 0.018), ((20, -122), (-0.4, 0.35, -0.2), 0.108, 0.018),
            ((22, 92), (0.475, 0.315, 0.03), 0.11, 0.015), ((22, -100), (-0.455, 0.335, -0.02), 0.11, 0.015),
            ((22, 150), (0.31, 0.29, -0.375), 0.11, 0.015), ((22, -145), (-0.29, 0.31, -0.375), 0.11, 0.015),
            # the fringe, swept to one side
            ((25, -58), (-0.2, 0.236, 0.375), 0.096, 0.01), ((18, -28), (0.0, 0.222, 0.43), 0.104, 0.015),
            ((18, 12), (0.18, 0.234, 0.4), 0.104, 0.015), ((24, 48), (0.335, 0.25, 0.28), 0.1, 0.01),
            # and the big ones on top, blown over to that side too
            ((14, -125), (-0.13, 0.62, -0.13), 0.11, 0.05), ((12, 170), (0.23, 0.6, -0.19), 0.114, 0.05),
            ((10, -80), (0.06, 0.665, 0.05), 0.118, 0.07), ((10, 40), (0.36, 0.55, 0.13), 0.118, 0.055), ((13, -10), (0.17, 0.575, 0.34), 0.116, 0.07)):
        out.append(lock(polar(a, f), tip, w * RNG.uniform(0.92, 1.06), h, 1 + RNG.uniform(-0.05, 0.05)))
    for (a, f), tip, w, h in (((20, -8), (0.085, 0.262, 0.44), 0.05, 0.03), ((22, -44), (-0.115, 0.27, 0.41), 0.05, 0.03), ((22, 34), (0.27, 0.285, 0.36), 0.052, 0.03),
                              ((26, 70), (0.43, 0.23, 0.17), 0.056, 0.02), ((26, -72), (-0.42, 0.24, 0.19), 0.056, 0.02), ((12, 60), (0.44, 0.475, 0.2), 0.056, 0.05),
                              ((12, -40), (-0.02, 0.6, 0.27), 0.056, 0.08), ((12, 120), (0.36, 0.56, -0.1), 0.056, 0.06), ((16, -150), (-0.19, 0.5, -0.3), 0.058, 0.05), ((14, 160), (0.14, 0.47, -0.38), 0.058, 0.05)):
        out.append(lock(polar(a, f), tip, w, h, 1.05))
    return merge(out)


# ------------------------------------------------------------------- leaf
def leaf_blade(mid, up, wide, fold, col, veins=5, nu=13, bend=0.0, tip=1.25):
    """A leaf along a line: folded a little along its middle, with its veins."""
    M = spline(mid, nu)
    F = norm(np.gradient(M, axis=0))
    up = np.asarray(up, np.float64)
    S = norm(np.cross(F, up))
    N = np.cross(S, F)
    u = np.linspace(0, 1, nu)
    w = wide * np.clip(np.sin(np.pi * np.clip(u, 0, 1) ** 0.74), 0, 1) ** 0.85 * (1 - u ** 7) ** tip + 0.004 * (1 - u)
    v = np.linspace(-1, 1, 9)
    wave = 0.1 * np.sin(u * 13.0)[:, None] * np.abs(v)[None] ** 3

    def at(i, x):
        """the leaf's top at row i (may be between two), x across"""
        i = np.clip(np.asarray(i, np.float64), 0, nu - 1)
        g = lambda q: np.stack([np.interp(i, np.arange(nu), q[:, k]) for k in range(3)], -1)
        ww = np.interp(i, np.arange(nu), w)[..., None]
        x = np.asarray(x, np.float64)[..., None]
        y = np.abs(x) * np.sin(fold) - bend * x ** 2
        return g(M) + g(S) * x * ww * np.cos(fold) + g(N) * y * ww
    I, V = np.meshgrid(np.arange(nu), v, indexing="ij")
    P = at(I, V) + N[:, None] * (wave * w[:, None])[..., None]
    c0, c1, c2 = (hexc(c) for c in col)
    C = mix(c0, c1, np.clip(np.abs(V) * 0.75 + I / nu * 0.35, 0, 1))
    out = [sheet(P, C, 0.009, back=C * np.array([0.66, 0.78, 0.6]), gloss=0.22, edge=c1)]
    # the veins: thin ridges in a lighter green
    k = np.linspace(0, nu - 1.6, nu)
    out.append(decal(tube(at(k, np.zeros(nu)) + _n(N, k) * 0.004, np.linspace(0.009, 0.002, nu), 4, c2, gloss=0.2, tip=0, foot=0)))
    for q in range(veins):
        i0 = (0.13 + 0.62 * q / max(1, veins - 1)) * (nu - 1)
        for s in (-1, 1):
            m = np.linspace(0, 1, 5)
            ii = i0 + m * (nu - 1) * 0.155
            xx = s * m * 0.84
            out.append(strip(at(ii, xx) + _n(N, ii) * 0.0066, _n(N, ii), np.linspace(0.0046, 0.0012, 5), c2))
    return merge(out)


def strip(P, N, wide, c):
    """A flat line drawn on something (a vein)."""
    F = norm(np.gradient(P, axis=0))
    S = norm(np.cross(F, N)) * np.asarray(wide)[:, None]
    k = len(P)
    a = np.arange(k - 1)
    I = np.concatenate([np.stack([a, a + k, a + k + 1], 1), np.stack([a, a + k + 1, a + 1], 1)])
    Q = np.concatenate([P - S, P + S])
    if np.sum(np.cross(Q[I[0, 1]] - Q[I[0, 0]], Q[I[0, 2]] - Q[I[0, 0]]) * N[0]) < 0:
        I = I[:, ::-1]
    return decal(part(Q, I, c, 0.2, N=np.concatenate([N, N])))


def _n(N, i):
    return norm(np.stack([np.interp(i, np.arange(len(N)), N[:, k]) for k in range(3)], -1))


def leaf():
    """A sprout: a bent stem with two real leaves (and a young one) on it."""
    out = []
    n = 18
    pts = spline([(0, 0.32, 0), (0.0, 0.41, 0.0), (0.022, 0.50, 0.004), (0.012, 0.585, 0.008), (-0.012, 0.655, 0.008)], n)
    t = np.linspace(0, 1, n)
    r = 0.029 - 0.011 * t + 0.02 * np.exp(-((t - 0.12) / 0.09) ** 2) + 0.006 * np.exp(-((t - 0.56) / 0.05) ** 2)
    out.append(tube(pts, r, 9, ramp([(0, "#4fa83a"), (0.5, "#74c843"), (1, "#a5e35c")], t), gloss=0.2, tip=0.6, foot=0))
    greens = ("#5cc552", "#9be868", "#f0ffd0")
    out.append(leaf_blade([(-0.012, 0.648, 0.008), (0.055, 0.735, 0.016), (0.175, 0.785, 0.035), (0.305, 0.75, 0.06), (0.405, 0.64, 0.085)],
                          (0.12, 0.8, 0.85), 0.15, 0.34, greens))
    out.append(leaf_blade([(0.02, 0.525, 0.006), (-0.055, 0.605, 0.018), (-0.16, 0.65, 0.036), (-0.27, 0.618, 0.056), (-0.35, 0.52, 0.075)],
                          (-0.12, 0.8, 0.85), 0.122, 0.34, greens))
    out.append(leaf_blade([(-0.012, 0.65, 0.004), (-0.05, 0.725, -0.01), (-0.062, 0.80, -0.035), (-0.035, 0.862, -0.07)],
                          (-0.6, 0.35, 0.75), 0.056, 0.5, ("#74d14f", "#b4f075", "#eefcc4"), veins=3, nu=10))
    # little leaves round its foot, lying on the head
    for k in range(6):
        a = 60 * k + 20
        q = [polar(x, a) * y for x, y in ((1, 0.375), (8, 0.405), (18, 0.412), (27, 0.398))]
        out.append(leaf_blade(q, polar(12, a), 0.04, 0.25, ("#4bb84a", "#84d957", "#d0f59a"), veins=0, nu=7))
    return merge(out)


# -------------------------------------------------------------------- bow
def loop(s, main, inner, trim, long=0.29, tall=0.108, deep=0.066, dots=None, nu=19):
    """One loop of a ribbon bow: out from the knot, round, and back behind."""
    a = np.linspace(0.0, 1.0, nu)
    v = np.array([-1, -0.83, -0.82, -0.45, 0, 0.45, 0.82, 0.83, 1.0])
    A, V = np.meshgrid(a, v, indexing="ij")
    out_ = (1 - np.cos(2 * np.pi * A)) / 2
    X = long * out_ * (1 - 0.09 * V ** 2)
    k = X / long
    half = 0.03 + (tall - 0.03) * k ** 0.8 * (1 - 0.1 * smooth(0.9, 1.0, k))
    Y = V * half + 0.012 * k ** 2
    Z = deep * np.sin(2 * np.pi * A) * (0.62 + 0.5 * k) * (1 - 0.32 * V ** 2)
    # folds running out of the knot
    Z = Z + 0.0085 * np.cos(V * np.pi * 2.6) * np.exp(-X / 0.085) * np.sign(np.sin(2 * np.pi * A) + 1e-9) * smooth(0, 0.05, k)
    P = np.stack([X * s, Y, Z], -1)
    edge = np.abs(V) > 0.825
    C = np.where(edge[..., None], trim, mix(main * 0.86, main, smooth(0.0, 0.45, k)))
    B = np.where(edge[..., None], trim * 0.8, inner)
    if s > 0:
        P, C, B = P[:, ::-1], C[:, ::-1], B[:, ::-1]
    m = [sheet(P, C, 0.0085, back=B, gloss=0.35, edge=trim)]
    if dots is not None:
        N = smooth_normals(P.reshape(-1, 3), grid(nu, len(v), False)).reshape(nu, len(v), 3)
        for aa, vv, rr in ((0.175, 0.0, 0.0125), (0.225, 0.52, 0.0145), (0.225, -0.52, 0.0145), (0.292, 0.03, 0.0165), (0.36, 0.55, 0.0165), (0.36, -0.55, 0.0165), (0.43, 0.0, 0.0165),
                           (0.58, 0.45, 0.0165), (0.58, -0.45, 0.0165), (0.68, 0.0, 0.0165), (0.76, 0.5, 0.0145), (0.76, -0.5, 0.0145)):
            i = aa * (nu - 1)
            vs = v[::-1] if s > 0 else v

            def get(Q, vv=vv, i=i, vs=vs):
                rowa, rowb = Q[int(i)], Q[min(nu - 1, int(i) + 1)]
                row = rowa + (rowb - rowa) * (i - int(i))
                order = np.argsort(vs)
                return np.array([np.interp(vv, vs[order], row[order, c]) for c in range(3)])
            m.append(decal(revolve([(rr, 0.0), (rr * 0.94, 0.0026), (0.0, 0.0034)], 9, dots, gloss=0.35, at=get(P) + norm(get(N)) * 0.0045, M=turn_to(norm(get(N))))))
    return merge(m)


def tail(path, up, w0, w1, main, trim, nu=12):
    """A ribbon's end, with a notch cut out of it."""
    L = spline(path, nu)
    F = norm(np.gradient(L, axis=0))
    S = norm(np.cross(F, np.asarray(up, np.float64)))
    N = np.cross(S, F)
    u = np.linspace(0, 1, nu)
    v = np.array([-1, -0.8, -0.79, -0.4, 0, 0.4, 0.79, 0.8, 1.0])
    U, V = np.meshgrid(u, v, indexing="ij")
    cut = 0.27 * (1 - np.abs(V)) * smooth(0.55, 1.0, U)
    I = (U - cut) * (nu - 1)
    g = lambda Q: np.stack([np.interp(I, np.arange(nu), Q[:, k]) for k in range(3)], -1)
    w = w0 + (w1 - w0) * U ** 0.8
    P = g(L) + g(S) * (V * w)[..., None] + g(N) * (0.007 * np.sin(U * 7.5) * U + 0.004 * np.cos(V * 7) * (1 - U))[..., None]
    C = np.where((np.abs(V) > 0.795)[..., None], trim, mix(main * 0.8, main, smooth(0, 0.5, U)))
    return sheet(P, C, 0.0085, back=C * 0.62, gloss=0.35, edge=trim)


def knot(main, r=(0.047, 0.06, 0.052), sub=2):
    def b(D):
        f = np.arctan2(D[:, 0], D[:, 2])
        return (1 + 0.055 * np.cos(f * 5) * (1 - D[:, 1] ** 2)) * (1 - 0.07 * (1 - D[:, 1] ** 2) ** 3)

    def c(D):
        f = np.arctan2(D[:, 0], D[:, 2])
        return mix(main * 0.78, np.clip(main * 1.06, 0, 1), 0.5 + 0.5 * np.cos(f * 5))
    return ball((0, 0, 0), r, c, sub, gloss=0.35, bump=b)


def bow():
    """A real ribbon bow: puffy loops, a knot, and ends that hang down."""
    main, inner, trim = hexc("#ff6fab"), hexc("#d13c7d"), hexc("#fff0f6")
    m = []
    for s in (1, -1):
        m.append(move(loop(s, main, inner, trim, dots=hexc("#fff3f8")), rot("z", 0.2 * s)))
    m.append(knot(main))
    m = move(merge(m), rot("x", 0.06), (0, 0.415, 0.09))
    out = [m]
    for s in (1, -1):
        q = [np.array([0.012 * s, 0.405, 0.11]), np.array([0.06 * s, 0.375, 0.2]), np.array([0.115 * s, 0.325, 0.27]), np.array([0.165 * s, 0.268, 0.325])]
        out.append(tail(q, (0.3 * s, 0.6, 0.75), 0.022, 0.062, main, trim))
    # the band it's on, all the way down behind the ears a fuzz doesn't have
    lean = 0.2
    mid, side = np.array([0, np.cos(lean), np.sin(lean)]), np.array([1.0, 0, 0])
    a = np.linspace(-1.75, 1.75, 27)
    D = np.cos(a)[:, None] * mid + np.sin(a)[:, None] * side
    fwd = norm(np.cross(D, np.gradient(D, axis=0)))
    v = np.linspace(-1, 1, 3)
    B = D[:, None] * (0.383 + 0.007 * (1 - v[None, :, None] ** 2)) + fwd[:, None] * v[None, :, None] * 0.024
    out.append(sheet(B[:, ::-1], main * 0.97, 0.02, back=inner, gloss=0.3))
    return merge(out)


# ---------------------------------------------------------------- antenna
def antenna():
    """An alien headset: a bolted base with two springs, glowing at the ends."""
    out = []
    steel, purple, dark = hexc("#c3c9ec"), hexc("#7048e8"), hexc("#4527a8")
    prof = [(0.135, 0.335), (0.137, 0.362), (0.128, 0.376), (0.108, 0.384), (0.098, 0.400), (0.082, 0.418), (0.055, 0.434), (0.025, 0.441), (0.0, 0.442)]
    out.append(revolve(prof, 24, np.array([dark, dark, purple, purple, hexc("#8a67f2"), hexc("#8a67f2"), hexc("#9b7cf5"), hexc("#a78bfa"), hexc("#a78bfa")]), gloss=0.6, crease=35))
    out.append(tube(np.stack([0.133 * np.cos(np.linspace(0, 2 * np.pi, 25)), np.full(25, 0.369), 0.133 * np.sin(np.linspace(0, 2 * np.pi, 25))], 1), 0.0085, 6, GOLD, gloss=0.8, tip=0, foot=0))
    for k in range(8):
        a = 2 * np.pi * (k + 0.5) / 8
        out.append(ball((0.108 * np.cos(a), 0.389, 0.108 * np.sin(a)), (0.0105, 0.0085, 0.0105), GOLD, 1, gloss=0.8))
    for s in (1, -1):
        L = spline([(0.048 * s, 0.415, 0), (0.07 * s, 0.475, 0.0), (0.115 * s, 0.565, 0.006), (0.185 * s, 0.665, 0.016), (0.245 * s, 0.735, 0.026)], 40)
        F, U, V = frames(L)
        # the foot it stands in
        out.append(revolve([(0.036, -0.02), (0.036, 0.012), (0.03, 0.02), (0.018, 0.022)], 12, GOLD, gloss=0.8, at=L[1], M=turn_to(F[1])))
        # the spring round it
        n = 60
        i = np.linspace(2.0, 25, n)
        g = lambda Q: np.stack([np.interp(i, np.arange(40), Q[:, k]) for k in range(3)], -1)
        a = np.linspace(0, 2 * np.pi * 6.5, n)
        coil = g(L) + (np.cos(a)[:, None] * g(U) + np.sin(a)[:, None] * g(V)) * np.interp(np.arange(n), [0, n * 0.12, n], [0.027, 0.027, 0.019])[:, None]
        out.append(tube(coil, 0.0068, 4, steel, gloss=0.9, tip=0.6, foot=0.6))
        out.append(tube(L[2:], np.interp(np.arange(38), [0, 22, 23, 26, 27, 37], [0.0095, 0.0095, 0.0215, 0.0215, 0.0115, 0.0095]), 8, np.where((np.arange(38)[:, None] >= 23) & (np.arange(38)[:, None] <= 26), GOLD, dark), gloss=0.7, tip=0, foot=0, crease=40))
        # the cup, and the light in it
        T = turn_to(F[-1])
        out.append(revolve([(0.0095, -0.012), (0.034, -0.002), (0.054, 0.02), (0.061, 0.04), (0.055, 0.042), (0.03, 0.02)], 14, purple, gloss=0.6, at=L[-1], M=T))
        c = L[-1] + F[-1] * 0.072
        out.append(ball(c, 0.08, lambda D: ramp([(0, "#ff9f1a"), (0.45, "#ffd02e"), (1, "#fff3a6")], D[:, 1] * 0.5 + 0.5), 2, gloss=0.9, glow=0.55))
    return merge(out)


# -------------------------------------------------------------- Santa hat
def santa():
    """Red felt that flops over, a fluffy trim, a pompom and holly."""
    out = []
    n, segs = 30, 18
    L = spline([(0, 0.215, -0.022), (0.0, 0.355, -0.05), (0.018, 0.49, -0.066), (0.085, 0.598, -0.066), (0.195, 0.632, -0.05), (0.3, 0.578, -0.028), (0.352, 0.478, -0.01)], n)
    t = np.linspace(0, 1, n)
    r = np.interp(t, [0, 0.16, 0.34, 0.5, 0.66, 0.82, 1.0], [0.315, 0.286, 0.222, 0.16, 0.108, 0.068, 0.036])
    th = np.arange(segs) * 2 * np.pi / segs
    fold = np.sin(2 * np.pi * 7.0 * t[:, None] + 1.5 * np.sin(th)[None] + 0.6) * (smooth(0.22, 0.45, t) * (1 - smooth(0.86, 1, t)))[:, None]
    soft = perlin(np.stack([np.cos(th)[None] * 1.3 + 0 * t[:, None], np.sin(th)[None] * 1.3 + 0 * t[:, None], np.repeat(t[:, None] * 4.0, segs, 1)], -1))
    shape = 1 + 0.062 * fold + 0.05 * soft * smooth(0.05, 0.3, t)[:, None]
    red = mix(hexc("#a3131f"), hexc("#ef3038"), np.clip(0.62 + 0.42 * fold + 0.25 * soft, 0, 1))
    out.append(tube(L, r, segs, red, gloss=0.12, shape=shape, tip=0.4, foot=0))
    F, U, V = frames(L)
    # the trim: a fat fluffy ring round the head
    nu, nv = 46, 10
    a = np.arange(nu) * 2 * np.pi / nu
    b = np.arange(nv) * 2 * np.pi / nv
    R = np.cos(a)[:, None] * U[0] + np.sin(a)[:, None] * V[0]
    D = np.cos(b)[None, :, None] * R[:, None] + np.sin(b)[None, :, None] * F[0]
    C0 = L[0] + R * 0.317
    base = C0[:, None] + D * 0.05
    h = np.clip(1 - np.abs(perlin(base * 15 + 3)) * 1.8, 0, 1) * 0.65 + np.clip(1 - np.abs(perlin(base * 31 + 9)) * 1.5, 0, 1) * 0.35
    P = C0[:, None] + D * (0.05 + 0.024 * h)[..., None]
    I = grid(nu, nv, True)
    I = np.vstack([I, np.stack([(nu - 1) * nv + np.arange(nv), (nu - 1) * nv + (np.arange(nv) + 1) % nv, (np.arange(nv) + 1) % nv], 1),
                   np.stack([(nu - 1) * nv + np.arange(nv), (np.arange(nv) + 1) % nv, np.arange(nv)], 1)])
    m = part(P.reshape(-1, 3), I, mix(hexc("#e4e9f3"), hexc("#ffffff"), np.clip(h * 1.5 - 0.1, 0, 1)).reshape(-1, 3))
    if np.mean(np.sum((m["p"] - np.repeat(C0, nv, 0)) * m["n"], 1)) < 0:
        m["i"] = m["i"][:, ::-1]
        m["n"] = -m["n"]
    out.append(m)
    out.append(fluff(L[-1] + F[-1] * 0.052, 0.082, 2, seed=2.0, lump=0.16, freq=2.6, col=("#e4e9f3", "#ffffff")))
    # holly on the trim
    q = norm(np.array([-0.52, 0.02, 0.85]))
    R0 = norm(q - F[0] * (q @ F[0]))
    at = L[0] + R0 * 0.386 + F[0] * 0.022
    X = norm(np.cross(F[0], R0))
    for s in (1, -1):
        g = np.linspace(0, 1, 13)
        mid = at + R0 * (0.004 + 0.012 * np.sin(np.pi * g))[:, None] + (X * s * 0.92 + F[0] * 0.36)[None] * (g * 0.115)[:, None]
        w = 0.034 * np.sin(np.pi * np.clip(g, 0, 1) ** 0.8) ** 0.55 * (0.8 + 0.3 * np.cos(2 * np.pi * 3 * g + np.pi)) + 0.002
        side = norm(np.cross(norm(np.gradient(mid, axis=0)), R0))
        v = np.linspace(-1, 1, 5)
        Q = mid[:, None] + side[:, None] * (v[None] * w[:, None])[..., None] + R0 * (np.abs(v)[None] * w[:, None] * 0.4)[..., None]
        C = mix(hexc("#2b9a46"), hexc("#11602b"), np.abs(v))[None].repeat(13, 0)
        S = sheet(Q[:, ::-1], C, 0.006, back=hexc("#0d4a20"), gloss=0.5)
        out.append(S)
    for dx, dy in ((-0.017, 0.006), (0.017, 0.004), (0.0, -0.022)):
        out.append(ball(at + X * dx + F[0] * dy + R0 * 0.016, 0.0195, hexc("#e8112d"), 1, gloss=0.9))
    return merge(out)


# ------------------------------------------------------------- candy cane
def stripes(L, r, cols, turns, gloss):
    """A round stick with stripes winding round it (sharp edges)."""
    n, m = len(L), len(cols)
    F, U, V = frames(L)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(L, axis=0), axis=1))])
    tw = s * turns * 2 * np.pi
    out = []
    dr = np.gradient(r, np.maximum(s, np.arange(n) * 1e-6))
    for j, c in enumerate(cols):
        P, N = [], []
        for e in (j, j + 1):
            A = 2 * np.pi * e / m + tw
            d = np.cos(A)[:, None] * U + np.sin(A)[:, None] * V
            P.append(L + d * r[:, None])
            N.append(norm(d - F * np.clip(dr, -6, 6)[:, None]))
        a = np.arange(n - 1)
        I = np.concatenate([np.stack([a, a + n, a + n + 1], 1), np.stack([a, a + n + 1, a + 1], 1)])
        out.append(part(np.concatenate(P), I, c, gloss, N=np.concatenate(N)))
    return merge(out)


def candycane():
    """A fat striped cane in a heap of snow, with a green ribbon and a bell."""
    red, white, green = hexc("#e5122c"), hexc("#fffdf8"), hexc("#25a244")
    d = norm(np.array([0.1, 1.0, 0.02]))
    x = norm(np.array([1.0, -0.1, 0.0]))
    S = np.array([-0.055, 0.3, 0.0])
    top = S + d * 0.42
    R = 0.094
    line = [S + d * k for k in np.linspace(0.02, 0.42, 14)]
    a = np.linspace(np.pi, -0.42, 18)[1:]
    line += [top + x * R + (x * np.cos(q) + d * np.sin(q)) * R for q in a]
    L = np.array(line)
    e = norm(L[-1] - L[-2])
    r = np.full(len(L), 0.0455)
    k = np.linspace(0, np.pi / 2, 5)[1:]
    L = np.vstack([L, [L[-1] + e * 0.0455 * 0.9 * np.sin(q) for q in k]])
    r = np.concatenate([r, 0.0455 * np.cos(k) + 1e-4])
    out = [stripes(L, r, [red] * 5 + [white] * 2 + [red] + [white] * 2 + [green] + [white] * 2 + [red] + [white] * 2, 4.2, 0.85)]
    # snow round its foot
    for q, w, s in (((0.0, 0.365, 0.05), (0.105, 0.052, 0.09), 1.0), ((-0.115, 0.35, 0.02), (0.08, 0.05, 0.08), 4.0), ((0.06, 0.352, -0.05), (0.095, 0.052, 0.085), 7.0),
                    ((-0.06, 0.358, -0.065), (0.09, 0.05, 0.08), 9.0), ((0.095, 0.345, 0.055), (0.07, 0.042, 0.065), 12.0), ((-0.055, 0.375, 0.0), (0.085, 0.06, 0.08), 15.0)):
        out.append(fluff(q, w, 2, seed=s, lump=0.1, freq=1.8, col=("#dde7f6", "#ffffff")))
    # the ribbon
    g, gi, gt = hexc("#3fc25a"), hexc("#238a3b"), hexc("#ffcf4d")
    b = [move(loop(s, g, gi, gt, long=0.25, tall=0.1, deep=0.06, nu=13), rot("z", 0.24 * s)) for s in (1, -1)]
    for s in (1, -1):
        b.append(tail([(0.01 * s, -0.015, 0.02), (0.06 * s, -0.09, 0.05), (0.1 * s, -0.17, 0.05), (0.125 * s, -0.255, 0.075)], (0, 0.1, 1), 0.022, 0.05, g, gt, nu=7))
    b.append(knot(g, sub=1))
    c = S + d * 0.225
    out.append(move(merge(b), rot("z", -0.1) * 0.64, c + np.array([0, 0, 0.05])))
    # a band where it's tied, and the bell under the knot
    ring = S + d * 0.225
    M = turn_to(d, x)
    out.append(revolve([(0.046, -0.02), (0.0535, -0.017), (0.0535, 0.017), (0.046, 0.02)], 16, g, gloss=0.35, at=ring, M=M))
    bell = c + np.array([0.003, -0.062, 0.078])
    out.append(revolve([(0.0, -0.024), (0.026, -0.0235), (0.03, -0.018), (0.027, -0.01), (0.0235, 0.006), (0.0165, 0.019), (0.006, 0.0255), (0.0, 0.026)], 14, GOLD, gloss=0.9, at=bell, crease=50))
    out.append(ball(bell + np.array([0, -0.027, 0]), 0.0085, hexc("#8a5a00"), 1, gloss=0.6))
    foot = np.array([0.0, 0.33, 0.0])
    return move(move(merge(out), t=-foot), np.eye(3) * 1.16, foot)


# ---------------------------------------------------------------- the cap
def cap():
    """A baseball cap in white: the game gives it the role's color."""
    def bz(q, t):
        q = np.array(q, np.float64)
        return bez(*q, n=len(t))
    nt = 15
    t = np.linspace(0, 1, nt)
    # (how high, how far out) from the rim to the top: front, side, back
    front = bz([(0.232, 0.346), (0.36, 0.342), (0.484, 0.262), (0.475, 0.0)], t)
    side = bz([(0.158, 0.372), (0.335, 0.378), (0.48, 0.262), (0.475, 0.0)], t)
    back = bz([(0.095, 0.386), (0.3, 0.4), (0.478, 0.258), (0.475, 0.0)], t)
    seams = [36, 108, 180, 252, 324]
    ang = []
    for s0, s1 in zip([-36] + seams[:-1], seams):
        w = s1 - s0
        ang += [s0 - 0.9, s0 - 0.89, s0 + 0.89, s0 + 0.9] + [s0 + w * k / 6 for k in range(1, 6)]
    ang = np.array(ang, np.float64)
    ns = len(ang)
    P = np.zeros((nt, ns, 3))
    C = np.ones((nt, ns, 3))
    for j, f in enumerate(ang):
        q = np.radians(f)
        c = np.cos(q)
        wf, wb = max(0.0, c) ** 1.6, max(0.0, -c) ** 1.6
        pr = side * (1 - wf - wb) + front * wf + back * wb
        near = min(abs(((f - s + 180) % 360) - 180) for s in seams)
        seam = near < 0.895
        # (each panel swells a little between its seams)
        puff = 1 + 0.012 * np.sin(np.pi * np.clip(near / 20, 0, 1) / 2) * np.sin(np.pi * t) - (0.012 if seam else 0.0)
        P[:, j] = np.stack([np.sin(q) * pr[:, 1] * puff, pr[:, 0], np.cos(q) * pr[:, 1] * puff], 1)
        C[:, j] = 0.66 if seam else 1.0
    I = grid(nt, ns, True)
    m = part(P.reshape(-1, 3), I, C.reshape(-1, 3), 0.12)
    if np.mean(np.sum(m["p"] * m["n"], 1)) < 0:
        m["i"], m["n"] = m["i"][:, ::-1], -m["n"]
    out = [m]
    # the edge it ends in, and the button on top
    rim = np.vstack([P[0], P[0][:1]])
    order = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(rim, axis=0), axis=1))])
    ev = np.linspace(0, order[-1], 49)
    rim = np.stack([np.interp(ev, order, rim[:, k]) for k in range(3)], 1)
    out.append(tube(rim * np.array([0.995, 1, 0.995]) + np.array([0, 0.004, 0]), 0.011, 6, np.full(3, 0.74), tip=0, foot=0))
    out.append(ball((0, 0.479, 0), (0.03, 0.015, 0.03), np.full(3, 0.8), 2, gloss=0.2))
    # the brim: grows out of the front edge, bent down at its sides
    f = np.linspace(-66, 66, 23)
    rows = np.array([0.0, 0.12, 0.3, 0.31, 0.5, 0.51, 0.7, 0.71, 0.88, 1.0])
    Q = np.zeros((len(rows), len(f), 3))
    B = np.zeros((len(rows), len(f), 3))
    for j, a in enumerate(f):
        q = np.radians(a)
        c = np.cos(q)
        wf = max(0.0, c) ** 1.6
        y0, r0 = side[0] * (1 - wf) + front[0] * wf
        base = np.array([np.sin(q) * r0 * 0.985, y0 + 0.006, np.cos(q) * r0 * 0.985])
        far = 0.2 * np.cos(np.radians(a * 90 / 70)) ** 0.55
        out_dir = norm(np.array([np.sin(q) * 0.42, 0.0, 1.0]))
        for i, k in enumerate(rows):
            p = base + out_dir * far * k
            p[1] += 0.03 * k - 0.045 * k ** 2 - 0.42 * (p[0] ** 2) * k
            Q[i, j] = p
            B[i, j] = 0.82 if i not in (2, 3, 4, 5, 6, 7) else (0.82 if i % 2 == 0 else 0.82)
    # stitched lines across the brim
    for i in (2, 4, 6):
        B[i] = 0.82
    out.append(sheet(Q[:, ::-1], B, 0.016, back=np.full(3, 0.55), edge=np.full(3, 0.72), gloss=0.12))
    for k in (0.32, 0.52, 0.72):
        ln = np.array([[np.interp(k, rows, Q[:, j, x]) for x in range(3)] for j in range(2, len(f) - 2)])
        out.append(decal(tube(ln + np.array([0, 0.0085, 0.001]), 0.0028, 4, np.full(3, 1.0), tip=0, foot=0)))
    return merge(out)


ALL = {"horns": horns, "tuft": hair, "leaf": leaf, "bow": bow, "antenna": antenna, "santa": santa, "candycane": candycane, "role_cap": cap}

if __name__ == "__main__":
    want = sys.argv[2].split(",") if len(sys.argv) > 2 else list(ALL)
    hats = {}
    for n in ALL:
        if n not in want:
            continue
        m = tidy(bake(tidy(ALL[n]()), low={"tuft": 0.58, "santa": 0.62, "leaf": 0.6}.get(n, 0.55)))
        hats[n] = m
        lo, hi = m["p"].min(0), m["p"].max(0)
        print("%-10s %5d triangles, from (%.2f %.2f %.2f) to (%.2f %.2f %.2f)" % (n, len(m["i"]), *lo, *hi))
    write(sys.argv[1], hats)
