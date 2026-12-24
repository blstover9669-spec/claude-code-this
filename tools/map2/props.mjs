// New things for the new map (the old ones come from src/world.js).
// Angles go round from -z (0) over +x: a spot at angle a, r out from (x, z) is
// (x + r sin a, z - r cos a).
import * as THREE from 'three';
import * as WX from './world_x.mjs';
import { MAT } from './physics.mjs';
import { contour } from './dig.mjs';

const { PAL, prep, MQ, quatY, quatEuler, quatAlong, triGeo, vnoise, vary, lumpyFn, barkFn, barkPaint, capsuleVisual, logPost, perch, objBegin, objEnd, leafBlob, tinyShroom, vine } = WX;
const V = THREE.Vector3;
const I4 = () => new THREE.Matrix4();
const col = (h) => new THREE.Color(h);
const clamp = THREE.MathUtils.clamp;

export const NEW = {
  plaster: col(0xf7ead2), plaster2: col(0xe2cba6), beam: col(0x7a4a2c), beam2: col(0x55321d),
  floor1: col(0xc98d57), floor2: col(0xa86f41), rug1: col(0xd9485f), rug2: col(0xffe3b8), rug3: col(0x4c8fb8),
  pink1: col(0xff9ecb), pink2: col(0xe86fae), pink3: col(0xffd6ea),
  gold1: col(0xffb545), gold2: col(0xe58a2f), gold3: col(0xffe08a),
  teal1: col(0x54c9a6), teal2: col(0x2f9a86), teal3: col(0xa4ecc8),
  slide1: col(0xff7a4d), slide2: col(0xffc857), hull1: col(0xb0744a), hull2: col(0x7e4d30), lilac: col(0xc9b2f2), trim: col(0xffcf6b), cloth: col(0xfff1dc),
  sand1: col(0xfbeed8), sand2: col(0xdfc9a0), rockDeep: col(0x6d6594), earth: col(0x7a5234),
  flame1: col(0xffd45e), flame2: col(0xff7b2e), ember: col(0xff4d1f), glass: col(0xbfeaff),
};

/** Leaves of another color for everything built in fn. */
export function leaves(ctx, name, fn) {
  const set = { pink: [NEW.pink1, NEW.pink2, NEW.pink3], gold: [NEW.gold1, NEW.gold2, NEW.gold3], teal: [NEW.teal1, NEW.teal2, NEW.teal3] }[name];
  const was = [PAL.leaf1.clone(), PAL.leaf2.clone(), PAL.leaf3.clone()], pn = ctx.palName;
  PAL.leaf1.copy(set[0]); PAL.leaf2.copy(set[1]); PAL.leaf3.copy(set[2]); ctx.palName = name;
  try { return fn(); } finally { PAL.leaf1.copy(was[0]); PAL.leaf2.copy(was[1]); PAL.leaf3.copy(was[2]); ctx.palName = pn; }
}

/** Something that gives light at night: where, what color (0 warm, 1 cyan, 2 pink, 3 fire), how strong, how far, how much of it goes up (a shade keeps it down). */
export const LIGHT = [[1.0, 0.62, 0.27], [0.22, 0.74, 1.0], [0.95, 0.36, 1.0], [1.0, 0.45, 0.14]];
export const shine = (ctx, x, y, z, c, strength, range, up = 1) => { if (ctx.solid) ctx.lights.push([x, y, z, ...LIGHT[c], strength, range, 0.3, up]); };

const logged = (name, fn) => (ctx, ...a) => {
  const e = ctx.log0(name, [ctx, ...a]);
  try { return fn(ctx, ...a); } finally { ctx.log1(e); }
};

// ------------------------------------------------------------------ helpers
function quad(tris, a, b, c, d, dir) {
  const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2], vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
  let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
  if (nx * nx + ny * ny + nz * nz < 1e-12) {
    const wx = d[0] - a[0], wy = d[1] - a[1], wz = d[2] - a[2];
    nx = vy * wz - vz * wy; ny = vz * wx - vx * wz; nz = vx * wy - vy * wx;
  }
  if (nx * dir[0] + ny * dir[1] + nz * dir[2] >= 0) tris.push([a, b, c], [a, c, d]);
  else tris.push([a, c, b], [a, d, c]);
}

/** Around an upright axis at (x, z), or any axis: from A along D (S and U: two directions across it). */
export const upright = (x, z) => ({
  at: (a, y, r) => [x + r * Math.sin(a), y, z - r * Math.cos(a)],
  out: (a) => [Math.sin(a), 0, -Math.cos(a)], side: (a) => [Math.cos(a), 0, Math.sin(a)], axis: [0, 1, 0],
});
export const along = (A, B) => {
  const D = new V(B[0] - A[0], B[1] - A[1], B[2] - A[2]).normalize();
  const S = new V(0, 1, 0).cross(D).normalize(), U = D.clone().cross(S).normalize();
  const o = (a) => [S.x * Math.sin(a) - U.x * Math.cos(a), S.y * Math.sin(a) - U.y * Math.cos(a), S.z * Math.sin(a) - U.z * Math.cos(a)];
  return {
    at: (a, y, r) => { const e = o(a); return [A[0] + D.x * y + e[0] * r, A[1] + D.y * y + e[1] * r, A[2] + D.z * y + e[2] * r]; },
    out: o, side: (a) => [S.x * Math.cos(a) + U.x * Math.sin(a), S.y * Math.cos(a) + U.y * Math.sin(a), S.z * Math.cos(a) + U.z * Math.sin(a)], axis: [D.x, D.y, D.z],
  };
};

/**
 * A round wall with an inside: outer and inner radius by height, and openings
 * cut out of it. o: levels (heights), out(y), inn(y), open: [{a, w, y0, y1,
 * arch}] (w: half its width, as an angle), seg (widest step), paint, paintIn,
 * mat, zones (heights where its solid pieces are split), colSeg, post.
 */
export function ringWall(ctx, m, o) {
  const TAU = Math.PI * 2, open = o.open || [];
  const cuts = [];
  for (const q of open) cuts.push(((q.a - q.w) % TAU + TAU) % TAU, ((q.a + q.w) % TAU + TAU) % TAU);
  const divide = (step) => {
    const base = [...new Set(cuts.length ? cuts : [0])].sort((p, q) => p - q);
    const list = [];
    for (let i = 0; i < base.length; i++) {
      const p = base[i], q = i + 1 < base.length ? base[i + 1] : base[0] + TAU;
      const n = Math.max(1, Math.ceil((q - p) / step - 1e-6));
      for (let k = 0; k < n; k++) list.push(p + ((q - p) * k) / n);
    }
    list.push(list[0] + TAU);
    return list;
  };
  const inOpen = (a, y) => open.find((q) => {
    let d = (a - q.a) % TAU;
    if (d > Math.PI) d -= TAU; else if (d < -Math.PI) d += TAU;
    return Math.abs(d) < q.w && y > q.y0 && y < q.y1;
  });
  const lv = [...new Set([...o.levels, ...open.flatMap((q) => [q.y0, q.y1])].map((v) => Math.round(v * 1e4) / 1e4))]
    .filter((v) => v >= o.levels[0] && v <= o.levels[o.levels.length - 1]).sort((p, q) => p - q);
  const an = divide(o.seg || 0.14), outT = [], inT = [], edgeT = [];
  const n = an.length - 1, k = lv.length - 1;
  const neg = (v) => [-v[0], -v[1], -v[2]];
  const solid = (i, j) => j >= 0 && j < k && !inOpen((an[(i + n) % n] + an[(i + n) % n + 1]) / 2, (lv[j] + lv[j + 1]) / 2);
  for (let i = 0; i < n; i++) {
    const a0 = an[i], a1 = an[i + 1], am = (a0 + a1) / 2, e = m.out(am), s = m.side(am);
    for (let j = 0; j < k; j++) {
      const y0 = lv[j], y1 = lv[j + 1];
      if (solid(i, j)) {
        quad(outT, m.at(a0, y0, o.out(y0)), m.at(a1, y0, o.out(y0)), m.at(a1, y1, o.out(y1)), m.at(a0, y1, o.out(y1)), e);
        quad(inT, m.at(a0, y0, o.inn(y0)), m.at(a1, y0, o.inn(y0)), m.at(a1, y1, o.inn(y1)), m.at(a0, y1, o.inn(y1)), neg(e));
        // the wall's thickness, where it ends or there's an opening
        if (!solid(i, j + 1)) quad(edgeT, m.at(a0, y1, o.inn(y1)), m.at(a1, y1, o.inn(y1)), m.at(a1, y1, o.out(y1)), m.at(a0, y1, o.out(y1)), m.axis);
        if (!solid(i, j - 1)) quad(edgeT, m.at(a0, y0, o.inn(y0)), m.at(a1, y0, o.inn(y0)), m.at(a1, y0, o.out(y0)), m.at(a0, y0, o.out(y0)), neg(m.axis));
        if (!solid(i + 1, j)) quad(edgeT, m.at(a1, y0, o.inn(y0)), m.at(a1, y0, o.out(y0)), m.at(a1, y1, o.out(y1)), m.at(a1, y1, o.inn(y1)), s);
        if (!solid(i - 1, j)) quad(edgeT, m.at(a0, y0, o.inn(y0)), m.at(a0, y0, o.out(y0)), m.at(a0, y1, o.out(y1)), m.at(a0, y1, o.inn(y1)), neg(s));
      }
    }
  }
  // the corners over an arch
  for (const q of open.filter((p) => p.arch)) {
    const steps = 12, h = q.arch;
    const yc = (t) => q.y1 - h + h * Math.sqrt(Math.max(0, 1 - t * t));
    for (let i = 0; i < steps; i++) {
      const t0 = -1 + (2 * i) / steps, t1 = -1 + (2 * (i + 1)) / steps, a0 = q.a + t0 * q.w, a1 = q.a + t1 * q.w, am = (a0 + a1) / 2, e = m.out(am);
      const ro = o.out(q.y1), ri = o.inn(q.y1);
      quad(outT, m.at(a0, yc(t0), ro), m.at(a1, yc(t1), ro), m.at(a1, q.y1, ro), m.at(a0, q.y1, ro), e);
      quad(inT, m.at(a0, yc(t0), ri), m.at(a1, yc(t1), ri), m.at(a1, q.y1, ri), m.at(a0, q.y1, ri), neg(e));
      quad(edgeT, m.at(a0, yc(t0), ri), m.at(a1, yc(t1), ri), m.at(a1, yc(t1), ro), m.at(a0, yc(t0), ro), neg(m.axis));
    }
  }
  ctx.B.add('solid', prep(triGeo(outT), I4(), o.paint, 0, null, o.post || null));
  ctx.B.add('solid', prep(triGeo(inT), I4(), o.paintIn || o.paint, 0, null, o.postIn || o.post || null));
  if (edgeT.length) ctx.B.add('solid', prep(triGeo(edgeT), I4(), o.paintEdge || o.paint, 0, null, o.post || null));
  // solid: flat pieces all round. (build 90: they follow the wall's slope, so
  // it's solid where you see it)
  if (!ctx.solid) return;
  const ca = divide(o.colSeg || 0.45), mat = o.mat || MAT.wood;
  const holes = (am) => open.filter((q) => Math.abs((((am - q.a) % TAU) + TAU + Math.PI) % TAU - Math.PI) < q.w).map((q) => [q.y0, q.y1]);
  const cut = (y0, y1, hs) => hs.reduce((parts, [h0, h1]) => parts.flatMap(([a, b]) => (h1 <= a || h0 >= b ? [[a, b]] : [[a, h0], [h1, b]].filter(([u, w]) => w - u > 0.02))), [[y0, y1]]);
  for (let i = 0; i < ca.length - 1; i++) {
    const am = (ca[i] + ca[i + 1]) / 2, half = (ca[i + 1] - ca[i]) / 2, hs = holes(am);
    const fl = 1 - (1 - Math.cos(half)) / 2; // (a flat piece: halfway between the round one's middle and its ends)
    if (o.prof) {
      // an upright layer inside, and slabs along the slopes outside it
      const pr = o.prof, lo = Math.min(...pr.map((q) => q[1])) * fl, r0 = o.inn(pr[0][0]) * fl;
      for (const [a, b] of cut(pr[0][0], pr[pr.length - 1][0], hs)) ringBox(ctx, m, am, half, (a + b) / 2, (b - a) / 2, r0, lo, mat);
      for (let z = 0; z < pr.length - 1; z++) {
        const [ya, ra] = pr[z], [yb, rb] = pr[z + 1], r = (y) => (ra + ((rb - ra) * (y - ya)) / (yb - ya)) * fl;
        if (Math.max(ra, rb) * fl - lo < 0.03) continue;
        for (const [a, b] of cut(ya, yb, hs)) {
          const big = Math.max(r(a), r(b)), small = Math.min(r(a), r(b));
          ringSlab(ctx, m, am, half, a, r(a), b, r(b), Math.min(big - lo + 0.05, small - r0 - 0.02), mat);
        }
      }
      continue;
    }
    const zones = o.zones || [lv[0], lv[k]];
    for (let z = 0; z < zones.length - 1; z++) for (const [a, b] of cut(zones[z], zones[z + 1], hs)) {
      const oa = o.out(a) * fl, ob = o.out(b) * fl, ia = o.inn(a) * fl, ib = o.inn(b) * fl;
      if (Math.abs(oa - ob) < 0.01) ringBox(ctx, m, am, half, (a + b) / 2, (b - a) / 2, ia, oa, mat);
      else ringSlab(ctx, m, am, half, a, oa, b, ob, (oa - ia + ob - ib) / 2, mat);
    }
  }
  for (const q of open.filter((p) => p.arch)) {
    for (const sgn of [-1, 1]) for (const [t0, t1] of [[0.45, 0.72], [0.72, 0.9], [0.9, 1]]) {
      const tm = (t0 + t1) / 2, yb = q.y1 - q.arch + q.arch * Math.sqrt(1 - tm * tm);
      ringBox(ctx, m, q.a + sgn * tm * q.w, ((t1 - t0) / 2) * q.w, (yb + q.y1) / 2, (q.y1 - yb) / 2, o.inn(q.y1), o.out(q.y1), mat);
    }
  }
}

