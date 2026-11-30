class_name Ropes
extends Node3D
## Swinging ropes: they hang from the Meadow's big tree branches (right above
## the step boulders) and from under the Great Shroom's cap. Hold grip near
## one to grab it: you hang from it and swing like a pendulum, so run or jump
## onto it to swing harder. Grab higher with your other hand to climb, grab
## another rope to swing across, let go to fling off.

const SEGS := 10
const GRAB_R := 0.2
const RADIUS := 0.048
## anchor (under a branch end or the cap), rope length
const ROPES := [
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


func setup(p_player: VRPlayer, p_phys: Phys, p_sfx: Sfx) -> void:
	player = p_player
	phys = p_phys
	sfx = p_sfx
	var vine := Level.lambert(Color("#7a5532"))
	var knot_mat := Level.lambert(Color("#5e3f22"))
	for r in ROPES:
		var a: Vector3 = r[0]
		var length: float = r[1]
		var p := PackedVector3Array()
		for i in range(SEGS + 1):
			p.append(a + Vector3(0, -length * i / SEGS, 0))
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
	_draw()


func _grip(side: int) -> float:
	var k := "%d:grip" % side
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c.get_float(&"grip") if c != null else 0.0


func _len(r: int) -> float:
	return ROPES[r][1]


func _anchor(r: int) -> Vector3:
	return ROPES[r][0]


func update(dt: float, now: float) -> void:
	if not enabled or player.room_mode or player.pinned or player.needs_spawn:
		_let_go_all(false)
		_simulate(dt, now)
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
			swing_p += player.rope_push
			swing_v = player.rope_vel_after
		swing_v += Vector3(0, -9.8, 0) * dt
		swing_v *= maxf(0.0, 1.0 - 0.12 * dt)
		swing_p += swing_v * dt
		var a := _anchor(swing_rope)
		var d := swing_p - a
		var l := d.length()
		if l > swing_s:
			# the rope is taut: keep to its length, lose the outward motion
			var dn := d / l
			swing_p = a + dn * swing_s
			var out := swing_v.dot(dn)
			if out > 0.0:
				swing_v -= dn * out
		player.rope_on = true
		player.rope_hand = swing_hand
		player.rope_point = swing_p
		player.rope_vel = swing_v
	else:
		player.rope_on = false
	_simulate(dt, now)
	_draw()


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
	for r in range(ROPES.size()):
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
	sfx.tap("wood", 0.5, h.pos)
	# take hold with this hand if it's the first, higher up (climbing) or on
	# another rope (swinging across)
	if swing_rope < 0 or best != swing_rope or held_s[side] < swing_s:
		var first := swing_rope < 0
		swing_rope = best
		swing_hand = side
		swing_s = held_s[side]
		var a := _anchor(best)
		var dir: Vector3 = h.pos - a
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.DOWN
		swing_p = a + dir * swing_s
		if first:
			# keep the run-up: whatever speed you had swings you
			swing_v = player.vel.limit_length(9.0)


func _let_go(side: int) -> void:
	held[side] = -1
	if side != swing_hand:
		return
	var other := 1 - side
	if held[other] >= 0:
		# the other hand still holds on: hang from it now
		swing_rope = held[other]
		swing_hand = other
		swing_s = held_s[other]
		var a := _anchor(swing_rope)
		var dir: Vector3 = player.hands[other].pos - a
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.DOWN
		swing_p = a + dir * swing_s
	else:
		_release(true)


func _let_go_all(fling: bool) -> void:
	held = [-1, -1]
	if swing_rope >= 0:
		_release(fling)


## Off the rope: fly on with the swing's speed.
func _release(fling: bool) -> void:
	swing_rope = -1
	swing_hand = -1
	player.rope_on = false
	if fling:
		player.vel = swing_v * 1.1
		player.hist_n = 0
		if swing_v.length() > 4.0:
			sfx.whoosh_up()


## The ropes themselves: a little chain each, swaying, pulled taut by you.
func _simulate(dt: float, now: float) -> void:
	var g := Vector3(0, -9.8, 0) * dt * dt
	for r in range(ROPES.size()):
		var p: PackedVector3Array = pts[r]
		var o: PackedVector3Array = old[r]
		var wind := Vector3(sin(now * 0.7 + r), 0, cos(now * 0.53 + r * 2.0)) * 0.02 * dt * dt
		for i in range(1, SEGS + 1):
			var cur := p[i]
			p[i] = cur + (cur - o[i]) * 0.985 + g + wind
			o[i] = cur
		var seg_len := _len(r) / SEGS
		var hold_i := -1
		if r == swing_rope:
			hold_i = clampi(int(round(swing_s / seg_len)), 1, SEGS)
		for _it in range(4):
			p[0] = _anchor(r)
			if hold_i > 0:
				p[hold_i] = swing_p
			for i in range(SEGS):
				var d := p[i + 1] - p[i]
				var l := maxf(d.length(), 1e-5)
				var fix := d * (1.0 - seg_len / l) * 0.5
				if i == 0:
					p[i + 1] -= fix * 2.0
				elif i + 1 == hold_i:
					p[i] += fix * 2.0
				elif i == hold_i:
					p[i + 1] -= fix * 2.0
				else:
					p[i] += fix
					p[i + 1] -= fix
		p[0] = _anchor(r)
		if hold_i > 0:
			p[hold_i] = swing_p
		pts[r] = p
		old[r] = o


func _draw() -> void:
	for r in range(ROPES.size()):
		var p: PackedVector3Array = pts[r]
		var list: Array = segs[r]
		for i in range(SEGS):
			var a := p[i]
			var b := p[i + 1]
			var d := b - a
			var l := maxf(d.length(), 1e-4)
			(list[i] as MeshInstance3D).global_transform = Transform3D(Basis(Quaternion(Vector3.UP, d / l)).scaled(Vector3(1, l + 0.02, 1)), (a + b) * 0.5)
		(list[SEGS] as MeshInstance3D).global_position = p[SEGS]
