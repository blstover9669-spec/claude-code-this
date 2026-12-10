// Builds the level: floating mushroom islands, trees, crystals and clouds.
// Every solid visual has a matching collider in the physics world, and spots
// where bots can stand are registered as nav "perches".
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { PhysWorld, MAT } from './physics.js';

// ---------------------------------------------------------------- helpers
function ihash(ix, iy, iz) {
  let h = (Math.imul(ix, 374761393) + Math.imul(iy, 668265263) + Math.imul(iz, 1440662683)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}
export function phash(x, y, z) {
  return ihash(Math.round(x * 97), Math.round(y * 97), Math.round(z * 97));
}
export function vnoise(x, y, z) {
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z);
  const fx = x - ix, fy = y - iy, fz = z - iz;
  const ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy), uz = fz * fz * (3 - 2 * fz);
  const a = ihash(ix, iy, iz), b = ihash(ix + 1, iy, iz), c = ihash(ix, iy + 1, iz), d = ihash(ix + 1, iy + 1, iz);
  const e = ihash(ix, iy, iz + 1), f = ihash(ix + 1, iy, iz + 1), g = ihash(ix, iy + 1, iz + 1), h = ihash(ix + 1, iy + 1, iz + 1);
  const x1 = a + (b - a) * ux, x2 = c + (d - c) * ux, x3 = e + (f - e) * ux, x4 = g + (h - g) * ux;
  const y1 = x1 + (x2 - x1) * uy, y2 = x3 + (x4 - x3) * uy;
  return y1 + (y2 - y1) * uz;
}
export function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const UP = new THREE.Vector3(0, 1, 0);
const col = (h) => new THREE.Color(h);
export const PAL = {
  grass1: col(0x8fd35f), grass2: col(0x5fb24c), grass3: col(0xc4e57a),
  dirt: col(0x9a6440), dirt2: col(0x6b4329),
  rock1: col(0xa59fc2), rock2: col(0x7a73a0), rock3: col(0x4f4575),
  bark: col(0x8f5c39), bark2: col(0x5c3a24),
  leaf1: col(0x5cc06b), leaf2: col(0x3a9656), leaf3: col(0xa8e070),
  stem: col(0xf6e9d3), stem2: col(0xd9c3a3), gill: col(0xf3d6ba),
  capTan: col(0xdb9158), capRed: col(0xea5a43), capViolet: col(0xa47ce4), capPink: col(0xff5fa8), spot: col(0xfff7f0),
  plank: col(0xcc9560), plank2: col(0x9a6638),
  crystal1: col(0x7fe9ff), crystal2: col(0xc29cff),
  lantern1: col(0xffd36e), lantern2: col(0x7ff0ff),
  // V2.0
  moss: col(0x6fae4a), stone1: col(0xd8cfc0), stone2: col(0xb3a894), rope: col(0xc9a46a),
  water1: col(0x7fd0f0), water2: col(0x3f8fc8), petalPink: col(0xff8fc8), flowerMid: col(0xffd23f),
  petalBlue: col(0x8fd0ff), petalWhite: col(0xfff4e0),
};
const tc = new THREE.Color();

function vary(out, x, y, z, amt) {
  const k = 1 + (phash(x * 1.7 + 3, y * 1.3, z * 1.9) - 0.5) * 2 * amt;
  out.r *= k; out.g *= k; out.b *= k;
}

function MQ(x, y, z, q, sx = 1, sy = 1, sz = 1) {
  return new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), q || new THREE.Quaternion(), new THREE.Vector3(sx, sy, sz));
}
function quatY(a) { return new THREE.Quaternion().setFromAxisAngle(UP, a); }
function quatEuler(x, y, z) { return new THREE.Quaternion().setFromEuler(new THREE.Euler(x, y, z)); }
function quatAlong(dx, dy, dz) { return new THREE.Quaternion().setFromUnitVectors(UP, new THREE.Vector3(dx, dy, dz).normalize()); }

function paintFaces(g, paint) {
  const pos = g.attributes.position.array;
  const n = pos.length / 3;
  const colors = new Float32Array(n * 3);
  for (let i = 0; i < n; i += 3) {
    const o = i * 3;
    const ax = pos[o], ay = pos[o + 1], az = pos[o + 2];
    const bx = pos[o + 3], by = pos[o + 4], bz = pos[o + 5];
    const cx = pos[o + 6], cy = pos[o + 7], cz = pos[o + 8];
    const ux = bx - ax, uy = by - ay, uz = bz - az, vx = cx - ax, vy = cy - ay, vz = cz - az;
    let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    const l = Math.sqrt(nx * nx + ny * ny + nz * nz) || 1;
    nx /= l; ny /= l; nz /= l;
    if (typeof paint === 'function') paint((ax + bx + cx) / 3, (ay + by + cy) / 3, (az + bz + cz) / 3, nx, ny, nz, tc);
    else tc.copy(paint);
    for (let k = 0; k < 3; k++) {
      colors[o + k * 3] = tc.r; colors[o + k * 3 + 1] = tc.g; colors[o + k * 3 + 2] = tc.b;
    }
  }
  g.setAttribute('color', new THREE.BufferAttribute(colors, 3));
}

function jitterRadial(g, cx, cy, cz, amp) {
  const pos = g.attributes.position.array;
  for (let i = 0; i < pos.length; i += 3) {
    const x = pos[i], y = pos[i + 1], z = pos[i + 2];
    const dx = x - cx, dy = y - cy, dz = z - cz;
    const l = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
    const k = (phash(x, y, z) - 0.5) * 2 * amp;
    pos[i] += (dx / l) * k; pos[i + 1] += (dy / l) * k; pos[i + 2] += (dz / l) * k;
  }
}

// Make a flat-shaded, vertex-coloured, world-space geometry ready for merging.
function prep(geo, matrix, paint, jitter = 0, jc = null, post = null) {
  const g = geo.index ? geo.toNonIndexed() : geo;
  for (const k of Object.keys(g.attributes)) if (k !== 'position') g.deleteAttribute(k);
  g.applyMatrix4(matrix);
  if (jitter > 0 && jc) jitterRadial(g, jc[0], jc[1], jc[2], jitter);
  if (post) post(g.attributes.position.array);
  g.computeVertexNormals();
  paintFaces(g, paint);
  return g;
}

// Disc with roughly even triangles (nicer per-face colouring than a fan).
function discGeometry(R, rings, segs, rng) {
  const verts = [0, 0, 0];
  const starts = [0], counts = [1];
  for (let r = 1; r <= rings; r++) {
    const rad = (R * r) / rings;
    const n = Math.max(6, Math.round((segs * r) / rings));
    starts.push(verts.length / 3); counts.push(n);
    for (let s = 0; s < n; s++) {
      const edge = r === rings;
      const ja = edge ? 0 : (rng() - 0.5) * ((Math.PI * 2) / n) * 0.45;
      const jr = edge ? 0 : (rng() - 0.5) * (R / rings) * 0.45;
      const a = (s / n) * Math.PI * 2 + ja;
      verts.push(Math.cos(a) * (rad + jr), 0, Math.sin(a) * (rad + jr));
    }
  }
  const idx = [];
  const tri = (a, b, c) => {
    // keep the face pointing up
    const ax = verts[a * 3], az = verts[a * 3 + 2], bx = verts[b * 3], bz = verts[b * 3 + 2], cx = verts[c * 3], cz = verts[c * 3 + 2];
    const y = (bz - az) * (cx - ax) - (bx - ax) * (cz - az);
    if (y >= 0) idx.push(a, b, c); else idx.push(a, c, b);
  };
  for (let r = 1; r <= rings; r++) {
    const is = starts[r - 1], ni = counts[r - 1], os = starts[r], no = counts[r];
    if (r === 1) { for (let s = 0; s < no; s++) tri(0, os + ((s + 1) % no), os + s); continue; }
    let a = 0, b = 0;
    while (a < ni || b < no) {
      const ta = (a + 1) / ni, tb = (b + 1) / no;
      if (b >= no || (a < ni && ta < tb)) { tri(is + (a % ni), os + (b % no), is + ((a + 1) % ni)); a++; }
      else { tri(is + (a % ni), os + (b % no), os + ((b + 1) % no)); b++; }
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(verts, 3));
  g.setIndex(idx);
  return g;
}

class Builder {
  constructor() { this.parts = { solid: [], glow: [], cloud: [], hardcloud: [], water: [] }; this.vcount = { solid: 0, glow: 0, cloud: 0, hardcloud: 0, water: 0 }; }
  add(kind, geo) { this.parts[kind].push(geo); this.vcount[kind] += geo.attributes.position.count; }
  finish(scene, mats) {
    for (const kind of Object.keys(this.parts)) {
      const list = this.parts[kind];
      if (!list.length) continue;
      const mesh = new THREE.Mesh(mergeGeometries(list, false), mats[kind]);
      mesh.matrixAutoUpdate = false;
      mesh.updateMatrix();
      mesh.name = 'world-' + kind;
      scene.add(mesh);
      for (const g of list) g.dispose();
    }
  }
}

// ------------------------------------------------------------- V2.0 helpers
// Smooth bumps: every vertex moves in or out from a centre by smooth noise (a
// pure function of where it is, so corners shared by two faces stay together).
// fade(x, y, z) scales it (0 keeps a vertex where it is).
function lumpyFn(cx, cy, cz, amp, freq, seed = 0, fade = null) {
  return (pos) => {
    for (let i = 0; i < pos.length; i += 3) {
      const x = pos[i], y = pos[i + 1], z = pos[i + 2];
      const dx = x - cx, dy = y - cy, dz = z - cz;
      const l = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
      let k = (vnoise(x * freq + seed, y * freq + 5.1, z * freq + 2.7) - 0.5) * 2 * amp;
      if (fade) k *= fade(x, y, z);
      pos[i] += (dx / l) * k; pos[i + 1] += (dy / l) * k; pos[i + 2] += (dz / l) * k;
    }
  };
}

// Bark: ridges running up a trunk that stands at (cx, cz).
function barkFn(cx, cz, amp) {
  return (pos) => {
    for (let i = 0; i < pos.length; i += 3) {
      const x = pos[i], y = pos[i + 1], z = pos[i + 2];
      const dx = x - cx, dz = z - cz;
      const l = Math.sqrt(dx * dx + dz * dz);
      if (l < 1e-4) continue;
      const ca = dx / l, sa = dz / l;
      const a = Math.atan2(sa, ca);
      const w = vnoise(ca * 1.6 + 3.3, y * 0.45, sa * 1.6 + 7.7);
      const k = 1 + amp * (0.7 * Math.sin(a * 7 + w * 5) + 0.3 * (vnoise(ca * 4 + 1, y * 1.8, sa * 4 + 2) * 2 - 1));
      pos[i] = cx + dx * k; pos[i + 2] = cz + dz * k;
    }
  };
}

// A surface turned round the up axis, bottom to top: prof = [[radius, height], ...]
function latheGeo(prof, segs) {
  return new THREE.LatheGeometry(prof.map(([r, h]) => new THREE.Vector2(Math.max(r, 0.002), h)), segs);
}

// Loose triangles (corners [x, y, z]); both = with their back faces too.
function triGeo(tris, both = false) {
  const p = [];
  for (const [a, b, c] of tris) {
    p.push(...a, ...b, ...c);
    if (both) p.push(...a, ...c, ...b);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3));
  return g;
}

// Ground height at (x, z): the island top there (or a hill on it), or null off the islands.
function groundAt(ctx, x, z) {
  let y = null;
  for (const r of ctx.regions) if (Math.hypot(x - r.cx, z - r.cz) < r.r) y = r.y;
  if (y === null) return null;
  for (const h of ctx.hills) {
    const u = (x - h.x) / h.rx, v = (z - h.z) / h.rz, q = 1 - u * u - v * v;
    if (q > 0) y = Math.max(y, h.y + h.ry * Math.sqrt(q));
  }
  return y;
}

// A flat, roundish stone lying on the ground (top at y), for paths and the plaza.
function flatStone(ctx, x, y, z, r, shade) {
  const n = 6, rot = ctx.rng() * Math.PI;
  const ring = [];
  for (let i = 0; i < n; i++) {
    const a = rot + (i / n) * Math.PI * 2 + (ctx.rng() - 0.5) * 0.5;
    const rr = r * (0.8 + ctx.rng() * 0.3);
    ring.push([x + Math.cos(a) * rr, z + Math.sin(a) * rr]);
  }
  const tris = [];
  const top = (p, k = 1) => [x + (p[0] - x) * k, y, z + (p[1] - z) * k];
  for (let i = 0; i < n; i++) {
    const p = ring[i], q = ring[(i + 1) % n];
    tris.push([[x, y + 0.01, z], top(q, 0.92), top(p, 0.92)]);
    tris.push([top(p, 0.92), top(q, 0.92), top(q)]);
    tris.push([top(p, 0.92), top(q), top(p)]);
    tris.push([top(p), top(q), [q[0], y - 0.07, q[1]]]);
    tris.push([top(p), [q[0], y - 0.07, q[1]], [p[0], y - 0.07, p[1]]]);
  }
  ctx.B.add('solid', prep(triGeo(tris), new THREE.Matrix4(), (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.stone1).lerp(PAL.stone2, vnoise(x * 3.1, 0.3, z * 3.1)).multiplyScalar(shade * (ny > 0.8 ? 1.0 : 0.78));
    vary(out, px, py, pz, 0.04);
  }));
}