/** A solid slab whose outer face runs from radius ra at height a to rb at b, `thick` toward the middle. */
export function ringSlab(ctx, m, am, half, a, ra, b, rb, thick, mat, round = 0.02) {
  const e = new V(...m.out(am)), ax = new V(...m.axis), A = new V(...m.at(am, a, ra)), B = new V(...m.at(am, b, rb));
  const u = B.clone().sub(A), len = u.length(); u.normalize();
  const n = e.clone().addScaledVector(u, -e.dot(u)).normalize(), side = u.clone().cross(n).normalize();
  const th = thick * Math.abs(n.dot(e)), q = new THREE.Quaternion().setFromRotationMatrix(I4().makeBasis(side, u, n));
  const c = A.add(B).multiplyScalar(0.5).addScaledVector(n, -th / 2);
  ctx.W.addBox(c.x, c.y, c.z, ((ra + rb) / 2) * Math.tan(half) + 0.015, len / 2, th / 2, q, mat, round);
}

/** One flat solid piece of something round. */
export function ringBox(ctx, m, a, half, y, hy, r0, r1, mat, round = 0.02) {
  const e = m.out(a), s = m.side(a), rm = (r0 + r1) / 2;
  // (across it: whichever way round makes it a rotation and not a mirror)
  const ax = new V(...m.axis), out3 = new V(...e), q = new THREE.Quaternion().setFromRotationMatrix(I4().makeBasis(ax.clone().cross(out3).normalize(), ax, out3));
  const c = m.at(a, y, rm);
  ctx.W.addBox(c[0], c[1], c[2], rm * Math.tan(half) + 0.01, hy, (r1 - r0) / 2, q, mat, round);
}

function plankPaint(dark = 0) {
  return (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.plank).lerp(PAL.plank2, ny > 0.5 ? dark : 0.45 + dark * 0.4);
    out.multiplyScalar(0.88 + 0.2 * vnoise(px * 2.1, py * 2.1, pz * 2.1)); vary(out, px, py, pz, 0.05);
  };
}
const beamPaint = (px, py, pz, nx, ny, nz, out) => { out.copy(NEW.beam).lerp(NEW.beam2, vnoise(px * 1.7, py * 1.7, pz * 1.7) * 0.7); vary(out, px, py, pz, 0.05); };

/** A wooden beam between two points (square), solid. */
export function beam(ctx, a, b, w = 0.09, paint = beamPaint, solid = true) {
  const dx = b[0] - a[0], dy = b[1] - a[1], dz = b[2] - a[2], len = Math.hypot(dx, dy, dz), q = quatAlong(dx, dy, dz);
  ctx.B.add('solid', prep(new THREE.BoxGeometry(w * 2, len, w * 2), MQ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, q), paint));
  if (solid && ctx.solid) ctx.W.addCapsule(a[0], a[1], a[2], b[0], b[1], b[2], w * 1.05, MAT.wood);
}

/** A box, seen and solid. */
export function block(ctx, x, y, z, hx, hy, hz, q, paint, mat = MAT.wood, solid = true, round = 0.02) {
  if (solid && ctx.solid) ctx.W.addBox(x, y, z, hx, hy, hz, q || new THREE.Quaternion(), mat, round);
  ctx.B.add('solid', prep(new THREE.BoxGeometry(hx * 2, hy * 2, hz * 2), MQ(x, y, z, q), paint));
}

/** A big mushroom cap: dome, rolled rim, spots, gills underneath. */
export function capTop(ctx, x, y, z, R, H, base, spots, opts = {}) {
  const mat = opts.mat || MAT.cap, rr = Math.min(0.3, H * 0.09), gd = opts.gillDeep || 0.22;
  if (ctx.solid) {
    ctx.W.addEllipsoid(x, y, z, R * 1.0075, H * 1.0075, R * 1.0075, mat, 1);
    // (the rolled rim and the gills: one round disc under the dome)
    const lo = -Math.max(rr * 0.6, gd * 0.9), hi = rr * 1.25;
    ctx.W.addCylinder(x, y + (lo + hi) / 2, z, R + rr * 0.5, (hi - lo) / 2, mat, (hi - lo) / 2);
  }
  const segs = opts.segs || 40;
  ctx.B.add('solid', prep(new THREE.SphereGeometry(1, segs, Math.round(segs / 3), 0, Math.PI * 2, 0, Math.PI / 2), MQ(x, y, z, null, R * 1.008, H * 1.008, R * 1.008), (px, py, pz, nx, ny, nz, out) => {
    out.copy(base).multiplyScalar(0.76 + 0.28 * clamp(ny, 0, 1)); vary(out, px, py, pz, 0.045);
  }));
  ctx.B.add('solid', prep(new THREE.TorusGeometry(R - rr * 0.5, rr, 6, segs), MQ(x, y + rr * 0.3, z, quatEuler(Math.PI / 2, 0, 0)), (px, py, pz, nx, ny, nz, out) => {
    out.copy(base).multiplyScalar(ny > 0 ? 0.92 : 0.66); vary(out, px, py, pz, 0.04);
  }));
  // the spots: patches that lie on the dome (flat ones stuck out at their edges)
  const pts = [];
  for (let i = 0; i < spots * 12 && pts.length < spots; i++) {
    const th = ctx.rng() * Math.PI * 2, ph = Math.acos(0.16 + 0.82 * ctx.rng());
    const p = [Math.sin(ph) * Math.cos(th), Math.cos(ph), Math.sin(ph) * Math.sin(th)];
    if (pts.every((q) => Math.hypot(q[0] - p[0], q[1] - p[1], q[2] - p[2]) > 0.30)) pts.push(p);
  }
  for (const [sx, sy, sz] of pts) {
    const nn = new V(sx / R, sy / H, sz / R).normalize(), sr = R * (0.075 + ctx.rng() * 0.075);
    const u = new V(0, 1, 0).cross(nn).normalize(), w = nn.clone().cross(u), low = H * 0.05 + rr * 0.9, N = 16, rings = [0, 0.45, 0.8, 1], tr = [];
    const at = (k, i) => {
      const t = rings[k], a = (i / N) * Math.PI * 2;
      const q = new V(sx * R, sy * H, sz * R).addScaledVector(u, Math.cos(a) * sr * t).addScaledVector(w, Math.sin(a) * sr * t);
      q.multiplyScalar(1 / Math.hypot(q.x / R, q.y / H, q.z / R));
      if (q.y < low) { const h = Math.sqrt(1 - (low / H) ** 2) * R / Math.hypot(q.x, q.z); q.set(q.x * h, low, q.z * h); }
      const n = new V(q.x / (R * R), q.y / (H * H), q.z / (R * R)).normalize();
      q.multiplyScalar(1.008).addScaledVector(n, 0.052 * Math.sqrt(Math.max(0, 1 - t ** 4)) - (t === 1 ? 0.01 : 0));
      return [x + q.x, y + q.y, z + q.z];
    };
    for (let k = 0; k < rings.length - 1; k++) for (let i = 0; i < N; i++) {
      if (k === 0) quad(tr, at(0, 0), at(1, i), at(1, i + 1), at(1, i + 1), nn.toArray());
      else quad(tr, at(k, i), at(k, i + 1), at(k + 1, i + 1), at(k + 1, i), nn.toArray());
    }
    ctx.B.add('solid', prep(triGeo(tr), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.spot).multiplyScalar(0.9 + 0.1 * ny); vary(out, px, py, pz, 0.02); }));
  }
  // underneath: gills from the wall (r0) to the rim
  const r0 = opts.gill || 0.3, nf = opts.fins || 72, gc = opts.gillCol || PAL.gill;
  ctx.B.add('solid', prep(new THREE.CircleGeometry(R * 1.005, segs), MQ(x, y - 0.002, z, quatEuler(Math.PI / 2, 0, 0)), (px, py, pz, nx, ny, nz, out) => {
    out.copy(gc).multiplyScalar(0.80 + 0.1 * Math.sin(Math.atan2(pz - z, px - x) * segs));
  }));
  const tris = [];
  for (let i = 0; i < nf; i++) {
    const a = (i / nf) * Math.PI * 2, ca = Math.cos(a), sa = Math.sin(a), r1 = R * 0.965;
    const A = [x + ca * r0, y - 0.01, z + sa * r0], B = [x + ca * r1, y - 0.01, z + sa * r1];
    tris.push([A, B, [x + ca * r1 * 0.9, y - gd, z + sa * r1 * 0.9]], [A, [x + ca * r1 * 0.9, y - gd, z + sa * r1 * 0.9], [x + ca * (r0 + 0.2), y - gd * 0.6, z + sa * (r0 + 0.2)]]);
  }
  ctx.B.add('solid', prep(triGeo(tris, true), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(gc).multiplyScalar(0.66 + 0.2 * clamp((py - y) / gd + 1, 0, 1)); }));
}

/** A lamp: a post with a glowing mushroom cap. */
export const lamp = logged('lamp', (ctx, x, z, gy, h = 2.2, tint = 0) => {
  if (ctx.solid) ctx.W.addCapsule(x, gy - 0.1, z, x, gy + h, z, 0.07, MAT.cap);
  capsuleVisual(ctx, x, gy - 0.1, z, x, gy + h, z, 0.065, (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.stem).lerp(PAL.stem2, 0.5 + 0.4 * nx); }, 7);
  if (ctx.solid) ctx.W.addEllipsoid(x, gy + h, z, 0.36, 0.26, 0.36, MAT.cap, 1);
  shine(ctx, x, gy + h - 0.1, z, tint ? 1 : 0, 2.6, 7.5);
  ctx.B.add('glow', prep(new THREE.SphereGeometry(1, 14, 5, 0, Math.PI * 2, 0, Math.PI / 2), MQ(x, gy + h, z, null, 0.36, 0.26, 0.36), tint ? PAL.lantern2 : PAL.lantern1));
  ctx.B.add('glow', prep(new THREE.CircleGeometry(0.35, 14), MQ(x, gy + h, z, quatEuler(Math.PI / 2, 0, 0)), PAL.spot));
});

/** A lantern on a string from a ceiling. */
export const hangLamp = logged('hangLamp', (ctx, x, y, z, len, tint = 0, s = 1) => {
  ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.012, 0.012, len, 4, 1, true), MQ(x, y - len / 2, z), PAL.rope));
  const by = y - len;
  ctx.B.add('solid', prep(new THREE.ConeGeometry(0.2 * s, 0.14 * s, 8), MQ(x, by + 0.02, z), NEW.beam));
  ctx.B.add('glow', prep(new THREE.IcosahedronGeometry(0.15 * s, 1), MQ(x, by - 0.13 * s, z), tint ? PAL.lantern2 : PAL.lantern1));
  if (ctx.solid) {
    (ctx.places.lamps ||= []).push([x, by - 0.13 * s, z, tint ? 1 : 0, s, 7.5]);
    shine(ctx, x, by - 0.16 * s, z, tint ? 1 : 0, 2.7 * s, 9.0, 0.3);
    ctx.W.addSphere(x, by - 0.13 * s, z, 0.15 * s, MAT.cap);
    ctx.W.addCylinder(x, by, z, 0.17 * s, 0.05 * s, MAT.wood, 0.03);
    ctx.W.addCapsule(x, by, z, x, y, z, 0.02, MAT.wood);
  }
});

