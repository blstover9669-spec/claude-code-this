// Builds the new map and writes quest/data/level2.json and, for pack.gd,
// raw meshes (corners, how they face, colors) and the recipe for REAL SCRAMBLE.
import fs from 'fs';
import path from 'path';
import * as THREE from 'three';
import * as WX from './world_x.mjs';
import { PhysWorld } from './physics.mjs';
import { Nav } from './nav.mjs';
import { logger } from './lib.mjs';
import { layout, WATER } from './layout.mjs';
import { bed } from './dig.mjs';
import { bakeLight } from './light.mjs';

const t0 = performance.now();
const DATA = path.join(process.env.SRC, '../quest/data'), REAL = path.join(process.env.SRC, '../tools/real');
const W = new PhysWorld(), B = new WX.Builder();
B.parts.flow = []; B.vcount.flow = 0; B.parts.bed = []; B.vcount.bed = 0;
const ctx = { W, B, rng: WX.mulberry32(20261225), perches: [], regions: [], solid: true, objs: [], hills: [], bare: [], fires: [], signs: [], lights: [], places: {} };
logger(ctx);
const made = []; // (for the check: which line of the builders made each piece)
if (process.env.CHECK) {
  const add = B.add.bind(B);
  B.add = (name, g) => {
    const from = B.vcount[name]; add(name, g);
    const at = new Error().stack.split('\n').slice(2).map((l) => (l.match(/(props|world_x|layout|build)\.mjs:(\d+)/) || []).slice(1).join(':')).filter(Boolean);
    made.push({ name, from, n: B.vcount[name] - from, at, solid: ctx.solid, of: ctx.stack.map((e) => e.f) });
  };
}
ctx.water = WATER;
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
    if (ctx.bare.some(([bx, bz, br]) => Math.hypot(x - bx, z - bz) < br) || (reg.y === 0 && WATER.dry(x, z) < 0.25)) continue;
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
const nav = new Nav(W); nav.water = WATER;
nav.build(ctx.regions, ctx.perches);

// (every solid box has to be turned by a real rotation)
for (const [i, c] of W.colliders.entries()) if (c.type === 1) for (const k of [4, 7, 10]) if (Math.abs(Math.hypot(c.p[k], c.p[k + 1], c.p[k + 2]) - 1) > 1e-3) throw new Error(`collider ${i} is squashed`);

// ---------------------------------------------------------------- writing it
const r5 = (v) => Math.round(v * 1e5) / 1e5;
const sun = new THREE.Vector3(-0.62, 0.42, 0.66).normalize();
const level = {
  map: 'new',
  colliders: W.colliders.map((c) => ({ t: c.type, m: c.mat.name, tag: c.tag, c: [c.cx, c.cy, c.cz].map(r5), br: r5(c.br), p: Array.from(c.p).map(r5), ...(c.turned ? { r: 1 } : {}) })),
  nodes: nav.nodes.map((n) => [r5(n.x), r5(n.y), r5(n.z), r5(n.r), n.kind, n.region, n.good ? 1 : 0]),
  edges: nav.nodes.map((n) => n.edges.map((e) => [e.to, e.jump ? 1 : 0, r5(e.cost)])),
  spawn: ctx.places.spawn, sunDir: sun.toArray(),
  objects: ctx.objs.map((o) => ({ k: o.k, i: o.i.map(r5), s: o.s, c: o.c })),
  places: ctx.places, fires: ctx.fires, signs: ctx.signs,
};
const light = bakeLight(ctx, W);
level.light = { at: light.at, cell: light.cell, n: light.n };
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

// (CHECK=1) is what you see what's solid?
if (process.env.CHECK) {
  const { check } = await import('./check.mjs');
  const at = {}; let k = 0;
  for (const h of head) { const b = chunks[k * 3]; at[h.name] = new Float32Array(b.buffer, b.byteOffset, h.n * 3); k++; }
  check(ctx, W, at, made, grass0);
}

