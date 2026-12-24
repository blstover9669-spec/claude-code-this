// (builds 93, 94) The water you can swim in: a pool and the stream that runs out
// of it, dug into the flat ground of the main island.
//   the pool: a ball rolled along x: [middle x, z, half the way it's rolled, the
//     ball's radius, how high its middle is over the ground]
//   the stream: a trench along a line to the island's edge, `half` wide and
//     `deep`; it gets shallower towards its end and stops a bit before the edge,
//     where the water runs over flat ground (the film)
// The game digs the same holes out of what's solid (quest/scripts/pool.gd).
import * as THREE from 'three';

/** How many corners the edge of a pool on its own has (pool.gd: bed_mesh). */
export const EDGE = 56;
/** How far the water goes over the hole's edge, under the stones round it. */
export const OVER = 0.17;
export const TOP = 0.05;
const smooth = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };

/** A pool's edge (`by` meters further out). */
export function edge([x, z, half, R, H], y = 0, by = 0) {
  const r = Math.sqrt(R * R - (H - y) ** 2) + by, out = [];
  for (let i = 0; i < EDGE; i++) {
    const a = ((i + 0.5) / EDGE) * Math.PI * 2;
    out.push([x + Math.sign(Math.cos(a)) * half + Math.cos(a) * r, z + Math.sin(a) * r]);
  }
  return out;
}

export class Water {
  constructor(ball, stream = null) {
    this.ball = ball; this.line = null;
    if (!stream) return;
    Object.assign(this, { half: stream.half, speed: stream.speed, isle: stream.isle });
    const cv = new THREE.CatmullRomCurve3(stream.pts.map(([x, z]) => new THREE.Vector3(x, 0, z)), false, 'centripetal'), L = cv.getLength(), n = Math.round(L / 0.25), stop = L - stream.stop;
    // every 25 cm: x, z, how far along, how deep the trench is (0: it's over)
    this.line = []; this.L = L; this.stop = stop;
    for (let i = 0; i <= n; i++) {
      const p = cv.getPointAt(i / n), s = (L * i) / n, left = stop - s;
      this.line.push([p.x, p.z, s, left < 0 ? 0 : left >= stream.ramp ? stream.deep : 0.06 + (stream.deep - 0.06) * (0.35 * smooth(0, stream.ramp, left) + 0.65 * (left / stream.ramp))]);
    }
    this.last = this.line.findLastIndex((q) => q[3] > 0);
    const xs = this.line.map((q) => q[0]), zs = this.line.map((q) => q[1]);
    this.box = [Math.min(...xs) - 2, Math.max(...xs) + 2, Math.min(...zs) - 2, Math.max(...zs) + 2];
  }

  /** The nearest spot of the stream's line, from its corner no. a to no. b: how far, how far along, how deep, which side, which way it runs. */
  near(x, z, a = 0, b = this.last) {
    let best = { d: Infinity };
    for (let i = a; i < b; i++) {
      const p = this.line[i], q = this.line[i + 1], ex = q[0] - p[0], ez = q[1] - p[1], l = Math.hypot(ex, ez), raw = ((x - p[0]) * ex + (z - p[1]) * ez) / (l * l), t = Math.min(1, Math.max(0, raw));
      const dx = x - p[0] - ex * t, dz = z - p[1] - ez * t, d = Math.hypot(dx, dz);
      if (d < best.d) best = { d, s: p[2] + (q[2] - p[2]) * (i === a && raw < 0 ? raw : t), deep: p[3] + (q[3] - p[3]) * t, u: ((x - p[0]) * ez - (z - p[1]) * ex) / l, tx: ex / l, tz: ez / l };
    }
    return best;
  }

  /** The round shape across the stream there: [the ball's radius, how high its middle is]. */
  shape(deep) { const r = (this.half * this.half + deep * deep) / (2 * deep); return [r, r - deep]; }

  /** How far a point is from the holes' sides, inside them (what the solid ground loses; below 0: not in them). */
  hollow(x, y, z) {
    const [bx, bz, roll, R, H] = this.ball;
    let h = R - Math.hypot(Math.max(Math.abs(x - bx) - roll, 0), y - H, z - bz);
    if (this.line && x > this.box[0] && x < this.box[1] && z > this.box[2] && z < this.box[3]) { const q = this.near(x, z), [r, m] = this.shape(q.deep); h = Math.max(h, r - Math.hypot(q.d, y - m)); }
    return h;
  }

  /** How far a spot on the ground is outside the pool (below 0: over it). */
  pool(x, z) { const [bx, bz, roll, R, H] = this.ball; return Math.hypot(Math.max(Math.abs(x - bx) - roll, 0), z - bz) - Math.sqrt(R * R - H * H); }

