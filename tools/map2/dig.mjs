// (build 93) The pools you can swim in: a hole dug in the flat ground of the
// main island. A pool is a ball rolled along x: [middle x, z, half the way it's
// rolled, the ball's radius, how high its middle is over the ground]. The game
// has the same numbers (quest/scripts/pool.gd), and makes the bed itself.
import * as THREE from 'three';

/** How many corners its edge has (the bed in pool.gd has the same ones). */
export const EDGE = 56;

/** The pool's edge at the height `y` over the ground (`by` meters further out). */
export function edge([x, z, half, R, H], y = 0, by = 0) {
  const r = Math.sqrt(R * R - (H - y) ** 2) + by, out = [];
  for (let i = 0; i < EDGE; i++) {
    const a = ((i + 0.5) / EDGE) * Math.PI * 2;
    out.push([x + Math.sign(Math.cos(a)) * half + Math.cos(a) * r, z + Math.sin(a) * r]);
  }
  return out;
}

/** How far a spot is outside its edge (below 0: over the water). */
export function outside([x, z, half, R, H], px, pz) {
  return Math.hypot(Math.max(Math.abs(px - x) - half, 0), pz - z) - Math.sqrt(R * R - H * H);
}

/** How far a point is from the hole's side, inside it (what the solid ground loses). */
export function hollow([x, z, half, R, H], px, py, pz) {
  return R - Math.hypot(Math.max(Math.abs(px - x) - half, 0), py - H, pz - z);
}

/**
 * Flat ground (three corners a triangle, all at one height) with the pool's
 * hole in it: the triangles that go, and what fills the ground round the hole
 * again: {gone: numbers of triangles, ring: [[x, z] x 3, ...]}.
 */
export function dig(pos, pool) {
  const n = pos.length / 9, gone = [], T = (t) => [0, 1, 2].map((k) => [pos[t * 9 + k * 3], pos[t * 9 + k * 3 + 2]]);
  // every triangle that comes near the hole
  const wide = edge(pool, 0, 0.35), inPoly = (P, x, z) => { let c = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) if (P[i][1] > z !== P[j][1] > z && x < ((P[j][0] - P[i][0]) * (z - P[i][1])) / (P[j][1] - P[i][1]) + P[i][0]) c = !c; return c; };
  const cross = (a, b, c, d) => { const o = (p, q, r) => (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]); return o(a, b, c) * o(a, b, d) < 0 && o(c, d, a) * o(c, d, b) < 0; };
  for (let t = 0; t < n; t++) {
    const c = T(t);
    let hit = c.some(([x, z]) => inPoly(wide, x, z)) || wide.some(([x, z]) => inPoly(c, x, z));
    for (let k = 0; k < 3 && !hit; k++) for (let i = 0; i < wide.length && !hit; i++) hit = cross(c[k], c[(k + 1) % 3], wide[i], wide[(i + 1) % wide.length]);
    if (hit) gone.push(t);
  }
  // the line round them: the sides only one of them has
  const key = ([x, z]) => `${Math.round(x * 2000)},${Math.round(z * 2000)}`, at = {}, sides = new Map();
  for (const t of gone) { const c = T(t); for (let k = 0; k < 3; k++) { const a = key(c[k]), b = key(c[(k + 1) % 3]); at[a] = c[k]; if (sides.has(b + '|' + a)) sides.delete(b + '|' + a); else sides.set(a + '|' + b, [a, b]); } }
  const next = new Map([...sides.values()]), loop = [];
  for (let a = next.keys().next().value; !loop.length || a !== loop[0]; a = next.get(a)) { if (a === undefined || loop.length > sides.size) throw new Error('the ground round the pool is torn'); loop.push(a); }
  if (loop.length !== sides.size) throw new Error('two holes in the ground');
  const L = loop.map((k) => new THREE.Vector2(...at[k])), H = edge(pool).map(([x, z]) => new THREE.Vector2(x, z));
  if (THREE.ShapeUtils.isClockWise(L)) L.reverse(); if (!THREE.ShapeUtils.isClockWise(H)) H.reverse();
  const all = [...L, ...H], ring = [];
  for (const f of THREE.ShapeUtils.triangulateShape(L, [H])) ring.push(f.map((i) => [all[i].x, all[i].y]));
  return { gone, ring };
}