// which texture every triangle gets in the SteamVR copy (tools/make_textures.py
// makes them): from what it's part of, and its color
const TEX = { grass: 0, leaves: 1, bark: 2, dirt: 3, planks: 4, stone: 5, cobble: 6, sand: 7, cap: 8, stem: 9, none: 15 };
{
  const total = head[0].n / 3, own = new Int32Array(total).fill(-1), cls = new Uint8Array(total);
  ctx.calls.forEach((e, i) => { for (let t = e.s[0] / 3; t < (e.s[0] + e.s[1]) / 3; t++) own[t] = i; });
  const P0 = new Float32Array(chunks[0].buffer), N0 = new Float32Array(chunks[1].buffer), C0 = new Float32Array(chunks[2].buffer), count = {};
  const H = ctx.places.house, T = ctx.places.tree;
  for (let t = 0; t < total; t++) {
    const k = t * 9, avg = (A, j) => (A[k + j] + A[k + 3 + j] + A[k + 6 + j]) / 3;
    const [r, g, b] = [avg(C0, 0), avg(C0, 1), avg(C0, 2)], x = avg(P0, 0), y = avg(P0, 1), z = avg(P0, 2), ny = avg(N0, 1);
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = Math.max(mx - mn, 1e-6), v = mx, s = mx > 0 ? (mx - mn) / mx : 0;
    const hue = (mx - mn < 1e-6 ? 0 : mx === r ? (((g - b) / d) % 6 + 6) % 6 : mx === g ? (b - r) / d + 2 : (r - g) / d + 4) * 60;
    const green = hue >= 60 && hue <= 170 && s > 0.3, brown = hue >= 5 && hue <= 45 && s >= 0.4, pale = s < 0.45 && v > 0.5;
    // (a rope or a round piece of wood: like what it's a piece of)
    let o = own[t];
    if (o >= 0 && ctx.calls[o].f === 'capsuleVisual') { const d0 = ctx.calls[o].d; let q = o; while (q > 0 && ctx.calls[q].d >= d0) q--; o = ctx.calls[q].d < d0 ? q : o; }
    const f = o < 0 ? 'grass' : ctx.calls[o].f;
    let c = 'none';
    switch (f) {
      case 'leafBlob': case 'vine': c = 'leaves'; break;
      case 'branch': case 'hangingRoot': c = 'bark'; break;
      case 'tree': c = green ? 'leaves' : 'bark'; break;
      case 'boulder': case 'rimRocks': case 'geode': case 'banks': c = green ? 'grass' : 'stone'; break;
      case 'plaza': case 'pathStones': case 'flatStone': c = green ? 'grass' : 'cobble'; break;
      case 'mushroom': case 'tinyShroom': case 'shelfSteps': case 'lamp': case 'lantern': case 'hangLamp': c = s >= 0.6 && !(brown && v < 0.3) ? 'cap' : 'stem'; break;
      case 'deck': case 'ringDeck': case 'dock': case 'bridge': case 'ladder': case 'lookoutTower': case 'signpost': case 'logPost': c = green ? 'grass' : s >= 0.6 && !brown ? 'cap' : 'planks'; break;
      case 'stump': case 'log': case 'hollowLog': c = green ? 'grass' : v > 0.42 ? 'planks' : 'bark'; break;
      case 'campfire': c = brown && s > 0.5 ? 'bark' : 'stone'; break;
      case 'island': case 'hill': case 'grass': c = green ? 'grass' : f === 'grass' ? 'none' : brown && v < 0.32 ? 'dirt' : brown ? 'dirt' : 'stone'; break;
      case 'water': c = green ? 'grass' : pale && hue < 60 ? 'sand' : 'stone'; break;
      case 'giantFlower': c = green ? 'leaves' : 'none'; break;
      case 'house': {
        const rr = Math.hypot(x - H[0], z - H[2]);
        c = y > 3.4 ? (s >= 0.5 && !(brown && v < 0.45) && (hue < 25 || hue > 300) ? 'cap' : pale ? 'stem' : 'planks') : y < 0.12 && ny > 0.9 && rr < 2.6 ? 'none' : s >= 0.6 && !brown ? 'cap' : pale || (s < 0.5 && v > 0.42) ? 'sand' : 'planks';
        break;
      }
      case 'greatTree': c = green ? 'leaves' : hue > 300 || (y < 0.1 && ny > 0.9) ? 'none' : Math.hypot(x - T[0], z - T[2]) < 1.86 ? (Math.abs(ny) > 0.5 && v > 0.5 ? 'cap' : 'planks') : 'bark'; break;
      case 'ship': c = s >= 0.5 && hue > 200 && hue < 320 ? 'cap' : pale && y > 7 ? 'stem' : hue > 36 && hue < 55 && s > 0.6 ? 'none' : s < 0.3 ? 'none' : 'planks'; break;
      default: c = 'none';
    }
    cls[t] = TEX[c]; count[c] = (count[c] || 0) + 1;
  }
  fs.writeFileSync('raw_cls.bin', cls);
  console.log('textures:', Object.entries(count).sort((a, b) => b[1] - a[1]).map(([a, b]) => `${a} ${b}`).join(', '));
}
fs.writeFileSync('raw.json', JSON.stringify(head));
fs.writeFileSync('raw_water.bin', Buffer.from(ctx.waterData.pic.buffer));
// (REAL SCRAMBLE's: the same bed in small pieces)
{ const b = bed(WATER, 0.15, 95); fs.writeFileSync('raw_bed.bin', Buffer.from(new Float32Array(b.tris.flat(2)).buffer)); fs.writeFileSync('raw_bed_edge.json', JSON.stringify(b.loop)); }
fs.writeFileSync('raw_water.json', JSON.stringify(ctx.waterData.size));
fs.mkdirSync(path.join(DATA, 'map2'), { recursive: true });
fs.writeFileSync(path.join(DATA, 'map2/stream.bin'), Buffer.from(ctx.waterData.grid.buffer));
fs.writeFileSync('raw_light.bin', Buffer.from(light.data.buffer));
fs.writeFileSync('raw_light.json', JSON.stringify(level.light));
fs.writeFileSync(path.join(REAL, 'recipe2.json'), JSON.stringify({ calls: ctx.calls.map((e) => (e.f === 'flow' ? { ...e, a: [e.a[0], null, e.a[2]] } : e)), spots, bare: ctx.bare, hills: ctx.hills, regions: ctx.regions, pool: WATER.ball, stream: { line: WATER.line, half: WATER.half, stop: WATER.stop, last: WATER.last }, grass: grass0, places: ctx.places }));
const bad = nav.nodes.filter((n) => !n.good);
console.log(`triangles: ${head.map((h) => `${h.name} ${h.n / 3}`).join(', ')}`);
console.log(`colliders ${W.colliders.length}, objects ${ctx.objs.length}, grass ${spots.length}, spots for bots ${nav.nodes.length} (${bad.length} out of reach), ways ${nav.edgeCount}`);
console.log('out of reach:', bad.map((n) => `${n.x.toFixed(1)},${n.y.toFixed(1)},${n.z.toFixed(1)}`).join('  '));
console.log(`built in ${((performance.now() - t0) / 1000).toFixed(1)} s`);