// -------------------------------------------------------- the mushroom house
/** A line through [[y, r], ...] by height. */
export const along1 = (pr) => (y) => {
  for (let i = 0; i < pr.length - 1; i++) if (y <= pr[i + 1][0]) { const [a, ra] = pr[i], [b, rb] = pr[i + 1]; return ra + (rb - ra) * clamp((y - a) / (b - a), 0, 1); }
  return pr[pr.length - 1][1];
};

export const HOUSE = { r: 5.1, thick: 0.36, wall: 3.65, capR: 8.3, capH: 4.5, door: 0.31, doorH: 2.85 };

/**
 * Where you spawn: a giant hollow mushroom. A round room with a wide door (to
 * -z), three windows you can climb through, a wooden floor, lanterns, and the
 * red cap as its roof (with steps up to it at the back).
 */
export const house = logged('house', (ctx, x, z, gy) => {
  const { r, thick, wall, capR, capH, door, doorH } = HOUSE;
  const m = upright(x, z);
  const ob = objBegin(ctx, 'house', [x, z, gy, r, wall, capR, capH]);
  const win = [[-1.92, 0.155], [1.92, 0.155], [Math.PI, 0.21]];
  const wy0 = gy + 1.05, wy1 = gy + 2.35;
  const prof = [[gy - 0.25, r + thick + 0.5], [gy, r + thick + 0.5], [gy + 0.35, r + thick + 0.19], [gy + 0.95, r + thick], [gy + wall, r + thick]], flare = along1(prof);
  ringWall(ctx, m, {
    levels: [gy - 0.25, gy, gy + 0.17, gy + 0.35, gy + 0.75, gy + 0.95, gy + 1.7, gy + 2.35, gy + 3.0, gy + wall], out: flare, inn: () => r, seg: 0.13, mat: MAT.cap, colSeg: 0.27, prof,
    open: [{ a: 0, w: door, y0: gy - 0.26, y1: gy + doorH, arch: 1.15 }, ...win.map(([a, w]) => ({ a, w, y0: wy0, y1: wy1, arch: 0.5 }))],
    paint: (px, py, pz, nx, ny, nz, out) => {
      const a = Math.atan2(px - x, z - pz);
      out.copy(PAL.stem).lerp(PAL.stem2, 0.25 + 0.5 * vnoise(a * 9, py * 0.7, 3.3) + 0.12 * Math.sin(a * 46));
      out.multiplyScalar(0.74 + 0.26 * clamp((py - gy) / 1.6, 0, 1)); vary(out, px, py, pz, 0.035);
      if (py - gy < 0.5 && vnoise(px * 1.4, py * 2, pz * 1.4) > 0.55) out.lerp(PAL.moss, 0.6);
    },
    paintIn: (px, py, pz, nx, ny, nz, out) => {
      const a = Math.atan2(px - x, z - pz), t = py - gy;
      out.copy(NEW.plaster).lerp(NEW.plaster2, 0.45 * vnoise(a * 5, t * 1.2, 1.1));
      if (t < 0.75) out.copy(NEW.floor2).multiplyScalar(0.86 + 0.22 * (Math.floor(a * 22) & 1 ? 1 : 0.4));
      // (the wall away from the sun gets the lanterns' warm light)
      const dark = clamp(0.35 + (nx * 0.62 - nz * 0.66) * 0.9, 0, 1);
      out.r = Math.min(1, out.r * (1 + 0.12 * dark)); out.g *= 1 - 0.09 * dark; out.b *= 1 - 0.34 * dark;
      vary(out, px, py, pz, 0.02);
    },
    paintEdge: (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.stem2).multiplyScalar(0.92); },
    post: lumpyFn(x, gy + 1.5, z, 0.035, 1.1, 2.2),
    postIn: () => {},
  });
  // a rail along the wall inside, over the wooden panels
  const trim = (y, rr, w, h, skip) => {
    const N = 60, tr = [];
    for (let i = 0; i < N; i++) {
      const a0 = (i / N) * Math.PI * 2, a1 = ((i + 1) / N) * Math.PI * 2, am = (a0 + a1) / 2;
      if (skip(am)) continue;
      const e = m.out(am), n = [-e[0], 0, -e[2]];
      quad(tr, m.at(a0, y, rr - w), m.at(a1, y, rr - w), m.at(a1, y + h, rr - w), m.at(a0, y + h, rr - w), n);
      quad(tr, m.at(a0, y + h, rr), m.at(a1, y + h, rr), m.at(a1, y + h, rr - w), m.at(a0, y + h, rr - w), [0, 1, 0]);
      quad(tr, m.at(a0, y, rr), m.at(a1, y, rr), m.at(a1, y, rr - w), m.at(a0, y, rr - w), [0, -1, 0]);
    }
    ctx.B.add('solid', prep(triGeo(tr), I4(), beamPaint));
  };
  const near = (a, b, w) => { let d = Math.abs(a - b) % (Math.PI * 2); if (d > Math.PI) d = Math.PI * 2 - d; return d < w; };
  trim(gy + 0.75, r, 0.06, 0.09, (a) => near(a, 0, door + 0.03));
  trim(gy + wall - 0.16, r, 0.12, 0.16, () => false);
  // the frames: door and windows, inside and out
  const frame = (a, w, y0, y1, arch, rr, t, sill) => {
    const pts = [[-1, y0]];
    const N = 8;
    for (let i = 0; i <= N; i++) { const u = -1 + (2 * i) / N; pts.push([u, y1 - arch + arch * Math.sqrt(Math.max(0, 1 - u * u))]); }
    pts.push([1, y0]);
    if (sill) pts.push([-1, y0]);
    for (let i = 0; i < pts.length - 1; i++) {
      const p = m.at(a + pts[i][0] * w, pts[i][1], rr), q = m.at(a + pts[i + 1][0] * w, pts[i + 1][1], rr);
      if (sill && i === pts.length - 2) { // the sill bends with the wall
        const K = 3;
        for (let k = 0; k < K; k++) beam(ctx, m.at(a + w - (2 * w * k) / K, y0, rr), m.at(a + w - (2 * w * (k + 1)) / K, y0, rr), t);
      } else beam(ctx, p, q, t);
    }
  };
  frame(0, door, gy, gy + doorH, 1.15, r + thick + 0.06, 0.12, false);
  frame(0, door, gy, gy + doorH, 1.15, r - 0.02, 0.09, false);
  for (const [a, w] of win) { frame(a, w, wy0, wy1, 0.5, r + thick + 0.03, 0.08, true); frame(a, w, wy0, wy1, 0.5, r - 0.01, 0.06, true); }
  // the floor: planks, a round rug in the middle
  ctx.bare.push([x, z, r + 0.95]);
  const pw = 0.42, fl = [];
  for (let u = -r; u < r; u += pw) {
    const u1 = Math.min(u + pw * 0.955, r), h0 = Math.sqrt(Math.max(0, (r + 0.05) ** 2 - u * u)), h1 = Math.sqrt(Math.max(0, (r + 0.05) ** 2 - u1 * u1));
    const k = Math.round(u / pw), cut = [-1, -0.36 + 0.3 * ((k * 0.37) % 1), 0.36 + 0.25 * ((k * 0.61) % 1), 1];
    for (let i = 0; i < 3; i++) quad(fl, [x + u, gy + 0.02, z + cut[i] * h0 + 0.015], [x + u1, gy + 0.02, z + cut[i] * h1 + 0.015], [x + u1, gy + 0.02, z + cut[i + 1] * h1 - 0.015], [x + u, gy + 0.02, z + cut[i + 1] * h0 - 0.015], [0, 1, 0]);
  }
  ctx.B.add('solid', prep(new THREE.CircleGeometry(r + 0.1, 40), MQ(x, gy + 0.008, z, quatEuler(-Math.PI / 2, 0, 0)), NEW.beam2));
  ctx.B.add('solid', prep(triGeo(fl), I4(), (px, py, pz, nx, ny, nz, out) => {
    const k = Math.floor((px - x + r) / pw), j = Math.floor((pz - z + 6) / 2.7);
    out.copy(NEW.floor1).lerp(NEW.floor2, WX.phash(k * 3.1, j * 7.7, 0.5) * 0.85); vary(out, px, py, pz, 0.02);
  }));
  const rug = [[2.05, NEW.rug1], [1.78, NEW.rug2], [1.62, NEW.rug1], [1.05, NEW.rug3], [0.88, NEW.rug2], [0.72, NEW.rug1]];
  rug.forEach(([rr, c], i) => ctx.B.add('solid', prep(new THREE.CircleGeometry(rr, 36), MQ(x, gy + 0.028 + i * 0.003, z - 0.1, quatEuler(-Math.PI / 2, 0, 0)), c)));
  // the roof
  capTop(ctx, x, gy + wall, z, capR, capH, PAL.capRed, 26, { gill: 0.25, fins: 90, gillDeep: 0.16, segs: 48 });
  // a little crooked chimney
  const chx = x + 3.1, chz = z + 2.6, chy = gy + wall + capH * Math.sqrt(1 - (3.1 ** 2 + 2.6 ** 2) / capR ** 2);
  if (ctx.solid) { ctx.W.addCapsule(chx, chy - 0.6, chz, chx + 0.1, chy + 0.95, chz, 0.31, MAT.stone); ctx.W.addCylinder(chx + 0.1, chy + 1.2, chz, 0.41, 0.08, MAT.stone, 0.03); }
  ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.29, 0.36, 1.9, 9), MQ(chx + 0.05, chy + 0.25, chz, quatEuler(0, 0, -0.06)), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.stone1).lerp(PAL.stone2, vnoise(px * 5, Math.floor(py * 5) * 1.7, pz * 5)); vary(out, px, py, pz, 0.08); }));
  ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.42, 0.42, 0.16, 9), MQ(chx + 0.1, chy + 1.2, chz), NEW.beam2));
  objEnd(ctx, ob);
  // lanterns inside, lamps by the door
  for (const [lx, lz, ln, t] of [[-2.2, -1.4, 0.75, 0], [2.2, -1.4, 0.75, 0], [0, 2.4, 0.6, 1]]) hangLamp(ctx, x + lx, gy + wall - 0.05, z + lz, ln, t, 1.15);
  for (const s of [-1, 1]) lamp(ctx, x + s * 2.6, z - r - thick - 1.0, gy, 1.9, 0);
  // stools
  for (const [a, rr] of [[2.45, 3.6], [2.85, 4.1], [-2.5, 3.8]]) {
    const p = m.at(a, 0, rr);
    WX.mushroom(ctx, p[0], p[2], gy, 0.34, 0.42, 0.17, 'tan', { stemR: 0.13, noSkirt: true });
  }
  perch(ctx, x, gy + wall + capH, z, 1.6);
  // up onto the roof: big shelf mushrooms at the back
  // (the last one stands clear of the cap's edge, so you can get past it)
  const back = [[2.5, 1.0, 1.15], [2.72, 2.05, 2.45], [2.92, 3.1, 3.85]];
  for (const [a, h, o] of back) {
    const p = m.at(a, 0, r + thick + o), oo = objBegin(ctx, 'shelf', [p[0], gy + h, p[2], gy, x, z]);
    if (ctx.solid) ctx.W.addCylinder(p[0], gy + h, p[2], 0.62, 0.09, MAT.cap, 0.06);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.62, 0.52, 0.2, 14), MQ(p[0], gy + h, p[2]), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.capTan).multiplyScalar(ny > 0.5 ? 0.92 + 0.08 * Math.sin(Math.hypot(px - p[0], pz - p[2]) * 20) : 0.72); vary(out, px, py, pz, 0.05); }));
    capsuleVisual(ctx, p[0], gy - 0.1, p[2], p[0], gy + h - 0.08, p[2], 0.13, PAL.stem2, 7);
    if (ctx.solid) ctx.W.addCapsule(p[0], gy - 0.1, p[2], p[0], gy + h - 0.1, p[2], 0.13, MAT.cap);
    objEnd(ctx, oo);
    perch(ctx, p[0], gy + h + 0.09, p[2], 0.3);
  }
});

