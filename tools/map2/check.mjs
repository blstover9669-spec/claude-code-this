// Is what you see what's solid? (build 90) Every surface you can get to is
// compared with the solid pieces, both ways round:
//   ghost      you see it, but a hand goes in
//   invisible  something solid sticks out over what you see
//   nothing    solid, with nothing to see there at all
//   CHECK=1 tools/map2/run.sh <work dir>   (CHECK_N=100: more of the list;
//   CHECK_AT=0.06: stricter; CHECK_OF=ship: only that)
import fs from 'fs';
import * as THREE from 'three';

const env = process.env, GHOST = +(env.CHECK_AT || 0.09), COVER = +(env.CHECK_AT || 0.12), CELL = 1.0;
/** Things a hand may go into: small plants, ropes of leaves, flat things on the ground, far away things. */
const SOFT = new Set(['vine', 'hangingRoot', 'tinyShroom', 'fairyRing', 'plaza', 'pathStones', 'flatStone', 'cloudDecor']);
const SOFT_LINES = [/0\.012, 0\.02, h( \+ 0\.1)?, 3/, /CapsuleGeometry\(0\.035, 0\.14/, /prep\(pad,/, /CircleGeometry\(pr, 10/, /MQ\(px, 0\.16, pz\), PAL\.flowerMid/, /PAL\.petalPink\)\)/, /0\.045, 0\), MQ\(px, gy \+ 0\.16/, /pr \* 1\.2, pr \* 0\.6/, /CircleGeometry\(0\.07 \+ ctx\.rng/, /TorusGeometry\(1, 0/];

export function check(ctx, W, parts, made, grassFrom) {
  const src = {}, line = (at) => { const [f, n] = at.split(':'); src[f] ||= fs.readFileSync(f + '.mjs', 'utf8').split('\n'); return src[f][n - 1] || ''; };
  const near = [], grid = new Map(), key = (x, y, z) => ((x + 512) << 20) | ((y + 512) << 10) | (z + 512);
  const tri = []; // [array, offset] of every triangle near the map
  const names = Object.keys(parts).filter((n) => n !== 'water' && n !== 'flow');
  for (const name of names) {
    const P = parts[name];
    for (let k = 0; k < P.length; k += 9) {
      const lo = [0, 1, 2].map((j) => Math.floor(Math.min(P[k + j], P[k + 3 + j], P[k + 6 + j]) / CELL)), hi = [0, 1, 2].map((j) => Math.floor(Math.max(P[k + j], P[k + 3 + j], P[k + 6 + j]) / CELL));
      if (Math.abs(lo[0]) > 66 || Math.abs(lo[2]) > 66 || hi[0] - lo[0] > 20) continue;
      const id = tri.push([P, k]) - 1;
      for (let x = lo[0]; x <= hi[0]; x++) for (let y = lo[1]; y <= hi[1]; y++) for (let z = lo[2]; z <= hi[2]; z++) { const q = key(x, y, z); let l = grid.get(q); if (!l) grid.set(q, l = []); l.push(id); }
    }
  }
  const A = new THREE.Vector3(), B = new THREE.Vector3(), C = new THREE.Vector3(), hit = new THREE.Vector3(), ray = new THREE.Ray(), T = new THREE.Triangle(), box = (o, e, pad, fn) => {
    const lo = ['x', 'y', 'z'].map((k) => Math.floor((Math.min(o[k], e[k]) - pad) / CELL)), hi = ['x', 'y', 'z'].map((k) => Math.floor((Math.max(o[k], e[k]) + pad) / CELL));
    for (let x = lo[0]; x <= hi[0]; x++) for (let y = lo[1]; y <= hi[1]; y++) for (let z = lo[2]; z <= hi[2]; z++) for (const t of grid.get(key(x, y, z)) || []) if (fn(t)) return true;
    return false;
  };
  const corners = (t) => { const [P, k] = tri[t]; A.set(P[k], P[k + 1], P[k + 2]); B.set(P[k + 3], P[k + 4], P[k + 5]); C.set(P[k + 6], P[k + 7], P[k + 8]); };
  const end = new THREE.Vector3();
  const blocked = (o, d, len) => { // does something you see cross this short way?
    ray.origin.copy(o); ray.direction.copy(d); end.copy(o).addScaledVector(d, len);
    return box(o, end, 0, (t) => { corners(t); if (!ray.intersectTriangle(A, B, C, false, hit)) return false; const s = hit.distanceTo(o); return s > 0.004 && s < len; });
  };
  const seenNear = (o, r) => box(o, o, r, (t) => { corners(t); T.set(A, B, C); T.closestPointToPoint(o, hit); return hit.distanceToSquared(o) < r * r; });
  const dir = new THREE.Vector3(), nrm = new THREE.Vector3();
  const inside = (o) => { // most ways you look from here, what's seen first is its back
    let back = 0, front = 0;
    for (let i = 0; i < 14; i++) {
      const y = 1 - (2 * i + 1) / 14, h = Math.sqrt(1 - y * y), an = i * 2.39996; dir.set(Math.cos(an) * h, y, Math.sin(an) * h);
      ray.origin.copy(o); ray.direction.copy(dir); let best = 6, bk = false; end.copy(o).addScaledVector(dir, 6);
      box(o, end, 0, (t) => { corners(t); if (ray.intersectTriangle(A, B, C, false, hit)) { const s = hit.distanceTo(o); if (s < best) { best = s; bk = nrm.copy(B).sub(A).cross(hit.copy(C).sub(A)).dot(dir) < 0; } } return false; });
      if (best < 6) { if (bk) back++; else front++; }
    }
    return back > front && back > 5;
  };
  let rnd = 12345; const rng = () => { rnd = (rnd * 1103515245 + 12345) & 0x7fffffff; return rnd / 0x7fffffff; };
  const res = new Map(), note = (id, w, by, p) => { let r = res.get(id); if (!r) res.set(id, r = { area: 0, max: 0, at: null, sum: 0 }); r.area += w; r.sum += by * w; if (by > r.max) { r.max = by; r.at = [p.x, p.y, p.z].map((x) => Math.round(x * 100) / 100); } };
  const a = new THREE.Vector3(), b = new THREE.Vector3(), c = new THREE.Vector3(), p = new THREE.Vector3(), n = new THREE.Vector3(), e1 = new THREE.Vector3();
  let seen = 0, off = 0;
  const hard = ctx.W.colliders.filter((q) => q.tag === 'hardcloud').length;
  for (const m of made) {
    if (!m.solid || !names.includes(m.name) || (m.name === 'solid' && m.from >= grassFrom)) continue;
    if (m.of.some((f) => SOFT.has(f)) || (env.CHECK_OF && !m.of.includes(env.CHECK_OF)) || SOFT_LINES.some((r) => r.test(line(m.at[0])))) continue;
    const P = parts[m.name];
    for (let k = m.from * 3; k < (m.from + m.n) * 3; k += 9) {
      a.set(P[k], P[k + 1], P[k + 2]); b.set(P[k + 3], P[k + 4], P[k + 5]); c.set(P[k + 6], P[k + 7], P[k + 8]);
      if (Math.abs(a.x) > 60 || Math.abs(a.z) > 60) continue;
      n.copy(b).sub(a).cross(e1.copy(c).sub(a)); const area = n.length() / 2; if (area < 1e-6) continue; n.multiplyScalar(-1 / (area * 2)); // (Godot's way round)
      const num = Math.min(60, Math.max(area > 0.004 || rng() < area / 0.004 ? 1 : 0, Math.round(area / 0.04)));
      for (let q = 0; q < num; q++) {
        let u = num === 1 ? 1 / 3 : rng(), v = num === 1 ? 1 / 3 : rng(); if (u + v > 1) { u = 1 - u; v = 1 - v; }
        p.copy(a).addScaledVector(b, u).addScaledVector(a, -u).addScaledVector(c, v).addScaledVector(a, -v);
        if (m.of[0] === 'island' && p.y < ctx.regions.find((r) => Math.hypot(p.x - r.cx, p.z - r.cz) < r.r + 1)?.y - 2.2) continue; // (under an island)
        W.gather(p.x, p.y, p.z, 1.6, near);
        const d = W.sdf(p.x, p.y, p.z, near), w = area / num;
        seen += w;
        let kind = '', by = 0;
        if (d > GHOST) { kind = 'ghost'; by = d; }
        else if (d < -COVER) { // how far out does the solid go, and is it all hidden by something you see?
          let s = 0.05; while (s < 1.3 && W.sdf(p.x + n.x * s, p.y + n.y * s, p.z + n.z * s, near) < 0) s += 0.05;
          if (s > COVER && s < 1.3 && !blocked(p, n, s + 0.12)) { kind = 'invisible'; by = s; }
        }
        if (!kind) continue;
        off += w;
        note(`${kind} ${m.of.join(' > ')} ${m.at.slice(0, 2).join(' < ')}`, w, by, p);
      }
    }
  }
  // the other way round: points all over the solid pieces, with something to see there?
  let pts = 0, none = 0;
  for (const q of W.colliders) {
    if (q.tag === 'island' || Math.abs(q.cx) > 60 || Math.abs(q.cz) > 60) continue;
    const num = Math.min(240, Math.max(24, Math.round(q.br * q.br * 60)));
    for (let i = 0; i < num; i++) {
      // from outside, in to its surface
      n.set(rng() - 0.5, rng() - 0.5, rng() - 0.5).normalize(); p.set(q.cx, q.cy, q.cz).addScaledVector(n, q.br * 1.05);
      e1.set(q.cx + (rng() - 0.5) * q.br * 1.2, q.cy + (rng() - 0.5) * q.br * 1.2, q.cz + (rng() - 0.5) * q.br * 1.2).sub(p).normalize();
      let ok = false; const one = [q];
      for (let k = 0; k < 60; k++) { const d = W.sdf(p.x, p.y, p.z, one); if (d < 0.003) { ok = true; break; } if (d > q.br * 3) break; p.addScaledVector(e1, d); }
      if (!ok) continue;
      W.gather(p.x, p.y, p.z, 0.6, near);
      if (W.sdf(p.x, p.y, p.z, near.filter((x) => x !== q)) < 0.01) continue; // (inside another one)
      pts++;
      if (seenNear(p, 0.11)) continue;
      if (inside(p)) continue; // (in the ship's belly, in a stump...)
      none++;
      note(`nothing ${['sphere', 'box', 'capsule', 'cylinder', 'ellipsoid'][q.type]} ${q.mat.name} near ${q.cx.toFixed(1)},${q.cy.toFixed(1)},${q.cz.toFixed(1)} (${q.tag || 'no. ' + q.id})`, 1 / 60, 0.11, p);
    }
  }
  const list = [...res.entries()].sort((x, y) => y[1].area - x[1].area);
  console.log(`solid check: ${Math.round(seen)} m2 seen, ${off.toFixed(1)} m2 not as solid as it looks (${((100 * off) / seen).toFixed(2)}%); ${pts} points on ${W.colliders.length} solid pieces, ${none} with nothing to see (${((100 * none) / pts).toFixed(2)}%)`);
  for (const [id, r] of list.slice(0, +(env.CHECK_N || 40))) console.log(`  ${id}: ${r.area.toFixed(2)} m2, ${(r.sum / r.area).toFixed(2)} m on average, worst ${r.max.toFixed(2)} at ${r.at}`);
  return { seen, off, list, hard };
}
