// The new map: your main island with new things on it, and new islands around.
// (x to the right, z towards you when you stand in the door of the house and
// look at the great tree; y up. The main island's middle is 0, 0, 0.)
import * as THREE from 'three';
import * as WX from './world_x.mjs';
import * as P from './props.mjs';
import { Water } from './dig.mjs';

const { island, tree, deck, mushroom, boulder, crystal, log, stump, shelfSteps, pond, giantFlower, fairyRing, rimRocks, plaza, pathStones, lookoutTower, lantern, cloudPlatform, cloudDecor, hardCloud, perch, PAL, mulberry32 } = WX;

/** (builds 93, 94) The pool you can swim in, under the waterfall, and the stream that carries you from it to the island's edge (dig.mjs says what the numbers are; the game reads them from level2.json). */
export const WATER = new Water([-10.9, -8.3, 0.9, 3.2, 0.35], { pts: [[-12.9, -7.2], [-13.95, -6.1], [-15.6, -4.4], [-18.6, -3.2], [-21.6, -3.6], [-24.0, -4.3]], half: 0.95, deep: 1.0, stop: 1.45, ramp: 2.6, speed: 1.7, isle: 24 });

export function layout(ctx) {
  // ---------------------------------------------------------- the main island
  island(ctx, 0, 0, 0, 24, 15, { meadow: true });
  for (const c of ctx.W.colliders.slice(0, 2)) c.water = WATER;
  // (built without being kept: only so that the dice after it fall as before)
  const dice = (fn) => { const { B, solid, bare } = ctx, n = ctx.calls.length; ctx.B = { add() {}, vcount: { ...B.vcount } }; ctx.solid = false; ctx.bare = []; fn(); Object.assign(ctx, { B, solid, bare }); ctx.calls.length = n; };
  const own = (seed, fn) => { const rng = ctx.rng; ctx.rng = mulberry32(seed); fn(); ctx.rng = rng; };
  const H = [0, 15.2], T = [0, -5.5];
  P.house(ctx, H[0], H[1], 0);
  P.greatTree(ctx, T[0], T[1], 0, { low: [1.262], high: [5.25] });

  // the way from the door to the tree, and the paths to everything else
  plaza(ctx, 0, 6.6, 0, 2.7);
  pathStones(ctx, [[0, 3.6], [0, 0.4]], 0);
  pathStones(ctx, [[-2.9, 6.3], [-7.5, 5.2], [-12.0, 3.0], [-17.0, 2.6], [-21.6, 3.4]], 0);
  pathStones(ctx, [[-7.6, 4.7], [-8.6, 0.6], [-8.0, -4.4]], 0);
  pathStones(ctx, [[2.9, 6.0], [7.0, 4.2], [11.6, 3.6], [15.0, 6.0]], 0);
  pathStones(ctx, [[7.4, 3.6], [9.4, -2.0], [11.6, -14.2], [14.4, -17.0]], 0);
  pathStones(ctx, [[-2.6, 8.0], [-6.6, 10.6], [-8.9, 13.2]], 0);
  P.signpost(ctx, 3.9, 7.4, 0, [['SHROOMSHIP', -23, 5], ['WATERFALL', -10, -9], ['TREEHOUSES', 13, -8], ['SHROOM MINE', 16, -19]]);

  // the waterfall: rocks with a way up, a hollow behind the water, a pool
  const R = (x, y, z, a, b, c, o = {}) => boulder(ctx, x, y, z, a, b, c, { pebbles: false, ...o });
  R(-15.6, 0.6, -15.4, 4.3, 3.3, 3.6, { perch: false }); R(-18.6, 0.2, -11.0, 2.9, 2.5, 3.1); R(-11.2, 0.2, -17.0, 2.6, 2.2, 2.5);
  R(-16.6, 1.2, -10.6, 1.9, 3.0, 1.7, { perch: false }); R(-11.4, 1.1, -13.6, 1.8, 3.1, 1.8, { perch: false });
  R(-14.3, 4.2, -12.7, 2.7, 1.05, 2.5);
  // ...and up there the cave the water comes out of (you can go in): a tunnel,
  // rocks all round it, crystals and the spring at its end
  const cM = [-14.55, 6.25, -12.75], cD = [0.6306, 0.7761], cL = 4.4, cS = (along, side, y) => [cM[0] - cD[0] * along - cD[1] * side, y, cM[2] - cD[1] * along + cD[0] * side];
  P.cave(ctx, cM, cD, cL, 1.3, 1.72, 5.3);
  const rock = (along, side, y, a, b, c, o = {}) => { const p = cS(along, side, y); R(p[0], p[1], p[2], a, b, c, o); };
  rock(1.7, 3.25, 5.9, 1.9, 2.35, 1.9); rock(2.2, -2.95, 5.6, 1.6, 1.8, 1.6); rock(5.7, 0.0, 6.1, 2.0, 2.3, 2.0, { perch: false }); rock(1.9, 0.0, 8.35, 2.3, 0.72, 2.1);
  const bare = { perch: false };
  rock(0.35, 2.15, 7.45, 0.95, 0.85, 0.95, bare); rock(0.2, -2.0, 6.95, 0.8, 1.15, 0.75, bare); rock(0.5, 0.75, 8.25, 1.15, 0.62, 1.0, bare); rock(0.35, -1.05, 7.98, 0.95, 0.62, 0.8, bare);
  rock(-0.1, 2.05, 5.6, 0.82, 0.85, 0.78, bare); rock(-0.05, -1.95, 5.35, 0.8, 0.55, 0.75, bare); rock(-0.55, -1.5, 5.05, 0.45, 0.4, 0.42, bare);
  { const g = (along, side, y, ...o) => { const p = cS(along, side, y); crystal(ctx, p[0], p[1], p[2], ...o); };
    g(3.35, 0.95, 5.3, 1.15, 0.14, 0.25, 0.5, 0.2, 1); g(3.0, -1.0, 5.3, 0.9, 0.12, -0.2, 1.2, -0.25, 0);
    const p = cS(2.9, 0, 6.2); (ctx.places.lamps ||= []).push([p[0], p[1], p[2], 1, 0.5, 4.5]); } // (REAL SCRAMBLE's light in there)
  R(-20.8, 0.1, -13.6, 1.6, 1.5, 1.6); R(-8.6, 0.1, -15.2, 1.3, 1.1, 1.2); R(-19.3, 2.9, -13.2, 1.5, 1.2, 1.5); R(-12.6, 5.0, -15.4, 1.5, 1.1, 1.5);
  crystal(ctx, -14.6, 0, -13.6, 1.7, 0.2, 0.2, 0.4, 0.15, 1); crystal(ctx, -13.7, 0, -14.1, 1.1, 0.15, -0.25, 0.9, -0.2, 0);
  // the water: out of a crack at the cave's end, along its floor, over the edge
  // and into the pool, which reaches in behind it
  P.flow(ctx, [cS(3.85, 0, 7.05), cS(3.62, 0, 6.7), cS(3.5, 0, 6.1), cS(3.42, 0, 5.38)], 0.34, 1);
  const lip = [cS(3.7, 0, 5.36), cS(2.4, 0, 5.36), cS(1.0, 0, 5.36), cS(0, 0, 5.35), [-13.62, 5.2, -11.6], [-13.02, 4.78, -10.78], [-12.78, 3.0, -10.38], [-12.72, 0.07, -10.28]];
  P.flow(ctx, lip, (t) => 0.80 + 0.12 * Math.min(1, t * 1.7), 1);
  ctx.places.fall = [-12.72, 0.1, -10.28]; ctx.places.pool = WATER.ball;
  dice(() => { pond(ctx, -11.9, -8.9, 0, 3.0, 2.6); P.banks(ctx, [[-13.4, 0.045, -7.0], [-15.6, 0.045, -4.4], [-18.6, 0.045, -3.2], [-21.6, 0.045, -3.6], [-24.0, 0.045, -4.3]], 0.66, 0); });
  own(93, () => P.water(ctx));
  // (over the island's edge, close to it, and down)
  P.flow(ctx, [[-23.50, 0.052, -4.15], [-23.72, 0.05, -4.215], [-23.93, -0.03, -4.275], [-24.13, -0.42, -4.335], [-24.28, -1.6, -4.38], [-24.42, -5.0, -4.42], [-24.5, -10.0, -4.44], [-24.55, -15.0, -4.45]], (t) => 0.62 + t * 0.5, 2);
  // (high enough to swim under)
  dice(() => P.bridge(ctx, [-17.3, 0.12, -1.9], [-17.7, 0.12, -5.1], 0.55, -0.42));
  own(17, () => P.bridge(ctx, [-17.05, 0.12, -1.25], [-17.95, 0.12, -5.95], 0.55, -0.78));
  P.bridge(ctx, [T[0] + Math.sin(5.25) * 4.15, 9.18, T[1] - Math.cos(5.25) * 4.15], [-14.6, 8.93, -14.5], 0.6, 0.55);

  // treehouses with bridges, and a slide down
  tree(ctx, 12.5, -9.5, 0, 10.5, 0.9, 4.0, { branches: [[-0.9, 7.2, 2.9, 0.9]] });
  tree(ctx, 17.0, 2.0, 0, 9.5, 0.85, 3.7, { branches: [[0.4, 6.6, 2.6, 0.8]] });
  tree(ctx, 8.5, -18.4, 0, 11, 0.9, 3.9, { branches: [[2.6, 8.0, 2.8, 0.9]] });
  deck(ctx, 12.5, 4.8, -9.5, 2.2, 2.2, 0, false, 0, { ladder: true });
  deck(ctx, 17.0, 4.2, 2.0, 2.2, 2.2, 0.0, false, 0, { ladder: true });
  deck(ctx, 8.5, 5.6, -18.4, 2.1, 2.1, 0.0, false, 0, { ladder: true });
  const gate = [T[0] + Math.sin(1.262) * 4.65, 4.98, T[1] - Math.cos(1.262) * 4.65];
  P.bridge(ctx, gate, [10.32, 4.78, -8.85]);
  P.bridge(ctx, [13.2, 4.78, -7.32], [16.3, 4.18, -0.18]);
  P.bridge(ctx, [11.6, 4.78, -11.68], [9.4, 5.58, -16.32], 0.62, 0.25);
  P.slide(ctx, [[17.0, 4.13, 4.18], [17.0, 3.93, 5.1], [16.35, 3.35, 6.75], [14.5, 2.35, 8.75], [12.7, 1.3, 10.45], [11.5, 0.56, 12.4], [11.2, 0.22, 14.0]]);

  // a hollow log to run through, a campfire
  P.hollowLog(ctx, [-20.6, 1.0, 8.2], [-12.6, 1.0, 10.8], 1.02, 1.3);
  P.campfire(ctx, -12.4, 16.6, 0);

  // mushrooms, rocks and stumps in between
  mushroom(ctx, 8.6, -2.2, 0, 2.3, 1.6, 0.75, 'red'); mushroom(ctx, 6.9, 1.2, 0, 1.2, 1.2, 0.55, 'violet');
  mushroom(ctx, 19.8, -4.6, 0, 3.6, 1.6, 0.75, 'violet'); mushroom(ctx, -5.2, -15.4, 0, 2.6, 1.5, 0.7, 'tan'); mushroom(ctx, -3.0, -18.8, 0, 4.6, 1.7, 0.8, 'red');
  mushroom(ctx, 8.9, 19.9, 0, 3.3, 1.6, 0.8, 'violet'); shelfSteps(ctx, 8.9, 19.9, 0, 0.62, 0.5, [[1.15, 5.4], [2.3, 4.2]]); // (up onto the house's roof)
  mushroom(ctx, 9.8, 8.6, 0, 0.9, 1.45, 0.62, 'bouncy'); mushroom(ctx, -7.4, 1.9, 0, 0.9, 1.5, 0.65, 'bouncy'); mushroom(ctx, 2.8, -20.4, 0, 1.0, 1.5, 0.65, 'bouncy'); mushroom(ctx, 20.2, 8.4, 0, 1.1, 1.5, 0.65, 'bouncy');
  boulder(ctx, 14.8, 0.5, -5.2, 1.2, 1.1, 1.1); boulder(ctx, 4.4, 0.4, -15.6, 1.1, 0.95, 1.0); boulder(ctx, 20.4, 0.3, 1.2, 1.0, 0.9, 1.1); boulder(ctx, -21.6, 0.3, 0.2, 1.0, 0.85, 1.0); boulder(ctx, 15.2, 0.3, 16.4, 1.1, 0.9, 1.0);
  stump(ctx, 14.2, 13.0, 0, 0.8, 0.6); stump(ctx, -6.2, -20.6, 0, 0.9, 0.9); log(ctx, 17.8, 0.4, -12.6, 21.0, 0.4, -9.2, 0.42);
  giantFlower(ctx, -18.6, 13.8, 0, 2.6, PAL.petalPink, 0.9); giantFlower(ctx, 18.2, 12.2, 0, 3.0, PAL.petalBlue, 2.4); giantFlower(ctx, 20.4, 10.6, 0, 1.9, PAL.petalWhite, 4.0);
  fairyRing(ctx, 5.6, -10.6, 0, 1.3, 10);
  for (const [x, z, t] of [[-4.6, 4.2, 0], [-10.0, 2.0, 1], [-15.0, 1.0, 0], [-20.2, 5.0, 1], [5.4, 3.0, 0], [10.6, 0.4, 1], [12.6, -12.9, 0], [-7.6, 9.0, 1], [-6.4, -4.4, 0], [13.6, 7.0, 0]]) P.lamp(ctx, x, z, 0, 2.0, t);
  rimRocks(ctx, 0, 0, 0, 24, [12, 38, 74, 112, 140, 158, 208, 236, 262, 322, 346]);

  // -------------------------------------------------------- the Shroomship
  P.dock(ctx, -23.0, 0.32, 4.6, 1.3, 1.1);
  P.ship(ctx, -35.0, 1.9, 5.2);
  P.bridge(ctx, [-24.3, 0.3, 4.6], [-32.45, 1.92, 4.6], 0.62, 0.35);

  // ------------------------------------------- Crystal Isle, with its geode
  island(ctx, 41, 2, -5, 8, 8);
  boulder(ctx, 27.0, 0.2, -2.6, 1.3, 0.65, 1.3); boulder(ctx, 30.5, 0.9, -3.4, 1.2, 0.6, 1.2);
  P.geode(ctx, 43.2, -6.0, 2);
  crystal(ctx, 37.4, 1.8, -9.4, 4.4, 0.45, 0.2, 0.4, -0.1, 0); crystal(ctx, 38.6, 1.8, -10.6, 2.8, 0.34, -0.2, 1.1, -0.25, 1); crystal(ctx, 38.2, 1.8, 0.2, 3.2, 0.36, 0.25, 0.3, 0.2, 1);
  crystal(ctx, 46.6, 1.8, -1.0, 3.8, 0.4, 0.2, 1.0, 0.25, 0); mushroom(ctx, 35.6, -3.6, 2, 0.9, 1.35, 0.6, 'bouncy'); boulder(ctx, 41.6, 2.3, 1.0, 1.1, 0.9, 1.0);

  // ------------------------------------------------- the bouncy flower isle
  island(ctx, 1.5, 2.5, 43, 9.5, 9);
  boulder(ctx, 3.4, 0.4, 26.6, 1.3, 0.65, 1.3); boulder(ctx, 1.0, 1.1, 30.0, 1.2, 0.6, 1.2);
  mushroom(ctx, -1.4, 38.0, 2.5, 0.9, 1.5, 0.65, 'bouncy'); mushroom(ctx, 5.4, 39.4, 2.5, 1.5, 1.6, 0.7, 'bouncy'); mushroom(ctx, 7.6, 44.4, 2.5, 2.4, 1.6, 0.7, 'bouncy'); mushroom(ctx, 3.4, 48.8, 2.5, 3.4, 1.7, 0.75, 'bouncy'); mushroom(ctx, -3.8, 42.4, 2.5, 1.2, 1.5, 0.65, 'bouncy');
  giantFlower(ctx, 2.2, 43.6, 2.5, 3.4, PAL.petalWhite, 0.4); giantFlower(ctx, 0.2, 46.6, 2.5, 2.4, PAL.petalPink, 2.0); giantFlower(ctx, -1.6, 50.0, 2.5, 3.0, PAL.petalBlue, 4.4);
  lookoutTower(ctx, -5.2, 46.6, 2.5, 0.5);

  // -------------------------------------------------- the tall shrooms, north
  island(ctx, -6, 1.5, -44, 9.5, 9);
  boulder(ctx, -2.6, 0.2, -26.8, 1.3, 0.65, 1.3); boulder(ctx, -4.6, 0.7, -30.4, 1.2, 0.6, 1.2);
  mushroom(ctx, -8.4, -46.6, 1.5, 11.0, 3.0, 1.3, 'tan', { stemR: 0.85 });
  shelfSteps(ctx, -8.4, -46.6, 1.5, 1.45, 0.7, [[1.3, 0.6], [2.7, 1.75], [4.1, 2.9], [5.5, 4.05], [6.9, 5.2], [8.3, 6.35], [9.6, 7.5]]);
  mushroom(ctx, -2.2, -48.4, 1.5, 7.6, 2.3, 1.0, 'red', { stemR: 0.55 }); mushroom(ctx, -0.6, -42.4, 1.5, 4.8, 1.9, 0.85, 'violet'); mushroom(ctx, -4.6, -39.4, 1.5, 2.6, 1.6, 0.75, 'red');
  mushroom(ctx, -11.6, -40.6, 1.5, 6.0, 2.0, 0.9, 'violet', { stemR: 0.45 }); mushroom(ctx, -9.6, -37.4, 1.5, 1.0, 1.4, 0.6, 'bouncy'); stump(ctx, -5.4, -51.0, 1.5, 1.0, 1.1);

  // --------------------------------------------------- clouds between the tops
  cloudPlatform(ctx, -9.4, 15.6, 0.6, 2.1, 0.7); cloudPlatform(ctx, -15.8, 15.6, 2.8, 2.0, 0.65); cloudPlatform(ctx, -22.6, 15.0, 4.2, 2.0, 0.65);
  cloudPlatform(ctx, -2.4, 16.0, -16.4, 2.1, 0.7); cloudPlatform(ctx, -4.2, 15.4, -24.2, 2.0, 0.65); cloudPlatform(ctx, -5.8, 14.8, -32.2, 2.0, 0.65);
  cloudPlatform(ctx, 8.6, 14.6, 0.4, 2.0, 0.65);

  // lantern shrooms here and there
  const lan = [[-4, 1.5, 0], [4.6, -1.0, 0], [-10, -3.5, 0], [6.4, -14, 0], [14.6, -8, 0], [19.4, 4.6, 0], [-15, 14, 0], [-9.4, 18.6, 0], [8.6, 18.6, 0], [-20, -8, 0], [2.4, -13.4, 0], [16, -18, 0],
    [38, -6, 2], [44, 0, 2], [-3, 45, 2.5], [5, 46.6, 2.5], [-3, -40.6, 1.5], [-9.6, -43, 1.5], [-6, -49.4, 1.5]];
  for (const [lx, lz, gy] of lan) for (let i = 0; i < 3; i++) lantern(ctx, lx + (ctx.rng() - 0.5) * 0.9, lz + (ctx.rng() - 0.5) * 0.9, gy, 0.7 + ctx.rng() * 0.8, ctx.rng() < 0.4);

  // -------------------------------------------------------- far away (to look at)
  ctx.solid = false;
  const far = [[-96, 10, -46, 12], [88, 20, -74, 10], [118, -8, 34, 14], [-72, 26, 78, 8], [36, 30, -124, 9], [-128, -10, 26, 13], [-14, -10, -132, 11], [78, 4, 92, 9]];
  far.forEach(([fx, fy, fz, fr], k) => {
    island(ctx, fx, fy, fz, fr, fr * 0.8);
    const put = () => {
      const n = Math.round(fr / 4);
      for (let i = 0; i < n; i++) {
        const a = ctx.rng() * Math.PI * 2, d = ctx.rng() * fr * 0.6, tx = fx + Math.cos(a) * d, tz = fz + Math.sin(a) * d;
        if (ctx.rng() < 0.6) tree(ctx, tx, tz, fy, 6 + ctx.rng() * 5, 0.6, 2.6 + ctx.rng() * 1.5, {});
        else mushroom(ctx, tx, tz, fy, 2 + ctx.rng() * 5, 1.5 + ctx.rng() * 2.5, 0.8 + ctx.rng(), ['tan', 'red', 'violet', 'bouncy'][Math.floor(ctx.rng() * 4)]);
      }
    };
    if (k % 3 === 0) P.leaves(ctx, 'pink', put); else if (k % 3 === 1) P.leaves(ctx, 'gold', put); else put();
  });
  for (let i = 0; i < 26; i++) {
    const a = ctx.rng() * Math.PI * 2, d = 38 + ctx.rng() * 118;
    const cx = Math.cos(a) * d, cy = -22 + ctx.rng() * 50 - (d < 62 ? 14 : 0), cz = Math.sin(a) * d, cs = 4 + ctx.rng() * 7;
    if (ctx.regions.some((r) => Math.hypot(cx - r.cx, cz - r.cz) < r.r + cs * 1.6 + 4 && Math.abs(cy - r.y) < cs * 1.6 + 10)) continue;
    if (Math.hypot(cx + 35, cz - 5) < 14 + cs * 1.6 && cy > -14) continue; // (not in the ship)
    cloudDecor(ctx, cx, cy, cz, cs);
  }
  ctx.solid = true;

  // HARD's sky stairs: clouds winding up over the great tree
  const keep = ctx.rng;
  ctx.rng = mulberry32(4242);
  for (let i = 0; i < 8; i++) { const a = 1.0 + i * (70 * Math.PI / 180); hardCloud(ctx, T[0] + Math.cos(a) * 3.9, 21.4 + i * 2.1, T[1] + Math.sin(a) * 3.9, 1.9, 0.6); }
  ctx.rng = keep;

  // what stands on the house's walls: [x, y, z, which way it faces] (on the
  // floor; the game knows how high each hangs)
  const wall = (a, r = 5.02) => [H[0] + r * Math.sin(a), 0, H[1] - r * Math.cos(a), -a];
  Object.assign(ctx.places, { board: wall(-1.12, 4.86), servers: wall(0.82, 4.92), mirror: wall(1.42, 4.9), rules: wall(-0.5, 5.0), vents: wall(-2.5), pick: [1.9, 0.035, 9.3], drop: [0, 0.03, 4.4], tower: [-5.2, 2.5, 46.6] });
  // ropes to swing on: where they hang, how long
  ctx.places.ropes = [[2.06, 8.05, -0.51, 5.6], [-2.97, 7.45, -10.0, 5.2], [14.7, 7.95, -12.3, 5.5], [20.0, 7.25, 3.25, 4.7], [5.5, 8.75, -16.6, 6.2]];
  ctx.places.spawn = [0, 1.5, 16.9];
  ctx.places.house = [H[0], 0, H[1]];
  ctx.places.tree = [T[0], 0, T[1]];
}