// ------------------------------------------------------------- features
function perch(ctx, x, y, z, r) { if (ctx.solid) ctx.perches.push({ x, y, z, r }); }

// Object registry for the Quest app's broken ERROR world: which merged-mesh
// vertices and which colliders belong to each tree, mushroom, deck, boulder...
function objBegin(ctx, k, i) { return { k, i, s0: ctx.B.vcount.solid, c0: ctx.W.colliders.length }; }
function objEnd(ctx, o) {
  ctx.objs.push({ k: o.k, i: o.i, s: [o.s0, ctx.B.vcount.solid - o.s0], c: [o.c0, ctx.W.colliders.length - o.c0] });
}

function hangingRoot(ctx, x, y, z, len) {
  const seg = 4;
  let px = x, py = y, pz = z;
  for (let i = 0; i < seg; i++) {
    const t = (i + 1) / seg;
    const nx = x + Math.sin(t * 2.6 + x * 3) * 0.25 * t, ny = y - len * t, nz = z + Math.cos(t * 2.1 + z * 3) * 0.25 * t;
    const dx = nx - px, dy = ny - py, dz = nz - pz, l = Math.hypot(dx, dy, dz);
    const r0 = 0.16 * (1 - (i / seg) * 0.75), r1 = 0.16 * (1 - t * 0.75);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(r1, r0, l, 5, 1, true), MQ((px + nx) / 2, (py + ny) / 2, (pz + nz) / 2, quatAlong(dx, dy, dz)), (qx, qy, qz, nx2, ny2, nz2, out) => {
      out.copy(PAL.bark).lerp(PAL.bark2, t * 0.6); vary(out, qx, qy, qz, 0.06);
    }));
    px = nx; py = ny; pz = nz;
  }
}

function island(ctx, cx, topY, cz, R, depth, opts = {}) {
  const { B, W } = ctx;
  const slabH = 2.4;
  if (ctx.solid) {
    W.addCylinder(cx, topY - slabH / 2, cz, R, slabH / 2, MAT.grass, 0.18).tag = 'island';
    W.addEllipsoid(cx, topY - slabH + 0.5, cz, R * 0.96, depth, R * 0.96, MAT.stone, -1).tag = 'island';
    ctx.regions.push({ cx, cz, r: R, y: topY });
  }
  const segs = Math.max(20, Math.round(R * 3));
  const grass = (x, y, z, nx, ny, nz, out) => {
    const n = vnoise(x * 0.16, 3.1, z * 0.16), n2 = vnoise(x * 0.7 + 9, 1.7, z * 0.7);
    out.copy(PAL.grass2).lerp(PAL.grass1, n);
    if (n2 > 0.62) out.lerp(PAL.grass3, (n2 - 0.62) * 2.2);
    vary(out, x, y, z, 0.05);
  };
  B.add('solid', prep(discGeometry(R, Math.max(4, Math.round(R / 1.6)), segs, ctx.rng), MQ(cx, topY, cz), grass));
  // V2.0: the side shows the grass, then dark soil, then layers of rock
  B.add('solid', prep(new THREE.CylinderGeometry(R, R, slabH, segs, 3, true), MQ(cx, topY - slabH / 2, cz), (x, y, z, nx, ny, nz, out) => {
    const d = topY - y + (vnoise(x * 0.5, 2.2, z * 0.5) - 0.5) * 0.35;
    if (d < 0.3) { out.copy(PAL.grass2).multiplyScalar(0.78); vary(out, x, y, z, 0.05); return; }
    if (d < 0.8) { out.copy(PAL.dirt2).multiplyScalar(0.92); vary(out, x, y, z, 0.06); return; }
    const band = 0.5 + 0.5 * Math.sin(y * 5.0 + vnoise(x * 0.3, y * 0.5, z * 0.3) * 5.0);
    out.copy(PAL.rock2).lerp(PAL.rock1, band * 0.7).lerp(PAL.dirt, 0.2);
    vary(out, x, y, z, 0.07);
  }));
  // grass draping over the edge, with a ragged bottom
  B.add('solid', prep(new THREE.CylinderGeometry(R + 0.005, R + 0.15, 0.3, segs * 2, 1, true), MQ(cx, topY - 0.15, cz), (x, y, z, nx, ny, nz, out) => {
    out.copy(PAL.grass2).lerp(PAL.grass1, vnoise(x * 0.4, 1, z * 0.4) * 0.6).multiplyScalar(0.92);
    vary(out, x, y, z, 0.06);
  }, 0, null, (pos) => {
    for (let i = 0; i < pos.length; i += 3) if (pos[i + 1] < topY - 0.2) pos[i + 1] -= vnoise(pos[i] * 0.9, 0.5, pos[i + 2] * 0.9) * 0.28;
  }));
  const ucy = topY - slabH + 0.5;
  const under = new THREE.SphereGeometry(1, segs, Math.max(6, Math.round(depth / 1.4)), 0, Math.PI * 2, Math.PI / 2, Math.PI / 2);
  B.add('solid', prep(under, MQ(cx, ucy, cz, null, R * 0.96, depth, R * 0.96), (x, y, z, nx, ny, nz, out) => {
    const t = THREE.MathUtils.clamp((topY - y) / (depth + 2.5), 0, 1);
    const band = 0.5 + 0.5 * Math.sin(y * 1.3 + vnoise(x * 0.2, y * 0.3, z * 0.2) * 5.0);
    out.copy(PAL.dirt2).lerp(PAL.rock2, Math.min(1, t * 1.7)).lerp(PAL.rock3, t * t);
    out.lerp(PAL.rock1, band * 0.25 * (1 - t));
    vary(out, x, y, z, 0.08);
  }, Math.min(0.6, R * 0.03), [cx, ucy, cz]));
  // roots hanging out of the bottom (not under the Meadow: you dig there)
  if (!opts.meadow) {
    const nr = Math.round(R * (ctx.solid ? 1.1 : 0.5));
    for (let i = 0; i < nr; i++) {
      const a = ctx.rng() * Math.PI * 2, d = R * (0.5 + ctx.rng() * 0.4);
      const q = d / (R * 0.96), uy = ucy - depth * Math.sqrt(Math.max(0, 1 - q * q));
      hangingRoot(ctx, cx + Math.cos(a) * d, uy + 0.4, cz + Math.sin(a) * d, 1.2 + ctx.rng() * 2.8);
    }
  }
}

function barkPaint(cx, cz, gy) {
  return (x, y, z, nx, ny, nz, out) => {
    const a = Math.atan2(z - cz, x - cx);
    const s = vnoise(a * 2.5 + 7, y * 0.35, 0.5);
    out.copy(PAL.bark).lerp(PAL.bark2, s * 0.75);
    out.multiplyScalar(0.72 + 0.28 * THREE.MathUtils.clamp((y - gy) / 2.2, 0, 1));
    // moss creeping up from the ground on the shady side
    const m = vnoise(x * 1.3, y * 0.8, z * 1.3);
    if (y - gy < 1.4 && m > 0.55 && nz < 0.2) out.lerp(PAL.moss, (m - 0.55) * 2.2 * (1 - (y - gy) / 1.4));
    vary(out, x, y, z, 0.06);
  };
}
function leafPaint(x, y, z, nx, ny, nz, out) {
  const n = vnoise(x * 0.9, y * 0.9, z * 0.9);
  out.copy(PAL.leaf2).lerp(PAL.leaf1, n);
  if (ny > 0.4) out.lerp(PAL.leaf3, (ny - 0.4) * 0.7 * n);
  vary(out, x, y, z, 0.08);
}
// leaves darker underneath and sunlit on top
function leafPaint2(cy, ry) {
  return (x, y, z, nx, ny, nz, out) => {
    const n = vnoise(x * 0.9, y * 0.9, z * 0.9);
    out.copy(PAL.leaf2).lerp(PAL.leaf1, n);
    if (ny > 0.3) out.lerp(PAL.leaf3, (ny - 0.3) * 0.85 * n);
    const t = THREE.MathUtils.clamp(((y - cy) / ry) * 0.5 + 0.5, 0, 1);
    out.multiplyScalar(0.7 + 0.36 * t);
    vary(out, x, y, z, 0.07);
  };
}

function capsuleVisual(ctx, ax, ay, az, bx, by, bz, r, paint, radial = 9) {
  const dx = bx - ax, dy = by - ay, dz = bz - az;
  const len = Math.sqrt(dx * dx + dy * dy + dz * dz);
  const g = new THREE.CapsuleGeometry(r * 1.035, len, 3, radial);
  ctx.B.add('solid', prep(g, MQ((ax + bx) / 2, (ay + by) / 2, (az + bz) / 2, quatAlong(dx, dy, dz)), paint));
}

function branch(ctx, ax, ay, az, bx, by, bz, r, gy) {
  if (ctx.solid) ctx.W.addCapsule(ax, ay, az, bx, by, bz, r, MAT.wood);
  capsuleVisual(ctx, ax, ay, az, bx, by, bz, r, barkPaint(ax, az, gy), 7);
}

function leafBlob(ctx, x, y, z, rx, ry, rz, far = false) {
  if (ctx.solid) ctx.W.addEllipsoid(x, y, z, rx, ry, rz, MAT.leaf, 0);
  const g = new THREE.IcosahedronGeometry(1, far ? 1 : 2);
  const m = Math.min(rx, ry, rz);
  ctx.B.add('solid', prep(g, MQ(x, y, z, null, rx * 1.02, ry * 1.02, rz * 1.02), leafPaint2(y, ry), 0, null, lumpyFn(x, y, z, m * 0.07, 2.2 / m, x * 0.37)));
}

// A green strand hanging from a canopy, with a few leaves.
function vine(ctx, x, y, z, len) {
  const seg = 4;
  let px = x, py = y, pz = z;
  for (let i = 0; i < seg; i++) {
    const t = (i + 1) / seg;
    const nx = x + Math.sin(t * 3 + x) * 0.14 * t, ny = y - len * t, nz = z + Math.cos(t * 2.5 + z) * 0.14 * t;
    const dx = nx - px, dy = ny - py, dz = nz - pz, l = Math.hypot(dx, dy, dz);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.022, 0.03, l, 4, 1, true), MQ((px + nx) / 2, (py + ny) / 2, (pz + nz) / 2, quatAlong(dx, dy, dz)), PAL.leaf2));
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(0.1, 0), MQ(nx + 0.05, ny + 0.06, nz, quatY(t * 4 + x), 1.3, 0.45, 0.85), leafPaint));
    px = nx; py = ny; pz = nz;
  }
}

