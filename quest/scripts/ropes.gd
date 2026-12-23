class_name Ropes
extends Node3D
## Swinging ropes: they hang from the Meadow's big tree branches (right above
## the step boulders) and from under the Great Shroom's cap. Hold grip near
## one to grab it: you hang from it and swing like a pendulum, so run or jump
## onto it to swing harder. Grab higher with your other hand to climb, grab
## another rope to swing across, let go to fling off.
## V2.0: grabbing (or switching hands) never jumps you: you hang from right
## where your hand is (a slack rope lets you drop until it's tight, a hand past
## the rope's reach eases in), pulling the rope toward you (or leaning) as you
## swing pumps the swing higher like rowing, and pulling as you let go throws
## you farther.

const SEGS := 10
const GRAB_R := 0.2
const RADIUS := 0.048
## your head and body push the rope aside (so the bit below your hand hangs
## around you, not through your eyes): how far it stays from their centres
const HEAD_PUSH := 0.2 + RADIUS
const BODY_PUSH := 0.26 + RADIUS
## anchor (under a branch end or the cap), rope length
## (build 89: the new map has its own, put here instead)
static var ROPES := [
	[Vector3(-9.59, 7.75, -9.01), 5.45],
	[Vector3(11.59, 7.07, -9.29), 4.87],
	[Vector3(-13.16, 6.3, 6.53), 4.2],
	[Vector3(13.69, 6.78, 7.31), 4.43],
	[Vector3(0.0, 6.9, 1.0), 5.3],
]

var player: VRPlayer
var phys: Phys
var sfx: Sfx
var enabled := true
## the ropes: the island's (ROPES), then any added for a while (the tutorial's)
var defs: Array = []
## rope points held somewhere for a while, like others' hands: [rope, how far
## down, where] (the tutorial hooks its rope's end at a ledge)
var hooks: Array = []
var vine: Material
var knot_mat: Material
## for the self-test: grip values per hand instead of the controllers
var fake := {}
var pts: Array = []
var old: Array = []
var segs: Array = []
## per hand: which rope it holds (-1 none) and how far down that rope
var held := [-1, -1]
var held_s := [0.0, 0.0]
var swing_rope := -1
var swing_hand := -1
var swing_s := 0.0
var swing_p := Vector3.ZERO
var swing_v := Vector3.ZERO
## pumping: metres a second of swing per metre you pull across the rope;
## hand moves slower than PUMP_DEAD (m/s: adjusting, looking around) don't pump
const PUMP := 3.0
const PUMP_DEAD := 0.5
const SWING_MAX := 11.0
## letting go: you fly on with the swing's speed times this, plus your pull
const FLING_MULT := 1.1
## a hand that grabbed past where the rope reaches eases onto it over this long
const CATCH_EASE := 0.1
var clock := 0.0
var catch_off := Vector3.ZERO
## your hand's offset from your head (world directions) over the last moment
## of hanging: the rope holds your hand, so your body moves the other way
var arm_t := PackedFloat64Array()
var arm_p := PackedVector3Array()
var arm_yaw := 0.0
## online: other players hanging on ropes, [rope, how far down, their hand],
## and their heads and bodies (which push the ropes aside like yours do)
var others: Array = []
var other_bodies := PackedVector3Array()
## (REAL SCRAMBLE, the SteamVR copy) the island's ropes done for real: see
## RealRopes (null: the normal ones)
var real = null


func setup(p_player: VRPlayer, p_phys: Phys, p_sfx: Sfx) -> void:
	player = p_player
	phys = p_phys
	sfx = p_sfx
	vine = Level.lambert(Color("#7a5532"))
	knot_mat = Level.lambert(Color("#5e3f22"))
	if get_parent() is Level and (get_parent() as Level).map == "new":
		_of(get_parent())
	defs = ROPES.duplicate(true)
	for r in range(defs.size()):
		_build_rope(r, Vector3.DOWN)
	_draw()


static func _of(lv: Level) -> void:
	ROPES = []
	for r in lv.data["places"]["ropes"]:
		ROPES.append([Vector3(r[0], r[1], r[2]), float(r[3])])