  /** ...and outside all of the holes. */
  out(x, z) { return this.line ? Math.min(this.pool(x, z), this.near(x, z).d - this.half) : this.pool(x, z); }

  /** ...and outside the water (it goes a bit further than the holes, and in a thin film over the island's edge). */
  dry(x, z) {
    let d = this.out(x, z) - OVER;
    if (this.line) {
      const n = this.line.length - 1, q = this.near(x, z, this.last - 1, n), k = Math.max(0, (q.s - this.stop) / (this.L - this.stop));
      d = Math.min(d, q.d - (this.half + OVER) * (1 - k) - 0.62 * k);
      // (only as far as the island goes: from there it falls)
      d = Math.max(d, Math.hypot(x, z) - this.isle);
    }
    return d;
  }

  /** How deep the water is there. */
  depth(x, z) {
    const [bx, bz, roll, R, H] = this.ball, q = Math.hypot(Math.max(Math.abs(x - bx) - roll, 0), z - bz);
    let y = q < R ? Math.min(0, H - Math.sqrt(R * R - q * q)) : 0;
    if (this.line) { const p = this.near(x, z), [r, m] = this.shape(p.deep); if (p.d < r) y = Math.min(y, m - Math.sqrt(r * r - p.d * p.d)); }
    return TOP - y;
  }
}

/** The line where f(x, z) is 0, as one closed loop (corners about `h` apart). */
export function contour(f, [x0, x1, z0, z1], h) {
  const nx = Math.ceil((x1 - x0) / h), nz = Math.ceil((z1 - z0) / h), F = [], next = new Map(), P = new Map();
  for (let k = 0; k <= nz; k++) for (let i = 0; i <= nx; i++) { const v = f(x0 + i * h, z0 + k * h); F.push(Math.abs(v) < 1e-9 ? 1e-9 : v); }
  const at = (i, k) => F[k * (nx + 1) + i];
  const cut = (i, k, j, l) => { // the crossing between two corners of the grid
    const id = `${Math.min(i, j)},${Math.min(k, l)},${i === j ? 'z' : 'x'}`;
    if (!P.has(id)) { let a = [x0 + i * h, z0 + k * h], b = [x0 + j * h, z0 + l * h], fa = at(i, k); for (let n = 0; n < 22; n++) { const m = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], fm = f(...m); if (fm < 0 === fa < 0) { a = m; fa = fm; } else b = m; } P.set(id, [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]); }
    return id;
  };
  for (let k = 0; k < nz; k++) for (let i = 0; i < nx; i++) {
    const c = [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]], v = c.map((q) => at(...q)), ins = [], outs = [];
    for (let e = 0; e < 4; e++) { const a = v[e], b = v[(e + 1) % 4]; if (a < 0 === b < 0) continue; (a < 0 ? outs : ins).push(cut(...c[e], ...c[(e + 1) % 4])); }
    if (ins.length === 2) { const mid = f(x0 + (i + 0.5) * h, z0 + (k + 0.5) * h) < 0; const [p, q] = mid ? outs : [outs[1], outs[0]]; next.set(ins[0], p); next.set(ins[1], q); } else if (ins.length) next.set(ins[0], outs[0]);
  }
  const loops = [], left = new Set(next.keys());
  while (left.size) { const a = left.values().next().value, l = []; let q = a; do { l.push(q); left.delete(q); q = next.get(q); } while (q !== a && q !== undefined && l.length < 1e5); if (q === undefined) throw new Error('the edge is torn'); loops.push(l); }
  loops.sort((a, b) => b.length - a.length);
  if (loops.length !== 1) throw new Error(`${loops.length} edges: ${loops.map((l) => `${l.length} at ${P.get(l[0]).map((q) => q.toFixed(2))}`)}`);
  return loops[0].map((id) => P.get(id));
}

/**
 * The bed of all of the water in one piece: triangles about as big everywhere,
 * exactly up to the ground, and the edge it makes there: {tris: [[a, b, c]...],
 * loop: [[x, z]...]}. (Surface nets: a corner in every cell of a grid that the
 * hole's side goes through, moved onto it.)
 */