function tree(ctx, x, z, gy, h, trunkR, canopyR, opts = {}) {
  const { W, rng } = ctx;
  const far = !ctx.solid;
  const ob = objBegin(ctx, 'tree', [x, z, gy, h, trunkR, canopyR]);
  // V2.0: a trunk that flares at the foot and tapers up, with bark ridges;
  // three stacked colliders follow its shape
  const rB = trunkR * 1.12, rT = trunkR * 0.86;
  const yM = Math.min(1.5, h * 0.18), yT = h * 0.62;
  if (ctx.solid) {
    W.addCapsule(x, gy - 0.4, z, x, gy + yM, z, rB, MAT.wood);
    W.addCapsule(x, gy + yM, z, x, gy + yT, z, trunkR, MAT.wood);
    W.addCapsule(x, gy + yT, z, x, gy + h, z, rT, MAT.wood);
  }
  const prof = [[rB * 1.36, -0.4], [rB * 1.28, 0.02], [rB * 1.08, 0.4], [rB * 1.01, yM * 0.75], [trunkR * 1.02, yM + 0.4],
    [trunkR, (yM + yT) / 2], [rT * 1.03, yT + 0.3], [rT, h - 0.3], [rT * 0.9, h + 0.4]];
  ctx.B.add('solid', prep(latheGeo(prof, far ? 8 : 14), MQ(x, gy, z), barkPaint(x, z, gy), 0, null, far ? null : barkFn(x, z, 0.05)));
  // roots: thick where they leave the trunk, diving into the ground
  const roots = far ? 3 : 6;
  for (let i = 0; i < roots; i++) {
    const a = (i / roots) * Math.PI * 2 + rng() * 0.6;
    const ca = Math.cos(a), sa = Math.sin(a);
    const r0 = trunkR * 0.34;
    const mx = x + ca * (rB + 0.5), mz = z + sa * (rB + 0.5), my = gy + 0.2;
    branch(ctx, x + ca * rB * 0.5, gy + 0.8, z + sa * rB * 0.5, mx, my, mz, r0, gy);
    if (!far) branch(ctx, mx, my, mz, x + ca * (rB + 1.4), gy - 0.22, z + sa * (rB + 1.4), r0 * 0.62, gy);
  }
  // canopy: a big middle and a ring of puffs, darker underneath
  const cy = gy + h + canopyR * 0.22;
  leafBlob(ctx, x, cy, z, canopyR, canopyR * 0.62, canopyR, far);
  const ring = far ? 3 : 5;
  for (let i = 0; i < ring; i++) {
    const a = (i / ring) * Math.PI * 2 + rng() * 0.9;
    const rr = canopyR * (0.46 + rng() * 0.12);
    leafBlob(ctx, x + Math.cos(a) * canopyR * 0.74, cy - canopyR * 0.18 + rng() * 0.5, z + Math.sin(a) * canopyR * 0.74, rr, rr * 0.74, rr, far);
  }
  perch(ctx, x, cy + canopyR * 0.62, z, canopyR * 0.35);
  if (!far) {
    // vines hanging from under the canopy
    for (let i = 0; i < 6; i++) {
      const a = (i / 6) * Math.PI * 2 + rng() * 0.7;
      const d = canopyR * (0.5 + rng() * 0.3);
      const vy = cy - canopyR * 0.62 * Math.sqrt(Math.max(0, 1 - (d / canopyR) ** 2)) + 0.12;
      vine(ctx, x + Math.cos(a) * d, vy, z + Math.sin(a) * d, 1.2 + rng() * 2.0);
    }
  }
  // branches, each with a tuft of leaves past its tip
  for (const br of opts.branches || []) {
    const [a, y0, len, rise] = br;
    const ex = x + Math.cos(a) * (trunkR + len), ez = z + Math.sin(a) * (trunkR + len);
    branch(ctx, x, gy + y0, z, ex, gy + y0 + rise, ez, 0.28, gy);
    perch(ctx, ex - Math.cos(a) * 0.3, gy + y0 + rise + 0.28, ez - Math.sin(a) * 0.3, 0.25);
    const tx = ex + Math.cos(a) * 0.55, tz = ez + Math.sin(a) * 0.55, ty = gy + y0 + rise + 0.35;
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(tx, ty, tz, null, 0.62, 0.42, 0.62), leafPaint2(ty, 0.42), 0, null, lumpyFn(tx, ty, tz, 0.05, 3.0)));
  }
  objEnd(ctx, ob);
  if (opts.platform) deck(ctx, x, gy + opts.platform, z, opts.platformSize || 2.1, opts.platformSize || 2.1, opts.rot || 0, false, gy, { rails: true, ladder: true });
}

// A rope ladder hanging from (x, top, z) down to the ground at `floor`; it
// faces along `face` (unit, horizontal). Its rungs are solid to climb.
function ladder(ctx, x, top, z, face, floor) {
  const side = new THREE.Vector3(-face.z, 0, face.x);
  const n = Math.floor((top - floor - 0.25) / 0.38);
  for (const s of [-1, 1]) {
    const px = x + side.x * s * 0.24, pz = z + side.z * s * 0.24;
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.025, 0.025, top - floor + 0.1, 4, 1, true), MQ(px, (top + floor) / 2, pz), PAL.rope));
  }
  for (let i = 1; i <= n; i++) {
    const y = top - i * 0.38;
    const ax = x - side.x * 0.24, az = z - side.z * 0.24, bx = x + side.x * 0.24, bz = z + side.z * 0.24;
    if (ctx.solid) ctx.W.addCapsule(ax, y, az, bx, y, bz, 0.035, MAT.wood);
    capsuleVisual(ctx, ax, y, az, bx, y, bz, 0.035, PAL.plank, 5);
  }
}

// Wooden deck. y = top surface height.
function deck(ctx, x, y, z, hx, hz, rot, posts = true, postFloor = 0, opts = {}) {
  const q = quatY(rot);
  const ob = objBegin(ctx, 'deck', [x, y, z, hx, hz, rot, postFloor]);
  const th = 0.13;
  if (ctx.solid) ctx.W.addBox(x, y - th, z, hx, th, hz, q, MAT.wood, 0.03);
  const planks = Math.max(3, Math.round(hz / 0.25));
  const pw = (2 * hz) / planks;
  const ax = new THREE.Vector3(1, 0, 0).applyQuaternion(q), az = new THREE.Vector3(0, 0, 1).applyQuaternion(q);
  for (let i = 0; i < planks; i++) {
    const o = -hz + pw * (i + 0.5);
    const shadeK = 0.85 + ctx.rng() * 0.3;
    const g = new THREE.BoxGeometry(hx * 2, th * 2, pw * 0.94);
    ctx.B.add('solid', prep(g, MQ(x + az.x * o, y - th, z + az.z * o, q), (px, py, pz, nx, ny, nz, out) => {
      out.copy(PAL.plank).lerp(PAL.plank2, ny > 0.5 ? 0.0 : 0.5).multiplyScalar(shadeK);
      // wood grain along the plank
      out.multiplyScalar(0.94 + 0.08 * Math.sin((px * ax.x + pz * ax.z) * 9 + o * 7));
      vary(out, px, py, pz, 0.04);
    }));
  }
  // under-beams
  for (const s of [-1, 1]) {
    const o = s * (hx - 0.18);
    const g = new THREE.BoxGeometry(0.22, 0.2, hz * 2);
    ctx.B.add('solid', prep(g, MQ(x + ax.x * o, y - th * 2 - 0.1, z + ax.z * o, q), PAL.plank2));
  }
  if (posts) {
    for (const sx of [-1, 1]) for (const sz of [-1, 1]) {
      const px = x + ax.x * sx * (hx - 0.2) + az.x * sz * (hz - 0.2);
      const pz = z + ax.z * sx * (hx - 0.2) + az.z * sz * (hz - 0.2);
      const ph = y - th * 2 - postFloor;
      if (ctx.solid) ctx.W.addBox(px, postFloor + ph / 2, pz, 0.12, ph / 2, 0.12, q, MAT.wood, 0.02);
      ctx.B.add('solid', prep(new THREE.BoxGeometry(0.24, ph, 0.24), MQ(px, postFloor + ph / 2, pz, q), PAL.plank2));
    }
  }
  // V2.0: railings along two sides (the other two stay open to jump on and off)
  if (opts.rails) {
    for (const s of [-1, 1]) {
      const o = s * (hz - 0.06);
      const rcx = x + az.x * o, rcz = z + az.z * o;
      if (ctx.solid) ctx.W.addBox(rcx, y + 0.56, rcz, hx - 0.05, 0.045, 0.045, q, MAT.wood, 0.02);
      ctx.B.add('solid', prep(new THREE.BoxGeometry(hx * 2 - 0.1, 0.09, 0.09), MQ(rcx, y + 0.56, rcz, q), PAL.plank2));
      const nb = Math.max(3, Math.round(hx / 0.42));
      for (let i = 0; i <= nb; i++) {
        const u = -hx + 0.1 + ((2 * hx - 0.2) * i) / nb;
        const bx = rcx + ax.x * u, bz = rcz + ax.z * u;
        if (ctx.solid && (i === 0 || i === nb)) ctx.W.addBox(bx, y + 0.27, bz, 0.035, 0.27, 0.035, q, MAT.wood, 0.01);
        ctx.B.add('solid', prep(new THREE.BoxGeometry(0.07, 0.54, 0.07), MQ(bx, y + 0.27, bz, q), PAL.plank));
      }
    }
  }
  if (opts.ladder) ladder(ctx, x + ax.x * (hx + 0.04), y - 0.02, z + ax.z * (hx + 0.04), ax, postFloor);
  // perches on the deck
  const cxs = hx > 1.4 ? [-0.55, 0.55] : [0];
  const czs = hz > 1.4 ? [-0.55, 0.55] : [0];
  for (const sx of cxs) for (const sz of czs) {
    perch(ctx, x + ax.x * sx * hx + az.x * sz * hz, y, z + ax.z * sx * hx + az.z * sz * hz, Math.min(hx, hz) * 0.4);
  }
  objEnd(ctx, ob);
}

function mushroom(ctx, x, z, gy, stemH, capR, capH, kind, opts = {}) {
  const { W } = ctx;
  const far = !ctx.solid;
  const rng = ctx.rng;
  const stemR = opts.stemR || Math.max(0.2, capR * 0.19);
  const lx = opts.lean ? opts.lean[0] : 0, lz = opts.lean ? opts.lean[1] : 0;
  const tx = x + lx, tz = z + lz;
  const capY = gy + stemH;
  const bouncy = kind === 'bouncy';
  const ob = objBegin(ctx, 'mushroom', [x, z, gy, stemH, capR, capH, tx, tz, stemR]);
  if (ctx.solid) {
    W.addCapsule(x, gy - 0.3, z, tx, capY - 0.05, tz, stemR, MAT.cap);
    W.addEllipsoid(tx, capY, tz, capR, capH, capR, bouncy ? MAT.shroom : MAT.cap, 1);
  }
  const stemPaint = (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.stem).lerp(PAL.stem2, vnoise(px * 3, py * 1.2, pz * 3) * 0.6);
    out.multiplyScalar(0.75 + 0.25 * THREE.MathUtils.clamp((py - gy) / Math.max(1, stemH), 0, 1));
    vary(out, px, py, pz, 0.04);
  };
  if (lx || lz) {
    const dx = tx - x, dy = capY + 0.3 - gy, dz = tz - z;
    const len = Math.sqrt(dx * dx + dy * dy + dz * dz);
    const stem = new THREE.CylinderGeometry(stemR * 1.03, stemR * 1.14, len, 10, Math.max(1, Math.round(len / 1.5)));
    ctx.B.add('solid', prep(stem, MQ((x + tx) / 2, (gy - 0.3 + capY) / 2, (z + tz) / 2, quatAlong(dx, dy, dz)), stemPaint));
  } else {
    // V2.0: a stem that swells at the foot and narrows a little to the cap
    const prof = [[stemR * 1.22, -0.3], [stemR * 1.18, 0.05], [stemR * 1.05, Math.min(0.5, stemH * 0.3)], [stemR, stemH * 0.4], [stemR * 0.97, stemH * 0.8], [stemR * 0.95, stemH + 0.05]];
    ctx.B.add('solid', prep(latheGeo(prof, far ? 8 : 12), MQ(x, gy, z), stemPaint));
  }
  // a skirt round tall stems: a ledge to catch hold of
  if (!far && !opts.noSkirt && stemH >= 2.5 && !(lx || lz)) {
    const sy = gy + stemH * 0.58;
    if (ctx.solid) W.addCylinder(x, sy - 0.04, z, stemR + 0.2, 0.05, MAT.cap, 0.04);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(stemR * 1.0, stemR + 0.24, 0.26, 14, 1, true), MQ(x, sy - 0.13, z), (px, py, pz, nx, ny, nz, out) => {
      out.copy(PAL.stem).multiplyScalar(0.9 + 0.1 * ny); vary(out, px, py, pz, 0.04);
    }, 0, null, (pos) => {
      for (let i = 0; i < pos.length; i += 3) if (pos[i + 1] < sy - 0.2) pos[i + 1] -= Math.max(0, Math.sin(Math.atan2(pos[i + 2] - z, pos[i] - x) * 7)) * 0.07;
    }));
  }
  // cap
  const base = { bouncy: PAL.capPink, tan: PAL.capTan, red: PAL.capRed, violet: PAL.capViolet }[kind] || PAL.capTan;
  const spots = bouncy || kind === 'red';
  const segs = capR > 3 ? 30 : 20;
  const dome = new THREE.SphereGeometry(1, segs, Math.round(segs / 3), 0, Math.PI * 2, 0, Math.PI / 2);
  ctx.B.add('solid', prep(dome, MQ(tx, capY, tz, null, capR * 1.012, capH * 1.012, capR * 1.012), (px, py, pz, nx, ny, nz, out) => {
    out.copy(base).multiplyScalar(0.78 + 0.26 * THREE.MathUtils.clamp(ny, 0, 1));
    if (!spots) {
      // soft speckles on the plain caps
      const s = vnoise(px * 2.6 + 3, py * 2.6, pz * 2.6);
      if (s > 0.72) out.lerp(PAL.spot, 0.35);
    }
    vary(out, px, py, pz, 0.05);
  }));
  if (!far) {
    // a rolled rim round the edge
    const rimR = Math.min(0.16, capH * 0.2);
    const rim = new THREE.TorusGeometry(capR - rimR * 0.6, rimR, 5, segs);
    ctx.B.add('solid', prep(rim, MQ(tx, capY + rimR * 0.25, tz, quatEuler(Math.PI / 2, 0, 0)), (px, py, pz, nx, ny, nz, out) => {
      out.copy(base).multiplyScalar(ny > 0 ? 0.92 : 0.7); vary(out, px, py, pz, 0.04);
    }));
    // raised round spots
    if (spots) {
      const ns = Math.round(5 + capR * capR * 2.4);
      for (let i = 0; i < ns; i++) {
        const th = rng() * Math.PI * 2, ph = Math.acos(0.3 + 0.7 * rng());
        const sx = Math.sin(ph) * Math.cos(th), sy = Math.cos(ph), sz = Math.sin(ph) * Math.sin(th);
        const n = new THREE.Vector3(sx / capR, sy / capH, sz / capR).normalize();
        const sr = (0.1 + rng() * 0.14) * Math.min(1.8, 0.45 + capR * 0.32);
        ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, sr > 0.22 ? 1 : 0), MQ(tx + sx * capR * 1.01, capY + sy * capH * 1.01, tz + sz * capR * 1.01, quatAlong(n.x, n.y, n.z), sr, sr * 0.22, sr), (px, py, pz, nx, ny, nz, out) => {
          out.copy(PAL.spot).multiplyScalar(0.92 + 0.08 * ny);
        }));
      }
    }
  }
  // underneath: gills running out from the stem
  const under = new THREE.CircleGeometry(capR * 1.01, segs);
  ctx.B.add('solid', prep(under, MQ(tx, capY - 0.002, tz, quatEuler(Math.PI / 2, 0, 0)), (px, py, pz, nx, ny, nz, out) => {
    const a = Math.atan2(pz - tz, px - tx);
    out.copy(PAL.gill).multiplyScalar(0.72 + 0.12 * Math.sin(a * segs));
  }));
  if (!far) {
    const nf = capR > 3 ? 44 : 26, gd = Math.min(0.16, capH * 0.2);
    const tris = [];
    for (let i = 0; i < nf; i++) {
      const a = (i / nf) * Math.PI * 2, ca = Math.cos(a), sa = Math.sin(a);
      const r0 = stemR * 1.05, r1 = capR * 0.95, y0 = capY - 0.01;
      const A = [tx + ca * r0, y0, tz + sa * r0], B2 = [tx + ca * r1, y0, tz + sa * r1];
      const C = [tx + ca * (r1 * 0.85), y0 - gd, tz + sa * (r1 * 0.85)], D = [tx + ca * (r0 + (r1 - r0) * 0.25), y0 - gd * 0.9, tz + sa * (r0 + (r1 - r0) * 0.25)];
      tris.push([A, B2, C], [A, C, D]);
    }
    ctx.B.add('solid', prep(triGeo(tris, true), new THREE.Matrix4(), (px, py, pz, nx, ny, nz, out) => {
      out.copy(PAL.gill).multiplyScalar(0.62 + 0.25 * THREE.MathUtils.clamp((py - capY) / 0.16 + 1, 0, 1));
    }));
  }
  perch(ctx, tx, capY + capH, tz, capR * 0.45);
  objEnd(ctx, ob);
  return { x: tx, y: capY, z: tz };
}

