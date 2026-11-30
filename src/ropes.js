// Swinging ropes: they hang from the Meadow's big tree branches (right above
// the step boulders) and from under the Great Shroom's cap. Squeeze grip near
// one to grab it: you hang from it and swing like a pendulum, so run or jump
// onto it to swing harder. Grab higher with your other hand to climb, grab
// another rope to swing across, let go to fling off. (The same ropes as the
// Quest app's quest/scripts/ropes.gd.)
import * as THREE from 'three';
import { G } from './physics.js';

const SEGS = 10;
const GRAB_R = 0.2;        // how close a hand has to be to grab a rope
const RADIUS = 0.048;
const GRIP_ON = 0.6, GRIP_OFF = 0.4;
const MAX_RUNUP = 9;       // most of your run-up speed that carries onto a rope
const FLING = 1.1;
// your head and body push the rope aside (so the bit below your hand hangs
// around you, not through your eyes): how far it stays from their centres
const HEAD_PUSH = 0.2 + RADIUS, BODY_PUSH = 0.26 + RADIUS;
// anchor (under a branch end or the cap), rope length
export const ROPES = [
  [[-9.59, 7.75, -9.01], 5.45],
  [[11.59, 7.07, -9.29], 4.87],
  [[-13.16, 6.3, 6.53], 4.2],
  [[13.69, 6.78, 7.31], 4.43],
  [[0.0, 6.9, 1.0], 5.3],
];

const UP = new THREE.Vector3(0, 1, 0);
const _d = new THREE.Vector3(), _c = new THREE.Vector3(), _s = new THREE.Vector3();
const _q = new THREE.Quaternion(), _m = new THREE.Matrix4();

// Move point q out of the ball (centre c, radius rad) if it's inside.
function pushOut(q, c, rad) {
  const dx = q.x - c.x, dy = q.y - c.y, dz = q.z - c.z;
  const d2 = dx * dx + dy * dy + dz * dz;
  if (d2 >= rad * rad || d2 < 1e-10) return;
  const d = Math.sqrt(d2), k = (rad - d) / d;
  q.x += dx * k; q.y += dy * k; q.z += dz * k;
}

export class Ropes {
  constructor({ scene, player, sfx }) {
    this.player = player; this.sfx = sfx;
    this.enabled = true;
    this.fake = null;      // for tests: [left grip, right grip] instead of the controllers
    this.anchors = ROPES.map((r) => new THREE.Vector3(r[0][0], r[0][1], r[0][2]));
    this.lens = ROPES.map((r) => r[1]);
    this.pts = []; this.old = [];
    for (let r = 0; r < ROPES.length; r++) {
      const a = this.anchors[r], p = [], o = [];
      for (let i = 0; i <= SEGS; i++) {
        p.push(new THREE.Vector3(a.x, a.y - (this.lens[r] * i) / SEGS, a.z));
        o.push(p[i].clone());
      }
      this.pts.push(p); this.old.push(o);
    }
    // per hand: which rope it holds (-1 none) and how far down that rope
    this.held = [-1, -1]; this.heldS = [0, 0];
    this.swingRope = -1; this.swingHand = -1; this.swingS = 0;
    this.swingP = new THREE.Vector3(); this.swingV = new THREE.Vector3();
    this._cd = 0; this._cs = 0;

    // one draw call for all the rope pieces, one for the knots at the ends
    const seg = new THREE.CylinderGeometry(RADIUS, RADIUS, 1, 6, 1);
    this.segMesh = new THREE.InstancedMesh(seg, new THREE.MeshLambertMaterial({ color: 0x7a5532, flatShading: true }), ROPES.length * SEGS);
    const knot = new THREE.IcosahedronGeometry(RADIUS * 2.2, 1);
    this.knotMesh = new THREE.InstancedMesh(knot, new THREE.MeshLambertMaterial({ color: 0x5e3f22, flatShading: true }), ROPES.length);
    for (const m of [this.segMesh, this.knotMesh]) {
      m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
      m.frustumCulled = false; // they swing about, so a fixed bounding sphere would be wrong
      scene.add(m);
    }
    this._draw();
  }

