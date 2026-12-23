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
s += `\nexport { ${FNS.join(', ')}, vary, MQ, quatY, quatEuler, quatAlong, prep, discGeometry, Builder, lumpyFn, barkFn, latheGeo, triGeo, groundAt, perch, objBegin, objEnd, barkPaint, leafPaint, leafPaint2 };\n`;
fs.writeFileSync('world_x.mjs', s);
fs.writeFileSync('physics.mjs', fs.readFileSync(path.join(SRC, 'physics.js'), 'utf8')
  .replace("cloud:   { name: 'cloud',   slip: 0,    bounce: 0 },", "cloud:   { name: 'cloud',   slip: 0,    bounce: 0 },\n  slide:   { name: 'slide',   slip: 0.97, bounce: 0 },"));
fs.writeFileSync('nav.mjs', fs.readFileSync(path.join(SRC, 'nav.js'), 'utf8').replace("./physics.js", "./physics.mjs"));

/** Writes down what's built (what, where, which corners and colliders). */
export function logger(ctx) {
  const out = [], stack = [];
  const now = () => [ctx.B.vcount.solid, ctx.B.vcount.glow, ctx.W.colliders.length];
  ctx.calls = out;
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
