// (build 90) Where the lamps' light falls at night: a little 3D picture of the
// whole map (every cell half a meter wide), worked out here once, shadows and
// all, so that the game only has to look it up (real lights would cost a
// Quest far too much). Saved as the square root (more steps in the dark).
const AT = [-44, -1, -54], CELL = 0.5, N = [188, 36, 216], FULL = 2.0;
export function bakeLight(ctx, W) {
  const t0 = performance.now(), [nx, ny, nz] = N, sum = new Float32Array(nx * ny * nz * 3), used = new Uint8Array(nx * ny * nz);
  // the solid pieces near every meter (the thinnest ones cast no shadow)
  const big = W.colliders.filter((c) => c.tag !== 'hardcloud' && !(c.type === 2 && c.p[7] < 0.1) && !(c.type === 1 && Math.min(c.p[0], c.p[1], c.p[2]) + c.p[3] < 0.05));
  const grid = new Map(), key = (x, y, z) => ((x + 512) << 20) | ((y + 512) << 10) | (z + 512);
  for (const c of big) {
    const r = c.br + 1.0, lo = [c.cx - r, c.cy - r, c.cz - r].map(Math.floor), hi = [c.cx + r, c.cy + r, c.cz + r].map(Math.floor);
    for (let x = Math.max(lo[0], -46); x <= Math.min(hi[0], 51); x++) for (let y = Math.max(lo[1], -2); y <= Math.min(hi[1], 18); y++) for (let z = Math.max(lo[2], -56); z <= Math.min(hi[2], 55); z++) { const k = key(x, y, z); let l = grid.get(k); if (!l) grid.set(k, l = []); l.push(c); }
  }
  const none = [], dist = (x, y, z, skip) => { let l = grid.get(key(Math.floor(x), Math.floor(y), Math.floor(z))) || none; if (skip.size) l = l.filter((c) => !skip.has(c)); return Math.min(1, W.sdf(x, y, z, l)); };
  const inside = new Int8Array(nx * ny * nz).fill(-1), nothing = new Set();
  const isIn = (i, x, y, z) => { if (inside[i] < 0) inside[i] = dist(x, y, z, nothing) < 0.03 ? 1 : 0; return inside[i]; };
  let rays = 0;
  for (const [lx, ly, lz, r, g, b, S, R, own = 0.3, up = 1] of ctx.lights) {
    // (a lamp doesn't stand in its own light)
    const skip = new Set(big.filter((c) => c.br < 3 && Math.hypot(c.cx - lx, c.cy - ly, c.cz - lz) < own + 0.2 && c.br < Math.max(0.6, own * 3)));
    const lo = [lx, ly, lz].map((v, j) => Math.max(0, Math.floor((v - R - AT[j]) / CELL))), hi = [lx, ly, lz].map((v, j) => Math.min(N[j] - 1, Math.ceil((v + R - AT[j]) / CELL)));
    for (let k = lo[2]; k <= hi[2]; k++) for (let j = lo[1]; j <= hi[1]; j++) for (let i = lo[0]; i <= hi[0]; i++) {
      const x = AT[0] + (i + 0.5) * CELL, y = AT[1] + (j + 0.5) * CELL, z = AT[2] + (k + 0.5) * CELL, dx = x - lx, dy = y - ly, dz = z - lz, d = Math.hypot(dx, dy, dz);
      if (d > R) continue;
      const f = (S / (1 + (d / 1.45) ** 2)) * (1 - (d / R) ** 4) ** 2 * (1 - (1 - up) * Math.min(1, Math.max(0, dy / (d * 0.6)))), o = (k * ny + j) * nx + i;
      if (f < 0.004 || isIn(o, x, y, z)) continue;
      // from the cell to the lamp: soft shadows
      let v = 1, t = 0.12; rays++;
      const end = d - own;
      while (t < end && v > 0.02) {
        const h = dist(x - (dx * t) / d, y - (dy * t) / d, z - (dz * t) / d, skip);
        v = Math.min(v, 0.1 + (5 * h) / Math.min(t, 1.6)); if (h < 0.01) v = 0;
        t += Math.max(0.09, h * 0.9);
      }
      if (v <= 0.02) continue;
      const q = f * Math.min(1, v); sum[o * 3] += r * q; sum[o * 3 + 1] += g * q; sum[o * 3 + 2] += b * q; used[o] = 1;
    }
  }
  // a cell in a wall gets what's in front of it (or the wall's edge would be dark)
  for (let pass = 0; pass < 2; pass++) {
    const add = [];
    for (let k = 1; k < nz - 1; k++) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) {
      const o = (k * ny + j) * nx + i;
      if (used[o]) continue;
      let c = 0; const s = [0, 0, 0];
      for (const q of [o - 1, o + 1, o - nx, o + nx, o - nx * ny, o + nx * ny]) if (used[q]) { c++; for (let e = 0; e < 3; e++) s[e] += sum[q * 3 + e]; }
      if (!c) continue;
      if (isIn(o, AT[0] + (i + 0.5) * CELL, AT[1] + (j + 0.5) * CELL, AT[2] + (k + 0.5) * CELL)) add.push([o, s.map((v) => v / c)]);
    }
    for (const [o, s] of add) { used[o] = 1; for (let e = 0; e < 3; e++) sum[o * 3 + e] = s[e]; }
  }
  const data = new Uint8Array(nx * ny * nz * 4); let lit = 0, top = 0;
  for (let o = 0; o < nx * ny * nz; o++) {
    for (let e = 0; e < 3; e++) { top = Math.max(top, sum[o * 3 + e]); data[o * 4 + e] = Math.round(255 * Math.sqrt(Math.min(1, sum[o * 3 + e] / FULL))); }
    data[o * 4 + 3] = 255; if (used[o]) lit++;
  }
  // (dark all round, so nothing outside it is lit)
  for (let k = 0; k < nz; k++) for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) if (!i || !j || !k || i === nx - 1 || j === ny - 1 || k === nz - 1) { const o = ((k * ny + j) * nx + i) * 4; data[o] = data[o + 1] = data[o + 2] = 0; }
  console.log(`light: ${ctx.lights.length} lamps, ${lit} cells lit, brightest ${top.toFixed(2)}, ${(rays / 1000).toFixed(0)}k rays, ${((performance.now() - t0) / 1000).toFixed(1)} s`);
  return { at: AT, cell: CELL, n: N, data };
}
