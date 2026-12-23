// Builds the new map and writes quest/data/level2.json and, for pack.gd,
// raw meshes (corners, how they face, colors) and the recipe for REAL SCRAMBLE.
import fs from 'fs';
import path from 'path';
import * as THREE from 'three';
import * as WX from './world_x.mjs';
import { PhysWorld } from './physics.mjs';
import { Nav } from './nav.mjs';
import { logger } from './lib.mjs';
import { layout } from './layout.mjs';

const t0 = performance.now();
const DATA = path.join(process.env.SRC, '../quest/data'), REAL = path.join(process.env.SRC, '../tools/real');
const W = new PhysWorld(), B = new WX.Builder();
B.parts.flow = []; B.vcount.flow = 0;
const ctx = { W, B, rng: WX.mulberry32(20261225), perches: [], regions: [], solid: true, objs: [], hills: [], bare: [], fires: [], signs: [], places: {} };
logger(ctx);
layout(ctx);

// grass and flowers
const near = [], spots = [];
const clear = (x, y, z, r) => {
  W.gather(x, y, z, r + 0.5, near);
  return near.every((c) => c.tag === 'island' || c.tag === 'hill' || W.sdf(x, y, z, [c]) >= r);
};
for (const reg of ctx.regions) {
  for (let i = 0; i < Math.round(reg.r * reg.r * 1.6); i++) {
    const a = ctx.rng() * Math.PI * 2, d = Math.sqrt(ctx.rng()) * (reg.r - 0.6), x = reg.cx + Math.cos(a) * d, z = reg.cz + Math.sin(a) * d;
    if (ctx.bare.some(([bx, bz, br]) => Math.hypot(x - bx, z - bz) < br)) continue;
    const gy = WX.groundAt(ctx, x, z) ?? reg.y;
    if (clear(x, gy + 0.1, z, 0.12)) spots.push([x, gy, z]);
  }
}
const cols = [0xff7aa8, 0xffe066, 0xffffff, 0x9fd8ff, 0xffa36c, 0xd59bff].map((h) => new THREE.Color(h));
const e4 = new THREE.Euler(), q4 = new THREE.Quaternion(), c4 = new THREE.Color();
const grass0 = B.vcount.solid;
spots.forEach(([x, y, z], i) => {
  e4.set((ctx.rng() - 0.5) * 0.5, ctx.rng() * 6, (ctx.rng() - 0.5) * 0.5); q4.setFromEuler(e4);
  const s = 0.7 + ctx.rng() * 0.9, sy = s * (0.8 + ctx.rng() * 0.6), g = new THREE.ConeGeometry(0.06, 0.26, 3, 1, true); g.translate(0, 0.12, 0);
  c4.copy(WX.PAL.grass2).lerp(WX.PAL.grass3, ctx.rng() * 0.8).multiplyScalar(0.85 + ctx.rng() * 0.25);
  B.add('solid', WX.prep(g, WX.MQ(x, y, z, q4, s, sy, s), c4));
  if (i % 5 === 0) B.add('solid', WX.prep(new THREE.IcosahedronGeometry(0.055, 0), WX.MQ(x + 0.05, y + 0.14 + ctx.rng() * 0.08, z, q4, 1, 0.7, 1), c4.copy(cols[Math.floor(ctx.rng() * cols.length)]).multiplyScalar(1.25)));
});

// the bots' paths
const nav = new Nav(W);
nav.build(ctx.regions, ctx.perches);

// ---------------------------------------------------------------- writing it
const r5 = (v) => Math.round(v * 1e5) / 1e5;
const sun = new THREE.Vector3(-0.62, 0.42, 0.66).normalize();
const level = {
  map: 'new',
  colliders: W.colliders.map((c) => ({ t: c.type, m: c.mat.name, tag: c.tag, c: [c.cx, c.cy, c.cz].map(r5), br: r5(c.br), p: Array.from(c.p).map(r5) })),
  nodes: nav.nodes.map((n) => [r5(n.x), r5(n.y), r5(n.z), r5(n.r), n.kind, n.region, n.good ? 1 : 0]),
  edges: nav.nodes.map((n) => n.edges.map((e) => [e.to, e.jump ? 1 : 0, r5(e.cost)])),
  spawn: ctx.places.spawn, sunDir: sun.toArray(),
  objects: ctx.objs.map((o) => ({ k: o.k, i: o.i.map(r5), s: o.s, c: o.c })),
  places: ctx.places, fires: ctx.fires, signs: ctx.signs,
};
fs.writeFileSync(path.join(DATA, 'level2.json'), JSON.stringify(level));

const head = [], chunks = [];
let off = 0;
for (const [name, list] of Object.entries(B.parts)) {
  const n = list.reduce((s, g) => s + g.attributes.position.count, 0);
  if (!n) continue;
  const Pp = new Float32Array(n * 3), N = new Float32Array(n * 3), C = new Float32Array(n * 3);
  let o = 0;
  for (const g of list) {
    const pos = g.attributes.position.array, col = g.attributes.color.array;
    for (let t = 0; t < pos.length / 3; t += 3) {
      const a = t * 3, b = a + 3, c = a + 6;
      const ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1], uz = pos[b + 2] - pos[a + 2], vx = pos[c] - pos[a], vy = pos[c + 1] - pos[a + 1], vz = pos[c + 2] - pos[a + 2];
      let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      const l = Math.hypot(nx, ny, nz) || 1; nx /= l; ny /= l; nz /= l;
      for (let k = 0; k < 3; k++) { // (Godot's front faces wind the other way)
        const s = (t + [0, 2, 1][k]) * 3, d = (o + t + k) * 3;
        Pp[d] = pos[s]; Pp[d + 1] = pos[s + 1]; Pp[d + 2] = pos[s + 2];
        N[d] = nx; N[d + 1] = ny; N[d + 2] = nz;
        C[d] = col[s]; C[d + 1] = col[s + 1]; C[d + 2] = col[s + 2];
      }
    }
    o += pos.length / 3;
  }
  head.push({ name, n, off });
  for (const b of [Pp, N, C]) { chunks.push(Buffer.from(b.buffer)); off += b.byteLength; }
}
fs.writeFileSync('raw.bin', Buffer.concat(chunks));
fs.writeFileSync('raw.json', JSON.stringify(head));
fs.writeFileSync(path.join(REAL, 'recipe2.json'), JSON.stringify({ calls: ctx.calls.map((e) => (e.f === 'flow' ? { ...e, a: [e.a[0], null, e.a[2]] } : e)), spots, bare: ctx.bare, hills: ctx.hills, regions: ctx.regions, grass: grass0, places: ctx.places }));
const bad = nav.nodes.filter((n) => !n.good);
console.log(`triangles: ${head.map((h) => `${h.name} ${h.n / 3}`).join(', ')}`);
console.log(`colliders ${W.colliders.length}, objects ${ctx.objs.length}, grass ${spots.length}, spots for bots ${nav.nodes.length} (${bad.length} out of reach), ways ${nav.edgeCount}`);
console.log('out of reach:', bad.map((n) => `${n.x.toFixed(1)},${n.y.toFixed(1)},${n.z.toFixed(1)}`).join('  '));
console.log(`built in ${((performance.now() - t0) / 1000).toFixed(1)} s`);