// -------------------------------------------------- the great blossom tree
/** A ring of planks round something, with a rail (left open where `gaps` say). */
export const ringDeck = logged('ringDeck', (ctx, x, y, z, r0, r1, a0, a1, gaps = []) => {
  const m = upright(x, z), n = Math.max(2, Math.round((a1 - a0) / 0.42)), da = (a1 - a0) / n;
  for (let i = 0; i < n; i++) {
    const am = a0 + da * (i + 0.5);
    // (a wide ring in two: a flat piece as wide as the middle left holes at the edge)
    if (ctx.solid) { const parts = r1 / r0 > 1.5 ? 3 : 2; for (let k = 0; k < parts; k++) ringBox(ctx, m, am, da / 2, y - 0.11, 0.11, r0 + ((r1 - r0) * k) / parts, r0 + ((r1 - r0) * (k + 1)) / parts, MAT.wood); }
    for (let k = 0; k < 3; k++) {
      const p0 = a0 + da * (i + k / 3) + 0.006, p1 = a0 + da * (i + (k + 1) / 3) - 0.006, tr = [], e = m.out((p0 + p1) / 2), s = m.side((p0 + p1) / 2);
      const c = [m.at(p0, y, r0), m.at(p1, y, r0), m.at(p1, y, r1), m.at(p0, y, r1)], d = c.map((q) => [q[0], y - 0.22, q[2]]);
      quad(tr, ...c, [0, 1, 0]); quad(tr, ...d, [0, -1, 0]); quad(tr, c[2], c[3], d[3], d[2], e); quad(tr, c[1], c[2], d[2], d[1], s); quad(tr, c[0], c[3], d[3], d[0], [-s[0], 0, -s[2]]);
      const sh = 0.85 + ctx.rng() * 0.28;
      ctx.B.add('solid', prep(triGeo(tr), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.plank).lerp(PAL.plank2, ny > 0.5 ? 0 : 0.5).multiplyScalar(sh); vary(out, px, py, pz, 0.04); }));
    }
    // a strut down to the trunk
    const o = m.at(am, y - 0.24, r1 - 0.35), t = m.at(am, y - 1.35, r0 - 0.05);
    beam(ctx, o, t, 0.08);
    if (i % 2 === 0) { const p = m.at(am, y, (r0 + r1) / 2 + 0.1); perch(ctx, p[0], y, p[2], (r1 - r0) * 0.3); }
  }
  const isGap = (a) => gaps.some(([g, w]) => { let d = Math.abs(a - g) % (Math.PI * 2); if (d > Math.PI) d = Math.PI * 2 - d; return d < w; });
  const N = n * 2;
  for (let i = 0; i <= N; i++) {
    const a = a0 + ((a1 - a0) * i) / N;
    if (!isGap(a)) { const p = m.at(a, y - 0.05, r1 - 0.07); beam(ctx, p, [p[0], y + 0.62, p[2]], 0.04, plankPaint(0.3)); }
    if (i < N && !isGap(a) && !isGap(a + (a1 - a0) / N)) beam(ctx, m.at(a, y + 0.62, r1 - 0.07), m.at(a + (a1 - a0) / N, y + 0.62, r1 - 0.07), 0.05, beamPaint, false);
  }
  // (solid: the rail, in pieces twice as long)
  if (ctx.solid) for (let i = 0; i < N;) {
    const f = (k) => a0 + ((a1 - a0) * k) / N;
    if (isGap(f(i)) || isGap(f(i + 1))) { i++; continue; }
    const e = i + 2 <= N && !isGap(f(i + 2)) ? i + 2 : i + 1, p = m.at(f(i), y + 0.62, r1 - 0.09), q = m.at(f(e), y + 0.62, r1 - 0.09);
    ctx.W.addCapsule(...p, ...q, 0.055, MAT.wood);
    i = e;
  }
});

export const TREE = { r0: 3.0, r1: 2.45, inn: 1.8, top: 12.6 };

/**
 * The great tree: hollow, with doors at the foot and ledges winding up inside
 * to a way out at the top, two decks round it, and pink blossoms.
 */
export const greatTree = logged('greatTree', (ctx, x, z, gy, gates = { low: [], high: [] }) => {
  const { r0, r1, inn, top } = TREE;
  const m = upright(x, z);
  const ob = objBegin(ctx, 'tree', [x, z, gy, top, 2.6, 6.5]);
  const prof = [[gy - 0.4, 4.0], [gy + 0.5, 3.22], [gy + 1.3, 2.88], [gy + 6.0, r1 + 0.02], [gy + 10.6, r1], [gy + top, r1 + 0.42]], out = along1(prof);
  const lv = [-0.4, 0.05, 0.5, 0.9, 1.3, 2.0, 2.7, 3.35, 4.0, 4.65, 5.3, 6.0, 6.65, 7.3, 7.95, 8.6, 9.25, 9.9, 10.6, 11.25, 11.9, top].map((y) => gy + y);
  const open = [{ a: Math.PI, w: 0.42, y0: gy - 0.41, y1: gy + 2.25, arch: 0.7 }, { a: 0.35, w: 0.42, y0: gy - 0.41, y1: gy + 2.1, arch: 0.7 },
    { a: 1.9, w: 0.40, y0: gy + 5.0, y1: gy + 7.0, arch: 0.6 }, { a: -1.2, w: 0.40, y0: gy + 9.2, y1: gy + 11.2, arch: 0.6 }, { a: -2.3, w: 0.24, y0: gy + 3.3, y1: gy + 4.2, arch: 0.4 }, { a: 0.6, w: 0.24, y0: gy + 7.6, y1: gy + 8.5, arch: 0.4 }];
  ringWall(ctx, m, {
    levels: lv, out, inn: () => inn, seg: 0.2, colSeg: 0.32, mat: MAT.wood, open, prof,
    paint: barkPaint(x, z, gy), post: barkFn(x, z, 0.018), postIn: () => {},
    paintIn: (px, py, pz, nx, ny, nz, o) => { const a = Math.atan2(px - x, z - pz); o.copy(PAL.plank).lerp(PAL.plank2, 0.3 + 0.6 * vnoise(a * 7, py * 0.4, 2.2)); o.multiplyScalar(1.0 + 0.25 * clamp((py - gy) / 12, 0, 1)); vary(o, px, py, pz, 0.05); },
    paintEdge: (px, py, pz, nx, ny, nz, o) => { o.copy(PAL.plank).lerp(PAL.plank2, 0.4); vary(o, px, py, pz, 0.05); },
  });
  // roots
  for (let i = 0; i < 9; i++) {
    const a = 0.35 + 0.72 + i * 0.6;
    if ([Math.PI, 0.35, 0.35 + Math.PI * 2].some((d) => Math.abs(a - d) < 0.55 || Math.abs(a - d - Math.PI * 2) < 0.55)) continue;
    const p0 = m.at(a, gy + 0.9, 2.9), p1 = m.at(a + 0.05, gy + 0.22, 4.3), p2 = m.at(a + 0.16, gy - 0.3, 5.6);
    WX.branch(ctx, ...p0, ...p1, 0.46, gy); WX.branch(ctx, ...p1, ...p2, 0.27, gy);
  }
  // ledges up the inside
  for (let i = 0; i < 9; i++) {
    const a = 2.2 + i * 1.18, h = 1.0 + i * 1.22, p = m.at(a, 0, inn - 0.42);
    if (ctx.solid) ctx.W.addCylinder(p[0], gy + h, p[2], 0.5, 0.08, MAT.cap, 0.05);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.5, 0.4, 0.17, 12), MQ(p[0], gy + h, p[2]), (px, py, pz, nx, ny, nz, o) => { o.copy(PAL.capTan).multiplyScalar(ny > 0.5 ? 1 : 0.72); vary(o, px, py, pz, 0.05); }));
    perch(ctx, p[0], gy + h + 0.08, p[2], 0.25);
    { const q = m.at(a + 1.7, 0, inn - 0.1); ctx.B.add('glow', prep(new THREE.SphereGeometry(1, 9, 4, 0, Math.PI * 2, 0, Math.PI / 2), MQ(q[0], gy + h + 0.6, q[2], null, 0.2, 0.15, 0.2), i % 2 ? PAL.lantern2 : PAL.lantern1)); if (ctx.solid) ctx.W.addEllipsoid(q[0], gy + h + 0.6, q[2], 0.2, 0.15, 0.2, MAT.cap, 1); const e = m.at(a + 1.7, 0, inn - 0.45); shine(ctx, e[0], gy + h + 0.7, e[2], i % 2, 0.9, 4.0); }
  }
  objEnd(ctx, ob);
  if (ctx.solid) (ctx.places.lamps ||= []).push([x, gy + 2.7, z, 0, 0.7, 3.6], [x, gy + 6.3, z, 1, 0.6, 3.6], [x, gy + 10.0, z, 0, 0.7, 3.8]);
  // decks round it, and shelf steps up to the first on the outside
  ringDeck(ctx, x, gy + 5.0, z, 2.55, 4.7, 0.2, 5.1, [[4.25, 0.2], [5.1, 0.35], [0.2, 0.2], ...gates.low.map((a) => [a, 0.2])]);
  ringDeck(ctx, x, gy + 9.2, z, 2.4, 4.2, 3.2, 6.6, [[3.2, 0.35], [6.6, 0.3], ...gates.high.map((a) => [a, 0.22])]);
  // (each grows out of the trunk: as far in as it's thick there)
  for (const [h, a, r] of [[1.25, 3.05, 0.74], [2.45, 3.5, 0.74], [3.7, 3.95, 0.74], [6.3, 0.75, 0.68], [7.6, 1.25, 0.68]]) WX.shelfSteps(ctx, x, z, gy, out(gy + h) + r - 0.24, r, [[h, a]]);
  // the top: a floor over the hollow with a hole, and the blossoms
  ringDeck(ctx, x, gy + top + 0.1, z, 0.95, 3.4, -0.35, 4.6, [[4.6, 0.3], [-0.35, 0.3]]);
  leaves(ctx, 'pink', () => {
    const cy = gy + top + 3.6;
    leafBlob(ctx, x - 0.3, cy + 1.5, z - 0.2, 3.6, 2.1, 3.6);
    for (let i = 0; i < 7; i++) {
      const a = (i / 7) * Math.PI * 2 + 0.35, d = 4.5 + 0.5 * Math.sin(i * 2.3), s = 2.35 + 0.35 * Math.sin(i * 1.7 + 1);
      const p = m.at(a, cy - 0.6 + 0.7 * Math.sin(i * 1.9), d);
      const b0 = m.at(a, gy + top - 0.9, 2.0);
      WX.branch(ctx, ...b0, p[0] - (p[0] - x) * 0.12, p[1] - s * 0.35, p[2] - (p[2] - z) * 0.12, 0.34, gy);
      leafBlob(ctx, p[0], p[1], p[2], s, s * 0.68, s);
      if (i % 2 === 0) vine(ctx, p[0] + 0.4, p[1] - s * 0.6, p[2] - 0.3, 1.6 + ctx.rng() * 1.4);
      perch(ctx, p[0], p[1] + s * 0.68, p[2], s * 0.35);
    }
    for (const a of [0.27, 3.57, 5.2]) { // trunk pieces that carry the middle of the crown (not in the way up there)
      const p0 = m.at(a, gy + top - 0.6, 2.2), p1 = m.at(a, cy + 0.6, 0.8);
      WX.branch(ctx, ...p0, ...p1, 0.3, gy);
    }
    perch(ctx, x - 0.3, cy + 3.6, z - 0.2, 1.2);
    // two outer branches with their own tufts, over the lower deck
    for (const [a, h] of [[2.75, 7.2], [5.7, 6.6]]) {
      const p0 = m.at(a, gy + h, 2.2), p1 = m.at(a, gy + h + 1.0, 5.4);
      WX.branch(ctx, ...p0, ...p1, 0.3, gy);
      leafBlob(ctx, p1[0], p1[1] + 0.7, p1[2], 1.5, 1.0, 1.5);
      perch(ctx, p1[0], p1[1] + 1.7, p1[2], 0.5);
    }
  });
  // petals on the ground
  for (let i = 0; i < 70; i++) {
    const a = ctx.rng() * Math.PI * 2, d = 3.6 + Math.sqrt(ctx.rng()) * 5.5, p = m.at(a, gy + 0.015 + ctx.rng() * 0.01, d);
    ctx.B.add('solid', prep(new THREE.CircleGeometry(0.07 + ctx.rng() * 0.05, 5), MQ(p[0], p[1], p[2], quatEuler(-Math.PI / 2, 0, ctx.rng() * 6), 1, 0.6, 1), ctx.rng() < 0.5 ? NEW.pink1 : NEW.pink3));
  }
});