export function bed(water, h = 0.38, seed = 94) {
  const f = (p) => water.hollow(p[0], p[1], p[2]);
  const grad = (p) => { const e = 1e-3, g = [0, 1, 2].map((k) => { const a = [...p], b = [...p]; a[k] += e; b[k] -= e; return (f(a) - f(b)) / (2 * e); }); return g; };
  const [bx, bz, roll, R, H] = water.ball, b = water.box || [Infinity, -Infinity, Infinity, -Infinity];
  const lo = [Math.min(bx - roll - R, b[0]) - h, H - R - h, Math.min(bz - R, b[2]) - h], hi = [Math.max(bx + roll + R, b[1]) + h, 0.6, Math.max(bz + R, b[3]) + h], n = [0, 1, 2].map((k) => Math.ceil((hi[k] - lo[k]) / h));
  const F = new Float32Array((n[0] + 1) * (n[1] + 1) * (n[2] + 1)), id = (i, j, k) => (k * (n[1] + 1) + j) * (n[0] + 1) + i, at = (i, j, k) => [lo[0] + i * h, lo[1] + j * h, lo[2] + k * h];
  for (let k = 0; k <= n[2]; k++) for (let j = 0; j <= n[1]; j++) for (let i = 0; i <= n[0]; i++) F[id(i, j, k)] = f(at(i, j, k)) || 1e-6;
  let rnd = seed; const rng = () => { rnd = (rnd * 1103515245 + 12345) & 0x7fffffff; return rnd / 0x7fffffff; };
  const V = [], cell = new Map(), T = [];
  for (let k = 0; k < n[2]; k++) for (let j = 0; j < n[1]; j++) for (let i = 0; i < n[0]; i++) {
    const c = [0, 0, 0]; let m = 0;
    for (const [a, d] of [[[0, 0, 0], 0], [[0, 1, 0], 0], [[0, 0, 1], 0], [[0, 1, 1], 0], [[0, 0, 0], 1], [[1, 0, 0], 1], [[0, 0, 1], 1], [[1, 0, 1], 1], [[0, 0, 0], 2], [[1, 0, 0], 2], [[0, 1, 0], 2], [[1, 1, 0], 2]]) {
      const p = [i + a[0], j + a[1], k + a[2]], q = [...p]; q[d]++;
      const fa = F[id(...p)], fb = F[id(...q)]; if (fa < 0 === fb < 0) continue;
      const t = fa / (fa - fb), w = at(...p); w[d] += h * t; for (let e = 0; e < 3; e++) c[e] += w[e]; m++;
    }
    if (!m) continue;
    let p = c.map((v) => v / m + (rng() - 0.5) * h * 0.42);
    for (let it = 0; it < 6; it++) { const g = grad(p), v = f(p), l = g[0] ** 2 + g[1] ** 2 + g[2] ** 2 || 1; p = p.map((q, e) => q - (g[e] * v) / Math.max(l, 0.2)); }
    if (Math.abs(p[1]) < 0.05) p[1] = 0; // (on the ground: no slivers there)
    cell.set(id(i, j, k), V.push(p) - 1);
  }
  const quad = (a, b, c, d, flip) => {
    if ([a, b, c, d].some((q) => q === undefined)) return;
    const q = flip ? [a, d, c, b] : [a, b, c, d], L = (u, v) => Math.hypot(...[0, 1, 2].map((e) => V[u][e] - V[v][e]));
    if (L(q[0], q[2]) < L(q[1], q[3])) T.push([q[0], q[1], q[2]], [q[0], q[2], q[3]]); else T.push([q[0], q[1], q[3]], [q[1], q[2], q[3]]);
  };
  for (let k = 1; k < n[2]; k++) for (let j = 1; j < n[1]; j++) for (let i = 1; i < n[0]; i++) {
    const a = F[id(i, j, k)] < 0, C = (x, y, z) => cell.get(id(x, y, z));
    if (a !== F[id(i + 1, j, k)] < 0) quad(C(i, j - 1, k - 1), C(i, j, k - 1), C(i, j, k), C(i, j - 1, k), a);
    if (a !== F[id(i, j + 1, k)] < 0) quad(C(i - 1, j, k - 1), C(i - 1, j, k), C(i, j, k), C(i, j, k - 1), a);
    if (a !== F[id(i, j, k + 1)] < 0) quad(C(i - 1, j - 1, k), C(i, j - 1, k), C(i, j, k), C(i - 1, j, k), a);
  }
  // only what's under the ground (cut exactly there)
  const cuts = new Map(), out = [];
  const cut = (u, v) => {
    const key = u < v ? `${u},${v}` : `${v},${u}`; if (cuts.has(key)) return cuts.get(key);
    const p = V[Math.min(u, v)], q = V[Math.max(u, v)]; let t0 = 0, t1 = 1;
    const t = p[1] / (p[1] - q[1]), w = p.map((x, e) => x + (q[e] - x) * t); w[1] = 0;
    // (onto the hole's edge)
    for (let it = 0; it < 5; it++) { const g = grad(w), v0 = f(w), l = g[0] ** 2 + g[2] ** 2 || 1; w[0] -= (g[0] * v0) / Math.max(l, 0.2); w[2] -= (g[2] * v0) / Math.max(l, 0.2); }
    const i = V.push(w) - 1; cuts.set(key, i); return i;
  };
  for (const t of T) {
    const y = t.map((i) => V[i][1]);
    if (Math.max(...y) <= 0) { if (Math.min(...y) < 0) out.push(t); continue; }
    if (Math.min(...y) >= 0) continue;
    const poly = [];
    for (let e = 0; e < 3; e++) { const a = t[e], b = t[(e + 1) % 3], ya = V[a][1], yb = V[b][1]; if (ya <= 0) poly.push(a); if ((ya < 0 && yb > 0) || (ya > 0 && yb < 0)) poly.push(cut(a, b)); }
    for (let e = 1; e + 1 < poly.length; e++) out.push([poly[0], poly[e], poly[e + 1]]);
  }
  // the edge: the sides at the ground that only one triangle has
  const sides = new Map();
  for (const t of out) for (let e = 0; e < 3; e++) { const a = t[e], b = t[(e + 1) % 3], k = `${b},${a}`; if (sides.has(k)) sides.delete(k); else sides.set(`${a},${b}`, [a, b]); }
  const next = new Map(); for (const [a, b] of sides.values()) { if (V[a][1] !== 0 || V[b][1] !== 0) throw new Error(`the bed has a hole at ${V[a].map((q) => q.toFixed(2))}`); if (next.has(a)) throw new Error('two edges at one corner'); next.set(a, b); }
  const loop = []; for (let a = next.keys().next().value, q = a; loop.length === 0 || q !== a; q = next.get(q)) loop.push(q);
  if (loop.length !== next.size) throw new Error(`the bed has more than one edge (${loop.length} of ${next.size})`);
  return { tris: out.map((t) => t.map((i) => V[i])), loop: loop.map((i) => [V[i][0], V[i][2]]) };
}