## (build 89) The new map's ropes in place of the old one's.
func map_changed(lv: Level) -> void:
	_let_go_all(false)
	for list in segs:
		for n in list:
			(n as Node).queue_free()
	segs = []
	pts = []
	old = []
	hooks = []
	_of(lv)
	defs = ROPES.duplicate(true)
	for r in range(defs.size()):
		_build_rope(r, Vector3.DOWN)
	_draw()


## A rope's points (laid out from its anchor toward `dir`) and its pieces.
func _build_rope(r: int, dir: Vector3) -> void:
	var a := _anchor(r)
	var length := _len(r)
	var p := PackedVector3Array()
	for i in range(SEGS + 1):
		p.append(a + dir.normalized() * length * i / SEGS)
	pts.append(p)
	old.append(p.duplicate())
	var list := []
	for i in range(SEGS):
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = RADIUS
		cm.bottom_radius = RADIUS
		cm.height = 1.0
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = vine
		add_child(mi)
		list.append(mi)
	var knot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = RADIUS * 2.2
	sm.height = RADIUS * 4.4
	knot.mesh = sm
	knot.material_override = knot_mat
	add_child(knot)
	list.append(knot)
	segs.append(list)


## A rope for a while (the tutorial's), hanging from `anchor` (laid out toward
## `end_at` to start with). Returns its number.
func add_rope(anchor: Vector3, length: float, end_at := Vector3.INF) -> int:
	defs.append([anchor, length])
	var r := defs.size() - 1
	_build_rope(r, Vector3.DOWN if end_at == Vector3.INF else end_at - anchor)
	_draw()
	return r


## Take away the last rope added (let go of it first).
func remove_rope(r: int) -> void:
	if r < ROPES.size() or r != defs.size() - 1:
		return
	if swing_rope == r or held.has(r):
		_let_go_all(false)
	for n in segs[r]:
		(n as Node).queue_free()
	segs.pop_back()
	pts.pop_back()
	old.pop_back()
	defs.pop_back()
	hooks = hooks.filter(func(h): return int(h[0]) != r)


func _grip(side: int) -> float:
	var k := "%d:grip" % side
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c.get_float(&"grip") if c != null else 0.0


func _len(r: int) -> float:
	return defs[r][1]


func _anchor(r: int) -> Vector3:
	return defs[r][0]


func update(dt: float, now: float) -> void:
	clock = now
	if not enabled or player.room_mode or player.pinned or player.needs_spawn:
		_let_go_all(false)
		_simulate(dt, now, false)
		_draw()
		return
	# grab / let go
	for side in range(2):
		var g := _grip(side)
		if held[side] < 0 and g > 0.6:
			_try_grab(side)
		elif held[side] >= 0 and g < 0.4:
			_let_go(side)
	# hanging on: swing like a pendulum about the anchor
	if swing_rope >= 0:
		if player.rope_push.length_squared() > 0.0:
			# your head bumped into something last frame
			swing_p += player.rope_push
			swing_v = player.rope_vel_after
			player.rope_push = Vector3.ZERO
		var a := _anchor(swing_rope)
		swing_v += Vector3(0, -9.8, 0) * dt
		_pump(dt, a)
		swing_v *= maxf(0.0, 1.0 - 0.12 * dt)
		swing_p += swing_v * dt
		var d := swing_p - a
		var l := d.length()
		if _is_real(swing_rope):
			real.hang(dt, a)
		elif l > swing_s:
			# the rope is taut: keep to its length, lose the outward motion
			var dn := d / l
			swing_p = a + dn * swing_s
			var out := swing_v.dot(dn)
			if out > 0.0:
				swing_v -= dn * out
		player.rope_on = true
		player.rope_hand = swing_hand
		catch_off *= exp(-dt / CATCH_EASE)
		player.rope_point = swing_p + catch_off
		player.rope_vel = swing_v
	else:
		player.rope_on = false
	_simulate(dt, now, true)
	_draw()


func _is_real(r: int) -> bool:
	return real != null and real.on and r < real.count


## Nearest point on a rope to a spot: [distance, how far down the rope].
func _closest(r: int, p: Vector3) -> Array:
	var best := INF
	var best_s := 0.0
	var seg_len := _len(r) / SEGS
	var q: PackedVector3Array = pts[r]
	for i in range(SEGS):
		var c := Geometry3D.get_closest_point_to_segment(p, q[i], q[i + 1])
		var d := c.distance_to(p)
		if d < best:
			best = d
			best_s = (i + c.distance_to(q[i]) / maxf(q[i].distance_to(q[i + 1]), 1e-4)) * seg_len
	return [best, best_s]