// ------------------------------------------------------- bridges and slides
/** A plank bridge on ropes from a to b (sagging a little in the middle). */
export const bridge = logged('bridge', (ctx, a, b, w = 0.62, sag = 0.4) => {
  const L = Math.hypot(b[0] - a[0], b[2] - a[2]), yaw = Math.atan2(b[0] - a[0], b[2] - a[2]);
  const at = (t, side = 0, up = 0) => [a[0] + (b[0] - a[0]) * t + Math.cos(yaw) * side, a[1] + (b[1] - a[1]) * t - sag * 4 * t * (1 - t) + up, a[2] + (b[2] - a[2]) * t - Math.sin(yaw) * side];
  const n = Math.max(4, Math.round(L / 0.36));
  for (let i = 0; i < n; i++) {
    const t = (i + 0.5) / n, p = at(t), p0 = at(t - 0.02), p1 = at(t + 0.02), pitch = Math.atan2(p1[1] - p0[1], Math.hypot(p1[0] - p0[0], p1[2] - p0[2]));
    const q = quatY(yaw).multiply(quatEuler(-pitch, 0, (ctx.rng() - 0.5) * 0.05));
    const sh = 0.82 + ctx.rng() * 0.3;
    ctx.B.add('solid', prep(new THREE.BoxGeometry(w * 2, 0.07, (L / n) * 0.84), MQ(p[0], p[1] - 0.035, p[2], q), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.plank).lerp(PAL.plank2, ny > 0.5 ? 0.1 : 0.55).multiplyScalar(sh); vary(out, px, py, pz, 0.04); }));
  }
  const k = Math.max(3, Math.round(L / 1.5));
  for (let i = 0; i < k; i++) {
    const p0 = at(i / k), p1 = at((i + 1) / k), mid = [(p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2, (p0[2] + p1[2]) / 2], len = Math.hypot(p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]);
    const q = quatY(yaw).multiply(quatEuler(-Math.atan2(p1[1] - p0[1], Math.hypot(p1[0] - p0[0], p1[2] - p0[2])), 0, 0));
    if (ctx.solid) ctx.W.addBox(mid[0], mid[1] - 0.05, mid[2], w, 0.05, len / 2 + 0.03, q, MAT.wood, 0.02);
    for (const s of [-1, 1]) {
      const r0 = at(i / k, s * (w + 0.02), 0.82 - 0.12 * Math.sin((Math.PI * i) / k)), r1 = at((i + 1) / k, s * (w + 0.02), 0.82 - 0.12 * Math.sin((Math.PI * (i + 1)) / k));
      if (ctx.solid) ctx.W.addCapsule(...r0, ...r1, 0.04, MAT.wood);
      capsuleVisual(ctx, ...r0, ...r1, 0.035, PAL.rope, 5);
      const f = at(i / k, s * (w + 0.0), -0.03);
      if (i > 0) { capsuleVisual(ctx, ...f, ...r0, 0.018, PAL.rope, 4); if (ctx.solid) ctx.W.addCapsule(...f, ...r0, 0.02, MAT.wood); }
    }
    if (i > 0) perch(ctx, ...at(i / k, 0, 0.04), 0.35);
  }
  for (const t of [0, 1]) for (const s of [-1, 1]) { const p = at(t, s * (w + 0.03)); beam(ctx, [p[0], p[1] - 0.3, p[2]], [p[0], p[1] + 0.95, p[2]], 0.07); }
});

/** A smooth slide through the points (a bend is rounded off): a red floor between two walls that go all the way down. */
export const slide = logged('slide', (ctx, pts, w = 0.55, high = 0.34) => {
  const cv = new THREE.CatmullRomCurve3(pts.map((p) => new V(...p)), false, 'centripetal');
  const L = cv.getLength(), n = Math.max(8, Math.round(L / 0.42)), P = [], S = [], T = 0.09, B = -0.1;
  for (let i = 0; i <= n; i++) {
    const t = cv.getTangentAt(i / n);
    P.push(cv.getPointAt(i / n)); S.push(new V(t.z, 0, -t.x).normalize());
  }
  const pt = (i, u, up) => [P[i].x + S[i].x * u, P[i].y + up, P[i].z + S[i].z * u];
  const F = [[-w, 0.11], [-w * 0.84, 0.03], [-w * 0.45, 0.0], [w * 0.45, 0.0], [w * 0.84, 0.03], [w, 0.11]]; // the floor, from wall to wall
  const red = [], gold = [];
  for (let i = 0; i < n; i++) {
    const strip = (tris, a, b, dir) => quad(tris, pt(i, ...a), pt(i, ...b), pt(i + 1, ...b), pt(i + 1, ...a), dir);
    const sm = S[i].clone().add(S[i + 1]).normalize(), out = (k) => [sm.x * k, 0, sm.z * k];
    for (let k = 0; k < F.length - 1; k++) strip(red, F[k], F[k + 1], [0, 1, 0]);
    for (const k of [-1, 1]) {
      strip(red, [k * w, 0.11], [k * w, high], out(-k));          // the wall's inside
      strip(gold, [k * w, high], [k * (w + T), high], [0, 1, 0]); // its top
      strip(gold, [k * (w + T), high], [k * (w + T), B], out(k)); // and its outside
    }
    strip(gold, [-w - T, B], [w + T, B], [0, -1, 0]);
    if (ctx.solid) {
      const a = P[i], b = P[i + 1], c = a.clone().add(b).multiplyScalar(0.5), d = b.clone().sub(a), len = d.length();
      const q = quatY(Math.atan2(d.x, d.z)).multiply(quatEuler(-Math.atan2(d.y, Math.hypot(d.x, d.z)), 0, 0));
      ctx.W.addBox(c.x, c.y - 0.05, c.z, w + 0.02, 0.05, len / 2 + 0.03, q, MAT.slide, 0.01);
      for (const k of [-1, 1]) {
        const e = new V(...pt(i, k * (w + T / 2), 0)), f = new V(...pt(i + 1, k * (w + T / 2), 0)), g = e.clone().add(f).multiplyScalar(0.5);
        ctx.W.addBox(g.x, g.y + (high + B) / 2, g.z, T / 2, (high - B) / 2, e.distanceTo(f) / 2 + 0.03, q, MAT.slide, 0.01);
      }
    }
  }
  // closed at both ends
  for (const i of [0, n]) {
    const t = cv.getTangentAt(i / n), dir = [t.x, 0, t.z].map((v) => (i ? v : -v));
    for (let k = 0; k < F.length - 1; k++) quad(gold, pt(i, F[k][0], B), pt(i, F[k + 1][0], B), pt(i, ...F[k + 1]), pt(i, ...F[k]), dir);
    for (const k of [-1, 1]) quad(gold, pt(i, k * w, B), pt(i, k * (w + T), B), pt(i, k * (w + T), high), pt(i, k * w, high), dir);
  }
  ctx.B.add('solid', prep(triGeo(red), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(NEW.slide1).multiplyScalar(0.72 + 0.33 * Math.max(0, ny)); }));
  ctx.B.add('solid', prep(triGeo(gold), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(NEW.slide2).multiplyScalar(0.78 + 0.22 * Math.abs(ny)); }));
  // legs
  for (let i = 3; i < n - 1; i += 5) {
    const g = WX.groundAt(ctx, P[i].x, P[i].z);
    if (g === null || P[i].y - g < 0.5) continue;
    for (const k of [-1, 1]) beam(ctx, pt(i, k * (w - 0.05), B + 0.03), [P[i].x + S[i].x * k * (w + 0.25), g - 0.1, P[i].z + S[i].z * k * (w + 0.25)], 0.06);
  }
});

/** A giant fallen, hollow trunk to run through (with a hole in its top). */
export const hollowLog = logged('hollowLog', (ctx, A, B, inn, out) => {
  const ob = objBegin(ctx, 'log', [...A, ...B, out]);
  const m = along(A, B), L = Math.hypot(B[0] - A[0], B[1] - A[1], B[2] - A[2]);
  const lv = []; for (let i = 0; i <= 14; i++) lv.push((L * i) / 14);
  const top = Math.PI; // (0 is down for a lying one)
  ringWall(ctx, m, {
    levels: lv, out: () => out, inn: () => inn, seg: 0.24, colSeg: 0.4, mat: MAT.wood, zones: [0, L],
    open: [{ a: top, w: 0.62, y0: L * 0.42, y1: L * 0.64 }],
    paint: (px, py, pz, nx, ny, nz, o) => {
      o.copy(PAL.bark).lerp(PAL.bark2, vnoise(px * 1.1, py * 2.6, pz * 1.1)); vary(o, px, py, pz, 0.07);
      if (ny > 0.35 && vnoise(px * 0.9, 2.2, pz * 0.9) > 0.38) o.lerp(PAL.moss, 0.75);
    },
    paintIn: (px, py, pz, nx, ny, nz, o) => { o.copy(PAL.plank2).lerp(PAL.bark2, 0.3 + 0.5 * vnoise(px, py * 3, pz)); vary(o, px, py, pz, 0.05); },
    paintEdge: (px, py, pz, nx, ny, nz, o) => { o.copy(PAL.plank).multiplyScalar(0.9 + 0.12 * Math.sin(py * 14)); },
    post: roundLumps(A, B, 0.035, 1.4), postIn: () => {},
  });
  for (const [t, a, s] of [[0.2, 2.5, 1.5], [0.32, 3.6, 1.1], [0.75, 2.9, 1.7], [0.86, 3.7, 1.0]]) { const p = m.at(a, L * t, out * 0.98); tinyShroom(ctx, p[0], p[1], p[2], s, ctx.rng() < 0.5 ? PAL.capRed : PAL.capViolet, false); }
  // a broken branch stub
  const s0 = m.at(2.2, L * 0.3, out * 0.8), s1 = m.at(2.0, L * 0.24, out + 1.0);
  WX.branch(ctx, ...s0, ...s1, 0.24, A[1] - 2);
  objEnd(ctx, ob);
  for (const t of [0.12, 0.3, 0.76, 0.92]) { const p = m.at(top, L * t, out * 1.02); perch(ctx, p[0], p[1], p[2], 0.35); }
  for (const t of [0.05, 0.35, 0.65, 0.95]) { const p = m.at(0, L * t, inn); perch(ctx, p[0], p[1], p[2], 0.35); }
});