function boulder(ctx, x, y, z, rx, ry, rz, opts = {}) {
  const ob = objBegin(ctx, 'boulder', [x, y, z, rx, ry, rz]);
  if (ctx.solid) ctx.W.addEllipsoid(x, y, z, rx, ry, rz, MAT.stone, 0);
  const small = Math.max(rx, ry, rz) < 0.4;
  const g = new THREE.IcosahedronGeometry(1, small ? 1 : 2);
  const moss = opts.moss !== false;
  const m = Math.min(rx, ry, rz);
  ctx.B.add('solid', prep(g, MQ(x, y, z, null, rx * 1.04, ry * 1.04, rz * 1.04), (px, py, pz, nx, ny, nz, out) => {
    const band = 0.5 + 0.5 * Math.sin(py * 6 + vnoise(px, py, pz) * 3);
    out.copy(PAL.rock1).lerp(PAL.rock2, vnoise(px * 1.3, py * 1.3, pz * 1.3) * 0.8 + band * 0.2);
    out.multiplyScalar(0.8 + 0.2 * THREE.MathUtils.clamp(ny + 0.5, 0, 1));
    const mo = vnoise(px * 1.7 + 4, py * 1.7, pz * 1.7);
    if (moss && ny > 0.45 + (mo - 0.5) * 0.5) out.lerp(PAL.moss, 0.82);
    vary(out, px, py, pz, 0.06);
  }, 0, null, lumpyFn(x, y, z, m * 0.075, 1.9 / m, z * 0.21)));
  if (Math.min(rx, rz) > 0.8 && opts.perch !== false) perch(ctx, x, y + ry, z, Math.min(rx, rz) * 0.4);
  objEnd(ctx, ob);
  // pebbles round its foot (on the ground only)
  if (ctx.solid && !small && opts.pebbles !== false) {
    const gy = groundAt(ctx, x, z);
    if (gy !== null && y - ry < gy + 0.1) {
      const n = 3 + Math.floor(ctx.rng() * 3);
      for (let i = 0; i < n; i++) {
        const a = ctx.rng() * Math.PI * 2, d = Math.max(rx, rz) * (1.0 + ctx.rng() * 0.45);
        const pr = 0.08 + ctx.rng() * 0.12;
        const px = x + Math.cos(a) * d, pz = z + Math.sin(a) * d;
        ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 0), MQ(px, gy + pr * 0.25, pz, quatY(a), pr * 1.2, pr * 0.6, pr), (qx, qy, qz, nx, ny, nz, out) => {
          out.copy(PAL.rock1).lerp(PAL.rock2, ctx.rng() * 0.6).multiplyScalar(0.85 + 0.15 * ny);
        }));
      }
    }
  }
}

function crystalPiece(ctx, x, y, z, h, w, rx, ry, rz, tint) {
  const q = quatEuler(rx, ry, rz);
  const axis = new THREE.Vector3(0, 1, 0).applyQuaternion(q);
  const cx = x + axis.x * h / 2, cy = y + axis.y * h / 2, cz = z + axis.z * h / 2;
  if (ctx.solid) ctx.W.addBox(cx, cy, cz, w, h / 2, w, q, MAT.crystal, 0.02);
  const base = tint === 1 ? PAL.crystal2 : PAL.crystal1;
  const paint = (px, py, pz, nx, ny, nz, out) => {
    out.copy(base).multiplyScalar(0.75 + 0.35 * Math.abs(nx * 0.6 + nz * 0.8));
  };
  ctx.B.add('glow', prep(new THREE.BoxGeometry(w * 2, h, w * 2), MQ(cx, cy, cz, q), paint));
  const tip = new THREE.ConeGeometry(w * Math.SQRT2, w * 2.4, 4);
  tip.rotateY(Math.PI / 4);
  tip.translate(0, h / 2 + w * 1.2, 0);
  ctx.B.add('glow', prep(tip, MQ(cx, cy, cz, q), paint));
}

// A crystal, with (V2.0) two small ones growing at its foot.
function crystal(ctx, x, y, z, h, w, rx, ry, rz, tint, opts = {}) {
  crystalPiece(ctx, x, y, z, h, w, rx, ry, rz, tint);
  if (ctx.solid && opts.cluster !== false) {
    for (let i = 0; i < 2; i++) {
      const a = ctx.rng() * Math.PI * 2, d = w * 2.3 + 0.12;
      crystalPiece(ctx, x + Math.cos(a) * d, y, z + Math.sin(a) * d, h * (0.2 + ctx.rng() * 0.16), w * 0.45,
        Math.sin(a) * 0.45, ry + a, -Math.cos(a) * 0.45, 1 - tint);
    }
  }
}

function log(ctx, ax, ay, az, bx, by, bz, r, perches = 0) {
  if (ctx.solid) ctx.W.addCapsule(ax, ay, az, bx, by, bz, r, MAT.wood);
  const dir = new THREE.Vector3(bx - ax, by - ay, bz - az);
  const len = dir.length();
  dir.normalize();
  const bark = barkPaint(ax, az, Math.min(ay, by) - 3);
  capsuleVisual(ctx, ax, ay, az, bx, by, bz, r, (px, py, pz, nx, ny, nz, out) => {
    // tree rings on the ends, moss along the top
    const t = (px - ax) * dir.x + (py - ay) * dir.y + (pz - az) * dir.z;
    if (t < -r * 0.35 || t > len + r * 0.35) {
      const e = t < 0 ? 0 : len;
      const d = Math.hypot(px - (ax + dir.x * e), py - (ay + dir.y * e), pz - (az + dir.z * e));
      out.copy(PAL.plank).multiplyScalar(0.8 + 0.2 * Math.sin(d * 18));
      return;
    }
    bark(px, py, pz, nx, ny, nz, out);
    if (ny > 0.55 && vnoise(px * 1.4, py, pz * 1.4) > 0.45) out.lerp(PAL.moss, 0.7);
  }, 10);
  // a few little mushrooms growing on it
  if (ctx.solid) {
    const n = 1 + Math.floor(len / 3);
    for (let i = 0; i < n; i++) {
      const t = 0.2 + ctx.rng() * 0.6;
      const px = ax + (bx - ax) * t, py = ay + (by - ay) * t + r * 0.92, pz = az + (bz - az) * t;
      tinyShroom(ctx, px + (ctx.rng() - 0.5) * r * 0.6, py, pz + (ctx.rng() - 0.5) * r * 0.6, 0.6 + ctx.rng() * 0.5, ctx.rng() < 0.5 ? PAL.capRed : PAL.capTan, false);
    }
  }
  for (let i = 0; i < perches; i++) {
    const t = (i + 1) / (perches + 1);
    perch(ctx, ax + (bx - ax) * t, ay + (by - ay) * t + r, az + (bz - az) * t, 0.3);
  }
}

// A little mushroom (look only): s = size (1 = 30 cm tall); glow = its cap glows.
function tinyShroom(ctx, x, y, z, s, color, glow) {
  const h = 0.22 * s, cr = 0.09 * s;
  ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.022 * s, 0.03 * s, h, 5, 1, true), MQ(x, y + h / 2, z), PAL.stem));
  const cap = new THREE.SphereGeometry(1, 7, 3, 0, Math.PI * 2, 0, Math.PI / 2);
  ctx.B.add(glow ? 'glow' : 'solid', prep(cap, MQ(x, y + h, z, null, cr, cr * 0.75, cr), (px, py, pz, nx, ny, nz, out) => {
    out.copy(color).multiplyScalar(0.8 + 0.25 * ny);
  }));
}

function cloudPlatform(ctx, x, y, z, r, ry) {
  if (ctx.solid) ctx.W.addEllipsoid(x, y, z, r, ry, r, MAT.cloud, 0);
  const add = (px, py, pz, sx, sy, sz) => {
    ctx.B.add('cloud', prep(new THREE.IcosahedronGeometry(1, 2), MQ(px, py, pz, null, sx, sy, sz), (a, b, c, nx, ny, nz, out) => {
      out.setRGB(1, 1, 1).multiplyScalar(0.88 + 0.12 * ny);
    }, Math.min(sx, sy) * 0.04, [px, py, pz]));
  };
  add(x, y, z, r * 1.015, ry * 1.015, r * 1.015);
  // V2.0: puffier, with more puffs round the bottom
  for (let i = 0; i < 7; i++) {
    const a = (i / 7) * Math.PI * 2 + ctx.rng();
    const s = r * (0.34 + ctx.rng() * 0.14);
    add(x + Math.cos(a) * r * 0.76, y - ry * 0.3 + ctx.rng() * ry * 0.3, z + Math.sin(a) * r * 0.76, s, s * 0.72, s);
  }
  perch(ctx, x, y + ry, z, r * 0.45);
}

// Quest app, HARD only: a cloud that's switched on with the difficulty (its
// collider is tagged and its mesh kept apart from the other clouds).
function hardCloud(ctx, x, y, z, r, ry) {
  ctx.W.addEllipsoid(x, y, z, r, ry, r, MAT.cloud, 0).tag = 'hardcloud';
  const add = (px, py, pz, sx, sy, sz) => {
    ctx.B.add('hardcloud', prep(new THREE.IcosahedronGeometry(1, 2), MQ(px, py, pz, null, sx, sy, sz), (a, b, c, nx, ny, nz, out) => {
      out.setRGB(1, 1, 1).multiplyScalar(0.9 + 0.1 * ny);
    }, Math.min(sx, sy) * 0.04, [px, py, pz]));
  };
  add(x, y, z, r * 1.015, ry * 1.015, r * 1.015);
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2 + ctx.rng();
    const s = r * (0.38 + ctx.rng() * 0.12);
    add(x + Math.cos(a) * r * 0.72, y - ry * 0.35, z + Math.sin(a) * r * 0.72, s, s * 0.7, s);
  }
  perch(ctx, x, y + ry, z, r * 0.45);
}