func _try_grab(side: int) -> void:
	var h = player.hands[side]
	var best := -1
	var best_d := GRAB_R
	var best_s := 0.0
	for r in range(defs.size()):
		var c := _closest(r, h.pos)
		if c[0] < best_d:
			best_d = c[0]
			best = r
			best_s = c[1]
	if best < 0:
		return
	held[side] = best
	held_s[side] = clampf(best_s, 0.4, _len(best))
	player.haptic(h, 0.6, 0.05)
	sfx.tap("rope" if _is_real(best) else "wood", 0.5, h.pos)
	# take hold with this hand if it's the first, higher up (climbing) or on
	# another rope (swinging across)
	if swing_rope < 0 or best != swing_rope or held_s[side] < swing_s:
		var first := swing_rope < 0
		_hang_from(side, best, held_s[side])
		if first:
			# keep the run-up: whatever speed you had swings you
			swing_v = player.vel.limit_length(9.0)
			player.rope_push = Vector3.ZERO


func _let_go(side: int) -> void:
	held[side] = -1
	if side != swing_hand:
		return
	var other := 1 - side
	if held[other] >= 0:
		# the other hand still holds on: hang from it now, from where it is on
		# the rope right now (it may have slid along since it grabbed)
		var r: int = held[other]
		held_s[other] = clampf(_closest(r, player.hands[other].pos)[1], 0.4, _len(r))
		_hang_from(other, r, held_s[other])
	else:
		_release(true)


func _let_go_all(fling: bool) -> void:
	held = [-1, -1]
	if swing_rope >= 0:
		_release(fling)


## Off the rope: fly on with the swing's speed, plus the pull you were making.
func _release(fling: bool) -> void:
	var pull := _arm_vel()
	swing_rope = -1
	swing_hand = -1
	player.rope_on = false
	player.rope_push = Vector3.ZERO
	catch_off = Vector3.ZERO
	_arm_reset()
	if fling:
		var v := swing_v * FLING_MULT
		if pull.length() > VRPlayer.VEL_LIMIT:
			v += pull * VRPlayer.JUMP_MULT
		var cap := maxf(swing_v.length() * FLING_MULT, VRPlayer.MAX_JUMP * 1.25 * player.speed_mult * player.mod_boost * player.food_mult)
		player.vel = v.limit_length(cap)
		player.hist_n = 0
		if player.vel.length() > 4.0:
			sfx.whoosh_up()


## Hang from this hand, this far down this rope, from right where the hand is:
## no jump. If the rope is slack there you drop until it's tight (the swing
## does that); a hand past where the rope reaches eases onto it.
func _hang_from(side: int, r: int, s: float) -> void:
	swing_rope = r
	swing_hand = side
	swing_s = s
	var a := _anchor(r)
	var hp: Vector3 = player.hands[side].pos
	var d := hp - a
	var l := d.length()
	swing_p = hp if l <= s else a + d * (s / l)
	catch_off = hp - swing_p
	_arm_reset()


func _arm_reset() -> void:
	arm_t.clear()
	arm_p.clear()


## Your hand's offset from your head this frame, in world directions.
func _arm_rel() -> Vector3:
	var h = player.hands[swing_hand]
	return player.rig_basis * (h.local - player.head_local)


## Pumping: the rope holds your hand, so when your hand moves toward you (or
## you lean) your body goes the other way; the part of that across the rope
## pushes the swing. Slow moves don't count. Also remembers the last moment
## of it for the fling.
func _pump(dt: float, a: Vector3) -> void:
	var rel := _arm_rel()
	var n := arm_p.size()
	if n > 0 and player.yaw == arm_yaw:
		var d_rel := rel - arm_p[n - 1]
		var sp := d_rel.length() / maxf(dt, 1e-4)
		if sp > PUMP_DEAD:
			var push := -d_rel * ((sp - PUMP_DEAD) / sp)
			var dn := (swing_p - a).normalized()
			push -= dn * push.dot(dn)
			swing_v += push * PUMP
			if swing_v.length() > SWING_MAX:
				swing_v = swing_v.normalized() * SWING_MAX
	elif n > 0:
		# (you snap-turned: start over)
		_arm_reset()
	arm_yaw = player.yaw
	arm_t.append(clock)
	arm_p.append(rel)
	while arm_t.size() > 2 and clock - arm_t[1] >= VRPlayer.VEL_WINDOW:
		arm_t.remove_at(0)
		arm_p.remove_at(0)