  _grip(side) {
    if (this.fake) return this.fake[side] || 0;
    const gp = this.player.hands[side].gamepad;
    const b = gp && gp.buttons && gp.buttons[1]; // xr-standard: buttons[1] is the grip (squeeze)
    return b ? b.value : 0;
  }

  // canGrab: you're playing in VR (the ropes still sway for desktop and the title screen)
  update(dt, now, canGrab) {
    const P = this.player;
    if (!canGrab || !this.enabled || P.needsSpawn) {
      this._letGoAll(false);
    } else {
      for (let side = 0; side < 2; side++) {
        const g = this._grip(side);
        if (this.held[side] < 0 && g > GRIP_ON) this._tryGrab(side);
        else if (this.held[side] >= 0 && g < GRIP_OFF) this._letGo(side);
      }
      // hanging on: swing like a pendulum about the anchor
      if (this.swingRope >= 0) {
        if (P.ropePush.lengthSq() > 0) {
          // your head bumped into something last frame
          this.swingP.add(P.ropePush);
          this.swingV.copy(P.ropeVelAfter);
          P.ropePush.set(0, 0, 0);
        }
        this.swingV.y -= G * dt;
        this.swingV.multiplyScalar(Math.max(0, 1 - 0.12 * dt));
        this.swingP.addScaledVector(this.swingV, dt);
        const a = this.anchors[this.swingRope];
        _d.subVectors(this.swingP, a);
        const l = _d.length();
        if (l > this.swingS) {
          // the rope is taut: keep to its length, lose the outward motion
          _d.divideScalar(l);
          this.swingP.copy(a).addScaledVector(_d, this.swingS);
          const out = this.swingV.dot(_d);
          if (out > 0) this.swingV.addScaledVector(_d, -out);
        }
        P.ropeOn = true;
        P.ropeHand = this.swingHand;
        P.ropePoint.copy(this.swingP);
        P.ropeVel.copy(this.swingV);
      } else P.ropeOn = false;
    }
    this._simulate(dt, now, P.mode === 'vr' || P.mode === 'desktop');
    this._draw();
  }

  // Nearest point on rope r to p: sets this._cd (distance) and this._cs (how far down the rope).
  _closest(r, p) {
    const q = this.pts[r], segLen = this.lens[r] / SEGS;
    let best = Infinity, bestS = 0;
    for (let i = 0; i < SEGS; i++) {
      _d.subVectors(q[i + 1], q[i]);
      const ll = _d.lengthSq();
      const t = ll > 1e-10 ? THREE.MathUtils.clamp(_c.subVectors(p, q[i]).dot(_d) / ll, 0, 1) : 0;
      _c.copy(q[i]).addScaledVector(_d, t);
      const dist = _c.distanceTo(p);
      if (dist < best) { best = dist; bestS = (i + t) * segLen; }
    }
    this._cd = best; this._cs = bestS;
  }

  _tryGrab(side) {
    const P = this.player, h = P.hands[side];
    let best = -1, bestD = GRAB_R, bestS = 0;
    for (let r = 0; r < ROPES.length; r++) {
      this._closest(r, h.pos);
      if (this._cd < bestD) { bestD = this._cd; best = r; bestS = this._cs; }
    }
    if (best < 0) return;
    this.held[side] = best;
    this.heldS[side] = THREE.MathUtils.clamp(bestS, 0.4, this.lens[best]);
    P._haptic(h, 0.6, 50);
    this.sfx.tap('wood', 0.5, h.pos);
    // take hold with this hand if it's the first, higher up (climbing) or on
    // another rope (swinging across)
    if (this.swingRope < 0 || best !== this.swingRope || this.heldS[side] < this.swingS) {
      const first = this.swingRope < 0;
      this._hangFrom(side);
      if (first) {
        // keep the run-up: whatever speed you had swings you
        this.swingV.copy(P.vel);
        if (this.swingV.length() > MAX_RUNUP) this.swingV.setLength(MAX_RUNUP);
        P.ropePush.set(0, 0, 0);
      }
    }
  }

  // Hang from this hand: the swing point goes where the hand is, at its distance down the rope.
  _hangFrom(side) {
    const r = this.held[side], a = this.anchors[r];
    this.swingRope = r; this.swingHand = side; this.swingS = this.heldS[side];
    _d.subVectors(this.player.hands[side].pos, a);
    if (_d.length() > 0.01) _d.normalize(); else _d.set(0, -1, 0);
    this.swingP.copy(a).addScaledVector(_d, this.swingS);
  }

