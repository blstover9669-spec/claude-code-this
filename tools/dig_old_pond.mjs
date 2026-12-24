// (build 93) The old map's pond becomes a pool you can swim in: which
// triangles of its ground go, and the ground round the hole
// (quest/data/old_pool.json; level.gd digs with it when the old map loads).
//   node tools/dig_old_pond.mjs <the work dir of tools/map2/run.sh>
import fs from 'fs';
import path from 'path';
import { pathToFileURL } from 'url';

const DATA = path.join(path.dirname(new URL(import.meta.url).pathname), '../quest/data');
const { Water, dig, edge } = await import(pathToFileURL(path.join(process.argv[2], 'dig.mjs')).href);
export const POOL = [-14.6, 0.4, 0.65, 2.152, 0.1];
const h = JSON.parse(fs.readFileSync(path.join(DATA, 'meshes.json'))).find((m) => m.name === 'world_solid'), b = fs.readFileSync(path.join(DATA, 'meshes.bin'));
const f32 = (off) => new Float32Array(b.buffer.slice(b.byteOffset + off, b.byteOffset + off + h.n * 12));
const P = f32(h.off), C = f32(h.off + h.n * 24);
// the flat ground is the first thing in it
let n = 0; while ([1, 4, 7].every((k) => Math.abs(P[n * 9 + k]) < 1e-4)) n++;
const water = new Water(POOL), { gone, ring } = dig(P.slice(0, n * 9), water, edge(POOL));
const mid = (t) => [0, 2].map((k) => (P[t * 9 + k] + P[t * 9 + 3 + k] + P[t * 9 + 6 + k]) / 3);
const cols = ring.map((f) => {
  const x = (f[0][0] + f[1][0] + f[2][0]) / 3, z = (f[0][1] + f[1][1] + f[2][1]) / 3;
  const near = gone.map((t) => [Math.hypot(mid(t)[0] - x, mid(t)[1] - z), t]).sort((a, c) => a[0] - c[0])[0][1];
  return [0, 1, 2].map((k) => Math.round(C[near * 9 + k] * 1e4) / 1e4);
});
// (anything else lying in the way, over the hole and under the ground?)
let odd = 0; for (let t = n; t < h.n / 3; t++) { const y = [1, 4, 7].map((k) => P[t * 9 + k]); if (Math.max(...y) < 0.02 && Math.min(...y) > -2.2 && water.out(...mid(t)) < -0.1) odd++; }
fs.writeFileSync(path.join(DATA, 'old_pool.json'), JSON.stringify({ pool: POOL, gone, ring: ring.map((f) => f.flat().map((v) => Math.round(v * 1e5) / 1e5)), cols }));
console.log(`ground: ${n} triangles, ${gone.length} go, ${ring.length} new ones; ${odd} other things in the hole`);