/**
 * Flat ground (three corners a triangle, all at one height) with a hole that has
 * this edge: the triangles that go, and what fills the ground round the hole
 * again: {gone: numbers of triangles, ring: [[x, z] x 3, ...]}.
 */
export function dig(pos, water, loop) {
  const n = pos.length / 9, gone = [], T = (t) => [0, 1, 2].map((k) => [pos[t * 9 + k * 3], pos[t * 9 + k * 3 + 2]]);
  // every triangle that comes near the hole
  for (let t = 0; t < n; t++) {
    const [a, b, c] = T(t), m = Math.max(1, Math.ceil(Math.max(Math.hypot(b[0] - a[0], b[1] - a[1]), Math.hypot(c[0] - a[0], c[1] - a[1]), Math.hypot(c[0] - b[0], c[1] - b[1])) / 0.15));
    let hit = false;
    for (let i = 0; i <= m && !hit; i++) for (let j = 0; i + j <= m && !hit; j++) hit = water.out(a[0] + ((b[0] - a[0]) * i + (c[0] - a[0]) * j) / m, a[1] + ((b[1] - a[1]) * i + (c[1] - a[1]) * j) / m) < 0.3;
    if (hit) gone.push(t);
  }
  // the line round them: the sides only one of them has
  const key = ([x, z]) => `${Math.round(x * 2000)},${Math.round(z * 2000)}`, at = {}, sides = new Map();
  for (const t of gone) { const c = T(t); for (let k = 0; k < 3; k++) { const a = key(c[k]), b = key(c[(k + 1) % 3]); at[a] = c[k]; if (sides.has(b + '|' + a)) sides.delete(b + '|' + a); else sides.set(a + '|' + b, [a, b]); } }
  const next = new Map([...sides.values()]), round = [];
  for (let a = next.keys().next().value; !round.length || a !== round[0]; a = next.get(a)) { if (a === undefined || round.length > sides.size) throw new Error('the ground round the water is torn'); round.push(a); }
  if (round.length !== sides.size) throw new Error('two holes in the ground');
  const L = round.map((k) => new THREE.Vector2(...at[k])), H = loop.map(([x, z]) => new THREE.Vector2(x, z));
  if (THREE.ShapeUtils.isClockWise(L)) L.reverse(); if (!THREE.ShapeUtils.isClockWise(H)) H.reverse();
  const all = [...L, ...H], ring = [];
  for (const f of THREE.ShapeUtils.triangulateShape(L, [H])) ring.push(f.map((i) => [all[i].x, all[i].y]));
  return { gone, ring };
}