  _letGo(side) {
    this.held[side] = -1;
    if (side !== this.swingHand) return;
    const other = 1 - side;
    if (this.held[other] >= 0) this._hangFrom(other); // the other hand still holds on: hang from it now
    else this._release(true);
  }

  _letGoAll(fling) {
    this.held[0] = this.held[1] = -1;
    if (this.swingRope >= 0) this._release(fling);
  }

  // Off the rope: fly on with the swing's speed.
  _release(fling) {
    const P = this.player;
    this.swingRope = -1; this.swingHand = -1;
    P.ropeOn = false;
    P.ropePush.set(0, 0, 0);
    if (fling) {
      P.vel.copy(this.swingV).multiplyScalar(FLING);
      P.histN = 0;
      if (this.swingV.length() > 4) this.sfx.whooshUp();
    }
  }

  // The ropes themselves: a little chain each, swaying, pulled taut by you and
  // pushed aside by your head and body (when you're in the world: pushBody).
  _simulate(dt, now, pushBody) {
    const g = -G * dt * dt, head = this.player.head, body = this.player.bodyPos;
    for (let r = 0; r < ROPES.length; r++) {
      const p = this.pts[r], o = this.old[r], a = this.anchors[r];
      const wx = Math.sin(now * 0.7 + r) * 0.02 * dt * dt, wz = Math.cos(now * 0.53 + r * 2) * 0.02 * dt * dt;
      for (let i = 1; i <= SEGS; i++) {
        const c = p[i], q = o[i];
        const nx = c.x + (c.x - q.x) * 0.985 + wx, ny = c.y + (c.y - q.y) * 0.985 + g, nz = c.z + (c.z - q.z) * 0.985 + wz;
        q.copy(c);
        c.set(nx, ny, nz);
      }
      const segLen = this.lens[r] / SEGS;
      const hold = r === this.swingRope ? THREE.MathUtils.clamp(Math.round(this.swingS / segLen), 1, SEGS) : -1;
      for (let it = 0; it < 4; it++) {
        p[0].copy(a);
        if (hold > 0) p[hold].copy(this.swingP);
        for (let i = 0; i < SEGS; i++) {
          // the anchor and the point you hold are pinned: only the other end moves
          const pinA = i === 0 || i === hold, pinB = i + 1 === hold;
          if (pinA && pinB) continue;
          const A = p[i], B = p[i + 1];
          _d.subVectors(B, A);
          const l = Math.max(_d.length(), 1e-5);
          _d.multiplyScalar((1 - segLen / l) * 0.5);
          if (pinA) B.addScaledVector(_d, -2);
          else if (pinB) A.addScaledVector(_d, 2);
          else { A.add(_d); B.sub(_d); }
        }
        if (pushBody) {
          for (let i = 1; i <= SEGS; i++) {
            if (i === hold) continue;
            pushOut(p[i], head, HEAD_PUSH);
            pushOut(p[i], body, BODY_PUSH);
          }
        }
      }
      p[0].copy(a);
      if (hold > 0) p[hold].copy(this.swingP);
    }
  }

  _draw() {
    let k = 0;
    for (let r = 0; r < ROPES.length; r++) {
      const p = this.pts[r];
      for (let i = 0; i < SEGS; i++) {
        _d.subVectors(p[i + 1], p[i]);
        const l = Math.max(_d.length(), 1e-4);
        _q.setFromUnitVectors(UP, _d.divideScalar(l));
        _c.addVectors(p[i], p[i + 1]).multiplyScalar(0.5);
        _m.compose(_c, _q, _s.set(1, l + 0.02, 1)); // scaled along the piece itself
        this.segMesh.setMatrixAt(k++, _m);
      }
      _m.makeTranslation(p[SEGS].x, p[SEGS].y, p[SEGS].z);
      this.knotMesh.setMatrixAt(r, _m);
    }
    this.segMesh.instanceMatrix.needsUpdate = true;
    this.knotMesh.instanceMatrix.needsUpdate = true;
  }
}