function cloudDecor(ctx, x, y, z, s) {
  const n = 4 + Math.floor(ctx.rng() * 3);
  for (let i = 0; i < n; i++) {
    const a = ctx.rng() * Math.PI * 2, d = ctx.rng() * s * 1.1;
    const r = s * (0.45 + ctx.rng() * 0.5);
    ctx.B.add('cloud', prep(new THREE.IcosahedronGeometry(1, 1), MQ(x + Math.cos(a) * d, y + ctx.rng() * s * 0.3, z + Math.sin(a) * d, null, r * 1.3, r * 0.75, r),
      (a1, b1, c1, nx, ny, nz, out) => out.setRGB(1, 1, 1).multiplyScalar(0.86 + 0.14 * ny)));
  }
}

function lantern(ctx, x, z, gy, s, tint) {
  const stemH = 0.35 * s;
  ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.035 * s, 0.05 * s, stemH, 5), MQ(x, gy + stemH / 2, z), PAL.stem));
  const cap = new THREE.SphereGeometry(0.16 * s, 8, 3, 0, Math.PI * 2, 0, Math.PI / 2);
  ctx.B.add('glow', prep(cap, MQ(x, gy + stemH, z, null, 1, 0.8, 1), tint ? PAL.lantern2 : PAL.lantern1));
}

function stump(ctx, x, z, gy, r, h) {
  if (ctx.solid) ctx.W.addCylinder(x, gy + h / 2 - 0.2, z, r, h / 2 + 0.2, MAT.wood, 0.12);
  ctx.B.add('solid', prep(new THREE.CylinderGeometry(r * 1.01, r * 1.08, h + 0.4, 16, 3, true), MQ(x, gy + h / 2 - 0.2, z), barkPaint(x, z, gy), 0, null, barkFn(x, z, 0.05)));
  const top = discGeometry(r, 4, 16, ctx.rng);
  ctx.B.add('solid', prep(top, MQ(x, gy + h, z), (px, py, pz, nx, ny, nz, out) => {
    const d = Math.sqrt((px - x) ** 2 + (pz - z) ** 2);
    out.copy(PAL.plank).multiplyScalar(0.8 + 0.2 * Math.sin(d * 7));
    if (d > r - 0.25) out.copy(PAL.bark2);
  }));
  // V2.0: roots, and a little mushroom on the side
  if (ctx.solid) {
    for (let i = 0; i < 4; i++) {
      const a = (i / 4) * Math.PI * 2 + ctx.rng() * 0.8;
      const ca = Math.cos(a), sa = Math.sin(a);
      capsuleVisual(ctx, x + ca * r * 0.7, gy + Math.min(0.5, h * 0.5), z + sa * r * 0.7, x + ca * (r + 0.55), gy - 0.1, z + sa * (r + 0.55), r * 0.2, barkPaint(x, z, gy), 6);
    }
    const a = ctx.rng() * Math.PI * 2;
    tinyShroom(ctx, x + Math.cos(a) * (r + 0.12), gy, z + Math.sin(a) * (r + 0.12), 1.1, PAL.capRed, false);
  }
  perch(ctx, x, gy + h, z, r * 0.5);
}

// Shelf fungi stepping up a stem at (cx, cz): steps = [[height, angle], ...],
// each `out` from the stem's middle, radius r. (Their object info says where
// the stem is, for the ERROR world to throw them down beside it.)
function shelfSteps(ctx, cx, cz, gy, out, r, steps) {
  for (const [h, a] of steps) {
    const sx = cx + Math.cos(a) * out, sz = cz + Math.sin(a) * out;
    const ob = objBegin(ctx, 'shelf', [sx, gy + h, sz, gy, cx, cz]);
    if (ctx.solid) ctx.W.addCylinder(sx, gy + h, sz, r, 0.09, MAT.cap, 0.06);
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(r, r * 0.9, 0.18, 14), MQ(sx, gy + h, sz), (px, py, pz, nx, ny, nz, out2) => {
      out2.copy(PAL.capTan).multiplyScalar(ny > 0.5 ? 1.0 : 0.75);
      // growth rings on top
      if (ny > 0.5) out2.multiplyScalar(0.9 + 0.1 * Math.sin(Math.hypot(px - sx, pz - sz) * 22));
      vary(out2, px, py, pz, 0.05);
    }));
    objEnd(ctx, ob);
    perch(ctx, sx + Math.cos(a) * 0.15, gy + h + 0.09, sz + Math.sin(a) * 0.15, 0.3);
  }
}

// ---------------------------------------------------------- V2.0 places
// The spawn plaza: a round floor of flat stones (look only: the ground's the same).
function plaza(ctx, cx, cz, gy, R) {
  ctx.bare.push([cx, cz, R + 0.3]);
  const cell = 0.66;
  for (let gx = -R; gx <= R; gx += cell) {
    for (let gz = -R; gz <= R; gz += cell * 0.87) {
      const ox = gx + ((Math.round(gz / (cell * 0.87)) & 1) ? cell / 2 : 0);
      const x = cx + ox + (ctx.rng() - 0.5) * 0.12, z = cz + gz + (ctx.rng() - 0.5) * 0.12;
      const d = Math.hypot(x - cx, z - cz);
      const edge = R - 0.35 + (vnoise(x * 0.8, 4.4, z * 0.8) - 0.5) * 0.9;
      if (d > edge) continue;
      flatStone(ctx, x, gy + 0.02, z, cell * 0.43, 0.9 + ctx.rng() * 0.18);
    }
  }
}

// Stepping stones along a line of points.
function pathStones(ctx, pts, gy) {
  for (let i = 0; i < pts.length - 1; i++) {
    const [ax, az] = pts[i], [bx, bz] = pts[i + 1];
    const len = Math.hypot(bx - ax, bz - az), n = Math.max(1, Math.round(len / 0.78));
    for (let k = 0; k < n; k++) {
      const t = (k + 0.5) / n;
      const side = (ctx.rng() - 0.5) * 0.35;
      const x = ax + (bx - ax) * t + (-(bz - az) / len) * side, z = az + (bz - az) * t + ((bx - ax) / len) * side;
      flatStone(ctx, x, gy + 0.02, z, 0.3 + ctx.rng() * 0.08, 0.92 + ctx.rng() * 0.12);
      ctx.bare.push([x, z, 0.42]);
    }
  }
}

function logPost(ctx, ax, ay, az, bx, by, bz, r) {
  if (ctx.solid) ctx.W.addCapsule(ax, ay, az, bx, by, bz, r, MAT.wood);
  capsuleVisual(ctx, ax, ay, az, bx, by, bz, r, barkPaint(ax, az, Math.min(ay, by)), 7);
}

// A wooden lookout tower: four log legs with cross braces to climb, a ladder,
// a railed lookout platform and a red mushroom-cap roof on top.
function lookoutTower(ctx, x, z, gy, rot) {
  const q = quatY(rot);
  const ax = new THREE.Vector3(1, 0, 0).applyQuaternion(q), az = new THREE.Vector3(0, 0, 1).applyQuaternion(q);
  const at = (u, v, y, k = 1) => [x + (ax.x * u + az.x * v) * k, y, z + (ax.z * u + az.z * v) * k];
  const H = 6.2, foot = 1.35, topH = 1.05;
  const legs = [[-1, -1], [1, -1], [1, 1], [-1, 1]];
  for (const [u, v] of legs) {
    const [bx, , bz] = at(u * foot, v * foot, 0), [tx, , tz] = at(u * topH, v * topH, 0);
    logPost(ctx, bx, gy - 0.2, bz, tx, gy + H + 1.9, tz, 0.15);
  }
  // braces: crossed on the two sides without the ladder, rings all round
  for (let i = 0; i < 4; i++) {
    const [u0, v0] = legs[i], [u1, v1] = legs[(i + 1) % 4];
    const k = (y) => foot + (topH - foot) * ((y - gy) / (H + 1.9));
    for (const ry of [gy + 2.2, gy + 4.4]) {
      const [p0x, , p0z] = at(u0 * k(ry), v0 * k(ry), 0), [p1x, , p1z] = at(u1 * k(ry), v1 * k(ry), 0);
      logPost(ctx, p0x, ry, p0z, p1x, ry, p1z, 0.07);
    }
    if (i === 1 || i === 3) {
      for (const [ya, yb] of [[gy + 0.2, gy + 2.2], [gy + 2.2, gy + 4.4], [gy + 4.4, gy + H - 0.2]]) {
        const [p0x, , p0z] = at(u0 * k(ya), v0 * k(ya), 0), [p1x, , p1z] = at(u1 * k(yb), v1 * k(yb), 0);
        logPost(ctx, p0x, ya, p0z, p1x, yb, p1z, 0.06);
        const [p2x, , p2z] = at(u1 * k(ya), v1 * k(ya), 0), [p3x, , p3z] = at(u0 * k(yb), v0 * k(yb), 0);
        logPost(ctx, p2x, ya, p2z, p3x, yb, p3z, 0.06);
      }
    }
  }
  // the platform, with railings on three sides; the ladder comes up the fourth
  const ph = 1.3;
  const th = 0.13;
  if (ctx.solid) ctx.W.addBox(x, gy + H - th, z, ph, th, ph, q, MAT.wood, 0.03);
  for (let i = 0; i < 6; i++) {
    const o = -ph + (2 * ph / 6) * (i + 0.5);
    const shadeK = 0.85 + ctx.rng() * 0.3;
    const [px, , pz] = at(0, o, 0);
    ctx.B.add('solid', prep(new THREE.BoxGeometry(ph * 2, th * 2, (2 * ph / 6) * 0.94), MQ(px, gy + H - th, pz, q), (qx, qy, qz, nx, ny, nz, out) => {
      out.copy(PAL.plank).lerp(PAL.plank2, ny > 0.5 ? 0 : 0.5).multiplyScalar(shadeK); vary(out, qx, qy, qz, 0.04);
    }));
  }
  const rails = [[0, -1, 1, 0], [1, 0, 0, 1], [0, 1, 1, 0]];
  for (const [u, v, du, dv] of rails) {
    const [rx, , rz] = at(u * (ph - 0.06), v * (ph - 0.06), 0);
    const len = ph - 0.05;
    const rq = (du !== 0) ? q : quatY(rot + Math.PI / 2);
    if (ctx.solid) ctx.W.addBox(rx, gy + H + 0.58, rz, len, 0.045, 0.045, rq, MAT.wood, 0.02);
    ctx.B.add('solid', prep(new THREE.BoxGeometry(len * 2, 0.09, 0.09), MQ(rx, gy + H + 0.58, rz, rq), PAL.plank2));
    for (let i = 0; i <= 5; i++) {
      const w = -len + (2 * len * i) / 5;
      const [bx, , bz] = at(u * (ph - 0.06) + du * w, v * (ph - 0.06) + dv * w, 0);
      if (ctx.solid && (i === 0 || i === 5)) ctx.W.addBox(bx, gy + H + 0.29, bz, 0.035, 0.29, 0.035, q, MAT.wood, 0.01);
      ctx.B.add('solid', prep(new THREE.BoxGeometry(0.07, 0.58, 0.07), MQ(bx, gy + H + 0.29, bz, q), PAL.plank));
    }
  }
  const [lx, , lz] = at(-(ph + 0.05), 0, 0);
  ladder(ctx, lx, gy + H - 0.02, lz, new THREE.Vector3(-ax.x, 0, -ax.z), gy);
  perch(ctx, x, gy + H, z, 0.6);
  // the roof: a red mushroom cap on the legs
  const roofY = gy + H + 1.95;
  if (ctx.solid) ctx.W.addEllipsoid(x, roofY, z, 1.95, 0.8, 1.95, MAT.cap, 1);
  const dome = new THREE.SphereGeometry(1, 20, 7, 0, Math.PI * 2, 0, Math.PI / 2);
  ctx.B.add('solid', prep(dome, MQ(x, roofY, z, null, 1.97, 0.81, 1.97), (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.capRed).multiplyScalar(0.78 + 0.26 * ny); vary(out, px, py, pz, 0.05);
  }));
  for (let i = 0; i < 9; i++) {
    const th2 = ctx.rng() * Math.PI * 2, ph2 = Math.acos(0.3 + 0.7 * ctx.rng());
    const sx = Math.sin(ph2) * Math.cos(th2), sy = Math.cos(ph2), sz = Math.sin(ph2) * Math.sin(th2);
    const n = new THREE.Vector3(sx / 1.95, sy / 0.8, sz / 1.95).normalize();
    const sr = 0.16 + ctx.rng() * 0.12;
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(x + sx * 1.97, roofY + sy * 0.81, z + sz * 1.97, quatAlong(n.x, n.y, n.z), sr, sr * 0.22, sr), PAL.spot));
  }
  ctx.B.add('solid', prep(new THREE.CircleGeometry(1.97, 20), MQ(x, roofY - 0.002, z, quatEuler(Math.PI / 2, 0, 0)), PAL.gill));
  perch(ctx, x, roofY + 0.8, z, 0.6);
}