// ------------------------------------------------------------------- water
/** Running water: a band through the points (it flows from the first to the last). */
export const flow = logged('flow', (ctx, pts, w, kind) => {
  const cv = new THREE.CatmullRomCurve3(pts.map((p) => new V(...p)), false, 'centripetal');
  const L = cv.getLength(), n = Math.max(6, Math.round(L / 0.4)), p = [], c = [];
  const row = [];
  for (let i = 0; i <= n; i++) {
    const q = cv.getPointAt(i / n), t = cv.getTangentAt(i / n);
    const s = Math.hypot(t.x, t.z) > 0.15 ? new V(-t.z, 0, t.x).normalize() : row[i - 1][1];
    row.push([q, s, typeof w === 'function' ? w(i / n) : w]);
  }
  const K = 4;
  for (let i = 0; i < n; i++) for (let k = 0; k < K; k++) {
    const cr = (j, kk) => { const [q, s, ww] = row[j], u = -1 + (2 * kk) / K; return [[q.x + s.x * u * ww, q.y, q.z + s.z * u * ww], [kk / K, (L * j) / n, kind]]; };
    const a = cr(i, k), b = cr(i, k + 1), d = cr(i + 1, k + 1), e = cr(i + 1, k);
    for (const v of [a, b, d, a, d, e]) { p.push(...v[0]); c.push(...v[1]); }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  g.setAttribute('color', new THREE.Float32BufferAttribute(c, 3));
  ctx.B.add('flow', g);
});

/**
 * (builds 93, 94) The water you can swim in, the pool and the stream: its top in
 * one piece, its bed, the stones all along it, water lilies at the pool's
 * sides, reeds on the bank. The holes: dig.mjs.
 */
export const water = logged('water', (ctx) => {
  const w = ctx.water, rng = ctx.rng, [x, z, roll, R, H] = w.ball, rim = Math.sqrt(R * R - H * H), top = 0.05;
  const line = contour((px, pz) => w.dry(px, pz), [w.box[0], x + roll + R + 1, z - R - 1, Math.max(w.box[3], z + R + 1)], 0.2);
  // the water's top
  const L = line.map(([a, b]) => new THREE.Vector2(a, b)); if (THREE.ShapeUtils.isClockWise(L)) L.reverse();
  ctx.B.add('water', prep(triGeo(THREE.ShapeUtils.triangulateShape(L, []).map((t) => up(t.map((i) => [L[i].x, top, L[i].y])))), I4(), PAL.water1));
  // the bed: earth at the top, rock, sand at the bottom
  // (and a narrow rim under the ground all round, so nothing shines through between them)
  const P0 = ctx.bed.loop, rimTri = P0.flatMap((a, i) => {
    const b = P0[(i + 1) % P0.length], far = ([u, v]) => { const e = 0.02, gx = w.out(u + e, v) - w.out(u - e, v), gz = w.out(u, v + e) - w.out(u, v - e), l = Math.hypot(gx, gz) || 1; return [u + (gx / l) * 0.05, -0.012, v + (gz / l) * 0.05]; }, A = [a[0], 0, a[1]], B = [b[0], 0, b[1]];
    return [up([A, B, far(b)]), up([A, far(b), far(a)])];
  });
  ctx.B.add('bed', prep(triGeo([...ctx.bed.tris.map(([a, b, c]) => [a, c, b]), ...rimTri]), I4(), (px, py, pz, nx, ny, nz, c) => {
    const n = vnoise(px * 1.7, py * 1.7, pz * 1.7), m = vnoise(px * 0.9 + 4, py * 0.9 + 7, pz * 0.9 + 1), e = 1e-3, g = [w.hollow(px + e, py, pz) - w.hollow(px - e, py, pz), w.hollow(px, py + e, pz) - w.hollow(px, py - e, pz), w.hollow(px, py, pz + e) - w.hollow(px, py, pz - e)], flat = g[1] / Math.hypot(...g);
    if (flat + (vnoise(px * 1.1 + 1, 5, pz * 1.1 + 8) - 0.5) * 0.22 > 0.68) c.copy(NEW.sand1).lerp(NEW.sand2, clamp(n * 1.5 - 0.25, 0, 1));
    else { c.copy(PAL.rock1).lerp(NEW.rockDeep, clamp(n * 1.4 - 0.2, 0, 1)); if (m > 0.62 && flat > 0.2) c.lerp(PAL.moss, 0.7); }
    const k = clamp((py + 0.10 + (n - 0.5) * 0.12) / 0.24 + 1, 0, 1); c.lerp(NEW.earth, k * k * (3 - 2 * k) * (flat > 0.8 ? 0.35 : 1));
  }));
  // the stones, one after the other all along it (not where it runs over the edge)
  const S = [0]; for (let i = 0; i < line.length; i++) { const a = line[i], b = line[(i + 1) % line.length]; S.push(S[i] + Math.hypot(b[0] - a[0], b[1] - a[1])); }
  const end = w.line[w.line.length - 1];
  for (let s = 0, i = 0; s < S[line.length] - 0.25;) {
    const r = 0.2 + rng() * 0.15; while (S[i + 1] <= s) i++;
    const t = (s - S[i]) / (S[i + 1] - S[i]), a = line[i], b = line[(i + 1) % line.length], dx = b[0] - a[0], dz = b[1] - a[1], px = a[0] + dx * t, pz = a[1] + dz * t, e = 0.05;
    let ox = w.dry(px + e, pz) - w.dry(px - e, pz), oz = w.dry(px, pz + e) - w.dry(px, pz - e); const l = Math.hypot(ox, oz) || 1, o = (rng() - 0.3) * 0.1; ox /= l; oz /= l;
    const sx = px + ox * o, sz = pz + oz * o, turn = quatY(-Math.atan2(dz, dx) + (rng() - 0.5) * 0.5);
    s += r * 1.75 + 0.05 + rng() * 0.08;
    if (Math.hypot(sx, sz) > 23.75 || Math.hypot(sx - end[0], sz - end[1]) < 0.55) continue;
    if (ctx.solid) ctx.W.addEllipsoid(sx, 0.04, sz, r * 1.27, r * 0.58, r * 0.98, MAT.stone, 0, turn);
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(sx, 0.04, sz, turn, r * 1.3, r * 0.59, r), (qx, qy, qz, nx, ny, nz, c) => {
      c.copy(PAL.rock1).lerp(PAL.rock2, vnoise(qx * 3, qy * 3, qz * 3) * 0.7).multiplyScalar(0.85 + 0.15 * ny);
      if (ny > 0.7 && vnoise(qx * 4, 1, qz * 4) > 0.55) c.lerp(PAL.moss, 0.7);
    }));
  }
  // water lilies: near the pool's sides, out of your way (you see them from below too)
  for (const [an, inn, flower] of [[0.35, 0.55, 1], [0.62, 0.95, 0], [1.15, 0.5, 0], [2.95, 0.5, 1], [3.3, 0.9, 0], [5.55, 0.55, 0], [5.95, 0.6, 1]]) {
    const r = rim - inn, px = x + Math.sign(Math.cos(an)) * roll + Math.cos(an) * r, pz = z + Math.sin(an) * r, pr = 0.27 + rng() * 0.14, cut = rng() * Math.PI * 2;
    for (const s of [1, -1]) ctx.B.add('solid', prep(new THREE.CircleGeometry(pr, 10, s > 0 ? cut + 0.5 : Math.PI * 2 - cut - 0.5 - (Math.PI * 2 - 0.9), Math.PI * 2 - 0.9), MQ(px, 0.066 + s * 0.004, pz, quatEuler((-s * Math.PI) / 2, 0, 0)), (qx, qy, qz, nx, ny, nz, c) => {
      c.copy(PAL.leaf1).lerp(PAL.leaf2, vnoise(qx * 6, 1, qz * 6) * 0.6); if (s < 0) c.multiplyScalar(0.62);
    }));
    if (!flower) continue;
    for (let k = 0; k < 6; k++) { const pa = (k / 6) * Math.PI * 2; ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 0), MQ(px + Math.cos(pa) * 0.08, 0.13, pz + Math.sin(pa) * 0.08, quatY(-pa), 0.1, 0.035, 0.05), PAL.petalPink)); }
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(0.045, 0), MQ(px, 0.16, pz), PAL.flowerMid));
  }
  // reeds and cattails: on the bank behind the stones, in two clumps
  for (let i = 0, tries = 0; i < 18 && tries < 900; tries++) {
    const [cx, cz] = i < 10 ? [-15.35, -7.05] : [-12.75, -4.6], a = rng() * Math.PI * 2, d = Math.sqrt(rng()) * 0.95, px = cx + Math.cos(a) * d, pz = cz + Math.sin(a) * d, o = w.dry(px, pz);
    if (o < 0.34 || o > 1.0) continue;
    const h = 0.7 + rng() * 0.6, lean = (rng() - 0.5) * 0.25;
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.012, 0.02, h + 0.1, 3, 1, true), MQ(px, h / 2 - 0.05, pz, quatEuler(lean, 0, lean * 0.6)), PAL.leaf2));
    if (i % 2 === 0) ctx.B.add('solid', prep(new THREE.CapsuleGeometry(0.035, 0.14, 2, 5), MQ(px + lean * h * 0.6, h, pz - lean * h * 0.4), PAL.bark2));
    i++;
  }
  // for the game: the trench as numbers to look up (how far from its middle
  // line, the round shape there), and a little picture of the water: how deep,
  // how far along the stream and across, how far from the shore
  const c = 0.2, gx = Math.ceil((w.box[1] - w.box[0]) / c) + 1, gz = Math.ceil((w.box[3] - w.box[2]) / c) + 1, grid = new Float32Array(gx * gz * 3);
  for (let k = 0; k < gz; k++) for (let i = 0; i < gx; i++) { const q = w.near(w.box[0] + i * c, w.box[2] + k * c); grid.set([q.d, ...w.shape(q.deep)], (k * gx + i) * 3); }
  const p = 0.1, bx = [Math.min(...line.map((q) => q[0])) - 0.3, Math.min(...line.map((q) => q[1])) - 0.3], nx = Math.ceil((Math.max(...line.map((q) => q[0])) + 0.3 - bx[0]) / p), nz = Math.ceil((Math.max(...line.map((q) => q[1])) + 0.3 - bx[1]) / p), pic = new Float32Array(nx * nz * 4);
  for (let k = 0; k < nz; k++) for (let i = 0; i < nx; i++) { const px = bx[0] + (i + 0.5) * p, pz = bx[1] + (k + 0.5) * p, q = w.near(px, pz, 0, w.line.length - 1); pic.set([w.depth(px, pz), q.s, q.u, -w.dry(px, pz)], (k * nx + i) * 4); }
  ctx.waterData = { grid, pic, size: [nx, nz] };
  ctx.places.stream = { line: w.line.map((q) => q.map((v) => Math.round(v * 1e4) / 1e4)), last: w.last, half: w.half, speed: w.speed, stop: w.stop, grid: [w.box[0], w.box[2], c, gx, gz], pic: [bx[0], bx[1], nx * p, nz * p] };
});
/** A flat triangle, the right way up. */
const up = ([a, b, c]) => ((b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2]) > 0 ? [a, b, c] : [a, c, b]);

/** Pebbles along both sides of a stream. */
export const banks = logged('banks', (ctx, pts, w, gy) => {
  const cv = new THREE.CatmullRomCurve3(pts.map((p) => new V(...p)), false, 'centripetal'), L = cv.getLength(), n = Math.round(L / 0.42);
  for (let i = 0; i <= n; i++) {
    const q = cv.getPointAt(i / n), t = cv.getTangentAt(i / n), s = new V(-t.z, 0, t.x).normalize();
    ctx.bare.push([q.x, q.z, w + 0.35]);
    for (const sd of [-1, 1]) {
      const o = w + 0.02 + ctx.rng() * 0.12, r = 0.15 + ctx.rng() * 0.15, x = q.x + s.x * o * sd, z = q.z + s.z * o * sd, turn = quatY(ctx.rng() * 6);
      if (ctx.solid) ctx.W.addEllipsoid(x, gy + 0.03, z, r * 1.22, r * 0.58, r * 0.97, MAT.stone, 0, turn);
      ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(x, gy + 0.03, z, turn, r * 1.25, r * 0.6, r), (px, py, pz, nx, ny, nz, out) => {
        out.copy(PAL.rock1).lerp(PAL.rock2, vnoise(px * 3, py * 3, pz * 3) * 0.7).multiplyScalar(0.85 + 0.15 * ny);
        if (ny > 0.7 && vnoise(px * 4, 1, pz * 4) > 0.6) out.lerp(PAL.moss, 0.7);
      }));
    }
  }
});

/** Lumps on something round along the line A-B: in and out from it. */
export function roundLumps(A, B, amp, freq, seed = 5.5) {
  const a = new V(...A), d = new V(...B).sub(a).normalize(), p = new V(), q = new V();
  return (pos) => {
    for (let i = 0; i < pos.length; i += 3) {
      p.set(pos[i], pos[i + 1], pos[i + 2]); q.copy(p).sub(a); q.addScaledVector(d, -q.dot(d));
      const l = q.length(); if (l < 1e-4) continue;
      const k = ((vnoise(p.x * freq + seed, p.y * freq + 5.1, p.z * freq + 2.7) - 0.5) * 2 * amp) / l;
      pos[i] += q.x * k; pos[i + 1] += q.y * k; pos[i + 2] += q.z * k;
    }
  };
}

/** How rocks look (dark: how much light gets there, 0..1). */
const rockPaint = (dark = () => 1, moss = 1) => (px, py, pz, nx, ny, nz, out) => {
  const band = 0.5 + 0.5 * Math.sin(py * 6 + vnoise(px, py, pz) * 3);
  out.copy(PAL.rock1).lerp(PAL.rock2, vnoise(px * 1.3, py * 1.3, pz * 1.3) * 0.8 + band * 0.2).multiplyScalar(0.8 + 0.2 * clamp(ny + 0.5, 0, 1));
  if (moss && ny > 0.45 + (vnoise(px * 1.7 + 4, py * 1.7, pz * 1.7) - 0.5) * 0.5) out.lerp(PAL.moss, 0.82 * moss);
  vary(out, px, py, pz, 0.06); out.multiplyScalar(dark(px, py, pz));
};

/**
 * A cave you can go into: a stone tunnel from its mouth M back into the rock,
 * L long, `inn` round inside and `out` outside, with a flat floor at y = floor.
 * It gets darker the further in. D: which way its mouth looks.
 */
export const cave = logged('cave', (ctx, M, D, L, inn, out, floor) => {
  const d = new V(D[0], 0, D[1]).normalize(), K = [M[0] - d.x * L, M[1], M[2] - d.z * L];
  const ob = objBegin(ctx, 'cave', [...M, ...K, out]), m = along(K, M), n = Math.round(L / 0.45), lv = [];
  for (let i = 0; i <= n; i++) lv.push((L * i) / n);
  const light = (px, py, pz) => { const t = clamp(((px - K[0]) * d.x + (pz - K[2]) * d.z) / L, 0, 1); return 0.26 + 0.60 * Math.pow(t, 1.6); };
  const lumps = roundLumps(K, M, 0.05, 1.5, 9.1);
  ringWall(ctx, m, { levels: lv, out: () => out, inn: () => inn, seg: 0.3, colSeg: 0.48, mat: MAT.stone, zones: [0, L], paint: rockPaint(), paintIn: rockPaint(light, 0), paintEdge: rockPaint(() => 0.9), post: lumps, postIn: lumps });
  // the floor: flat wet stone
  const hw = Math.sqrt(inn * inn - (M[1] - floor) ** 2) + 0.06, sx = -d.z, sz = d.x, fl = [], row = (t, u) => [K[0] + d.x * L * t + sx * u, floor, K[2] + d.z * L * t + sz * u];
  for (let i = 0; i < n; i++) for (let k = 0; k < 4; k++) quad(fl, row(i / n, -hw + (hw * k) / 2), row(i / n, -hw + (hw * (k + 1)) / 2), row((i + 1) / n, -hw + (hw * (k + 1)) / 2), row((i + 1) / n, -hw + (hw * k) / 2), [0, 1, 0]);
  ctx.B.add('solid', prep(triGeo(fl), I4(), rockPaint((px, py, pz) => light(px, py, pz) * 0.8, 0)));
  if (ctx.solid) ctx.W.addBox((M[0] + K[0]) / 2, floor - 0.2, (M[2] + K[2]) / 2, hw, 0.2, L / 2, quatY(Math.atan2(d.x, d.z)), MAT.stone, 0.01);
  objEnd(ctx, ob);
  for (const t of [0.35, 0.8]) { const p = row(t, 0); perch(ctx, p[0], floor, p[2], 0.35); }
});