## How fast your body was moving from your own pull (not the swing) over the
## last moment: the opposite of your hand's motion.
func _arm_vel() -> Vector3:
	var n := arm_p.size()
	if n < 2:
		return Vector3.ZERO
	var t := arm_t[n - 1] - arm_t[0]
	if t < 1e-3:
		return Vector3.ZERO
	return -(arm_p[n - 1] - arm_p[0]) / t


## The ropes themselves: a little chain each, swaying, pulled taut by you and
## pushed aside by your head and body (when you're in the world: push_body).
func _simulate(dt: float, now: float, push_body: bool) -> void:
	var g := Vector3(0, -9.8, 0) * dt * dt
	var head := player.head
	var body := player.body_pos
	if real != null and real.on:
		real.simulate(dt, push_body)
	for r in range(defs.size()):
		if _is_real(r):
			continue
		var p: PackedVector3Array = pts[r]
		var o: PackedVector3Array = old[r]
		var wind := Vector3(sin(now * 0.7 + r), 0, cos(now * 0.53 + r * 2.0)) * 0.02 * dt * dt
		for i in range(1, SEGS + 1):
			var cur := p[i]
			p[i] = cur + (cur - o[i]) * 0.985 + g + wind
			o[i] = cur
		var seg_len := _len(r) / SEGS
		# pinned points: where you hold it, and where anyone else in the room does
		var pins := {}
		if r == swing_rope:
			pins[clampi(int(round(swing_s / seg_len)), 1, SEGS)] = swing_p + catch_off
		for h in others + hooks:
			if int(h[0]) == r:
				var hi := clampi(int(round(float(h[1]) / seg_len)), 1, SEGS)
				if not pins.has(hi):
					pins[hi] = h[2]
		for _it in range(4):
			p[0] = _anchor(r)
			for hi in pins:
				p[hi] = pins[hi]
			for i in range(SEGS):
				# the anchor and the points held are pinned: only the free ends move
				var pin_a := i == 0 or pins.has(i)
				var pin_b := pins.has(i + 1)
				if pin_a and pin_b:
					continue
				var d := p[i + 1] - p[i]
				var l := maxf(d.length(), 1e-5)
				var fix := d * (1.0 - seg_len / l) * 0.5
				if pin_a:
					p[i + 1] -= fix * 2.0
				elif pin_b:
					p[i] += fix * 2.0
				else:
					p[i] += fix
					p[i + 1] -= fix
			for i in range(1, SEGS + 1):
				if pins.has(i):
					continue
				if push_body:
					p[i] = _push_out(p[i], head, HEAD_PUSH)
					p[i] = _push_out(p[i], body, BODY_PUSH)
				for k in range(0, other_bodies.size() - 1, 2):
					p[i] = _push_out(p[i], other_bodies[k], HEAD_PUSH)
					p[i] = _push_out(p[i], other_bodies[k + 1], BODY_PUSH)
		p[0] = _anchor(r)
		for hi in pins:
			p[hi] = pins[hi]
		pts[r] = p
		old[r] = o


## Point q moved out of the ball (centre c, radius rad) if it's inside.
static func _push_out(q: Vector3, c: Vector3, rad: float) -> Vector3:
	var d := q - c
	var l := d.length()
	if l >= rad or l < 1e-5:
		return q
	return c + d * (rad / l)


func _draw() -> void:
	for r in range(defs.size()):
		if _is_real(r):
			continue
		var p: PackedVector3Array = pts[r]
		var list: Array = segs[r]
		for i in range(SEGS):
			var a := p[i]
			var b := p[i + 1]
			var d := b - a
			var l := maxf(d.length(), 1e-4)
			# scaled along the piece itself (Basis.scaled() would stretch it along
			# the world's up instead, which bends a swinging rope out of shape)
			(list[i] as MeshInstance3D).global_transform = Transform3D(Basis(Quaternion(Vector3.UP, d / l)) * Basis.from_scale(Vector3(1, l + 0.02, 1)), (a + b) * 0.5)
		(list[SEGS] as MeshInstance3D).global_position = p[SEGS]
