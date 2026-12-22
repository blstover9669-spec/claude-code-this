// Replays the web version's map code and writes down every call it makes, so the
// real map can put each tree, rock and stone in the same spot.
import fs from 'fs';
let s = fs.readFileSync('/home/user/claude-code-this/src/world.js', 'utf8');
const fns = ['island','tree','deck','mushroom','boulder','crystalPiece','crystal','log','stump','shelfSteps','logPost','hill','pond','giantFlower','fairyRing','rimRocks','plaza','pathStones','flatStone','lookoutTower','stoneArch','lantern','tinyShroom','cloudPlatform','cloudDecor','branch','leafBlob','vine','hangingRoot','ladder','hardCloud','capsuleVisual'];
let hit = 0;
for (const f of fns) {
  const re = new RegExp(`function ${f}\\((ctx[^)]*(?:\\{\\})?[^)]*)\\) \\{`);
  s = s.replace(re, (m) => { hit++; return m + ` const __e = ctx.logBegin('${f}', arguments); try {`; });
}
// close the try of each instrumented function at its end (functions end with a line that is just "}")
const lines = s.split('\n'); let open = false;
for (let i = 0; i < lines.length; i++) {
  if (lines[i].includes("ctx.logBegin('")) { open = true; }
  if (open && lines[i] === '}') { lines[i] = '} finally { ctx.logEnd(__e); } }'; open = false; }
}
s = lines.join('\n');
s = s.replace("const ctx = { W, B,", "const ctx = { logBegin: globalThis.__lb, logEnd: globalThis.__le, W, B,");
s = s.replace("scene.add(tufts, flowers);", "globalThis.__spots = spots; scene.add(tufts, flowers);");
s = s.replace("return {\n    phys: W,", "globalThis.__ctx = ctx; return {\n    phys: W,");
fs.writeFileSync('world_i.mjs', s.replace("./physics.js", "./physics.mjs"));
fs.copyFileSync('physics.js', 'physics.mjs');
const out = []; const stack = [];
let B = null;
globalThis.__lb = function (name, args) {
  const ctx = args[0]; B = ctx.B;
  const e = { f: name, d: stack.length, solid: ctx.solid ? 1 : 0, a: [...args].slice(1).map((v) => typeof v === 'function' ? null : (v && v.isColor ? [v.r, v.g, v.b] : (v && v.isVector3 ? v.toArray() : v))), s0: ctx.B.vcount.solid, g0: ctx.B.vcount.glow, c0: ctx.W.colliders.length };
  out.push(e); stack.push(e); return e;
};
globalThis.__le = function (e) { stack.pop(); e.s = [e.s0, B.vcount.solid - e.s0]; e.g = [e.g0, B.vcount.glow - e.g0]; e.c = [e.c0, globalThis.__colN() - e.c0]; delete e.s0; delete e.g0; delete e.c0; };
let W = null; globalThis.__colN = () => 0;
const THREE = await import('three');
const { PhysWorld } = await import('./physics.mjs');
const origAdd = PhysWorld.prototype.add; 
const m = await import('./world_i.mjs');
const scene = new THREE.Scene();
let N = 0; const p0 = PhysWorld.prototype;
for (const k of ['addSphere','addBox','addCapsule','addCylinder','addEllipsoid']) if (p0[k]) { const o = p0[k]; p0[k] = function (...a) { const r = o.apply(this, a); N = this.colliders.length; return r; }; }
globalThis.__colN = () => N;
const w = m.buildWorld(scene);
fs.writeFileSync('recipe.json', JSON.stringify({ calls: out, spots: globalThis.__spots, bare: globalThis.__ctx.bare, hills: globalThis.__ctx.hills, regions: globalThis.__ctx.regions }));
console.log('instrumented', hit, 'calls', out.length, 'solid tris', globalThis.__ctx.B.vcount.solid / 3, 'colliders', globalThis.__ctx.W.colliders.length, 'spots', globalThis.__spots.length);
const cnt = {}; for (const e of out) cnt[e.f] = (cnt[e.f] || 0) + 1; console.log(cnt);