/** A round campfire with log seats. */
export const campfire = logged('campfire', (ctx, x, z, gy) => {
  ctx.bare.push([x, z, 3.3]);
  for (let i = 0; i < 11; i++) {
    const a = (i / 11) * Math.PI * 2, r = 0.21 + ctx.rng() * 0.05;
    WX.boulder(ctx, x + Math.cos(a) * 0.78, gy + 0.06, z + Math.sin(a) * 0.78, r, r * 0.8, r, { moss: false, perch: false, pebbles: false });
  }
  ctx.B.add('solid', prep(new THREE.CircleGeometry(0.75, 16), MQ(x, gy + 0.03, z, quatEuler(-Math.PI / 2, 0, 0)), col(0x3a2c2a)));
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2 + 0.3;
    capsuleVisual(ctx, x + Math.cos(a) * 0.55, gy + 0.08, z + Math.sin(a) * 0.55, x + Math.cos(a) * 0.06, gy + 0.62, z + Math.sin(a) * 0.06, 0.07, PAL.bark2, 6);
  }
  if (ctx.solid) ctx.W.addEllipsoid(x, gy, z, 0.5, 0.62, 0.5, MAT.wood, 1);
  ctx.fires.push([x, gy + 0.1, z, 1.0]);
  shine(ctx, x, gy + 0.95, z, 3, 3.6, 10.0);
  for (let i = 0; i < 4; i++) {
    const a = 0.5 + i * 1.45, d = 2.35, cx = x + Math.cos(a) * d, cz = z + Math.sin(a) * d, tx = -Math.sin(a) * 0.72, tz = Math.cos(a) * 0.72;
    WX.log(ctx, cx - tx, gy + 0.24, cz - tz, cx + tx, gy + 0.24, cz + tz, 0.27, 0);
    perch(ctx, cx, gy + 0.51, cz, 0.3);
  }
});

/** A post with wooden arrows; what's on them is written by the game. */
export const signpost = logged('signpost', (ctx, x, z, gy, arms) => {
  beam(ctx, [x, gy - 0.2, z], [x, gy + 2.45, z], 0.08);
  arms.forEach(([text, tx, tz], i) => {
    const y = gy + 2.2 - i * 0.43, dx = tx - x, dz = tz - z, l = Math.hypot(dx, dz), ux = dx / l, uz = dz / l;
    const len = 0.98, h = 0.165, sx = -uz, sz = ux, T = 0.028;
    const P = (u, v, w) => [x + ux * u + sx * w, y + v, z + uz * u + sz * w];
    const tr = [], shape = [[-0.18, -h], [len, -h], [len + 0.17, 0], [len, h], [-0.18, h]];
    for (const w of [0.10, 0.10 + T * 2]) for (let k = 1; k < shape.length - 1; k++) {
      const n = w > 0.12 ? [sx, 0, sz] : [-sx, 0, -sz], a = P(...shape[0], w), b = P(...shape[k], w), c = P(...shape[k + 1], w);
      quad(tr, a, b, c, c, n);
    }
    for (let k = 0; k < shape.length; k++) {
      const p = shape[k], q = shape[(k + 1) % shape.length], cxm = (p[0] + q[0]) / 2 - 0.3, cym = (p[1] + q[1]) / 2;
      quad(tr, P(...p, 0.10), P(...q, 0.10), P(...q, 0.10 + T * 2), P(...p, 0.10 + T * 2), [ux * cxm, cym * 3, uz * cxm]);
    }
    ctx.B.add('solid', prep(triGeo(tr), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.plank).multiplyScalar(0.95 + 0.1 * Math.sin((px * ux + pz * uz) * 11 + i)); }));
    const c = P(len * 0.42, 0, 0.10 + T);
    if (ctx.solid) ctx.W.addBox(c[0], c[1], c[2], len * 0.62, h, T, quatY(Math.atan2(-uz, ux)), MAT.wood, 0.01);
    for (const s of [1, -1]) { const q = P(len * 0.585, 0, 0.10 + T + s * (T + 0.006)); ctx.signs.push({ t: text, p: q, n: [sx * s, 0, sz * s], w: 0.70, arrow: s > 0 ? 1 : -1 }); }
  });
});

// ------------------------------------------------------------ the Shroomship
/**
 * A flying ship: a wooden hull with a railed deck and a raised stern, hanging
 * on ropes from a giant violet mushroom cap. (x, z) its middle, y its deck; it
 * points along z.
 */
