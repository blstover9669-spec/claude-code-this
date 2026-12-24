// The old map's building blocks (src/world.js, physics.js, nav.js) for the new
// map: everything in them can be used from here, and every piece built is
// written down (the "recipe") so the realistic map can make its own of it.
import fs from 'fs';
import path from 'path';

const SRC = process.env.SRC;
const FNS = ['island', 'tree', 'deck', 'mushroom', 'boulder', 'crystalPiece', 'crystal', 'log', 'stump', 'shelfSteps', 'logPost', 'hill', 'pond', 'giantFlower',
  'fairyRing', 'rimRocks', 'plaza', 'pathStones', 'flatStone', 'lookoutTower', 'stoneArch', 'lantern', 'tinyShroom', 'cloudPlatform', 'cloudDecor', 'branch',
  'leafBlob', 'vine', 'hangingRoot', 'ladder', 'hardCloud', 'capsuleVisual'];
let s = fs.readFileSync(path.join(SRC, 'world.js'), 'utf8');
let hit = 0;
for (const f of FNS) {
  s = s.replace(new RegExp(`function ${f}\\((ctx[^)]*(?:\\{\\})?[^)]*)\\) \\{`), (m) => { hit++; return m + ` const __e = ctx.log0('${f}', arguments); try {`; });
}
if (hit !== FNS.length) throw new Error('world.js changed: ' + hit + ' of ' + FNS.length);
const lines = s.split('\n');
let open = false;
for (let i = 0; i < lines.length; i++) {
  if (lines[i].includes("ctx.log0('")) open = true;
  if (open && lines[i] === '}') { lines[i] = '} finally { ctx.log1(__e); } }'; open = false; }
}
s = lines.join('\n').replace("./physics.js", "./physics.mjs");
// (thin ones, ropes and rungs, without the round ends nobody can see: a fifth
// of the triangles)
{
  const m = s.match(/function capsuleVisual\(ctx, ([^)]*)\) \{ const __e = ctx\.log0\('capsuleVisual', arguments\); try \{/);
  if (!m) throw new Error('world.js changed: capsuleVisual');
  const [ax, ay, az, bx, by, bz, r, col, seg] = m[1].split(',').map((v) => v.split('=')[0].trim());
  s = s.replace(m[0], `${m[0]}
  if (${r} < 0.05) {
    const len = Math.hypot(${bx} - ${ax}, ${by} - ${ay}, ${bz} - ${az});
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(${r}, ${r}, len + ${r}, Math.max(4, Math.min(5, ${seg} || 5)), 1, true), MQ((${ax} + ${bx}) / 2, (${ay} + ${by}) / 2, (${az} + ${bz}) / 2, quatAlong(${bx} - ${ax}, ${by} - ${ay}, ${bz} - ${az})), ${col}));
    return;
  }`);
}
// (build 90) What you see is what's solid: the old builders' pieces that weren't
// (check.mjs finds them). [what's there, what comes instead, how often it's there]
const FIT = [
  // rocks and leaves: a little less lumpy, so they're where their solid shape is
  ['MQ(x, y, z, null, rx * 1.04, ry * 1.04, rz * 1.04)', 'MQ(x, y, z, null, rx * 1.012, ry * 1.012, rz * 1.012)'],
  ['lumpyFn(x, y, z, m * 0.075, 1.9 / m, z * 0.21)', 'lumpyFn(x, y, z, Math.min(m * 0.075, 0.05), 1.9 / m, z * 0.21)'],
  ['MQ(x, y, z, null, rx * 1.02, ry * 1.02, rz * 1.02), leafPaint2(y, ry), 0, null, lumpyFn(x, y, z, m * 0.07, 2.2 / m, x * 0.37)', 'MQ(x, y, z, null, rx * 1.012, ry * 1.012, rz * 1.012), leafPaint2(y, ry), 0, null, lumpyFn(x, y, z, Math.min(m * 0.07, 0.05), 2.2 / m, x * 0.37)'],
  // mushrooms: the rolled rim and the gills under the cap, the thick foot of a tall one, the skirt
  ['    W.addEllipsoid(tx, capY, tz, capR, capH, capR, bouncy ? MAT.shroom : MAT.cap, 1);\n', `    W.addEllipsoid(tx, capY, tz, capR, capH, capR, bouncy ? MAT.shroom : MAT.cap, 1);
    { const rr = Math.min(0.16, capH * 0.2); W.addCylinder(tx, capY - 0.06 * rr, tz, capR + 0.36 * rr, 0.68 * rr, bouncy ? MAT.shroom : MAT.cap, 0.65 * rr); }
    if (stemR > 0.3) W.addCapsule(x, gy - 0.5, z, x, gy, z, stemR * 1.13, MAT.cap);
`],
  ['if (ctx.solid) W.addCylinder(x, sy - 0.04, z, stemR + 0.2, 0.05, MAT.cap, 0.04);', 'if (ctx.solid) { W.addCylinder(x, sy - 0.08, z, stemR + 0.09, 0.07, MAT.cap, 0.04); W.addCylinder(x, sy - 0.21, z, stemR + 0.2, 0.09, MAT.cap, 0.05); }\n    const skirt = (g) => { const n = g.toNonIndexed(), p = n.attributes.position.array, k = p.length; const q = new Float32Array(k * 2); q.set(p); for (let i = 0; i < k; i += 9) { q.set(p.subarray(i, i + 3), k + i); q.set(p.subarray(i + 6, i + 9), k + i + 3); q.set(p.subarray(i + 3, i + 6), k + i + 6); } const b = new THREE.BufferGeometry(); b.setAttribute(\'position\', new THREE.BufferAttribute(q, 3)); return b; }; // (seen from below too)'],
  ['prep(new THREE.CylinderGeometry(stemR * 1.0, stemR + 0.24, 0.26, 14, 1, true), MQ(x, sy - 0.13, z)', 'prep(skirt(new THREE.CylinderGeometry(stemR * 1.0, stemR + 0.24, 0.26, 14, 1, true)), MQ(x, sy - 0.13, z)'],
  // trees: the wide foot, the tufts at the ends of branches
  ['    W.addCapsule(x, gy - 0.4, z, x, gy + yM, z, rB, MAT.wood);\n', '    W.addCapsule(x, gy - 0.4, z, x, gy + yM, z, rB, MAT.wood);\n    W.addCapsule(x, gy - 0.6, z, x, gy - 0.2, z, rB * 1.24, MAT.wood);\n'],
  ['    ctx.B.add(\'solid\', prep(new THREE.IcosahedronGeometry(1, 1), MQ(tx, ty, tz, null, 0.62, 0.42, 0.62)', '    if (ctx.solid) ctx.W.addEllipsoid(tx, ty, tz, 0.6, 0.4, 0.6, MAT.leaf, 0);\n    ctx.B.add(\'solid\', prep(new THREE.IcosahedronGeometry(1, 1), MQ(tx, ty, tz, null, 0.62, 0.42, 0.62)'],
  // ladders: both ropes; decks: the beams underneath
  ['    ctx.B.add(\'solid\', prep(new THREE.CylinderGeometry(0.025, 0.025, top - floor + 0.1, 4, 1, true)', '    if (ctx.solid) ctx.W.addCapsule(px, floor, pz, px, top + 0.03, pz, 0.028, MAT.wood);\n    ctx.B.add(\'solid\', prep(new THREE.CylinderGeometry(0.025, 0.025, top - floor + 0.1, 4, 1, true)'],
  ['    const g = new THREE.BoxGeometry(0.22, 0.2, hz * 2);\n', '    const g = new THREE.BoxGeometry(0.22, 0.2, hz * 2);\n    if (ctx.solid) ctx.W.addBox(x + ax.x * o, y - th * 2 - 0.1, z + ax.z * o, 0.11, 0.1, hz, q, MAT.wood, 0.02);\n'],
  // stumps: their roots; the lookout: every post of its rail
  ['      capsuleVisual(ctx, x + ca * r * 0.7, gy + Math.min(0.5, h * 0.5), z + sa * r * 0.7, x + ca * (r + 0.55), gy - 0.1, z + sa * (r + 0.55), r * 0.2,', '      ctx.W.addCapsule(x + ca * r * 0.7, gy + Math.min(0.5, h * 0.5), z + sa * r * 0.7, x + ca * (r + 0.55), gy - 0.1, z + sa * (r + 0.55), r * 0.2, MAT.wood);\n      capsuleVisual(ctx, x + ca * r * 0.7, gy + Math.min(0.5, h * 0.5), z + sa * r * 0.7, x + ca * (r + 0.55), gy - 0.1, z + sa * (r + 0.55), r * 0.2,'],
  ['if (ctx.solid && (i === 0 || i === 5)) ctx.W.addBox(bx, gy + H + 0.29', 'if (ctx.solid) ctx.W.addBox(bx, gy + H + 0.29'],
  // (build 93) the main island's top has the water's holes in it
  ["B.add('solid', prep(discGeometry(R, Math.max(4, Math.round(R / 1.6)), segs, ctx.rng), MQ(cx, topY, cz), grass));", "B.add('solid', holed(ctx, prep(discGeometry(R, Math.max(4, Math.round(R / 1.6)), segs, ctx.rng), MQ(cx, topY, cz), grass), grass, cx, topY, cz));\n  if (ctx.solid) B.add('solid', prep(new THREE.RingGeometry(R - 0.07, R + 0.005, segs * 2, 1), MQ(cx, topY - 0.003, cz, quatEuler(-Math.PI / 2, 0, 0)), grass)); // (no thin gap at the edge)"],
  // islands: the grass over the edge hangs closer
  ['new THREE.CylinderGeometry(R + 0.005, R + 0.15, 0.3, segs * 2, 1, true)', 'new THREE.CylinderGeometry(R + 0.005, R + 0.06, 0.3, segs * 2, 1, true)'],
  // the pond: the stones round it
  ["    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(sx, gy + 0.04, sz, quatY(a), sr * 1.3, sr * 0.55, sr)", "    if (ctx.solid) ctx.W.addEllipsoid(sx, gy + 0.04, sz, sr * 1.27, sr * 0.54, sr * 0.98, MAT.stone, 0, quatY(a));\n    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(sx, gy + 0.04, sz, quatY(a), sr * 1.3, sr * 0.55, sr)"],
  // crystals: their points
  ['  if (ctx.solid) ctx.W.addBox(cx, cy, cz, w, h / 2, w, q, MAT.crystal, 0.02);\n', `  if (ctx.solid) {
    if (h > 0.6) ctx.lights.push([cx, cy, cz, ...(tint === 1 ? [0.95, 0.36, 1.0] : [0.22, 0.74, 1.0]), 0.5 + 0.4 * Math.min(h, 4), 2.8 + 1.2 * Math.min(h, 4), w * 1.5]);
    ctx.W.addBox(cx, cy, cz, w, h / 2, w, q, MAT.crystal, 0.02);
    for (const [u, r] of [[0.4, 0.82], [1.0, 0.56], [1.6, 0.31]]) { const o = h / 2 + w * u; ctx.W.addBox(cx + axis.x * o, cy + axis.y * o, cz + axis.z * o, w * r, w * 0.42, w * r, q, MAT.crystal, 0.01); }
  }
`],
  // giant flowers: the leaves, and petals of the shape they have
  ['    const lx = x + Math.cos(la) * 0.55, lz = z + Math.sin(la) * 0.55;\n', '    const lx = x + Math.cos(la) * 0.55, lz = z + Math.sin(la) * 0.55;\n    if (ctx.solid) { const lq = quatEuler(0, -la, s * 0.45); ctx.W.addBox(lx, ly, lz, 0.53, 0.045, 0.12, lq, MAT.leaf, 0.04); ctx.W.addBox(lx, ly, lz, 0.33, 0.045, 0.21, lq, MAT.leaf, 0.04); }\n'],
  ['if (ctx.solid) ctx.W.addEllipsoid(px, py, pz, 0.6, 0.07, 0.6, MAT.leaf, 0);', 'if (ctx.solid) { ctx.W.addBox(px, py, pz, 0.54, 0.055, 0.17, pq, MAT.leaf, 0.05); ctx.W.addBox(px, py, pz, 0.34, 0.06, 0.28, pq, MAT.leaf, 0.05); }'], // (boxes: a flat ellipsoid's distance is only a guess, it felt bigger)
  // glowing little mushrooms
  ['  const stemH = 0.35 * s;\n', '  const stemH = 0.35 * s;\n  if (ctx.solid) { ctx.lights.push([x, gy + stemH + 0.22 * s, z, ...(tint ? [0.22, 0.74, 1.0] : [1.0, 0.62, 0.27]), 0.55 * s, 3.4]); ctx.W.addCapsule(x, gy, z, x, gy + stemH, z, 0.045 * s, MAT.cap); ctx.W.addEllipsoid(x, gy + stemH, z, 0.16 * s, 0.13 * s, 0.16 * s, MAT.cap, 1); }\n'],
  // clouds: the puffs round them
  ['    add(x + Math.cos(a) * r * 0.76, y - ry * 0.3 + ctx.rng() * ry * 0.3, z + Math.sin(a) * r * 0.76, s, s * 0.72, s);', '    const py = y - ry * 0.3 + ctx.rng() * ry * 0.3;\n    if (ctx.solid) ctx.W.addEllipsoid(x + Math.cos(a) * r * 0.76, py, z + Math.sin(a) * r * 0.76, s * 0.985, s * 0.71, s * 0.985, MAT.cloud, 0);\n    add(x + Math.cos(a) * r * 0.76, py, z + Math.sin(a) * r * 0.76, s, s * 0.72, s);'],
  ['    add(x + Math.cos(a) * r * 0.72, y - ry * 0.35, z + Math.sin(a) * r * 0.72, s, s * 0.7, s);', '    ctx.W.addEllipsoid(x + Math.cos(a) * r * 0.72, y - ry * 0.35, z + Math.sin(a) * r * 0.72, s * 0.985, s * 0.69, s * 0.985, MAT.cloud, 0).tag = \'hardcloud\';\n    add(x + Math.cos(a) * r * 0.72, y - ry * 0.35, z + Math.sin(a) * r * 0.72, s, s * 0.7, s);'],
];
for (const [a, b] of FIT) {
  if (s.split(a).length !== 2) throw new Error('world.js changed: ' + s.split(a).length + ' x ' + a.slice(0, 90));
  s = s.split(a).join(b);
}
s = `import { dig, bed } from './dig.mjs';\n` + s + `
/** The main island's flat ground with the water's holes in it. */
function holed(ctx, g, paint, cx, topY, cz) {
  if (!ctx.water || cx !== 0 || cz !== 0 || !ctx.solid) return g;
  ctx.bed = bed(ctx.water);
  const pos = g.attributes.position.array, { gone, ring } = dig(pos, ctx.water, ctx.bed.loop), out = new Set(gone), p = [];
  for (let t = 0; t < pos.length / 9; t++) if (!out.has(t)) p.push(...pos.slice(t * 9, t * 9 + 9));
  for (const f of ring) for (const [x, z] of [f[0], f[2], f[1]]) p.push(x, topY, z);
  const h = new THREE.BufferGeometry();
  h.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  return prep(h, MQ(0, 0, 0), paint);
}
`;
s += `\nexport { ${FNS.join(', ')}, vary, MQ, quatY, quatEuler, quatAlong, prep, discGeometry, Builder, lumpyFn, barkFn, latheGeo, triGeo, groundAt, perch, objBegin, objEnd, barkPaint, leafPaint, leafPaint2 };\n`;
fs.writeFileSync('world_x.mjs', s);
fs.writeFileSync('physics.mjs', fs.readFileSync(path.join(SRC, 'physics.js'), 'utf8')
  .replace("cloud:   { name: 'cloud',   slip: 0,    bounce: 0 },", "cloud:   { name: 'cloud',   slip: 0,    bounce: 0 },\n  slide:   { name: 'slide',   slip: 0.97, bounce: 0 },")
  // (build 90) ellipsoids can be turned
  .replace(/(case ELLIPSOID: \{\n\s*)const dx = x - c\.cx, dy = y - c\.cy, dz = z - c\.cz;/, (m, a) => a + `let dx = x - c.cx, dy = y - c.cy, dz = z - c.cz;
      if (c.turned) { const a = dx * p[4] + dy * p[5] + dz * p[6], b = dx * p[7] + dy * p[8] + dz * p[9]; dz = dx * p[10] + dy * p[11] + dz * p[12]; dx = a; dy = b; }`)
  .replace("addEllipsoid(x, y, z, rx, ry, rz, mat, cut = 0) {", "addEllipsoid(x, y, z, rx, ry, rz, mat, cut = 0, q = null) {")
  .replace("c.p[0] = rx; c.p[1] = ry; c.p[2] = rz; c.p[3] = cut;", `c.p[0] = rx; c.p[1] = ry; c.p[2] = rz; c.p[3] = cut;
    if (q) {
      const { x: a, y: b, z: d, w } = q;
      c.turned = 1;
      c.p[4] = 1 - 2 * (b * b + d * d); c.p[5] = 2 * (a * b + d * w); c.p[6] = 2 * (a * d - b * w);
      c.p[7] = 2 * (a * b - d * w); c.p[8] = 1 - 2 * (a * a + d * d); c.p[9] = 2 * (b * d + a * w);
      c.p[10] = 2 * (a * d + b * w); c.p[11] = 2 * (b * d - a * w); c.p[12] = 1 - 2 * (a * a + b * b);
    }`));
if (fs.readFileSync('physics.mjs', 'utf8').split('turned').length !== 3) throw new Error('physics.js changed');
// (build 93) the water's holes: out of the main island's top and its underside
{
  let p = fs.readFileSync('physics.mjs', 'utf8');
  for (const [a, b] of [
    ['      return (m < 0 ? m : 0) + Math.sqrt(ma * ma + mb * mb) - p[2];', '      const d = (m < 0 ? m : 0) + Math.sqrt(ma * ma + mb * mb) - p[2];\n      return c.water ? Math.max(d, c.water.hollow(x, y, z)) : d;'],
    ['      else if (p[3] < 0) { if (dy > d) d = dy; }    // keep the lower half (bowl)\n', '      else if (p[3] < 0) { if (dy > d) d = dy; }    // keep the lower half (bowl)\n      if (c.water) d = Math.max(d, c.water.hollow(x, y, z));\n'],
  ]) {
    if (p.split(a).length !== 2) throw new Error('physics.js changed: ' + a);
    p = p.split(a).join(b);
  }
  fs.writeFileSync('physics.mjs', p);
}
{
  // (build 93: the bots' ways go round the pool; through the stream they can
  // swim, but that's slower)
  let p = fs.readFileSync(path.join(SRC, 'nav.js'), 'utf8').replace("./physics.js", "./physics.mjs");
  for (const [a, b] of [
    ['          const y = reg.y + BOT_R + 0.03;\n', '          const y = reg.y + BOT_R + 0.03;\n          if (this.water && ri === 0 && this.water.out(gx, gz) < 0.6) continue;\n'],
    ['            if (phys.segmentClear(near, a.x, a.y + 0.05, a.z, b.x, b.y + 0.05, b.z, BOT_R * 0.85)) {', '            if (!this.wet(a, b) && phys.segmentClear(near, a.x, a.y + 0.05, a.z, b.x, b.y + 0.05, b.z, BOT_R * 0.85)) {'],
    ["              a.edges.push({ from: i, to: j, jump: false, cost: dxz / 4.5 });", "              a.edges.push({ from: i, to: j, jump: false, cost: dxz / 4.5 + this.swim(a, b) });"],
    ['  addNode(x, y, z, r, kind, region) {', `  /** Does the way from a to b go over the pool? */
  wet(a, b) {
    if (!this.water || a.region !== 0) return false;
    for (let k = 0; k <= 12; k++) if (this.water.pool(a.x + ((b.x - a.x) * k) / 12, a.z + ((b.z - a.z) * k) / 12) < 0.45) return true;
    return false;
  }

  /** ...through the stream? That takes longer. */
  swim(a, b) {
    if (!this.water || a.region !== 0) return 0;
    for (let k = 0; k <= 12; k++) if (this.water.out(a.x + ((b.x - a.x) * k) / 12, a.z + ((b.z - a.z) * k) / 12) < 0) return 1.6;
    return 0;
  }

  addNode(x, y, z, r, kind, region) {`],
  ]) {
    if (p.split(a).length !== 2) throw new Error('nav.js changed: ' + a);
    p = p.split(a).join(b);
  }
  fs.writeFileSync('nav.mjs', p);
}

/** Writes down what's built (what, where, which corners and colliders). */
export function logger(ctx) {
  const out = [], stack = [];
  const now = () => [ctx.B.vcount.solid, ctx.B.vcount.glow, ctx.W.colliders.length];
  ctx.calls = out; ctx.stack = stack;
  ctx.log0 = (name, args) => {
    const e = { f: name, d: stack.length, solid: ctx.solid ? 1 : 0, pal: ctx.palName || '',
      a: [...args].slice(1).map((v) => (typeof v === 'function' ? null : v && v.isColor ? [v.r, v.g, v.b] : v && v.isVector3 ? v.toArray() : v)), at: now() };
    out.push(e); stack.push(e);
    return e;
  };
  ctx.log1 = (e) => {
    stack.pop();
    const n = now();
    e.s = [e.at[0], n[0] - e.at[0]]; e.g = [e.at[1], n[1] - e.at[1]]; e.c = [e.at[2], n[2] - e.at[2]];
    delete e.at;
  };
}