// A natural stone arch between two feet `span` apart (along angle rot).
function stoneArch(ctx, x, z, gy, span, height, rot) {
  // (axis-aligned pieces: the arch runs along x or z)
  const dx = Math.cos(rot), dz = Math.sin(rot);
  const alongZ = Math.abs(dz) > Math.abs(dx);
  const n = 15;
  for (let i = 0; i <= n; i++) {
    const t = Math.PI * (i / n);
    const u = -Math.cos(t) * span / 2, h = Math.sin(t) * height;
    const tu = Math.sin(t) * span / 2, th = Math.cos(t) * height, tl = Math.hypot(tu, th);
    const px = x + dx * u, pz = z + dz * u;
    const r = 0.72 - Math.sin(t) * 0.12;
    const along = r + 0.42 * Math.abs(tu / tl), up = r + 0.42 * Math.abs(th / tl);
    const py = gy + h + (i === 0 || i === n ? 0.3 : 0);
    boulder(ctx, px, py, pz, alongZ ? r : along, up, alongZ ? along : r, { perch: false, pebbles: i === 0 || i === n });
  }
  // the feet: big rocks
  for (const s of [-1, 1]) boulder(ctx, x + dx * s * span / 2, gy + 0.35, z + dz * s * span / 2, 1.15, 0.95, 1.1, { perch: false });
  perch(ctx, x, gy + height + 0.62, z, 0.35);
}

// A grassy hill (its top half above the ground).
function hill(ctx, x, z, gy, rx, ry, rz) {
  ctx.hills.push({ x, z, y: gy, rx, ry, rz });
  if (ctx.solid) ctx.W.addEllipsoid(x, gy, z, rx, ry, rz, MAT.grass, 1).tag = 'hill';
  const dome = new THREE.SphereGeometry(1, 30, 9, 0, Math.PI * 2, 0, Math.PI / 2);
  ctx.B.add('solid', prep(dome, MQ(x, gy, z, null, rx, ry * 1.02, rz), (px, py, pz, nx, ny, nz, out) => {
    const n = vnoise(px * 0.16, 3.1, pz * 0.16), n2 = vnoise(px * 0.7 + 9, 1.7, pz * 0.7);
    out.copy(PAL.grass2).lerp(PAL.grass1, n);
    if (n2 > 0.6) out.lerp(PAL.grass3, (n2 - 0.6) * 2.2);
    out.multiplyScalar(0.9 + 0.12 * ny);
    vary(out, px, py, pz, 0.05);
  }, 0, null, lumpyFn(x, gy, z, 0.07, 0.6, 1.3, (px, py) => THREE.MathUtils.clamp((py - gy) / ry, 0, 1))));
  perch(ctx, x, gy + ry, z, Math.min(rx, rz) * 0.35);
}

// A pond: still water with a stone edge, lily pads and reeds.
function pond(ctx, x, z, gy, rx, rz) {
  ctx.bare.push([x, z, Math.max(rx, rz) * 1.15]);
  const g = discGeometry(1, 4, 28, ctx.rng);
  const wob = (px, pz) => 1 + (vnoise(px * 0.9, 7.7, pz * 0.9) - 0.5) * 0.25;
  ctx.B.add('water', prep(g, MQ(x, gy + 0.05, z, null, rx, 1, rz), (px, py, pz, nx, ny, nz, out) => {
    const d = Math.hypot((px - x) / rx, (pz - z) / rz);
    out.copy(PAL.water2).lerp(PAL.water1, THREE.MathUtils.clamp(d * 1.2, 0, 1));
  }, 0, null, (pos) => {
    for (let i = 0; i < pos.length; i += 3) {
      const k = wob(pos[i], pos[i + 2]);
      pos[i] = x + (pos[i] - x) * k; pos[i + 2] = z + (pos[i + 2] - z) * k;
    }
  }));
  // stones round the edge
  const ns = Math.round((rx + rz) * 4.2);
  for (let i = 0; i < ns; i++) {
    const a = (i / ns) * Math.PI * 2 + (ctx.rng() - 0.5) * 0.2;
    const k = wob(x + Math.cos(a) * rx, z + Math.sin(a) * rz) * 1.02;
    const sx = x + Math.cos(a) * rx * k, sz = z + Math.sin(a) * rz * k;
    const sr = 0.2 + ctx.rng() * 0.14;
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(sx, gy + 0.04, sz, quatY(a), sr * 1.3, sr * 0.55, sr), (px, py, pz, nx, ny, nz, out) => {
      out.copy(PAL.rock1).lerp(PAL.rock2, vnoise(px * 3, py * 3, pz * 3) * 0.7).multiplyScalar(0.85 + 0.15 * ny);
      if (ny > 0.7 && vnoise(px * 4, 1, pz * 4) > 0.55) out.lerp(PAL.moss, 0.7);
    }));
  }
  // lily pads (a slice cut out of each), some with a flower
  for (let i = 0; i < 7; i++) {
    const a = ctx.rng() * Math.PI * 2, d = Math.sqrt(ctx.rng()) * 0.72;
    const px = x + Math.cos(a) * rx * d, pz = z + Math.sin(a) * rz * d, pr = 0.28 + ctx.rng() * 0.16;
    const cut = ctx.rng() * Math.PI * 2;
    const pad = new THREE.CircleGeometry(pr, 10, cut + 0.5, Math.PI * 2 - 0.9);
    ctx.B.add('solid', prep(pad, MQ(px, gy + 0.07, pz, quatEuler(-Math.PI / 2, 0, 0)), (qx, qy, qz, nx, ny, nz, out) => {
      out.copy(PAL.leaf1).lerp(PAL.leaf2, vnoise(qx * 6, 1, qz * 6) * 0.6);
    }));
    if (i % 3 === 0) {
      for (let k = 0; k < 6; k++) {
        const pa = (k / 6) * Math.PI * 2;
        ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 0), MQ(px + Math.cos(pa) * 0.08, gy + 0.13, pz + Math.sin(pa) * 0.08, quatY(-pa), 0.1, 0.035, 0.05), PAL.petalPink));
      }
      ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(0.045, 0), MQ(px, gy + 0.16, pz), PAL.flowerMid));
    }
  }
  // reeds and cattails on one side
  for (let i = 0; i < 16; i++) {
    const a = 2.2 + (ctx.rng() - 0.5) * 1.8, k = 1.05 + ctx.rng() * 0.15;
    const px = x + Math.cos(a) * rx * k, pz = z + Math.sin(a) * rz * k, h = 0.7 + ctx.rng() * 0.6;
    const lean = (ctx.rng() - 0.5) * 0.25;
    ctx.B.add('solid', prep(new THREE.CylinderGeometry(0.012, 0.02, h, 3, 1, true), MQ(px, gy + h / 2, pz, quatEuler(lean, 0, lean * 0.6)), PAL.leaf2));
    if (i % 2 === 0) ctx.B.add('solid', prep(new THREE.CapsuleGeometry(0.035, 0.14, 2, 5), MQ(px + lean * h * 0.6, gy + h, pz - lean * h * 0.4), PAL.bark2));
  }
}

// A giant flower: a stem with two big leaves and a bouncy middle in a ring
// of petals you can stand on.
function giantFlower(ctx, x, z, gy, h, petal, rot) {
  const top = [x + Math.cos(rot) * 0.35, gy + h, z + Math.sin(rot) * 0.35];
  const mid = [x + Math.cos(rot) * 0.05, gy + h * 0.5, z + Math.sin(rot) * 0.05];
  for (const [a, b, r] of [[[x, gy - 0.2, z], mid, 0.13], [mid, top, 0.11]]) {
    if (ctx.solid) ctx.W.addCapsule(a[0], a[1], a[2], b[0], b[1], b[2], r, MAT.leaf);
    capsuleVisual(ctx, a[0], a[1], a[2], b[0], b[1], b[2], r, (px, py, pz, nx, ny, nz, out) => {
      out.copy(PAL.leaf2).lerp(PAL.leaf1, 0.3 + 0.3 * nx); vary(out, px, py, pz, 0.04);
    }, 7);
  }
  for (const s of [-1, 1]) {
    const la = rot + s * 1.7, ly = gy + h * (s > 0 ? 0.3 : 0.45);
    const lx = x + Math.cos(la) * 0.55, lz = z + Math.sin(la) * 0.55;
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(lx, ly, lz, quatEuler(0, -la, s * 0.45), 0.62, 0.05, 0.26), (px, py, pz, nx, ny, nz, out) => {
      out.copy(PAL.leaf1).multiplyScalar(0.8 + 0.25 * Math.abs(ny));
    }));
  }
  const [cx, cy, cz] = top;
  // petals: flat, tipped up a little, solid to stand on
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2 + rot;
    const px = cx + Math.cos(a) * 0.78, pz = cz + Math.sin(a) * 0.78, py = cy + 0.08;
    const pq = new THREE.Quaternion().setFromEuler(new THREE.Euler(0, -a, 0.22, 'YXZ'));
    if (ctx.solid) ctx.W.addEllipsoid(px, py, pz, 0.6, 0.07, 0.6, MAT.leaf, 0);
    ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 1), MQ(px, py, pz, pq, 0.62, 0.07, 0.34), (qx, qy, qz, nx, ny, nz, out) => {
      const d = Math.hypot(qx - cx, qz - cz);
      out.copy(petal).lerp(PAL.spot, THREE.MathUtils.clamp((d - 0.9) * 1.2, 0, 0.5)).multiplyScalar(0.82 + 0.2 * Math.abs(ny));
    }));
  }
  // the middle bounces you like a pink cap
  if (ctx.solid) ctx.W.addEllipsoid(cx, cy + 0.08, cz, 0.5, 0.2, 0.5, MAT.shroom, 0);
  ctx.B.add('solid', prep(new THREE.IcosahedronGeometry(1, 2), MQ(cx, cy + 0.08, cz, null, 0.5, 0.2, 0.5), (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.flowerMid).multiplyScalar(0.8 + 0.25 * ny);
    if (vnoise(px * 9, py * 9, pz * 9) > 0.62) out.multiplyScalar(0.75);
  }));
}

// A fairy ring: little glowing mushrooms in a circle.
function fairyRing(ctx, x, z, gy, r, n) {
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2 + (ctx.rng() - 0.5) * 0.25;
    const k = 1 + (ctx.rng() - 0.5) * 0.12;
    tinyShroom(ctx, x + Math.cos(a) * r * k, gy, z + Math.sin(a) * r * k, 0.9 + ctx.rng() * 0.8, ctx.rng() < 0.5 ? PAL.lantern1 : PAL.lantern2, true);
  }
}

// Rocks sticking out of an island's edge: ledges to climb back up by.
function rimRocks(ctx, cx, cz, topY, R, anglesDeg) {
  for (const deg of anglesDeg) {
    const a = (deg * Math.PI) / 180, ca = Math.cos(a), sa = Math.sin(a);
    boulder(ctx, cx + ca * (R - 0.35), topY - 0.25, cz + sa * (R - 0.35), 1.25, 0.95, 1.1, { pebbles: false });
    boulder(ctx, cx + ca * (R + 0.15), topY - 1.05, cz + sa * (R + 0.15), 0.55, 0.45, 0.6, { pebbles: false, perch: false });
  }
}