export const ship = logged('ship', (ctx, x, y, z) => {
  const ob = objBegin(ctx, 'ship', [x, y, z]);
  const HL = 7.6, HW = 2.5, HD = 2.9; // half length, half width, how deep
  const wide = (u) => HW * Math.pow(Math.max(0, 1 - Math.pow(Math.abs(u) / HL, u > 0 ? 3.8 : 2.1)), 0.62);
  const deep = (u) => HD * Math.pow(Math.max(0, 1 - Math.pow(Math.abs(u) / (HL * 1.0), 2.4)), 0.5);
  const N = 26, K = 8, hull = [], rail = 0.62;
  const S = (i, k) => { // corner k (0 rail left .. K keel .. 2K rail right) of rib i
    const u = -HL + (2 * HL * i) / N, w = wide(u), d = deep(u);
    const f = (k - K) / K, sg = Math.sign(f), t = Math.abs(f);
    const ang = (1 - t) * Math.PI / 2; // 0 at the deck's edge, down to the keel
    const lift = 0.55 * Math.pow(Math.abs(u) / HL, 3);
    return [x + sg * w * Math.pow(Math.cos(ang), 0.7), y - d * Math.sin(ang) + lift * t, z + u];
  };
  const top = (i, s) => { const p = S(i, s > 0 ? 2 * K : 0); return [p[0] + s * 0.05, p[1] + rail, p[2]]; };
  for (let i = 0; i < N; i++) {
    for (let k = 0; k < 2 * K; k++) {
      const a = S(i, k), b = S(i + 1, k), c = S(i + 1, k + 1), d = S(i, k + 1);
      const mx = (a[0] + c[0]) / 2 - x, my = (a[1] + c[1]) / 2 - y;
      quad(hull, a, b, c, d, [mx, my - 0.6, 0]);
    }
    for (const s of [-1, 1]) {
      const um = -HL + (2 * HL * (i + 0.5)) / N;
      if (s > 0 && um > -1.25 && um < 0) continue; // the way on board is open
      const a = S(i, s > 0 ? 2 * K : 0), b = S(i + 1, s > 0 ? 2 * K : 0), c = top(i + 1, s), d = top(i, s);
      quad(hull, a, b, c, d, [s, 0, 0]); quad(hull, a, b, c, d, [-s, 0, 0]);
    }
  }
  ctx.B.add('solid', prep(triGeo(hull), I4(), (px, py, pz, nx, ny, nz, out) => {
    const row = Math.floor((py - y + 6) / 0.34);
    out.copy(NEW.hull1).lerp(NEW.hull2, WX.phash(row * 1.7, Math.floor(pz / 1.9 + row * 0.5) * 3.1, 1.1) * 0.8);
    out.multiplyScalar(0.8 + 0.2 * clamp(ny + 0.7, 0, 1)); vary(out, px, py, pz, 0.04);
  }));
  // golden bands along it
  const band = (y0, y1, off) => {
    const tr = [], at = (i, yy, s) => { // the hull's side at that depth
      const u = -HL + (2 * HL * i) / N, w = wide(u), d = deep(u), ang = Math.asin(clamp(-yy / Math.max(d, 0.01), 0, 0.98)), t = 1 - ang / (Math.PI / 2);
      return [x + s * (w * Math.pow(Math.cos(ang), 0.7) + off), y - d * Math.sin(ang) + 0.55 * Math.pow(Math.abs(u) / HL, 3) * t, z + u];
    };
    for (let i = 1; i < N - 1; i++) for (const s of [-1, 1]) {
      quad(tr, at(i, y0, s), at(i + 1, y0, s), at(i + 1, y1, s), at(i, y1, s), [s, 0, 0]);
    }
    ctx.B.add('solid', prep(triGeo(tr), I4(), (px, py, pz, nx, ny, nz, out) => { out.copy(NEW.trim).multiplyScalar(0.86); vary(out, px, py, pz, 0.03); }));
  };
  band(0, -0.2, 0.05); band(-0.95, -1.08, 0.05);
  // the deck, cut to the hull's shape
  const dk = [];
  for (let i = 0; i < N; i++) {
    const u0 = -HL + (2 * HL * i) / N, u1 = -HL + (2 * HL * (i + 1)) / N, w0 = wide(u0), w1 = wide(u1), P = 9;
    const l0 = 0.55 * Math.pow(Math.abs(u0) / HL, 3), l1 = 0.55 * Math.pow(Math.abs(u1) / HL, 3);
    for (let k = 0; k < P; k++) quad(dk, [x - w0 + (2 * w0 * k) / P, y + l0, z + u0], [x - w0 + (2 * w0 * (k + 1)) / P, y + l0, z + u0], [x - w1 + (2 * w1 * (k + 1)) / P, y + l1, z + u1], [x - w1 + (2 * w1 * k) / P, y + l1, z + u1], [0, 1, 0]);
  }
  ctx.B.add('solid', prep(triGeo(dk), I4(), (px, py, pz, nx, ny, nz, out) => {
    const k = Math.floor((px - x + 3) / 0.55), j = Math.floor((pz + k * 0.7) / 2.4);
    out.copy(NEW.floor1).lerp(NEW.floor2, WX.phash(k * 2.3, j * 5.1, 0.4) * 0.8); vary(out, px, py, pz, 0.03);
  }));
  // solid: the hull, the deck, the sides
  if (ctx.solid) {
    // the hull: boards all along it (8 round it, every 2 ribs)
    for (let i = 0; i < N; i += 2) for (let k = 0; k < 2 * K; k += 2) {
      const c4 = [S(i, k), S(i + 2, k), S(i + 2, k + 2), S(i, k + 2)].map((p) => new V(...p)), mid = (a, b) => a.clone().add(b).multiplyScalar(0.5);
      const e0 = mid(c4[0], c4[3]), e1 = mid(c4[1], c4[2]), f0 = mid(c4[0], c4[1]), f1 = mid(c4[2], c4[3]), c = mid(e0, e1), u = e1.clone().sub(e0), v = f1.clone().sub(f0);
      if (u.length() < 0.05 || v.length() < 0.05) continue;
      const lu = u.length(), lv2 = v.length(); u.normalize(); const nn = u.clone().cross(v).normalize(); if (nn.dot(new V(c.x - x, c.y - y + 0.3, 0)) < 0) nn.negate();
      // (the middle of the bent board: a little further out than the straight line between its corners)
      const bulge = new V(...S(i + 1, k + 1)).sub(c).dot(nn) * 0.5, q = new THREE.Quaternion().setFromRotationMatrix(I4().makeBasis(u, nn, u.clone().cross(nn)));
      c.addScaledVector(nn, bulge - 0.12);
      ctx.W.addBox(c.x, c.y, c.z, lu / 2 + 0.02, 0.12, lv2 / 2 + 0.02, q, MAT.wood, 0.02);
    }
    for (let i = 0; i < 12; i++) {
      const u0 = -HL * 0.97 + (HL * 1.94 * i) / 12, u1 = -HL * 0.97 + (HL * 1.94 * (i + 1)) / 12, um = (u0 + u1) / 2, w = wide(um), l = 0.55 * Math.pow(Math.abs(um) / HL, 3);
      if (w > 0.3) ctx.W.addBox(x, y + l - 0.15, z + um, w, 0.15, (u1 - u0) / 2 + 0.02, new THREE.Quaternion(), MAT.wood, 0.02);
    }
    // the sides, up to the golden rail (as they're drawn, rib by rib)
    for (let i = 0; i < N; i++) for (const s of [-1, 1]) {
      const um = -HL + (2 * HL * (i + 0.5)) / N;
      if (s > 0 && um > -1.25 && um < 0) continue; // the way on board
      const a = new V(...S(i, s > 0 ? 2 * K : 0)), b = new V(...S(i + 1, s > 0 ? 2 * K : 0)), c = a.clone().add(b).multiplyScalar(0.5), d = b.clone().sub(a), len = d.length();
      if (len < 0.05) continue;
      ctx.W.addBox(c.x + s * 0.025, c.y + rail / 2, c.z, 0.06, rail / 2 + 0.05, len / 2 + 0.02, quatY(Math.atan2(d.x, d.z)), MAT.wood, 0.02);
    }
  }
  for (let i = 0; i < N; i++) for (const s of [-1, 1]) {
    const um = -HL + (2 * HL * (i + 0.5)) / N;
    if (s > 0 && um > -1.25 && um < 0) continue;
    beam(ctx, top(i, s), top(i + 1, s), 0.055, (px, py, pz, nx, ny, nz, out) => { out.copy(NEW.trim).multiplyScalar(0.85 + 0.15 * ny); }, false);
  }
  // the raised stern (at +z), with two steps up to it
  const st = 1.15, sz0 = 4.1;
  const se = 6.55;
  block(ctx, x, y + st - 0.1, z + (sz0 + se) / 2, 1.5, 0.1, (se - sz0) / 2, null, plankPaint(0.1));
  block(ctx, x, y + (st - 0.2) / 2, z + sz0 + 0.1, 1.48, (st - 0.2) / 2, 0.09, null, plankPaint(0.5));
  for (const [k, h] of [[0.75, 0.42], [0.36, 0.8]]) block(ctx, x + 0.9, y + h / 2, z + sz0 - k + 0.06, 0.55, h / 2, 0.19, null, plankPaint(0.2));
  for (const s of [-1, 1]) { beam(ctx, [x + s * 1.42, y + st, z + sz0 + 0.1], [x + s * 1.42, y + st + 0.72, z + sz0 + 0.1], 0.06); beam(ctx, [x + s * 1.42, y + st, z + se - 0.08], [x + s * 1.42, y + st + 0.72, z + se - 0.08], 0.06); beam(ctx, [x + s * 1.42, y + st + 0.72, z + sz0 + 0.1], [x + s * 1.42, y + st + 0.72, z + se - 0.08], 0.05); }
  beam(ctx, [x - 1.42, y + st + 0.72, z + se - 0.08], [x + 1.42, y + st + 0.72, z + se - 0.08], 0.05);
  // the wheel
  beam(ctx, [x, y + st, z + 5.2], [x, y + st + 0.85, z + 5.2], 0.07);
  ctx.B.add('solid', prep(new THREE.TorusGeometry(0.4, 0.045, 5, 18), MQ(x, y + st + 0.95, z + 5.08), NEW.beam));
  if (ctx.solid) for (const [a, b] of [[0.45, 0.18], [0.33, 0.33], [0.18, 0.45]]) ctx.W.addBox(x, y + st + 0.95, z + 5.08, a, b, 0.045, null, MAT.wood, 0.02);
  for (let i = 0; i < 4; i++) { const a = (i / 4) * Math.PI, c = Math.cos(a) * 0.52, s = Math.sin(a) * 0.52; capsuleVisual(ctx, x - c, y + st + 0.95 - s, z + 5.08, x + c, y + st + 0.95 + s, z + 5.08, 0.022, NEW.trim, 5); }
  // the bowsprit, crates and barrels
  logPost(ctx, x, y + 0.45, z - 6.4, x, y + 1.7, z - 10.0, 0.11);
  const crate = (cx, cy, cz, h, rot) => {
    block(ctx, cx, cy + h, cz, h, h, h, quatY(rot), (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.plank).multiplyScalar(0.9 + 0.12 * Math.sin(py * 26)); vary(out, px, py, pz, 0.05); });
    perch(ctx, cx, cy + h * 2, cz, 0.25);
  };
  crate(x - 1.35, y, z + 2.6, 0.38, 0.3); crate(x - 1.3, y, z + 1.7, 0.3, -0.2); crate(x + 1.2, y, z - 3.6, 0.36, 0.5);
  for (const [bx, bz] of [[-1.45, -2.6], [-1.0, -3.3]]) {
    if (ctx.solid) ctx.W.addCylinder(x + bx, y + 0.42, z + bz, 0.32, 0.42, MAT.wood, 0.05);
    ctx.B.add('solid', prep(WX.latheGeo([[0.02, 0], [0.27, 0], [0.34, 0.42], [0.27, 0.84], [0.02, 0.84]], 12), MQ(x + bx, y, z + bz), (px, py, pz, nx, ny, nz, out) => { const t = py - y; out.copy(NEW.hull1); if (Math.abs(t - 0.18) < 0.06 || Math.abs(t - 0.66) < 0.06) out.set(0x4a4a52); vary(out, px, py, pz, 0.06); }));
  }
  // the balloon: a giant violet cap, on ropes you can climb
  const by = y + 9.4, bR = 6.2, bH = 3.6;
  // (build 91's had a cut-off stem hanging out of it: gone. Its gills are as
  // violet as the cap and go all the way to the middle, and the lamp hangs from
  // two beams that cross there)
  capTop(ctx, x, by, z, bR, bH, PAL.capViolet, 18, { gill: 0.2, fins: 60, gillDeep: 0.3, segs: 40, gillCol: NEW.lilac });
  for (const a of [Math.PI / 4, -Math.PI / 4]) {
    const c = Math.cos(a) * 1.9, e = Math.sin(a) * 1.9;
    beam(ctx, [x - c, by - 0.36, z - e], [x + c, by - 0.36, z + e], 0.1);
  }
  for (const [u, s] of [[-5.2, 1], [-5.2, -1], [-1.6, 1], [-1.6, -1], [2.2, 1], [2.2, -1], [5.6, 1], [5.6, -1]]) {
    const a = [x + s * (wide(u) + 0.02), y + rail, z + u], ang = Math.atan2(u, s * 3.0), b = [x + Math.cos(ang) * bR * 0.86, by - 0.05, z + Math.sin(ang) * bR * 0.86];
    if (ctx.solid) ctx.W.addCapsule(...a, ...b, 0.07, MAT.wood);
    capsuleVisual(ctx, ...a, ...b, 0.05, PAL.rope, 6);
  }
  // a rope ladder from the bow up over the cap's edge, with two round landings
  // to rest on (they hang on ropes from the cap)
  { const was = ctx.solid; ctx.solid = false; WX.ladder(ctx, x, by + 0.35, z - bR - 0.06, new V(0, 0, -1), y + 0.35); ctx.solid = was; }
  if (ctx.solid) ctx.W.addBox(x, (by + y) / 2 + 0.35, z - bR - 0.1, 0.27, (by - y) / 2, 0.05, new THREE.Quaternion(), MAT.wood, 0.03);
  for (const [ny, r, nx0] of [[y + 4.3, 0.8, x - 1.1], [y + 8.3, 0.8, x + 1.1]]) {
    const nz0 = z - bR - 0.42 - r;
    if (ctx.solid) ctx.W.addCylinder(nx0, ny - 0.07, nz0, r, 0.07, MAT.wood, 0.03);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(r, r * 0.94, 0.14, 16), MQ(nx0, ny - 0.07, nz0), (px, py, pz, nx, ny2, nz, out) => { const k = Math.floor((px - x + 2) / 0.27); out.copy(PAL.plank).lerp(PAL.plank2, ny2 > 0.5 ? 0.15 + 0.35 * WX.phash(k * 2.1, 0.3, 1.7) : 0.6); vary(out, px, py, pz, 0.04); }));
    for (const a of [-0.9, 0.9, 2.2, -2.2]) { const p = [nx0 + Math.sin(a) * r * 0.9, ny, nz0 + Math.cos(a) * r * 0.9]; const e = [nx0 + Math.sin(a) * 1.3, by - 0.02, z - bR + 0.45]; capsuleVisual(ctx, ...p, ...e, 0.022, PAL.rope, 4); if (ctx.solid) ctx.W.addCapsule(...p, ...e, 0.025, MAT.wood); }
    perch(ctx, nx0, ny, nz0, 0.4);
  }
  hangLamp(ctx, x, by - 0.44, z, 3.06, 0, 1.6);
  objEnd(ctx, ob);
  for (const [px, pz, py] of [[0, -4.2, y + 0.1], [0, -1.6, y], [0.4, 1.0, y], [0, 3.0, y], [0, 5.9, y + st]]) perch(ctx, x + px, py, z + pz, 0.5);
  perch(ctx, x, by + bH, z, 1.4);
});

/** A wooden landing with posts, at an island's edge. */
export const dock = logged('dock', (ctx, x, y, z, hx, hz) => {
  WX.deck(ctx, x, y, z, hx, hz, 0, false, y - 1);
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) beam(ctx, [x + sx * (hx - 0.12), y - 0.9, z + sz * (hz - 0.12)], [x + sx * (hx - 0.12), y + 0.85, z + sz * (hz - 0.12)], 0.09);
});

/** A hollow stone egg with glowing crystals growing inside; a way in at the front, a hole in the top. */
export const geode = logged('geode', (ctx, x, z, gy) => {
  const ob = objBegin(ctx, 'geode', [x, z, gy, 3.3, 4.3]);
  const m = upright(x, z), top = 4.3, f = (y, r) => r * Math.sqrt(Math.max(0.02, 1 - Math.pow((y - gy) / 4.75, 2)));
  const lv = []; for (let i = -1; i <= 9; i++) lv.push(gy + (top * i) / 9);
  const paint = (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.rock1).lerp(PAL.rock2, vnoise(px * 1.3, py * 1.3, pz * 1.3)); if (ny > 0.55 && vnoise(px * 1.7, py, pz * 1.7) > 0.4) out.lerp(PAL.moss, 0.8); vary(out, px, py, pz, 0.06);
  };
  ringWall(ctx, m, {
    levels: lv, out: (y) => f(y, 3.35), inn: (y) => f(y, 2.8), seg: 0.24, colSeg: 0.36, mat: MAT.stone, zones: [lv[0], gy + 0.95, gy + 1.9, gy + 2.7, gy + 3.35, gy + 3.85, gy + top],
    open: [{ a: -1.35, w: 0.36, y0: lv[0], y1: gy + 2.2, arch: 0.8 }, { a: 1.5, w: 0.2, y0: gy + 1.4, y1: gy + 2.4, arch: 0.4 }], paint, post: lumpyFn(x, gy + 1.5, z, 0.05, 0.9, 7.7), postIn: () => {},
    paintIn: (px, py, pz, nx, ny, nz, out) => { out.copy(PAL.rock3).lerp(PAL.capViolet, 0.25 + 0.45 * vnoise(px * 2.2, py * 2.2, pz * 2.2)); vary(out, px, py, pz, 0.08); },
  });
  objEnd(ctx, ob);
  for (let i = 0; i < 15; i++) {
    const a = 0.2 + i * 1.13, y = gy + 0.1 + ((i * 0.61) % 1) * 3.0, r = f(y, 2.78);
    if (Math.abs(((a + 1.35 + Math.PI) % (Math.PI * 2)) - Math.PI) < 0.55 && y < gy + 2.4) continue;
    const p = m.at(a, y, r), e = m.out(a), h = 0.55 + ((i * 0.37) % 1) * 0.7, q = quatAlong(-e[0], 0.55, -e[2]);
    const u = new V(0, 1, 0).applyQuaternion(q), w = 0.12 + ((i * 0.53) % 1) * 0.07;
    if (i % 2 === 0) shine(ctx, p[0] + u.x * h * 0.8 - e[0] * 0.25, p[1] + u.y * h * 0.8, p[2] + u.z * h * 0.8 - e[2] * 0.25, i % 3 ? 1 : 2, 0.6, 3.6);
    if (ctx.solid) { ctx.W.addCapsule(...p, p[0] + u.x * h * 0.45, p[1] + u.y * h * 0.45, p[2] + u.z * h * 0.45, w * 0.62, MAT.crystal); ctx.W.addCapsule(p[0] + u.x * h * 0.5, p[1] + u.y * h * 0.5, p[2] + u.z * h * 0.5, p[0] + u.x * h * 0.85, p[1] + u.y * h * 0.85, p[2] + u.z * h * 0.85, w * 0.32, MAT.crystal); }
    ctx.B.add('glow', prep(new THREE.CylinderGeometry(w * 0.2, w, h, 5), MQ(p[0] + u.x * h * 0.4, p[1] + u.y * h * 0.4, p[2] + u.z * h * 0.4, q), (px, py, pz, nx, ny, nz, out) => { out.copy(i % 3 ? PAL.crystal2 : PAL.crystal1).multiplyScalar(0.78 + 0.3 * Math.abs(nx)); }));
  }
  perch(ctx, x, gy, z, 0.8);
});