// --------------------------------------------------------------- the map
export function buildWorld(scene) {
  const W = new PhysWorld();
  const B = new Builder();
  const ctx = { W, B, rng: mulberry32(20261128), perches: [], regions: [], solid: true, objs: [], hills: [], bare: [] };

  // islands -------------------------------------------------------------
  island(ctx, 0, 0, 0, 24, 15, { meadow: true });        // Meadow (main)
  island(ctx, 40, 1.5, -6, 8.5, 8);    // Crystal Isle
  island(ctx, -31, 5, -25, 7.5, 7);    // Stump Isle

  // the Great Shroom in the middle, with a spiral of shelf fungi on its stem
  mushroom(ctx, 0, -3, 0, 7.0, 5.2, 2.3, 'tan', { stemR: 1.1, noSkirt: true });
  shelfSteps(ctx, 0, -3, 0, 1.75, 0.78, [[1.5, 0.5], [2.9, 2.3], [4.3, 4.1], [5.7, 5.9]]);
  // stepping shrooms spiralling up to the big cap
  mushroom(ctx, 6.6, 1.6, 0, 2.2, 1.6, 0.75, 'red');
  mushroom(ctx, 7.6, -4.0, 0, 4.2, 1.5, 0.7, 'violet');
  mushroom(ctx, 4.8, -8.6, 0, 6.0, 1.5, 0.7, 'red');

  // bouncy shrooms
  mushroom(ctx, -5.8, 5.2, 0, 0.8, 1.5, 0.65, 'bouncy');
  mushroom(ctx, -10.5, -2.5, 0, 1.3, 1.6, 0.7, 'bouncy');
  mushroom(ctx, 10.8, 5.8, 0, 1.0, 1.4, 0.6, 'bouncy');
  mushroom(ctx, 3.5, -16.5, 0, 1.1, 1.5, 0.65, 'bouncy');
  mushroom(ctx, 37.5, -1.5, 1.5, 0.9, 1.3, 0.6, 'bouncy');

  // trees with treehouse decks
  tree(ctx, -12.5, -11, 0, 11, 0.95, 4.2, { platform: 4.8, rot: 0.4, branches: [[0.6, 7.2, 3.2, 1.0], [3.6, 8.4, 2.6, 0.6]] });
  tree(ctx, 14, -11.5, 0, 10, 0.85, 3.8, { platform: 4.0, rot: -0.3, branches: [[2.4, 6.6, 3.0, 0.9]] });
  tree(ctx, -15.5, 8.5, 0, 9, 0.8, 3.6, { platform: 3.6, rot: 0.2, branches: [[-0.7, 6.0, 2.8, 0.7]] });
  tree(ctx, 16, 9.5, 0, 9.5, 0.85, 3.7, { platform: 4.2, rot: 0.9, branches: [[3.9, 6.4, 2.9, 0.8]] });
  // step boulders next to the trees
  boulder(ctx, -9.4, 0.55, -8.3, 1.3, 1.3, 1.2);
  boulder(ctx, 11.0, 0.5, -9.0, 1.2, 1.2, 1.1);
  boulder(ctx, -12.6, 0.5, 6.0, 1.2, 1.1, 1.2);
  boulder(ctx, 13.3, 0.6, 7.0, 1.2, 1.3, 1.2);

  // practice tower near spawn: a wooden block with hand holds
  const towerQ = quatY(0.35);
  W.addBox(6.2, 1.2, 12.2, 1.05, 1.2, 1.05, towerQ, MAT.wood, 0.04);
  B.add('solid', prep(new THREE.BoxGeometry(2.1, 2.4, 2.1, 3, 4, 3), MQ(6.2, 1.2, 12.2, towerQ), (px, py, pz, nx, ny, nz, out) => {
    out.copy(PAL.plank).lerp(PAL.plank2, ny > 0.5 ? 0 : 0.35 + 0.3 * Math.sin(py * 9));
    vary(out, px, py, pz, 0.05);
  }));
  perch(ctx, 6.2, 2.4, 12.2, 0.6);
  {
    const ax = new THREE.Vector3(1, 0, 0).applyQuaternion(towerQ), az = new THREE.Vector3(0, 0, 1).applyQuaternion(towerQ);
    const holds = [[-0.5, 0.5], [0.4, 0.9], [-0.2, 1.4], [0.5, 1.8], [-0.45, 2.1]];
    for (const face of [1, -1]) for (const [u, hy] of holds) {
      const hx = 6.2 + az.x * 1.05 * face + ax.x * u * face, hz = 12.2 + az.z * 1.05 * face + ax.z * u * face;
      boulder(ctx, hx, hy, hz, 0.14, 0.11, 0.14, { moss: false, perch: false });
    }
  }

  // stepping rocks to Crystal Isle
  boulder(ctx, 26.6, 0.2, -4.6, 1.3, 0.6, 1.3);
  boulder(ctx, 30.3, 0.75, -5.4, 1.1, 0.55, 1.1);
  // Crystal Isle
  crystal(ctx, 41, 1.3, -6.5, 6.5, 0.55, 0.05, 0.3, -0.04, 0);
  crystal(ctx, 42.4, 1.3, -4.8, 4.2, 0.42, 0.3, 0.8, 0.25, 1);
  crystal(ctx, 39.4, 1.3, -8.3, 3.6, 0.4, -0.35, 0.2, 0.2, 0);
  crystal(ctx, 43.2, 1.3, -8.4, 3.0, 0.36, -0.3, 1.2, -0.35, 1);
  crystal(ctx, 38.6, 1.3, -4.4, 2.4, 0.3, 0.35, 0.5, 0.1, 1);
  boulder(ctx, 44.5, 1.8, -2.5, 1.2, 1.0, 1.1);
  deck(ctx, 36.4, 2.9, -9.6, 1.3, 1.3, 0.5, true, 1.5);
  // crystal outcrop on the Meadow
  crystal(ctx, -19.5, -0.2, -1.5, 4.0, 0.45, 0.15, 0.4, 0.1, 1);
  crystal(ctx, -18.4, -0.2, 0.2, 2.6, 0.34, -0.2, 1.1, -0.3, 0);
  crystal(ctx, -20.4, -0.2, -3.2, 2.2, 0.3, 0.3, 0.2, 0.3, 0);

  // log ramp up to Stump Isle
  log(ctx, -16.0, 0.35, -15.4, -26.6, 5.35, -21.0, 0.6, 4);
  stump(ctx, -32.0, -26.2, 5, 2.8, 3.6);
  boulder(ctx, -28.4, 5.6, -28.8, 1.1, 1.1, 1.0);
  tree(ctx, -35.2, -22.4, 5, 7.5, 0.6, 2.8, {});
  deck(ctx, -28.6, 6.9, -21.6, 1.0, 1.0, 0.2, true, 5);

  // floating cloud platforms over the Meadow
  cloudPlatform(ctx, -3.5, 12.4, 3.2, 2.3, 0.75);
  cloudPlatform(ctx, 5.6, 13.6, 0.9, 2.0, 0.7);
  cloudPlatform(ctx, -7.2, 14.8, -5.6, 2.1, 0.7);
  cloudPlatform(ctx, 2.2, 16.4, -9.6, 1.8, 0.6);

  // scattered rocks and logs
  boulder(ctx, -6.8, 0.2, 13.6, 0.95, 0.75, 0.85);
  boulder(ctx, 9.6, 0.2, 15.4, 0.85, 0.65, 0.95);
  boulder(ctx, -18.2, 0.3, -9.4, 1.05, 0.95, 1.1);
  boulder(ctx, 19.2, 0.3, -2.2, 1.15, 1.0, 1.05);
  boulder(ctx, -2.2, 0.1, -19.2, 0.9, 0.6, 1.0);
  log(ctx, -4.2, 0.42, 21.0, 2.2, 0.42, 21.6, 0.42);
  log(ctx, 17.5, 0.38, -6.5, 20.5, 0.38, 1.0, 0.38);
  stump(ctx, -8.6, -15.8, 0, 1.0, 1.0);
  stump(ctx, 8.4, 19.5, 0, 0.9, 0.7);

  // V2.0: new places on the Meadow --------------------------------------
  // the spawn plaza, with stepping-stone paths out to the Great Shroom, the
  // lookout tower and the giant flowers
  plaza(ctx, 0.9, 15.6, 0, 5.4);
  pathStones(ctx, [[0.7, 10.0], [0.9, 6.8], [0.2, 3.0]], 0);
  pathStones(ctx, [[-4.4, 15.3], [-7.2, 15.6], [-9.6, 15.2]], 0);
  pathStones(ctx, [[6.2, 16.6], [8.6, 17.4], [10.6, 17.3]], 0);
  lookoutTower(ctx, -11.5, 15.0, 0, 0.35);
  stoneArch(ctx, 16.0, -1.8, 0, 6.2, 4.4, Math.PI / 2);
  hill(ctx, -3.0, -16.0, 0, 4.2, 1.35, 3.5);
  pond(ctx, -14.6, 0.4, 0, 3.0, 2.4);
  giantFlower(ctx, 12.2, 17.2, 0, 3.2, PAL.petalPink, 0.6);
  giantFlower(ctx, 14.4, 14.6, 0, 2.5, PAL.petalBlue, 2.2);
  giantFlower(ctx, 9.8, 19.6, 0, 1.9, PAL.petalWhite, 4.0);
  fairyRing(ctx, -5.2, -10.2, 0, 1.5, 11);
  rimRocks(ctx, 0, 0, 0, 24, [15, 58, 122, 148, -34, -58, -102, -154]);

  // more islands to explore (V6) ---------------------------------------
  // Sunset Isle, behind the spawn: stepping rocks, a treehouse, mushrooms
  island(ctx, 0, 2, 44, 10, 9);
  boulder(ctx, -1.5, 0.6, 27.5, 1.3, 0.7, 1.3);
  boulder(ctx, 1.2, 1.2, 31.0, 1.2, 0.7, 1.2);
  boulder(ctx, -0.8, 1.8, 34.4, 1.1, 0.6, 1.1);
  tree(ctx, 3.5, 47.5, 2, 10, 0.9, 4.0, { platform: 4.5, rot: 0.6, branches: [[2.0, 6.8, 2.8, 0.8]] });
  mushroom(ctx, -4.5, 41, 2, 3.2, 1.7, 0.8, 'violet');
  mushroom(ctx, 5.5, 39.5, 2, 0.9, 1.4, 0.6, 'bouncy');
  boulder(ctx, -6.2, 2.5, 48.5, 1.4, 1.2, 1.3);
  crystal(ctx, -2.2, 1.8, 51.5, 3.6, 0.42, 0.2, 0.4, -0.1, 0);
  stump(ctx, 7.5, 44.5, 2, 1.1, 1.2);

  // Spire Isle, up a log ramp: a giant red mushroom to escape the lava on
  island(ctx, 34, 6, 30, 7.5, 7);
  log(ctx, 18.5, 0.4, 15.5, 27.8, 6.3, 25.2, 0.6, 4);
  mushroom(ctx, 35.5, 31.5, 6, 8.0, 2.3, 1.0, 'red');
  // V2.0: shelf steps spiralling up the giant's stem
  shelfSteps(ctx, 35.5, 31.5, 6, 1.0, 0.6, [[1.3, 0.4], [2.5, 1.65], [3.6, 2.9], [5.7, 4.15], [6.9, 5.4]]);
  mushroom(ctx, 31.2, 33.8, 6, 3.4, 1.5, 0.7, 'tan');
  deck(ctx, 37.4, 9.6, 27.2, 1.2, 1.2, 0.3, true, 6);
  stump(ctx, 30.2, 27.8, 6, 1.2, 1.4);

  // Cloud Cliffs, up a staircase of clouds off the west edge of the Meadow
  island(ctx, -44, 9, 6, 7, 6);
  cloudPlatform(ctx, -28.5, 3.2, 4.5, 2.0, 0.6);
  cloudPlatform(ctx, -33.0, 5.4, 6.5, 1.9, 0.6);
  cloudPlatform(ctx, -36.8, 7.6, 5.2, 1.8, 0.6);
  tree(ctx, -46.5, 3.5, 9, 8, 0.7, 3.2, {});
  crystal(ctx, -42, 8.8, 9.5, 4.5, 0.45, 0.1, 0.5, 0.1, 1);
  boulder(ctx, -47.8, 9.6, 8.2, 1.2, 1.0, 1.1);
  mushroom(ctx, -41.2, 3.2, 9, 1.0, 1.4, 0.6, 'bouncy');

  // South Grove, past the bouncy shroom: stepping rocks, a big tree, crystals
  island(ctx, 6, 1, -45, 9, 8);
  boulder(ctx, 4.5, 0.2, -27.0, 1.3, 0.7, 1.3);
  boulder(ctx, 7.5, 0.6, -30.5, 1.2, 0.7, 1.2);
  boulder(ctx, 5.5, 1.0, -34.0, 1.2, 0.6, 1.2);
  tree(ctx, 9.5, -48.5, 1, 11, 0.95, 4.2, { platform: 5.0, rot: -0.5, branches: [[1.0, 7.5, 3.0, 0.9]] });
  mushroom(ctx, 1.2, -42, 1, 4.5, 1.6, 0.75, 'violet');
  mushroom(ctx, 11.8, -41, 1, 1.0, 1.4, 0.6, 'bouncy');
  crystal(ctx, 0.5, 0.8, -50.5, 4.2, 0.45, 0.15, 0.4, 0.1, 1);
  crystal(ctx, 2.0, 0.8, -52.0, 2.6, 0.32, -0.2, 1.1, -0.3, 0);

  const newLanterns = [[-3, 38, 2], [6, 49, 2], [32, 26, 6], [38, 33, 6], [-45, 3, 9], [-41, 8.5, 9], [3, -39, 1], [12, -47, 1]];
  for (const [lx, lz, gy] of newLanterns) {
    for (let i = 0; i < 3; i++) {
      lantern(ctx, lx + (ctx.rng() - 0.5) * 0.9, lz + (ctx.rng() - 0.5) * 0.9, gy, 0.7 + ctx.rng() * 0.8, ctx.rng() < 0.35);
    }
  }

  // lantern shrooms (decor)
  const lanterns = [[-1, 11], [2.5, 10.5], [-4.5, 9.5], [-10, 1.5], [9.5, 2], [-3, -12], [12, -4], [-14, -4], [3, -20], [-21, 5],
    [20, 6], [-7, 18], [7, 17], [15, -16], [-16, -16], [-27, -24], [-33, -29], [-29, -20], [42, -1], [36, -7], [45, -7], [39, -11]];
  for (const [lx, lz] of lanterns) {
    const gy = lx < -24 ? 5 : lx > 30 ? 1.5 : 0;
    for (let i = 0; i < 3; i++) {
      lantern(ctx, lx + (ctx.rng() - 0.5) * 0.9, lz + (ctx.rng() - 0.5) * 0.9, gy, 0.7 + ctx.rng() * 0.8, ctx.rng() < 0.35);
    }
  }

  // far-away scenery (visual only) -------------------------------------
  ctx.solid = false;
  const far = [[95, 6, -40, 12], [-90, 18, -70, 10], [-120, -6, 30, 14], [70, 24, 80, 8], [-40, 30, -120, 9], [130, -12, 30, 13], [10, -8, -130, 11], [-75, 2, 95, 9]];
  for (const [fx, fy, fz, fr] of far) {
    island(ctx, fx, fy, fz, fr, fr * 0.8);
    const n = Math.round(fr / 4);
    for (let i = 0; i < n; i++) {
      const a = ctx.rng() * Math.PI * 2, d = ctx.rng() * fr * 0.6;
      const tx = fx + Math.cos(a) * d, tz = fz + Math.sin(a) * d;
      if (ctx.rng() < 0.5) tree(ctx, tx, tz, fy, 6 + ctx.rng() * 5, 0.6, 2.6 + ctx.rng() * 1.5, {});
      else mushroom(ctx, tx, tz, fy, 2 + ctx.rng() * 5, 1.5 + ctx.rng() * 2.5, 0.8 + ctx.rng(), ['tan', 'red', 'violet', 'bouncy'][Math.floor(ctx.rng() * 4)]);
    }
  }
  for (let i = 0; i < 26; i++) {
    const a = ctx.rng() * Math.PI * 2, d = 35 + ctx.rng() * 120;
    const cx = Math.cos(a) * d, cy = -22 + ctx.rng() * 50 - (d < 60 ? 14 : 0), cz = Math.sin(a) * d, cs = 4 + ctx.rng() * 7;
    // keep the big decorative clouds out of the islands
    if (ctx.regions.some((r) => Math.hypot(cx - r.cx, cz - r.cz) < r.r + cs * 1.6 + 4 && Math.abs(cy - r.y) < cs * 1.6 + 10)) continue;
    cloudDecor(ctx, cx, cy, cz, cs);
  }
  ctx.solid = true;

  // HARD's sky stairs (Quest app only, so only built for its data export): a
  // spiral of clouds around Spire Isle's giant mushroom, up to ~33 m, above
  // where HARD's faster, longer lava ends. Own random numbers, so nothing else moves.
  if (typeof location !== 'undefined' && location.search.includes('hardclouds')) {
    const keepRng = ctx.rng;
    ctx.rng = mulberry32(4242);
    for (let i = 0; i < 8; i++) {
      const a = 0.6 + i * (70 * Math.PI / 180);
      hardCloud(ctx, 35.5 + Math.cos(a) * 3.8, 17.2 + i * 2.2, 31.5 + Math.sin(a) * 3.8, 1.9, 0.6);
    }
    ctx.rng = keepRng;
  }

  // materials & merged meshes ------------------------------------------
  const mats = {
    solid: new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true }),
    glow: new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true, emissive: 0x4a4a70 }),
    cloud: new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true, emissive: 0x6a5a78 }),
    water: new THREE.MeshLambertMaterial({ vertexColors: true, emissive: 0x1a3a5a }),
  };
  mats.hardcloud = mats.cloud;
  B.finish(scene, mats);

  // grass tufts and flowers (instanced, no collision)
  const solidNear = [];
  const clearOfProps = (x, y, z, r) => {
    W.gather(x, y, z, r + 0.5, solidNear);
    for (const c of solidNear) {
      if (c.tag === 'island' || c.tag === 'hill') continue;
      if (W.sdf(x, y, z, [c]) < r) return false;
    }
    return true;
  };
  const spots = [];
  for (const reg of ctx.regions) {
    const count = Math.round(reg.r * reg.r * 1.6);
    for (let i = 0; i < count; i++) {
      const a = ctx.rng() * Math.PI * 2, d = Math.sqrt(ctx.rng()) * (reg.r - 0.6);
      const x = reg.cx + Math.cos(a) * d, z = reg.cz + Math.sin(a) * d;
      // (none on the plaza, the paths or in the pond; on top of hills)
      if (ctx.bare.some(([bx, bz, br]) => Math.hypot(x - bx, z - bz) < br)) continue;
      const gy = groundAt(ctx, x, z) ?? reg.y;
      if (clearOfProps(x, gy + 0.1, z, 0.12)) spots.push([x, gy, z]);
    }
  }
  const tuftGeo = new THREE.ConeGeometry(0.06, 0.26, 3, 1);
  tuftGeo.translate(0, 0.12, 0);
  const tufts = new THREE.InstancedMesh(tuftGeo, new THREE.MeshLambertMaterial({ flatShading: true }), spots.length);
  const flowerGeo = new THREE.IcosahedronGeometry(0.055, 0);
  const flowerCount = Math.floor(spots.length / 5);
  const flowers = new THREE.InstancedMesh(flowerGeo, new THREE.MeshLambertMaterial({ flatShading: true, emissive: 0x332233 }), flowerCount);
  const m4 = new THREE.Matrix4(), q4 = new THREE.Quaternion(), s4 = new THREE.Vector3(), p4 = new THREE.Vector3(), e4 = new THREE.Euler();
  const flowerCols = [0xff7aa8, 0xffe066, 0xffffff, 0x9fd8ff, 0xffa36c, 0xd59bff].map((h) => new THREE.Color(h));
  let fi = 0;
  spots.forEach(([x, y, z], i) => {
    e4.set((ctx.rng() - 0.5) * 0.5, ctx.rng() * 6, (ctx.rng() - 0.5) * 0.5);
    q4.setFromEuler(e4);
    const s = 0.7 + ctx.rng() * 0.9;
    m4.compose(p4.set(x, y, z), q4, s4.set(s, s * (0.8 + ctx.rng() * 0.6), s));
    tufts.setMatrixAt(i, m4);
    tc.copy(PAL.grass2).lerp(PAL.grass3, ctx.rng() * 0.8).multiplyScalar(0.85 + ctx.rng() * 0.25);
    tufts.setColorAt(i, tc);
    if (i % 5 === 0 && fi < flowerCount) {
      m4.compose(p4.set(x + 0.05, y + 0.14 + ctx.rng() * 0.08, z), q4, s4.set(1, 0.7, 1));
      flowers.setMatrixAt(fi, m4);
      flowers.setColorAt(fi, flowerCols[Math.floor(ctx.rng() * flowerCols.length)]);
      fi++;
    }
  });
  scene.add(tufts, flowers);

  // sky ----------------------------------------------------------------
  const sunDir = new THREE.Vector3(-0.62, 0.42, 0.66).normalize();
  const sky = new THREE.Mesh(
    new THREE.SphereGeometry(420, 32, 16),
    new THREE.ShaderMaterial({
      side: THREE.BackSide, depthWrite: false, fog: false,
      uniforms: {
        top: { value: new THREE.Color(0x4f86e8) },
        horizon: { value: new THREE.Color(0xffc8a2) },
        bottom: { value: new THREE.Color(0xd99bc6) },
        sunDir: { value: sunDir },
        sunColor: { value: new THREE.Color(0xfff0c8) },
      },
      vertexShader: 'varying vec3 vDir; void main(){ vDir = position; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.0); }',
      fragmentShader: `uniform vec3 top; uniform vec3 horizon; uniform vec3 bottom; uniform vec3 sunDir; uniform vec3 sunColor; varying vec3 vDir;
        void main(){ vec3 d = normalize(vDir); float h = d.y;
          vec3 c = h > 0.0 ? mix(horizon, top, pow(min(h * 1.4, 1.0), 0.55)) : mix(horizon, bottom, pow(min(-h * 2.0, 1.0), 0.6));
          float s = max(dot(d, sunDir), 0.0);
          c += sunColor * (pow(s, 900.0) * 4.0 + pow(s, 24.0) * 0.45 + pow(s, 4.0) * 0.12);
          gl_FragColor = vec4(c, 1.0);
          #include <colorspace_fragment>
        }`,
    })
  );
  sky.renderOrder = -10;
  sky.frustumCulled = false;
  scene.add(sky);
  scene.fog = new THREE.Fog(0xf7c9ad, 55, 240);
  scene.background = new THREE.Color(0xf7c9ad);

  const hemi = new THREE.HemisphereLight(0xd6ecff, 0x9a7055, 1.9);
  const sun = new THREE.DirectionalLight(0xffe2bf, 2.5);
  sun.position.copy(sunDir).multiplyScalar(50);
  scene.add(hemi, sun);

  // cloud sea far below
  const sea = new THREE.Mesh(new THREE.CircleGeometry(400, 48), new THREE.MeshBasicMaterial({ color: 0xf6dbe8 }));
  sea.rotation.x = -Math.PI / 2;
  sea.position.y = -38;
  scene.add(sea);

  // lava (only shown in Lava Rise)
  const lavaMat = new THREE.ShaderMaterial({
    uniforms: { uTime: { value: 0 }, uA: { value: new THREE.Color(0xff4a12) }, uB: { value: new THREE.Color(0xffd34d) }, uC: { value: new THREE.Color(0x861400) } },
    vertexShader: 'varying vec2 vW; void main(){ vec4 w = modelMatrix * vec4(position,1.0); vW = w.xz; gl_Position = projectionMatrix * viewMatrix * w; }',
    fragmentShader: `uniform float uTime; uniform vec3 uA; uniform vec3 uB; uniform vec3 uC; varying vec2 vW;
      float h(vec2 p){ return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
      float n(vec2 p){ vec2 i = floor(p), f = fract(p); vec2 u = f*f*(3.0-2.0*f);
        return mix(mix(h(i), h(i+vec2(1.0,0.0)), u.x), mix(h(i+vec2(0.0,1.0)), h(i+vec2(1.0,1.0)), u.x), u.y); }
      void main(){ vec2 p = vW * 0.22; float t = uTime * 0.3;
        float a = n(p + vec2(t, -t * 0.7)) * 0.6 + n(p * 2.3 - vec2(t * 1.3, t)) * 0.4;
        float crack = 1.0 - smoothstep(0.0, 0.06, abs(a - 0.5));
        vec3 c = mix(uC, uA, smoothstep(0.2, 0.75, a));
        c = mix(c, uB, clamp(crack * 0.9 + pow(a, 5.0), 0.0, 1.0));
        gl_FragColor = vec4(c, 1.0);
        #include <colorspace_fragment>
      }`,
  });
  const lava = new THREE.Mesh(new THREE.CircleGeometry(300, 64), lavaMat);
  lava.rotation.x = -Math.PI / 2;
  lava.position.y = -40;
  lava.visible = false;
  scene.add(lava);

  const groundTint = new THREE.Color(0x9a7055), lavaTint = new THREE.Color(0xff6a2a);

  return {
    phys: W,
    perches: ctx.perches,
    objects: ctx.objs,
    regions: ctx.regions,
    spawn: new THREE.Vector3(0, 1.5, 17.5),
    kiosk: { x: -1.9, z: 14.1, rotY: 0.5 },
    sunDir,
    lavaY: -40,
    setLava(y, visible) {
      this.lavaY = y;
      lava.position.y = y;
      lava.visible = visible;
      hemi.groundColor.copy(groundTint).lerp(lavaTint, visible ? THREE.MathUtils.clamp((y + 4) / 8, 0, 0.8) : 0);
    },
    update(dt, time, camPos) {
      sky.position.copy(camPos);
      lavaMat.uniforms.uTime.value = time;
    },
  };
}
