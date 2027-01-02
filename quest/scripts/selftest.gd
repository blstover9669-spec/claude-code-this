extends RefCounted
## Headless self-test: replays the scripted locomotion checks and bot
## simulations used to validate the web build, and times GDScript costs.

const DT := 1.0 / 90.0

var m
var P: VRPlayer
var now := 1000.0


## (build 89) Free ground to do things on: the freest place there is (nothing
## over it, and 6 m ahead free too), at this height.
var open_at := Vector3.INF


func _open(at: Vector3) -> Vector3:
	if open_at == Vector3.INF:
		var ph: Phys = m.level.phys
		var best := 0.0
		for gx in range(-20, 21):
			for gz in range(-14, 21):
				if Vector2(gx, gz).length() > 20.5 or Vector2(gx, gz - 6.0).length() > 21.0:
					continue
				var free := 4.0
				for q in [Vector3(0, 0.6, 0), Vector3(0, 1.4, 0), Vector3(0, 3.0, 0), Vector3(0, 5.0, 0), Vector3(0, 7.0, 0), Vector3(0, 10.0, 0), Vector3(0, 1.0, -2), Vector3(0, 1.0, -4), Vector3(0, 1.0, -6)]:
					var p := Vector3(gx, 0, gz) + (q as Vector3)
					var d := ph.sdf(p.x, p.y, p.z, ph.gather(p.x, p.y, p.z, 4.0))
					if d < p.y - 0.06:
						free = minf(free, d)
				if free > best:
					best = free
					open_at = Vector3(gx, 0, gz)
		print("free ground at ", open_at, ": ", snappedf(best, 0.01), " m around")
	return Vector3(open_at.x, at.y, open_at.z)


func _reset(spawn: Vector3) -> void:
	P.spawn_point = spawn
	P.head_local = Vector3(0, 1.6, 0)
	P.head_basis_local = Basis.IDENTITY
	P.hands[0].local = Vector3(-0.2, 0.9, -0.2)
	P.hands[1].local = Vector3(0.2, 0.9, -0.2)
	for h in P.hands:
		h.basis_local = Basis.IDENTITY
		h.contact = false
	P.needs_spawn = true
	P.vel = Vector3.ZERO
	P.update_vr(DT, now)
	now += DT


func _steps(seconds: float, fn: Callable) -> void:
	var n := int(round(seconds / DT))
	for i in range(n):
		fn.call(i * DT)
		P.update_vr(DT, now)
		now += DT


## Punch a key in the dark room with the right hand, then pull back.
func _tap_key(w: Wardrobe, id: String) -> bool:
	var k = w.find_key(id)
	if k == null:
		return false
	var mesh: MeshInstance3D = k["mesh"]
	# (from where it rests)
	P.update_room(DT, now)
	w.update(DT, now)
	now += DT
	var face: Vector3 = mesh.global_position + w.panel.global_transform.basis.z * (Wardrobe.KEY_D * 0.5 + 0.02)
	P.hands[1].local = P.rig_basis.inverse() * (face - P.rig_pos)
	for i in range(3):
		P.update_room(DT, now)
		w.update(DT, now)
		now += DT
	P.hands[1].local = Vector3(0.25, 0.9, -0.1)
	for i in range(3):
		P.update_room(DT, now)
		w.update(DT, now)
		now += DT
	now += 0.25
	# (P2: a name's looked at for a second)
	while w.looking >= 0.0:
		NameCheck.ready()
		w.update(DT, now)
		now += DT
	return true


## Keep the right hand on a key for a while (holding a pill to buy), then let go.
func _hold_key(w: Wardrobe, id: String, secs: float) -> void:
	var k = w.find_key(id)
	if k == null:
		return
	var mesh: MeshInstance3D = k["mesh"]
	# (from where it rests)
	P.update_room(DT, now)
	w.update(DT, now)
	now += DT
	var face: Vector3 = mesh.global_position + w.panel.global_transform.basis.z * (Wardrobe.KEY_D * 0.5 + 0.02)
	P.hands[1].local = P.rig_basis.inverse() * (face - P.rig_pos)
	for i in range(int(secs / DT)):
		P.update_room(DT, now)
		w.update(DT, now)
		now += DT
	P.hands[1].local = Vector3(0.25, 0.9, -0.1)
	for i in range(3):
		P.update_room(DT, now)
		w.update(DT, now)
		now += DT
	now += 0.25


## (build 93) One stroke of someone swimming: both arms out in front, then a
## sweep round and back (t: seconds; `every`: how long a whole one takes).
func _stroke(t: float, every := 1.15, down := 0.0) -> void:
	var k := fposmod(t, every) / every
	var at := [[0.0, Vector3(0.10, -0.26, -0.22)], [0.40, Vector3(0.08, -0.22, -0.68)], [0.70, Vector3(0.60, -0.30, -0.10)], [1.0, Vector3(0.10, -0.26, -0.22)]]
	var q := Vector3.ZERO
	for i in range(3):
		if k >= at[i][0]:
			q = (at[i][1] as Vector3).lerp(at[i + 1][1], smoothstep(0.0, 1.0, (k - at[i][0]) / (float(at[i + 1][0]) - at[i][0])))
	for h in P.hands:
		h.local = P.head_local + P.head_basis_local * Vector3(q.x * (-1.0 if h.side == 0 else 1.0), q.y - down, q.z)


## Put into the pool: eyes at this height, looking this way (0: along -z).
func _dunk(x: float, y: float, z: float, yaw := 0.0) -> void:
	_reset(Vector3(x, y, z))
	P.yaw = yaw
	P.rig_basis = Basis(Vector3.UP, yaw)
	P.rig_pos = Vector3(x, y, z) - P.rig_basis * P.head_local
	P._update_head()
	P.reset_hands()
	for h in P.hands:
		h.was_local = h.local


## The water you can swim in: a real hole, you float, swim, dive, get out; the
## keys; the bots; the look and the sound under water.
func _swim_check() -> Dictionary:
	var res := {}
	var lv: Level = m.level
	var ph: Phys = lv.phys
	var c := Pool.mid
	res["pool"] = [snappedf(Pool.roll * 2.0 + Pool.rim * 2.0, 0.01), snappedf(Pool.rim * 2.0, 0.01), snappedf(Pool.top - Pool.bed(c.x, c.y), 0.01)]
	res["same_numbers_as_the_map"] = lv.data["places"]["pool"] == Pool.PLACE
	# the hole: solid where its bed is, open over it, and flat ground round it
	var worst := 0.0
	var open := true
	for i in range(60):
		var a := i * 2.399
		var f := sqrt((i + 0.5) / 60.0) * 0.97
		var x := c.x + signf(cos(a)) * Pool.roll * f + cos(a) * Pool.rim * f
		var z := c.y + sin(a) * Pool.rim * f
		var b := Pool.bed(x, z)
		var lst := ph.gather(x, b, z, 1.0)
		worst = maxf(worst, absf(ph.sdf(x, b, z, lst)))
		open = open and ph.sdf(x, (b + Pool.top) * 0.5, z, lst) > 0.02 and ph.sdf(x, b - 0.1, z, lst) < -0.01
	res["bed_off"] = snappedf(worst, 0.001)
	res["solid_where_its_bed_is"] = worst < 0.01 and open
	var flat := 0.0
	for i in range(40):
		var a := i / 40.0 * TAU
		var x := c.x + signf(cos(a)) * Pool.roll + cos(a) * (Pool.rim + 0.9)
		var z := c.y + sin(a) * (Pool.rim + 0.9)
		# (not where the stream runs out of it)
		if Pool.over(x, z, 0.3):
			continue
		flat = maxf(flat, absf(ph.sdf_one(0, x, 0.0, z)))
	res["flat_ground_round_it"] = flat < 0.01
	# the bed you see is the one you feel, and the ground's cut open over it
	var bm: PackedVector3Array = (lv.meshes["world_bed"] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var off := 0.0
	for q in bm:
		off = maxf(off, absf(ph.sdf(q.x, q.y, q.z, ph.gather(q.x, q.y, q.z, 0.5))) if q.y < -0.02 else 0.0)
	res["bed_looks_off"] = snappedf(off, 0.001)
	res["bed_looks_like_it_feels"] = off < 0.05
	var covered := 0
	var rimless := 0
	for i in range(0, lv.solid_verts.size(), 3):
		var a := lv.solid_verts[i]
		var b := lv.solid_verts[i + 1]
		var d := lv.solid_verts[i + 2]
		if maxf(absf(a.y), maxf(absf(b.y), absf(d.y))) > 0.002 or lv.solid_norms[i].y < 0.99:
			continue
		var area := (b - a).cross(d - a).length() * 0.5
		if area < 1e-6 or Vector2(a.x, a.z).distance_to(c) > 14.0:
			continue
		var q := (a + b + d) / 3.0
		if Pool.over(q.x, q.z, -0.03) and Pool.bed(q.x, q.z) < -0.12:
			covered += 1
		else:
			rimless += 1
	res["ground_is_cut_open"] = covered == 0 and rimless > 30
	# dropped in from 2 m up: you come up, and float with your eyes just over it
	_dunk(c.x, 2.0, c.y)
	var low := [9.0]
	_steps(12.0, func(_t: float) -> void: low[0] = minf(low[0], P.head.y))
	res["float"] = [snappedf(low[0], 0.01), snappedf(P.head.y - Pool.top, 0.01), snappedf(P.vel.length(), 0.01)]
	res["you_float"] = absf(P.head.y - Pool.top - 0.15) < 0.04 and P.vel.length() < 0.05 and P.in_water > 0.6
	res["you_went_under_first"] = low[0] < Pool.top
	# along the pool with easy strokes, from one end towards the other
	# (the new map's: not from where the stream runs out)
	var l := Pool.roll + Pool.rim - 0.7 if not Pool.stream else 0.9
	_dunk(c.x - l, Pool.top + 0.15, c.y, -PI * 0.5)
	var at0 := P.head
	var fast := [0.0]
	_steps(3.0, func(t: float) -> void:
		_stroke(t)
		fast[0] = maxf(fast[0], P.vel.length()))
	res["swim_3s"] = [snappedf(P.head.x - at0.x, 0.01), snappedf(absf(P.head.z - at0.z), 0.01), snappedf(fast[0], 0.01), snappedf(P.head.y - Pool.top, 0.01)]
	res["you_swim_where_you_look"] = P.head.x - at0.x > 1.6 and absf(P.head.z - at0.z) < 0.3 and fast[0] < 4.5
	# (hands held still: you stop)
	_dunk(c.x, Pool.top + 0.15, c.y)
	P.vel = Vector3(1.5, 0, 0)
	_steps(2.5, func(_t: float) -> void: pass)
	res["you_slow_down"] = P.vel.length() < 0.25
	# head down and pull: you dive; then you come up again by yourself
	_dunk(c.x, Pool.top + 0.15, c.y)
	P.head_basis_local = Basis(Vector3.RIGHT, -1.25)
	var deepest := [9.0]
	var hit := [0.0]
	_steps(4.0, func(t: float) -> void:
		_stroke(t)
		deepest[0] = minf(deepest[0], P.head.y))
	res["dive"] = [snappedf(Pool.top - deepest[0], 0.01), snappedf(Pool.top - (Pool.bed(c.x, c.y)), 0.01)]
	res["you_dive"] = Pool.top - deepest[0] > 1.1
	res["not_through_the_bed"] = deepest[0] > Pool.bed(c.x, c.y) + VRPlayer.HEAD_R - 0.03
	P.head_basis_local = Basis.IDENTITY
	for h in P.hands:
		h.local = Vector3(0.2 * (-1.0 if h.side == 0 else 1.0), 0.9, -0.2)
	_steps(9.0, func(_t: float) -> void: pass)
	res["up_again"] = [snappedf(P.head.y - Pool.top, 0.01), snappedf(P.head.x - c.x, 0.01), snappedf(P.head.z - c.y, 0.01), snappedf(P.vel.length(), 0.01)]
	res["you_come_up"] = absf(P.head.y - Pool.top - 0.15) < 0.08
	# a jump from the top of the waterfall: the water catches you
	_dunk(c.x, 6.0, c.y)
	P.vel = Vector3(0, -2.0, 0)
	low[0] = 9.0
	hit[0] = 0.0
	_steps(3.0, func(_t: float) -> void:
		low[0] = minf(low[0], P.head.y)
		if P.head.y < Pool.bed(P.head.x, P.head.z) + 0.3:
			hit[0] = maxf(hit[0], -P.vel.y))
	res["high_dive"] = [snappedf(Pool.top - low[0], 0.01), snappedf(hit[0], 0.01)]
	res["the_water_catches_you"] = hit[0] < 1.0
	# out again: hands on the edge, pull
	var side := c.x + Pool.roll + Pool.rim
	_dunk(side - 0.55, Pool.top + 0.15, c.y, -PI * 0.5)
	var up := 0
	var out := false
	for go in range(5):
		_steps(0.35, func(t: float) -> void:
			for h in P.hands:
				var s := -1.0 if h.side == 0 else 1.0
				h.local = P.head_local + Vector3(0.24 * s, 0.05, -0.30).lerp(Vector3(0.24 * s, -0.12 + 0.2, -0.78), t / 0.35))
		_steps(0.20, func(t: float) -> void:
			for h in P.hands:
				var s := -1.0 if h.side == 0 else 1.0
				h.local = P.head_local + Vector3(0.24 * s, 0.08, -0.78).lerp(Vector3(0.24 * s, -0.30, -0.72), t / 0.20))
		_steps(0.30, func(t: float) -> void:
			for h in P.hands:
				var s := -1.0 if h.side == 0 else 1.0
				h.local = P.head_local + Vector3(0.24 * s, -0.30, -0.72).lerp(Vector3(0.24 * s, -0.75, 0.10), t / 0.30))
		up += 1
		if P.head.x > side + 0.25 and P.head.y > 0.0:
			out = true
			break
	_steps(1.0, func(_t: float) -> void:
		for h in P.hands:
			h.local = P.head_local + Vector3(0.3 * (-1.0 if h.side == 0 else 1.0), -0.5, -0.1))
	res["climb_out"] = [up, snappedf(P.head.x - side, 0.01), snappedf(P.head.y, 0.01)]
	res["you_get_out"] = out and not Pool.over(P.head.x, P.head.z) and P.head.y > 0.1
	res["dry_again"] = P.in_water == 0.0
	# no water anywhere else (a room that's somewhere on its own)
	_dunk(c.x, Pool.top + 0.15, c.y)
	P.phys_only = PackedInt32Array([1])
	P.update_vr(DT, now)
	res["no_water_in_the_vents"] = P.in_water == 0.0
	P.phys_only = PackedInt32Array()
	# with the keys: across it, down, up, and out at the other side
	var inp := {"fwd": 1.0, "strafe": 0.0, "jump": false, "sprint": false, "down": false, "reach": false, "yaw": -PI * 0.5, "pitch": 0.0}
	P.needs_spawn = false
	P.room_mode = false
	P.desk_was_room = false
	P.desk_body = Vector3(c.x - l + 0.4 * float(not Pool.stream), Pool.top - 0.2, c.y)
	P.vel = Vector3.ZERO
	var keys := func(secs: float) -> void:
		for i in range(int(secs / DT)):
			P.update_desktop(DT, now, inp)
			now += DT
	inp["fwd"] = 0.0
	keys.call(3.0)
	res["keys_float"] = absf(P.head.y - Pool.top - 0.15) < 0.05
	inp["fwd"] = 1.0
	var x0 := P.head.x
	keys.call(1.2)
	res["keys"] = [snappedf(P.head.x - x0, 0.01), snappedf(P.head.y - Pool.top, 0.01)]
	res["keys_swim"] = P.head.x - x0 > 1.4 and absf(P.head.y - Pool.top - 0.15) < 0.12
	inp["fwd"] = 0.0
	inp["down"] = true
	keys.call(1.6)
	res["keys_dive"] = Pool.top - P.head.y > 0.9
	inp["down"] = false
	inp["jump"] = true
	keys.call(2.0)
	res["keys_up"] = P.head.y > Pool.top
	inp["jump"] = false
	inp["fwd"] = 1.0
	var took := 0.0
	while took < 8.0 and not (P.head.x > side + 0.3 and P.in_water == 0.0):
		keys.call(0.1)
		took += 0.1
	keys.call(0.4)
	res["keys_out"] = snappedf(took, 0.1)
	res["keys_get_out"] = took < 5.0 and P.head.y > 0.3 and not Pool.over(P.head.x, P.head.z)
	# no glowshroom grows in it, wherever they grow
	var gl: Glowshrooms = m.glowshrooms
	var wet_ones := 0
	var spots := [gl.nav.nearest(c.x, 0.4, c.y + 5.0), gl.nav.nearest(c.x + 5.0, 0.4, c.y), gl.nav.nearest(c.x - 5.0, 0.4, c.y + 4.0)]
	for i in range(300):
		gl._plant(gl.shrooms[0], spots[i % 3])
		wet_ones += int(Pool.over(gl.shrooms[0]["pos"].x, gl.shrooms[0]["pos"].z))
	for i in gl.nav.good_list:
		if gl.nav.nkind[i] == 0:
			gl._plant(gl.shrooms[0], i)
			wet_ones += int(Pool.over(gl.shrooms[0]["pos"].x, gl.shrooms[0]["pos"].z))
	res["no_shroom_in_the_water"] = wet_ones == 0
	res["bots"] = _swim_bots()
	if Pool.stream:
		res["river"] = _river()
	return res


## (build 94) The stream: it draws you in from the pool, carries you along it
## (under the bridge), and leaves you at its end, before the island's edge. You
## can hold on, swim against it and get out; bots get across.
func _river() -> Dictionary:
	var res := {}
	var ph: Phys = m.level.phys
	var ln := Pool.line
	var n := ln.size()
	var last := ln[n - 1]
	res["river"] = [n, snappedf(Vector2(last.x, last.y).length(), 0.01), snappedf(Pool.half, 0.01), Pool.speed]
	# as solid as it should be: open where the water is, solid under its bed
	var worst := 0.0
	var open := true
	for i in range(1, n - 1):
		for u in [-0.7, -0.35, 0.0, 0.35, 0.7]:
			var dir := (ln[i + 1] - ln[i - 1]).normalized()
			var q: Vector2 = ln[i] + Vector2(-dir.y, dir.x) * (float(u) * Pool.half)
			var b := Pool.bed(q.x, q.y)
			worst = maxf(worst, absf(ph.sdf(q.x, b, q.y, ph.gather(q.x, b, q.y, 0.6))) if b < -0.1 else 0.0)
			if b < -0.4:
				open = open and ph.sdf(q.x, b * 0.5, q.y, ph.gather(q.x, b * 0.5, q.y, 0.6)) > 0.05
	res["bed_off"] = snappedf(worst, 0.001)
	res["a_real_trench"] = worst < 0.03 and open
	# hands off: from just inside the pool to its end
	_dunk(ln[0].x + 0.5, Pool.top + 0.15, ln[0].y - 0.5)
	for h in P.hands:
		h.local = P.head_local + Vector3(0.2 * (-1.0 if h.side == 0 else 1.0), -0.35, -0.2)
	var far := [0.0]
	var fast := [0.0]
	var when := [0.0]
	var side := [0.0]
	var low := [9.0]
	_steps(25.0, func(t: float) -> void:
		var h2 := Vector2(P.head.x, P.head.z)
		if h2.distance_to(last) < 1.4 and when[0] == 0.0:
			when[0] = t
		if when[0] == 0.0:
			fast[0] = maxf(fast[0], Vector2(P.vel.x, P.vel.z).length())
			if Pool.canal(P.head.x, P.head.z).x < 5.0 and h2.distance_to(ln[0]) > 1.0:
				side[0] = maxf(side[0], Pool.canal(P.head.x, P.head.z).x)
		low[0] = minf(low[0], P.head.y))
	var r := Vector2(P.head.x, P.head.z).length()
	res["ride"] = {"secs": snappedf(when[0], 0.1), "fastest": snappedf(fast[0], 0.01), "off_the_middle": snappedf(side[0], 0.01), "ends_at": [snappedf(r, 0.01), snappedf(P.head.y, 0.01)], "speed_then": snappedf(P.vel.length(), 0.01)}
	res["it_carries_you"] = when[0] > 3.0 and when[0] < 14.0 and fast[0] > 1.2 and fast[0] < 2.6
	res["in_its_middle"] = side[0] < Pool.half * 0.75
	res["and_leaves_you_at_the_end"] = r > 21.2 and r < 23.6 and P.vel.length() < 0.1 and P.head.y > 0.0 and low[0] > -0.4
	# holding on to the bank: you stay
	var i0 := n / 2
	var d0 := (ln[i0 + 1] - ln[i0]).normalized()
	var bank := Vector3(-d0.y, 0, d0.x)
	_dunk(ln[i0].x, Pool.top + 0.15, ln[i0].y)
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.35, -0.2)
	_steps(0.35, func(t: float) -> void:
		P.hands[1].local = P.head_local + (bank * 0.5 + Vector3(0, 0.12, 0)).lerp(bank * 1.12 + Vector3(0, -0.14, 0), minf(t / 0.25, 1.0)))
	var held := P.hands[1].contact
	var p0 := P.head
	_steps(2.0, func(_t: float) -> void: pass)
	res["held"] = [held, snappedf(P.head.distance_to(p0), 0.01)]
	res["you_can_hold_on"] = held and P.hands[1].contact and P.head.distance_to(p0) < 0.12
	# against it, with hard strokes: you get up it, slowly
	_dunk(ln[i0].x, Pool.top + 0.15, ln[i0].y, atan2(d0.x, d0.y))
	p0 = P.head
	_steps(4.0, func(t: float) -> void: _stroke(t, 0.62))
	var up := -Vector2(P.head.x - p0.x, P.head.z - p0.z).dot(d0)
	res["against_it"] = snappedf(up, 0.01)
	res["you_can_swim_up_it"] = up > 0.15
	# under the bridge with your head under water or not: it's not in the way
	res["under_the_bridge"] = when[0] > 0.0
	# in the pool, away from it, the water's still
	res["still_in_the_pool"] = Pool.flow(Vector3(Pool.mid.x, 0, Pool.mid.y)) == Vector3.ZERO and Pool.flow(Vector3(Pool.mid.x + 2.0, 0, Pool.mid.y - 1.0)) == Vector3.ZERO
	# a bot gets from one side to the other
	var nav: Nav = m.level.nav
	var b: Bot = m.bots[0]
	var was := [b.pos, b.active, b.intent, b.intent_node]
	b.set_active(true)
	b.puppet = false
	b.stun_until = 0.0
	var q0 := Vector2(ln[i0].x, ln[i0].y)
	var from := nav.nearest(q0.x + bank.x * 2.6, 0.4, q0.y + bank.z * 2.6)
	var to := nav.nearest(q0.x - bank.x * 2.6, 0.4, q0.y - bank.z * 2.6)
	var times := []
	for t in range(2):
		b.place_at(from if t == 0 else to)
		b.vel = Vector3.ZERO
		b.has_path = false
		b.goal = -1
		b.intent = "goto"
		b.intent_node = to if t == 0 else from
		var s := 0.0
		var there := nav.pos(b.intent_node)
		while s < 20.0 and Vector2(b.pos.x - there.x, b.pos.z - there.z).length() > 1.0:
			Bot.replans_left = 2
			b.update(DT, now)
			now += DT
			s += DT
		times.append(snappedf(s, 0.1))
	res["bot_across"] = [nav.pos(from).distance_to(nav.pos(to)), times]
	res["bots_get_across"] = times.max() < 15.0
	b.pos = was[0]
	b.vel = Vector3.ZERO
	b.intent = was[2]
	b.intent_node = was[3]
	b.set_active(was[1])
	return res


## Bots and the pool: no way of theirs goes through it, one that falls in gets
## out by itself, one that's after you comes in and gets you, and what's under
## the water (your head too) looks and sounds like it.
func _swim_bots() -> Dictionary:
	var res := {}
	var nav: Nav = m.level.nav
	var c := Pool.mid
	var through := 0
	for ei in range(nav.e_from.size()):
		if nav.e_jump[ei] == 1 or nav.e_cost[ei] == INF:
			continue
		var a := nav.pos(nav.e_from[ei])
		var b := nav.pos(nav.e_to[ei])
		if a.y > 1.5 or b.y > 1.5 or a.y < -1.0:
			continue
		for k in range(21):
			var q := a.lerp(b, k / 20.0)
			if Pool.over(q.x, q.z, 0.1):
				through += 1
				break
	res["no_way_through_it"] = through == 0
	# all round it, every spot still gets to every other one
	var round_ := PackedInt32Array()
	for i in nav.good_list:
		var q := nav.pos(i)
		if q.y < 1.0 and Vector2(q.x, q.z).distance_to(c) < 9.0:
			round_.append(i)
	var cut := 0
	for i in round_:
		nav.find_path(round_[0], i)
		cut += 0 if nav.path_ok else 1
		nav.find_path(i, round_[0])
		cut += 0 if nav.path_ok else 1
	res["ways_round_it"] = cut == 0 and round_.size() > 6
	var b: Bot = m.bots[0]
	var was := [b.pos, b.active, b.intent, b.target]
	b.set_active(true)
	b.puppet = false
	b.set_alive(true)
	b.stun_until = 0.0
	b.intent = "wander"
	b.target = null
	var out := []
	for t in range(3):
		b.pos = Vector3(c.x + (t - 1) * 1.2, Pool.top - 0.4 * t, c.y)
		b.vel = Vector3.ZERO
		b.jumping = false
		b.ground_time = -10.0
		b.has_path = false
		b.wander_node = -1
		var s := 0.0
		var wet := false
		while s < 14.0:
			Bot.replans_left = 2
			b.update(DT, now)
			now += DT
			s += DT
			wet = wet or b.swims
			if wet and not Pool.over(b.pos.x, b.pos.z, 0.2) and b.is_grounded(now):
				break
		out.append(snappedf(s, 0.1) if wet else -1.0)
	res["out_in"] = out
	res["they_get_out"] = out.max() < 13.0 and out.min() > 0.0
	# you're down at the bottom, it's after you from the grass
	_dunk(c.x, Pool.bed(c.x, c.y) + 0.5, c.y)
	var who := {}
	for k in ["it", "alive"]:
		who[k] = P.get(k)
	b.place_at(nav.nearest(c.x + Pool.roll + Pool.rim + 2.0, 0.4, c.y))
	b.intent = "chase"
	b.target = P
	b.path_failed = false
	var s2 := 0.0
	var best := 99.0
	while s2 < 15.0 and best > 0.7:
		Bot.replans_left = 2
		P.vel = Vector3.ZERO
		P.rig_pos = Vector3(c.x, Pool.bed(c.x, c.y) + 0.6, c.y) - P.rig_basis * P.head_local
		P.update_vr(DT, now)
		b.update(DT, now)
		now += DT
		s2 += DT
		best = minf(best, b.pos.distance_to(P.body_pos))
	res["got_you_in"] = [snappedf(s2, 0.1), snappedf(best, 0.01)]
	res["it_comes_after_you"] = best < 0.75
	b.pos = was[0]
	b.vel = Vector3.ZERO
	b.intent = was[2]
	b.target = was[3]
	b.set_active(was[1])
	# under the water: blue, and dull; then everything as before
	var env: Environment = m.level.env
	var fog := [env.fog_light_color, env.fog_depth_begin, env.fog_depth_end]
	var pool: Pool = m.level.pool
	var sfx: Sfx = m.sfx
	pool.lend(Vector3(c.x, Pool.top - 0.6, c.y))
	sfx.under_water(pool.under)
	res["blue_down_there"] = pool.under and env.fog_depth_end == Pool.SEE_TO and env.fog_light_color.b > env.fog_light_color.r * 2.0
	res["dull_down_there"] = AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Sfx"), 1) and AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Music"), 0)
	pool.give_back()
	res["fog_given_back"] = fog == [env.fog_light_color, env.fog_depth_begin, env.fog_depth_end]
	pool.lend(Vector3(c.x, Pool.top + 0.1, c.y))
	sfx.under_water(pool.under)
	res["clear_over_it"] = not pool.under and fog == [env.fog_light_color, env.fog_depth_begin, env.fog_depth_end] and not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Sfx"), 1)
	# a splash, and a ring that's gone again after a while
	pool.were.clear()
	pool.step(DT, {"x": [Vector3(c.x, Pool.top + 0.05, c.y), 1.0]}, sfx, m.fx)
	pool.step(DT, {"x": [Vector3(c.x, Pool.top - 0.05, c.y), 1.0]}, sfx, m.fx)
	res["it_splashes"] = pool.lively and (pool.rings as Array).any(func(q): return q.w > 0.2)
	for i in range(400):
		pool.step(DT, {}, sfx, m.fx)
	res["calm_again"] = not pool.lively and pool.were.is_empty()
	return res


## Cosmetics: Shrooms from rounds; hold a hat's pill 3 s to buy it, tap to wear;
## the Hollow One's badge keeps you black.
func _shop_check() -> Dictionary:
	var res := {}
	var w: Wardrobe = m.wardrobe
	var g: Game = m.game
	var was_human := g.human_active
	m.profile_path = "user://selftest_profile.cfg"
	P.shrooms = 0
	P.owned = PackedStringArray()
	P.set_hat("")
	P.tag_progress = 0
	P.spore_progress = 0
	g.set_human(true)
	var bot: Bot = m.bots[0]
	g.mode_idx = 0
	for i in range(3):
		g._pass_tag(P, bot, now)
	res["tag_x3_gives"] = P.shrooms
	g.mode_idx = 1
	for i in range(3):
		g._infect(P, bot, now)
	res["spore_x3_gives"] = P.shrooms - 2
	for mi in [3, 4]:
		var before_round := P.shrooms
		g.mode_idx = mi
		g.state = "play"
		P.alive = true
		g._end_round("")
		res[("lava" if mi == 3 else "combined") + "_survive_gives"] = P.shrooms - before_round
	g.mode_idx = 0
	g.stop_round(true)
	P.shrooms = 10
	P.head_local = Vector3(0, 1.6, 0)
	P.head_basis_local = Basis.IDENTITY
	P.hands[0].local = Vector3(-0.25, 0.9, -0.1)
	P.hands[1].local = Vector3(0.25, 0.9, -0.1)
	w.enter(false)
	_tap_key(w, "COSMETICS")
	res["view"] = w.view
	res["pill_says"] = (w.cards["horns"]["text"] as Label3D).text
	_tap_key(w, "B:horns")
	res["tap_doesnt_buy"] = not P.owned.has("horns")
	_hold_key(w, "B:horns", 3.3)
	res["hold_3s_buys_and_wears"] = P.owned.has("horns") and P.shrooms == 5 and P.hat == "horns"
	res["pill_after"] = (w.cards["horns"]["text"] as Label3D).text # EQUIPPED
	_hold_key(w, "B:antenna", 3.3)
	res["too_few_for_antenna"] = not P.owned.has("antenna") and P.shrooms == 5
	_tap_key(w, "H:cap")
	res["trying_on_cap"] = P.hat_mesh.visible and P.hat_mesh.mesh == P.hat_models["hatonly_cap"]
	_tap_key(w, "BACK")
	res["try_on_ends"] = P.hat_mesh.mesh == P.hat_models["hatonly_horns"] and P.hat == "horns"
	_tap_key(w, "EXIT")
	var cfg := ConfigFile.new()
	res["saved"] = cfg.load(m.profile_path) == OK and int(cfg.get_value("shop", "shrooms", -1)) == 5 \
		and PackedStringArray(cfg.get_value("shop", "owned", [])).has("horns") and cfg.get_value("shop", "hat", "") == "horns"
	# the badge: pitch black, and the colors are locked until you take it off
	P.badge = true
	P.set_badge_on(true)
	res["badge_makes_black"] = P.color == VRPlayer.BADGE_BLACK and P.body_mat.albedo_color == VRPlayer.BADGE_BLACK
	w.enter(false)
	_tap_key(w, "COLOR")
	var idx_before := P.color_idx
	_tap_key(w, "C5")
	res["badge_locks_color"] = P.color_idx == idx_before and P.color == VRPlayer.BADGE_BLACK
	_tap_key(w, "BACK")
	_tap_key(w, "COSMETICS")
	_tap_key(w, "T:BADGES")
	res["badge_card"] = (w.cards["badge"]["card"]["label"] as Label3D).text
	_tap_key(w, "B:badge")
	res["badge_unequips"] = not P.badge_on and P.color == VRPlayer.COLORS[P.color_idx]
	_tap_key(w, "T:HATS")
	_tap_key(w, "BACK")
	_tap_key(w, "EXIT")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	P.badge = false
	P.shrooms = 0
	P.owned = PackedStringArray()
	P.set_hat("")
	g.set_human(was_human)
	return res


## COMBINED has an IT as well as the spores. When IT and a spore carrier
## touch, whoever's hands got there first decides what happens.
func _combo_check() -> Dictionary:
	var res := {}
	var g: Game = m.game
	var was_human := g.human_active
	g.set_human(false)
	g.mode_idx = 4
	g.start_countdown()
	g._begin_play(now)
	var counts := [0, 0, 0]
	for e in g.ents:
		counts[0] += int(e.it)
		counts[1] += int(e.infected)
		counts[2] += int(e.it and e.infected)
	res["starts_with_one_it_one_spored"] = counts == [1, 1, 0]
	var a: Bot = g.ents[0]
	var b: Bot = g.ents[1]
	var far := Vector3(40, 60, 40)
	var setup := func(a_hand_on_b: bool, b_hand_on_a: bool) -> void:
		a.it = true
		a.infected = false
		b.it = false
		b.infected = true
		a.sph_pos[0] = Vector3(0, 60, 0)
		b.sph_pos[0] = Vector3(0.5, 60, 0)
		a.sph_pos[1] = b.sph_pos[0] if a_hand_on_b else far
		a.sph_pos[2] = far
		b.sph_pos[1] = a.sph_pos[0] if b_hand_on_a else far + Vector3(3, 0, 0)
		b.sph_pos[2] = far + Vector3(3, 0, 0)
	setup.call(true, false)
	g._it_meets_spores(a, b, now)
	res["it_first_tags_carrier"] = b.it and not b.infected and not a.it and not a.infected
	setup.call(false, true)
	g._it_meets_spores(a, b, now)
	res["spores_first_swap"] = b.it and not b.infected and a.infected and not a.it
	setup.call(true, true)
	g._it_meets_spores(a, b, now)
	res["same_moment_it_wins"] = b.it and not b.infected and not a.it and not a.infected
	# the round loop notices them touching
	setup.call(true, false)
	for e in [a, b]:
		e.stun_until = 0.0
		e.immune_until = 0.0
	g._mode_update(DT, now)
	res["noticed_in_play"] = b.it and not a.it
	# IT melts: someone clean becomes IT (never someone spored)
	for e in g.ents:
		e.it = false
		e.infected = e != b and e != g.ents[2]
	b.it = true
	g._knock_out(b, "melted")
	var its := []
	for e in g.ents:
		if e.it:
			its.append(e)
	res["it_passed_to_clean_one"] = its.size() == 1 and its[0] == g.ents[2] and not its[0].infected
	g.stop_round(true)
	g.set_human(was_human)
	return res


## HARD: rounds last 35 s longer, the lava rises 30% faster, and the sky
## stairs (8 clouds up to ~33 m) appear for players and bots. Then a bot-only
## HARD Lava Rise: does anyone make it?
func _hard_check() -> Dictionary:
	var res := {}
	var g: Game = m.game
	var lv: Level = m.level
	var ph: Phys = lv.phys
	var nv: Nav = lv.nav
	var was_human := g.human_active
	g.set_human(false)
	var last := lv.hard_cols.size() - 1
	var ti: int = lv.hard_cols[last]
	var top := Vector3(ph.cx[ti], lv.hard_y[last] + ph.cp[ti * 13 + 1], ph.cz[ti])
	var solid_at_top := func() -> bool:
		return ph.sdf(top.x, top.y - 0.1, top.z, ph.gather(top.x, top.y, top.z, 0.2)) < 0.0
	var stairs: Node3D = lv.get_node("world_hardcloud")
	res["sky_stairs"] = lv.hard_cols.size()
	res["stair_spots_for_bots"] = lv.hard_nodes.size()
	res["top_stair_y"] = snappedf(top.y, 0.1)
	g.difficulty = 1
	lv.set_hard(false)
	res["normal_no_stairs"] = not solid_at_top.call() and nv.ngood[lv.hard_nodes[0]] == 0 and not stairs.visible
	g.cycle_difficulty()
	res["hard_has_stairs"] = g.difficulty == Game.HARD and solid_at_top.call() and nv.ngood[lv.hard_nodes[0]] == 1 and stairs.visible
	g.mode_idx = 3
	g.stop_round(true)
	g.start_countdown()
	var dt := 1.0 / 60.0
	var max_y := 0.0
	var on_stairs := {}
	for s in range(int((g.round_time() + 5.0) / dt)):
		Bot.replans_left = 2
		for b in m.bots:
			b.update(dt, now)
			if b.active and b.alive:
				max_y = maxf(max_y, b.pos.y)
				if b.pos.y > 17.5 and Vector2(b.pos.x - 35.5, b.pos.z - 31.5).length() < 7.0:
					on_stairs[b.pname] = true
		Bot.separate(m.bots)
		g.update(dt, now)
		now += dt
		if g.state == "play" and not res.has("round_s"):
			res["round_s"] = snappedf(g.timer, 0.1)
			res["lava_rate"] = g._lava_rate()
		if g.state == "results":
			break
	var rows := []
	for r in g.results:
		rows.append("%s:%s" % [r["name"], r["stat"]])
	res["lava_rise"] = {"elapsed": snappedf(g.elapsed, 0.1), "lava_end_y": snappedf(g.lava_y, 0.1), "maxY": snappedf(max_y, 0.1), "climbed_stairs": on_stairs.size(), "results": rows}
	g.cycle_difficulty()
	g.cycle_difficulty()
	res["back_to_normal_no_stairs"] = g.difficulty == 1 and not solid_at_top.call() and not stairs.visible
	g.stop_round(true)
	g.set_human(was_human)
	return res


## SWORD FIGHT: 150 health and swords for all; your fast swing hits (-15),
## a really fast one crits (-21); a hit can't land twice within half a second;
## bots slash back; at 0 you go poof; last one standing wins (+4 Shrooms).
func _sword_check() -> Dictionary:
	var res := {}
	var g: Game = m.game
	var was_human := g.human_active
	m.profile_path = "user://selftest_profile.cfg"
	g.set_human(true)
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.78, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.3, -0.35)
	P.hands[1].basis_local = Basis.IDENTITY
	_place(Vector3(2, 0.95, 9), 0.0)
	_steps(0.3, func(_t): pass)
	g.mode_idx = Game.mode_index("sword")
	res["mode"] = g.mode()["name"]
	g.start_countdown()
	g._begin_play(now)
	var all_full := true
	var swords := P.sword.visible
	for e in g.ents:
		all_full = all_full and e.health == Game.MAX_HEALTH
		if e.is_bot:
			swords = swords and e.sword.visible and e.hp_label.visible
	res["all_150_and_swords_out"] = all_full and swords
	var b: Bot = g.ents[1]
	var ends: Array = P.sword_ends()
	# put a bot right on the blade, then sweep the sword through it
	var swing := func(speed: float) -> void:
		ends = P.sword_ends()
		b.pos = (ends[0] + ends[1]) * 0.5
		g.tip_prev = ends[1] - Vector3(0, 1, 0) * speed * DT
		g._sword_step(DT, now)
	b.target = null
	swing.call(0.5)
	res["slow_touch_no_damage"] = b.health == 150.0
	swing.call(3.0)
	res["hit_does_15"] = b.health == 135.0
	swing.call(3.0)
	res["no_double_hit_in_half_a_second"] = b.health == 135.0
	now += 0.6
	swing.call(7.0)
	res["fast_swing_crits_21"] = b.health == 114.0
	# a bot slashes the player when it's close
	var c: Bot = g.ents[2]
	c.pos = P.body_pos + Vector3(0.6, 0, 0)
	c.target = P
	c.attack_at = 0.0
	c.stun_until = 0.0
	b.pos = Vector3(60, 60, 60)
	g._sword_step(DT, now)
	res["bot_slashes_you"] = P.health < 150.0
	# poof
	now += 0.6
	b.health = 10.0
	swing.call(3.0)
	res["poofed_at_zero"] = not b.alive and b.out_how == "poofed"
	# everyone else poofs: you're the last one standing
	var before := P.shrooms
	for e in g.ents:
		if e != P and e.alive:
			g._knock_out(e, "poofed")
	res["last_one_standing_wins"] = g.state == "results" and g.results.size() > 0 and g.results[0]["me"]
	res["win_gives_shrooms"] = P.shrooms - before
	res["swords_away_after"] = not P.sword.visible
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	P.shrooms = before
	g.mode_idx = 0
	g.stop_round(true)
	g.set_human(was_human)
	return res


## The Hollow One's ending: blackout, the ERROR world, the chase (it always
## catches you, screaming as it closes in), the badge text, the badge saved,
## then the "crash" two seconds later (swapped out here).
func _hollow_check() -> Dictionary:
	var res := {}
	var h: Hollow = m.hollow
	m.profile_path = "user://selftest_profile.cfg"
	var crashes := [0]
	h.crash_fn = func() -> void: crashes[0] += 1
	P.badge = false
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.78, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.2, -0.78, -0.2)
	_place(Vector3(2, 0.95, 9), 0.0)
	_steps(0.3, func(_t): pass)
	var fb: Array = (m.fonts["bold"] as Font).fallbacks
	res["badge_symbols_in_font"] = [0x230B, 0x2322].all(func(c: int) -> bool: return fb.any(func(f: Font) -> bool: return f.has_char(c)))
	m.mining.crash_fn.call() # what getting close to the black fuzz does now
	res["blackout"] = h.active and h.phase == "black"
	var scream_at := -1.0
	for i in range(int(60.0 / DT)):
		P.update_vr(DT, now)
		h.update(DT, now)
		now += DT
		if h.phase == "chase" and h.scream.playing and scream_at < 0.0:
			scream_at = h.fuzz.global_position.distance_to(P.head)
		if h.phase == "caught":
			break
	m.ui._draw_labels()
	res["error_world"] = m.ui.error_mode and not m.level.sky.visible and not m.spawn_mirror.enabled \
		and m.game.bots.all(func(b): return not b.active) and (m.ui.buttons[0]["label"] as Label3D).text == "ERROR"
	res["woke_at_spawn"] = Vector2(P.head.x - m.level.spawn.x, P.head.z - m.level.spawn.z).length() < 2.0
	res["caught_after_s"] = snappedf(h.chase_time, 0.1)
	res["scream_started_at_m"] = snappedf(scream_at, 0.1)
	res["text"] = h.text.text if h.text.visible else ""
	var cfg := ConfigFile.new()
	res["badge_saved"] = P.badge and cfg.load(m.profile_path) == OK and bool(cfg.get_value("shop", "badge", false))
	res["no_crash_yet"] = crashes[0] == 0
	# the wreckage: every tree lies fallen, decks are down on the ground
	var lv: Level = m.level
	var fallen := 0
	var trees := 0
	var decks_down := 0
	var decks := 0
	for o in lv.data["objects"]:
		var top := -1e9
		var mean_now := 0.0
		var mean_was := 0.0
		var s0 := int(o["s"][0])
		var sn := maxi(1, int(o["s"][1]))
		for i in range(s0, s0 + int(o["s"][1])):
			top = maxf(top, lv.wreck.verts[i].y)
			mean_now += lv.wreck.verts[i].y / sn
			mean_was += lv.solid_verts[i].y / sn
		if o["k"] == "tree":
			trees += 1
			if mean_now < mean_was - float(o["i"][3]) * 0.3:
				fallen += 1
		elif o["k"] == "deck":
			decks += 1
			if top < float(o["i"][6]) + 1.5:
				decks_down += 1
	res["trees_fallen"] = "%d/%d" % [fallen, trees]
	res["decks_on_ground"] = "%d/%d" % [decks_down, decks]
	res["wreck_ms"] = snappedf(lv.wreck_ms, 0.1)
	for i in range(int(2.2 / DT)):
		h.update(DT, now)
		now += DT
	res["crashed_after_2s"] = crashes[0] == 1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	return res


## Christmas (it ended in 2026: only -- --xmas has it): the seasonal shop (FREE candy cane and
## Christmas hat, the badge for playing, the OWNER badge), one face badge at a
## time, and what you got staying after the season. With -- --xmas also the
## snowy map, icy lava, Jingle Bells and the shrmonks' Christmas gear.
func _xmas_check() -> Dictionary:
	var res := {}
	var w: Wardrobe = m.wardrobe
	m.profile_path = "user://selftest_profile.cfg"
	P.owned = PackedStringArray()
	P.shrooms = 0
	P.set_hat("")
	P.set_face_badge("")
	P.head_local = Vector3(0, 1.6, 0)
	P.head_basis_local = Basis.IDENTITY
	P.hands[0].local = Vector3(-0.25, 0.9, -0.1)
	P.hands[1].local = Vector3(0.25, 0.9, -0.1)
	var txt := func(id: String) -> String: return (w.cards[id]["text"] as Label3D).text
	var hidden := func(id: String) -> bool: return w.cards[id]["card"]["hidden"]
	var on_tab := func(t: String) -> void:
		w.tab = t
		w._refresh_cosmetics()
	w.xmas = false
	w.enter(false)
	_tap_key(w, "COSMETICS")
	on_tab.call("HATS")
	var hats_hidden: bool = hidden.call("santa") and hidden.call("candycane")
	on_tab.call("BADGES")
	res["off_season_no_christmas_items"] = hats_hidden and hidden.call("xmas_badge")
	res["owner_badge_gone_from_shop"] = hidden.call("owner_badge")
	on_tab.call("HATS")
	_tap_key(w, "BACK")
	w.xmas = true
	P.owned.append("xmas_badge") # what loading in December does
	_tap_key(w, "COSMETICS")
	res["in_season_free"] = txt.call("santa") == "FREE" and txt.call("candycane") == "FREE" and not hidden.call("santa")
	res["money_is_candy_canes"] = w.hint.text.contains("Candy Canes")
	_hold_key(w, "B:santa", 3.3)
	res["got_christmas_hat"] = P.owned.has("santa") and P.hat == "santa" and P.shrooms == 0
	on_tab.call("BADGES")
	_hold_key(w, "B:owner_badge", 3.3)
	res["owner_badge_cant_be_got"] = not P.owned.has("owner_badge")
	# someone who got it in V1.0.2 still has it, with EQUIP
	P.owned.append("owner_badge")
	w._refresh_cosmetics()
	_tap_key(w, "B:owner_badge")
	res["owners_keep_it"] = not hidden.call("owner_badge") and P.face_badge == "owner_badge"
	_tap_key(w, "B:xmas_badge")
	res["one_face_badge_at_a_time"] = P.face_badge == "xmas_badge" and txt.call("owner_badge") == "EQUIP" and txt.call("xmas_badge") == "EQUIPPED"
	res["badge_on_your_face"] = P.face_node != null and P.face_node.get_parent() == P.body_mesh
	on_tab.call("HATS")
	_tap_key(w, "BACK")
	_tap_key(w, "EXIT")
	var cfg := ConfigFile.new()
	res["saved"] = cfg.load(m.profile_path) == OK and cfg.get_value("shop", "face_badge", "") == "xmas_badge" and cfg.get_value("shop", "hat", "") == "santa"
	# after the 24th: what you got stays (EQUIP), the rest leaves the shop
	w.xmas = false
	on_tab.call("HATS")
	var hats_kept: bool = not hidden.call("santa") and txt.call("santa") == "EQUIPPED" and hidden.call("candycane")
	on_tab.call("BADGES")
	res["after_season_kept"] = hats_kept and not hidden.call("xmas_badge")
	on_tab.call("HATS")
	if m.xmas:
		var mat = (m.level.get_node("world_solid") as MeshInstance3D).material_override
		res["snowy_map"] = mat is ShaderMaterial and (mat as ShaderMaterial).shader.code.contains("snowy")
		res["snow_falling"] = m.level.snowfall != null and m.level.snowfall.visible
		res["icy_lava"] = ((m.level.lava.material_override as ShaderMaterial).get_shader_parameter("col_a") as Color).b > 0.9
		var jb: AudioStream = m.sfx.wind.stream
		res["jingle_bells_s"] = snappedf(jb.get_length(), 0.1) if jb else 0.0
		res["jingle_bells_loops"] = jb is AudioStreamOggVorbis and (jb as AudioStreamOggVorbis).loop
		res["bots_in_christmas_gear"] = m.bots[0].hat_node.mesh == m.level.meshes["hatonly_santa"] and m.bots[1].hat_node.mesh == m.level.meshes["hatonly_candycane"]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	P.owned = PackedStringArray()
	P.set_hat("")
	P.set_face_badge("")
	w.xmas = m.xmas
	return res


## What a role's cap says, and its color.
func _cap_says(cap: Node3D) -> String:
	var out := ""
	if cap:
		for l in cap.find_children("*", "Label3D", true, false):
			out += (l as Label3D).text
	return out


func _cap_color(cap: Node3D) -> Color:
	if cap == null:
		return Color.TRANSPARENT
	var mat := (cap.get_child(0) as MeshInstance3D).material_override
	return (mat as ShaderMaterial).get_shader_parameter("tint") if mat is ShaderMaterial else (mat as StandardMaterial3D).albedo_color


## how wide and high the shroom hat is in the file
const CAP_WAS := Vector2(0.4000, 0.1300)


## (build 91) The hats: the same ones on you, the shrmonks, everyone else and
## the shop's cards, and a role's cap too.
func _hats_check() -> Dictionary:
	var res := {}
	var lv: Level = m.level
	var P: VRPlayer = m.player
	var keep_owned := P.owned.duplicate()
	var keep_hat := P.hat
	P.owned = PackedStringArray(Level.NEW_HATS + ["cap"])
	var av := RemoteAvatar.new()
	m.net.avatars_root.add_child(av)
	av.setup(lv.meshes, m.fonts, lv.phys, null)
	m.net.avatars[77] = av
	av.set_role("C4RT8ZB3WN6HDK7Q2X9P", false, "DEVELOPER", Roles.DEV_COLOR, true)
	av.set_profile("HATTY", 1, "bow", "", false)
	P.set_hat("horns")
	var now := {}
	var tris := {}
	var fine := true
	for id in Level.NEW_HATS + ["cap"]:
		var h: ArrayMesh = lv.meshes["hatonly_" + id]
		now[id] = h
		var bb := h.get_aabb()
		tris[id] = h.surface_get_array_index_len(0) / 3
		# (big enough to see, on top of the head, and not down over the eyes)
		fine = fine and bb.size.length() > 0.5 and bb.end.y > 0.4 and bb.end.y < 1.0
	res["on_everyone_and_in_the_shop"] = P.hat_mesh.mesh == now["horns"] and av.hat_mesh.mesh == now["bow"] and P.hat_mesh.material_override == null \
		and m.bots.all(func(b: Bot) -> bool: return b.hat_node.mesh == now[b.hat] or b.hat_plain == now[b.hat]) \
		and Level.NEW_HATS.all(func(id: String) -> bool: return (m.wardrobe.hat_cards[id][0] as MeshInstance3D).mesh == now[id])
	res["they_fit"] = fine
	res["triangles"] = tris
	res["not_too_heavy"] = tris.values().all(func(n: int) -> bool: return n < 5200)
	# the shroom hat: the one the shrmonks always had, only bigger
	var cap := (now["cap"] as ArrayMesh).get_aabb()
	res["shroom_hat_only_bigger"] = Level.SHROOM_BIGGER == 1.22 and absf(cap.size.x - CAP_WAS.x * 1.22) < 0.002 and absf(cap.size.y - CAP_WAS.y * 1.22) < 0.002
	# away: you can see through them, hat and all; and back
	av._set_ghost(true)
	var ghost := av.hat_mesh.material_override == Level.hat_ghost()
	av._set_ghost(false)
	res["see_through_when_away"] = ghost and av.hat_mesh.material_override == null
	# a role's cap is the new cap, in its color, with its words
	av.set_profile("HATTY", 1, "role_hat", "", false)
	res["role_cap_is_new"] = av.cap_node != null and (av.cap_node.get_child(0) as MeshInstance3D).mesh == Badges.new_cap and _cap_says(av.cap_node) == "DEVELOPER" and _cap_color(av.cap_node).is_equal_approx(Roles.DEV_COLOR)
	P.owned = keep_owned
	P.set_hat(keep_hat)
	m.net.avatars.erase(77)
	av.queue_free()
	return res


## (build 90) The game's start: the loading screen, with you on it three times; only it is seen, and at its end the
## camera sees the game again and nothing of it's left.
func _startload_check() -> Dictionary:
	var res := {}
	var cam: Camera3D = m.camera
	var mask := cam.cull_mask
	var look: Dictionary = m._last_look()
	res["knows_your_look"] = ["color", "hat", "badge", "black", "role", "rc", "fin", "death", "mk"].all(func(k: String) -> bool: return look.has(k))
	look["hat"] = "santa"
	var st := StartTitle.new()
	m.add_child(st)
	st.setup_start(m, look)
	m.level.visible = false
	res["only_it_is_seen"] = cam.cull_mask == StartTitle.ONLY and cam.environment != null
	for i in range(5):
		st.start_step(0.02)
	res["title_and_bar_at_once"] = st.title.visible and st.bar.visible and st.yous.is_empty() and st.shell.visible
	st.show_you()
	st.goal = 0.5
	var t0 := Time.get_ticks_msec()
	while st.shown < 0.499 and Time.get_ticks_msec() - t0 < 4000:
		st.start_step(0.02)
		await m.get_tree().process_frame
	res["three_of_you"] = st.yous.size() == 3 and st.yous.all(func(a: RemoteAvatar) -> bool: return a.hat_mesh.visible and not a.name_tag.visible)
	res["a_pickaxe_a_sword_a_mushroom"] = st.yous[0].hands[1].get_child_count() > st.yous[1].hands[1].get_child_count() and st.yous[2].hands[0].get_child_count() > st.yous[1].hands[0].get_child_count() and st.shroom != null
	res["bar_as_far_as_it_is"] = absf(st.shown - 0.5) < 0.01
	var others := func(n: Node, me: Callable) -> bool:
		if n is VisualInstance3D and (n as VisualInstance3D).layers != StartTitle.ONLY:
			return true
		return n.get_children().any(func(c: Node) -> bool: return me.call(c, me))
	res["all_on_its_layer"] = not others.call(st, others)
	var done := [false]
	var end := func() -> void:
		await st.finish()
		done[0] = true
	end.call()
	t0 = Time.get_ticks_msec()
	while not done[0] and Time.get_ticks_msec() - t0 < 9000:
		st.start_step(0.02)
		await m.get_tree().process_frame
	res["ends"] = done[0]
	res["black_when_it_ends"] = is_instance_valid(st) and st.veil.visible and st.veil_mat.albedo_color.a > 0.99
	res["the_game_is_seen_again"] = cam.cull_mask == mask and cam.environment == null and m.level.visible
	var veil: Node = st.veil
	t0 = Time.get_ticks_msec()
	while is_instance_valid(st) and not st.is_queued_for_deletion() and Time.get_ticks_msec() - t0 < 5000:
		st.start_step(0.05)
		await m.get_tree().process_frame
	await m.get_tree().process_frame
	res["nothing_left"] = not is_instance_valid(st) and not is_instance_valid(veil)
	# not when the game's running and only opens again: the circle then
	if not m.loaded:
		m.loaded = true
	var was_title = m.start_title
	m.start_title = null
	m._show_loading(false)
	res["not_while_playing"] = m.start_title == null and m.loading != null and cam.cull_mask == mask
	if m.loading:
		m.loading.queue_free()
	m.loading = null
	m.loading_spin = null
	m.loading_mats.clear()
	m.start_title = was_title
	m.level.visible = true
	cam.cull_mask = mask
	# the two small lines on the SERVERS board don't touch, or its rim
	var b: ServerBoard = m.server_board
	var h := 64.0 * ServerBoard.SMALL
	res["servers_lines_apart"] = b.net_label.position.y - b.pf_label.position.y > h * 1.15 and b.pf_label.position.y - h * 0.5 > -ServerBoard.H * 0.5 + 0.05 \
		and float(b.buttons["host"]["y"]) - float(b.buttons["host"]["h"]) * 0.5 > b.net_label.position.y + h * 0.5
	return res


## (build 90) Is what you see what's solid? Points all over everything under
## `root` (the boards, the mirror, the vents room), and how far each is from
## something solid. {"seen": m2, "off": m2 of it that a hand goes into further
## than `most`, "worst": [m, where, whose]}. (The map itself is checked where
## it's made: CHECK=1 tools/map2/run.sh.) below, above: only
## what's between these heights.
func _how_solid(root: Node, most := 0.09, below := INF, above := -INF) -> Dictionary:
	var ph: Phys = m.level.phys
	var seen := 0.0
	var off := 0.0
	var worst := [0.0, Vector3.ZERO, ""]
	var list := {}
	var todo: Array[Node] = [root]
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 90
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if (n is Node3D and not (n as Node3D).visible) or n is Label3D:
			continue
		todo.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var f := mi.mesh.get_faces()
		var xf := mi.global_transform
		for t in range(0, f.size() - 2, 3):
			var a: Vector3 = xf * f[t]
			var b: Vector3 = xf * f[t + 1]
			var c: Vector3 = xf * f[t + 2]
			var area := (b - a).cross(c - a).length() * 0.5
			var k := maxi(1 if rnd.randf() < area / 0.0015 else 0, mini(40, roundi(area / 0.01)))
			for i in range(k):
				var u := rnd.randf()
				var v := rnd.randf()
				if u + v > 1.0:
					u = 1.0 - u
					v = 1.0 - v
				var q := a + (b - a) * u + (c - a) * v
				if q.y > below or q.y < above:
					continue
				var d := ph.sdf(q.x, q.y, q.z, ph.gather(q.x, q.y, q.z, 1.2))
				var w := area / k
				seen += w
				if d > most:
					off += w
					var key := "%s" % (q - (root as Node3D).global_position).round()
					var was: Array = list.get(key, [0.0, 0.0, Vector3.ZERO])
					list[key] = [was[0] + w, maxf(was[1], d), q if d > float(was[1]) else was[2]]
					if d > float(worst[0]):
						worst = [snappedf(d, 0.01), q, key]
	return {"seen": snappedf(seen, 0.1), "off": snappedf(off, 0.01), "worst": worst, "list": list}


func _newmap_check() -> Dictionary:
	var res := {}
	var lv: Level = m.level
	var ph: Phys = lv.phys
	# (the bots think of spots that are on this map's list)
	res["bots_spots"] = m.bots.all(func(b: Bot) -> bool: return maxi(maxi(b.wander_node, b.goal), maxi(b.lava_node, b.flee_node)) < lv.nav.n)
	# as solid as the map's own list says, everywhere
	var d2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/level2.json"))
	var p2 := Phys.new()
	p2.load_level(d2)
	# (with the pool's hole in it)
	Pool.dig(p2)
	for k in range(d2["colliders"].size()):
		if String(d2["colliders"][k].get("tag", "")) == "hardcloud":
			p2.cy[k] += 5000.0
	var here := func(i: int) -> bool: return i < ph.grid_n
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 89
	var far_off := 0.0
	var tried := 0
	for i in range(2500):
		var q := Vector3(rnd.randf_range(-42, 48), rnd.randf_range(-6, 18), rnd.randf_range(-50, 48))
		var a := p2.sdf(q.x, q.y, q.z, p2.gather(q.x, q.y, q.z, 1.5))
		if a > 1.4:
			continue
		tried += 1
		var lst := PackedInt32Array()
		for j in ph.gather(q.x, q.y, q.z, 1.5):
			if here.call(j):
				lst.append(j)
		far_off = maxf(far_off, absf(a - ph.sdf(q.x, q.y, q.z, lst)))
	res["solid_as_it_should_be"] = far_off < 0.001 and tried > 200
	# (build 94) with the pool and the stream
	res["river_there"] = Pool.stream and ph.canal_w > 0 and Pool.has(Vector3(Pool.line[8].x, -0.3, Pool.line[8].y)) \
		and lv.water_mat.shader.code.contains("map_at") and (lv.meshes["world_bed"] as Mesh).get_faces().size() > 6000
	res["solid_tried"] = [tried, snappedf(far_off, 0.0001)]
	# (build 103) the old map's files are gone, and nothing of it is in the others
	var pieces: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/meshes.json"))
	res["nothing_left_of_the_old_map"] = ["level.json", "old_pool.json", "real/map.scn", "real/grass.bin", "tex/world_classes.bin"].all(func(f: String) -> bool: return not FileAccess.file_exists("res://data/" + f)) \
		and pieces.all(func(q: Dictionary) -> bool: return not String(q["name"]).begins_with("world_") and (not String(q["name"]).begins_with("hat_") or q["name"] == "hat_cap"))
	# the bots' paths: the map's own spots, then the mine's
	var n2 := Nav.new()
	n2.load_level(d2)
	var same := lv.nav.n > n2.n and lv.nav.e_to.size() > n2.e_to.size()
	for i in range(n2.n):
		same = same and lv.nav.pos(i).is_equal_approx(n2.pos(i))
	res["paths"] = [lv.nav.n, lv.nav.e_to.size(), n2.n, n2.e_to.size()]
	res["paths_right"] = same
	# (every one of the mine's spots can be walked to from the meadow)
	res["path_to_the_mine"] = lv.nav.find_path(lv.nav.nearest(0.0, 0.4, 8.0), lv.nav.good_list[lv.nav.good_list.size() - 1]).size() > 2
	# you stand on the house's floor
	var keep := P.head
	_reset(lv.spawn)
	_steps(1.5, func(_t): pass)
	res["stands_m"] = snappedf(P.head.y, 0.01)
	res["stands_in_the_house"] = P.head.y > 0.3 and P.head.y < 2.0 and Vector2(P.head.x - lv.spawn.x, P.head.z - lv.spawn.z).length() < 0.6
	# (build 90) ...and as solid as they look, like everything in the vents room
	for w in [["scoreboard", m.ui.frame], ["scoreboard_buttons", m.ui.panel], ["servers", m.server_board], ["mirror", m.spawn_mirror], ["rules", m.rules_board], ["mine", m.mine_island]]:
		# (not the roots under the mine)
		var how := _how_solid(w[1], 0.09, INF, -4.0)
		res["solid_" + str(w[0])] = float(how["off"]) < 0.02
		res["solidity_" + str(w[0])] = how
	var tl := {}
	for i in ph.tail:
		var kk := "%d,%d,%d" % [roundi(ph.cx[i] / 20.0) * 20, roundi(ph.cy[i] / 20.0) * 20, roundi(ph.cz[i] / 20.0) * 20]
		tl[kk] = int(tl.get(kk, 0)) + 1
	res["looked_at_every_time"] = [ph.tail.size(), tl]
	# the boards and the mirror on its walls, seen from the spawn
	var ui: GameUI = m.ui
	var facing := func(n: Node3D) -> bool: return n.global_basis.z.normalized().dot((lv.spawn - n.global_position).normalized()) > 0.35
	res["scoreboard"] = ui.board_mesh.global_position.distance_to(lv.place("board").origin) < 2.4 and facing.call(ui.board_mesh) and ui.board_mesh.is_visible_in_tree()
	res["its_buttons"] = ui.buttons.size() == 8 and ui.buttons.all(func(q: Dictionary) -> bool: return (q["mesh"] as Node3D).is_visible_in_tree() if q.get("mesh") != null else true)
	res["servers_board"] = m.server_board.is_visible_in_tree() and facing.call(m.server_board) and m.server_board.global_position.distance_to(lv.place("servers").origin) < 0.3
	res["mirror"] = m.spawn_mirror.new_look and m.spawn_mirror.enabled and facing.call(m.spawn_mirror) and m.spawn_mirror.is_visible_in_tree()
	# (build 91) the RULES board: there, facing you, with its rules on it
	var rules_say := PackedStringArray()
	for q in m.rules_board.find_children("*", "Label3D", true, false):
		rules_say.append((q as Label3D).text)
	res["rules_board"] = m.rules_board.is_visible_in_tree() and facing.call(m.rules_board) and rules_say.has("No racism") and rules_say.has("No swearing") \
		and lv.find_children("RulesBoard*", "", true, false).filter(func(q: Node) -> bool: return not q.is_queued_for_deletion()).size() == 1
	var hard := []
	for q in [ui.board_mesh.global_position, m.server_board.face.global_position - m.server_board.global_basis.z * 0.06, m.spawn_mirror.global_position]:
		var w: Vector3 = q
		hard.append(ph.sdf(w.x, w.y, w.z, ph.gather(w.x, w.y, w.z, 1.0)) < 0.03)
	res["all_three_solid"] = not hard.has(false)
	res["only_one_of_each"] = m.find_children("*", "ServerBoard", true, false).filter(func(q: Node) -> bool: return not q.is_queued_for_deletion()).size() == 1 and lv.find_children("*", "Mirror", true, false).filter(func(q: Node) -> bool: return not q.is_queued_for_deletion()).size() == 1
	# glowshrooms: on the ground, every one
	var float_ := 0.0
	for q in m.glowshrooms.shrooms:
		if q["alive"]:
			var w: Vector3 = q["pos"]
			float_ = maxf(float_, absf(ph.sdf(w.x, w.y, w.z, ph.gather(w.x, w.y, w.z, 1.0))))
	res["shrooms_off_the_ground_m"] = snappedf(float_, 0.01)
	res["shrooms_on_the_ground"] = float_ < 0.12
	# (build 113) ...wherever one grows back: lots of random spots
	var off := [0.0, 0, 0.0, 0]
	for k in range(4000):
		var p := lv.nav.pos(m.glowshrooms._random_ground())
		var dx := randf_range(-0.6, 0.6)
		var dz := randf_range(-0.6, 0.6)
		for q in [[m.glowshrooms._dry(p, dx, dz), 0], [Vector3(p.x + dx, p.y - 0.38, p.z + dz), 2]]:
			var w: Vector3 = q[0]
			var far_ := absf(ph.sdf(w.x, w.y, w.z, ph.gather(w.x, w.y, w.z, 1.0)))
			off[q[1]] = maxf(off[q[1]], far_)
			off[q[1] + 1] += int(far_ > 0.12)
	res["shrooms_grow_back_off_by"] = [snappedf(off[0], 0.001), off[1], "before:", snappedf(off[2], 0.01), off[3]]
	res["shrooms_grow_back_on_the_ground"] = off[0] < 0.05
	# the pickaxe in front of the house, five ropes, the VENTS button on the wall
	res["pickaxe"] = Mining.PICK_SPOT.distance_to(lv.place("pick").origin) < 0.01
	res["ropes"] = Ropes.ROPES.size() == d2["places"]["ropes"].size() and m.ropes.defs.size() == Ropes.ROPES.size() and m.ropes.segs.size() == Ropes.ROPES.size()
	res["vents_button"] = m.vents.door.global_position.distance_to(lv.place("vents").origin) < 1.8 and m.vents.door_normal.dot((lv.spawn - m.vents.door.global_position).normalized()) > 0.3
	if m.devmenu:
		res["objects"] = m.devmenu.objects.objs.size() == d2["objects"].size() and m.devmenu.objects.names.size() == m.devmenu.objects.objs.size() and m.devmenu.objects.parts.is_empty()
	# the slide: put down at its top you're at its foot soon, all by yourself
	var ride := {}
	for how in ["vr", "keyboard"]:
		var top := Vector3(17.05, 4.75, 4.75)
		var t := 0.0
		if how == "vr":
			_reset(top)
			P.hands[0].local = Vector3(-0.2, 1.9, -0.2)
			P.hands[1].local = Vector3(0.2, 1.9, -0.2)
		else:
			m.mode = "desktop"
			P.start_desktop()
			P.desk_body = top
			P.vel = Vector3.ZERO
			P.needs_spawn = false
			P.head = top
		while t < 9.0 and Vector2(P.head.x - 11.2, P.head.z - 14.0).length() > 1.3:
			if how == "vr":
				P.update_vr(DT, now)
			else:
				P.update_desktop(DT, now, {"fwd": 0.0, "strafe": 0.0, "jump": false, "sprint": false, "reach": false, "yaw": 0.0, "pitch": 0.0})
			now += DT
			t += DT
		ride[how] = [snappedf(t, 0.1), P.head.snappedf(0.1)]
		res["slides_down_" + how] = t < 8.0 and t > 0.8
		m.mode = "vrsim"
	res["slide_ride"] = ride
	# rooms: only with others on this map
	res["rooms"] = Net.my_version() == Net.PROTO and Net.same_version(Net.PROTO) and not Net.same_version("1.18.0-new")
	_reset(keep)
	return res


## (REAL SCRAMBLE) the realistic fuzzes: on you, every shrmonk and other
## players; the normal parts out of sight, hats and all still there; back to
## normal for the monster, ghosts and paws over a menu; colors, blinking.
func _realfuzz_check() -> Dictionary:
	var res := {}
	RealLib.add_globals()
	var fz := RealFuzz.new()
	m.level.add_child(fz)
	fz.build(m)
	var cam := P.head + Vector3(0, 0, 2)
	fz.update(DT, cam, 0.0)
	res["everyone_dressed"] = fz.suits.size() == 1 + m.bots.size()
	var gone := func(v: Node) -> bool: return (v as GeometryInstance3D).visibility_range_begin > 1000.0
	var me: RealFuzz.Suit = fz.suits[P]
	res["normal_parts_out_of_sight"] = gone.call(P.body_mesh) and gone.call(P.body_eyes) and gone.call(P.mouth_node) and gone.call(P.paws[0]) and gone.call(P.paws[1]) and gone.call(P.hands[0].arm) and gone.call(m.bots[0].body)
	var hidden := true
	for q in me.pairs:
		for k in q[1]:
			hidden = hidden and (k as Node3D).visible
	res["real_parts_on"] = hidden and me.pairs.size() >= 9
	# the hat on top isn't hidden with it
	P.owned = PackedStringArray(["cap"])
	P.set_hat("cap")
	res["hat_stays"] = P.hat_mesh != null and P.hat_mesh.visibility_range_begin < 1.0
	P.set_hat("")
	# its color follows yours
	P.set_color(3)
	fz.update(DT, cam, 0.0)
	res["your_color"] = (me.skins["body"][0] as ShaderMaterial).get_shader_parameter("tint") == P.body_mat.albedo_color \
		and (me.furs["hand"][0][0] as ShaderMaterial).get_shader_parameter("tint") == P.hand_mat.albedo_color
	P.set_color(0)
	# blinks with the normal eyes
	var up: Node3D = me.lids[0][0]
	P.body_eyes.scale.y = 1.0
	for i in range(20):
		fz.update(DT, cam, 0.0)
	var open := up.rotation.x
	P.body_eyes.scale.y = 0.12
	for i in range(12):
		fz.update(DT, cam, 0.0)
	res["eyelids_blink"] = up.rotation.x - open > 0.5
	P.body_eyes.scale.y = 1.0
	# a paw over a menu: the normal one (it can be drawn on top)
	P.paws[1].material_override = P.hand_over_mat
	fz.update(DT, cam, 0.0)
	res["paw_over_a_menu"] = not gone.call(P.paws[1]) and gone.call(P.paws[0])
	P.paws[1].material_override = P.hand_mat
	fz.update(DT, cam, 0.0)
	res["paw_back"] = gone.call(P.paws[1])
	# see-through (a ghost): the normal look; and back
	P.body_mat.albedo_color.a = 0.35
	fz.update(DT, cam, 0.0)
	res["ghost_is_the_normal_one"] = not gone.call(P.body_mesh) and not me.on
	P.body_mat.albedo_color.a = 1.0
	fz.update(DT, cam, 0.0)
	res["and_back"] = gone.call(P.body_mesh) and me.on
	# another player
	var av := RemoteAvatar.new()
	m.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, m.fx)
	av.set_profile("SKY", 2, "cap", "", false)
	fz.dress_avatar(av)
	res["other_players"] = fz.suits.has(av) and gone.call(av.body_mesh) and (fz.suits[av] as RealFuzz.Suit).balls.size() == 2
	av.free()
	fz.update(DT, cam, 0.0)
	res["gone_when_they_leave"] = fz.suits.size() == 1 + m.bots.size()
	# fewer hairs far away
	fz.update(DT, m.bots[0].body.global_position + Vector3(0, 0, 1), 0.0)
	var near: int = (fz.suits[m.bots[0]].furs["body"][0][1] as MultiMesh).visible_instance_count
	fz.update(DT, m.bots[0].body.global_position + Vector3(0, 0, 30), 0.0)
	var far: int = (fz.suits[m.bots[0]].furs["body"][0][1] as MultiMesh).visible_instance_count
	res["hair_layers_near_far"] = [near, far]
	res["fewer_far_away"] = m.bots[0].is_visible_in_tree() == false or (near > 20 and far < 8)
	var t0 := Time.get_ticks_usec()
	for i in range(100):
		fz.update(DT, cam, 0.0)
	res["ms_a_frame"] = snappedf((Time.get_ticks_usec() - t0) / 100000.0, 0.01)
	for who in fz.suits:
		var s: RealFuzz.Suit = fz.suits[who]
		fz._show(s, false)
		for q in s.pairs:
			for k in q[1]:
				(k as Node).queue_free()
	fz.queue_free()
	return res


## (REAL SCRAMBLE) eating a mushroom: you pick a real-looking one out of the
## ground, chew and swallow it, and then 3 real-life things, in order (energy,
## tummy ache, sleepy), a warning about wild ones, and you're fine again.
func _realeat_check() -> Dictionary:
	var res := {}
	var gl: Glowshrooms = m.glowshrooms
	RealLib.add_globals()
	var w := RealWorld.new()
	m.level.add_child(w)
	w.main = m
	w.level = m.level
	w.sky = RealSky.new()
	RealWater.measure()
	w.water = RealWater.new()
	w.add_child(w.sky)
	w.add_child(w.water)
	w.shown = true
	var sd := RealSound.new()
	w.add_child(sd)
	sd.build(w)
	w.sound = sd
	var et := RealEat.new()
	w.add_child(et)
	et.build(w)
	w.eat = et
	var mode_was: String = m.mode
	m.mode = "vrsim"
	var said := []
	var run := func(sec: float, each := Callable()) -> void:
		for i in range(int(sec / DT)):
			if each.is_valid():
				each.call()
			P.update_vr(DT, now)
			gl.update(DT, now)
			sd.update(DT, P.head, true)
			et.update(DT)
			if said.is_empty() or said[-1] != m.ui.toast_text:
				said.append(m.ui.toast_text)
			now += DT
	# a jump: both hands pushed down hard (how high it takes you)
	P.head_local = Vector3(0, 1.0, 0)
	var jump := func() -> float:
		P.hands[0].local = P.head_local + Vector3(-0.2, -0.55, -0.15)
		P.hands[1].local = P.head_local + Vector3(0.2, -0.55, -0.15)
		_place(Vector3(2, 0.75, 9), 0.0)
		for i in range(40):
			P.update_vr(DT, now)
			now += DT
		var top := 0.0
		for i in range(14):
			for h in P.hands:
				h.local.y -= 0.035
			P.update_vr(DT, now)
			top = maxf(top, P.vel.y)
			now += DT
		for i in range(12):
			for h in P.hands:
				h.local.y += 0.05
			P.update_vr(DT, now)
			top = maxf(top, P.vel.y)
			now += DT
		return top
	var plain: float = jump.call()
	P.food_mult = 1.20
	var strong: float = jump.call()
	P.food_mult = 0.80
	var weak: float = jump.call()
	P.food_mult = 1.0
	res["jump_ms_plain_energy_ache"] = [snappedf(plain, 0.01), snappedf(strong, 0.01), snappedf(weak, 0.01)]
	res["energy_jumps_higher"] = strong > plain * 1.1 and weak < plain * 0.9
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.78, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.35, -0.3, -0.3)
	_place(Vector3(2, 0.95, 9), 0.0)
	run.call(0.4)
	# it stands in the ground, not floating
	var s: Dictionary = gl.shrooms[0]
	s["alive"] = true
	s["pos"] = Vector3(3.0, 0.0, 8.0)
	run.call(0.1)
	var mi: MeshInstance3D = et.looks[0]["mi"]
	var ground: Dictionary = m.level.phys.ray(Vector3(3.0, 1.0, 8.0), Vector3.DOWN, 3.0)
	res["real_one_in_the_ground"] = mi.is_visible_in_tree() and absf(mi.global_position.y - (ground["p"] as Vector3).y) < 0.02 \
		and s["node"].get_children().filter(func(c) -> bool: return c != mi and (c as Node3D).visible).is_empty()
	s["pos"] = P.hands[1].pos - Vector3(0, 0.1, 0)
	run.call(0.1)
	res["picked"] = gl.held[1] == 0 and mi.global_position.distance_to(P.hands[1].pos) < 0.12
	sd.log.clear()
	said.clear()
	run.call(0.6, func() -> void: P.hands[1].local = P.head_local + Vector3(0.0, -0.1, 0.0))
	P.hands[1].local = P.head_local + Vector3(0.35, -0.3, -0.3)
	res["eaten_no_hallways"] = gl.eaten >= 1 and not gl.tripping and et.t > 0.0
	var home := P.head
	var got := {}
	var shut := [0, false]
	var ill := [0.0]
	run.call(RealEat.CHEW + 43.0, func() -> void:
		if et.part >= 0 and not got.has(et.part):
			got[et.part] = P.food_mult
		if et.open < 0.05 and not shut[1]:
			shut[0] += 1
		shut[1] = et.open < 0.05
		ill[0] = maxf(ill[0], et.ill))
	var names := sd.log.map(func(e) -> String: return String(e[0]))
	res["chewed_and_swallowed"] = names.has("eat_bite") and names.count("eat_chew") == 2 and names.has("eat_gulp") and names.find("eat_bite") < names.find("eat_chew") and names.rfind("eat_chew") < names.find("eat_gulp")
	res["three_things"] = said.slice(0, 5)
	res["energy_tummy_sleepy_in_order"] = got.get(0, 0) == 1.20 and got.get(1, 0) == 0.80 and got.get(2, 0) == 0.88 \
		and said.size() >= 3 and said.any(func(t) -> bool: return t.contains("ENERGY")) and said.any(func(t) -> bool: return t.contains("TUMMY")) and said.any(func(t) -> bool: return t.contains("SLEEPY"))
	res["tummy_gurgles"] = names.count("eat_tummy") >= 3 and ill[0] > 0.5
	res["yawns_and_nods_off"] = names.count("eat_yawn") == 2 and shut[0] == RealEat.NODS.size()
	res["warns_about_wild_ones"] = said[-1] == RealEat.LAST
	res["fine_again"] = et.t < 0.0 and P.food_mult == 1.0 and et.open > 0.99 and et.ill < 0.01 and not et.lids.visible
	res["never_moved_you"] = P.head.distance_to(home) < 0.2
	# another one while it's still going: just "full"
	res["one_at_a_time"] = et.start() and et.start() and m.ui.toast_text.contains("full")
	et._finish()
	# in the normal look: the normal thing
	w.shown = false
	et.update(DT)
	res["normal_look_normal_thing"] = not et.start() and not mi.visible and (s["node"].get_child(0) as Node3D).visible
	gl.real_eat = Callable()
	sd.set_on(false)
	m.sfx.update(DT, 0.0, P.head)
	m.sfx.real = null
	m.sfx.wind.bus = "Music"
	for l in et.looks:
		(l["mi"] as Node).queue_free()
	w.queue_free()
	m.mode = mode_was
	return res


## (REAL SCRAMBLE) its sounds: the song makes way for the wind, which follows
## the gusts; birds by day, crickets by night; what you touch sounds like what
## it is; the falling wind's still there; and it all goes back to normal.
func _realsound_check() -> Dictionary:
	var res := {}
	var fx: Sfx = m.sfx
	var ph: Phys = m.level.phys
	RealLib.add_globals()
	var w := RealWorld.new()
	m.level.add_child(w)
	w.main = m
	w.level = m.level
	w.sky = RealSky.new()
	RealWater.measure()
	w.water = RealWater.new()
	w.add_child(w.sky)
	w.add_child(w.water)
	w.water.rings.resize(RealWater.RINGS)
	for i in range(4):
		w.water.drops.append(w.water._droplets())
	w.sky.clock = 105.0
	w.wind_now.strength = 0.2
	w.wind_now._want = 0.2
	w.wind_now._next = 1e9
	# three trees
	var spots := [Vector3(9, 6, 0), Vector3(-14, 7, 6), Vector3(3, 6, -19)]
	for i in range(3):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 2.5
		sm.height = 5.0
		mi.mesh = sm
		mi.position = spots[i]
		w.add_child(mi)
		w.meshes["o%d_leaf" % i] = mi
	var plain_rush: AudioStream = fx.rush.stream
	var sd := RealSound.new()
	w.add_child(sd)
	sd.build(w)
	var missing := 0
	var all := 0
	for n in RealSound.SETS:
		all += (sd.takes[n] as Array).size()
		missing += int(RealSound.SETS[n]) - (sd.takes[n] as Array).size()
	for n in RealSound.ONES:
		all += 1
		missing += 1 if sd.takes[n][0] == null else 0
	res["sounds"] = all + RealSound.LOOPS.size()
	res["none_missing"] = missing == 0
	var me := {"ear": Vector3(0, 1.7, 0), "speed": 0.0}
	var step := func(n: int, dt := 0.05) -> void:
		for i in range(n):
			w.wind_now.update(dt)
			sd.update(dt, me["ear"], true)
			fx.update(dt, me["speed"], me["ear"])
	step.call(80)
	res["wind_instead_of_the_song"] = fx.wind.bus == &"Hush" and AudioServer.is_bus_mute(AudioServer.get_bus_index("Hush")) and sd.on
	var calm := db_to_linear(sd.ear.volume_db)
	var tree_calm := db_to_linear((sd.trees[0]["p"] as AudioStreamPlayer3D).volume_db)
	w.wind_now.strength = 1.25
	w.wind_now._want = 1.25
	var loud := 0.0
	var tree_loud := 0.0
	var follows := true
	for i in range(160):
		step.call(1)
		loud = maxf(loud, db_to_linear(sd.ear.volume_db))
		for t in sd.trees:
			if t["c"] != null and t["k"] >= 1.0:
				var c: Vector3 = (t["c"] as MeshInstance3D).position
				tree_loud = maxf(tree_loud, db_to_linear((t["p"] as AudioStreamPlayer3D).volume_db))
				follows = follows and (t["p"] as AudioStreamPlayer3D).global_position.distance_to(c) < 2.6
	res["wind_db_calm_strong"] = [snappedf(linear_to_db(calm), 0.5), snappedf(linear_to_db(loud), 0.5)]
	res["wind_follows_the_gusts"] = loud > calm * 4.0 and tree_loud > tree_calm * 4.0
	res["trees_rustle_where_they_are"] = follows
	# falling still does the falling wind (with its real sound)
	res["falling_wind_real"] = fx.rush.stream == sd.fall_loop and fx.rush.playing
	step.call(20)
	var still := db_to_linear(fx.rush.volume_db)
	me["speed"] = 11.0
	step.call(20)
	res["falling_wind_louder"] = db_to_linear(fx.rush.volume_db) > 0.2 and still < 0.02
	me["speed"] = 0.0
	# birds sing out of the trees by day
	w.wind_now.strength = 0.3
	w.wind_now._want = 0.3
	sd.log.clear()
	sd.snowy = false
	for i in range(900):
		step.call(1)
		for s in sd.singers:
			(s["p"] as AudioStreamPlayer3D).stop()
	var songs := 0
	var in_trees := true
	for e in sd.log:
		if String(e[0]).begins_with("bird_") and not e[0] in ["bird_raven", "bird_wings"]:
			songs += 1
			var near := INF
			for q in spots:
				near = minf(near, (e[1] as Vector3).distance_to(q))
			in_trees = in_trees and near < 3.4
	res["birds_sing_in_45_s"] = songs
	res["birds_sing_from_trees"] = songs >= 5 and in_trees
	# go up to one: it flies off
	var s0: Dictionary = {}
	for s in sd.singers:
		if s["c"] != null:
			s0 = s
	sd.log.clear()
	var was_ear: Vector3 = me["ear"]
	if not s0.is_empty():
		me["ear"] = (s0["perch"] as Vector3) + Vector3(0.8, 0, 0)
		step.call(2)
	res["it_flies_off_when_close"] = not s0.is_empty() and s0["c"] == null and sd.log.any(func(e) -> bool: return e[0] == "bird_wings")
	me["ear"] = was_ear
	# at night: no birds, crickets (not in winter)
	w.sky.night = 1.0
	w.sky.clock = 740.0
	step.call(120)
	sd.log.clear()
	step.call(200)
	var sang := sd.log.any(func(e) -> bool: return String(e[0]).begins_with("bird_"))
	var cr := db_to_linear(sd.crickets.volume_db)
	sd.snowy = true
	step.call(120)
	res["crickets_at_night"] = cr > 0.08 and not sang
	res["no_crickets_in_snow"] = db_to_linear(sd.crickets.volume_db) < 0.02
	sd.snowy = false
	w.sky.night = 0.0
	w.sky.clock = 105.0
	# what things sound like
	var kind := {}
	for i in range(ph.count):
		if ph.cmat[i] == "wood" and ph.cneg[i] == 0:
			var at := Vector3(ph.cx[i], ph.cy[i], ph.cz[i])
			# (from the outside in)
			for d in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]:
				var o: Vector3 = at + d * 8.0
				var near := ph.gather(at.x + d.x * 4.0, at.y + d.y * 4.0, at.z + d.z * 4.0, 6.0)
				if ph.sphere_cast(near, o, at, 0.05) and ph.res_col == i:
					var k := "tap_wood" if ph.ctype[i] == Phys.BOX else "tap_bark"
					if not kind.has(k):
						kind[k] = ph.res_pos
	sd.closed = 0.0
	var plays := func(mat: String, at: Vector3, want: String) -> bool:
		sd.log.clear()
		fx.tap(mat, 0.7, at)
		return sd.log.any(func(e) -> bool: return e[0] == want and (e[1] as Vector3).distance_to(at) < 0.01)
	res["planks_sound_like_planks"] = kind.has("tap_wood") and plays.call("wood", kind["tap_wood"], "tap_wood")
	res["trunks_sound_like_bark"] = kind.has("tap_bark") and plays.call("wood", kind["tap_bark"], "tap_bark")
	var g := Vector3(2, 0.0, 9)
	res["grass_stone_cap_crystal"] = plays.call("grass", g, "tap_grass") and plays.call("stone", g, "tap_stone") and plays.call("cap", g, "tap_cap") and plays.call("crystal", g, "tap_crystal") and plays.call("leaf", g, "tap_leaf") and plays.call("rope", g, "grip")
	sd.snowy = true
	res["snow_crunches"] = plays.call("grass", g, "tap_snow") and plays.call("wood", g, "tap_snow")
	sd.snowy = false
	var heard := []
	var old_tap: Callable = fx.on_tap
	fx.on_tap = func(at: Vector3, s: float) -> void: heard.append(at)
	fx.tap("grass", 0.6, g)
	fx.on_tap = old_tap
	res["taps_still_passed_on"] = heard.size() == 1
	sd.log.clear()
	fx.dig(g, 0.9, 1.0)
	fx.click(g)
	res["mining_and_clicks"] = sd.log.size() >= 2 and sd.log[0][0] == "mine_hit" and sd.log[-1][0] == "click"
	# in the pond: dull, close; splashes and drops
	sd.log.clear()
	w.water.splash(RealWater.AT, 2.0)
	res["splash"] = sd.log.any(func(e) -> bool: return e[0] == "water_hand") and sd.log.any(func(e) -> bool: return e[0] == "water_body")
	me["ear"] = Vector3(RealWater.AT.x, RealWater.WATER_Y - 0.3, RealWater.AT.z)
	step.call(4)
	var rs := AudioServer.get_bus_index("RealSfx")
	res["dull_under_water"] = sd.under and sd.below.playing and AudioServer.is_bus_effect_enabled(rs, 0)
	me["ear"] = was_ear
	step.call(4)
	res["clear_again_above"] = not sd.under and not sd.below.playing and not AudioServer.is_bus_effect_enabled(rs, 0)
	# in a tunnel it echoes
	for i in range(8):
		sd._hits[i] = 0.9
	sd._ray_at = 1e9
	step.call(60)
	res["echo_in_a_tunnel"] = sd.closed > 0.9 and sd.room.wet > 0.2 and AudioServer.is_bus_effect_enabled(rs, 1)
	sd._ray_at = 0.0
	step.call(200)
	res["none_outside"] = sd.closed < 0.05 and not AudioServer.is_bus_effect_enabled(rs, 1)
	# a quick hand cuts the air
	var mode_was: String = m.mode
	m.mode = "vrsim"
	var hp: Vector3 = P.hands[0].pos
	step.call(5)
	var quiet := db_to_linear(sd.hands[0].volume_db)
	for i in range(6):
		P.hands[0].pos = hp + Vector3(0.45 * (i % 2), 0, 0)
		step.call(1)
	res["quick_hand_swishes"] = quiet < 0.01 and db_to_linear(sd.hands[0].volume_db) > 0.05
	P.hands[0].pos = hp
	m.mode = mode_was
	var t0 := Time.get_ticks_usec()
	step.call(200, 0.011)
	res["ms_a_frame"] = snappedf((Time.get_ticks_usec() - t0) / 200000.0, 0.01)
	# and off again
	sd.update(0.02, me["ear"], false)
	fx.update(0.02, 0.0, me["ear"])
	res["normal_again"] = fx.wind.bus == &"Music" and fx.rush.stream == plain_rush and not sd.on and not sd.ear.playing
	fx.real = null
	w.queue_free()
	return res


## Swinging ropes: hanging clear of everything; grab one with grip while
## running at it and you swing (the hand stays on the rope), let go and you
## fling off; grab higher with the other hand to climb.
## (REAL SCRAMBLE) the real rope physics on the island's ropes: they hang
## straight, keep their length, sway in the wind, stretch and bounce with you
## on them, whip when you let go, don't fold, lie on what they touch, and go
## back to the normal ones.
func _realrope_check() -> Dictionary:
	var res := {}
	var rp: Ropes = m.ropes
	var ph: Phys = m.level.phys
	RealLib.add_globals()
	var wind := RealWind.new()
	wind.strength = 0.0
	wind._want = 0.0
	wind._next = 1e9
	var rr := RealRopes.new()
	m.level.add_child(rr)
	rr.build(rp, wind, null)
	rp.fake = {"0:grip": 0.0, "1:grip": 0.0}
	P.head_local = Vector3(0, 1.6, 0)
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.6, -0.1)
	P.hands[1].local = P.head_local + Vector3(0.0, 0.45, -0.1)
	_place(Vector3(2, 1.6, 9), 0.0)
	P.update_vr(DT, now)
	rr.cam = Vector3(0, 3, 0)
	var length := func(r: int) -> float:
		var l := 0.0
		for i in range(RealRopes.N):
			l += (rr.pts[r][i + 1] as Vector3).distance_to(rr.pts[r][i])
		return l
	var step := func(n: int) -> void:
		for i in range(n):
			wind.clock += DT
			rp.update(DT, now)
			P.update_vr(DT, now)
			now += DT
	var t0 := Time.get_ticks_usec()
	step.call(180)
	res["ms_a_frame_5_ropes"] = snappedf((Time.get_ticks_usec() - t0) / 180.0 / 1000.0, 0.01)
	var worst := 0.0
	var lean := 0.0
	for r in range(5):
		worst = maxf(worst, absf(length.call(r) / rp._len(r) - 1.0))
		var e: Vector3 = (rr.pts[r][RealRopes.N] as Vector3) - rp._anchor(r)
		lean = maxf(lean, Vector2(e.x, e.z).length())
	res["hangs_still_and_straight"] = worst < 0.03 and lean < 0.06
	res["length_off_pct"] = snappedf(worst * 100.0, 0.1)
	# a good wind: they lean with it
	wind.strength = 1.2
	wind.angle = 0.0
	step.call(300)
	var blown := 0.0
	for r in range(5):
		blown = maxf(blown, (rr.pts[r][RealRopes.N] as Vector3).x - rp._anchor(r).x)
	res["wind_pushes_them_m"] = snappedf(blown, 0.02)
	res["sways_in_wind"] = blown > 0.05 and blown < 2.5
	wind.strength = 0.0
	step.call(400)
	# grab one on the run: it stretches a little, bounces, holds
	var a0: Vector3 = Ropes.ROPES[0][0]
	var l0: float = Ropes.ROPES[0][1]
	var at := a0 + Vector3(0, -l0 + 1.0, 0)
	_place(at - (P.hands[1].local - P.head_local), 0.0)
	P.update_vr(DT, now)
	P.vel = Vector3(3.0, -1.5, 0)
	rp.fake["1:grip"] = 1.0
	step.call(1)
	res["grabbed"] = P.rope_on and rp.swing_rope == 0
	var st := {"most": 0.0, "nan": false, "fold": 9.0, "far": 0.0, "off": 0.0}
	for i in range(int(4.0 / DT)):
		step.call(1)
		st["most"] = maxf(st["most"], rp.swing_p.distance_to(a0) / rp.swing_s)
		st["far"] = maxf(st["far"], Vector2(P.hands[1].pos.x - a0.x, P.hands[1].pos.z - a0.z).length())
		st["off"] = maxf(st["off"], rp._closest(0, P.hands[1].pos)[0])
		for k in range(1, RealRopes.N):
			var p: PackedVector3Array = rr.pts[0]
			st["nan"] = st["nan"] or is_nan(p[k].x)
			st["fold"] = minf(st["fold"], p[k + 1].distance_to(p[k - 1]) / (2.0 * l0 / RealRopes.N))
	res["stretch_most_pct"] = snappedf((st["most"] - 1.0) * 100.0, 0.1)
	res["stretches_like_a_rope"] = st["most"] > 1.008 and st["most"] < 1.0 + RealRopes.STRETCH * 3.05
	res["you_swing"] = st["far"] > 1.0
	res["hand_stays_on_it"] = st["off"] < 0.2
	res["hand_off_rope_m"] = snappedf(st["off"], 0.001)
	res["no_sharp_folds"] = st["fold"] > 0.35 and not st["nan"]
	res["folds_least"] = snappedf(st["fold"], 0.01)
	# let go: you fly on, and the rope swings by itself
	rp.fake["1:grip"] = 0.0
	step.call(1)
	var fling := P.vel.length()
	_place(Vector3(2, 1.6, 9), 0.0)
	step.call(30)
	var e1: Vector3 = rr.pts[0][RealRopes.N]
	step.call(20)
	var e2: Vector3 = rr.pts[0][RealRopes.N]
	res["let_go"] = not P.rope_on and fling > 0.2
	res["rope_keeps_swinging"] = e1.distance_to(e2) > 0.05
	# a hand can push it without holding it
	step.call(500)
	var mid: Vector3 = rr.pts[1][20]
	_place(mid - Vector3(0.3, 0.0, 0.0) - (P.hands[1].local - P.head_local), 0.0)
	var pushed := {"far": 0.0}
	for i in range(30):
		P.rig_pos.x += 0.012
		P.vel = Vector3.ZERO
		step.call(1)
		pushed["far"] = maxf(pushed["far"], ((rr.pts[1][20] as Vector3) - mid).length())
	res["hands_push_it"] = pushed["far"] > 0.03
	# the rest of the game sees the same rope; and back to normal
	var same: bool = (rp.pts[0] as PackedVector3Array).size() == Ropes.SEGS + 1 and (rp.pts[0][Ropes.SEGS] as Vector3).distance_to(rr.pts[0][RealRopes.N]) < 0.001
	rr.set_on(false)
	step.call(700)
	res["same_rope_for_the_game"] = same
	res["normal_again"] = (rp.segs[0][0] as Node3D).visible
	rp.real = null
	rr.queue_free()
	rp.fake = {}
	_reset(_open(Vector3(2, 1.5, 9)))
	return res


func _rope_check() -> Dictionary:
	var res := {}
	var rp: Ropes = m.ropes
	var ph: Phys = m.level.phys
	res["ropes"] = Ropes.ROPES.size()
	var worst := INF
	for r in Ropes.ROPES:
		var a: Vector3 = r[0]
		var l: float = r[1]
		for k in range(1, 21):
			var p := a + Vector3(0, -l * k / 20.0, 0)
			worst = minf(worst, ph.sdf(p.x, p.y, p.z, ph.gather(p.x, p.y, p.z, 0.3)))
	res["rope_clearance_m"] = snappedf(worst, 0.01)
	var step := func(n: int) -> void:
		for i in range(n):
			rp.update(DT, now)
			P.update_vr(DT, now)
			now += DT
	var a0: Vector3 = Ropes.ROPES[0][0]
	var l0: float = Ropes.ROPES[0][1]
	rp.fake = {"0:grip": 0.0, "1:grip": 0.0}
	P.head_local = Vector3(0, 1.6, 0)
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.6, -0.1)
	P.hands[1].local = P.head_local + Vector3(0.0, 0.45, -0.1)
	var grab_at := a0 + Vector3(0, -l0 + 0.7, 0)
	_place(grab_at - (P.hands[1].local - P.head_local), 0.0)
	P.update_vr(DT, now)
	now += DT
	res["hand_near_rope_m"] = snappedf(rp._closest(0, P.hands[1].pos)[0], 0.01)
	P.vel = Vector3(3.5, 0, 0) # running at it
	rp.fake["1:grip"] = 1.0
	step.call(1)
	res["grabbed"] = P.rope_on and rp.swing_rope == 0
	var st := {"max_out": 0.0, "off_rope": 0.0, "min_head": 1e9, "gap": 1e9, "tilt": 0.0}
	for i in range(int(3.0 / DT)):
		step.call(1)
		var hp: Vector3 = P.hands[1].pos
		st["max_out"] = maxf(st["max_out"], Vector2(hp.x - a0.x, hp.z - a0.z).length())
		st["off_rope"] = maxf(st["off_rope"], hp.distance_to(a0) - rp.swing_s)
		st["min_head"] = minf(st["min_head"], P.head.y)
		# the rope below your hand hangs around your head, not through it
		var rq: PackedVector3Array = rp.pts[0]
		for k in range(2, Ropes.SEGS + 1):
			st["gap"] = minf(st["gap"], rq[k].distance_to(P.head) - Ropes.RADIUS)
		var sd := rp.swing_p - a0
		st["tilt"] = maxf(st["tilt"], rad_to_deg(acos(clampf(-sd.y / sd.length(), -1.0, 1.0))))
	res["swing_reach_m"] = snappedf(st["max_out"], 0.01)
	res["hand_stays_on_rope"] = st["off_rope"] < 0.05
	res["head_lowest_y"] = snappedf(st["min_head"], 0.01)
	res["rope_head_gap_m"] = snappedf(st["gap"], 0.01)
	res["max_tilt_deg"] = snappedf(st["tilt"], 0.1)
	# every drawn piece of the (now leaning) rope runs between its two points
	var seg_err := 0.0
	var q: PackedVector3Array = rp.pts[0]
	var lst: Array = rp.segs[0]
	for k in range(Ropes.SEGS):
		var t: Transform3D = (lst[k] as MeshInstance3D).global_transform
		var top := t.origin + t.basis.y * 0.5
		var bot := t.origin - t.basis.y * 0.5
		seg_err = maxf(seg_err, minf(top.distance_to(q[k + 1]) + bot.distance_to(q[k]), top.distance_to(q[k]) + bot.distance_to(q[k + 1])))
	res["rope_lean_now_deg"] = snappedf(rad_to_deg(acos(clampf(-(q[3] - q[0]).normalized().y, -1.0, 1.0))), 0.1)
	res["pieces_follow_rope"] = seg_err < 0.05
	var v_before: Vector3 = rp.swing_v
	rp.fake["1:grip"] = 0.0
	step.call(1)
	res["let_go"] = not P.rope_on and rp.swing_rope == -1
	res["fling_speed"] = snappedf(P.vel.length(), 0.01)
	res["fling_matches_swing"] = P.vel.distance_to(v_before * 1.1) < 1.0
	# climb: hang on with the right hand, then grab higher with the left (the
	# rope still swings after you let go, so reach for where it is now)
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.6, -0.1)
	var rope_now: PackedVector3Array = rp.pts[0]
	_place(rope_now[Ropes.SEGS - 1] - (P.hands[1].local - P.head_local), 0.0)
	P.vel = Vector3.ZERO
	P.update_vr(DT, now)
	now += DT
	rp.fake["1:grip"] = 1.0
	# (the rope is still bent from swinging: you drop onto it smoothly until it
	# goes tight, no jump)
	var cst := {"step": 0.0, "last": P.head}
	for i in range(int(0.3 / DT)):
		step.call(1)
		cst["step"] = maxf(cst["step"], P.head.distance_to(cst["last"]))
		cst["last"] = P.head
	res["bent_rope_grab_max_step_cm"] = snappedf(cst["step"] * 100.0, 0.1)
	var s_low: float = rp.swing_s
	P.hands[0].local = P.hands[1].local + Vector3(0, 0.35, 0)
	step.call(2)
	rp.fake["0:grip"] = 1.0
	step.call(2)
	res["climbed_up_m"] = snappedf(s_low - rp.swing_s, 0.01)
	rp.fake = {}
	rp._let_go_all(false)
	P.rope_on = false
	# online: someone else hangs on rope 1 two metres down, their hand off to
	# the side: the rope bends to their hand
	var held_at: Vector3 = Ropes.ROPES[1][0] + Vector3(0.9, -1.8, 0.3)
	rp.others = [[1, 2.0, held_at]]
	for i in range(30):
		rp.update(DT, now)
		now += DT
	var seg_len: float = Ropes.ROPES[1][1] / Ropes.SEGS
	var pinned: Vector3 = rp.pts[1][int(round(2.0 / seg_len))]
	res["rope_follows_their_hand_cm"] = snappedf(pinned.distance_to(held_at) * 100.0, 0.1)
	res["rope_follows_their_hand"] = pinned.distance_to(held_at) < 0.01
	rp.others = []
	return res


## V2.0's smoother moves. Letting go with one of two stuck hands eases you over
## to the other one (no jump, no fling sideways out of nowhere; the old way is
## run too, to compare). On a rope you hang from right where you grab,
## switching hands doesn't drop you, pulling the rope as you swing pumps it
## higher (holding still or slow moves don't), and pulling as you let go
## throws you farther.
func _moves_check() -> Dictionary:
	var res := {}
	for ease in [VRPlayer.HANDOFF_EASE, 0.0]:
		P.handoff_ease = ease
		_reset(_open(Vector3(2, 1.5, 9)))
		_steps(1.0, func(_t): pass)
		var both_down := P.hands[0].contact and P.hands[1].contact
		# pull the hands apart along the ground: the body stays between them
		_steps(0.3, func(t):
			var k := minf(1.0, t / 0.3)
			P.hands[0].local.x = -0.2 - 0.3 * k
			P.hands[1].local.x = 0.2 + 0.3 * k)
		var x0 := P.head.x
		var st := {"step": 0.0, "last": P.head}
		# lift the right hand: the left one was holding you 0.3 m off its spot
		P.hands[1].local.y = 1.5
		_steps(0.06, func(_t):
			st["step"] = maxf(st["step"], P.head.distance_to(st["last"]))
			st["last"] = P.head)
		# ...and let go with the left one too, right away
		P.hands[0].local.y = 1.5
		_steps(DT * 2.0, func(_t): pass)
		var fling := Vector2(P.vel.x, P.vel.z).length()
		res["new" if ease > 0.0 else "old"] = {"both_down": both_down, "moved_cm": snappedf((st["last"].x - x0) * 100.0, 0.1),
			"max_step_cm": snappedf(st["step"] * 100.0, 0.1), "sideways_fling": snappedf(fling, 0.01)}
	P.handoff_ease = VRPlayer.HANDOFF_EASE
	res["handoff_smooth"] = res["new"]["max_step_cm"] < 5.0 and res["old"]["max_step_cm"] > 10.0
	res["no_fling_from_it"] = res["new"]["sideways_fling"] < 0.6 and res["old"]["sideways_fling"] > 2.0

	# -- ropes
	var rp: Ropes = m.ropes
	var a0: Vector3 = Ropes.ROPES[0][0]
	_rope_straight(rp, 0)
	var step := func(n: int, fn: Callable) -> void:
		for i in range(n):
			fn.call(i * DT)
			rp.update(DT, now)
			P.update_vr(DT, now)
			now += DT
	var idle := func(_t): pass
	# hang from rope 0 with the right hand, still; returns where the rope was
	var hang := func() -> void:
		rp._let_go_all(false)
		P.rope_on = false
		rp.fake = {"0:grip": 0.0, "1:grip": 0.0}
		P.head_local = Vector3(0, 1.6, 0)
		P.hands[0].local = P.head_local + Vector3(-0.25, -0.6, -0.1)
		P.hands[1].local = P.head_local + Vector3(0.0, 0.45, -0.3)
		var q: PackedVector3Array = rp.pts[0]
		# 12 cm beside the rope, near its bottom
		_place(q[Ropes.SEGS - 2] + Vector3(0.12, 0, 0) - (P.hands[1].local - P.head_local), 0.0)
		P.update_vr(DT, now)
		now += DT
		rp.fake["1:grip"] = 1.0
	hang.call()
	var head_before := P.head
	step.call(1, idle)
	res["rope_grabbed"] = rp.swing_rope == 0 and rp.swing_hand == 1
	res["grab_jump_cm"] = snappedf(P.head.distance_to(head_before) * 100.0, 0.1)
	# grab 30 cm lower with the left hand (you still hang from the right), move
	# that hand up 20 cm, then let go with the right: you hang from the left
	# from where it is now
	var rh: Vector3 = P.hands[1].pos
	P.hands[0].local = P.hands[1].local + Vector3(0, -0.3, 0)
	step.call(2, idle)
	rp.fake["0:grip"] = 1.0
	step.call(1, idle)
	var left_holds: bool = rp.held[0] == 0 and rp.swing_hand == 1
	P.hands[0].local += Vector3(0, 0.2, 0)
	step.call(2, idle)
	head_before = P.head
	rp.fake["1:grip"] = 0.0
	step.call(1, idle)
	res["switched_hands"] = left_holds and rp.swing_hand == 0 and P.rope_on
	res["switch_jump_cm"] = snappedf(P.head.distance_to(head_before) * 100.0, 0.1)
	res["hang_smooth"] = res["grab_jump_cm"] < 1.0 and res["switch_jump_cm"] < 2.0
	# pumping: three ways of hanging on for 10 s, from still
	var pumps := {}
	for how in ["still", "slow", "pump"]:
		hang.call()
		step.call(1, idle)
		# (start hanging straight down, still)
		rp.swing_p = a0 + Vector3(0, -rp.swing_s, 0)
		rp.swing_v = Vector3.ZERO
		var base: Vector3 = P.hands[1].local
		var ps := {"x": 0.0, "reach": 0.0, "dir": 1.0}
		step.call(int(10.0 / DT), func(t):
			if how == "slow":
				# drifting the hand around slowly (0.3 m/s): not a pump
				ps["x"] = 0.3 * sin(t * 1.0)
			elif how == "pump":
				# row: move the hand the opposite way to the swing, 1.4 m/s
				if absf(rp.swing_v.x) > 0.05:
					ps["dir"] = -signf(rp.swing_v.x)
				ps["x"] = clampf(ps["x"] + ps["dir"] * 1.4 * DT, -0.35, 0.35)
			P.hands[1].local = base + Vector3(ps["x"], 0, 0)
			var d: Vector3 = rp.swing_p - a0
			ps["reach"] = maxf(ps["reach"], Vector2(d.x, d.z).length()))
		pumps[how] = snappedf(ps["reach"], 0.01)
	res["swing_reach_m"] = pumps
	res["pumping_works"] = pumps["pump"] > 1.2 and pumps["still"] < 0.1 and pumps["slow"] < 0.1
	# pull-fling: hang still, then let go either holding still or at the end of
	# a quick pull (hand 45 cm toward you in 0.15 s)
	var flings := {}
	for how in ["still", "pull"]:
		hang.call()
		step.call(20, idle)
		rp.swing_v = Vector3.ZERO
		var base: Vector3 = P.hands[1].local
		if how == "pull":
			step.call(int(0.15 / DT), func(t):
				P.hands[1].local = base + Vector3(0, 0, 0.45 * minf(1.0, (t + DT) / 0.15)))
		rp.fake["1:grip"] = 0.0
		step.call(1, idle)
		flings[how] = {"speed": snappedf(P.vel.length(), 0.01), "forward": snappedf(-P.vel.z, 0.01)}
	res["fling"] = flings
	res["pull_fling_works"] = flings["pull"]["forward"] > 3.0 and flings["still"]["speed"] < 1.0 \
		and flings["pull"]["speed"] <= VRPlayer.MAX_JUMP * 1.25 + 0.01
	rp.fake = {}
	rp._let_go_all(false)
	P.rope_on = false
	_rope_straight(rp, 0)
	return res


## A rope hanging straight down and still again (after a test swung it).
func _rope_straight(rp: Ropes, r: int) -> void:
	var a: Vector3 = Ropes.ROPES[r][0]
	var l: float = Ropes.ROPES[r][1]
	var p := PackedVector3Array()
	for i in range(Ropes.SEGS + 1):
		p.append(a + Vector3(0, -l * i / Ropes.SEGS, 0))
	rp.pts[r] = p
	rp.old[r] = p.duplicate()


## Ingame console: owners only, X + A opens it on the left hand, and it shows
## the real log: info white, warnings yellow, errors red.
func _console_check() -> Dictionary:
	var res := {}
	var c: InGameConsole = m.console
	# Godot's harmless Quest startup noise (an empty "visibility mask") isn't
	# shown; real errors still are
	var n0 := c.entries.size()
	c.add_line('ERROR: Condition "array_len == 0" is true. Returning: ERR_INVALID_DATA')
	c.add_line("   at: mesh_create_surface_data_from_arrays (servers/rendering_server.cpp:1193)")
	c.add_line("ERROR: Index (uint32_t)p_surface = 0 is out of bounds (mesh->surface_count = 0).")
	c.add_line("   at: mesh_surface_set_material (drivers/gles3/storage/mesh_storage.cpp:584)")
	res["quest_mask_noise_hidden"] = c.entries.size() == n0
	c.add_line("ERROR: something real")
	c.add_line("   at: somewhere.cpp:1")
	res["real_errors_still_shown"] = c.entries.size() == n0 + 2
	var had := P.owned.duplicate()
	var press := func(x: bool, a: bool) -> void:
		c.fake = {"0": x, "1": a}
		c.update(DT, now)
		now += DT
	P.owned = PackedStringArray()
	press.call(true, true)
	res["needs_owner_badge"] = not c.open
	press.call(false, false)
	P.owned.append("owner_badge")
	m.roles.is_owner = true # (the test plays the owner)
	press.call(true, false)
	res["x_alone_does_nothing"] = not c.open
	press.call(true, true)
	res["x_and_a_opens"] = c.open and c.panel.visible and c.panel.get_parent() == P.hands[0].node
	res["title"] = c.title.text
	res["watch_hidden"] = m.ui.hide_watch
	res["log_file_found"] = FileAccess.file_exists(c.log_path)
	print("console check: an info line")
	push_warning("console check: a warning line")
	push_error("console check: an error line")
	c.poll_at = 0.0
	press.call(true, true) # still holding both: stays open, reads the new lines
	var kinds := {}
	for e in c.entries:
		var t: String = e[0]
		if t.contains("console check: "):
			kinds[t.get_slice("console check: ", 1)] = e[1]
	res["info_is_info"] = kinds.get("an info line", -1) == InGameConsole.INFO
	res["warning_is_warning"] = kinds.get("a warning line", -1) == InGameConsole.WARN
	res["error_is_error"] = kinds.get("an error line", -1) == InGameConsole.ERR
	var shown := {}
	for r in c.rows:
		if r.text.contains("console check: "):
			shown[r.text.get_slice("console check: ", 1)] = r.modulate
	var none := Color(0, 0, 0, 0)
	res["white_yellow_red"] = shown.get("an info line", none) == InGameConsole.COLORS[0] \
		and shown.get("a warning line", none) == InGameConsole.COLORS[1] \
		and shown.get("an error line", none) == InGameConsole.COLORS[2]
	c.add_line("long " + "x".repeat(110))
	c._show()
	var li := -1
	for r in range(InGameConsole.ROWS):
		if c.rows[r].text.begins_with("long "):
			li = r
	res["long_lines_wrap"] = li >= 0 and li + 2 < InGameConsole.ROWS and c.rows[li + 1].text.begins_with("  x") and c.rows[li + 2].text.begins_with("  x")
	press.call(false, false)
	press.call(true, true)
	res["x_and_a_again_closes"] = not c.open and not c.panel.visible and not m.ui.hide_watch
	press.call(false, false)
	c.fake = {}
	P.owned = had
	m.roles.is_owner = false
	return res


## Budget menu: owners only, A + Y opens it on the left hand, every row shows a
## number, bars are colored by how much of the budget is used, and it shares
## the spot with the Ingame console.
func _budget_check() -> Dictionary:
	var res := {}
	var b: BudgetMenu = m.budget
	var c: InGameConsole = m.console
	var had := P.owned.duplicate()
	var press := func(a: bool, y: bool) -> void:
		b.fake = {"1:ax_button": a, "0:by_button": y}
		b.update(DT, now)
		now += DT
	P.owned = PackedStringArray()
	press.call(true, true)
	res["needs_owner_badge"] = not b.open
	press.call(false, false)
	P.owned.append("owner_badge")
	m.roles.is_owner = true # (the test plays the owner)
	press.call(true, false)
	res["a_alone_does_nothing"] = not b.open
	press.call(false, false)
	press.call(false, true)
	res["y_alone_does_nothing"] = not b.open
	press.call(true, true)
	res["a_and_y_opens"] = b.open and b.panel.visible and b.panel.get_parent() == P.hands[0].node
	res["title"] = b.title.text
	res["watch_hidden"] = m.ui.hide_watch
	var rows_ok := true
	var digit := RegEx.create_from_string("\\d")
	for i in range(BudgetMenu.ROW_NAMES.size()):
		var t: String = b.labels[i].text
		rows_ok = rows_ok and t.begins_with(BudgetMenu.ROW_NAMES[i]) and digit.search(t.substr(11)) != null
	res["every_row_has_a_number"] = rows_ok
	res["rows"] = b.labels.map(func(l: Label3D) -> String: return l.text)
	var bars_ok := true
	for i in range(6):
		bars_ok = bars_ok and b.fractions[i] >= 0.0 and b.bars[i].visible
	res["bars_on_budget_rows_only"] = bars_ok and not b.bars[6].visible and not b.bars[7].visible
	res["green_yellow_red"] = BudgetMenu.color_for(0.5, false) == BudgetMenu.GREEN and BudgetMenu.color_for(0.7, false) == BudgetMenu.YELLOW \
		and BudgetMenu.color_for(0.95, false) == BudgetMenu.RED and BudgetMenu.color_for(1.0, true) == BudgetMenu.GREEN \
		and BudgetMenu.color_for(0.85, true) == BudgetMenu.YELLOW and BudgetMenu.color_for(0.5, true) == BudgetMenu.RED
	res["short_numbers"] = BudgetMenu.short(108204.0) == "108k" and BudgetMenu.short(1000000.0) == "1.0M" and BudgetMenu.short(126.0) == "126"
	# one spot on your hand: the console and the budget menu replace each other
	c.set_open(true)
	res["console_closes_budget"] = c.open and not b.open
	press.call(false, false)
	press.call(true, true)
	res["budget_closes_console"] = b.open and not c.open
	press.call(false, false)
	press.call(true, true)
	res["a_and_y_again_closes"] = not b.open and not b.panel.visible and not m.ui.hide_watch
	press.call(false, false)
	b.fake = {}
	P.owned = had
	m.roles.is_owner = false
	return res


## Playing on a computer: land, walk, jump, click START on the spawn stand,
## click WARDROBE (the dark room and back), and owner panels facing you.
func _desktop_check() -> Dictionary:
	var res := {}
	var was_mode: String = m.mode
	m.mode = "desktop"
	m.desk_test = true
	P.visible = true
	P.spawn_point = Vector3(0.0, 1.5, 17.5)
	P.start_desktop()
	m.game.set_human(true)
	m.desk = {"fwd": 0.0, "strafe": 0.0, "jump": false, "sprint": false, "reach": false, "yaw": 0.0, "pitch": -0.08}
	var run := func(seconds: float) -> void:
		for i in range(int(seconds / DT)):
			m.step(DT, now)
			now += DT
	run.call(1.5)
	var lst: PackedInt32Array = m.level.phys.gather(P.head.x, P.head.y - 1.0, P.head.z, 2.0)
	res["stands_on_ground"] = P.vel.length() < 0.2 and m.level.phys.sdf(P.head.x, P.head.y - 0.7, P.head.z, lst) < 0.05
	var z0 := P.head.z
	m.desk["fwd"] = 1.0
	run.call(1.0)
	m.desk["fwd"] = 0.0
	res["walks_forward_m"] = snappedf(z0 - P.head.z, 0.01)
	run.call(0.5)
	var y0 := P.head.y
	var top := y0
	m.desk["jump"] = true
	for i in range(int(0.8 / DT)):
		m.step(DT, now)
		now += DT
		m.desk["jump"] = false
		top = maxf(top, P.head.y)
	res["jumps_m"] = snappedf(top - y0, 0.01)
	run.call(1.0)
	# walk up to START on the spawn stand and click it
	var poke := func(id: String) -> bool:
		var b: Dictionary = m.ui.buttons.filter(func(x) -> bool: return x["id"] == id)[0]
		var at: Vector3 = m.ui.panel.global_transform * Vector3(b["x"], b["y"], b["z"] + GameUI.BTN_D * 0.5)
		var n: Vector3 = m.ui.panel.global_transform.basis.z.normalized()
		var flat := Vector3(n.x, 0.0, n.z).normalized()
		P.desk_body = Vector3(at.x, at.y, at.z) + flat * 0.75
		P.vel = Vector3.ZERO
		run.call(0.6)
		for i in range(int(0.5 / DT)):
			var to := at - P.head
			m.desk["yaw"] = atan2(-to.x, -to.z)
			m.desk["pitch"] = atan2(to.y, Vector2(to.x, to.z).length())
			m.desk["reach"] = i > 5
			m.step(DT, now)
			now += DT
			if "--dbg" in m.args and i < 24:
				var dl: Vector3 = m.ui.panel.global_transform.affine_inverse() * P.hands[1].pos
				var hl: Vector3 = m.ui.panel.global_transform.affine_inverse() * P.head
				print(i, " head ", P.head.snappedf(0.01), " in panel ", hl.snappedf(0.01), " hand ", dl.snappedf(0.01), " reach ", snappedf(P.desk_reach, 0.01), " press ", m.ui.last_press, " pitch ", snappedf(m.desk["pitch"], 0.01))
		m.desk["reach"] = false
		var lp: Vector3 = m.ui.panel.global_transform.affine_inverse() * P.hands[1].pos
		res["poke_" + id] = [snappedf(P.head.distance_to(at), 0.01), snappedf(lp.x - b["x"], 0.01), snappedf(lp.y - b["y"], 0.01), snappedf(lp.z, 0.01)]
		run.call(0.3)
		return true
	m.game.stop_round(true)
	var p0: int = m.ui.presses
	poke.call("start")
	res["start_presses"] = m.ui.presses - p0
	res["pressed"] = m.ui.last_press
	res["state_after_start"] = m.game.state
	res["click_start_starts_round"] = m.game.state == "countdown" or m.game.state == "play"
	m.game.stop_round(true)
	run.call(0.4)
	poke.call("color")
	res["click_wardrobe_opens_room"] = P.room_mode and P.head.distance_to(Wardrobe.ROOM_POS) < 0.05
	# resting hands don't press anything: only a click's reach does
	var wp: int = m.wardrobe.presses
	m.desk["yaw"] = 0.0
	m.desk["pitch"] = -0.6
	run.call(1.0)
	res["resting_hands_press_nothing"] = m.wardrobe.presses == wp and m.wardrobe.view == "menu"
	m.wardrobe.exit_room()
	run.call(0.6)
	res["back_from_room"] = not P.room_mode and P.head.distance_to(Wardrobe.ROOM_POS) > 50.0
	# a first visit's name room: when you're done you land at the spawn, not in the sky
	m.wardrobe.enter(true)
	run.call(0.3)
	m.wardrobe.exit_room()
	run.call(1.0)
	res["first_room_lands_at_spawn"] = not P.room_mode and P.head.distance_to(P.spawn_point) < 2.0
	# owner panels show up in front of you, facing you
	var had := P.owned.duplicate()
	P.owned.append("owner_badge")
	m.roles.is_owner = true # (the test plays the owner)
	m.console.fake = {"0": true, "1": true}
	run.call(0.1)
	m.console.fake = {"0": false, "1": false}
	run.call(0.1)
	var pt: Transform3D = m.console.panel.global_transform
	res["panel_faces_you"] = m.console.open and pt.basis.z.normalized().dot(P.head_basis.z.normalized()) > 0.98 \
		and absf(P.head.distance_to(pt.origin) - 0.45) < 0.06
	m.console.set_open(false)
	m.console.fake = {}
	P.owned = had
	m.roles.is_owner = false
	m.game.set_human(false)
	m.desk_test = false
	m.mode = was_mode
	return res


## Testing menu: owners only, Y + B opens it on the left hand; poke an effect
## to pick it, pull the trigger to spawn it; it shares the spot with the
## console and the Budget menu.
func _testing_check() -> Dictionary:
	var res := {}
	var tm: TestingMenu = m.testing
	var c: InGameConsole = m.console
	var had := P.owned.duplicate()
	_reset(Vector3(0.0, 1.5, 15.0))
	var press := func(y: bool, b: bool) -> void:
		tm.fake["0:by_button"] = y
		tm.fake["1:by_button"] = b
		tm.update(DT, now)
		now += DT
	var tick := func(n: int) -> void:
		for i in range(n):
			tm.update(DT, now)
			now += DT
	tm.fake["trigger"] = 0.0
	P.owned = PackedStringArray()
	press.call(true, true)
	res["needs_owner_badge"] = not tm.open
	press.call(false, false)
	P.owned.append("owner_badge")
	m.roles.is_owner = true # (the test plays the owner)
	press.call(true, false)
	res["y_alone_does_nothing"] = not tm.open
	press.call(false, false)
	press.call(false, true)
	res["b_alone_does_nothing"] = not tm.open
	press.call(true, true)
	res["y_and_b_opens"] = tm.open and tm.panel.visible and tm.panel.get_parent() == P.hands[0].node
	res["title"] = tm.title.text
	res["effects"] = tm.buttons.size()
	press.call(false, false)
	# poke RITUAL with the right hand: picked (yellow), and the hint says so
	var rb: Dictionary = tm.buttons.filter(func(b) -> bool: return b["id"] == "ritual")[0]
	tm.fake_poke = tm.panel.global_transform * Vector3(rb["x"], rb["y"], TestingMenu.BTN_D * 0.5)
	tick.call(1)
	tm.fake_poke = tm.panel.global_transform * Vector3(0, 0, 0.5)
	tick.call(1)
	res["poke_picks"] = tm.picked == "ritual" and tm.hint.text.ends_with("RITUAL") \
		and (rb["mat"].get_shader_parameter("color") as Color).is_equal_approx(TestingMenu.PICKED)
	# pull the trigger: one ritual circle; holding it down doesn't keep spawning
	var before := tm.root.get_child_count()
	tm.fake["trigger"] = 1.0
	tick.call(1)
	var one := tm.root.get_child_count() == before + 1
	tick.call(20)
	res["one_per_pull"] = one and tm.root.get_child_count() == before + 1
	tm.fake["trigger"] = 0.0
	tick.call(2)
	# every effect spawns and tidies itself up
	for it in TestingMenu.ITEMS:
		tm.spawn(it[0], P.head + Vector3(0, 0, -1.5))
	var count := tm.spawned.size()
	res["not_alone_starts"] = m.notalone.phase == "voice" and m.notalone.forced
	m.notalone.stop()
	tick.call(int(9.0 / DT))
	res["all_effects_clean_up"] = count >= 6 and tm.spawned.is_empty()
	# the ghost chair: after 3 s the ghost fuzz sits on its chair
	tm.spawn("ghost", P.head + Vector3(0, 0, -1.5))
	tick.call(int(3.0 / DT))
	var g: RemoteAvatar = tm.spawned[0]["node"]
	res["ghost_sits"] = g.chair != null and g.chair.visible and absf(g.body_mat.albedo_color.a - RemoteAvatar.GHOST_ALPHA) < 0.01 \
		and g.body_root.global_position.distance_to(g.seat + g.chair_basis * Vector3(0, RemoteAvatar.SEAT_Y + RemoteAvatar.SIT_UP, 0.03)) < 0.06
	# one spot on your hand: the console replaces Testing, and back
	c.set_open(true)
	res["console_closes_testing"] = c.open and not tm.open
	press.call(true, true)
	res["testing_closes_console"] = tm.open and not c.open
	press.call(false, false)
	press.call(true, true)
	res["y_and_b_again_closes"] = not tm.open and not m.ui.hide_watch
	press.call(false, false)
	for s in tm.spawned:
		s["node"].queue_free()
	tm.spawned.clear()
	tm.fake = {}
	tm.fake_poke = null
	P.owned = had
	m.roles.is_owner = false
	return res


## Online rooms, the parts that need no network: STUN replies, poses, MQTT
## packets, the name filter, the SERVERS board, and another player's fuzz
## going ghost on a chair and dissolving (simulated clock).
func _net_check() -> Dictionary:
	var res := {}
	var net: Net = m.net
	# STUN: a reply saying we're 203.0.113.7:54321 on the internet
	var tx := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
	var rep := PackedByteArray([0x01, 0x01, 0x00, 0x0C, 0x21, 0x12, 0xA4, 0x42])
	rep.append_array(tx)
	var xp := 54321 ^ 0x2112
	rep.append_array(PackedByteArray([0x00, 0x20, 0x00, 0x08, 0x00, 0x01, (xp >> 8) & 0xFF, xp & 0xFF, 203 ^ 0x21, 0 ^ 0x12, 113 ^ 0xA4, 7 ^ 0x42]))
	res["stun_reads_address"] = Net.parse_stun(rep, tx) == ["203.0.113.7", 54321]
	res["stun_ignores_strangers"] = Net.parse_stun(rep, PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])).is_empty()
	# a pose survives packing
	var pose := {"h": Vector3(1.5, 2.25, -3.0), "hq": Quaternion(Vector3.UP, 0.7), "l": Vector3(1.0, 1.4, -2.8),
		"lq": Quaternion(Vector3.RIGHT, 0.3), "r": Vector3(2.0, 1.3, -2.9), "rq": Quaternion.IDENTITY}
	var pb := PackedByteArray()
	pb.resize(Net.POSE_BYTES)
	Net.pack_pose(pb, 0, pose)
	var back := Net.unpack_pose(pb, 0)
	res["pose_round_trip"] = (back["h"] as Vector3).distance_to(pose["h"]) < 1e-4 and (back["r"] as Vector3).distance_to(pose["r"]) < 1e-4 \
		and (back["hq"] as Quaternion).angle_to(pose["hq"]) < 0.002 and (back["lq"] as Quaternion).angle_to(pose["lq"]) < 0.002
	# MQTT: a message split across two pieces still comes out whole
	var mc := MqttClient.new("ws://test", "t")
	var got := []
	mc.message.connect(func(t: String, p: PackedByteArray) -> void: got.append([t, p.get_string_from_utf8()]))
	var body := MqttClient._str("shroomscramble/v1/rooms")
	body.append_array("{\"k\":\"room\"}".to_utf8_buffer())
	var pkt := PackedByteArray([0x30, body.size()])
	pkt.append_array(body)
	mc.buf = pkt.slice(0, 9)
	mc._parse(0.0)
	var none_yet := got.is_empty()
	mc.buf.append_array(pkt.slice(9))
	mc._parse(0.0)
	res["mqtt_split_message"] = none_yet and got == [["shroomscramble/v1/rooms", "{\"k\":\"room\"}"]]
	# names other players see
	var rude := ""
	for i in range(Net.BAD[0].length()):
		rude += char((Net.BAD[0].unicode_at(i) - 97 + 13) % 26 + 97)
	res["names_kept"] = Net.clean_name("Pip") == "Pip" and Net.clean_name("SHRMONK") == "SHRMONK"
	res["bad_names_hidden"] = Net.clean_name("x" + rude.to_upper() + "y") == "SHRMONK" and Net.clean_name(rude.replace("i", "1")) == "SHRMONK"
	# another player: live, then away (chair, ghost, sitting), back, then dissolving
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, m.fx)
	av.set_profile("PIP", 3, "cap", "", false)
	var t0 := 500.0
	var head := _open(Vector3(1.5, 1.55, 11.0))
	for i in range(10):
		av.push_pose(t0 + i * 0.066, {"h": head, "hq": Quaternion.IDENTITY, "l": head + Vector3(-0.3, -0.5, -0.3),
			"lq": Quaternion.IDENTITY, "r": head + Vector3(0.3, -0.5, -0.3), "rq": Quaternion.IDENTITY})
	av.update(0.016, t0 + 0.7)
	res["avatar_shows"] = av.visible and (av.cur["h"] as Vector3).distance_to(head) < 0.01 and av.hat_mesh.visible
	res["avatar_color"] = av.body_mat.albedo_color.is_equal_approx(VRPlayer.COLORS[3])
	av.set_away(true, t0 + 1.0)
	var mid_hop := false
	for i in range(200):
		var t := t0 + 1.0 + i * 0.02
		av.update(0.02, t)
		if absf(t - (t0 + 2.0)) < 0.011:
			mid_hop = av.body_root.global_position.distance_to(av.walk_from) > 0.1
	res["chair_poofs_in"] = av.chair != null and av.chair.visible and av.chair.scale.x > 0.9
	res["ghostly"] = absf(av.body_mat.albedo_color.a - RemoteAvatar.GHOST_ALPHA) < 0.01
	res["hops_over"] = mid_hop
	var sit := av.seat + av.chair_basis * Vector3(0, RemoteAvatar.SEAT_Y + RemoteAvatar.SIT_UP, 0.03)
	res["sits_on_chair"] = av.body_root.global_position.distance_to(sit) < 0.06
	res["chair_on_ground"] = m.level.phys.sdf(av.seat.x, av.seat.y - 0.03, av.seat.z, m.level.phys.gather(av.seat.x, av.seat.y, av.seat.z, 1.0)) < 0.03
	res["name_says_away"] = av.name_tag.text.ends_with("(away)")
	av.set_away(false, t0 + 6.0)
	res["back_from_away"] = not av.chair.visible and av.body_mat.albedo_color.a > 0.99 and not av.name_tag.text.ends_with("(away)")
	av.set_away(true, t0 + 7.0)
	av.update(0.02, t0 + 10.0)
	av.dissolve(t0 + 10.0, false)
	av.update(0.02, t0 + 10.9)
	var half: float = av.dissolve_mat.get_shader_parameter("amount")
	var blue: bool = (av.body_mesh.material_override == av.dissolve_mat) and ((av.chair.get_child(0) as MeshInstance3D).material_override == av.dissolve_mat)
	av.update(0.02, t0 + 12.0)
	res["dissolves_blue_with_chair"] = blue and half > 0.4 and half < 0.6 and not av.visible
	av.queue_free()
	# the room's rules on the host: quiet 3 s = away, 30 s = removed (dissolve)
	net.mode = Net.HOSTING
	net.players = {0: net._me_entry(), 1: {"id": "x", "peer": 7, "name": "PIP", "color": 1, "hat": "", "badge": "", "black": false,
		"last_rx": t0, "afk": false, "away": false, "pose": {}}}
	net._host_presence(t0 + 2.0)
	var fresh: bool = not net.players[1]["away"]
	net._host_presence(t0 + 3.5)
	res["quiet_3s_away"] = fresh and net.players[1]["away"]
	net._host_presence(t0 + 29.0)
	var still_in := net.players.has(1)
	net._host_presence(t0 + 30.5)
	res["quiet_30s_removed"] = still_in and not net.players.has(1)
	# someone dissolving away really goes (it doesn't freeze, blue, where they were)
	var fav := RemoteAvatar.new()
	net.avatars_root.add_child(fav)
	fav.setup(m.level.meshes, m.fonts, m.level.phys, null)
	net.avatars[3] = fav
	net.clock = t0 + 40.0
	net._drop_avatar(3, "dissolve")
	var fading_shows := fav.visible and net.fading.has(fav)
	for i in range(30):
		net._fade_step(0.1, t0 + 40.0 + i * 0.1)
	res["dissolve_really_goes"] = fading_shows and (not is_instance_valid(fav) or fav.is_queued_for_deletion()) and net.fading.is_empty()
	net.players.clear()
	net.mode = Net.OFFLINE
	# a player's view of the host: quiet 3 s = reconnecting (ghost), 15 s = room closed
	net.mode = Net.JOINED
	net.players = {0: {"name": "HOSTY", "color": 0, "hat": "", "badge": "", "black": false, "last_rx": t0, "afk": false, "away": false, "pose": {}}}
	net.last_host_rx = t0
	net.clock = t0 + 3.5
	net._client_presence(t0 + 3.5)
	var host_ghost := net.host_away
	net._client_presence(t0 + 14.0)
	var not_yet := net.closing_at < 0.0
	net._client_presence(t0 + 15.5)
	res["host_quiet_3s_ghost"] = host_ghost
	res["host_quiet_15s_room_closes"] = not_yet and net.closing_at > 0.0 and net.closing_msg == "The room closed"
	net._finish_leaving()
	res["back_offline"] = net.mode == Net.OFFLINE and not m.game.online
	# AFK: a minute still = away, 1:50 = you leave
	net.mode = Net.JOINED
	net.clock = t0
	net._reset_afk()
	net._afk_step(t0 + 59.0)
	var not_afk := not net.afk
	net._afk_step(t0 + 60.5)
	var afk_now := net.afk
	net._afk_step(t0 + 109.0)
	var stays := net.closing_at < 0.0
	net._afk_step(t0 + 110.5)
	res["afk_1min_away"] = not_afk and afk_now
	res["afk_1m50_leaves"] = stays and net.closing_at >= 0.0 and net.closing_msg == "You were away too long"
	net._finish_leaving()
	# the SERVERS board: poke CODE, type 4 8 2 1, DEL, 1, OK -> looking for room 4821
	var board: ServerBoard = m.server_board
	res["board_on_ground"] = absf(m.level.phys.sdf(board.global_position.x, board.global_position.y - 0.03, board.global_position.z,
		m.level.phys.gather(board.global_position.x, board.global_position.y, board.global_position.z, 1.0))) < 0.06
	var far := board.global_position + Vector3(0, 5, 0)
	var poke := func(id: String) -> void:
		var bt: Dictionary = board.buttons[id]
		var at: Vector3 = board.face.global_transform * Vector3(bt["x"], bt["y"], ServerBoard.BTN_D * 0.5)
		board.fake_hands = [far, at]
		board.update(0.02, now)
		now += 0.5
		board.fake_hands = [far, far]
		board.update(0.02, now)
		now += 0.5
	board.refresh()
	res["board_buttons"] = board.buttons["host"]["mesh"].visible and board.buttons["private"]["mesh"].visible and board.buttons["code"]["mesh"].visible \
		and not board.buttons["leave"]["mesh"].visible
	poke.call("code")
	var keypad: bool = board.view == "code" and board.buttons["k5"]["mesh"].visible
	for k in ["k4", "k8", "k2", "k1", "kDEL", "k1"]:
		poke.call(k)
	var typed := board.typed
	poke.call("kOK")
	res["code_keypad"] = keypad and typed == "4821" and net.mode == Net.JOINING and net.code == "4821"
	net._fail("test")
	board.fake_hands = []
	board.view = "list"
	board.refresh()
	# the board is solid now: its face and posts stop you (the buttons stick out)
	var ph: Phys = m.level.phys
	var face_mid: Vector3 = board.global_transform * Vector3(0, ServerBoard.FACE_Y, -0.06)
	var post: Vector3 = board.global_transform * Vector3(ServerBoard.W * 0.5 + 0.08, 0.6, -0.05)
	var btn: Vector3 = board.face.global_transform * Vector3(-0.6, ServerBoard.BOTTOM_Y, ServerBoard.BTN_D + 0.04)
	res["board_face_solid"] = ph.sdf(face_mid.x, face_mid.y, face_mid.z, ph.gather(face_mid.x, face_mid.y, face_mid.z, 1.0)) < 0.0
	res["board_post_solid"] = ph.sdf(post.x, post.y, post.z, ph.gather(post.x, post.y, post.z, 1.0)) < 0.0
	res["buttons_still_reachable"] = ph.sdf(btn.x, btn.y, btn.z, ph.gather(btn.x, btn.y, btn.z, 1.0)) > VRPlayer.HAND_R
	# rounds online: Spore Tag needs 4 real players, the rest 2, COMBINED 7
	var g: Game = m.game
	g.online = true
	g.humans = 3
	var need := {}
	for mi in range(Game.MODES.size()):
		g.mode_idx = mi
		need[Game.MODES[mi]["id"]] = g.missing_players()
	g.mode_idx = 0
	g.online = false
	g.humans = 1
	res["missing_with_3"] = need
	res["min_players_right"] = need["tag"] == 0 and need["infection"] == 1 and need["combined"] == 4 and need["sword"] == 0
	return res


## Live online test, two copies of the game through a local message board:
##   -- --selftest --only=mphost   --brokers=ws://127.0.0.1:8883/mqtt
##   -- --selftest --only=mpjoin   --brokers=...   (public room)
##   -- --selftest --only=mpprivhost / mpprivjoin --codefile=PATH (private)
var mp_box := [""]


func _mp_run(seconds: float, until := Callable()) -> bool:
	var end := Time.get_ticks_msec() * 0.001 + seconds
	while Time.get_ticks_msec() * 0.001 < end:
		var t := Time.get_ticks_msec() * 0.001
		P.update_vr(1.0 / 60.0, t)
		m.net.update(1.0 / 60.0, t)
		if until.is_valid() and until.call():
			return true
		OS.delay_msec(16)
	return false


func _mp_arg(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _mp_host(priv: bool) -> Dictionary:
	var res := {}
	var net: Net = m.net
	P.pname = "HOSTY"
	_reset(Vector3(0.0, 1.5, 15.0))
	_place(Vector3(0.0, 1.6, 15.0), 0.0)
	net.host_room(priv)
	res["hosting"] = _mp_run(8.0, func() -> bool: return net.in_room())
	if priv:
		var f := FileAccess.open(_mp_arg("--codefile="), FileAccess.WRITE)
		f.store_string(net.code)
		f.close()
	res["someone_joined"] = _mp_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	res["their_name"] = net.players[s]["name"]
	_mp_run(3.0)
	var av: RemoteAvatar = net.avatars.get(s)
	res["sees_them"] = av != null and av.visible
	var seen_at: Vector3 = av.cur.get("h", Vector3.ZERO) if av else Vector3.ZERO
	res["sees_them_at"] = [snappedf(seen_at.x, 0.01), snappedf(seen_at.y, 0.01), snappedf(seen_at.z, 0.01)]
	res["my_head"] = [snappedf(P.head.x, 0.01), snappedf(P.head.y, 0.01), snappedf(P.head.z, 0.01)]
	if priv:
		# go quiet: after 15 s they give up on the room, and drop out here
		net.test_mute = true
		var t0 := Time.get_ticks_msec() * 0.001
		res["they_leave_when_host_quiet"] = _mp_run(40.0, func() -> bool: return net.players.size() == 1)
		res["after_s"] = snappedf(Time.get_ticks_msec() * 0.001 - t0, 0.1)
		net.test_mute = false
	else:
		res["saw_them_go_away"] = _mp_run(20.0, func() -> bool: return net.players.has(s) and net.players[s]["away"])
		res["chair_out"] = av != null and av.chair != null and av.chair.visible
		res["saw_them_come_back"] = _mp_run(20.0, func() -> bool: return net.players.has(s) and not net.players[s]["away"])
		res["saw_them_leave"] = _mp_run(20.0, func() -> bool: return net.players.size() == 1)
	net.leave("")
	_mp_run(1.0)
	res["closed_room"] = net.mode == Net.OFFLINE
	return res


func _mp_join(priv: bool) -> Dictionary:
	var res := {}
	var net: Net = m.net
	P.pname = "JOINY"
	_reset(Vector3(3.0, 1.5, 12.0))
	_place(Vector3(3.0, 1.6, 12.0), 0.0)
	if _mp_arg("--tied=") != "":
		# (build 111) our new stamp is tied to an older ID the host may not know
		m.identity.finish()
		Identity.test_tied = {m.identity.raw: _mp_arg("--tied=")}
		m.identity._use(m.identity.key)
		res["tied"] = m.identity.id != m.identity.raw
	if priv:
		mp_box[0] = ""
		res["got_code"] = _mp_run(40.0, func() -> bool:
			var f := FileAccess.open(_mp_arg("--codefile="), FileAccess.READ)
			if f:
				mp_box[0] = f.get_as_text().strip_edges()
			return str(mp_box[0]).length() == 4)
		net.join_code(mp_box[0])
	else:
		res["sees_room"] = _mp_run(40.0, func() -> bool:
			for e in net.room_list():
				if e[1]["name"] == "HOSTY's room":
					mp_box[0] = e[0]
					return true
			return false)
		net.join_room(mp_box[0])
	res["joined"] = _mp_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		res["status"] = net.status
		return res
	res["room_name"] = net.room_name
	_mp_run(3.0)
	var av: RemoteAvatar = net.avatars.get(0)
	res["sees_host"] = av != null and av.visible
	var seen_at: Vector3 = av.cur.get("h", Vector3.ZERO) if av else Vector3.ZERO
	res["sees_them_at"] = [snappedf(seen_at.x, 0.01), snappedf(seen_at.y, 0.01), snappedf(seen_at.z, 0.01)]
	res["my_head"] = [snappedf(P.head.x, 0.01), snappedf(P.head.y, 0.01), snappedf(P.head.z, 0.01)]
	res["ping_ms"] = net.ping_ms()
	if priv:
		var t0 := Time.get_ticks_msec() * 0.001
		res["host_ghost_when_quiet"] = _mp_run(12.0, func() -> bool: return net.host_away)
		res["room_closed_when_quiet"] = _mp_run(30.0, func() -> bool: return net.mode == Net.OFFLINE)
		res["closed_after_s"] = snappedf(Time.get_ticks_msec() * 0.001 - t0, 0.1)
	else:
		net.test_mute = true # as if our Wi-Fi died for 8 s
		_mp_run(8.0)
		net.test_mute = false
		_mp_run(6.0)
		net.leave("")
		_mp_run(1.5)
		res["left"] = net.mode == Net.OFFLINE
	return res


## Your player ID: made from your secret stamp the first time, the same every
## start after, and only your stamp's marks check out against it.
func _id_check() -> Dictionary:
	var res := {}
	var paths := ["user://selftest_id_key.pem", "user://selftest_id_key2.pem"]
	for p in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var a := Identity.new()
	a.setup(false, paths[0])
	var t0 := Time.get_ticks_msec()
	a.finish()
	res["stamp_made_ms"] = Time.get_ticks_msec() - t0
	res["id"] = a.id
	res["id_ok"] = a.ready and Identity.is_id(a.id)
	res["no_lookalikes"] = not (a.id.contains("O") or a.id.contains("0") or a.id.contains("I") or a.id.contains("1"))
	var b := Identity.new()
	b.setup(false, paths[0])
	res["same_id_next_start"] = b.ready and b.id == a.id
	var sig := a.sign("hello room 42")
	res["stamp_checks_out"] = Identity.verify(a.pub_pem, "hello room 42", sig)
	res["other_message_fails"] = not Identity.verify(a.pub_pem, "hello room 43", sig)
	var c := Identity.new()
	c.setup(false, paths[1])
	c.finish()
	res["copied_id_cant_stamp"] = not Identity.verify(c.pub_pem, "hello room 42", sig) and c.id != a.id
	res["internet_date_read"] = Identity.parse_http_date("Fri, 04 Dec 2026 02:16:42 GMT") == 1796350602.0
	# (V2.6.2) making the stamp goes wrong twice: it tries again and gets one
	paths.append_array(["user://selftest_id_key3.pem", "user://selftest_id_key4.pem", "user://selftest_id_key5.pem"])
	for p in paths.slice(2):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var d := Identity.new()
	d.test_broken = 2
	d.setup(false, paths[2])
	d.finish()
	res["stamp_goes_wrong_tries_again"] = d.ready and d.fails == 2 and Identity.is_id(d.id) and d.problem == "" and FileAccess.file_exists(paths[2])
	# ...every time: it says so (the menu and the SERVERS board tell you to restart)
	var e := Identity.new()
	e.test_broken = 99
	e.setup(false, paths[3])
	e.finish()
	res["never_works_says_so"] = not e.ready and e.id == "" and e.problem != "" and e.fails == 3
	# a broken stamp file: a new stamp (a new ID), kept for next time
	var bad := FileAccess.open(paths[4], FileAccess.WRITE)
	bad.store_string("-----BEGIN PRIVATE KEY-----\nnot a key\n-----END PRIVATE KEY-----\n")
	bad.close()
	var f := Identity.new()
	f.setup(false, paths[4])
	f.finish()
	var f2 := Identity.new()
	f2.setup(false, paths[4])
	res["broken_file_new_id"] = f.ready and Identity.is_id(f.id) and f2.ready and f2.id == f.id
	for p in paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	m.identity.finish()
	res["game_has_id"] = Identity.is_id(m.identity.id)
	return res


## The owner (the ID puzzle, the name's fingerprint), role passes, custom
## roles and bans, with stand-in stamps (the real owner's is on their headset).
func _roles_check() -> Dictionary:
	var res := {}
	# the real owner's ID and name are only checked by their fingerprints here
	res["owner_id_puzzle_solved"] = Identity.is_id(Roles.first_owner_id()) and Roles.first_owner_id().sha256_text() == "845783c43d4a215cb3a72a8827080d4d3b2a4c682cd43e0f0d6e05a6c8e78b47"
	# (V2.5.2) the owner's ID on their headset now: its own puzzle, and both count
	res["new_owner_id_puzzle_solved"] = Identity.is_id(Roles.owner_id()) and Roles.owner_id().sha256_text() == "0481f7c022e4af5f20832db8505e9866473a3112c7a77dccb4511c1e252eee74" \
		and Roles.is_owner_id(Roles.owner_id()) and Roles.is_owner_id(Roles.first_owner_id()) and not Roles.is_owner_id("") \
		and not Roles.is_owner_id("ABCDEFGHJKLMNPQRSTUV")
	var paths := ["user://selftest_owner.pem", "user://selftest_mod.pem", "user://selftest_co.pem"]
	var ids := []
	for p in paths:
		var i := Identity.new()
		i.setup(false, p)
		i.finish()
		ids.append(i)
	var own: Identity = ids[0]
	var mod: Identity = ids[1]
	var co: Identity = ids[2]
	Roles.test_owner_id = own.id
	var mk := func(who: Identity, owner: bool) -> Roles:
		var r := Roles.new()
		r.main = m
		r.identity = who
		r.player = P
		r.is_owner = owner
		return r
	var r_own: Roles = mk.call(own, true)
	var pk := r_own.make_pass(mod.id, "MODERATOR")
	res["pass_checks_out"] = Roles.check_pass(pk, mod.id).get("role", "") == "MODERATOR"
	res["pass_only_for_them"] = Roles.check_pass(pk, co.id).is_empty()
	var forged: Dictionary = pk.duplicate(true)
	forged["p"]["role"] = "OWNER"
	res["changed_pass_fails"] = Roles.check_pass(forged, mod.id).is_empty()
	var r_fake: Roles = mk.call(mod, true)
	res["non_owner_pass_fails"] = Roles.check_pass(r_fake.make_pass(co.id, "OWNER"), co.id).is_empty()
	var cb := Roles.check_pass(r_own.make_pass(mod.id, "CUSTOM", "BUILDER", {"test": false, "badge": true, "tag": true}), mod.id)
	res["custom_role"] = Roles.display(cb) == "BUILDER" and not cb["perms"]["test"] and cb["perms"]["badge"] and not cb["perms"]["ban"] \
		and Roles.color_of(cb) == Roles.CUSTOM_COLOR
	# (V2.8.0) PICKLES is an owner too (his ID checked by its fingerprint; out
	# in build 77, back in build 80), not one of the owner's own headsets; and
	# the developer is the owner's own headset now
	var keep_t := Roles.test_owner_id
	Roles.test_owner_id = ""
	res["pickles_is_an_owner"] = Identity.is_id(Roles.pickles_id()) \
		and Roles.pickles_id().sha256_text() == "c358a78c601c71b623ae59679a8467ec190a2fd9cddbd8931b79fa08e7f4780a" \
		and Roles.is_owner_id(Roles.pickles_id()) and not Roles.is_main_owner_id(Roles.pickles_id())
	res["developer_is_your_headset"] = Roles.is_developer_id(Roles.owner_id()) and not Roles.is_developer_id(Roles.pickles_id()) \
		and not Roles.is_developer_id(Roles.first_owner_id()) and not Roles.is_developer_id("")
	Roles.test_owner_id = keep_t
	# (V2.9.0) CO-DEVELOPER (V2.8.0's JUNIOR DEVELOPER) and DEVELOPER: from
	# the developer (the stand-in here) they count, with the Developer menu;
	# from an OWNER the owner made, they don't
	var cdv := Roles.check_pass(r_own.make_pass(mod.id, "CO-DEVELOPER"), mod.id)
	res["co_dev_from_developer"] = Roles.display(cdv) == "CO-DEVELOPER" and bool(Roles.perms_of(cdv).get("dev", false)) \
		and not bool(Roles.perms_of(cdv)["ban"]) and not bool(Roles.perms_of(cdv).get("hat", false))
	var dvp := Roles.check_pass(r_own.make_pass(mod.id, "DEVELOPER"), mod.id)
	res["developer_role_from_developer"] = Roles.display(dvp) == "DEVELOPER" and Roles.color_of(dvp) == Roles.DEV_COLOR \
		and bool(Roles.perms_of(dvp)["hat"]) and bool(Roles.perms_of(dvp)["badge"]) and bool(Roles.perms_of(dvp)["tag"])
	var jd := Roles.check_pass(r_own.make_pass(mod.id, "JUNIOR-DEVELOPER"), mod.id)
	res["old_junior_pass_is_co_dev"] = Roles.display(jd) == "CO-DEVELOPER" and bool(Roles.perms_of(jd).get("dev", false))
	var co_owner_pass := r_own.make_pass(co.id, "OWNER")
	var refused := true
	for rr in ["JUNIOR-DEVELOPER", "CO-DEVELOPER", "DEVELOPER"]:
		var jbody := {"v": 1, "id": mod.id, "role": rr, "name": "", "perms": Roles.ROLE_INFO[rr]["perms"],
			"at": 1, "by": co.pub_pem, "proof": co_owner_pass}
		if not Roles.check_pass({"p": jbody, "s": co.sign(Identity.canon(jbody))}, mod.id).is_empty():
			refused = false
	res["dev_roles_from_others_refused"] = refused and Roles.giver_ok(co_owner_pass, co.pub_pem)
	# (build 91) BETA TESTER: only from the developer; on top of the role someone
	# has; opens the test menus; and nobody sees it: no name, badge, cap,
	# nametag or PlayFab tag, and the room's host isn't told
	var btp := r_own.make_pass(mod.id, "BETA TESTER")
	res["beta_from_developer"] = str(Roles.check_pass(btp, mod.id).get("role", "")) == "BETA TESTER"
	var btb := {"v": 1, "id": mod.id, "role": "BETA TESTER", "name": "", "perms": {"test": true}, "at": int(co.now_unix()), "by": co.pub_pem, "proof": co_owner_pass}
	res["beta_from_others_refused"] = Roles.check_pass({"p": btb, "s": co.sign(Identity.canon(btb))}, mod.id).is_empty() \
		and not Roles.check_pass(co_owner_pass, co.id).is_empty()
	res["beta_name_is_taken"] = Roles.is_real_name("Beta Tester")
	var kept_p := [str(m.profile.get_value("roles", "pass", "")), str(m.profile.get_value("roles", "beta", ""))]
	var me_id: String = m.identity.id
	var rr0: Roles = m.roles
	var keep_o: Variant = rr0.role
	m.profile.set_value("roles", "pass", "")
	m.profile.set_value("roles", "beta", "")
	var was_owned: PackedStringArray = P.owned.duplicate()
	rr0.receive_role(r_own.make_pass(me_id, "CONTENT CREATOR"))
	rr0.receive_role(r_own.make_pass(me_id, "BETA TESTER"))
	rr0.load_saved()
	res["beta_on_top"] = rr0.beta and rr0.role_name() == "Content Creator" and rr0.can_test() and not rr0.can_dev() and not rr0.can_vent() \
		and not JSON.stringify(m.net._me_entry()).to_upper().contains("BETA") and m.playfab.role_key() != "BETA TESTER"
	m.profile.set_value("roles", "pass", "")
	rr0.load_saved()
	var me_b: Dictionary = m.net._me_entry()
	res["beta_alone_unseen"] = rr0.beta and rr0.can_test() and rr0.role_name() == "" and Badges.role_badge.is_empty() and str(me_b.get("role", "")) == "" \
		and not P.owned.has("role_badge") and not P.owned.has("nametag") and not P.owned.has("role_hat") and m.playfab.role_key() == ""
	rr0.receive_role(r_own.make_revoke(me_id))
	rr0.load_saved()
	res["beta_taken_away"] = not rr0.beta and not rr0.can_test()
	# (build 110) seeing GUS: on top of the role someone has, which stays; at
	# once; only from the developer; nobody else is told; and off again
	rr0.receive_role(r_own.make_pass(me_id, "CONTENT CREATOR"))
	rr0.receive_role(r_own.make_pass(me_id, "BETA TESTER"))
	rr0.load_saved()
	var gp := r_own.make_gus(me_id, true)
	var got_gus := rr0.receive_role(gp)
	res["gus_at_once_role_stays"] = got_gus == "GUS" and rr0.gus and rr0.beta and rr0.role_name() == "Content Creator" and rr0.my_pass()["p"]["role"] == "CONTENT CREATOR" \
		and m.vents.may_enter() and not m.vents.mod_ok() and not rr0.can_vent() and m.chatbot.mine()
	rr0.gus = false
	rr0.load_saved()
	res["gus_next_start_too"] = rr0.gus and rr0.beta and rr0.role_name() == "Content Creator" and rr0.gus_pass() == JSON.parse_string(JSON.stringify(gp))
	res["gus_nobody_told"] = not JSON.stringify(m.net._me_entry()).to_upper().contains("GUS") and m.playfab.role_key() != "GUS" and Roles.is_real_name("gus")
	# (another role, or none: GUS stays)
	rr0.receive_role(r_own.make_pass(me_id, "MODERATOR"))
	rr0.receive_role(r_own.make_revoke(me_id))
	rr0.load_saved()
	res["gus_stays_without_a_role"] = rr0.gus and rr0.role_name() == "" and not rr0.beta and m.vents.may_enter()
	# (an OWNER the owner made can't, nor a pass for someone else, nor a changed one)
	var gb := {"v": 1, "id": me_id, "role": "GUS", "at": int(co.now_unix()), "by": co.pub_pem, "proof": co_owner_pass}
	var g_changed: Dictionary = r_own.make_gus(mod.id, true)
	g_changed["p"]["id"] = me_id
	var off := r_own.make_gus(me_id, false)
	off["p"]["at"] += 1
	off["s"] = own.sign(Identity.canon(off["p"]))
	var older := rr0.receive_role({"p": gb, "s": co.sign(Identity.canon(gb))}) + rr0.receive_role(r_own.make_gus(mod.id, true)) + rr0.receive_role(g_changed)
	res["gus_only_from_the_developer"] = older == "" and rr0.gus
	res["gus_off_again"] = rr0.receive_role(off) == "NO GUS" and not rr0.gus and rr0.gus_pass().is_empty() and not m.vents.may_enter() and not m.chatbot.mine()
	# (the old pass once more: no)
	res["gus_old_pass_no"] = rr0.receive_role(gp) == "" and not rr0.gus
	rr0.load_saved()
	res["gus_still_off"] = not rr0.gus
	m.profile.set_value("roles", "gus", "")
	m.profile.set_value("roles", "gus_at", 0)
	m.profile.set_value("roles", "pass", kept_p[0])
	m.profile.set_value("roles", "beta", kept_p[1])
	P.owned = was_owned
	rr0.load_saved()
	res["old_ban_reason_renamed"] = Roles.why_shown("Hate speech (slurs or racial)") == "Swearing" and Roles.why_shown("Cheating") == "Cheating" and not Roles.BAN_REASONS.has("Hate speech (slurs or racial)")
	# the developer shows as DEVELOPER (and is still the owner); CO-DEVELOPERs
	# get the menu but not its Objects tab; DEVELOPERs get it all
	r_own.is_developer = true
	var r_jd: Roles = mk.call(mod, false)
	r_jd.role = cdv
	var r_dv: Roles = mk.call(mod, false)
	r_dv.role = dvp
	res["developer_shown"] = r_own.role_name() == "DEVELOPER" and r_own.role_color() == Roles.DEV_COLOR \
		and r_own.can_dev() and r_own.can_dev_objects()
	res["co_dev_no_objects"] = r_jd.can_dev() and not r_jd.can_dev_objects() and r_jd.role_name() == "CO-DEVELOPER"
	res["given_developer_objects"] = r_dv.can_dev() and r_dv.can_dev_objects() and r_dv.role_name() == "DEVELOPER"
	# (V2.9.0) both get the mod vents and all the owner's things there
	res["dev_roles_get_the_vents"] = r_jd.can_vent() and r_jd.owner_things() and r_dv.can_vent() and r_dv.owner_things() \
		and not r_jd.can_give() and not r_dv.can_give()
	var r_m2: Roles = mk.call(mod, false)
	r_m2.role = Roles.check_pass(pk, mod.id)
	res["moderator_no_owner_things"] = r_m2.can_vent() and not r_m2.owner_things() and not r_m2.can_dev()
	# the room's host: the vents, the owner's things, kick-safe, watching
	# unseen (their pass, the developer's), and changing objects (DEVELOPERs)
	res["host_lets_dev_roles_in"] = Net._may_vent({"pass_rtype": "CO-DEVELOPER"}) and Net._may_vent({"pass_rtype": "DEVELOPER"}) \
		and Net._owner_things({"pass_rtype": "DEVELOPER"}) and not Net._owner_things({"pass_rtype": "MODERATOR"}) \
		and Vents._safe({"role": "CO-DEVELOPER"}) and Vents._safe({"role": "DEVELOPER"}) and not Vents._safe({"role": "MODERATOR"})
	res["dev_roles_watch"] = Net.may_watch(mod.id, r_own.make_pass(mod.id, "CO-DEVELOPER")) \
		and Net.may_watch(mod.id, r_own.make_pass(mod.id, "DEVELOPER")) and not Net.may_watch(mod.id, pk) \
		and not Net.may_watch(co.id, r_own.make_pass(mod.id, "DEVELOPER")) and not Net.may_watch(mod.id, {})
	var hp_dev := {"pid": mod.id, "pass_rtype": "DEVELOPER", "pass_role": "DEVELOPER", "pass_perms": Roles.perms_of(dvp)}
	m.net._apply_profile(hp_dev, {"name": "DEVY", "hat": "role_hat", "badge": "role_badge", "tag": true, "owned": ["role_hat", "role_badge", "nametag"]})
	# (spiritB's bananas: not for DEVELOPERs)
	var hp_ban := {"pid": mod.id, "pass_rtype": "DEVELOPER", "pass_role": "DEVELOPER", "pass_perms": Roles.perms_of(dvp)}
	m.net._apply_profile(hp_ban, {"name": "DEVY", "item": "banana", "owned": []})
	var hp_jar := {"pid": mod.id, "pass_rtype": "DEVELOPER", "pass_role": "DEVELOPER", "pass_perms": Roles.perms_of(dvp)}
	m.net._apply_profile(hp_jar, {"name": "DEVY", "item": Vents.PICKLES, "owned": []})
	res["dev_roles_no_spiritb_things"] = hp_ban["item"] == "" and hp_jar["item"] == ""
	var hp_fake := {"pid": co.id, "pass_rtype": "CUSTOM", "pass_role": "DEVELOPER", "pass_perms": {"badge": true}}
	m.net._apply_profile(hp_fake, {"name": "FAKEY", "hat": "role_hat"})
	res["host_dev_objects_and_cap"] = bool(hp_dev["devobj"]) and hp_dev["hat"] == "role_hat" and hp_dev["badge"] == "role_badge" \
		and bool(hp_dev["tag"]) and not bool(hp_fake["devobj"]) and hp_fake["hat"] == ""
	# the developer's own game (the owner's headset): the room keeps their cap
	var hp_own := {"pid": own.id}
	m.net._apply_profile(hp_own, {"name": "DEVY", "hat": "role_hat", "badge": "role_badge", "owned": ["owner_badge", "role_hat", "role_badge"]})
	res["host_keeps_developer_cap"] = bool(hp_own["owner"]) and hp_own["role"] == "DEVELOPER" and hp_own["hat"] == "role_hat" \
		and hp_own["badge"] == "role_badge" and bool(hp_own["devobj"])
	# (V2.9.1) an owner who isn't the developer (build 77: the owner's first
	# headset; a stand-in here) can be made a DEVELOPER or CO-DEVELOPER by the
	# developer, and shows as that
	Roles.test_first_owner_id = co.id
	var r_pk: Roles = mk.call(co, true)
	res["other_owner_not_developer"] = Roles.is_owner_id(co.id) and not Roles.is_developer_id(co.id) and r_pk.role_name() == "OWNER"
	r_pk.role = Roles.check_pass(r_own.make_pass(co.id, "DEVELOPER"), co.id)
	res["owner_made_developer"] = r_pk.role_name() == "DEVELOPER" and r_pk.role_color() == Roles.DEV_COLOR and r_pk.can_dev() \
		and r_pk.can_dev_objects() and bool(r_pk.perms().get("hat", false)) and r_pk.owner_things() and r_pk.can_give()
	r_pk.role = Roles.check_pass(r_own.make_pass(co.id, "CO-DEVELOPER"), co.id)
	res["owner_made_co_developer"] = r_pk.role_name() == "CO-DEVELOPER" and r_pk.can_dev() and not r_pk.can_dev_objects() \
		and not bool(r_pk.perms().get("hat", false)) and bool(r_pk.perms().get("ban", false)) and r_pk.main_owner()
	r_pk.role = Roles.check_pass(r_own.make_pass(co.id, "MODERATOR"), co.id)
	res["owner_other_roles_change_nothing"] = r_pk.role_name() == "OWNER" and not r_pk.can_dev()
	# the room's host shows them as that role, with the cap and objects for DEVELOPER
	var pk_dev := r_own.make_pass(co.id, "DEVELOPER")
	var pk_body := Roles.check_pass(pk_dev, co.id)
	var hp_pk := {"pid": co.id, "pass_rtype": "DEVELOPER", "pass_role": Roles.display(pk_body), "pass_rc": Roles.color_of(pk_body).to_html(false),
		"pass_perms": Roles.perms_of(pk_body), "pass_owner": false}
	m.net._apply_profile(hp_pk, {"name": "OLDSET", "hat": "role_hat", "badge": "role_badge", "owned": ["owner_badge", "role_hat", "role_badge"]})
	res["host_shows_owner_developer"] = bool(hp_pk["owner"]) and hp_pk["role"] == "DEVELOPER" and hp_pk["rc"] == Roles.DEV_COLOR.to_html(false) \
		and bool(hp_pk["devobj"]) and hp_pk["hat"] == "role_hat"
	# the room's list: owners' IDs only in the developer's copy
	var keep_pl: Dictionary = m.net.players
	m.net.players = {1: {"name": "OLDSET", "color": 2, "hat": "", "badge": "", "black": false, "pid": co.id, "owner": true, "peer": 77},
		2: {"name": "MODDY", "color": 1, "hat": "", "badge": "", "black": false, "pid": mod.id, "owner": false, "pass_owner": true, "peer": 78},
		3: {"name": "PIP", "color": 0, "hat": "", "badge": "", "black": false, "pid": "K7M2X9QP4RT8ZB3WN6HD", "owner": false, "peer": 79}}
	var hid: Array = m.net.roster_list(false)
	var shw: Array = m.net.roster_list(true)
	res["owner_ids_only_for_the_developer"] = hid[0]["pid"] == "" and hid[1]["pid"] == "" and hid[2]["pid"] != "" \
		and shw[0]["pid"] == co.id and shw[1]["pid"] == mod.id \
		and Net.reveal_to({"owner": true, "pid": own.id}) and not Net.reveal_to({"owner": true, "pid": co.id}) \
		and not Net.reveal_to({"owner": false, "pid": own.id})
	# the role giver: an owner gets DEVELOPER or CO-DEVELOPER, nothing else
	var rgv: RoleGiver = m.rolegiver
	var keep_r: Roles = rgv.roles
	var keep_net_mode: int = m.net.mode
	var keep_devflag: bool = r_own.is_developer
	r_own.is_developer = true
	rgv.roles = r_own
	m.net.mode = Net.HOSTING
	rgv.target = 1
	m.ui.toast("")
	rgv._give("MODERATOR", "", {})
	var told_owner: bool = m.ui.toast_text.begins_with("They're an owner")
	m.ui.toast("")
	rgv._give("DEVELOPER", "", {})
	res["role_giver_owner_dev_only"] = told_owner and m.ui.toast_text == "Gave DEVELOPER to OLDSET"
	r_own.is_developer = keep_devflag
	rgv.roles = keep_r
	m.net.mode = keep_net_mode
	m.net.players = keep_pl
	Roles.test_first_owner_id = ""
	# hats: the developer (the owner's own headset) gets the DEVELOPER cap and
	# badge; CO-OWNERs get their cap, even with a pass given before V2.9.0
	res["developer_cap_and_badge"] = bool(r_own.perms().get("hat", false)) and bool(r_own.perms().get("badge", false)) \
		and bool(r_own.perms().get("tag", false))
	var old_co := Roles.check_pass(r_own.make_pass(co.id, "CO-OWNER"), co.id)
	old_co["perms"] = {"test": true, "badge": true, "tag": true, "ban": true}
	res["co_owner_cap"] = bool(Roles.perms_of(old_co).get("hat", false)) and not bool(Roles.perms_of({"role": "MODERATOR"}).get("hat", false)) \
		and not bool(Roles.perms_of({"role": "OWNER"}).get("hat", false))
	r_own.is_developer = false
	res["owner_no_cap"] = not bool(r_own.perms().get("hat", false))
	# custom roles can't be called like real ones
	res["custom_names_not_real_ones"] = Roles.is_real_name("developer") and Roles.is_real_name("Co Developer") \
		and Roles.is_real_name("CO-OWNER") and Roles.is_real_name("content creator") and not Roles.is_real_name("BUILDER")
	# bans: the owner's count; (build 77) a CO-OWNER's and a MODERATOR's don't
	var bk := r_own.make_ban(mod.id, 7 * 86400)
	res["owner_ban_counts"] = not Roles.check_ban(bk, mod.id).is_empty()
	res["ban_only_for_them"] = Roles.check_ban(bk, co.id).is_empty()
	var co_pass := r_own.make_pass(co.id, "CO-OWNER")
	var r_co: Roles = mk.call(co, false)
	r_co.role = Roles.check_pass(co_pass, co.id)
	res["coowner_ban_refused"] = Roles.check_ban(r_co.make_ban(mod.id, 3600, co_pass), mod.id).is_empty() \
		and Roles.check_ban(r_co.make_ban("", 60, co_pass), own.id).is_empty()
	res["only_the_owner_bans"] = r_own.can("ban") and not r_co.can("ban") and not bool(Roles.ROLE_INFO["CO-OWNER"]["perms"]["ban"])
	# (build 81) a ban says why; PICKLES (an owner; a stand-in here) bans too
	var bw := Roles.check_ban(r_own.make_ban(mod.id, 60, {}, "Cheating"), mod.id)
	var keep_pk2 := Roles.test_pickles_id
	Roles.test_pickles_id = co.id
	var r_pk2: Roles = mk.call(co, true)
	res["ban_says_why_pickles_bans"] = str(bw.get("why", "")) == "Cheating" and r_pk2.can("ban") \
		and not Roles.check_ban(r_pk2.make_ban(mod.id, 60, {}, "Toxicity"), mod.id).is_empty()
	Roles.test_pickles_id = keep_pk2
	# (build 77) the roles reset: a pass stamped before it doesn't count
	var old_body := {"v": 1, "id": mod.id, "role": "MODERATOR", "name": "", "perms": Roles.ROLE_INFO["MODERATOR"]["perms"],
		"at": Roles.ROLES_RESET_AT - 60, "by": own.pub_pem}
	var old_pass := {"p": old_body, "s": own.sign(Identity.canon(old_body))}
	var no_at: Dictionary = old_body.duplicate()
	no_at.erase("at")
	res["roles_reset"] = Roles.check_pass(old_pass, mod.id).is_empty() and Roles.check_pass({"p": no_at, "s": own.sign(Identity.canon(no_at))}, mod.id).is_empty() \
		and not Roles.check_pass(pk, mod.id).is_empty()
	# (build 77) lifting bans: yourself (the owner, an OWNER the owner made,
	# DEVELOPERs and CO-DEVELOPERs) and others (the owner and the developers)
	res["devs_unban_themselves"] = r_jd.can_unban_self() and r_dv.can_unban_self() and r_own.can_unban_self() and not r_m2.can_unban_self() \
		and not r_co.can_unban_self()
	res["we_unban_others"] = r_own.can_unban() and r_jd.can_unban() and r_dv.can_unban() and not r_m2.can_unban() and not r_co.can_unban()
	var r_mod: Roles = mk.call(mod, false)
	res["moderator_cant_ban"] = Roles.check_ban(r_mod.make_ban(co.id, 3600, pk), co.id).is_empty()
	var tampered: Dictionary = bk.duplicate(true)
	tampered["b"]["until"] = int(tampered["b"]["until"]) + 999999
	res["changed_ban_fails"] = Roles.check_ban(tampered, mod.id).is_empty()
	res["durations"] = Roles.parse_duration("7d") == 604800 and Roles.parse_duration("2h 30m") == 9000 \
		and Roles.parse_duration("1y 2mo") == 31536000 + 5184000 and Roles.parse_duration("") == 0
	res["time_left_text"] = [Roles.fmt_left(6 * 86400 + 23 * 3600 + 59 * 60 + 12), Roles.fmt_left(3605), Roles.fmt_left(2 * 2592000 + 86400)]
	res["time_left_right"] = res["time_left_text"] == ["6d 23h 59m 12s", "1h 5s", "2mo 1d"]
	# an OWNER the owner made (like the owner's computer, "co" here) gives roles
	# too: its passes carry its OWNER pass as proof; that can't be passed on
	var saved_pass = m.profile.get_value("roles", "pass", "")
	var lap_pass := r_own.make_pass(co.id, "OWNER")
	m.profile.set_value("roles", "pass", JSON.stringify(lap_pass))
	var r_lap: Roles = mk.call(co, false)
	r_lap.role = Roles.check_pass(lap_pass, co.id)
	res["owner_made_owner_can_give"] = r_lap.can_give() and r_own.can_give() and not r_mod.can_give()
	var via := r_lap.make_pass(mod.id, "MODERATOR")
	res["pass_from_owner_made_owner"] = Roles.check_pass(via, mod.id).get("role", "") == "MODERATOR"
	res["chained_pass_survives_json"] = Roles.check_pass(JSON.parse_string(JSON.stringify(via)), mod.id).get("role", "") == "MODERATOR"
	var via_bad: Dictionary = via.duplicate(true)
	via_bad["p"]["role"] = "OWNER"
	res["changed_chained_pass_fails"] = Roles.check_pass(via_bad, mod.id).is_empty()
	var rv := r_lap.make_revoke(mod.id)
	res["owner_made_owner_can_take_back"] = Roles.giver_ok(rv["r"].get("proof"), str(rv["r"]["by"])) \
		and Identity.verify(str(rv["r"]["by"]), Identity.canon(rv["r"]), str(rv["s"]))
	res["owner_made_owner_cant_ban"] = Roles.check_ban(r_lap.make_ban(mod.id, 60), mod.id).is_empty() and not r_lap.can("ban") \
		and r_lap.can_unban_self()
	# someone else's OWNER pass isn't proof for you
	var r_thief: Roles = mk.call(mod, false)
	res["someone_elses_proof_fails"] = Roles.check_pass(r_thief.make_pass(own.id, "OWNER"), own.id).is_empty()
	# a CO-OWNER's pass isn't proof enough
	m.profile.set_value("roles", "pass", JSON.stringify(co_pass))
	res["coowner_cant_give"] = Roles.check_pass(mk.call(co, false).make_pass(mod.id, "MODERATOR"), mod.id).is_empty()
	# the OWNER it makes can't make more
	m.profile.set_value("roles", "pass", JSON.stringify(lap_pass))
	var second := r_lap.make_pass(mod.id, "OWNER")
	var r_l2: Roles = mk.call(mod, false)
	r_l2.role = Roles.check_pass(second, mod.id)
	m.profile.set_value("roles", "pass", JSON.stringify(second))
	res["second_hand_owner_cant_give"] = str(r_l2.role.get("role", "")) == "OWNER" and not r_l2.can_give() \
		and Roles.check_pass(r_l2.make_pass(co.id, "MODERATOR"), co.id).is_empty()
	m.profile.set_value("roles", "pass", saved_pass)
	# (build 77) the ban's time left: by the internet's clock (the headset's
	# clock moving does nothing), offline from what was left last time
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_ban_profile.cfg"
	var r_bt: Roles = mk.call(mod, false)
	var t0 := 1797700000.0
	mod.test_net_now = t0 + 100.0
	r_bt.ban = {"until": int(t0) + 3600, "at": int(t0), "left": 3600.0}
	var online_left := r_bt.ban_left()
	mod.time_offset += 30 * 86400.0
	var clock_moved_left := r_bt.ban_left()
	mod.test_net_now = 0.0
	var keep_known := mod.time_known
	mod.time_known = false
	var offline_left := r_bt.ban_left()
	mod.time_offset -= 30 * 86400.0
	res["ban_time_internet_clock"] = is_equal_approx(online_left, 3500.0) and is_equal_approx(clock_moved_left, 3500.0) \
		and offline_left > 3499.0 and offline_left <= 3500.0
	# (starting offline: what was saved, whatever the headset's clock says)
	r_bt.ban = {"until": int(t0) + 3600, "at": int(t0), "left": 1000.0}
	r_bt.left_base = float(r_bt.ban["left"])
	r_bt.left_ticks = Time.get_ticks_msec()
	res["ban_time_offline_start"] = r_bt.ban_left() > 999.0 and r_bt.ban_left() <= 1000.0
	mod.test_net_now = t0
	var stamped: Dictionary = r_own.make_ban(mod.id, 60)
	own.test_net_now = t0
	stamped = r_own.make_ban(mod.id, 60)
	own.test_net_now = 0.0
	res["ban_stamped_internet_time"] = int(stamped["b"]["until"]) == int(t0) + 60 and int(stamped["b"]["at"]) == int(t0)
	# lifted through the Worker: only if it's lifted after the ban was made
	var before := r_bt.lifted(t0 - 10.0)
	var after := r_bt.lifted(t0 + 5.0)
	res["lifted_after_it_was_made"] = not before and after and r_bt.ban.is_empty() and m.ui.toast_text == "You were unbanned!"
	mod.test_net_now = 0.0
	mod.time_known = keep_known
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	Roles.test_owner_id = ""
	for p in paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	# in the game: the OWNER badge from V1.0.2 isn't yours unless you're the owner
	var had := P.owned.duplicate()
	var face := P.face_badge
	P.owned.append("owner_badge")
	P.owned.append("owner_badge")
	P.set_face_badge("owner_badge")
	m.roles.load_saved()
	res["v102_owner_badge_taken_back"] = not P.owned.has("owner_badge") and P.face_badge == "" and not m.roles.is_owner
	P.owned = had
	P.set_face_badge(face)
	m.roles.load_saved()
	# the role giver: X + B five times opens it (the owner only), twice closes it
	var rg: RoleGiver = m.rolegiver
	var combo := func(times: int) -> void:
		for i in range(times):
			rg.fake = {"x": true, "b": true}
			rg.update(DT, now)
			now += 0.1
			rg.fake = {"x": false, "b": false}
			rg.update(DT, now)
			now += 0.1
	combo.call(5)
	res["giver_not_for_others"] = not rg.open
	now += 5.0 # (old presses run out)
	rg.update(DT, now)
	m.roles.is_owner = true
	combo.call(4)
	res["giver_needs_five"] = not rg.open
	combo.call(1)
	res["giver_opens_on_five"] = rg.open and rg.screen == "list"
	combo.call(2)
	res["giver_closes_on_two"] = not rg.open
	rg.fake = {}
	# (build 110) SEE GUS: only the developer has the switch; it says ON or OFF
	var kept_players: Dictionary = m.net.players
	var kept_dev: bool = m.roles.is_developer
	m.net.players = {0: {"name": "ME", "pid": m.identity.id}, 3: {"name": "SEEY", "pid": "Q5HW2N8YD3RJ6KP4TZ9C", "color": 2, "role": "MODERATOR"}}
	var sent_role := []
	m.net.board_sent.clear()
	var labels := func() -> Array: return rg.buttons.map(func(x: Dictionary) -> String: return (x["label"] as Label3D).text)
	m.roles.is_developer = false
	rg.open_giver()
	rg.press("M:3")
	res["gus_switch_not_for_other_owners"] = rg.screen == "more" and labels.call() == ["PLAYER COSMETICS", "GIVE ROLE", "BACK"]
	m.roles.is_developer = true
	rg._show("more")
	var l_off: Array = labels.call()
	rg.press("GUS")
	var l_on: Array = labels.call()
	res["gus_switch_on"] = l_off.has("SEE GUS: OFF") and l_on == ["PLAYER COSMETICS", "GIVE ROLE", "SEE GUS: ON", "BACK"] and m.roles.sees_gus("Q5HW2N8YD3RJ6KP4TZ9C") and rg.screen == "more"
	# (the buttons don't touch each other)
	var ys: Array = rg.buttons.map(func(x: Dictionary) -> Vector2: return Vector2(x["y"] + x["h"] / 2.0, x["y"] - x["h"] / 2.0))
	ys.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	res["gus_switch_fits"] = range(1, ys.size()).all(func(i: int) -> bool: return ys[i].x < ys[i - 1].y - 0.01) and ys[-1].y > -RoleGiver.H / 2.0
	rg.press("GUS")
	res["gus_switch_off"] = labels.call().has("SEE GUS: OFF") and not m.roles.sees_gus("Q5HW2N8YD3RJ6KP4TZ9C")
	m.net.players = kept_players
	m.roles.is_developer = kept_dev
	m.profile.set_value("roles", "gus_given", "")
	rg.set_open(false)
	# on a computer: the same role giver as a flat window
	var fg: FlatRoleGiver = m.flat_giver
	rg.flat = true
	rg.open_giver()
	fg._process(0.0)
	var buttons_now := func() -> Array:
		var out := []
		for c in fg.box.get_children():
			if c is Button:
				out.append(c.text)
		return out
	res["flat_window_opens"] = fg.visible and not rg.panel.visible
	res["flat_has_the_buttons"] = buttons_now.call().size() == rg.buttons.size() and rg.buttons.size() > 0
	rg.target = -1
	rg._show("roles")
	fg._process(0.0)
	var names: Array = buttons_now.call()
	res["flat_roles_screen"] = names.has("OWNER") and names.has("CO-OWNER") and names.has("MODERATOR") and names.has("CUSTOM ROLE") and names.has("NONE")
	fg.click("CUSTOM")
	for k in [KEY_B, KEY_O, KEY_S, KEY_S]:
		fg.key(k)
	fg.key(KEY_BACKSPACE)
	res["flat_typing"] = rg.screen == "cname" and rg.typed == "BOS"
	fg.key(KEY_ENTER)
	res["flat_enter_submits"] = rg.screen == "cperms"
	rg.typed = ""
	rg._show("ban")
	for k in [KEY_2, KEY_H, KEY_3, KEY_0, KEY_M]:
		fg.key(k)
	res["flat_ban_typing"] = Roles.parse_duration(rg.typed) == 2 * 3600 + 30 * 60
	fg.key(KEY_O)
	res["flat_m_then_o_is_months"] = rg.typed.ends_with("mo ")
	# (build 81) the reasons; BAN gray and doing nothing until one is picked
	rg.typed = "1h"
	rg.ban_reason = ""
	rg._show("ban")
	fg._process(0.0)
	var bnames: Array = buttons_now.call()
	var gray_ban: Dictionary = rg.buttons.filter(func(b): return b["id"] == "SUBMIT")[0]
	var gray_col: Color = (gray_ban["mat"] as ShaderMaterial).get_shader_parameter("color")
	var keep_pl2: Dictionary = m.net.players
	m.net.players = {4: {"name": "TROLLY", "pid": "K7M2X9QP4RT8ZB3WN6HD", "peer": 91}}
	rg.target = 4
	var sends_before: String = m.ui.toast_text
	fg.key(KEY_ENTER)
	var nothing_without: bool = rg.open and rg.screen == "ban" and m.ui.toast_text == sends_before
	fg.click("R:0")
	fg._process(0.0)
	var red_ban: Dictionary = rg.buttons.filter(func(b): return b["id"] == "SUBMIT")[0]
	var red_col: Color = (red_ban["mat"] as ShaderMaterial).get_shader_parameter("color")
	res["ban_needs_a_reason"] = bnames.has("Swearing") and not bnames.any(func(q) -> bool: return str(q).to_lower().contains("hate")) and bnames.has("Toxicity") and bnames.has("Cheating") \
		and bnames.has("Harassment") and bnames.has("BAN") and gray_col.s < 0.2 and nothing_without \
		and rg.ban_reason == "Swearing" and red_col.r > 0.9 and red_col.g < 0.5
	m.net.players = keep_pl2
	fg.key(KEY_ESCAPE)
	fg._process(0.0)
	res["flat_esc_closes"] = not rg.open and not fg.visible
	# Shift+F1: only on the owner's .exe, only for the owner
	var was_mode: String = m.mode
	var was_test: bool = m.desk_test
	m.mode = "desktop"
	m.desk_test = false
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	f1.shift_pressed = true
	m.owner_exe = false
	m._input(f1)
	res["shift_f1_not_on_normal_exe"] = not rg.open
	m.owner_exe = true
	m.roles.is_owner = false
	m._input(f1)
	res["shift_f1_not_for_others"] = not rg.open
	m.roles.is_owner = true
	m._input(f1)
	res["shift_f1_opens"] = rg.open and rg.screen == "list"
	m._input(f1)
	res["shift_f1_closes"] = not rg.open
	fg._process(0.0)
	m.owner_exe = false
	m.mode = was_mode
	m.desk_test = was_test
	rg.flat = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	m.roles.is_owner = false
	return res


## Voice chat (V2.5): the new code (16,000 samples a second, half a byte
## each, the same size as before) gives back clear sound, high tones too; the
## old one-byte code is still understood; hearing when you talk (not the
## room's hum); what goes out while you talk (the bit from just before first,
## fading in, fading out at the end, evened out, none with your mic off);
## someone's voice waits a moment, then plays out of their fuzz's mouth in
## 3D, skips repeats and late ones, catches up after a stall; MUTE and VOICE
## off; the speaker icons on the scoreboard (talking, muted, your mic off);
## VOICE's three settings (saved); MUTE and BAN on the rows.
func _voice_check() -> Dictionary:
	var res := {}
	var vc: VoiceChat = m.voice
	var net: Net = m.net
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	var keep_on := vc.on
	var keep_mic := vc.mic_on
	vc.on = true
	vc.mic_on = true
	# the old code (other players' packets in the old format still play)
	var worst := 0.0
	for x in [0.001, -0.01, 0.05, -0.2, 0.5, -0.9, 1.0]:
		var y := VoiceChat.unsqueeze(VoiceChat.squeeze(x))
		worst = maxf(worst, absf(y - x) / maxf(absf(x), 0.01))
	res["old_code_close"] = worst < 0.06
	# the new code: speech-like tones through it and back
	var snd := PackedFloat32Array()
	for i in range(VoiceChat.CHUNK * 6):
		var tt := float(i) / VoiceChat.RATE
		snd.append(0.3 * sin(TAU * 220.0 * tt) + 0.15 * sin(TAU * 1250.0 * tt) + 0.08 * sin(TAU * 3100.0 * tt))
	var st := PackedInt32Array([0, 0])
	var back := PackedFloat32Array()
	var size := 0
	for c in range(6):
		var pk := VoiceChat.pack(3, c, snd.slice(c * VoiceChat.CHUNK, (c + 1) * VoiceChat.CHUNK), st)
		size = pk.size()
		VoiceChat.unpack(pk, back)
	var sig := 0.0
	var err := 0.0
	for i in range(VoiceChat.CHUNK, snd.size()):
		sig += snd[i] * snd[i]
		err += (back[i] - snd[i]) * (back[i] - snd[i])
	res["new_code_snr_db"] = snappedf(10.0 * log(sig / maxf(err, 1e-12)) / log(10.0), 0.1)
	res["new_code_clear"] = back.size() == snd.size() and sig / maxf(err, 1e-12) > 60.0
	res["same_size_as_before"] = size == VoiceChat.HEAD + VoiceChat.CHUNK / 2 and size <= 330
	# a 6,000 Hz tone (S and F sounds live up there): the old code (8,000 a
	# second) couldn't carry it at all; the new one does
	var hi := PackedFloat32Array()
	for i in range(VoiceChat.CHUNK * 2):
		hi.append(0.25 * sin(TAU * 6000.0 * i / VoiceChat.RATE))
	var st2 := PackedInt32Array([0, 0])
	var hb := PackedFloat32Array()
	for c in range(2):
		VoiceChat.unpack(VoiceChat.pack(3, c, hi.slice(c * VoiceChat.CHUNK, (c + 1) * VoiceChat.CHUNK), st2), hb)
	var hs := 0.0
	var he := 0.0
	for i in range(VoiceChat.CHUNK, hi.size()):
		hs += hi[i] * hi[i]
		he += (hb[i] - hi[i]) * (hb[i] - hi[i])
	res["high_sounds_too"] = VoiceChat.RATE == 16000 and hs / maxf(he, 1e-12) > 4.0
	# hearing you: a voice-loud sound counts, a quiet hum doesn't
	vc.test_mode = true
	vc.listen = true
	var rate := AudioServer.get_mix_rate()
	var feed := func(amp: float, secs: float, hz: float) -> void:
		var n := int(rate * 0.05)
		var t := 0
		while t < int(rate * secs):
			var buf := PackedFloat32Array()
			buf.resize(n)
			for i in range(n):
				buf[i] = amp * sin(TAU * hz * float(t + i) / rate)
			vc.fake_mic = buf
			vc.update(0.05, now)
			now += 0.05
			t += n
	feed.call(0.02, 2.0, 120.0)
	res["hum_isnt_talking"] = not vc.speaking
	feed.call(0.3, 0.6, 300.0)
	res["talking_heard"] = vc.speaking and vc.mic_ok
	feed.call(0.0, 1.0, 300.0)
	res["quiet_again"] = not vc.speaking
	vc.listen = false
	# talking in a room: what goes out
	net.mode = Net.HOSTING
	vc.test_sent = []
	feed.call(0.0005, 0.6, 300.0)
	var none_yet := vc.test_sent.is_empty()
	feed.call(0.05, 0.8, 300.0)
	var talk_pk: Array = vc.test_sent.duplicate()
	feed.call(0.0005, 1.0, 300.0)
	var after: Array = vc.test_sent.slice(talk_pk.size())
	var first_back := PackedFloat32Array()
	if not talk_pk.is_empty():
		VoiceChat.unpack(talk_pk[0], first_back)
	# (a quiet talker gets turned up, over about a second)
	var mid_back := PackedFloat32Array()
	if talk_pk.size() > 3:
		VoiceChat.unpack(talk_pk[talk_pk.size() - 1], mid_back)
	var rms := func(a: PackedFloat32Array, from: int, to: int) -> float:
		var q := 0.0
		for i in range(from, mini(to, a.size())):
			q += a[i] * a[i]
		return sqrt(q / maxf(to - from, 1))
	res["quiet_sends_nothing"] = none_yet
	res["talking_sends"] = talk_pk.size() >= 15 and (talk_pk[0] as PackedByteArray)[0] == VoiceChat.PKT2
	res["starts_with_the_bit_before_fading_in"] = first_back.size() == VoiceChat.CHUNK and float(rms.call(first_back, 0, 64)) < float(rms.call(first_back, 560, 640)) * 0.5
	res["evened_out"] = mid_back.size() == VoiceChat.CHUNK and float(rms.call(mid_back, 0, 640)) > 0.05 * 0.7071 * 1.5
	var tail_back := PackedFloat32Array()
	if not after.is_empty():
		VoiceChat.unpack(after[after.size() - 1], tail_back)
	res["ends_fading_out"] = after.size() >= 1 and after.size() <= 12 and tail_back.size() == VoiceChat.CHUNK \
		and float(rms.call(tail_back, 576, 640)) < 0.02
	# MIC OFF: talking sends nothing (you still hear everyone)
	vc.mic_on = false
	vc.test_sent = []
	feed.call(0.05, 0.6, 300.0)
	res["mic_off_sends_nothing"] = vc.test_sent.is_empty() and not vc.sending
	vc.mic_on = true
	# someone's voice: it waits a moment, then plays out of their fuzz's mouth, in 3D
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	net.avatars[7] = av
	net.players[7] = {"name": "PIP", "pid": "K7M2X9QP4RT8ZB3WN6HD"}
	var their := PackedInt32Array([0, 0])
	var loud := PackedFloat32Array()
	for i in range(VoiceChat.CHUNK):
		loud.append(0.3 * sin(TAU * 300.0 * i / VoiceChat.RATE))
	var nseq := [0]
	var send_one := func() -> void:
		vc.hear(7, VoiceChat.pack(7, nseq[0], loud, their))
		nseq[0] += 1
	send_one.call()
	vc.update(0.02, now)
	var v: VoiceChat.Voice = vc.voices.get(7)
	res["voice_from_their_mouth_3d"] = v != null and v.av == av and v.player is AudioStreamPlayer3D and v.player.get_parent() == av.body_root \
		and is_equal_approx(v.player.max_distance, VoiceChat.FAR_M) and is_equal_approx(v.player.unit_size, VoiceChat.NEAR_M)
	res["waits_a_moment"] = v != null and not v.playing and v.pushed == 0
	send_one.call()
	send_one.call()
	vc.update(0.02, now)
	res["then_plays"] = v != null and v.playing and v.pushed > 0
	av._talk_step(now)
	res["their_mouth_opens"] = av.talk_amp > 0.0
	# the same one again, or one that came too late: skipped
	var q0 := v.q.size() if v else 0
	var d0 := vc.dropped
	vc.hear(7, VoiceChat.pack(7, nseq[0] - 1, loud, their))
	vc.hear(7, VoiceChat.pack(7, nseq[0] - 5, loud, their))
	res["repeats_and_late_ones_skipped"] = v != null and v.q.size() == q0 and vc.dropped == d0 + 2
	# a stall, then a burst: it catches up (never far behind)
	for k in range(20):
		send_one.call()
	res["catches_up"] = v != null and v.q.size() <= int(VoiceChat.MAX_S * VoiceChat.RATE)
	# MUTE (by their ID): nothing more from them
	vc.toggle_mute(7)
	var q1 := v.q.size() if v else 0
	send_one.call()
	res["mute_stops_them"] = vc.is_muted(7) and v != null and v.q.size() == q1
	vc.toggle_mute(7)
	# VOICE off: nobody
	vc.on = false
	send_one.call()
	res["voice_off_hears_nobody"] = v != null and v.q.size() == q1
	vc.on = true
	# the scoreboard: speaker icons on your row and theirs, MUTE and BAN
	m.game.ents.append(av)
	if not m.game.ents.has(P):
		m.game.ents.append(P)
	m.ui.set_row_icons(true)
	m.ui.set_row_buttons(true)
	vc.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	send_one.call()
	send_one.call()
	send_one.call()
	vc.update(0.05, now)
	var board_inv: Transform3D = m.ui.board_mesh.global_transform.affine_inverse()
	var on_board := func(n: Node3D) -> bool:
		var l: Vector3 = board_inv * n.global_position
		return absf(l.x) < GameUI.BOARD_SIZE.x * 0.5 and absf(l.y) < GameUI.BOARD_SIZE.y * 0.5 and l.z > 0.0 and l.z < 0.05
	var ic: Dictionary = vc.icons.get(7, {})
	var my_ic: Dictionary = vc.icons.get(-1, {})
	res["speaker_icons_on_rows"] = not ic.is_empty() and not my_ic.is_empty() and on_board.call(ic["mesh"]) and on_board.call(my_ic["mesh"])
	res["their_icon_lights_up"] = not ic.is_empty() and float(ic["talk"]) > 0.0 and not bool(ic["off"])
	var mb: Dictionary = vc.mute_btns.get(7, {})
	res["mute_button_shows"] = not mb.is_empty() and (mb["mesh"] as MeshInstance3D).visible
	if not mb.is_empty() and not ic.is_empty():
		var lm: Vector3 = board_inv * (mb["mesh"] as MeshInstance3D).global_position
		var li: Vector3 = board_inv * (ic["mesh"] as MeshInstance3D).global_position
		res["icon_left_of_mute"] = li.x < lm.x - 0.05 and absf(li.y - lm.y) < 0.01
		# BAN (build 77: the owner's own headsets only; this game stands in):
		# right of MUTE, same row
		var keep_tid := Roles.test_owner_id
		Roles.test_owner_id = m.identity.id
		m.roles.is_owner = true
		m.rolegiver._ban_buttons(now)
		var bb: Dictionary = m.rolegiver.ban_btns.get(7, {})
		var lb: Vector3 = board_inv * (bb["mesh"] as MeshInstance3D).global_position if not bb.is_empty() else Vector3.ZERO
		res["ban_right_of_mute"] = not bb.is_empty() and (bb["mesh"] as MeshInstance3D).visible and lb.x > lm.x + 0.1 \
			and absf(lb.y - lm.y) < 0.005
		m.roles.is_owner = false
		Roles.test_owner_id = keep_tid
		m.rolegiver._ban_buttons(now)
		res["no_ban_for_players"] = m.rolegiver.ban_btns.is_empty()
		now += 1.0
		vc.fake_hands = [Vector3(0, -100, 0), (mb["mesh"] as MeshInstance3D).global_position]
		vc.update(0.05, now)
		vc.update(0.05, now + 0.05)
		res["mute_button_mutes"] = vc.is_muted(7) and (mb["label"] as Label3D).text == "MUTED"
		res["muted_icon_crossed"] = bool(vc.icons[7]["off"])
		vc.toggle_mute(7)
		vc.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	# your mic off: your icon's crossed out
	vc.mic_on = false
	vc.update(0.05, now)
	res["your_icon_crossed_mic_off"] = vc.icons.has(-1) and bool(vc.icons[-1]["off"])
	vc.mic_on = true
	# VOICE on the SERVERS board: VOICE ON -> MIC OFF -> VOICE OFF -> VOICE ON (saved)
	m.set_voice(true, true)
	var sb = m.server_board
	var labels := []
	for i in range(3):
		m.cycle_voice()
		sb.refresh()
		labels.append([vc.on, vc.mic_on, (sb.buttons["voice"]["label"] as Label3D).text])
	var cfg := ConfigFile.new()
	res["voice_button_three_ways"] = labels == [[true, false, "MIC OFF"], [false, true, "VOICE OFF"], [true, true, "VOICE ON"]]
	res["voice_saved"] = cfg.load(m.profile_path) == OK and bool(cfg.get_value("settings", "voice", false)) and bool(cfg.get_value("settings", "mic", false))
	# (V2.7.0) voices come out through the Voice bus (the SETTINGS VOICES bar)
	var v7: VoiceChat.Voice = vc._voice_for(7)
	res["voices_on_the_voice_bus"] = v7 != null and v7.player.bus == "Voice" and AudioServer.get_bus_index("Voice") >= 0
	# (V2.7.0) someone quiet for a second whose game started over (counting
	# from 0 again): their voice comes through (before, it all looked late)
	var send_n := func(n: int) -> void:
		vc.hear(7, VoiceChat.pack(7, n, loud, their))
	var drop0 := vc.dropped
	vc.clock = now
	send_n.call(30)
	vc.clock = now + 0.1
	send_n.call(0)
	var late_dropped := vc.dropped == drop0 + 1
	vc.clock = now + 1.3
	send_n.call(0)
	res["fresh_after_a_quiet_second"] = late_dropped and vc.dropped == drop0 + 1 and v7 != null and v7.seq == 0
	# (V2.7.0) your mic stays on after you leave a room (turning it off and on
	# could leave it silent); MIC OFF or VOICE OFF still turn it off
	var keep_mp = vc.mic_player
	var keep_mode = net.mode
	vc.mic_player = AudioStreamPlayer.new()
	net.mode = Net.OFFLINE
	var stays: bool = vc._mic_wanted()
	vc.mic_on = false
	var mic_off_stops: bool = not vc._mic_wanted()
	vc.mic_on = true
	vc.on = false
	var voice_off_stops: bool = not vc._mic_wanted()
	vc.on = true
	vc.mic_player.free()
	vc.mic_player = keep_mp
	net.mode = keep_mode
	res["mic_stays_on_after_leaving"] = stays and mic_off_stops and voice_off_stops
	# off the scoreboard (e.g. more than 10 players): no button, no icon for them
	m.game.ents.erase(av)
	vc.update(0.05, now + 0.1)
	res["no_row_no_button"] = mb.is_empty() or not (mb["mesh"] as MeshInstance3D).visible
	res["no_row_no_icon"] = not vc.icons.has(7)
	net.mode = Net.OFFLINE
	net.players.erase(7)
	net.avatars.erase(7)
	av.queue_free()
	vc.fake_hands = []
	vc.update(0.05, now)
	res["gone_offline"] = vc.mute_btns.is_empty() and vc.icons.is_empty()
	m.ui.set_row_icons(false)
	vc.test_mode = false
	vc.on = keep_on
	vc.mic_on = keep_mic
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	return res


## HORROR (V2.5): the mode (spore tag's rules, 2 real players online); one
## monster to start (a pale white-green fuzz with blank eyes); a survivor's
## world fades into the dark (pitch-black sky, black fog #000000 close in);
## every sound and button echoes, no music, its own ambience instead;
## survivors see no tap circles; a monster's tag makes you a monster: your fog
## lifts and the sky's normal, and you're blind (the world hidden: only the
## sky, your paws, fuzzes glowing pale white-green and a circle wherever
## anyone taps the ground, lying on it, spreading and fading); everyone a
## monster ends it (and time running out: the survivors win); afterwards it's
## all back to normal.
func _horror_check() -> Dictionary:
	var res := {}
	var g: Game = m.game
	var hz: Horror = m.horror
	var sfx: Sfx = m.sfx
	var lv: Level = m.level
	var env: Environment = lv.env
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	var keep_shrooms := P.shrooms
	var hi := Game.mode_index("horror")
	res["mode_there"] = Game.MODES[hi]["id"] == "horror" and Game.MODES[hi]["name"] == "HORROR" and int(Game.MIN_PLAYERS["horror"]) == 2
	var fog0 := env.fog_light_color
	var end0 := env.fog_depth_end
	var mask0: int = m.camera.cull_mask
	var wind0: AudioStream = sfx.wind.stream
	g.set_human(true)
	_place(Vector3(2, 0.95, 9), 0.0)
	_steps(0.3, func(_t): pass)
	g.mode_idx = hi
	g.start_countdown()
	g._begin_play(now)
	res["one_monster_to_start"] = g.ents.filter(func(e): return e.infected).size() == 1
	# (a bot's the monster here, so you're a survivor)
	for e in g.ents:
		e.infected = false
		e.set_status_look("")
	var mb: Bot = null
	for e in g.ents:
		if e is Bot and e.alive:
			mb = e
			break
	mb.infected = true
	mb.set_status_look("monster")
	# (V2.5.1) the monster's own model: its body, mouth and teeth, fur and
	# spines, claws for hands; no eyes, mouth or hat of the fuzz's
	var mm := MonsterLook.meshes()
	res["monster_model"] = MonsterLook.is_on(mb.body) and mb.body.mesh == mm["body"] and mb.body.get_node_or_null("Monster_maw") != null \
		and mb.body.get_node_or_null("Monster_jaw") != null and mb.body.get_node_or_null("Monster_fur") != null \
		and not mb.eyes.visible and not mb.hat_node.visible and (mb.hand_nodes[0] as MeshInstance3D).mesh == mm["claws_pz"] \
		and mb.limb_mat.albedo_color.is_equal_approx(Horror.MONSTER * 0.85)
	var jaw0 := (mb.body.get_node("Monster_jaw") as Node3D).position
	MonsterLook.animate(mb.body, 1.0, 1.0)
	var jaw1 := (mb.body.get_node("Monster_jaw") as Node3D).position
	res["mouth_opens"] = jaw1.y < jaw0.y - 0.005
	# the dark falls
	for i in range(int(0.6 / DT)):
		hz.update(DT, now)
		now += DT
	var halfway := hz.dark > 0.1 and hz.dark < 0.5
	for i in range(int(2.4 / DT)):
		hz.update(DT, now)
		now += DT
	res["fades_into_the_dark"] = halfway and hz.dark == 1.0
	res["pitch_black_sky_black_fog"] = env.fog_light_color == Color.BLACK and absf(env.fog_depth_end - Horror.FOG_END) < 0.01 \
		and env.background_color == Color.BLACK and not lv.sky.visible
	res["day_and_night_wait"] = hz.owns_sky()
	# the sounds: an echo on every sound and button, no music, the creepy ambience
	res["echo_on_sounds_and_buttons"] = sfx.echo_on and AudioServer.is_bus_effect_enabled(sfx.sfx_bus, 0) and sfx.pool3d[0].bus == "Sfx" \
		and sfx.pool2d[0].bus == "Sfx" and AudioServer.get_bus_effect(sfx.sfx_bus, 0) is AudioEffectDelay
	res["ambience_no_music"] = sfx.horror_on and sfx.wind.stream != wind0 and sfx.wind.playing \
		and absf(sfx.wind.stream.get_length() - hz.ambience.get_length()) < 0.05
	# survivors see no circles
	var rings0 := hz.ring_count
	sfx.tap("grass", 0.6, Vector3(2.0, 0.05, 7.0))
	res["survivors_see_no_circles"] = hz.ring_count == rings0 and not hz.blind and hz.last_tap > 0.0
	# the monster tags you: you're a monster now
	g._touch_pair(mb, P, now + 5.0)
	res["tagged_you_become_one"] = P.infected and P.hand_mat.albedo_color.is_equal_approx(Horror.MONSTER)
	var my_claws: Node3D = P.hands[0].node.get_node_or_null("Monster_claws")
	res["your_claws_and_mirror_monster"] = my_claws != null and my_claws.visible and not (P.paws[0] as Node3D).visible \
		and MonsterLook.is_on(P.body_mesh) and (P.body_mesh.get_node("Monster_maw") as VisualInstance3D).layers == VRPlayer.BODY_LAYER
	hz.update(DT, now)
	now += DT
	res["now_blind"] = hz.blind and m.camera.cull_mask == (Mirror.EYES_ONLY | Horror.VISION) and (lv.sky.layers & Horror.VISION) != 0 \
		and ((P.paws[0] as VisualInstance3D).layers & Horror.VISION) != 0
	for i in range(int(2.0 / DT)):
		hz.update(DT, now)
		now += DT
	res["your_fog_lifts_sky_normal"] = hz.dark == 0.0 and env.fog_light_color == fog0 and is_equal_approx(env.fog_depth_end, end0) \
		and lv.sky.visible and is_equal_approx(lv.sky.transparency, 0.0)
	# what the blind monster sees: every fuzz, glowing pale white-green (other
	# monsters dim), but (V2.6) only when it shows: a footstep, near, a detector
	var seen_all := true
	var n_seen := 0
	for e in g.ents:
		if e == P or not e.alive or not (e is Bot) or not (e as Bot).visible:
			continue
		n_seen += 1
		seen_all = seen_all and hz.seen.has(e) and (hz.seen[e]["body"] as VisualInstance3D).layers == Horror.VISION
	res["sees_every_fuzz"] = seen_all and n_seen > 0
	hz.step_until[mb] = now + 1.0
	hz.update(DT, now)
	now += DT
	res["survivors_bright_monsters_dim"] = hz.seen.has(mb) and is_equal_approx(float((hz.seen[mb]["mat"] as ShaderMaterial).get_shader_parameter("dim")), Horror.SEEN_DIM)
	# ...and a circle where anyone taps the ground, lying on it
	sfx.tap("grass", 0.7, Vector3(2.0, 0.05, 6.0))
	var ring: Dictionary = hz.rings[(hz.ring_i - 1 + hz.rings.size()) % hz.rings.size()]
	var rmesh: MeshInstance3D = ring["mesh"]
	var flat := rmesh.global_transform.basis.z.normalized()
	res["tap_makes_a_circle_on_the_ground"] = hz.ring_count == rings0 + 1 and rmesh.visible and rmesh.layers == Horror.VISION \
		and flat.y > 0.9 and absf(rmesh.global_position.y) < 0.2
	res["circle_at"] = [snappedf(rmesh.global_position.x, 0.01), snappedf(rmesh.global_position.y, 0.01), snappedf(rmesh.global_position.z, 0.01)]
	var s0 := rmesh.scale.x
	for i in range(int(0.5 / DT)):
		hz.update(DT, now)
		now += DT
	var grew := rmesh.scale.x > s0 * 3.0
	for i in range(int(1.0 / DT)):
		hz.update(DT, now)
		now += DT
	res["circle_spreads_and_fades"] = grew and not rmesh.visible
	# (V2.6) a fuzz standing still, away from you: the monster can't see it
	var tb: Bot = null
	for e in g.ents:
		if e is Bot and e != mb and e.alive and (e as Bot).visible:
			tb = e
			break
	var lit_of := func(e) -> bool:
		return hz.seen.has(e) and (hz.seen[e]["body"] as Node3D).visible
	var put := func(b: Bot, at: Vector3) -> void:
		b.pos = at
		b.body_pos = at
		b.position = at
	var far_at := P.body_pos + Vector3(7.0, 0.0, 0.0)
	put.call(tb, far_at)
	tb.vel = Vector3.ZERO
	tb.anim_phase = 0.2
	hz.step_until.erase(tb)
	for i in range(3):
		hz.update(DT, now)
		now += DT
	res["standing_still_hidden"] = hz.seen.has(tb) and not lit_of.call(tb) and hz.shown(tb) == 0.0 and not tb.tag_label.visible
	# a footstep (one of its hands comes down as it runs): it shows for 1 second
	tb.ground_time = now
	tb.jumping = false
	tb.vel = Vector3(4.0, 0.0, 0.0)
	var steps0 := hz.step_count
	var rings1 := hz.ring_count
	tb.anim_phase = PI + 0.05
	hz.update(DT, now)
	now += DT
	var lit: bool = lit_of.call(tb) and hz.step_count == steps0 + 1 and hz.ring_count == rings1 + 1 and tb.tag_label.visible
	for i in range(int(0.6 / DT)):
		hz.update(DT, now)
		now += DT
	var still_lit: bool = lit_of.call(tb)
	for i in range(int(0.5 / DT)):
		hz.update(DT, now)
		now += DT
	res["footstep_shows_it_1s"] = lit and still_lit and not lit_of.call(tb)
	# not in the air (no footsteps while it jumps)
	tb.jumping = true
	tb.anim_phase = TAU + 0.05
	hz.update(DT, now)
	now += DT
	res["no_footsteps_in_the_air"] = not lit_of.call(tb) and hz.step_count == steps0 + 1
	tb.jumping = false
	# landing (a tap sound right by it): that shows it too
	sfx.tap("grass", 0.6, far_at - Vector3(0.0, 0.3, 0.0))
	hz.update(DT, now)
	now += DT
	res["landing_shows_it"] = lit_of.call(tb)
	for i in range(int(1.1 / DT)):
		hz.update(DT, now)
		now += DT
	# near you (3 m): it shows for as long as it's that close
	put.call(tb, P.body_pos + Vector3(2.0, 0.0, 0.0))
	hz.update(DT, now)
	now += DT
	var near_on: bool = lit_of.call(tb) and hz.shown(tb) == 1.0
	put.call(tb, far_at)
	hz.update(DT, now)
	now += DT
	res["near_you_shows_it"] = near_on and not lit_of.call(tb)
	# another player's hand coming down on the ground (their taps aren't sent
	# over the internet): a circle there, and they show for a second
	var av := RemoteAvatar.new()
	m.net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.alive = true
	av.visible = true
	av.body_pos = P.body_pos + Vector3(-6.0, 0.0, 0.0)
	av.body_mesh.global_position = av.body_pos
	g.ents.append(av)
	var hn: Node3D = av.hands[0]
	hn.global_position = Vector3(av.body_pos.x, 0.45, av.body_pos.z)
	hz.update(DT, now)
	now += DT
	var av_hidden: bool = hz.seen.has(av) and not lit_of.call(av)
	var rc := hz.ring_count
	hn.global_position = Vector3(av.body_pos.x, 0.03, av.body_pos.z)
	hz.update(DT, now)
	now += DT
	res["their_hand_taps_show_them"] = av_hidden and hz.ring_count == rc + 1 and lit_of.call(av)
	g.ents.erase(av)
	av.queue_free()
	# a new monster hears how to place fuzz detectors
	res["told_how_to_place_detectors"] = hz.hint_at == -1.0
	# (every other fuzz well away, so only these two come near the detectors)
	for e in g.ents:
		if e is Bot and e != tb and e != mb:
			put.call(e, P.body_pos + Vector3(40.0, 0.0, 0.0))
	# the right trigger: a fuzz detector on the ground below your right hand
	hz.fake_trigger = 1.0
	hz.update(DT, now)
	now += DT
	hz.fake_trigger = 0.0
	hz.update(DT, now)
	now += DT
	var det: Dictionary = hz.detectors[0] if hz.detectors.size() == 1 else {}
	var dat: Vector3 = det.get("at", Vector3.ZERO)
	var hand_at: Vector3 = P.hands[1].pos
	res["trigger_places_a_detector"] = not det.is_empty() and dat.y < hand_at.y and Vector2(dat.x - hand_at.x, dat.z - hand_at.z).length() < 0.05 \
		and absf(dat.y) < 0.3 and (det["bulb"] as VisualInstance3D).layers == Horror.VISION
	res["detector_at"] = [snappedf(dat.x, 0.01), snappedf(dat.y, 0.01), snappedf(dat.z, 0.01)]
	# a fuzz comes within 5 m of it: FUZZ DETECTED!, and it shows for 10 s
	var away := dat - P.body_pos
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3(1, 0, 0)
	var in_at := dat + away * 4.5 + Vector3(0.0, 0.4, 0.0)
	var alerts0 := hz.alerts
	put.call(tb, in_at)
	hz.update(DT, now)
	now += DT
	var alerted: bool = hz.alerts == alerts0 + 1 and lit_of.call(tb) and hz.shown(tb) == 1.0
	for i in range(int(9.0 / DT)):
		hz.update(DT, now)
		now += DT
	var shows_9s: bool = lit_of.call(tb) and hz.alerts == alerts0 + 1
	put.call(tb, far_at)
	for i in range(int(1.2 / DT)):
		hz.update(DT, now)
		now += DT
	res["detector_alerts_shows_10s"] = alerted and shows_9s and not lit_of.call(tb)
	# it doesn't go off for monsters
	put.call(mb, in_at)
	hz.update(DT, now)
	now += DT
	var felt_mb := false
	for dd in hz.detectors:
		felt_mb = felt_mb or (dd["felt"] as Dictionary).has(mb)
	res["detector_ignores_monsters"] = hz.alerts == alerts0 + 1 and not felt_mb and not hz.detect_until.has(mb)
	# 3 at most (a 4th takes the oldest away)
	var first_node: Node = det.get("node")
	for i in range(3):
		hz.place_detector(P.body_pos + Vector3(-1.0 + i * 0.6, 0.6, 1.2))
	res["three_detectors_at_most"] = hz.detectors.size() == 3 and first_node.is_queued_for_deletion()
	hz.fake_trigger = -1.0
	# everyone caught: the round's over; then it's all back to normal
	for e in g.ents:
		if e != P and e.alive and not e.infected:
			g._touch_pair(mb, e, now + 10.0)
	g._mode_update(DT, now + 10.0)
	res["everyone_a_monster_ends_it"] = g.state == "results" and g.feed.size() > 0 and str(g.feed[0]).contains("Everyone's a monster")
	res["results_say_caught"] = g.results.size() > 0 and str(g.results[0]["stat"]).begins_with("caught")
	g.stop_round(true)
	hz.update(DT, now)
	now += DT
	res["fuzzes_back_after"] = not MonsterLook.is_on(mb.body) and mb.body.mesh != MonsterLook.meshes()["body"] and mb.eyes.visible \
		and (mb.hand_nodes[0] as MeshInstance3D).mesh != MonsterLook.meshes()["claws_pz"] and not MonsterLook.is_on(P.body_mesh) \
		and (P.paws[0] as Node3D).visible
	res["back_to_normal_after"] = not hz.blind and m.camera.cull_mask == mask0 and not sfx.echo_on and not sfx.horror_on \
		and sfx.wind.stream == wind0 and (lv.sky.layers & Horror.VISION) == 0 and hz.seen.is_empty() \
		and hz.detectors.is_empty() and hz.step_until.is_empty() and hz.detect_until.is_empty() and tb.tag_label.visible \
		and tb.tag_label.layers == Mirror.EYES_ONLY \
		and ((P.paws[0] as VisualInstance3D).layers & Horror.VISION) == 0 and P.hand_mat.albedo_color.is_equal_approx(P.look_color())
	# time runs out with survivors left: they win
	g.start_countdown()
	g._begin_play(now)
	g.timer = 0.0001
	g.update(DT, now)
	res["time_up_survivors_win"] = g.state == "results" and str(g.feed[0]).contains("Survivors win")
	# the watch, the scoreboard and a client's copy of the round say MONSTER
	P.infected = true
	g.state = "play"
	res["watch_says_monster"] = str(m.ui._status()[0]) == "MONSTER"
	res["row_says_monster"] = m.ui._row_stat(P) == "monster"
	mb.infected = true
	mb.alive = true
	res["client_look_monster"] = NetGame._look(mb, true) == "monster" and NetGame._look(mb, false) == "infected"
	g.stop_round(true)
	hz.update(DT, now)
	g.mode_idx = 0
	P.shrooms = keep_shrooms
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	return res


## (V2.5.2) Can the bots get to you? A HORROR round where every bot is a
## monster and you stand still somewhere: how long until they tag you there
## (seconds; -1: they never did in 30 s).
func _reach_check() -> Dictionary:
	var res := {}
	var g: Game = m.game
	var keep_idx := g.bot_count_idx
	g.set_human(true)
	g.bot_count_idx = 3
	g.apply_bot_count()
	var gy := func(x: float, z: float, from: float) -> float:
		var ph: Phys = m.level.phys
		var lst := ph.gather(x, from, z, 12.0)
		var y := from
		while y > -15.0 and ph.sdf(x, y, z, lst) > 0.02:
			y -= 0.05
		return y
	# [x, z, look for the ground from this high]
	var spots := {"meadow": [2.0, 9.0, 3.0], "boulder": [-9.4, -8.3, 3.5], "boulder2": [11.0, -9.0, 3.5],
		"deck": [15.4, -12.3, 5.5], "branch": [11.4, -9.1, 9.0], "east_island": [40.0, -6.0, 4.0], "north_island": [6.0, -45.0, 4.0],
		"mine_island": [MineIsland.AT.x + 1.5, MineIsland.AT.z + 1.0, 3.0],
		"mine_bridge": [MineIsland.AT.x / MineIsland.AT.length() * 25.3, MineIsland.AT.z / MineIsland.AT.length() * 25.3, 3.0]}
	var times := {}
	for name in spots:
		var sp: Array = spots[name]
		var xz := Vector2(sp[0], sp[1])
		var top: float = gy.call(xz.x, xz.y, sp[2])
		g.stop_round(true)
		g.mode_idx = Game.mode_index("horror")
		_place(Vector3(xz.x, top + 0.45, xz.y), 0.0)
		P.hands[0].local = P.head_local + Vector3(-0.22, -0.4, -0.1)
		P.hands[1].local = P.head_local + Vector3(0.22, -0.4, -0.1)
		for i in range(20):
			P.update_vr(DT, now)
			now += DT
		g.start_countdown()
		g._begin_play(now)
		var k := 0
		for e in g.ents:
			e.infected = e != P
			e.stun_until = 0.0
			e.set_status_look("monster" if e.infected else "")
			if e is Bot:
				# (start them all over the map)
				(e as Bot).place_at(m.level.nav.good_list[(k * 37 + 11) % m.level.nav.good_list.size()])
				k += 1
		var t0 := now
		var got := -1.0
		var closest := 1e9
		var jumps := 0
		var intents := {}
		while now - t0 < 30.0:
			Bot.replans_left = 2
			for b in m.bots:
				var wasj: bool = b.jumping
				b.update(DT, now)
				if b.active and b.jumping and not wasj:
					jumps += 1
				if b.active:
					closest = minf(closest, b.pos.distance_to(P.body_pos))
					intents[b.intent] = int(intents.get(b.intent, 0)) + 1
			Bot.separate(m.bots)
			g.update(DT, now)
			P.update_vr(DT, now)
			now += DT
			if P.infected or g.state != "play":
				# (catching the last one ends the round at once)
				var caught: bool = P.infected or (g.feed.size() > 0 and str(g.feed[0]).contains("Everyone's a monster"))
				got = now - t0 if caught else -1.0
				break
		times[name] = snappedf(got, 0.1)
		res[name + "_dbg"] = {"closest": snappedf(closest, 0.1), "jumps": jumps, "intents": intents,
			"you": [snappedf(P.body_pos.x, 0.1), snappedf(P.body_pos.y, 0.1), snappedf(P.body_pos.z, 0.1)],
			"near_node": m.level.nav.nearest(P.body_pos.x, P.body_pos.y, P.body_pos.z)}
	res["times"] = times
	g.stop_round(true)
	g.mode_idx = 0
	g.bot_count_idx = keep_idx
	g.apply_bot_count()
	return res


## SETTINGS (V2.5.2): the left controller's menu button opens it in front of
## you (and again closes it); the MUSIC and SOUNDS bars, slid along with a
## hand, set how loud the music and the sounds are (saved); your ID and your
## PlayFab ID are on it. And the game's public: the Under construction room
## is off.
func _settings_check() -> Dictionary:
	var res := {}
	var st: Settings = m.settings
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	# (the bars start full, whatever was saved before; put back after)
	var keep_vals := {}
	for b in Settings.BARS:
		keep_vals[b[2]] = m.profile.get_value("settings", b[2], null)
	for i in range(st.bars.size()):
		st.bars[i]["value"] = 1.0
		st._apply(i)
	_reset(Vector3(2, 1.6, 9))
	st.fake = {"menu": false}
	st.update(DT, now)
	now += DT
	st.fake = {"menu": true}
	st.update(DT, now)
	now += DT
	res["opens_in_front_of_you"] = st.open and st.panel.visible and st.panel.global_position.distance_to(P.head) < 0.8
	var xf: Transform3D = st.panel.global_transform
	# the MUSIC bar: a hand 30% along it
	var y0: float = Settings.BARS[0][1]
	st.fake_hands = [xf * Vector3(Settings.BAR_X - Settings.BAR_W * 0.5 + Settings.BAR_W * 0.3, y0, 0.01), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	var mbus := AudioServer.get_bus_index("Music")
	res["music_bar_sets_it"] = absf(st.value("music") - 0.3) < 0.02 and absf(AudioServer.get_bus_volume_db(mbus) - linear_to_db(0.3)) < 0.5
	# the SOUNDS bar all the way down: sounds off
	var y1: float = Settings.BARS[1][1]
	st.fake_hands = [xf * Vector3(Settings.BAR_X - Settings.BAR_W * 0.5 - 0.02, y1, 0.01), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	var sbus := AudioServer.get_bus_index("Sfx")
	res["sounds_bar_down_mutes"] = st.value("sfx") == 0.0 and AudioServer.is_bus_mute(sbus)
	# (V2.7.0) the VOICES bar: halfway, voices are half as loud
	var y2: float = Settings.BARS[2][1]
	st.fake_hands = [xf * Vector3(Settings.BAR_X, y2, 0.01), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	var vbus := AudioServer.get_bus_index("Voice")
	res["voices_bar_sets_it"] = Settings.BARS[2][0] == "VOICES" and absf(st.value("voices") - 0.5) < 0.02 and vbus >= 0 \
		and absf(AudioServer.get_bus_volume_db(vbus) - linear_to_db(0.5)) < 0.5
	st.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	for i in range(int(1.0 / DT)):
		st.update(DT, now)
		now += DT
	var cfg := ConfigFile.new()
	res["saved"] = cfg.load(m.profile_path) == OK and absf(float(cfg.get_value("settings", "music", -1.0)) - 0.3) < 0.02 \
		and float(cfg.get_value("settings", "sfx", -1.0)) == 0.0
	# your IDs on it
	var keep_id: String = m.identity.id
	if keep_id == "":
		m.identity.id = "TESTID123"
	st._ids()
	res["your_id_on_it"] = st.id_label.text == m.identity.id
	res["playfab_id_on_it"] = st.pf_label.text != "" and (m.playfab.playfab_id == "" or st.pf_label.text == m.playfab.playfab_id)
	m.identity.id = keep_id
	# what each bar is for
	res["music_on_the_music_bar"] = m.sfx.wind.bus == "Music" and m.glowshrooms.music.bus == "Music"
	res["sounds_on_the_sounds_bar"] = m.sfx.pool3d[0].bus == "Sfx" and m.sfx.pool2d[0].bus == "Sfx" and m.sfx.rush.bus == "Sfx"
	# the menu button again: closed
	st.fake = {"menu": false}
	st.update(DT, now)
	now += DT
	st.fake = {"menu": true}
	st.update(DT, now)
	now += DT
	res["closes"] = not st.open and not st.panel.visible
	st.fake = {}
	st.fake_hands = []
	for i in range(st.bars.size()):
		st.bars[i]["value"] = 1.0
		st._apply(i)
	# (the saved settings as they were, so a later save doesn't keep the test's)
	for k in keep_vals:
		if keep_vals[k] == null:
			if m.profile.has_section_key("settings", k):
				m.profile.erase_section_key("settings", k)
		else:
			m.profile.set_value("settings", k, keep_vals[k])
	res["public_now"] = not UnderConstruction.ON and m.under_construction.allows_play() and not m.under_construction.locked()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	return res


## (V2.7.0) You can't get trapped in the mine: holes have room for your
## head, an open tunnel is left alone, and with no way out (sealed in, stuck
## in the ground, or only a gap too small for your head) the ground opens up
## above you.
func _minetrap_check() -> Dictionary:
	var res := {}
	var mi: MineIsland = m.mine_island
	var t: VoxelTerrain = mi.terrain
	mi.refill()
	var keep_head := P.head
	var base := MineIsland.AT + Vector3(1.0, 0.0, 1.5)
	var top := base.y + 4.0
	while top > base.y - 9.0 and t.sample(base.x, top, base.z) > 0.0:
		top -= 0.02
	# a dug hole: the pick reaches 0.5 m, the hole has 12 cm more room
	var c := Vector3(base.x, top - 1.0, base.z)
	mi.dig(c, MineIsland.DIG_R)
	var old_c := c + Vector3(-2.5, 0.0, 0.0)
	t.carve(old_c, MineIsland.DIG_R)
	res["holes_have_room"] = t.sample(c.x, c.y, c.z) > MineIsland.HEAD_ROOM + 0.15 \
		and t.sample(c.x, c.y, c.z) > t.sample(old_c.x, old_c.y, old_c.z) + 0.08
	# a tunnel sloping down from the surface: you're down in the ground, but
	# there's a way out, so nothing happens
	mi.refill()
	var mouth := Vector3(base.x, top - 0.2, base.z)
	var low := mouth + Vector3(2.4, -2.2, 0.0)
	for k in range(9):
		mi.dig(mouth.lerp(low, k / 8.0), MineIsland.DIG_R, true, -2)
	var freed0 := mi.freed
	P.head = low
	mi.free_at = 0.0
	var t0 := Time.get_ticks_usec()
	var open_ok := mi.way_out(low)
	res["way_out_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.01)
	mi._keep_free()
	res["open_tunnel_left_alone"] = open_ok and mi.freed == freed0 and t.sample0(low.x, low.y, low.z) < -MineIsland.HEAD_ROOM
	# sealed in a pocket deep in the ground: it opens up above you
	mi.refill()
	var deep := Vector3(base.x - 1.5, top - 3.0, base.z - 1.0)
	t.carve(deep, 0.7)
	var sealed := not mi.way_out(deep)
	P.head = deep
	mi.free_at = 0.0
	mi._keep_free()
	var col_air := true
	var yy := deep.y
	while yy < top - 0.3:
		col_air = col_air and t.sample(deep.x, yy, deep.z) > MineIsland.HEAD_ROOM
		yy += 0.25
	res["sealed_in_opens_up"] = sealed and mi.freed == freed0 + 1 and col_air and mi.way_out(deep)
	# stuck in the ground itself: it opens up too
	mi.refill()
	var inside := Vector3(base.x + 1.0, top - 2.0, base.z + 1.0)
	P.head = inside
	mi.free_at = 0.0
	mi._keep_free()
	res["stuck_in_the_ground_opens_up"] = mi.freed == freed0 + 2 and t.sample(inside.x, inside.y, inside.z) > MineIsland.HEAD_ROOM
	# a pocket whose only way out is a gap too small for your head: it opens up
	mi.refill()
	var pocket := Vector3(base.x - 1.0, top - 2.2, base.z + 1.5)
	t.carve(pocket, 0.7)
	var yk := pocket.y + 0.5
	while yk < top + 0.3:
		t.carve(Vector3(pocket.x, yk, pocket.z), 0.12)
		yk += 0.1
	var tiny_gap := not mi.way_out(pocket)
	P.head = pocket
	mi.free_at = 0.0
	mi._keep_free()
	res["tiny_gap_opens_up"] = tiny_gap and mi.freed == freed0 + 3 and mi.way_out(pocket)
	# up on top of the island: nothing to do
	P.head = Vector3(base.x, top + 1.0, base.z)
	mi.free_at = 0.0
	mi._keep_free()
	res["on_top_nothing"] = mi.freed == freed0 + 3
	mi.refill()
	P.head = keep_head
	return res


## (V2.6.0) The menu's 2 tabs (SETTINGS, UPDATE LOG) and the UPDATE LOG:
## the newest update at the top, in the asked-for look, wrapped to fit, the
## scroll bar, the thumbsticks, the saved copy, and no internet.
func _updatelog_check() -> Dictionary:
	var res := {}
	var st: Settings = m.settings
	var ul: UpdateLog = m.update_log
	var keep_entries := ul.entries
	var keep_state := ul.state
	var keep_cache := ul.cache_path
	ul.cache_path = "user://selftest_update_log.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ul.cache_path))
	# newest first, whatever order they're in; not a log: nothing
	var got = UpdateLog.parse('{"updates": [{"version": "V2.6.0", "lines": ["a"]}, {"version": "V2.10.0", "lines": ["b", " "]}, {"version": "V2.7.1", "lines": ["c"]}]}')
	res["newest_at_the_top"] = got is Array and (got as Array).size() == 3 and got[0]["version"] == "V2.10.0" and got[1]["version"] == "V2.7.1" \
		and got[2]["version"] == "V2.6.0" and (got[0]["lines"] as Array).size() == 1
	res["not_a_log_nothing"] = UpdateLog.parse("<html>404</html>") == null and UpdateLog.parse('{"nope": 1}') == null
	# the look: V2.4.0-----, • test, -----, then the older one the same way
	var font: Font = st._log_font()
	ul.entries = UpdateLog.parse('{"updates": [{"version": "V2.3.0", "lines": ["old test"]}, {"version": "V2.4.0", "lines": ["test"]}]}')
	var ls := ul.lines(font, Settings.LOG_FONT, Settings.LOG_PX, Settings.LOG_W)
	var all_dashes := func(t: String) -> bool:
		return t.length() > 10 and t.replace("-", "") == ""
	res["looks_like_asked"] = ls.size() == 6 and str(ls[0][0]).begins_with("V2.4.0---") and ls[0][1] == "head" and ls[1][0] == "• test" \
		and all_dashes.call(ls[2][0]) and str(ls[3][0]).begins_with("V2.3.0---") and ls[4][0] == "• old test" and all_dashes.call(ls[5][0])
	res["log_text"] = ls.map(func(l): return l[0])
	# (V2.6.2) the new look: the version, then Fixed, Changed (dashes after),
	# Removed (nothing: "Removed nothing yet") and the date, a gap between each
	ul.entries = UpdateLog.parse('{"updates": [{"version": "V2.6.2", "date": "Dec 17, 2026", "fixed": ["thing one", "thing two"], "changed": ["the log"], "removed": [], "lines": ["old games"]}]}')
	var ns := ul.lines(font, Settings.LOG_FONT, Settings.LOG_PX, Settings.LOG_W)
	var tx: Array = ns.map(func(l): return l[0])
	res["new_look"] = tx.size() == 10 and str(tx[0]).begins_with("V2.6.2---") and ns[0][1] == "head" and tx[1] == "" \
		and tx[2] == "Fixed: thing one" and tx[3] == "Fixed: thing two" and tx[4] == "" \
		and str(tx[5]).begins_with("Changed: the log---") and str(tx[5]).trim_prefix("Changed: the log").replace("-", "") == "" and tx[6] == "" \
		and tx[7] == "Removed: Removed nothing yet" and tx[8] == "" and str(tx[9]).begins_with("Dec 17, 2026---") and ns[9][1] == "rule"
	res["new_look_text"] = tx
	# (nothing fixed or changed: it says so, like Removed; something removed: it's there)
	ul.entries = UpdateLog.parse('{"updates": [{"version": "V9.0.0", "date": "Jan 1, 2027", "fixed": [], "changed": [], "removed": ["the moon"]}]}')
	var es: Array = ul.lines(font, Settings.LOG_FONT, Settings.LOG_PX, Settings.LOG_W).map(func(l): return l[0])
	res["empty_says_nothing_yet"] = es.has("Fixed: Fixed nothing yet") and str(es[es.find("Fixed: Fixed nothing yet") + 2]).begins_with("Changed: Changed nothing yet---") \
		and es.has("Removed: the moon") and not es.has("Removed: Removed nothing yet")
	# (no brackets or quotes from the plan show up)
	var any_brackets := false
	for t in tx + es:
		any_brackets = any_brackets or str(t).contains("(") or str(t).contains("\"")
	res["no_brackets_or_quotes"] = not any_brackets
	# a long line wraps to fit (the next lines in a bit)
	var long_line := "HORROR: a fuzz that comes within 5 m of a detector: it beeps, says FUZZ DETECTED! and shows that fuzz for 10 seconds"
	var wl := UpdateLog.wrap_words("• " + long_line, font, Settings.LOG_FONT, Settings.LOG_PX, Settings.LOG_W, "   ")
	var fits := wl.size() >= 2
	for t in wl:
		fits = fits and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, Settings.LOG_FONT).x * Settings.LOG_PX <= Settings.LOG_W
	res["long_lines_wrap_to_fit"] = fits and str(wl[1]).begins_with("   ") and " ".join(wl.map(func(t): return str(t).strip_edges())) == "• " + long_line
	# (the real log on GitHub: it reads, and its newest is this version)
	var repo := ProjectSettings.globalize_path("res://").path_join("../updates.json")
	var presets := ConfigFile.new()
	if FileAccess.file_exists(repo) and presets.load("res://export_presets.cfg") == OK:
		var real = UpdateLog.parse(FileAccess.get_file_as_string(repo))
		var ver := str(presets.get_value("preset.0.options", "version/name", "?"))
		ver = ver if ver.begins_with("P") else "V" + ver
		# (V2.8.0, build 72) and it says this copy's build is the newest, with its APK
		var meta := UpdateLog.parse_meta(FileAccess.get_file_as_string(repo))
		# (build 84: a build can come out quietly, the log still saying the one
		# before, so nobody gets the red PLEASE UPDATE screen because of it; never
		# a newer one than this, or this copy would lock itself)
		res["github_log_build_never_newer"] = int(meta["build"]) <= UpdateLock.BUILD and int(meta["build"]) >= 83 \
			and int(presets.get_value("preset.0.options", "version/code", -1)) == UpdateLock.BUILD \
			and (meta["apk"] == UpdateLock.APK_URL or (str(meta["apk"]).begins_with(UpdateLock.SAFE[0]) and str(meta["apk"]).ends_with("/UPDATE.md") \
			and FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../UPDATE.md")).contains(UpdateLock.APK_URL)))
		# (Patch 2: the UPDATE button opens a page with the steps, because the old
		# game has to go first, this one time)
		res["github_log_newest_is_this_version"] = real is Array and (real as Array).size() > 0 and real[0]["version"] == ver \
			and (real[0]["lines"] as Array).size() > 0 and real[0].has("fixed") and str(real[0].get("date", "")) != ""
		res["this_version"] = ver
	# the menu: 3 tabs, SETTINGS first (build 119: PC LOGIN)
	_reset(Vector3(2, 1.6, 9))
	st.tab = 0
	st.fake = {"menu": false}
	st.update(DT, now)
	now += DT
	st.fake = {"menu": true}
	st.update(DT, now)
	now += DT
	var xf: Transform3D = st.panel.global_transform
	res["three_tabs"] = st.tab_buttons.size() == 3 and st.built_tabs == ["SETTINGS", "UPDATE LOG", "PC LOGIN"] and (st.tab_buttons[0]["label"] as Label3D).text == "SETTINGS" \
		and (st.tab_buttons[1]["label"] as Label3D).text == "UPDATE LOG"
	res["settings_tab_first"] = st.open and st.tab == 0 and (st.pages[0] as Node3D).visible and not (st.pages[1] as Node3D).visible
	# touch UPDATE LOG: its page (and it looks for the log)
	var long := {"updates": []}
	for v in range(6):
		var lines := []
		for k in range(4):
			lines.append("Thing %d in this update, a long one so that it has to wrap onto the next line" % (k + 1))
		long["updates"].append({"version": "V2.%d.0" % (6 + v), "lines": lines})
	ul.entries = UpdateLog.parse(JSON.stringify(long))
	ul.version += 1
	ul.state = "ok"
	ul.fetched_at = now
	st.fake_hands = [Vector3(0, -100, 0), xf * Vector3(st._tab_x(1), Settings.TAB_Y, 0.01)]
	st.update(DT, now)
	now += DT
	res["update_log_tab"] = st.tab == 1 and (st.pages[1] as Node3D).visible and not (st.pages[0] as Node3D).visible \
		and ((st.tab_buttons[1]["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color == Settings.FILL
	st.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	res["newest_on_top"] = str((st.log_labels[0] as Label3D).text).begins_with("V2.11.0---") and (st.log_labels[0] as Label3D).modulate == Settings.HEAD \
		and str((st.log_labels[1] as Label3D).text).begins_with("• Thing 1")
	res["scroll_bar_at_the_top"] = st.log_top == 0.0 and absf(st.scroll_thumb.position.y + st.scroll_thumb.scale.y * 0.5 - Settings.SCROLL_TOP) < 0.002 \
		and st.scroll_thumb.scale.y < Settings.SCROLL_TOP - Settings.SCROLL_BOTTOM
	# the music bar isn't there on this tab
	var music0 := st.value("music")
	st.fake_hands = [xf * Vector3(Settings.BAR_X - Settings.BAR_W * 0.5 + Settings.BAR_W * 0.2, Settings.BARS[0][1], 0.01), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	res["no_bars_on_the_log"] = st.value("music") == music0
	st.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	# a thumbstick down: it scrolls down (older updates)
	st.fake["stick"] = -1.0
	for i in range(int(0.5 / DT)):
		st.update(DT, now)
		now += DT
	st.fake["stick"] = 0.0
	var top1 := st.log_top
	res["thumbstick_scrolls"] = top1 > 3.0 and top1 < 6.0 and st.scroll_thumb.position.y < Settings.SCROLL_TOP - st.scroll_thumb.scale.y * 0.5 - 0.005 \
		and (st.log_labels[0] as Label3D).text == st.log_lines[int(roundf(top1))][0]
	# the scroll bar: touch it at the bottom, the oldest update shows
	st.fake_hands = [Vector3(0, -100, 0), xf * Vector3(Settings.SCROLL_X, Settings.SCROLL_BOTTOM + 0.003, 0.01)]
	st.update(DT, now)
	now += DT
	var most := float(st.log_lines.size() - Settings.LOG_LINES)
	res["scroll_bar_to_the_bottom"] = st.log_top == most and (st.log_labels[Settings.LOG_LINES - 1] as Label3D).text == st.log_lines[-1][0] \
		and str(st.log_lines[-1][1]) == "rule" and absf(st.scroll_thumb.position.y - st.scroll_thumb.scale.y * 0.5 - Settings.SCROLL_BOTTOM) < 0.002
	var oldest_there := false
	for l in st.log_labels:
		oldest_there = oldest_there or str((l as Label3D).text).begins_with("V2.6.0---")
	res["oldest_at_the_bottom"] = oldest_there
	st.fake_hands = [Vector3(0, -100, 0), xf * Vector3(Settings.SCROLL_X, Settings.SCROLL_TOP - 0.003, 0.01)]
	st.update(DT, now)
	now += DT
	res["scroll_bar_back_up"] = st.log_top == 0.0
	st.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	# a mouse wheel
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	st._unhandled_input(wheel)
	res["mouse_wheel_scrolls"] = st.log_top == 2.0
	# the log came from the internet: shown, and a copy saved for no internet
	var body := '{"updates": [{"version": "V2.6.0", "lines": ["menu tabs", "update log"]}]}'
	ul._done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body.to_utf8_buffer())
	st.update(DT, now)
	now += DT
	res["download_shows"] = ul.state == "ok" and ul.entries.size() == 1 and str((st.log_labels[0] as Label3D).text).begins_with("V2.6.0---") \
		and (st.log_labels[1] as Label3D).text == "• menu tabs" and st.log_top == 0.0
	var ul2 := UpdateLog.new()
	ul2.cache_path = ul.cache_path
	ul2.setup()
	res["saved_for_no_internet"] = ul2.entries.size() == 1 and ul2.entries[0]["version"] == "V2.6.0" and (ul2.entries[0]["lines"] as Array).size() == 2
	ul2.free()
	# it couldn't come (no internet, or not found): the saved copy stays
	ul._done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	var fail1 := ul.state == "failed" and ul.entries.size() == 1
	ul._done(HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), "404: Not Found".to_utf8_buffer())
	res["no_internet_keeps_the_copy"] = fail1 and ul.state == "failed" and ul.entries.size() == 1
	# ...and with no copy either: it says so
	ul.entries = []
	ul.version += 1
	st.update(DT, now)
	now += DT
	res["no_internet_no_copy_says_so"] = str((st.log_labels[0] as Label3D).text).begins_with("Can't get the update log") and (st.log_labels[0] as Label3D).modulate == Settings.DIM
	# opening the tab again looks again (it's been a while, or it failed)
	ul.state = "ok"
	ul.fetched_at = now - UpdateLog.STALE - 1.0
	var keep_url := ul.url
	ul.url = "http://127.0.0.1:9/updates.json"
	st.select_tab(0)
	st.select_tab(1)
	res["looks_again_when_opened"] = ul.state == "loading" and absf(ul.fetched_at - st.clock) < 0.001
	if ul.http:
		ul.http.cancel_request()
	ul.state = keep_state
	ul.url = keep_url
	# back to SETTINGS
	st.fake_hands = [xf * Vector3(st._tab_x(0), Settings.TAB_Y, 0.01), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	res["back_to_settings"] = st.tab == 0 and (st.pages[0] as Node3D).visible and not (st.pages[1] as Node3D).visible
	st.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	st.fake = {"menu": false}
	st.update(DT, now)
	now += DT
	st.fake = {"menu": true}
	st.update(DT, now)
	now += DT
	res["closes"] = not st.open
	st.fake = {}
	st.fake_hands = []
	ul.entries = keep_entries
	ul.version += 1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ul.cache_path))
	ul.cache_path = keep_cache
	return res


## (V2.6.0) The UPDATE LOG for real: from GitHub, over the internet.
func _updatelog_online() -> Dictionary:
	var res := {}
	var ul := UpdateLog.new()
	m.add_child(ul)
	ul.cache_path = "user://selftest_update_log_online.json"
	var ca := X509Certificate.new()
	if ca.load(OS.get_environment("SSL_CERT_FILE") if OS.get_environment("SSL_CERT_FILE") != "" else "/root/.ccr/ca-bundle.crt") == OK:
		ul.tls = TLSOptions.client(ca)
	ul.fetch(0.0)
	var t0 := Time.get_ticks_msec()
	while ul.state == "loading" and Time.get_ticks_msec() - t0 < 20000:
		await m.get_tree().process_frame
	res["state"] = ul.state
	res["versions"] = ul.entries.map(func(e): return e["version"])
	res["got_it"] = ul.state == "ok" and ul.entries.size() > 0
	res["first_lines"] = ul.entries[0]["lines"] if not ul.entries.is_empty() else []
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ul.cache_path))
	ul.queue_free()
	return res


## "You're not alone": 5 minutes alone in your own private room, the voice, a
## word from you, the scream, the fuzz on its hands, the lunge and the dark.
func _notalone_check() -> Dictionary:
	var res := {}
	var na: NotAlone = m.notalone
	var vc: VoiceChat = m.voice
	var net: Net = m.net
	na.stop()
	na.done = false
	vc.test_mode = true
	var run := func(secs: float) -> void:
		for i in range(int(round(secs / 0.1))):
			na.update(0.1, now)
			m._blink_step(0.1)
			now += 0.1
	run.call(320.0)
	res["not_when_offline"] = na.phase == ""
	net.mode = Net.HOSTING
	net.private_room = true
	var was_players: Dictionary = net.players
	net.players = {0: {"name": "YOU"}}
	run.call(290.0)
	res["not_before_5_min"] = na.phase == ""
	run.call(15.0)
	res["voice_after_5_min"] = na.phase == "voice" and vc.listen
	run.call(10.0)
	res["voice_repeats"] = na.says >= 2
	# a friend joins: it goes quiet (and can come back later)
	net.players[1] = {"name": "PIP"}
	run.call(1.0)
	res["called_off_when_someone_joins"] = na.phase == "" and not vc.listen
	net.players.erase(1)
	run.call(301.0)
	res["comes_back"] = na.phase == "voice"
	# you say something: it screams
	vc.mic_ok = true
	vc.speaking = true
	run.call(0.2)
	res["screams_when_you_talk"] = na.phase == "scream" and na.scream.playing
	vc.speaking = false
	run.call(4.5)
	res["waits_5_s"] = na.phase == "scream"
	run.call(0.7)
	res["fuzz_appears"] = na.phase == "fuzz" and na.fuzz != null and na.fuzz.visible
	if na.fuzz:
		var f: RemoteAvatar = na.fuzz
		res["upside_down"] = f.body_root.global_transform.basis.y.y < -0.9
		var bp := f.body_root.global_position
		var flat := Vector2(bp.x - P.head.x, bp.z - P.head.z).length()
		res["in_front_of_you"] = flat > 1.1 and flat < 1.7
		var h0: Vector3 = f.hands[0].global_position
		res["on_its_hands"] = absf(h0.y - (na.spot.y + 0.06)) < 0.02
		res["arms_stretched_to_the_limit"] = absf((bp.y - 0.02) - h0.y - VRPlayer.MAX_ARM) < 0.02
		res["skin_colored"] = f.body_mat.albedo_color.is_equal_approx(NotAlone.SKIN)
		res["no_name"] = not f.name_tag.visible
	run.call(2.3)
	res["lunges"] = na.phase == "lunge" or na.phase == "dark"
	run.call(0.3)
	res["goes_black"] = na.phase == "dark" and m.blink_mesh.visible and is_equal_approx(m.blink_mat.albedo_color.a, 1.0) \
		and na.fuzz == null and not na.scream.playing
	run.call(2.0)
	res["then_gone"] = na.phase == "" and na.done and not m.blink_mesh.visible and not vc.listen
	run.call(400.0)
	res["once_per_start"] = na.phase == ""
	# the microphone can't hear you: it screams anyway after 30 s
	na.done = false
	vc.mic_ok = false
	na.start(now, true)
	run.call(29.0)
	res["no_mic_waits"] = na.phase == "voice"
	run.call(2.0)
	res["no_mic_screams_anyway"] = na.phase == "scream"
	na.stop()
	na.done = false
	net.players = was_players
	net.private_room = false
	net.mode = Net.OFFLINE
	vc.test_mode = false
	return res


## The VENTS: only OWNER, CO-OWNER and MODERATOR see the button; in and out;
## DEATH and the cosmetics on the boards; stamped kicks and jumpscares (the
## owner safe, bots left alone); hidden and quiet for everyone outside.
func _vents_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var r: Roles = m.roles
	var net: Net = m.net
	var far := Vector3(0, -100, 0)
	r.is_owner = false
	r.role = {}
	v.update(DT, now)
	res["no_button_for_players"] = not v.door.visible
	r.role = {"role": "CUSTOM", "name": "MODERATOR"}
	v.update(DT, now)
	res["no_button_for_custom_roles"] = not v.door.visible
	r.role = {"role": "MODERATOR"}
	v.update(DT, now)
	res["button_for_moderators"] = v.door.visible
	res["button_where_it_belongs"] = v.door.global_position.distance_to(m.level.place("vents").origin) < 1.8
	# poke it: into the hallway
	var poke := func(at: Vector3) -> void:
		v.fake_hands = [far, at]
		v.update(DT, now)
		v.fake_hands = [far, far]
		now += 0.5
		v.update(DT, now)
	poke.call(v.door.global_position + v.door_normal * 0.02)
	var head := P.rig_pos + P.rig_basis * P.head_local
	res["poke_goes_in"] = v.inside and v.hall != null and not v.door.visible
	res["in_the_hallway"] = head.distance_to(Vents.HALL + Vents.ENTRY) < 0.05
	var lst: PackedInt32Array = m.level.phys.gather(Vents.HALL.x, Vents.HALL.y, Vents.HALL.z, 3.0)
	res["hallway_has_a_floor"] = m.level.phys.sdf(Vents.HALL.x, Vents.HALL.y - 0.02, Vents.HALL.z, lst) < 0.01
	# the lounge: the cellar, couches to stand on, the TV
	res["its_own_room"] = v.hall.get_children().any(func(q: Node) -> bool: return q is MeshInstance3D and (q as MeshInstance3D).get_aabb().size.x > Vents.HALL_LEN - 0.1)
	# (build 90) as solid as it looks (but for the roots and the strings of
	# lights up at the ceiling)
	var how := _how_solid(v.hall, 0.10, Vents.HALL.y + 2.42)
	res["solid_all_over"] = float(how["off"]) < 0.06
	res["solidity"] = how
	var seat := Vents.HALL + Vector3(Vents.TV_X, 0.49, 1.1)
	var sl: PackedInt32Array = m.level.phys.gather(seat.x, seat.y, seat.z, 2.0)
	res["couch_you_can_sit_on"] = m.level.phys.sdf(seat.x, seat.y, seat.z, sl) < 0.02 \
		and m.level.phys.sdf(seat.x, seat.y + 0.2, seat.z, sl) > 0.1
	var sm: StandardMaterial3D = v.tv_screen.material_override if v.tv_screen else null
	res["tv_shows_the_spawn"] = v.tv_view != null and v.tv_cam != null and sm != null and sm.albedo_texture == v.tv_view.get_texture() \
		and v.tv_cam.global_position.distance_to(m.level.spawn) < 12.0 and v.tv_cam.current
	v.tv_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	v._tv_step(now + 1.0)
	res["tv_keeps_updating"] = v.tv_view.render_target_update_mode == SubViewport.UPDATE_ONCE
	res["no_snow_inside"] = m.level.snowfall == null or not m.level.snowfall.visible
	res["one_mod_board"] = ["death", "modmenu", "scythe_s", "scythe_m", "scare"].all(func(id): return v.buttons.has(id) \
		and v.buttons[id]["frame"] == v.buttons["death"]["frame"]) and not v.buttons.has("ghost")
	var at_btn := func(id: String) -> Vector3:
		var b: Dictionary = v.buttons[id]
		var fr: Node3D = b["frame"]
		var pos: Vector3 = (b["mesh"] as Node3D).global_position if b["mesh"] else fr.global_position
		return pos + fr.global_transform.basis.z * 0.02
	# (anyone without a role who somehow gets here: nothing at all)
	var keep_role: Dictionary = r.role
	r.role = {}
	var hall_was := v.hall
	v.hall = null
	v._load_hall()
	res["no_room_without_a_role"] = v.hall == null
	v.hall = hall_was
	r.role = keep_role
	poke.call(at_btn.call("death"))
	res["death_on"] = v.death and v.my_death != null and P.body_mat.albedo_color.is_equal_approx(DeathLook.BODY)
	res["death_has_tentacles"] = v.my_death != null and (v.my_death.get_meta("tents", []) as Array).size() == DeathLook.TENTACLES
	res["death_hands_and_arms"] = P.hand_mat.albedo_color.is_equal_approx(DeathLook.BODY) and v.my_claws.size() == 2 \
		and P.arm_mat.albedo_color.r < 0.3
	# and it stays dark: through the glowshrooms' check (every frame), a color
	# change and a round's look (IT, spored)
	for i in range(5):
		m.glowshrooms.update(DT, now)
	P.set_color(P.color_idx + 1)
	P.set_status_look("")
	var dark := func() -> bool: return P.body_mat.albedo_color.is_equal_approx(DeathLook.BODY) \
		and P.hand_mat.albedo_color.is_equal_approx(DeathLook.BODY) and P.arm_mat.albedo_color.r < 0.3
	res["death_stays_dark"] = dark.call()
	P.set_color(P.color_idx - 1)
	poke.call(at_btn.call("death"))
	res["death_off_your_color_back"] = not v.death and P.body_mat.albedo_color.is_equal_approx(P.color) \
		and P.hand_mat.albedo_color.is_equal_approx(P.color)
	poke.call(at_btn.call("death"))
	poke.call(at_btn.call("scythe_m"))
	res["scythe_in_hand"] = v.item == "scythe_m" and v.held != null and v.held.has_meta("blade")
	poke.call(at_btn.call("scare"))
	res["jumpscare_in_hand"] = v.item == "scare" and v.held != null and not v.held.has_meta("blade")
	poke.call(at_btn.call("scare"))
	res["poke_again_takes_it_off"] = v.item == "" and v.held == null
	# MODS: the MODMENU, equipped and taken off on the board
	poke.call(at_btn.call("modmenu"))
	res["modmenu_equips"] = v.modmenu_on and m.modmenu.allowed() and (v.buttons["modmenu"]["label"] as Label3D).text == "MODMENU (ON)"
	poke.call(at_btn.call("modmenu"))
	res["modmenu_takes_off"] = not v.modmenu_on and not m.modmenu.allowed()
	# kicks and jumpscares: a stand-in owner's game, two players nearby
	Roles.test_owner_id = m.identity.id
	r.is_owner = true
	var was_brokers: Array = net.brokers.duplicate()
	net.brokers.clear()
	net.mode = Net.HOSTING
	net.my_slot = 0
	var was_players: Dictionary = net.players
	var fp := func(nm: String, pid: String, owner: bool) -> Dictionary:
		return {"name": nm, "color": 3, "hat": "", "badge": "", "black": false, "last_rx": now + 1e6, "afk": false, "away": false,
			"wardrobe": false, "pose": {}, "pid": pid, "owner": owner, "role": "", "rc": "ffffff", "tag": false, "owned": [], "peer": 0}
	net.players = {0: fp.call("ME", m.identity.id, true), 5: fp.call("PIP", "K7M2X9QP4RT8ZB3WN6HD", false), 6: fp.call("BOSS", "", true)}
	var hd := P.rig_pos + P.rig_basis * P.head_local
	P.head = hd
	P.body_pos = hd - Vector3(0, 0.3, 0)
	var avs := []
	for s in [5, 6]:
		var av := RemoteAvatar.new()
		net.avatars_root.add_child(av)
		av.setup(m.level.meshes, m.fonts, m.level.phys, null)
		av.slot = s
		net.avatars[s] = av
		var h := hd + Vector3(0.45 if s == 5 else -0.45, 0, -0.1)
		for k in range(3):
			av.push_pose(now - 0.3 + k * 0.1, {"h": h, "hq": Quaternion.IDENTITY, "l": h + Vector3(-0.3, -0.4, 0), "lq": Quaternion.IDENTITY,
				"r": h + Vector3(0.3, -0.4, 0), "rq": Quaternion.IDENTITY})
		av.update(DT, now)
		avs.append(av)
	v.set_death(false)
	v.sent_hits.clear()
	v._hits(now)
	res["not_death_no_kick"] = v.sent_hits.is_empty()
	v.set_death(true)
	v._hits(now)
	var kicked_slots := v.sent_hits.map(func(e): return e[0])
	res["death_kicks_who_it_gets_close_to"] = kicked_slots == [5]
	res["owner_cant_be_kicked"] = not kicked_slots.has(6)
	v._hits(now + 0.5)
	res["once_every_few_seconds"] = v.sent_hits.size() == 1
	var hk: Dictionary = v.sent_hits[0][2] if not v.sent_hits.is_empty() else {}
	var nu: float = m.identity.now_unix()
	res["kick_is_stamped"] = str(Roles.check_hit(hk, "K7M2X9QP4RT8ZB3WN6HD", nu).get("kind", "")) == "kick"
	res["kick_only_for_them"] = Roles.check_hit(hk, "Q5HW2N8YD3RJ6KP4TZ9C", nu).is_empty()
	res["old_kick_doesnt_count"] = Roles.check_hit(hk, "K7M2X9QP4RT8ZB3WN6HD", nu + 1000.0).is_empty()
	var forged: Dictionary = hk.duplicate(true)
	if forged.has("h"):
		forged["h"]["kind"] = "scare"
	res["changed_kick_fails"] = Roles.check_hit(forged, "K7M2X9QP4RT8ZB3WN6HD", nu).is_empty()
	# a scythe's blade (not DEATH): a kick too
	v.set_death(false)
	v.hit_cool.clear()
	v.sent_hits.clear()
	v.set_item("scythe_m")
	var blade: PackedVector3Array = DeathLook.hit_points(v.held, P.hands[1].pos)
	(avs[0] as RemoteAvatar).sph_pos[1] = blade[blade.size() - 1] if not blade.is_empty() else hd
	(avs[0] as RemoteAvatar).sph_pos[0] = (avs[0] as RemoteAvatar).sph_pos[1] + Vector3(0, 0.3, 0)
	v._hits(now)
	res["scythe_kicks"] = v.sent_hits.size() == 1 and v.sent_hits[0][1] == "kick"
	# the JUMPSCARE hand: a scare (the owner too)
	v.hit_cool.clear()
	v.sent_hits.clear()
	v.set_item("scare")
	v.fake_hands = [far, (avs[1] as RemoteAvatar).sph_pos[0]]
	v._hits(now)
	v.fake_hands = []
	res["jumpscare_scares"] = v.sent_hits.size() == 1 and v.sent_hits[0][1] == "scare" and v.sent_hits[0][0] == 6
	v.set_item("")
	# a MODERATOR's kick counts, a custom role's doesn't (their pass rides along)
	var mi := Identity.new()
	mi.setup(false, "user://selftest_vmod.pem")
	mi.finish()
	var mk := func(who: Identity, pk: Dictionary) -> Roles:
		var rr := Roles.new()
		rr.main = m
		rr.identity = who
		rr.player = P
		m.profile.set_value("roles", "pass", JSON.stringify(pk))
		return rr
	var saved_pass = m.profile.get_value("roles", "pass", "")
	var mod_hit: Dictionary = (mk.call(mi, r.make_pass(mi.id, "MODERATOR")) as Roles).make_hit("K7M2X9QP4RT8ZB3WN6HD", "kick")
	res["moderator_kick_counts"] = not Roles.check_hit(mod_hit, "K7M2X9QP4RT8ZB3WN6HD", nu).is_empty()
	var cus_hit: Dictionary = (mk.call(mi, r.make_pass(mi.id, "CUSTOM", "HELPER", {"test": true, "badge": true, "tag": true})) as Roles).make_hit("K7M2X9QP4RT8ZB3WN6HD", "kick")
	res["custom_role_kick_fails"] = Roles.check_hit(cus_hit, "K7M2X9QP4RT8ZB3WN6HD", nu).is_empty()
	# a MODERATOR can't kick a CO-OWNER: not sent, not counted by the CO-OWNER's
	# game, and the host doesn't take them out for it (the owner's kick still does)
	var mod_kick_me: Dictionary = (mk.call(mi, r.make_pass(mi.id, "MODERATOR")) as Roles).make_hit(m.identity.id, "kick")
	res["hit_says_moderator"] = Roles.hit_role(Roles.check_hit(mod_hit, "K7M2X9QP4RT8ZB3WN6HD", nu)) == "MODERATOR"
	net.players[5]["pass_rtype"] = "CO-OWNER"
	net.players[5]["peer"] = 77
	net.drop_at.erase(77)
	net._after_ban(5, {"t": "hit", "k": mod_hit})
	res["host_keeps_co_owner"] = not net.drop_at.has(77)
	net._after_ban(5, {"t": "hit", "k": r.make_hit("K7M2X9QP4RT8ZB3WN6HD", "kick")})
	res["host_drops_co_owner_for_the_owner"] = net.drop_at.has(77)
	net.drop_at.erase(77)
	net.players[5]["pass_rtype"] = ""
	net.players[5]["peer"] = 0
	r.is_owner = false
	var was_vrole: Dictionary = r.role
	r.role = {"role": "MODERATOR"}
	(avs[0] as RemoteAvatar).sph_pos[0] = hd + Vector3(0.45, 0, -0.1)
	(avs[0] as RemoteAvatar).sph_pos[1] = hd + Vector3(0.45, -0.3, -0.1)
	net.players[5]["role"] = "CO-OWNER"
	v.set_death(true)
	v.hit_cool.clear()
	v.sent_hits.clear()
	v._hits(now)
	res["moderator_spares_co_owner"] = v.sent_hits.filter(func(e): return e[0] == 5).is_empty()
	net.players[5]["role"] = "MODERATOR"
	v.hit_cool.clear()
	v._hits(now)
	res["moderator_kicks_moderator"] = not v.sent_hits.filter(func(e): return e[0] == 5).is_empty()
	v.set_death(false)
	net.players[5]["role"] = ""
	r.role = was_vrole
	r.is_owner = true
	# the music box: while anyone in the room is DEATH (you or them), just once
	v.set_death(false)
	v.update(DT, now)
	var before_music: AudioStream = m.sfx.wind.stream
	var music_was_off: bool = not m.sfx.death_on
	v.set_death(true)
	v.update(DT, now)
	res["music_box_with_death"] = m.sfx.death_on and m.sfx.wind.stream == v.music
	net.players[5]["death"] = true
	v.update(DT, now)
	res["two_deaths_one_music_box"] = m.sfx.death_on and m.sfx.wind.stream == v.music
	v.set_death(false)
	v.update(DT, now)
	res["music_box_while_someone_else_is_death"] = m.sfx.death_on
	net.players[5]["death"] = false
	v.update(DT, now)
	res["music_back_when_no_death"] = music_was_off and not m.sfx.death_on and m.sfx.wind.stream == before_music
	v.sent_hits.clear()
	v.hit_cool.clear()
	m.profile.set_value("roles", "pass", saved_pass)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://selftest_vmod.pem"))
	# getting one: a kick closes the game (not the owner's); a jumpscare: white, vine boom, fade
	var quits := [0]
	var was_quit: Callable = r.quit_fn
	r.quit_fn = func() -> void: quits[0] += 1
	var to_me := r.make_hit(m.identity.id, "kick")
	res["owner_not_kicked"] = v.receive_hit(to_me) == "" and r.quit_at < 0.0
	r.is_owner = false
	r.role = {}
	res["kick_closes_game"] = v.receive_hit(to_me) == "kick" and r.quit_at > 0.0
	r.quit_at = -1.0
	v.kicked = false
	# as a CO-OWNER: a MODERATOR's kick doesn't count, the owner's does
	r.role = {"role": "CO-OWNER"}
	res["co_owner_safe_from_moderator"] = v.receive_hit(mod_kick_me) == "" and r.quit_at < 0.0
	res["co_owner_kicked_by_the_owner"] = v.receive_hit(to_me) == "kick" and r.quit_at > 0.0
	r.quit_at = -1.0
	v.kicked = false
	r.role = {}
	r.quit_fn = was_quit
	r.is_owner = true
	var scare_me := r.make_hit(m.identity.id, "scare")
	r.is_owner = false
	res["scare_received"] = v.receive_hit(scare_me) == "scare" and v.scare_quad.visible and is_equal_approx(v.scare_back_mat.albedo_color.a, 1.0)
	res["scare_is_white"] = v.scare_back_mat.albedo_color.r > 0.99 and v.scare_back_mat.albedo_color.b > 0.99
	v._scare_step(0.3)
	res["scare_instant_then_holds"] = is_equal_approx(v.scare_mat.albedo_color.a, 1.0)
	v._scare_step(0.6)
	var mid := v.scare_mat.albedo_color.a
	res["scare_fades_slowly"] = mid > 0.3 and mid < 0.9
	v._scare_step(2.0)
	res["scare_gone"] = not v.scare_quad.visible and v.scare_t < 0.0
	# outside, people in the vents vanish (no "away") and their voices don't reach you
	v.inside = false
	v.hall.visible = false
	net.players[5]["vents"] = true
	net.clock = now
	net._reset_afk() # (standing still in a test isn't being away)
	net.update(DT, now)
	res["vent_people_hidden_outside"] = not (avs[0] as RemoteAvatar).visible and (avs[1] as RemoteAvatar).visible
	res["no_away_for_vents"] = not (avs[0] as RemoteAvatar).away
	# in the vents: those outside are still there (walled off; the TV shows them)
	v.inside = true
	net.update(DT, now + 0.1)
	res["outside_people_on_the_tv"] = (avs[1] as RemoteAvatar).visible
	v.inside = false
	net.update(DT, now + 0.15)
	# GHOSTFUZZ: nobody sees them
	net.players[6]["ghost"] = true
	net._reset_afk()
	net.update(DT, now + 0.2)
	res["ghostfuzz_hides_them"] = not (avs[1] as RemoteAvatar).visible and (avs[1] as RemoteAvatar).ghosted
	res["room_still_open"] = net.mode == Net.HOSTING
	if net.players.has(6):
		net.players[6]["ghost"] = false
	var vpkt := PackedByteArray([VoiceChat.PKT, 5, 0])
	for i in range(VoiceChat.CHUNK):
		vpkt.append(VoiceChat.squeeze(0.2 * sin(TAU * 300.0 * i / VoiceChat.RATE)))
	m.voice.voices.erase(5)
	m.voice.hear(5, vpkt)
	res["vent_voices_stay_in"] = not m.voice.voices.has(5)
	v.inside = true
	m.voice.hear(5, vpkt)
	res["in_the_vents_you_hear_them"] = m.voice.voices.has(5)
	v.inside = false
	m.voice.voices.erase(5)
	# EXIT: the hallway goes away, you're back in front of the VENTS button
	r.role = {"role": "MODERATOR"}
	v.inside = false
	v.enter()
	poke.call(at_btn.call("exit"))
	var out_head := P.rig_pos + P.rig_basis * P.head_local
	res["exit_goes_out"] = not v.inside and v.hall == null and v.buttons.is_empty()
	res["tv_gone_when_you_leave"] = v.tv_view == null and v.tv_cam == null
	v.update(DT, now)
	res["snow_back_outside"] = m.level.snowfall == null or m.level.snowfall.visible
	res["exit_by_the_vents_button"] = out_head.distance_to(v.door.global_position) < 1.5
	var hl: PackedInt32Array = m.level.phys.gather(Vents.HALL.x, Vents.HALL.y, Vents.HALL.z, 3.0)
	res["hallway_walls_gone"] = m.level.phys.sdf(Vents.HALL.x, Vents.HALL.y - 0.02, Vents.HALL.z, hl) > 1.0
	# GHOSTFUZZ (from the Modmenu), then A hides you (blue balls for hands, no arms); A again shows you
	v.enter()
	v.set_modmenu(true)
	m.modmenu.toggle("ghost")
	res["ghostfuzz_on_not_hidden_yet"] = v.ghost_on and not v.ghost
	var press_a := func(with_x: bool) -> void:
		v.fake_buttons = {"a": true, "x": with_x, "y": false}
		v.update(DT, now)
		v.fake_buttons = {"a": false, "x": false, "y": false}
		v.update(DT, now)
		v.fake_buttons = {}
	press_a.call(false)
	res["a_hides_you"] = v.ghost and not P.body_root.visible
	res["blue_balls_for_hands"] = v.balls.all(func(b): return b.visible) and v.hand_meshes.all(func(c): return not c.visible)
	res["no_arms"] = P.hands.all(func(h): return not h.arm.visible)
	press_a.call(true)
	res["x_and_a_is_a_menu_not_ghost"] = v.ghost
	press_a.call(false)
	res["a_again_shows_you"] = not v.ghost and P.body_root.visible and v.balls.all(func(b): return not b.visible) \
		and v.hand_meshes.all(func(c): return c.visible)
	m.modmenu.toggle("ghost")
	press_a.call(false)
	res["without_ghostfuzz_a_does_nothing"] = not v.ghost_on and not v.ghost
	# taking the MODMENU off turns GHOSTFUZZ off too
	m.modmenu.toggle("ghost")
	v.set_modmenu(false)
	res["modmenu_off_ghostfuzz_off"] = not v.ghost_on and not v.ghost
	# the other end: under the grass and snow (below the VENTS button)
	poke.call(at_btn.call("under"))
	var uh := P.rig_pos + P.rig_basis * P.head_local
	var top_here := v._ground_at(uh.x, uh.z, v.door.global_position.y)
	res["goes_underground"] = v.under and not v.inside and v.hall == null and P.phys_only.size() == 1 and v.hidden()
	res["under_the_ground"] = uh.y < top_here - 0.5
	res["under_the_vents_button"] = Vector2(uh.x - v.door.global_position.x, uh.z - v.door.global_position.z).length() < 2.0
	# move along down there: the floor comes with you
	P.head = uh + Vector3(-3.0, 0.0, 2.0)
	P.vel = Vector3.ZERO
	v._under_step()
	var fc: Vector3 = v.under_floor.global_position if v.under_floor else Vector3(999, 0, 999)
	res["floor_follows_you"] = v.under and Vector2(fc.x - P.head.x, fc.z - P.head.z).length() < 0.01
	# jump: up on top of the grass or snow, right where you are; the place unloads
	P.vel = Vector3(0, 3.0, 0)
	v._under_step()
	res["jump_pops_up"] = not v.under and v.rising and P.phys_only.is_empty() and v.under_root == null
	res["pops_up_where_you_are"] = Vector2(v.pop_spot.x - P.head.x, v.pop_spot.z - P.head.z).length() < 0.01
	for i in range(12):
		v._rise_step(0.1)
	res["on_top_of_the_ground"] = not v.rising and not P.pinned and not P.room_mode \
		and absf(P.pin_at.y - (v.pop_spot.y + 0.95)) < 0.01
	var lp: PackedInt32Array = m.level.phys.gather(v.pop_spot.x, v.pop_spot.y, v.pop_spot.z, 2.0)
	res["pop_spot_is_the_top"] = absf(m.level.phys.sdf(v.pop_spot.x, v.pop_spot.y, v.pop_spot.z, lp)) < 0.05
	P.vel = Vector3.ZERO
	v.set_death(false)
	for av in avs:
		net.avatars.erase((av as RemoteAvatar).slot)
		(av as RemoteAvatar).queue_free()
	net.players = was_players
	net.mode = Net.OFFLINE
	net.brokers = was_brokers
	Roles.test_owner_id = ""
	r.is_owner = false
	r.role = {}
	v.update(DT, now)
	res["button_gone_again"] = not v.door.visible
	return res


## PlayFab, with a stand-in internet: signs in with your player ID (a new
## account the first time) and puts your name on it (taken: a bit of your ID
## after it; too short: made long enough); your role goes to the Worker once
## (and again when it changes), nothing before the Worker's address is known;
## no internet, or a refused sign-in, shows on the SERVERS board and it tries
## again; signed out by PlayFab: signs in again.
func _playfab_check() -> Dictionary:
	var res := {}
	var pf: PlayFab = m.playfab
	var r: Roles = m.roles
	var how := ["ok"]
	var taken := ["BOB"]
	pf.fake = func(url: String, body: Dictionary) -> Dictionary:
		if how[0] == "offline":
			return {"net": false}
		if url.ends_with("Client/LoginWithCustomID"):
			if how[0] == "refuse":
				return {"net": true, "code": 400, "json": {"error": "InvalidParams", "errorMessage": "Invalid input parameters"}}
			return {"net": true, "code": 200, "json": {"data": {"SessionTicket": "T1", "PlayFabId": "PF1", "NewlyCreated": true,
				"InfoResultPayload": {"PlayerProfile": {}, "TitleData": {"worker_url": "https://w.example.workers.dev/"}}}}}
		if url.ends_with("Client/UpdateUserTitleDisplayName"):
			if str(body.get("DisplayName", "")) in taken:
				return {"net": true, "code": 400, "json": {"error": "NameNotAvailable", "errorMessage": "Name not available"}}
			return {"net": true, "code": 200, "json": {"data": {}}}
		if url.ends_with("/role"):
			return {"net": true, "code": 200, "json": {"ok": true}}
		return {"net": true, "code": 404, "json": {}}
	var was_name := P.pname
	var was_pass = m.profile.get_value("roles", "pass", "")
	var was_owner := r.is_owner
	r.is_owner = false
	m.profile.set_value("roles", "pass", "")
	pf.test_run = true
	pf.state = "off"
	pf.role_sent = "?"
	pf.pass_raw = "?"
	pf.retry_at = 0.0
	# (the leaderboard's turn isn't up in this check, and our color is sent)
	pf.lb_next = 1e12
	pf.color_sent = P.color_idx
	pf.calls.clear()
	# a new player with no name yet: no account at all (never a nameless one)
	var was_named: bool = m.has_saved_name
	m.has_saved_name = false
	pf.update(now)
	res["no_account_until_a_name"] = pf.calls.is_empty() and pf.state == "off" \
		and pf.board_text() == "PlayFab: signs in once you have a name"
	m.has_saved_name = true
	pf.update(now)
	res["named_signs_in"] = pf.calls.size() >= 1 and str(pf.calls[0][0]).ends_with("Client/LoginWithCustomID")
	pf.state = "off"
	pf.calls.clear()
	P.pname = "SPORE"
	pf.sign_in()
	var c0: Array = pf.calls[0] if not pf.calls.is_empty() else ["", {}]
	res["signs_in_with_your_id"] = pf.state == "in" and str(c0[0]).ends_with("Client/LoginWithCustomID") \
		and c0[1].get("CustomId") == m.identity.id and c0[1].get("CreateAccount") == true and pf.ticket == "T1"
	res["knows_the_worker"] = pf.worker == "https://w.example.workers.dev/"
	pf.send_name()
	res["name_on_playfab"] = pf.name_sent == "SPORE" and pf.calls[-1][1].get("DisplayName") == "SPORE"
	P.pname = "BOB"
	pf.calls.clear()
	pf.send_name()
	res["taken_name_gets_a_bit_of_your_id"] = pf.calls.size() == 2 and pf.calls[1][1].get("DisplayName") == "BOB-" + m.identity.id.substr(0, 4) \
		and pf.name_sent == "BOB"
	P.pname = "AB"
	res["short_name_made_long_enough"] = pf._want_name() == "AB-" + m.identity.id.substr(0, 4)
	P.pname = "SPORE"
	pf.send_name()
	# your role, through the Worker: none at first (sent once), then a MODERATOR
	# pass (stamped by a stand-in owner), then taken away again (build 77: your
	# ban, none, already told)
	pf.myban_sent = pf.myban_key()
	pf.calls.clear()
	pf.update(now)
	res["no_role_sent_once"] = pf.calls.size() == 1 and str(pf.calls[0][0]) == "https://w.example.workers.dev/role" \
		and pf.calls[0][1].get("pass") == null and pf.calls[0][1].get("ticket") == "T1" and pf.role_sent == ""
	pf.update(now)
	res["not_again_when_the_same"] = pf.calls.size() == 1
	var oi := Identity.new()
	oi.setup(false, "user://selftest_pfown.pem")
	oi.finish()
	Roles.test_owner_id = oi.id
	var ro := Roles.new()
	ro.main = m
	ro.identity = oi
	ro.player = P
	ro.is_owner = true
	var mod_pass := ro.make_pass(m.identity.id, "MODERATOR")
	m.profile.set_value("roles", "pass", JSON.stringify(mod_pass))
	pf.update(now)
	res["role_goes_to_the_worker"] = pf.calls.size() == 2 and pf.calls[1][1].get("pass") is Dictionary \
		and Identity.canon(pf.calls[1][1]["pass"]) == Identity.canon(mod_pass) and pf.role_sent == "MODERATOR"
	m.profile.set_value("roles", "pass", "")
	pf.update(now)
	res["role_taken_away_sent"] = pf.calls.size() == 3 and pf.calls[2][1].get("pass") == null and pf.role_sent == ""
	# no Worker address yet: nothing sent
	pf.worker = ""
	m.profile.set_value("roles", "pass", JSON.stringify(mod_pass))
	pf.update(now)
	res["no_worker_nothing_sent"] = pf.calls.size() == 3
	m.profile.set_value("roles", "pass", "")
	# no internet: on the SERVERS board, then it tries again
	how[0] = "offline"
	pf.state = "off"
	pf.clock = now
	pf.sign_in()
	res["no_internet_on_the_board"] = pf.state == "no_connection" and pf.board_text().contains("can't connect") \
		and pf.board_color() == PlayFab.RED
	var n_calls := pf.calls.size()
	pf.update(now + 1.0)
	var waited := pf.calls.size() == n_calls
	how[0] = "ok"
	pf.update(now + PlayFab.RETRY + 1.0)
	res["tries_again_later"] = waited and pf.calls.size() == n_calls + 1 and pf.state == "in"
	# refused: on the board with PlayFab's reason
	how[0] = "refuse"
	pf.state = "off"
	pf.sign_in()
	res["refused_on_the_board"] = pf.state == "failed" and pf.board_text().contains("couldn't sign in") \
		and pf.board_text().contains("Invalid input parameters")
	m.server_board.refresh_at = 0.0
	m.server_board.update(DT, now)
	res["servers_board_line"] = m.server_board.pf_label.text == pf.board_text() and m.server_board.pf_label.modulate == PlayFab.RED
	how[0] = "ok"
	pf.state = "in"
	pf._went({"net": true, "code": 401, "json": {"error": "NotAuthenticated"}})
	res["signed_out_signs_in_again"] = pf.state == "off"
	pf.sign_in()
	pf.update(now + 1000.0)
	res["signed_in_on_the_board"] = pf.board_text() == "PlayFab: signed in as SPORE" and pf.board_color() == PlayFab.GREEN
	# (back as it was)
	pf.fake = Callable()
	pf.test_run = false
	pf.state = "off"
	pf.ticket = ""
	pf.worker = ""
	pf.lb_next = 0.0
	pf.role_sent = "?"
	m.profile.set_value("playfab", "role_sent", "?")
	P.pname = was_name
	m.has_saved_name = was_named
	m.profile.set_value("roles", "pass", was_pass)
	r.is_owner = was_owner
	Roles.test_owner_id = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://selftest_pfown.pem"))
	return res


## LEADERBOARDS (on its own plank under the console): the big board turns into
## the candy cane leaderboard and the button goes, CLOSE comes up in its place
## a second later and takes the board back; places 1st yellow, 2nd dark gray,
## 3rd dark yellow, the rest light gray. Your candy canes go up to the Worker
## and the top 10 come back (with a stand-in internet), then not again for 30 minutes.
func _leaderboard_check() -> Dictionary:
	var res := {}
	var ui: GameUI = m.ui
	var pf: PlayFab = m.playfab
	var b: Dictionary = {}
	for x in ui.buttons:
		if x["id"] == "board":
			b = x
	res["button_under_the_console"] = not b.is_empty() and ui._label("board") == "LEADERBOARDS" and float(b["y"]) < -0.3
	var pt: Transform3D = ui.panel.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, float(b.get("y", 0.0)), GameUI.FACE_Z + 0.01))
	var lst: PackedInt32Array = m.level.phys.gather(pt.origin.x, pt.origin.y, pt.origin.z, 1.0)
	res["plank_is_solid"] = m.level.phys.sdf(pt.origin.x, pt.origin.y, pt.origin.z, lst) < 0.03
	var t := 500.0
	ui.board_view = "room"
	ui.press(b, t, null)
	res["board_shows_the_leaderboard"] = ui.board_view == "candy"
	res["button_goes"] = not (b["mesh"] as Node3D).visible
	ui.update(DT, t + 0.5, false, Vector3.ZERO, Basis.IDENTITY)
	res["no_close_yet"] = not (b["mesh"] as Node3D).visible
	ui.update(DT, t + 1.05, false, Vector3.ZERO, Basis.IDENTITY)
	res["close_after_a_second"] = (b["mesh"] as Node3D).visible and (b["label"] as Label3D).text == "CLOSE"
	ui.press(b, t + 2.0, null)
	ui.update(DT, t + 2.1, false, Vector3.ZERO, Basis.IDENTITY)
	res["close_goes_back"] = ui.board_view == "room" and (b["label"] as Label3D).text == "LEADERBOARDS"
	res["place_colors"] = GameUI.rank_color(0) == Color("#ffd43b") and GameUI.rank_color(1) == Color("#5c5f66") \
		and GameUI.rank_color(2) == Color("#b8860b") and GameUI.rank_color(3) == Color("#ced4da") and GameUI.rank_color(9) == Color("#ced4da")
	res["places"] = [GameUI.ordinal(1), GameUI.ordinal(2), GameUI.ordinal(3), GameUI.ordinal(4), GameUI.ordinal(11), GameUI.ordinal(22)] \
		== ["1st", "2nd", "3rd", "4th", "11th", "22nd"]
	# PlayFab: up and back
	var refuse := [false]
	pf.fake = func(url: String, body: Dictionary) -> Dictionary:
		if url.ends_with("/candy"):
			if refuse[0]:
				return {"net": true, "code": 502, "json": {"ok": false, "problem": "PlayFab said no"}}
			return {"net": true, "code": 200, "json": {"ok": true, "top": [{"name": "SPOREKING", "value": 512, "me": false},
				{"name": "ME", "value": 42, "me": true}, {"name": "", "value": 3, "me": false}]}}
		return {"net": true, "code": 404, "json": {}}
	var was_named: bool = m.has_saved_name
	m.has_saved_name = true
	pf.test_run = true
	pf.state = "in"
	pf.playfab_id = "PF1"
	pf.ticket = "T1"
	pf.name_sent = pf._want_name()
	pf.role_sent = pf.role_key()
	pf.worker = "https://w.example.workers.dev"
	pf.lb_next = 0.0
	pf.retry_at = 0.0
	# (no quiet ban check in the middle of this)
	pf.ban_check_at = 1e12
	pf.calls.clear()
	var was_shrooms := P.shrooms
	P.shrooms = 42
	pf.clock = now
	pf.update(now)
	var post: Array = pf.calls[0] if pf.calls.size() > 0 else ["", {}]
	res["your_candy_canes_go_up"] = str(post[0]) == "https://w.example.workers.dev/candy" and post[1].get("value") == 42 \
		and post[1].get("ticket") == "T1"
	res["top_comes_back"] = pf.lb_state == "ok" and pf.leaderboard.size() == 3 and pf.leaderboard[0]["name"] == "SPOREKING" \
		and pf.leaderboard[1]["me"] and pf.leaderboard[2]["name"] == "?"
	var n := pf.calls.size()
	pf.update(now + 60.0)
	res["not_again_for_30_minutes"] = pf.calls.size() == n
	refuse[0] = true
	pf.update(now + PlayFab.LB_EVERY + 1.0)
	res["every_30_minutes"] = pf.calls.size() == n + 1
	res["refused_says_why_keeps_the_last"] = pf.lb_problem.contains("PlayFab said no") and pf.leaderboard.size() == 3
	pf.worker = ""
	pf.lb_next = 0.0
	n = pf.calls.filter(func(c): return str(c[0]).ends_with("/candy")).size()
	pf.update(now + 99999.0)
	res["no_worker_no_leaderboard_call"] = pf.calls.filter(func(c): return str(c[0]).ends_with("/candy")).size() == n
	# (V2.6.1) the Worker says no to your role (like the owner's new headset
	# before the Worker knew it): the leaderboard still comes (it said
	# Loading... for as long as the role kept failing)
	var keep_profile: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	var role_no := [true]
	pf.fake = func(url: String, body: Dictionary) -> Dictionary:
		if url.ends_with("/role"):
			if role_no[0]:
				return {"net": true, "code": 403, "json": {"ok": false, "problem": "that role's stamp doesn't check out"}}
			return {"net": true, "code": 200, "json": {"ok": true, "tag": ""}}
		if url.ends_with("/candy"):
			return {"net": true, "code": 200, "json": {"ok": true, "top": [{"name": "SPOREKING", "value": 512, "me": false},
				{"name": "ME", "value": 42, "me": true}, {"name": "PIP", "value": 3, "me": false}]}}
		return {"net": true, "code": 404, "json": {}}
	pf.worker = "https://w.example.workers.dev"
	pf.role_sent = "?"
	pf.role_retry_at = 0.0
	pf.problem = ""
	pf.lb_state = ""
	pf.leaderboard.clear()
	pf.lb_next = 0.0
	pf.retry_at = 0.0
	pf.color_sent = P.color_idx
	pf.calls.clear()
	pf.update(now)
	var role_tried := pf.calls.size() == 1 and str(pf.calls[0][0]).ends_with("/role") and pf.problem == "role: that role's stamp doesn't check out"
	pf.update(now + 0.1)
	res["role_refused_leaderboard_still_comes"] = role_tried and pf.lb_state == "ok" and pf.leaderboard.size() == 3 \
		and str(pf.calls[-1][0]).ends_with("/candy")
	res["board_says_why"] = pf.board_text().contains("that role's stamp doesn't check out") and pf.board_color() == PlayFab.YELLOW
	n = pf.calls.size()
	pf.update(now + 60.0)
	var waits := pf.calls.size() == n
	# the Worker takes it now (the new Worker code): the problem goes away
	role_no[0] = false
	pf.update(now + PlayFab.RETRY * 4.0 + 1.0)
	res["role_tries_again_then_ok"] = waits and str(pf.calls[-1][0]).ends_with("/role") and pf.role_sent == pf.role_key() \
		and pf.problem == "" and pf.board_color() == PlayFab.GREEN
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_profile
	# (V2.7.0) the owner's Worker still has old code (from before the owner's
	# new headset): the SIGNED IN board and BAN say so, so the owner knows
	var keep_owner: bool = m.roles.is_owner
	m.roles.is_owner = true
	pf.fake = func(url: String, body: Dictionary) -> Dictionary:
		return {"net": true, "code": 403, "json": {"ok": false, "problem": "only the owner"}}
	pf.state = "in"
	pf.worker = "https://w.example.workers.dev"
	pf.fetch_players()
	var owner_hint := pf.players_problem.contains("Cloudflare Worker still has old code")
	m.roles.is_owner = false
	pf.fetch_players()
	res["old_worker_says_so"] = owner_hint and pf.players_problem == "only the owner"
	m.roles.is_owner = keep_owner
	# (V2.6.1) a real player's BAN and MUTE buttons aren't up over the leaderboard
	var av := RemoteAvatar.new()
	m.net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	# (near the top, so it's on one of the board's 10 rows)
	m.game.ents.insert(mini(1, m.game.ents.size()), av)
	ui.board_view = "room"
	var on_room := ui.on_board(av)
	ui.board_view = "candy"
	var on_candy := ui.on_board(av)
	ui.board_view = "room"
	res["row_buttons_not_on_the_leaderboard"] = on_room and not on_candy
	m.game.ents.erase(av)
	av.queue_free()
	# (back as it was)
	pf.fake = Callable()
	pf.test_run = false
	pf.state = "off"
	pf.leaderboard.clear()
	pf.lb_state = ""
	pf.problem = ""
	pf.role_retry_at = 0.0
	pf.ban_check_at = 0.0
	pf.lb_problem = ""
	pf.lb_next = 0.0
	pf.ticket = ""
	pf.worker = ""
	pf.playfab_id = ""
	P.shrooms = was_shrooms
	m.has_saved_name = was_named
	ui.board_view = "room"
	return res


## (build 104) A PlayFab to play with: accounts, the headset each belongs to,
## and what's kept on them.
class FakePlayFab:
	var accounts := {}
	var signed := ""
	var offline := false
	var refuse := ""
	var banned := ""
	var ups := 0
	var biggest := 0
	var made := 0

	func ok(data := {}) -> Dictionary:
		return {"net": true, "code": 200, "json": {"code": 200, "data": data}}

	func no(why: String) -> Dictionary:
		return {"net": true, "code": 400, "json": {"error": why, "errorMessage": why}}

	func of(headset: String) -> String:
		for id in accounts:
			if accounts[id]["headset"] == headset:
				return id
		return ""

	## (build 119) the numbers of PC login codes: like the real one, an account
	## keeps every number it gets until it's taken off, and says only the last
	func slots(id: String) -> Array:
		if not accounts[id].has("slots"):
			accounts[id]["slots"] = []
		return accounts[id]["slots"]

	func with_slot(number: String) -> String:
		for id in accounts:
			if slots(id).has(number):
				return id
		return ""

	func kept(id: String, want: Array) -> Dictionary:
		var out := {}
		for k in want:
			if accounts[id]["data"].has(k):
				out[k] = {"Value": accounts[id]["data"][k], "Permission": "Private"}
		return out

	func answer(url: String, body: Dictionary) -> Dictionary:
		if offline:
			return {"net": false, "why": "no internet"}
		match url.get_file():
			"LoginWithCustomID":
				if not accounts.has(body["CustomId"]) and not body.get("CreateAccount", true):
					return no("AccountNotFound")
				signed = body["CustomId"]
				if not accounts.has(signed):
					made += 1
					accounts[signed] = {"data": {}, "headset": "", "name": ""}
				var info := {"AccountInfo": {"AndroidDeviceInfo": {"AndroidDeviceId": accounts[signed]["headset"]}} if accounts[signed]["headset"] != "" else {}}
				if not slots(signed).is_empty():
					info["AccountInfo"]["IosDeviceInfo"] = {"IosDeviceId": slots(signed)[-1]}
				info["UserData"] = kept(signed, body["InfoRequestParameters"].get("UserDataKeys", []))
				return ok({"SessionTicket": "T", "PlayFabId": "P", "InfoResultPayload": info})
			"LoginWithIOSDeviceID":
				# (build 119) a PC with a login code
				var found := with_slot(body["DeviceId"])
				if found == "" or body.get("CreateAccount", true):
					return no("AccountNotFound")
				if banned == found:
					return no("AccountBanned")
				signed = found
				return ok({"SessionTicket": "PC", "InfoResultPayload": {"UserData": kept(found, body["InfoRequestParameters"]["UserDataKeys"])}})
			"LinkIOSDeviceID":
				var whose := with_slot(body["DeviceId"])
				if whose != "":
					slots(whose).erase(body["DeviceId"])
				slots(signed).append(body["DeviceId"])
				return ok()
			"UnlinkIOSDeviceID":
				if slots(signed).is_empty() and not body.has("DeviceId"):
					return no("AccountNotLinked")
				var gone: String = body.get("DeviceId", slots(signed)[-1] if not slots(signed).is_empty() else "")
				if not slots(signed).has(gone):
					return no("DeviceNotLinked")
				slots(signed).erase(gone)
				return ok()
			"GetUserData":
				return ok({"Data": kept(signed, body["Keys"])})
			"LoginWithAndroidDeviceID":
				if body["AndroidDeviceId"] == banned:
					return no("AccountBanned")
				var id := of(body["AndroidDeviceId"])
				if id == "":
					if body.get("CreateAccount", true):
						made += 1
					return no("AccountNotFound")
				var out := {}
				for k in body["InfoRequestParameters"]["UserDataKeys"]:
					if accounts[id]["data"].has(k):
						out[k] = {"Value": accounts[id]["data"][k], "Permission": "Private"}
				return ok({"SessionTicket": "T2", "InfoResultPayload": {"UserData": out}})
			"UpdateUserData":
				if refuse != "":
					return no(refuse)
				ups += 1
				for k in body.get("KeysToRemove", []):
					accounts[signed]["data"].erase(k)
				for k in body.get("Data", {}):
					biggest = maxi(biggest, str(body["Data"][k]).length())
					accounts[signed]["data"][k] = body["Data"][k]
				return ok()
			"LinkAndroidDeviceID":
				if accounts[signed]["headset"] != "" and accounts[signed]["headset"] != body["AndroidDeviceId"]:
					return no("AccountAlreadyLinked")
				var was := of(body["AndroidDeviceId"])
				if was != "":
					accounts[was]["headset"] = ""
				accounts[signed]["headset"] = body["AndroidDeviceId"]
				return ok()
			"UnlinkAndroidDeviceID":
				accounts[signed]["headset"] = ""
				return ok()
		return ok()


## (build 104) Your save online: it goes up locked, a little after something
## changes, and comes back when the game's installed again on the same headset;
## not on another one; also when there was no internet at the first start.
func _onlinesave_check() -> Dictionary:
	var res := {}
	var on: OnlineSave = m.online
	var pf: PlayFab = m.playfab
	var srv := FakePlayFab.new()
	var was := [m.profile_path, m.profile, m.identity.key_path, m.identity.id, m.identity.key, m.identity.pub_pem, P.pname, pf.state, m.has_saved_name, m.roles.quit_fn]
	res["off_in_tests_and_pictures"] = on.off()
	OnlineSave.test_headset = "9f3b5c7d1e2a4b60"
	on.test_run = true
	pf.fake = srv.answer
	m.profile_path = "user://ost_profile.cfg"
	m.identity.key_path = "user://ost_key.pem"
	# --- the lock
	var sec := OnlineSave.secret()
	var long := "Shrooms: 123 äöü " + "x7 ".repeat(9000)
	var b := OnlineSave.lock(long, sec)
	OnlineSave.test_headset = "0000aaaa1111bbbb"
	var other := OnlineSave.secret()
	OnlineSave.test_headset = "9f3b5c7d1e2a4b60"
	res["opens_what_it_locked"] = OnlineSave.unlock(b, sec) == long and OnlineSave.lock(long, sec) != b
	res["another_headset_cant"] = OnlineSave.unlock(b, other) == ""
	res["changed_ones_dont_open"] = OnlineSave.unlock(("B" if b[40] == "A" else "A").join([b.left(40), b.substr(41)]), sec) == "" and OnlineSave.unlock("nonsense!", sec) == "" and OnlineSave.unlock("", sec) == ""
	OnlineSave.test_headset = "0000000000000000"
	res["no_real_number_no_save"] = OnlineSave.secret() == "" and on.off()
	OnlineSave.test_headset = "9f3b5c7d1e2a4b60"
	res["playfab_never_gets_the_number"] = not OnlineSave.box(sec).contains(sec) and not OnlineSave.box(sec).contains("9f3b5c7d") and OnlineSave.box(sec).length() <= 100
	# --- a player with things to lose
	var fresh := func() -> void:
		for f in ["user://ost_profile.cfg", "user://ost_key.pem", OnlineSave.NOTES, OnlineSave.BACK]:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		on.notes = ConfigFile.new()
		on.asked = false
		on.sent = ""
		on.sent_at = -INF
		on.look_at = 0.0
		on.restored = ""
		on.hold = false
		on.problem = ""
	var be := func(k: CryptoKey, nm: String, shrooms: int, hats: Array) -> void:
		k.save("user://ost_key.pem", false)
		m.identity.id = Identity.id_of(k.save_to_string(true))
		m.identity.raw = Identity.raw_id(k.save_to_string(true))
		m.profile = ConfigFile.new()
		m.profile.set_value("player", "name", nm)
		m.profile.set_value("player", "color", 4)
		m.profile.set_value("shop", "shrooms", shrooms)
		m.profile.set_value("shop", "owned", PackedStringArray(hats))
		m.profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
		m.profile.save(m.profile_path)
		P.pname = nm
		m.has_saved_name = nm != ""
	# a start of the game: asks PlayFab, then takes the save if it should
	var start := func() -> bool:
		on.begin()
		await on.wait(3.0)
		var took := on.take()
		if took:
			m.identity.ready = true
		return took
	var t := [1000.0]
	var run := func(secs: float) -> void:
		var till: float = t[0] + secs
		while t[0] < till:
			t[0] += 0.5
			on.update(t[0])
	fresh.call()
	var key1 := Crypto.new().generate_rsa(1024)
	be.call(key1, "BOBBY", 123, ["cap", "bow"])
	var id1: String = m.identity.id
	pf.state = "off"
	await pf.sign_in()
	run.call(20.0)
	var acc: Dictionary = srv.accounts[id1]
	res["goes_up"] = srv.ups == 1 and acc["headset"] == OnlineSave.box(sec) and on.sent != "" and on.problem == ""
	res["asked_first"] = pf.calls.any(func(c: Array) -> bool: return str(c[0]).ends_with("LoginWithAndroidDeviceID") and c[1]["CreateAccount"] == false)
	var all := JSON.stringify(acc["data"])
	res["locked"] = all.length() > 500 and not all.contains("BOBBY") and not all.contains("PRIVATE") and not all.contains("9f3b5c7d")
	res["pieces_fit"] = [srv.biggest, acc["data"].size()]
	res["they_fit"] = srv.biggest <= 10000 and acc["data"].size() <= 10
	res["board_says_so"] = pf.board_text().contains("your save is online") and pf.board_color() == PlayFab.GREEN
	run.call(100.0)
	res["only_when_something_changed"] = srv.ups == 1
	m.profile.set_value("shop", "shrooms", 150)
	m.profile.save(m.profile_path)
	run.call(10.0)
	var one := srv.ups
	m.profile.set_value("shop", "shrooms", 151)
	m.profile.save(m.profile_path)
	run.call(30.0)
	res["not_all_the_time"] = one == 2 and srv.ups == 2
	run.call(40.0)
	res["but_soon"] = srv.ups == 3
	m.profile.set_value("shop", "shrooms", 152)
	m.profile.save(m.profile_path)
	on.hurry()
	run.call(1.0)
	res["at_once_when_the_headset_comes_off"] = srv.ups == 4
	# --- PlayFab says no: it's on the board, and it tries again
	srv.refuse = "ServiceUnavailable"
	m.profile.set_value("shop", "shrooms", 153)
	m.profile.save(m.profile_path)
	run.call(70.0)
	res["says_what_went_wrong"] = pf.board_text().contains("save not online: ServiceUnavailable") and pf.board_color() == PlayFab.YELLOW
	srv.refuse = ""
	run.call(130.0)
	res["tries_again"] = srv.ups == 5 and on.problem == ""
	# --- deleted, and installed again
	fresh.call()
	await start.call()
	var idn := Identity.new()
	idn.setup(false, "user://ost_key.pem")
	var cf := ConfigFile.new()
	cf.load("user://ost_profile.cfg")
	res["all_back"] = on.restored == "BOBBY" and idn.id == id1 and int(cf.get_value("shop", "shrooms", 0)) == 153 and Array(cf.get_value("shop", "owned")) == ["cap", "bow"] and int(cf.get_value("player", "color", 0)) == 4 \
		and int(cf.get_value("roles", "tos", 0)) == Wardrobe.TOS_VERSION
	res["then_it_starts_as_always"] = on.asked and FileAccess.file_exists(OnlineSave.NOTES)
	on.restored = ""
	await start.call()
	res["not_put_back_twice"] = on.restored == "" and not on.fresh
	# --- PlayFab's is the main one: newer there, it's taken; newer here, it isn't
	cf = ConfigFile.new()
	cf.load("user://ost_profile.cfg")
	cf.set_value("shop", "shrooms", 5)
	cf.save("user://ost_profile.cfg")
	res["newer_here_stays"] = not await start.call()
	on.notes.set_value("save", "rev", 1)
	on.notes.save(OnlineSave.NOTES)
	var took: bool = await start.call()
	cf.load("user://ost_profile.cfg")
	res["newer_there_is_taken"] = took and int(cf.get_value("shop", "shrooms", 0)) == 153
	# --- another headset: a new player
	fresh.call()
	OnlineSave.test_headset = "0000aaaa1111bbbb"
	await start.call()
	res["not_on_another_headset"] = on.restored == "" and on.asked and not FileAccess.file_exists("user://ost_key.pem") and srv.made == 1
	OnlineSave.test_headset = "9f3b5c7d1e2a4b60"
	# --- installed again without internet: a new player at first, who plays a
	# bit; then the internet's back
	fresh.call()
	srv.offline = true
	var ms := Time.get_ticks_msec()
	await start.call()
	res["starts_without_internet"] = not on.asked and on.restored == "" and on.got == null and on.why_not.contains("no internet") and Time.get_ticks_msec() - ms < 4000
	var key2 := Crypto.new().generate_rsa(1024)
	be.call(key2, "BOB", 7, ["bow", "tuft"])
	var id2: String = m.identity.id
	srv.offline = false
	pf.state = "off"
	pf.retry_at = 0.0
	await pf.sign_in()
	var ups := srv.ups
	run.call(100.0)
	res["finds_it_later"] = on.hold and FileAccess.file_exists(OnlineSave.BACK) and m.ui.toast_text.contains("old save") and srv.ups == ups and id2 != id1
	on.hold = false
	await start.call()
	idn = Identity.new()
	idn.setup(false, "user://ost_key.pem")
	cf = ConfigFile.new()
	cf.load("user://ost_profile.cfg")
	res["back_next_time_and_nothing_lost"] = idn.id == id1 and str(cf.get_value("player", "name")) == "BOBBY" and int(cf.get_value("shop", "shrooms", 0)) == 160 and Array(cf.get_value("shop", "owned")) == ["cap", "bow", "tuft"] \
		and not FileAccess.file_exists(OnlineSave.BACK)
	# --- an account that was another headset's; and no name yet: nothing goes up
	fresh.call()
	be.call(key2, "BOB", 7, [])
	srv.accounts[id2]["headset"] = "shroom-another"
	OnlineSave.test_headset = "77778888aaaabbbb"
	pf.state = "off"
	await pf.sign_in()
	run.call(20.0)
	res["moves_to_this_headset"] = srv.accounts[id2]["headset"] == OnlineSave.box(OnlineSave.secret()) and on.problem == ""
	ups = srv.ups
	be.call(key2, "", 0, [])
	run.call(100.0)
	res["nothing_without_a_name"] = srv.ups == ups and on.collect() == ""
	# --- (build 121) deleted in the DEATH world: the save's gone, and DEATH
	# with it; the ID, the role and bans stay
	fresh.call()
	OnlineSave.test_headset = "1234abcd1234abcd"
	var key3 := Crypto.new().generate_rsa(1024)
	be.call(key3, "DEADY", 777, ["cap", "crown"])
	var id3: String = m.identity.id
	for q in [["roles", "ban", "B"], ["roles", "pass", "R"], ["tutorial", "done", true], ["gifts", "pad", true], ["shop", "badge", true]]:
		m.profile.set_value(q[0], q[1], q[2])
	m.profile.save(m.profile_path)
	pf.state = "off"
	await pf.sign_in()
	run.call(20.0)
	ups = srv.ups
	m.profile.set_value("death", "cursed", true)
	m.profile.save(m.profile_path)
	on.hurry()
	run.call(1.0)
	res["death_goes_up_at_once"] = srv.ups == ups + 1
	var now_is := func() -> ConfigFile:
		var c := ConfigFile.new()
		c.load("user://ost_profile.cfg")
		return c
	await start.call()
	cf = now_is.call()
	res["only_closed_still_in_there"] = not on.wiped and DeathDream.is_cursed(cf) and int(cf.get_value("shop", "shrooms")) == 777
	var gone := func() -> bool:
		var c: ConfigFile = now_is.call()
		var i := Identity.new()
		i.setup(false, "user://ost_key.pem")
		return i.id == id3 and not DeathDream.is_cursed(c) and str(c.get_value("player", "name", "")) == "" and not c.has_section("shop") and not c.has_section("gifts") \
			and not c.has_section("tutorial") and int(c.get_value("roles", "tos", 0)) == 0 and c.get_value("roles", "ban", "") == "B" and c.get_value("roles", "pass", "") == "R"
	fresh.call()
	await start.call()
	res["save_gone_id_role_ban_stay"] = on.wiped and on.restored == "" and gone.call()
	await start.call()
	res["not_at_the_next_start_either"] = not on.wiped and on.restored == "" and gone.call()
	fresh.call()
	await start.call()
	res["nor_deleted_once_more"] = on.restored == "" and gone.call()
	# a new save goes over the old one, and that one comes back as always
	be.call(key3, "NEWBIE", 5, ["bow"])
	pf.state = "off"
	await pf.sign_in()
	run.call(70.0)
	fresh.call()
	await start.call()
	cf = now_is.call()
	res["the_new_one_comes_back"] = not on.wiped and on.restored == "NEWBIE" and int(cf.get_value("shop", "shrooms")) == 5 and Array(cf.get_value("shop", "owned")) == ["bow"]
	# the first start without internet: what's been earned since stays
	be.call(key3, "NEWBIE", 5, ["bow"])
	m.profile.set_value("death", "cursed", true)
	m.profile.save(m.profile_path)
	pf.state = "off"
	await pf.sign_in()
	run.call(70.0)
	fresh.call()
	srv.offline = true
	await start.call()
	be.call(Crypto.new().generate_rsa(1024), "SINCE", 9, ["tuft"])
	srv.offline = false
	pf.state = "off"
	pf.retry_at = 0.0
	await pf.sign_in()
	m.ui.toast_text = ""
	run.call(100.0)
	var quiet: bool = on.hold and not m.ui.toast_text.contains("old save")
	on.hold = false
	await start.call()
	cf = now_is.call()
	idn = Identity.new()
	idn.setup(false, "user://ost_key.pem")
	res["earned_since_stays"] = quiet and on.wiped and idn.id == id3 and str(cf.get_value("player", "name")) == "SINCE" and int(cf.get_value("shop", "shrooms")) == 9 and Array(cf.get_value("shop", "owned")) == ["tuft"] and not DeathDream.is_cursed(cf)
	res["rules_say_it_too"] = Wardrobe.TOS_GAME.contains("DEATH world")
	OnlineSave.test_headset = "77778888aaaabbbb"
	# --- a banned account doesn't come back as someone new
	fresh.call()
	srv.banned = OnlineSave.box(OnlineSave.secret())
	m.roles.quit_fn = func() -> void: pass
	await start.call()
	on.update(t[0] + 1.0)
	res["banned_stays_banned"] = pf.state == "banned" and m.roles.quit_at > 0.0 and not FileAccess.file_exists("user://ost_key.pem")
	m.roles.quit_at = -1.0
	m.nonsaver = true
	res["never_in_the_nonsaver_copy"] = on.off()
	m.nonsaver = false
	res["rules_say_so"] = Wardrobe.TOS_GAME.contains("kept online") and Wardrobe.TOS_VERSION == 3
	# (tidy up)
	fresh.call()
	OnlineSave.test_headset = ""
	on.test_run = false
	pf.fake = Callable()
	m.profile_path = was[0]
	m.profile = was[1]
	m.identity.key_path = was[2]
	m.identity.id = was[3]
	m.identity.raw = Identity.raw_id(was[5]) if str(was[5]) != "" else str(was[3])
	P.pname = was[6]
	pf.state = was[7]
	m.has_saved_name = was[8]
	m.roles.quit_fn = was[9]
	return res


## (build 119) Your Quest's account on a PC: the code, what the PC gets, one
## save for both (nobody loses anything), wrong, used and old codes, LOG OUT.
func _pclogin_check() -> Dictionary:
	var res := {}
	var on: OnlineSave = m.online
	var pf: PlayFab = m.playfab
	var pl: PcLogin = m.pclogin
	var st: Settings = m.settings
	var srv := FakePlayFab.new()
	var old := [m.profile_path, m.profile, m.identity.key_path, m.identity.id, m.identity.key, m.identity.pub_pem, P.pname, pf.state, m.has_saved_name, m.identity.raw, P.shrooms, P.owned, P.color_idx, P.hat, m.identity.time_known]
	var was_work := PcLogin.work
	PcLogin.work = 1
	pl.dry = true
	# --- the code
	var codes := {}
	var fits := true
	for i in range(300):
		var c := PcLogin.new_code()
		codes[c] = 1
		fits = fits and c.length() == 8 and PcLogin.clean(c) == c
	res["codes"] = fits and codes.size() == 300
	res["no_words_no_look_alikes"] = PcLogin.LETTERS.length() == 28 and not Array("AEIOUY01".split("")).any(func(x: String) -> bool: return PcLogin.LETTERS.contains(x))
	res["typed_any_way"] = PcLogin.clean(" k7mp-3xqh ") == "K7MP3XQH" and PcLogin.shown("K7MP3XQH") == "K7MP-3XQH" and PcLogin.clean("K7MP3XQH22") == "K7MP3XQH"
	var s1 := PcLogin.stretch("K7MP3XQH")
	res["same_code_same_key"] = s1 == PcLogin.stretch("K7MP3XQH") and s1 != PcLogin.stretch("K7MP3XQG") and s1.length() == 64
	res["playfab_never_gets_the_code"] = not PcLogin.slot(s1).contains(s1.left(20)) and not PcLogin.slot(s1).contains("K7MP") and PcLogin.slot(s1).length() <= 100
	PcLogin.work = was_work
	var t0 := Time.get_ticks_msec()
	PcLogin.stretch("K7MP3XQH")
	res["one_try_ms"] = Time.get_ticks_msec() - t0
	res["a_lot_of_work"] = PcLogin.work >= 256
	PcLogin.work = 1
	# --- three saves into one
	var cf := func(d: Dictionary) -> ConfigFile:
		var c := ConfigFile.new()
		for k in d:
			c.set_value(str(k).get_slice("/", 0), str(k).get_slice("/", 1), d[k])
		return c
	var a0: ConfigFile = cf.call({"player/name": "BOB", "shop/shrooms": 100, "shop/owned": PackedStringArray(["cap"]), "shop/hat": "cap", "settings/music": 0.5, "roles/ban": "", "shop/tag_progress": 3})
	var a1: ConfigFile = cf.call({"player/name": "BOB", "shop/shrooms": 130, "shop/owned": PackedStringArray(["cap", "bow"]), "shop/hat": "cap", "settings/music": 0.9, "roles/ban": "", "shop/tag_progress": 5, "gifts/pad": true})
	var a2: ConfigFile = cf.call({"player/name": "ROB", "shop/shrooms": 90, "shop/owned": PackedStringArray(["cap", "tuft"]), "shop/hat": "tuft", "settings/music": 0.1, "roles/ban": "B", "shop/tag_progress": 4, "death/cursed": true})
	var mg := OnlineSave.merge(a0, a1, a2)
	res["merge"] = [mg.get_value("player", "name"), mg.get_value("shop", "shrooms"), mg.get_value("shop", "owned"), mg.get_value("shop", "hat"), mg.get_value("settings", "music"), mg.get_value("roles", "ban"), mg.get_value("shop", "tag_progress"), mg.get_value("gifts", "pad", false), mg.get_value("death", "cursed", false)]
	res["nothing_lost"] = res["merge"] == ["ROB", 120, PackedStringArray(["cap", "tuft", "bow"]), "tuft", 0.9, "B", 5, true, true]
	res["the_same_either_way"] = int(OnlineSave.merge(a0, a2, a1).get_value("shop", "shrooms")) == 120 and OnlineSave.merge(a0, a2, a1).get_value("player", "name") == "ROB"
	var m2 := OnlineSave.merge(ConfigFile.new(), a1, a2)
	res["never_met"] = int(m2.get_value("shop", "shrooms")) == 130 and Array(m2.get_value("shop", "owned")).size() == 3 and m2.get_value("player", "name") == "ROB" and m2.get_value("settings", "music") == 0.9
	res["unchanged_here"] = OnlineSave.shared_of(OnlineSave.merge(a0, a0, a2)).encode_to_text() == OnlineSave.shared_of(a2).encode_to_text()
	res["settings_stay"] = not OnlineSave.shared_of(a1).has_section("settings") and OnlineSave.merge(a0, a0, a2).get_value("settings", "music") == 0.5
	# --- two devices: each with its own files and its own number
	on.test_run = true
	pf.fake = srv.answer
	m.identity.time_known = false
	m.identity.key_path = "user://plt_key.pem"
	var dev := {"q": {}, "pc": {}}
	var files := [OnlineSave.NOTES, OnlineSave.BOTH, "user://plt_profile.cfg", "user://plt_key.pem", OnlineSave.KEPT + "profile.cfg", OnlineSave.KEPT + "id_key.pem", OnlineSave.KEPT + "online.cfg"]
	var now_on := ["q"]
	# put this device's files away, and take the other one's out
	var go_to := func(d: String) -> void:
		var box := {}
		for f in files:
			if FileAccess.file_exists(f):
				box[f] = FileAccess.get_file_as_bytes(f)
				DirAccess.remove_absolute(f)
		dev[now_on[0]] = box
		now_on[0] = d
		DirAccess.make_dir_recursive_absolute(OnlineSave.KEPT)
		for f in dev[d]:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(dev[d][f])
		OnlineSave.test_headset = {"q": "9f3b5c7d1e2a4b60", "pc": "aaaabbbb12341234"}[d]
		pl.as_pc = 1 if d == "pc" else 0
	# the game starts on this device (like main._build, services)
	var start := func() -> void:
		on.closed = false
		on.sent_at = -INF
		on.look_at = 0.0
		m.profile_path = "user://plt_profile.cfg"
		m.identity.drop()
		pf.state = "off"
		pf.retry_at = 0.0
		on.hold = false
		on.problem = ""
		on.begin()
		await on.wait(3.0)
		on.take()
		if FileAccess.file_exists("user://plt_key.pem"):
			m.identity.setup(false)
		else:
			m.identity._use(Crypto.new().generate_rsa(1024))
			m.identity.key.save("user://plt_key.pem", false)
		m.profile = ConfigFile.new()
		P.pname = ""
		m.load_profile()
		if m.has_saved_name:
			await pf.sign_in()
	var clk := [5000.0]
	var run := func(secs: float) -> void:
		var till: float = clk[0] + secs
		while clk[0] < till:
			clk[0] += 0.5
			on.update(clk[0])
	var named := func(nm: String, sh: int, hats: Array) -> void:
		P.pname = nm
		P.shrooms = sh
		P.owned = PackedStringArray(hats)
		m.save_profile()
		m.profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
		m.save_shop()
	for f in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	# --- the Quest: a player with things, and a code
	go_to.call("q")
	await start.call()
	named.call("BOBBY", 123, ["cap", "bow"])
	await pf.sign_in()
	run.call(20.0)
	var qid: String = m.identity.id
	var acc: Dictionary = srv.accounts[qid]
	res["nothing_shared_without_a_pc"] = not on.both and not acc["data"].has("both") and acc["data"].has("save")
	res["tab_on_the_quest"] = pl.tab() == "PC LOGIN" and st.tabs().has("PC LOGIN") and not pl.waiting()
	if st.open:
		st.toggle()
	st.toggle()
	st.select_tab(st.built_tabs.find("PC LOGIN"))
	pl.press_page()
	var ms := Time.get_ticks_msec()
	while (pl.working or pl.state == "making") and Time.get_ticks_msec() - ms < 5000:
		await m.get_tree().process_frame
	var c1 := pl.code
	res["code_shown"] = pl.state == "code" and c1.length() == 8 and (pl.page["big"] as Label3D).text == PcLogin.shown(c1) and (pl.page["w1"] as Label3D).text.contains("NEVER") \
		and (pl.page["btn"] as Label3D).text == "NEW CODE" and pl.minutes_left() == 30
	var all := JSON.stringify(acc["data"])
	res["all_locked"] = acc["data"].has("login") and acc["data"].has("both") and not all.contains("BOBBY") and not all.contains("PRIVATE") and not all.contains(c1) and srv.slots(qid).size() == 1 and not str(srv.slots(qid)[0]).contains(c1)
	res["fits_playfab"] = srv.biggest <= 10000
	# a new code: the old one's number is gone
	var slot1: String = srv.slots(qid)[0]
	await pl.get_code()
	var c2 := pl.code
	res["new_code_old_one_off"] = c2 != c1 and c2.length() == 8 and srv.slots(qid).size() == 1 and srv.slots(qid)[0] != slot1 and pl.state == "code"
	st.toggle()
	# --- the PC: somebody already played here
	go_to.call("pc")
	pl.code = ""
	pl.state = ""
	on.both = false
	await start.call()
	named.call("PCGUY", 7, ["tuft"])
	m.profile.set_value("steamvr", "turn", 2)
	m.profile.set_value("p2", Announcement.KEY, true)
	m.profile.save(m.profile_path)
	await pf.sign_in()
	run.call(20.0)
	var pcid: String = m.identity.id
	res["another_player"] = pcid != qid and srv.accounts[pcid]["data"].has("save")
	res["tab_on_the_pc"] = pl.tab() == "LOG IN"
	pl.test_run = true
	res["asks_the_first_time"] = pl.waiting() and not m._may_begin()
	pl.test_run = false
	P.needs_spawn = false
	P.room_mode = false
	pl.force = true
	for i in range(8):
		now += 0.2
		pl.update(0.2, now)
	res["opens_by_itself"] = pl.open and pl.panel.visible and m.open_menus().any(func(x: Array) -> bool: return x[0] == pl.panel)
	# typed with a hand, and on the keyboard
	var xf: Transform3D = pl.panel.global_transform
	var hand := func(id: String) -> void:
		for z in [0.2, 0.01]:
			for k in pl.keys:
				if k["id"] == id:
					pl.fake_hands = [Vector3(0, -50, 0), xf * Vector3(k["at"].x, k["at"].y, z)]
			now += 0.2
			pl.update(0.2, now)
	hand.call("K")
	hand.call("7")
	hand.call("7")
	hand.call("DEL")
	res["typed_by_hand"] = pl.typed == "K7" and (pl.boxes[0] as Label3D).text == "K" and (pl.boxes[1] as Label3D).text == "7" and (pl.boxes[2] as Label3D).text == ""
	var ev := func(kc: Key, uni := 0) -> void:
		var ke := InputEventKey.new()
		ke.pressed = true
		ke.keycode = kc
		ke.unicode = uni
		m._input(ke)
	ev.call(KEY_M, 109)
	ev.call(KEY_A, 97)
	ev.call(KEY_KP_3, 51)
	res["typed_on_the_keyboard"] = pl.typed == "K7M3"
	for i in range(4):
		ev.call(KEY_BACKSPACE)
	pl.fake_hands = []
	# wrong, then right
	await pl.use_code("22222222" if c2 != "22222222" else "33333333")
	res["wrong_code"] = pl.state == "wrong" and pl.typed == "" and (pl.says as Label3D).text.contains("doesn't work") and m.identity.id == pcid and pl.opened_again == 0
	# the old one, and its number's still there: the new one works after that
	srv.slots(qid).push_front(slot1)
	await pl.use_code(c1)
	res["old_code_breaks_nothing"] = pl.state == "wrong" and acc["data"].has("login") and srv.slots(qid).size() == 2
	srv.slots(qid).erase(slot1)
	srv.offline = true
	await pl.use_code(c2)
	res["no_internet_says_so"] = pl.state == "offline"
	srv.offline = false
	pf.calls.clear()
	await pl.use_code(c2)
	res["in"] = pl.state == "in" and pl.who == "BOBBY" and pl.opened_again == 1 and on.closed and on.off()
	res["as_the_quests_account"] = pf.calls.filter(func(c: Array) -> bool: return str(c[0]).ends_with("UnlinkIOSDeviceID") or str(c[0]).ends_with("UpdateUserData")).all(func(c: Array) -> bool: return c[2] == "PC")
	res["used_up"] = srv.slots(qid).is_empty() and not acc["data"].has("login")
	# (what's still running doesn't write over it)
	m.profile.set_value("shop", "shrooms", 1)
	m.profile.save(m.profile_path)
	run.call(100.0)
	pl.close()
	await start.call()
	res["the_same_player"] = m.identity.id == qid and P.pname == "BOBBY" and P.shrooms == 123 and Array(P.owned).has("bow") and not m.tos_needed() and on.guest and on.both
	res["pc_settings_stay"] = int(m.profile.get_value("steamvr", "turn", 0)) == 2 and bool(m.profile.get_value("steamvr", "login_asked", false))
	pl.test_run = true
	res["asks_only_once"] = not pl.waiting()
	pl.test_run = false
	var qbox: String = acc["headset"]
	# --- plays on the PC: the Quest has it too; its own save isn't touched
	var own := str(acc["data"]["save0"])
	P.shrooms += 50
	P.owned.append("tuft")
	m.save_shop()
	run.call(70.0)
	res["pc_sends_it"] = on.shared() and on.both_rev == 2 and str(acc["data"]["save0"]) == own and acc["headset"] == qbox
	res["pc_board_line"] = on.line() == "your save is online"
	go_to.call("q")
	await start.call()
	res["quest_gets_it"] = P.shrooms == 173 and Array(P.owned).has("tuft") and not on.guest and m.identity.id == qid and on.both
	run.call(70.0)
	res["and_its_own_save_too"] = str(acc["data"]["save0"]) != own
	# --- both play without meeting: Shrooms add up, hats come together
	P.shrooms += 10
	m.save_shop()
	go_to.call("pc")
	await start.call()
	P.shrooms += 5
	P.owned.append("halo")
	m.save_shop()
	run.call(70.0)
	go_to.call("q")
	await start.call()
	var q1 := P.shrooms
	run.call(70.0)
	go_to.call("pc")
	await start.call()
	res["both_earned"] = [q1, P.shrooms]
	res["adds_up"] = q1 == 188 and P.shrooms == 188 and Array(P.owned).has("halo")
	# while it's running: the other one's news come in live
	run.call(70.0)
	go_to.call("q")
	await start.call()
	P.shrooms += 100
	P.pname = "BOBBYTWO"
	m.save_profile()
	m.save_shop()
	run.call(70.0)
	var both_now: Dictionary = OnlineSave.open_both(srv.kept(qid, OnlineSave._keys("both")), on.both_sec)
	dev["q"] = {}
	var qfiles := {}
	for f in files:
		if FileAccess.file_exists(f):
			qfiles[f] = FileAccess.get_file_as_bytes(f)
	# (an older game of the same device that was asleep: it still has the old ones)
	on.both_rev -= 1
	on.was = OnlineSave.shared_of(cf.call({"player/name": "BOBBY", "shop/shrooms": 188}))
	on.both_sum = ""
	P.pname = "BOBBY"
	P.shrooms = 190
	m.profile.set_value("player", "name", "BOBBY")
	m.save_shop()
	on.peek()
	on.both_look = 0.0
	run.call(70.0)
	res["live"] = [P.shrooms, P.pname, m.profile.get_value("shop", "shrooms"), m.profile.get_value("player", "name")]
	res["came_in_live"] = res["live"] == [290, "BOBBYTWO", 290, "BOBBYTWO"] and int(both_now["rev"]) < on.both_rev
	# --- somebody at the data, or an old one put back: nothing happens
	var good: Dictionary = (acc["data"] as Dictionary).duplicate(true)
	acc["data"]["both0"] = "AAAA" + str(acc["data"]["both0"]).substr(4)
	P.shrooms = 300
	m.save_shop()
	run.call(70.0)
	res["changed_ones_are_ignored"] = P.shrooms == 300 and int((OnlineSave.open_both(srv.kept(qid, OnlineSave._keys("both")), on.both_sec)["save"] as ConfigFile).get_value("shop", "shrooms")) == 300
	for k in good:
		acc["data"][k] = good[k]
	on.both_look = 0.0
	run.call(70.0)
	res["an_old_one_put_back"] = P.shrooms == 300
	# --- (build 121) the Quest's game is deleted in the DEATH world: gone there,
	# and on the PC when they meet (only what it earned since is left)
	m.profile.set_value("death", "cursed", true)
	m.save_shop()
	run.call(70.0)
	go_to.call("pc")
	await start.call()
	res["same_account_same_death"] = DeathDream.is_cursed(m.profile) and P.shrooms == 300
	P.shrooms += 4
	m.save_shop()
	go_to.call("q")
	for f in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	await start.call()
	res["gone_on_the_quest"] = on.wiped and not m.has_saved_name and P.shrooms == 0 and P.owned.is_empty() and m.identity.id == qid and not DeathDream.is_cursed(m.profile)
	named.call("BOBBYNEW", 0, [])
	await pf.sign_in()
	run.call(70.0)
	go_to.call("pc")
	await start.call()
	res["gone_on_the_pc"] = [P.pname, P.shrooms, P.owned, "in DEATH" if DeathDream.is_cursed(m.profile) else "out"]
	res["gone_there_too"] = res["gone_on_the_pc"] == ["BOBBYNEW", 4, PackedStringArray(), "out"] and on.guest and int(m.profile.get_value("steamvr", "turn", 0)) == 2
	run.call(70.0)
	go_to.call("q")
	await start.call()
	res["and_doesnt_come_back_from_it"] = P.pname == "BOBBYNEW" and P.shrooms == 4 and not DeathDream.is_cursed(m.profile)
	run.call(70.0)
	# --- a code that's over, and one that's used: the Quest says so
	await pl.get_code()
	var c3 := pl.code
	srv.slots(qid).clear()
	acc["data"].erase("login")
	pl.look_at = 0.0
	pl.update(0.1, now + 100.0)
	for i in range(5):
		await m.get_tree().process_frame
	res["quest_sees_its_used"] = pl.state == "used" and pl.code == ""
	await pl.get_code()
	pl.over_at = 0
	pl.update(0.1, now + 200.0)
	pl.update(0.1, now + 200.1)
	for i in range(5):
		await m.get_tree().process_frame
	res["over"] = pl.state == "over" and pl.code == "" and srv.slots(qid).is_empty() and not acc["data"].has("login")
	await pl.get_code()
	var c4 := pl.code
	var locked = JSON.parse_string(acc["data"]["login"])
	var sec4 := PcLogin.stretch(c4)
	var inside = JSON.parse_string(OnlineSave.unlock(locked["d"], sec4))
	inside["at"] = int(inside["at"]) - 3600
	locked["d"] = OnlineSave.lock(JSON.stringify(inside), sec4)
	acc["data"]["login"] = JSON.stringify(locked)
	go_to.call("pc")
	pl.code = ""
	await start.call()
	on.guest = false
	m.identity.time_known = true
	await pl.use_code(c4)
	res["too_old"] = pl.state == "old" and srv.slots(qid).is_empty()
	on.guest = true
	m.identity.time_known = false
	# --- LOG OUT: it asks if you're sure; what you did goes up; the one from
	# before is back
	pl.state = ""
	P.shrooms = 333
	m.save_shop()
	if st.open:
		st.toggle()
	st.toggle()
	st.select_tab(st.built_tabs.find("LOG IN"))
	res["says_who"] = (pl.page["big"] as Label3D).text == P.pname and (pl.page["btn"] as Label3D).text == "LOG OUT"
	pl.press_page()
	var sure := (pl.page["btn"] as Label3D).text
	res["sure_first"] = sure == "SURE?" and on.guest and not on.closed
	pl.press_page()
	ms = Time.get_ticks_msec()
	while pl.working and Time.get_ticks_msec() - ms < 5000:
		await m.get_tree().process_frame
	res["out"] = pl.state == "out" and pl.opened_again == 2 and on.closed
	res["went_up_first"] = int((OnlineSave.open_both(srv.kept(qid, OnlineSave._keys("both")), on.both_sec)["save"] as ConfigFile).get_value("shop", "shrooms")) == 333
	if st.open:
		st.toggle()
	await start.call()
	res["the_one_from_before"] = m.identity.id == pcid and P.pname == "PCGUY" and P.shrooms == 7 and not on.guest and not on.both and int(m.profile.get_value("steamvr", "turn", 0)) == 2
	# a banned account
	srv.banned = qid
	srv.slots(qid).append(PcLogin.slot(PcLogin.stretch("BBBBBBBB")))
	await pl.use_code("BBBBBBBB")
	res["banned"] = pl.state == "banned"
	# --- the PC game for everyone doesn't listen to the test switches
	res["no_test_switches"] = Array(Args.only_ours(PackedStringArray(["--real", "--selftest", "--owner-exe", "--gpu=RTX", "--view=x", "--was-vr", "--brokers=x"]))) == ["--real", "--was-vr"]
	# (tidy up)
	for f in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	OnlineSave.test_headset = ""
	PcLogin.work = was_work
	on.test_run = false
	on.closed = false
	on.both = false
	on.guest = false
	on.both_sec = ""
	on.was = ConfigFile.new()
	on.both_rev = 0
	pf.fake = Callable()
	pf.calls.clear()
	pl.as_pc = -1
	pl.dry = false
	pl.opened_again = 0
	pl.close()
	pl.state = ""
	pl.code = ""
	m.profile_path = old[0]
	m.profile = old[1]
	m.identity.key_path = old[2]
	m.identity.id = old[3]
	m.identity.key = old[4]
	m.identity.pub_pem = old[5]
	m.identity.raw = old[9]
	m.identity.time_known = old[14]
	m.identity.ready = true
	P.pname = old[6]
	pf.state = old[7]
	m.has_saved_name = old[8]
	P.shrooms = old[10]
	P.owned = old[11]
	P.set_color(old[12])
	P.set_hat(old[13])
	return res


## (build 119) The PC login with the real PlayFab: one test account of our own
## (named CLAUDE; the owner said to make one), always the same: its stamp is in
## the file --testkey= says, not in here. A pretend Quest and a pretend PC.
##   -- --selftest --only=pcloginlive --testkey=/somewhere/claude.pem
func _pclogin_live() -> Dictionary:
	var res := {}
	var key := ""
	for a in m.args:
		if a.begins_with("--testkey="):
			key = a.substr(10)
	if key == "":
		return {"needs_testkey": false}
	var k := CryptoKey.new()
	res["account_was_there"] = "yes" if FileAccess.file_exists(key) else "no, made now"
	if not FileAccess.file_exists(key):
		k = Crypto.new().generate_rsa(2048)
		k.save(key, false)
	elif k.load(key, false) != OK:
		return {"testkey_reads": false}
	var on: OnlineSave = m.online
	var pf: PlayFab = m.playfab
	var pl: PcLogin = m.pclogin
	var number := k.save_to_string(true).sha256_text()
	pl.dry = true
	on.test_run = true
	m.identity.key_path = "user://pll_key.pem"
	var files := [OnlineSave.NOTES, OnlineSave.BOTH, "user://pll_profile.cfg", "user://pll_key.pem"]
	var dev := {"q": {}, "pc": {}}
	var now_on := ["q"]
	var clk := [5000.0]
	for f in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var go_to := func(d: String) -> void:
		var box := {}
		for f in files:
			if FileAccess.file_exists(f):
				box[f] = FileAccess.get_file_as_bytes(f)
				DirAccess.remove_absolute(f)
		dev[now_on[0]] = box
		now_on[0] = d
		for f in dev[d]:
			FileAccess.open(f, FileAccess.WRITE).store_buffer(dev[d][f])
		OnlineSave.test_headset = number.left(16) if d == "q" else number.right(16)
		pl.as_pc = 1 if d == "pc" else 0
		pl.code = ""
		pl.state = ""
	# done with PlayFab (nothing going on for a few frames)?
	var calm := func() -> void:
		var t0 := Time.get_ticks_msec()
		var quiet := 0
		while quiet < 4 and Time.get_ticks_msec() - t0 < 30000:
			await m.get_tree().process_frame
			quiet = 0 if pf.busy or pl.working else quiet + 1
	var start := func() -> void:
		on.closed = false
		on.hold = false
		on.problem = ""
		m.profile_path = "user://pll_profile.cfg"
		m.identity.drop()
		pf.state = "off"
		pf.ticket = ""
		on.begin()
		await on.wait(15.0)
		on.take()
		if FileAccess.file_exists("user://pll_key.pem"):
			m.identity.setup(false)
		else:
			m.identity._use(Crypto.new().generate_rsa(1024))
		m.profile = ConfigFile.new()
		P.pname = ""
		m.load_profile()
		if m.has_saved_name:
			await pf.sign_in()
	# what's new goes up, like after a minute of playing
	var up := func() -> void:
		clk[0] += 400.0
		on.look_at = 0.0
		on.sent_at = -INF
		on.update(clk[0])
		await calm.call()
	# --- the Quest
	OnlineSave.test_headset = number.left(16)
	pl.as_pc = 0
	k.save("user://pll_key.pem", false)
	await start.call()
	if not m.has_saved_name:
		P.pname = "CLAUDE"
		P.shrooms = 100
		P.owned = PackedStringArray(["cap"])
		m.save_profile()
		m.profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
		m.save_shop()
		await pf.sign_in()
	res["signed_in"] = pf.state == "in" and pf.ticket != ""
	res["problem"] = pf.problem
	if pf.state != "in":
		return res
	if pf.name_sent != "CLAUDE":
		pf.send_name()
		await calm.call()
	res["name"] = pf.name_sent
	await up.call()
	res["quests_own_save"] = on.sent != "" and on.problem == ""
	res["save_problem"] = on.problem
	var id: String = m.identity.id
	var had := P.shrooms
	res["shrooms_before"] = had
	var t1 := Time.get_ticks_msec()
	await pl.get_code()
	res["code"] = pl.state == "code" and pl.code.length() == 8
	res["code_ms"] = Time.get_ticks_msec() - t1
	var c := pl.code
	if "--justcode" in m.args:
		# (to type it into the finished PC game by hand)
		print("CODE ", c)
		return res
	var old := c
	# a new one: the first one's off
	await pl.get_code()
	c = pl.code
	res["new_code"] = pl.state == "code" and c != old
	# --- the PC: nobody's played there
	go_to.call("pc")
	await start.call()
	res["nobody_there"] = not m.has_saved_name
	await pl.use_code(old)
	res["old_code_is_off"] = pl.state == "wrong"
	t1 = Time.get_ticks_msec()
	await pl.use_code(c)
	res["in"] = pl.state == "in" and pl.who == "CLAUDE"
	res["pc_says"] = pl.state
	res["in_ms"] = Time.get_ticks_msec() - t1
	await start.call()
	res["the_same_player"] = m.identity.id == id and P.pname == "CLAUDE" and P.shrooms == had and on.guest and pf.state == "in"
	P.shrooms += 5
	m.save_shop()
	await up.call()
	res["pc_sends_it"] = on.shared() and on.problem == ""
	# once more with the same code, as another PC
	on.guest = false
	pl.state = ""
	await pl.use_code(c)
	res["works_only_once"] = pl.state == "wrong"
	on.guest = true
	# --- back on the Quest (its game was closed meanwhile)
	go_to.call("q")
	await start.call()
	res["quest_gets_it"] = P.shrooms == had + 5 and m.identity.id == id and not on.guest
	res["still_this_headsets"] = pf.headset_known == OnlineSave.box(OnlineSave.secret())
	# both earned something without meeting
	P.shrooms += 10
	m.save_shop()
	go_to.call("pc")
	await start.call()
	P.shrooms += 1
	m.save_shop()
	await up.call()
	go_to.call("q")
	await start.call()
	await up.call()
	res["adds_up"] = P.shrooms == had + 16
	# the Quest's game deleted and installed again: everything's back
	dev["q"] = {}
	for f in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	await start.call()
	res["installed_again"] = m.identity.id == id and P.shrooms == had + 16 and P.pname == "CLAUDE"
	# a code that's over is taken off again
	await pl.get_code()
	c = pl.code
	pl.over_at = 0
	pl.update(0.1, clk[0])
	pl.update(0.1, clk[0] + 0.1)
	await calm.call()
	res["over"] = pl.state == "over" and pl.old_over_at == -1 and pf.pc_slot == ""
	# --- LOG OUT on the PC
	go_to.call("pc")
	await start.call()
	pl.state = ""
	await pl.use_code(c)
	res["an_over_one_is_off"] = pl.state == "wrong"
	P.shrooms += 2
	m.save_shop()
	await pl.log_out()
	res["out"] = pl.state == "out" and not FileAccess.file_exists("user://pll_key.pem")
	go_to.call("q")
	await start.call()
	res["went_up_first"] = P.shrooms == had + 18
	await up.call()
	# --- (build 121) caught: in the DEATH world; the Quest's game is deleted
	# there and installed again
	m.profile.set_value("death", "cursed", true)
	m.profile.save(m.profile_path)
	await up.call()
	res["death_is_up"] = on.sent != "" and on.problem == ""
	var clear := func() -> void:
		dev["q"] = {}
		for f in files:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
	clear.call()
	await start.call()
	res["deleted_there_its_gone"] = on.wiped and not m.has_saved_name and P.shrooms == 0 and m.identity.id == id and not DeathDream.is_cursed(m.profile)
	await start.call()
	res["still_gone"] = not m.has_saved_name and P.shrooms == 0 and m.identity.id == id and not DeathDream.is_cursed(m.profile)
	# a new save, which comes back like always
	P.pname = "CLAUDE"
	P.shrooms = 3
	P.owned = PackedStringArray(["bow"])
	m.save_profile()
	m.profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
	m.save_shop()
	await pf.sign_in()
	await up.call()
	clear.call()
	await start.call()
	res["a_new_one_comes_back"] = not on.wiped and P.pname == "CLAUDE" and P.shrooms == 3 and Array(P.owned) == ["bow"] and m.identity.id == id and not DeathDream.is_cursed(m.profile)
	res["after_all"] = [P.pname, P.shrooms, P.owned]
	clear.call()
	OnlineSave.test_headset = ""
	return res


## PlayFab for real (through this computer's proxy, if it has one): signs in
## and puts a test name on the account, then reads it back from PlayFab.
## Makes (or reuses) one test player on the title.   -- --selftest --only=pflive
## (P2) What the loading screen loads: the three services, the
## FATAL_ERR_SCREEN when one fails (TRY AGAIN, PLAY OFFLINE), the announcement
## you see once, and the old save that's deleted.
func _services_check() -> Dictionary:
	var res := {}
	var sv: Services = m.services
	var fa: FatalScreen = m.fatal
	var an: Announcement = m.announcement
	var on: OnlineSave = m.online
	var pf: PlayFab = m.playfab
	var srv := FakePlayFab.new()
	var was := [m.profile_path, m.profile, m.identity.key_path, m.identity.id, P.pname, pf.state, m.has_saved_name, m.net.fake_online, m.identity.key, m.identity.pub_pem]
	var worker := {"up": true, "asked": 0}
	res["off_in_tests_and_pictures"] = sv.ORDER.all(func(k: String) -> bool: return not sv.uses(k)) and sv.failed().is_empty()
	OnlineSave.test_headset = "5e5e7a7a1b1b9c9c"
	on.test_run = true
	sv.test_run = true
	sv.limit = 1.2
	m.profile_path = "user://svt_profile.cfg"
	m.identity.key_path = "user://svt_key.pem"
	pf.fake = func(url: String, body: Dictionary) -> Dictionary:
		if url.ends_with("/candy"):
			worker["asked"] += 1
			return srv.ok() if false else ({"net": true, "code": 200, "json": {"top": [{"name": "ANNA", "value": 9}]}} if worker["up"] else {"net": true, "code": 500, "json": {"problem": "Worker asleep"}})
		var r := srv.answer(url, body)
		if url.ends_with("LoginWithCustomID") and r.get("code", 0) == 200:
			r["json"]["data"]["InfoResultPayload"]["TitleData"] = {"worker_url": "https://w.example"}
		return r
	var clean := func() -> void:
		for f in ["user://svt_profile.cfg", "user://svt_key.pem", OnlineSave.NOTES, OnlineSave.BACK]:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(f)
		pf.state = "off"
		pf.lb_state = ""
		pf.worker = ""
		pf.busy = false
	# --- all three answer
	clean.call()
	m.profile = ConfigFile.new()
	m.profile.set_value("player", "name", "BOBBY")
	m.profile.save(m.profile_path)
	Crypto.new().generate_rsa(1024).save("user://svt_key.pem", false)
	P.pname = "BOBBY"
	m.has_saved_name = true
	m.net.fake_online = true
	on.begin()
	await on.wait(1.0)
	await sv.run()
	res["all_three_load"] = sv.state == {"mp": "ok", "pf": "ok", "lb": "ok"} and sv.failed().is_empty() and pf.state == "in" and worker["asked"] == 1 and pf.leaderboard.size() == 1
	# --- a new player has no account yet: that's no failure
	clean.call()
	m.has_saved_name = false
	on.begin()
	await on.wait(1.0)
	await sv.run()
	res["new_players_get_in"] = sv.state == {"mp": "ok", "pf": "ok", "lb": "later"}
	m.has_saved_name = true
	# --- each one alone
	m.net.fake_online = false
	clean.call()
	on.begin()
	await on.wait(1.0)
	await sv.run()
	res["multiplayer_fails"] = sv.failed() == ["mp"] and sv.why["mp"].contains("no answer")
	m.net.fake_online = true
	worker["up"] = false
	clean.call()
	on.begin()
	await on.wait(1.0)
	await sv.run()
	res["leaderboard_fails"] = sv.failed() == ["lb"] and sv.why["lb"].contains("Worker asleep")
	worker["up"] = true
	srv.offline = true
	clean.call()
	on.begin()
	await on.wait(0.5)
	await sv.run()
	res["playfab_fails"] = sv.failed() == ["pf", "lb"] and sv.why["pf"].contains("no internet")
	# --- the screen: nothing gets you out but its two buttons
	var fresh_save := FileAccess.file_exists(OnlineSave.NOTES)
	fa.fake_hands = [Vector3(0, -50, 0), Vector3(0, -50, 0)]
	fa.enter()
	var t := [fa.clock]
	var step := func(n: int) -> void:
		for i in range(n):
			t[0] += 0.1
			fa.update(0.1, t[0])
	step.call(12)
	res["the_screen_opens"] = fa.inside and fa.room.visible and P.room_mode and P.head.distance_to(FatalScreen.ROOM + FatalScreen.STAND) < 0.6 and fa.lines.text.contains("PLAYFAB") and fa.lines.text.contains("LEADERBOARD SERVICE") and not fa.lines.text.contains("MULTIPLAYER")
	res["nothing_else_begins"] = not m._may_begin()
	var reach: Array = FatalScreen.BUTTONS.keys().map(func(k: String) -> float: return snappedf(((FatalScreen.BUTTONS[k][0] as Vector3) - FatalScreen.STAND).length(), 0.01))
	res["in_reach"] = reach.all(func(d: float) -> bool: return d < 0.75)
	var poke := func(id: String) -> void:
		fa.fake_hands[1] = FatalScreen.ROOM + (FatalScreen.BUTTONS[id][0] as Vector3) + Vector3(0, 0, 0.03)
		step.call(1)
		fa.fake_hands[1] = Vector3(0, -50, 0)
		step.call(1)
	sv.limit = 0.4
	poke.call("again")
	res["gray_while_it_tries"] = fa.trying and fa.lines.text == "Trying again..."
	var t0 := Time.get_ticks_msec()
	while fa.trying and Time.get_ticks_msec() - t0 < 30000:
		await m.get_tree().process_frame
	res["still_broken_still_here"] = fa.inside and not fa.trying and fa.lines.text.contains("PLAYFAB")
	# --- and now it works
	srv.offline = false
	step.call(12)
	sv.limit = 1.5
	poke.call("again")
	t0 = Time.get_ticks_msec()
	while fa.trying and Time.get_ticks_msec() - t0 < 30000:
		await m.get_tree().process_frame
	res["try_again_gets_you_in"] = not fa.inside and not P.room_mode and P.needs_spawn and sv.failed().is_empty()
	sv.state["pf"] = "fail"
	fa.enter()
	step.call(12)
	poke.call("offline")
	res["play_offline_gets_you_in"] = not fa.inside and P.needs_spawn
	P.needs_spawn = false
	# --- the announcement: once
	m.profile = ConfigFile.new()
	an.fake_hands = [Vector3(0, -50, 0), Vector3(0, -50, 0)]
	var at := [an.clock]
	var astep := func(n: int) -> void:
		for i in range(n):
			at[0] += 0.1
			an.update(0.1, at[0])
	_reset(m.level.spawn)
	P.needs_spawn = false
	astep.call(12)
	var words := an.board.find_children("*", "Label3D", true, false).map(func(l) -> String: return l.text) if an.board else []
	res["announcement_opens"] = an.open and an.board.visible and an.waiting() and not m._may_begin() and words.has("OK") and words.any(func(w: String) -> bool: return w.contains("save has been reset") and w.contains("APK key"))
	res["white"] = an.board.get_children().any(func(c: Node) -> bool: return c is MeshInstance3D and ((c as MeshInstance3D).material_override as StandardMaterial3D).albedo_color == Color.WHITE)
	an.fake_hands[0] = an.ok_key.global_position
	astep.call(1)
	res["ok_closes_it"] = not an.open and not an.board.visible and bool(m.profile.get_value("p2", "told", false)) and m._may_begin()
	an.fake_hands[0] = Vector3(0, -50, 0)
	astep.call(20)
	res["only_once"] = not an.open and not an.waiting()
	# --- the old save: gone at the first start, and only then
	for f in Patch2.OLD:
		var w := FileAccess.open(f, FileAccess.WRITE)
		w.store_string("old")
		w.close()
	DirAccess.remove_absolute(Patch2.MARK)
	var gone := Patch2.start_over()
	res["old_save_deleted"] = gone and Patch2.OLD.all(func(f: String) -> bool: return not FileAccess.file_exists(f))
	var w2 := FileAccess.open(Patch2.OLD[0], FileAccess.WRITE)
	w2.store_string("new")
	w2.close()
	res["only_the_first_time"] = not Patch2.start_over() and FileAccess.file_exists(Patch2.OLD[0])
	var kk := Crypto.new().generate_rsa(1024)
	kk.save(Patch2.KEY, false)
	DirAccess.remove_absolute(Patch2.MARK)
	var keep_owner: String = Roles.test_owner_id
	Roles.test_owner_id = Identity.id_of(kk.save_to_string(true))
	Patch2.start_over()
	res["owners_keep_their_id"] = FileAccess.file_exists(Patch2.KEY) and not FileAccess.file_exists(Patch2.OLD[0])
	Roles.test_owner_id = keep_owner
	DirAccess.remove_absolute(Patch2.KEY)
	res["version"] = UpdateLock.VERSION == "P2-V1.0" and ProjectSettings.get_setting("application/config/version") == UpdateLock.VERSION
	# (tidy up)
	clean.call()
	OnlineSave.test_headset = ""
	on.test_run = false
	sv.test_run = false
	sv.limit = Services.LIMIT
	for k in sv.ORDER:
		sv.state[k] = "off"
	pf.fake = Callable()
	fa.fake_hands = []
	an.fake_hands = []
	m.profile_path = was[0]
	m.profile = was[1]
	m.identity.key_path = was[2]
	m.identity.id = was[3]
	m.identity.raw = Identity.raw_id(was[9]) if str(was[9]) != "" else str(was[3])
	P.pname = was[4]
	pf.state = was[5]
	m.has_saved_name = was[6]
	m.net.fake_online = was[7]
	m.identity.key = was[8]
	m.identity.pub_pem = was[9]
	m.identity.ready = true
	return res


## (P2) Gibberish names: the game says the same as the tool that made its lists
## did; the keyboard goes gray, nothing works, and then it's fine or it isn't.
func _names_check() -> Dictionary:
	var res := {}
	var w: Wardrobe = m.wardrobe
	NameCheck.ready()
	NameCheck.lists = {}
	var t0 := Time.get_ticks_msec()
	NameCheck.read_ahead()
	res["reads_in_the_background"] = NameCheck.task >= 0
	res["four_lists"] = NameCheck.ready() and NameCheck.lists.keys() == NameCheck.LANGS and NameCheck.LANGS.all(func(l: String) -> bool: return NameCheck.lists[l]["all"].size() == 150000 and NameCheck.lists[l]["common"].size() > 9000)
	res["read_ms"] = Time.get_ticks_msec() - t0
	res["a_txt_for_each_language"] = NameCheck.LANGS.all(func(l: String) -> bool: return FileAccess.file_exists(NameCheck.DIR + "names_%s.txt" % l))
	var said := {}
	for n in ["uagsiscsjg", "asdfghjk", "qwertyui", "HJKDFSGH", "aaaaaaaa", "fjdksla"]:
		said[n] = NameCheck.gibberish(n)
	res["gibberish"] = said.values().all(func(b: bool) -> bool: return b)
	var fine := {}
	for n in ["NameGa", "namo", "spiritB", "EntityVR", "PICKLES", "FIN", "BOBBY", "P1CKL3S", "Zorvex", "JMANCURLY", "SAKURA", "DMITRI", "ALEJANDRO", "MOONFOX", "XQZ", "12345678", "TESTFUZZ", "TAKAHASHI"]:
		fine[n] = not NameCheck.gibberish(n)
	res["fine"] = fine
	# the same as the tool says (quest/tools: not in the APK)
	var some = JSON.parse_string(FileAccess.get_file_as_string("res://tools/names_try.json"))
	var off := []
	t0 = Time.get_ticks_usec()
	for n in some:
		if NameCheck.gibberish(n) != bool(some[n]):
			off.append(n)
	res["ms_each"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0 / (some as Dictionary).size(), 0.01)
	res["same_as_the_tool"] = (some as Dictionary).size() > 200 and off.is_empty()
	res["not_the_same"] = off
	# (they're only there while a name keyboard's open)
	NameCheck.forget()
	res["forgotten_after"] = NameCheck.lists.is_empty() and NameCheck.task < 0
	# --- the wardrobe's keyboard
	var was := [m.profile_path, P.pname]
	m.profile_path = "user://selftest_names.cfg"
	P.pname = "OLDNAME"
	w.enter(false)
	_tap_key(w, "NAME")
	w.typed = "UAGSISCSJG"
	res["read_when_it_opens"] = NameCheck.task >= 0 or not NameCheck.lists.is_empty()
	NameCheck.ready()
	var gray := func(want: bool) -> bool: return w.keys.filter(func(k: Dictionary) -> bool: return k["view"] == "name").all(func(k: Dictionary) -> bool: return ((k["mat"] as ShaderMaterial).get_shader_parameter("tint") == NameCheck.GRAY) == want)
	var before: bool = gray.call(false)
	w._press(w.find_key("ENTER"), now, null)
	res["gray_and_give_me_a_second"] = before and gray.call(true) and w.wait_plate.visible and (w.wait_plate.get_child(0) as Label3D).text == "Give me a second..."
	now += 0.5
	w.update(DT, now)
	w._press(w.find_key("A"), now, null)
	res["nothing_works"] = w.typed == "UAGSISCSJG" and w.looking >= 0.0
	now += 0.6
	w.update(DT, now)
	res["says_no"] = w.looking < 0.0 and gray.call(false) and not w.wait_plate.visible and w.no_plate.visible and (w.no_plate.get_child(0) as Label3D).text == "cannot put gibberish in name" and P.pname == "OLDNAME" and w.view == "name"
	now += 1.0
	w._press(w.find_key("DEL"), now, null)
	res["another_try"] = w.typed == "UAGSISCSJ" and not w.no_plate.visible
	# (build 108) a bad word: its own sign (the letters are moved by 13 here)
	var plain := func(q: String) -> String: return NameCheck._by_13(q.to_lower()).to_upper()
	w.typed = plain.call("FHCREOVGPU")
	NameCheck.ready()
	now += 1.0
	w._press(w.find_key("ENTER"), now, null)
	now += 1.1
	w.update(DT, now)
	res["bad_word_its_own_sign"] = w.no_plate.visible and (w.no_plate.get_child(0) as Label3D).text == "cannot put bad words in name" and P.pname != w.typed
	NameCheck.read_ahead()
	NameCheck.ready()
	res["bad_words_refused"] = ["shpx", "s h p x", "SHHHPXRE", "fu1g", "4FFUBYR", "OVTQ1PX", "zl nff", "avttn", "CHFFL99", "chgn", "oylng", "xhfb"].all(
		func(q: String) -> bool: return NameCheck.rude(plain.call(q)))
	res["good_names_still_fine"] = ["GRASSHOPPER", "PEACOCK", "DICKENS", "MISS HITCH", "ASSASSIN", "SHIITAKE", "SHROOMIE", "NAMEGA", "MOSSY", "PICKLES",
		"FIN", "SPIRITB", "SCRAMBLE", "BASSBOY", "KAKASHI", "HELLO KITTY", "GAMER99", "Zorvex"].all(func(q: String) -> bool: return not NameCheck.rude(q))
	var t1 := Time.get_ticks_msec()
	NameCheck.rude("WXYZABCDEFGH")
	res["quick_enough"] = Time.get_ticks_msec() - t1 < 60
	w.typed = "SAKURA"
	now += 1.0
	w._press(w.find_key("ENTER"), now, null)
	now += 1.1
	w.update(DT, now)
	res["a_good_one_is_yours"] = P.pname == "SAKURA" and w.view == "menu" and NameCheck.lists.is_empty()
	w.exit_room()
	# --- the tutorial's
	var tu: Tutorial = m.tutorial
	var had: bool = m.has_saved_name
	m.has_saved_name = false
	tu.start()
	tu.update(DT, now)
	tu.typed = "HJKDFSGH"
	NameCheck.ready()
	tu.press("ENTER")
	var g1: bool = tu.looking >= 0.0 and tu.wait_plate.visible and (tu.buttons["K:A"]["mat"] as ShaderMaterial).get_shader_parameter("color") == NameCheck.GRAY
	tu.press("DEL")
	var g2: bool = tu.typed == "HJKDFSGH"
	now += 1.1
	tu.update(DT, now)
	var g3: bool = tu.no_label.visible and tu.no_label.text == NameCheck.NO_TEXT and P.pname == "SAKURA" and not tu.wait_plate.visible
	tu.press("DEL")
	res["tutorial_too"] = g1 and g2 and g3 and not tu.no_label.visible and tu.typed == "HJKDFSG"
	tu.typed = plain.call("FHCREOVGPU")
	NameCheck.ready()
	now += 1.0
	tu.press("ENTER")
	now += 1.1
	tu.update(DT, now)
	res["tutorial_bad_word_too"] = tu.no_label.visible and tu.no_label.text == NameCheck.RUDE_TEXT and P.pname == "SAKURA"
	tu.typed = "DMITRI"
	now += 1.0
	tu.press("ENTER")
	now += 1.1
	tu.update(DT, now)
	res["tutorial_takes_a_good_one"] = P.pname == "DMITRI" and m.has_saved_name
	tu.skip()
	m.has_saved_name = had
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = was[0]
	P.pname = was[1]
	return res


## (P2) English, Spanish, Russian, Japanese: every text is there in each, our
## fonts have its letters, texts with names and numbers in them, nothing wider
## than its button, and back in English everything's as it was.
func _langs_check() -> Dictionary:
	var res := {}
	var was := Lang.now
	Lang.set_to("en")
	var all_labels: Array = m.get_tree().root.find_children("*", "Label3D", true, false)
	var sizes := all_labels.map(func(l: Label3D) -> float: return l.pixel_size)
	res["english_as_it_is"] = Lang.t("YOU'RE IT!") == "YOU'RE IT!" and Lang.labels.is_empty()
	res["starts_in_yours"] = Lang.own() in Lang.LANGS
	var keys: Array = []
	var say := {
		"es": {"YOU'RE IT!": "¡TÚ LA TRAES!", "TAG tagged BOSS": "TAG tocó a BOSS", "NEED 2 MORE PLAYERS": "FALTAN 2 JUGADORES", "+5 Shrooms · you survived the lava!": "+5 hongos · ¡sobreviviste a la lava!",
			"PIP's room  ·  LAVA RISE (playing)  ·  5/8  ·  FULL": "Sala de PIP  ·  SUBE LA LAVA (jugando)  ·  5/8  ·  LLENA", "2d 5m": "2d 5min", "Dec 28, 2026": "28 dic 2026", "LOADING..": "CARGANDO.."},
		"ru": {"YOU'RE IT!": "ТЫ ВОДИШЬ!", "PIP spored MOSS (3 left)": "PIP: споры у MOSS (осталось 3)", "SPORED! -3 orbs": "СПОРЫ! -3 орбов", "You got the CHRISTMAS HAT!": "Получено: НОВОГОДНЯЯ ШАПКА!",
			"Hosting PIP's room  ·  2/8  ·  CODE AB12  ·  ping 40 ms": "Твоя: Комната PIP  ·  2/8  ·  КОД AB12  ·  пинг 40 мс", "PLAYFAB didn't load\nWhy: no answer after 15 seconds": "PLAYFAB: не загрузилось\nПочему: нет ответа 15 секунд"},
		"ja": {"YOU'RE IT!": "きみが おに!", "You have 12 Shrooms": "キノコ 12こ", "1ST PLACE!": "1い!", "KICKABLE: ON": "キック: オン", "GAME OVER": "ゲームオーバー", "ZUZU is IT now": "ZUZUが おにに なった", "12.5s IT · fell": "おに 12.5びょう · おちた"}}
	for l in ["es", "ru", "ja"]:
		var q := {}
		Lang.set_to(l)
		q["all_texts"] = Lang.exact.size() + Lang.patterns.values().map(func(a: Array) -> int: return a.size()).reduce(func(a: int, b: int) -> int: return a + b, 0)
		if keys.is_empty():
			keys = Lang.exact.keys()
		q["same_ones_as_the_others"] = Lang.exact.keys() == keys and int(q["all_texts"]) > 600
		var bad := []
		for f in ["regular", "semibold", "bold"]:
			for to in Lang.exact.values():
				for c in str(to):
					if c != "\n" and not c in bad and not m.fonts[f].has_char(c.unicode_at(0)):
						bad.append(c)
		q["letters_we_dont_have"] = bad
		q["fonts_have_every_letter"] = bad.is_empty()
		var wrong := {}
		for s in say[l]:
			if Lang.t(s) != say[l][s]:
				wrong[s] = Lang.t(s)
		q["names_and_numbers"] = wrong.is_empty()
		if not wrong.is_empty():
			q["wrong"] = wrong
		# Godot swaps what the labels show, names stay
		q["godot_asks_us"] = str(TranslationServer.translate("START")) == Lang.t("START") and Lang.t("START") != "START" and P.name_tag.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED
		# nothing's wider than there's room for it
		m.ui._draw_labels()
		m.server_board.refresh()
		m.wardrobe._show_view("menu")
		Lang.step()
		var wider := []
		var seen := 0
		for lb in Lang.labels:
			if not is_instance_valid(lb) or lb.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED or Lang.t(lb.text) == lb.text or lb.autowrap_mode != TextServer.AUTOWRAP_OFF:
				continue
			seen += 1
			var f: Font = lb.font
			var is_w := f.get_multiline_string_size(Lang.t(lb.text), lb.horizontal_alignment, -1, lb.font_size).x * lb.pixel_size
			var i := Lang.labels.find(lb)
			var most := maxf(f.get_multiline_string_size(lb.text, lb.horizontal_alignment, -1, lb.font_size).x * Lang.base[i] * Lang.LOOSE, float(lb.get_meta("room", 0.0)))
			if is_w > most * 1.01:
				wider.append([lb.text, is_w, most])
		q["labels_seen"] = seen
		q["nothing_too_wide"] = wider.is_empty() and seen > 60
		if not wider.is_empty():
			q["wider"] = wider.slice(0, 5)
		res[l] = q
	# --- LANGUAGE in SETTINGS: touch Español
	Lang.set_to("en")
	var st: Settings = m.settings
	var had: String = m.profile_path
	m.profile_path = "user://selftest_lang.cfg"
	if not st.open:
		st.toggle()
	st.select_tab(0)
	var at := Vector3(float(st.lang_buttons["es"]["x"]), Settings.LANG_Y, 0.0)
	st._lang_touch(0, at, true)
	var saved := ConfigFile.new()
	saved.load(m.profile_path)
	res["touch_a_language"] = Lang.now == "es" and str(saved.get_value("settings", "language", "")) == "es" and ((st.lang_buttons["es"]["label"] as Label3D).modulate == Settings.PANEL)
	st._lang_touch(0, at + Vector3(0, 0, 1), false)
	st._lang_touch(0, Vector3(float(st.lang_buttons["en"]["x"]), Settings.LANG_Y, 0.0), true)
	res["and_back"] = Lang.now == "en" and str(m.profile.get_value("settings", "language", "")) == "en"
	st.toggle()
	m.profile.set_value("settings", "language", null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = had
	m.ui._draw_labels()
	m.wardrobe.exit_room()
	var off := []
	for i in range(all_labels.size()):
		var lb: Label3D = all_labels[i]
		if is_instance_valid(lb) and absf(lb.pixel_size - float(sizes[i])) > 0.0000001 and not lb.text in ["", " "]:
			off.append([lb.text, lb.pixel_size, sizes[i]])
	res["english_like_before"] = off.is_empty()
	if not off.is_empty():
		res["not_like_before"] = off.slice(0, 5)
	Lang.set_to(was)
	return res


## (build 106) The owner's headset has a new stamp since Patch 2 (the old game
## had to be uninstalled): tied to the owner's ID, it's the owner again, with
## the same PlayFab account and save, and the three things nobody can get any
## more. Nobody else gets anything out of it.
## (build 113) The Discord button at the bottom of the RULES board.
func _discord_check() -> Dictionary:
	var res := {}
	var b: DiscordButton = m.discord_button
	var ul: UpdateLog = m.update_log
	var was := [ul.discord, b.look_at_, P.vel]
	var opened := []
	b.opener = func(u: String) -> void: opened.append(u)
	b.look_at_ = INF # (no internet in here)
	ul.discord = null
	var far := Vector3(0, -100, 0)
	# where it is: on the board, under everything else that's written there
	var board: Node3D = m.rules_board
	var at := board.to_local(b.global_position)
	var lowest := INF
	var says := []
	for l: Label3D in board.find_children("*", "Label3D", true, false):
		if b.is_ancestor_of(l):
			says.append(l.text)
		else:
			lowest = minf(lowest, board.to_local(l.global_position).y)
	b.update(DT, now)
	res["at_the_bottom_of_the_rules"] = [snappedf(at.y, 0.01), snappedf(lowest, 0.01)]
	res["under_all_the_rules"] = board.is_ancestor_of(b) and b.is_visible_in_tree() and at.y + DiscordButton.SIZE.y * 0.5 < lowest - 0.03
	res["on_the_paper"] = absf(at.x) + DiscordButton.SIZE.x * 0.5 < NewBoards.RULES_W * 0.5 and at.y - DiscordButton.SIZE.y * 0.5 > NewBoards.RULES_Y - NewBoards.RULES_H * 0.5 + 0.02
	res["says_discord"] = says == ["Discord"]
	# a real hand, from standing in front of the board: one press, one page
	var xf := b.global_transform
	var stand := board.global_transform * Vector3(0.15, 0.0, 0.7)
	_reset(stand)
	now += 10.0
	var aim := func(z: float) -> void:
		P.hands[1].local = P.rig_basis.inverse() * (xf * Vector3(0.08, 0.01, z) - P.rig_pos)
	var go := func(seconds: float, from: float, to: float) -> void:
		_steps(seconds, func(t: float) -> void:
			aim.call(lerpf(from, to, t / seconds))
			b.update(DT, now))
	go.call(0.4, 0.45, 0.45)
	var before := b.presses
	go.call(0.35, 0.45, 0.02)
	go.call(0.4, 0.02, 0.02)
	res["it_goes_in"] = b.cap.position.z < -0.015
	go.call(0.35, 0.02, 0.45)
	go.call(0.4, 0.45, 0.45)
	res["a_real_hand_presses_it"] = b.presses == before + 1
	res["and_it_comes_back_out"] = absf(b.cap.position.z) < 0.001
	res["opens_your_server"] = opened == ["https://discord.gg/XuNpBX4P6v"]
	# (the board behind it is solid, and the hand gets to the button before that)
	var stop := 0.5
	while stop > -0.1:
		var p := xf * Vector3(0.08, 0.01, stop)
		if m.level.phys.sdf(p.x, p.y, p.z, m.level.phys.gather(p.x, p.y, p.z, 1.0)) < VRPlayer.HAND_R:
			break
		stop -= 0.005
	res["hand_stops_at_m"] = snappedf(stop, 0.001)
	res["solid_behind_it"] = stop > 0.0 and stop < DiscordButton.SIZE.z + VRPlayer.HAND_R
	# pretend hands from here on
	P.vel = Vector3.ZERO
	var poke := func(p: Vector3, hand := 1) -> int:
		var n := b.presses
		b.fake_hands = [xf * p, far] if hand == 0 else [far, xf * p]
		b.update(DT, now)
		b.update(DT, now + DT)
		b.fake_hands = [far, far]
		b.update(DT, now + DT * 2.0)
		return b.presses - n
	now += 10.0
	res["both_hands"] = poke.call(Vector3(0, 0, 0.05), 0) == 1
	now += 1.0
	res["not_twice_in_a_row"] = poke.call(Vector3(0, 0, 0.05)) == 0
	now += DiscordButton.AGAIN
	res["later_again"] = poke.call(Vector3(-0.2, 0.03, 0.05)) == 1
	now += 10.0
	var miss := []
	for p in [Vector3(0, 0, 0.16), Vector3(0, 0, -0.15), Vector3(0.40, 0, 0.05), Vector3(0, 0.14, 0.05), Vector3(0, -0.14, 0.05)]:
		miss.append(poke.call(p))
	res["only_when_you_touch_it"] = miss == [0, 0, 0, 0, 0]
	P.vel = xf.basis.x * 4.0
	res["not_when_you_run_past"] = poke.call(Vector3(0, 0, 0.05)) == 0
	P.vel = xf.basis.x * 0.6
	res["standing_nearly_still_is_fine"] = poke.call(Vector3(0, 0, 0.05)) == 1
	P.vel = Vector3.ZERO
	# the link can change online; anything else than an invite takes it away
	now += 10.0
	opened.clear()
	ul.discord = "https://discord.gg/new-One123"
	poke.call(Vector3(0, 0, 0.05))
	res["a_new_link_online"] = opened == ["https://discord.gg/new-One123"]
	var gone := []
	for u in ["", "off", "https://evil.example/discord.gg/abc", "https://discord.gg.evil.example/abc", "https://discord.gg/abc/../../x", "https://discord.gg/abc?to=x", "http://discord.gg/abc", "https://discord.gg/"]:
		now += 10.0
		ul.discord = u
		gone.append(poke.call(Vector3(0, 0, 0.05)) == 0 and not b.visible and b.url() == "")
	res["nothing_else_opens"] = not gone.has(false)
	ul.discord = null
	b.update(DT, now)
	res["and_back"] = b.visible and b.url() == DiscordButton.LINK
	res["read_from_the_file"] = UpdateLog.parse_meta('{"build": 5, "discord": " https://discord.gg/abc "}')["discord"] == "https://discord.gg/abc" \
		and UpdateLog.parse_meta('{"build": 5}')["discord"] == null and UpdateLog.parse_meta("nonsense")["discord"] == null
	var repo := ProjectSettings.globalize_path("res://").path_join("../updates.json")
	if FileAccess.file_exists(repo):
		var d = UpdateLog.parse_meta(FileAccess.get_file_as_string(repo))["discord"]
		res["the_real_file_is_right"] = d == null or DiscordButton.is_invite(d)
	b.fake_hands = []
	b.opener = Callable()
	ul.discord = was[0]
	b.look_at_ = was[1]
	P.vel = was[2]
	return res


func _tied_check() -> Dictionary:
	var res := {}
	var r: Roles = m.roles
	var idn: Identity = m.identity
	idn.finish()
	var was := [Roles.test_owner_id, Roles.test_pickles_id, P.pname, P.owned, P.hat, P.face_badge, m.profile, m.profile_path, idn.id, idn.raw]
	# the real table: only fingerprints, and the Worker reads the same one
	var there = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../tools/ties.json")))
	res["only_fingerprints"] = Identity.TIED.size() >= 1 and Identity.TIED.keys().all(func(k: String) -> bool: return k.length() == 64 and k.is_valid_hex_number()) \
		and Identity.TIED.values().all(func(v: String) -> bool: return v in ["owner", "pickles"])
	res["you_and_pickles_in_it"] = Identity.TIED.values().count("owner") == 1 and Identity.TIED.values().count("pickles") == 1
	res["same_as_the_workers"] = typeof(there) == TYPE_DICTIONARY and there["ties"] == Identity.TIED
	# a new stamp, before it's tied: a player like everyone else
	var own_id := "WN3K7Q9X4RT8ZB3WP6HD"
	Roles.test_owner_id = own_id
	Roles.test_pickles_id = "PC3K7Q9X4RT8ZB3WP6HD"
	m.profile_path = "user://selftest_tied.cfg"
	m.profile = ConfigFile.new()
	var pem := idn.pub_pem
	var raw := Identity.raw_id(pem)
	idn._use(idn.key)
	P.pname = "FUZZY"
	P.owned = PackedStringArray(["cap"])
	r.load_saved()
	m.vents.update(0.0, m.clock)
	res["claims_its_own"] = idn.claim() == raw
	res["not_tied_nobody"] = idn.id == raw and idn.raw == raw and not r.is_owner and P.owned == PackedStringArray(["cap"]) \
		and not m.vents.may_enter() and not m.vents.door.visible
	# (build 111) the two friends get back what they had: these four, once each,
	# to wear; no role, no vents; and nobody else gets them
	var had_badge: bool = P.badge
	P.badge = false
	r.load_saved()
	var nobody: bool = not P.badge and P.owned == PackedStringArray(["cap"])
	Roles.test_friends = [raw, ""]
	r.load_saved()
	r.load_saved()
	m.wardrobe._refresh_cosmetics()
	res["friends_have_their_things_back"] = nobody and P.badge and P.owned == PackedStringArray(["cap", "og_badge", "candycane", "xmas_badge"]) \
		and ["og_badge", "candycane", "xmas_badge", "badge"].all(func(it: String) -> bool: return m.wardrobe._available(it) and m.wardrobe._owns(it))
	# and their own things: into the vents for them, PICKLES' jar and controller,
	# spiritB's bananas; no role, no mod things
	var no_role: bool = not r.is_owner and r.role_name() == "" and not m.vents.mod_ok() and not r.can_give() and not r.can("ban")
	res["pickles_own_things"] = no_role and m.vents.may_enter() and m.vents.is_pickles() and not m.vents.is_spirit() and m.vents.special_ids() == [Vents.PICKLES] and m.vents.pad_ok()
	Roles.test_friends = ["", raw]
	r.load_saved()
	res["spiritbs_own_things"] = not r.is_owner and not m.vents.mod_ok() and m.vents.may_enter() and m.vents.is_spirit() and not m.vents.is_pickles() \
		and m.vents.special_ids() == Vents.BANANAS.keys() and not m.vents.pad_ok()
	# a room knows them by their checked IDs, and nobody else gets those things
	var ban0: String = Vents.BANANAS.keys()[0]
	Roles.test_friends = ["F7M2X9QP4RT8ZB3WN6HD", "G7M2X9QP4RT8ZB3WN6HD"]
	var holds := func(pid: String, item: String) -> String:
		var q := {"pid": pid}
		m.net._apply_profile(q, {"name": "X", "item": item, "hat": "candycane", "badge": "og_badge", "black": true})
		return str(q["item"]) + ("+" if q["hat"] == "candycane" and q["badge"] == "og_badge" and q["black"] and not q["owner"] else "")
	res["rooms_know_them"] = holds.call("F7M2X9QP4RT8ZB3WN6HD", Vents.PICKLES) == Vents.PICKLES + "+" and holds.call("F7M2X9QP4RT8ZB3WN6HD", Pad64.ITEM) == Pad64.ITEM + "+" and holds.call("F7M2X9QP4RT8ZB3WN6HD", ban0) == "+" \
		and holds.call("G7M2X9QP4RT8ZB3WN6HD", ban0) == ban0 + "+" and holds.call("G7M2X9QP4RT8ZB3WN6HD", Vents.PICKLES) == "+" and holds.call("G7M2X9QP4RT8ZB3WN6HD", Pad64.ITEM) == "+" \
		and holds.call("H7M2X9QP4RT8ZB3WN6HD", Vents.PICKLES) == "+" and holds.call("H7M2X9QP4RT8ZB3WN6HD", ban0) == "+"
	Roles.test_friends = [raw, ""]
	m.save_shop()
	res["friends_things_are_saved"] = bool(m.profile.get_value("shop", "badge", false)) and PackedStringArray(m.profile.get_value("shop", "owned", PackedStringArray())).has("og_badge")
	res["two_friends"] = Roles.FRIENDS.size() == 2 and Roles.FRIENDS[0] != Roles.FRIENDS[1] and Roles.FRIENDS.all(func(k: String) -> bool: return k.length() == 64 and k.is_valid_hex_number())
	Roles.test_friends = ["", ""]
	P.badge = had_badge
	P.owned = PackedStringArray(["cap"])
	# tied: the owner's own ID, everything the owner had
	Identity.test_tied = {raw: "owner"}
	idn._use(idn.key)
	r.load_saved()
	res["the_old_id_is_back"] = idn.id == own_id and idn.raw == raw and Identity.id_of(pem) == own_id
	# (build 111) a tie that older rooms don't know: they hear the ID they know
	res["older_rooms_hear_the_id_they_know"] = idn.claim() == raw
	# SEE GUS, given before the tie: the switch still knows
	r.set_sees_gus(raw, true)
	var gus_still := r.sees_gus(own_id) and r.sees_gus(raw)
	r.set_sees_gus(own_id, false)
	res["gus_switch_after_the_tie"] = gus_still and not r.sees_gus(own_id) and not r.sees_gus(raw)
	res["the_owner_again"] = r.is_owner and r.is_developer and r.main_owner() and r.owner_things()
	res["three_things_back"] = ["cap", "owner_badge", "og_badge", "candycane", "xmas_badge"].all(func(it: String) -> bool: return P.owned.has(it)) and P.owned.count("og_badge") == 1
	r.load_saved()
	res["only_once_each"] = P.owned.count("og_badge") == 1 and P.owned.count("candycane") == 1 and P.owned.count("xmas_badge") == 1
	m.wardrobe._refresh_cosmetics()
	res["in_the_wardrobe"] = ["og_badge", "candycane", "xmas_badge"].all(func(it: String) -> bool: return m.wardrobe._available(it))
	P.set_hat("candycane")
	P.set_face_badge("og_badge")
	res["and_you_can_wear_them"] = P.hat == "candycane" and P.face_badge == "og_badge"
	# (build 107) with a name nobody had before (in Patch 2 everyone types a new
	# one): the vents' door, the nametag and the developer's things are there
	P.pname = "MOSSY"
	P.owned = PackedStringArray(["cap"])
	r.load_saved()
	m.vents.update(0.0, m.clock)
	res["any_name_is_the_owner"] = r.is_owner and r.is_developer and r.can_vent() and r.can_dev() and r.can_give()
	res["any_name_sees_the_vents"] = m.vents.may_enter() and m.vents.door.visible
	m.wardrobe._refresh_cosmetics()
	res["any_name_has_the_nametag"] = P.owned.has("nametag") and m.wardrobe._available("nametag") and m.wardrobe.nametag_label.text == "DEVELOPER"
	# another one typed in the wardrobe: still the owner, now and at the next start
	NameCheck.ready()
	m.wardrobe.looked_name = "LUNA"
	m.wardrobe._looked()
	m.vents.update(0.0, m.clock)
	var now_ok: bool = P.pname == "LUNA" and r.is_owner and m.vents.door.visible
	r.load_saved()
	res["a_new_name_changes_nothing"] = now_ok and r.is_owner and r.is_developer and P.owned.has("nametag")
	# a room sees the owner by the ID, not someone else with the same name
	var things := {"name": "LUNA", "owned": ["owner_badge", "nametag", "role_hat"], "tag": true, "hat": "role_hat", "badge": "owner_badge"}
	var seen := {"pid": own_id}
	var copycat := {"pid": "C7M2X9QP4RT8ZB3WN6HD"}
	m.net._apply_profile(seen, things)
	m.net._apply_profile(copycat, things)
	res["a_room_sees_the_owner"] = bool(seen["owner"]) and seen["role"] == "DEVELOPER" and bool(seen["tag"]) and seen["hat"] == "role_hat"
	res["not_someone_with_that_name"] = not bool(copycat["owner"]) and copycat["role"] == "" and not bool(copycat["tag"]) and copycat["hat"] == "" and copycat["badge"] == ""
	# what the new stamp marks counts as the owner's: roles, bans, rooms
	var them := "K7M2X9QP4RT8ZB3WN6HD"
	res["roles_and_bans_count"] = str(Roles.check_pass(r.make_pass(them, "MODERATOR"), them).get("role", "")) == "MODERATOR" and str(Roles.check_pass(r.make_pass(them, "DEVELOPER"), them).get("role", "")) == "DEVELOPER" \
		and not Roles.check_ban(r.make_ban(them, 120, {}, "Toxicity"), them).is_empty()
	res["rooms_let_you_in"] = Identity.id_of(pem) == idn.id and Identity.verify(pem, "join:7:x", idn.sign("join:7:x"))
	# another stamp gets nothing out of it, even if it says it's that ID
	var other := Crypto.new().generate_rsa(1024)
	var opem := other.save_to_string(true)
	res["nobody_else"] = Identity.id_of(opem) == Identity.raw_id(opem) and not Roles.is_owner_id(Identity.id_of(opem))
	# PICKLES' (when he's tied): his ID, not the owner's things
	Identity.test_tied = {raw: "pickles"}
	idn._use(idn.key)
	P.pname = "FUZZY"
	P.owned = PackedStringArray(["cap"])
	r.load_saved()
	res["pickles_stays_pickles"] = idn.id == Roles.test_pickles_id and r.is_owner and not r.main_owner() and not P.owned.has("og_badge")
	# --- PlayFab: the same account as before, and the save from before opens
	Identity.test_tied = {}
	var srv := FakePlayFab.new()
	var pf := PlayFab.new()
	m.add_child(pf)
	pf.main = m
	pf.fake = srv.answer
	idn._use(idn.key)
	await pf.sign_in()
	var before: Array = srv.accounts.keys()
	var sec := "s".sha256_text()
	var cf := ConfigFile.new()
	cf.set_value("player", "name", "FUZZY")
	var old_save := OnlineSave.lock(JSON.stringify({"v": 1, "build": 105, "id": idn.id, "key": idn.key.save_to_string(false), "profile": cf.encode_to_text()}), sec)
	Identity.test_tied = {raw: "owner"}
	idn._use(idn.key)
	await pf.sign_in()
	res["same_playfab_account"] = before == [raw] and srv.accounts.keys() == before and srv.made == 1
	var got := OnlineSave.open_save(old_save, sec)
	res["the_save_from_before_opens"] = str(got.get("id", "")) == own_id
	pf.queue_free()
	# --- as it was
	Identity.test_tied = {}
	Roles.test_owner_id = was[0]
	Roles.test_pickles_id = was[1]
	P.pname = was[2]
	P.owned = was[3]
	P.set_hat(was[4])
	P.set_face_badge(was[5])
	if FileAccess.file_exists("user://selftest_tied.cfg"):
		DirAccess.remove_absolute("user://selftest_tied.cfg")
	m.profile = was[6]
	m.profile_path = was[7]
	idn._use(idn.key)
	r.load_saved()
	return res


## (build 108) GUS, the owner's own chatbot in the Testing place, with a
## stand-in for his PC: only the owner sees him; he hears you, you read what you
## said and what he says, and he says it; can't he be reached, his body's gone
## and there's the ERROR sign.
func _gus_check() -> Dictionary:
	var res := {}
	var g: ChatBot = m.chatbot
	var tp: TestPlace = m.test_place
	var r: Roles = m.roles
	var pf: PlayFab = m.playfab
	var was := [Roles.test_owner_id, r.is_owner, r.role, pf.state, pf.worker, pf.ticket, m.voice.on, m.voice.mic_on, P.owned, Roles.test_pickles_id]
	m.identity.finish()
	m.ui.my_id = m.identity.id
	pf.state = "in"
	pf.worker = "https://worker.example/"
	pf.ticket = "TICKET"
	m.voice.on = true
	m.voice.mic_on = true
	m.voice.test_mode = true
	# half a second of a tone, as his voice: 16 bit, 22,000 a second
	var tone := PackedByteArray()
	tone.resize(22000)
	for i in range(11000):
		tone.encode_s16(i * 2, int(sin(i * 0.2) * 12000.0))
	var pc := {"on": true, "code": 200, "json": {}, "got": []}
	g.fake = func(path: String, sent: PackedByteArray, way: Dictionary) -> Dictionary:
		pc["got"].append([path, sent.size(), way])
		if not pc["on"]:
			return {"code": pc["code"], "json": pc["json"]}
		if pc.has("squeezed") and path == "/talk":
			return {"code": 200, "json": {"heard": "Hi!", "say": "Hello!", "rate": 22000, "loud": Marshalls.raw_to_base64(PackedByteArray([200, 220, 240, 200, 200, 200, 200, 200, 200, 200, 200, 200, 90]))}, "sound": pc["squeezed"]}
		return {"code": 200, "json": {"name": "GUS"} if path == "/hello" else {"heard": "Hi, how are you?", "say": "I'm spore-tacular, boss!", "rate": 22000,
			"sound": Marshalls.raw_to_base64(tone)}}
	# --- a moderator in there: no GUS, and nothing's asked
	r.role = {"role": "MODERATOR", "perms": Roles.ROLE_INFO["MODERATOR"]["perms"]}
	tp.enter()
	res["others_dont_see_him"] = tp.inside and g.state == ChatBot.OFF and g.body == null and pc["got"].is_empty() and not m.voice.tap.is_valid()
	tp.leave()
	# --- PICKLES, an owner too: not his
	Roles.test_pickles_id = m.identity.id
	r.refresh()
	tp.enter()
	res["pickles_neither"] = r.is_owner and g.state == ChatBot.OFF
	tp.leave()
	Roles.test_pickles_id = was[9]
	# --- the owner: he's there, listening
	Roles.test_owner_id = m.identity.id
	r.refresh()
	tp.enter()
	g.update(DT, now)
	res["the_owner_sees_him"] = g.state == ChatBot.READY and g.body.visible and not g.sign_node.visible and g.body.name_tag.text == "GUS" and m.voice.tap.is_valid()
	var w: Dictionary = pc["got"][0][2] if not (pc["got"] as Array).is_empty() else {}
	res["the_key_from_the_worker_with_your_sign_in"] = str(w.get("url", "")) == "https://worker.example/bot/way" and w.get("near") == false and (w.get("headers", []) as Array).has("X-Ticket: TICKET") and pc["got"][0][0] == "/hello"
	res["on_his_spot"] = g.body.body_root.global_position.distance_to(TestPlace.AT + ChatBot.SPOT) < 1.2 and P.head.distance_to(g.body.body_root.global_position) > 1.5
	# --- you talk: a bit of quiet, a second of you, quiet again
	var chunk := func(loud: float) -> PackedFloat32Array:
		var c := PackedFloat32Array()
		c.resize(VoiceChat.CHUNK)
		for i in range(c.size()):
			c[i] = sin(i * 0.15) * loud
		return c
	for i in range(20):
		g.hear(chunk.call(0.001), false)
	res["quiet_isnt_talking"] = g.state == ChatBot.READY
	for i in range(25):
		g.hear(chunk.call(0.3), true)
	res["hears_you"] = g.state == ChatBot.HEARING
	for i in range(14):
		g.hear(chunk.call(0.001), false)
	var got: Array = pc["got"][-1]
	# (the bit from before you started, what you said, and the quiet after it)
	# (squeezed: half a byte a sample)
	res["sends_what_you_said"] = got[0] == "/talk" and absf(got[1] / 8000.0 - (0.48 + 1.0 + 0.52)) < 0.06
	res["you_read_what_you_said"] = g.you_label.text == g.your_name() + ": Hi, how are you?" and g.your_name() == Net.clean_name(P.pname)
	res["and_what_he_says"] = g.state == ChatBot.TALKING and g.say_label.text == "I'm spore-tacular, boss!"
	res["with_his_voice"] = g.voice.stream is AudioStreamWAV and (g.voice.stream as AudioStreamWAV).mix_rate == 22000 and absf(g.sound_len - 0.5) < 0.01 and g.voice.bus == "Voice"
	# (his mouth moves with it, and he doesn't hear himself)
	var open := 0.0
	for i in range(10):
		now += 0.04
		g.update(0.04, now)
		open = maxf(open, g.body.talk_amp)
	g.hear(chunk.call(0.3), true)
	res["mouth_moves"] = open > 0.3 and g.state == ChatBot.TALKING
	now += 1.0
	g.update(DT, now)
	res["listens_again"] = g.state == ChatBot.READY and g.say_label.text != ""
	now += 8.0
	g.update(DT, now)
	res["words_go_away"] = g.say_label.text == "" and g.you_label.text == ""
	# --- from afar his voice comes squeezed, with how loud he is
	var sq := PackedByteArray()
	sq.resize(5500)
	var wave := PackedFloat32Array()
	for i in range(11000):
		wave.append(sin(i * 0.2) * 0.4)
	VoiceChat.adpcm_encode(wave, PackedInt32Array([0, 0]), sq, 0)
	pc["squeezed"] = sq
	g._tell_him(PackedByteArray([1, 2]))
	var wav := g.voice.stream as AudioStreamWAV
	var open2 := 0.0
	for i in range(10):
		now += 0.04
		g.update(0.04, now)
		open2 = maxf(open2, g.body.talk_amp)
	res["his_voice_from_afar"] = wav.format == AudioStreamWAV.FORMAT_IMA_ADPCM and wav.data == sq and absf(g.sound_len - 0.5) < 0.01 and g.state == ChatBot.TALKING and open2 > 0.3
	# (and it plays as the same sound: what the engine makes of it)
	var plays := wav.instantiate_playback()
	plays.start()
	var mixed: PackedVector2Array = plays.mix_audio(22000.0 / AudioServer.get_mix_rate(), 4000)
	var most := 0.0
	for v in mixed:
		most = maxf(most, absf(v.x))
	res["the_engine_plays_it"] = absf(most - 0.4) < 0.05
	pc.erase("squeezed")
	now += 12.0
	g.update(DT, now)
	# --- a cough isn't talking
	var n_asked: int = pc["got"].size()
	for i in range(4):
		g.hear(chunk.call(0.3), true)
	for i in range(14):
		g.hear(chunk.call(0.001), false)
	res["a_cough_isnt"] = g.state == ChatBot.READY and pc["got"].size() == n_asked
	# --- your mic's off: he says so
	m.voice.mic_on = false
	g.update(DT, now)
	res["says_when_your_mic_is_off"] = g.you_label.text.begins_with("Your mic is off")
	m.voice.mic_on = true
	# (nothing at all from the microphone: he says that, too)
	var had_mic: bool = m.voice.mic_ok
	m.voice.mic_ok = false
	now += 13.0
	g.update(DT, now)
	res["says_when_your_mic_is_silent"] = g.you_label.text == "Your microphone is silent"
	m.voice.mic_ok = true
	g.update(DT, now)
	res["quiet_when_all_is_well"] = g.you_label.text == ""
	m.voice.mic_ok = had_mic
	# --- the PC goes off while you're there: gone, and the sign
	pc["on"] = false
	pc["code"] = 503
	pc["json"] = {"ok": false, "error": "THE PC IS OFF"}
	now += ChatBot.LOOK_EVERY + 1.0
	g.update(DT, now)
	var texts := g.sign_node.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text)
	res["error_sign"] = g.state == ChatBot.ERROR and not g.body.visible and g.sign_node.visible and texts == ["ERROR CANT REACH MODEL", "ERROR: THE PC IS OFF"] and not m.voice.tap.is_valid()
	# (other reasons)
	pc["code"] = 0
	now += ChatBot.RETRY + 0.1
	g.update(DT, now)
	var why1 := g.sign_why.text
	pc["code"] = 404
	pc["json"] = {"ok": false, "problem": "nothing here"}
	now += ChatBot.RETRY + 0.1
	g.update(DT, now)
	res["says_why"] = why1 == "ERROR: NO INTERNET" and g.sign_why.text == "ERROR: CLOUDFLARE HAS THE OLD CODE"
	# --- back again, by itself
	pc["on"] = true
	now += ChatBot.RETRY + 0.1
	g.update(DT, now)
	res["comes_back"] = g.state == ChatBot.READY and g.body.visible and not g.sign_node.visible and m.voice.tap.is_valid()
	# --- he goes off just when you talk
	pc["on"] = false
	pc["code"] = 503
	pc["json"] = {"error": "GUS sleeps until Saturday"}
	g._tell_him(tone)
	res["off_while_you_talk"] = g.state == ChatBot.ERROR and g.sign_why.text == "ERROR: GUS SLEEPS UNTIL SATURDAY"
	tp.leave()
	res["gone_with_the_room"] = g.state == ChatBot.OFF and g.body == null and not m.voice.tap.is_valid()
	# --- (build 110) someone the owner lets see him: in through the vents, no
	# mod things; the Worker gets the owner's stamp to see; it says who hears you
	Roles.test_owner_id = "Q5HW2N8YD3RJ6KP4TZ9C"
	r.refresh()
	r.role = {}
	r.gus = true
	pc["on"] = true
	(pc["got"] as Array).clear()
	g.talks = 0
	m.vents.update(0.0, m.clock)
	res["a_friend_gets_in"] = m.vents.may_enter() and m.vents.door.visible and not m.vents.mod_ok()
	tp.enter()
	var w3: Dictionary = pc["got"][0][2] if not (pc["got"] as Array).is_empty() else {}
	res["a_friend_sees_him"] = g.state == ChatBot.READY and g.body.visible and (w3.get("show", {}) as Dictionary).has("pass") and g.you_label.text.contains("goes to his owner's PC")
	# (not any more, while they're in there: gone at once)
	r.gus = false
	g.allowed_changed()
	res["a_friend_not_any_more"] = g.state == ChatBot.OFF and g.body == null
	r.gus = true
	g.allowed_changed()
	res["and_there_again"] = g.state == ChatBot.READY
	tp.leave()
	r.gus = false
	# --- on the PC he runs on: straight to him, whoever you are in the game
	Roles.test_owner_id = "Q5HW2N8YD3RJ6KP4TZ9C"
	r.refresh()
	r.role = {"role": "MODERATOR", "perms": Roles.ROLE_INFO["MODERATOR"]["perms"]}
	ChatBot.test_here = ProjectSettings.globalize_path("user://selftest_here.json")
	var note := func(on: bool, why: String) -> void:
		var f := FileAccess.open(ChatBot.test_here, FileAccess.WRITE)
		f.store_string(JSON.stringify({"v": 1, "on": on, "port": 8767, "token": "0123456789abcdef0123", "why": why}))
		f.close()
	r.role = {}
	m.vents.update(0.0, m.clock)
	res["a_player_cant_get_in"] = not m.vents.may_enter() and not m.vents.door.visible
	note.call(true, "")
	g.near_next = 0
	m.vents.update(0.0, m.clock)
	res["his_pc_gets_in_no_mod_things"] = m.vents.may_enter() and m.vents.door.visible and not m.vents.mod_ok() and not r.can_vent()
	pc["on"] = true
	(pc["got"] as Array).clear()
	tp.enter()
	var w2: Dictionary = pc["got"][0][2] if not (pc["got"] as Array).is_empty() else {}
	res["same_pc_straight_to_him"] = g.state == ChatBot.READY and str(w2.get("url", "")) == "http://127.0.0.1:8767" and (w2.get("headers", []) as Array) == ["Authorization: Bearer 0123456789abcdef0123", "X-Name: " + g.your_name()]
	tp.leave()
	note.call(false, "GUS SLEEPS UNTIL SATURDAY")
	tp.enter()
	res["same_pc_asleep"] = g.state == ChatBot.ERROR and g.sign_why.text == "ERROR: GUS SLEEPS UNTIL SATURDAY"
	tp.leave()
	DirAccess.remove_absolute(ChatBot.test_here)
	ChatBot.test_here = ""
	res["only_his_pc"] = not g.near() and not m.vents.may_enter()
	# --- as it was
	g.fake = Callable()
	g.talks = 0
	Roles.test_owner_id = was[0]
	r.role = was[2]
	pf.state = was[3]
	pf.worker = was[4]
	pf.ticket = was[5]
	m.voice.on = was[6]
	m.voice.mic_on = was[7]
	m.voice.test_mode = false
	P.owned = was[8]
	r.refresh()
	return res


## A stand-in for one of the rooms' message servers.
class StandInServer extends RefCounted:
	signal message(topic: String, payload: PackedByteArray)
	var connected := true
	var ws = null
	var subs := []
	var sent := []

	func subscribe(t: String) -> void:
		subs.append(t)

	func unsubscribe(t: String) -> void:
		subs.erase(t)

	func publish(t: String, p: PackedByteArray, _retain := false) -> void:
		sent.append([t, p])


## (build 109) The way to GUS from afar (chat_way.gd): locked letters over the
## servers of the online rooms, with stand-ins for those and for his PC.
func _gusway_check() -> Dictionary:
	var res := {}
	var key := PackedByteArray()
	key.resize(32)
	key.fill(7)
	var b := [StandInServer.new(), StandInServer.new(), StandInServer.new()]
	b[0].connected = false
	var w := ChatWay.new()
	w.clock = 100.0
	w.open(b, key)
	var pc := ChatWay.new()
	pc.set_key(key)
	# --- the same as his program on the PC makes (tools/chatbot/test_pc.py)
	res["the_same_place"] = w.topic == "shroomscramble/gus/dacadfa9801317caec37250285aa4a24" and b.all(func(x) -> bool: return x.subs == [w.topic + "/a"])
	var o := w.open_letter("a", Marshalls.base64_to_raw("AAECAwQFBgcICQoLDA0ODx8ZSpK/sFRcDbBZQ3KGEYWlZt/iLZZKgK8YP8WxDjkGfVsyOEugtv91xnHwNvfLgc9zyfLqdo+J/k7/qTNDWRIU1xiW6GBhp9909mp5duZfbhD2XLzjj465HYEbJlrU6Qa4DkkL8kcESp+E1X0OV9o="))
	res["reads_a_letter_from_the_pc"] = o.size() == 5 and o[0] == "ABCDEFGH".to_ascii_buffer() and o[1] == ChatWay.LETTER and o[2] == 0 and o[3] == 1 \
		and (o[4] as PackedByteArray).slice(4, 42).get_string_from_utf8() == '{"t":"said","heard":"Hi, how are you?"' and (o[4] as PackedByteArray)[-1] == 19
	# (the other way round, for test_pc.py)
	print("LETTER_FOR_THE_PC " + Marshalls.raw_to_base64(w.close_letter("q", "HGFEDCBA".to_ascii_buffer(), {"t": "talk", "pred": -5}, PackedByteArray([1, 2, 3]))[0]))
	var got := []
	var ask := func(d: Dictionary, sound: PackedByteArray, seconds: float) -> void:
		got.append(await w.ask(d, sound, seconds))
	# what his PC has got over one server: [d, sound, name] (all the parts there)
	var reads := func(i: int) -> Array:
		var whole := PackedByteArray()
		var name := PackedByteArray()
		for x: Array in b[i].sent:
			var q := pc.open_letter("q", x[1])
			if q.is_empty() or x[0] != pc.topic + "/q":
				return []
			name = q[0]
			whole.append_array(q[4])
		b[i].sent.clear()
		if whole.is_empty():
			return []
		var n := whole.decode_u32(0)
		return [JSON.parse_string(whole.slice(4, 4 + n).get_string_from_utf8()), whole.slice(4 + n), name]
	var says := func(i: int, name: PackedByteArray, d: Dictionary, sound := PackedByteArray(), kind := ChatWay.LETTER, mixed_up := false) -> void:
		var parts := pc.close_letter("a", name, d, sound, kind)
		if mixed_up:
			parts.reverse()
		for p in parts:
			b[i].message.emit(pc.topic + "/a", p)
	# --- are you there? Over every server that's connected; the first answer counts
	ask.call({"t": "hello"}, PackedByteArray(), 8.0)
	var h1: Array = reads.call(1)
	var h2: Array = reads.call(2)
	res["hello_over_every_server"] = b[0].sent.is_empty() and h1.size() == 3 and h2.size() == 3 and h1[0] == {"t": "hello"} and h1[2] == h2[2]
	says.call(2, h2[2], {"t": "hello", "on": true, "why": "", "s": "abc"}, PackedByteArray(), ChatWay.NOTE)
	says.call(1, h1[2], {"t": "hello", "on": true, "why": "", "s": "abc"}, PackedByteArray(), ChatWay.NOTE)
	res["he_is_there"] = got.size() == 1 and got[0]["ok"] and w.best == 2 and w.session == "abc" and w.asking.is_empty()
	# --- a long question goes over his best server, in parts; the answer comes in
	# parts, too, and mixed up
	var long := Crypto.new().generate_random_bytes(30000)
	ask.call({"t": "talk", "pred": 12, "step": 3}, long, 30.0)
	res["not_everything_at_once"] = b[1].sent.is_empty() and b[2].sent.size() == 3
	var q1: Array = reads.call(2)
	res["he_gets_all_of_it"] = q1.size() == 3 and q1[1] == long and q1[0] == {"t": "talk", "pred": 12.0, "step": 3.0, "s": "abc"}
	w.poll(101.0)
	says.call(2, q1[2], {"t": "got"}, PackedByteArray(), ChatWay.NOTE)
	w.poll(108.0)
	res["got_it_so_he_waits"] = b[1].sent.is_empty() and b[2].sent.is_empty() and got.size() == 1
	says.call(2, q1[2], {"t": "said", "heard": "Hi!", "say": "Hello!"}, long, ChatWay.LETTER, true)
	res["the_whole_answer"] = got.size() == 2 and got[1]["ok"] and got[1]["json"]["say"] == "Hello!" and got[1]["sound"] == long
	# --- nobody says "got it": the same question over the next server
	ask.call({"t": "talk"}, PackedByteArray([5]), 30.0)
	var q2: Array = reads.call(2)
	w.poll(110.0)
	w.poll(111.1)
	var q3: Array = reads.call(1)
	res["then_the_next_server"] = q3.size() == 3 and q3[2] == q2[2] and q3[1] == PackedByteArray([5]) and b[2].sent.is_empty()
	# --- he was started again since: once more, with his new start
	says.call(1, q3[2], {"t": "old", "s": "def"}, PackedByteArray(), ChatWay.NOTE)
	var q4: Array = reads.call(1)
	res["started_again"] = q4.size() == 3 and q4[0]["s"] == "def" and q4[2] == q3[2] and w.session == "def"
	says.call(1, q4[2], {"t": "no", "why": "GUS SLEEPS UNTIL SATURDAY"})
	res["he_says_why_not"] = got.size() == 3 and not got[2]["ok"] and got[2]["why"] == "GUS SLEEPS UNTIL SATURDAY"
	# --- letters that aren't his: another key, a changed one, one that wasn't asked for
	ask.call({"t": "talk"}, PackedByteArray([6]), 30.0)
	var q5: Array = reads.call(1)
	var other := ChatWay.new()
	other.set_key(Crypto.new().generate_random_bytes(32))
	b[1].message.emit(w.topic + "/a", other.close_letter("a", q5[2], {"t": "said", "say": "I'm not GUS"})[0])
	var changed: PackedByteArray = pc.close_letter("a", q5[2], {"t": "said", "say": "Hello"})[0]
	changed[20] = changed[20] ^ 1
	b[1].message.emit(w.topic + "/a", changed)
	b[1].message.emit(w.topic + "/a", pc.close_letter("q", q5[2], {"t": "said", "say": "Hello"})[0])
	b[1].message.emit(w.topic + "/a", PackedByteArray([1, 2, 3]))
	b[1].message.emit("shroomscramble/p2/rooms", pc.close_letter("a", q5[2], {"t": "said", "say": "Hello"})[0])
	says.call(1, Crypto.new().generate_random_bytes(8), {"t": "said", "say": "Hello"})
	res["only_his_letters"] = got.size() == 3
	says.call(1, q5[2], {"t": "said", "say": "It's me!"})
	res["and_those"] = got.size() == 4 and got[3]["json"]["say"] == "It's me!"
	# --- his program is closed; the servers don't answer; you go
	ask.call({"t": "hello"}, PackedByteArray(), 8.0)
	for i in range(100):
		w.poll(111.1 + i * 0.1)
	res["nobody_there"] = got.size() == 5 and got[4]["why"] == "NO ANSWER FROM GUS.CMD" and got[4]["silent"] and b[1].sent.size() == 4
	b[1].connected = false
	b[2].connected = false
	ask.call({"t": "hello"}, PackedByteArray(), 8.0)
	for i in range(100):
		w.poll(121.1 + i * 0.1)
	res["no_servers"] = got.size() == 6 and got[5]["why"] == "THE ROOM SERVERS DON'T ANSWER"
	# --- (build 110) someone else's way: a key of their own, their mark in front,
	# to where the owner's go (the numbers are test_pc.py's, too)
	b[1].connected = true
	b[1].sent.clear()
	var mark := "a1b2c3d4e5f60718".hex_decode()
	var f := ChatWay.new()
	f.clock = 200.0
	f.open(b, Marshalls.base64_to_raw("jUc9bZoAORgU7S4Gok7y/6WwV6dewiY6zBWH803rjfU="), "dacadfa9801317caec37250285aa4a24", mark)
	f.ask({"t": "hello", "n": "SEEY"}, PackedByteArray(), 8.0)
	var fp: PackedByteArray = b[1].sent[0][1]
	res["their_own_key"] = b[1].sent[0][0] == "shroomscramble/gus/dacadfa9801317caec37250285aa4a24/q" and fp.slice(0, 8) == mark and fp.size() % 16 == 8 \
		and pc.open_letter("q", fp.slice(8)).is_empty() and pc.open_letter("q", fp).is_empty() and not f.open_letter("q", fp.slice(8)).is_empty() \
		and f.topic != pc.topic and b[1].subs.has(f.topic + "/a")
	f.close()
	w.close()
	b[1].connected = false
	w.open(b, key)
	ask.call({"t": "hello"}, PackedByteArray(), 8.0)
	w.close()
	res["you_go"] = got.size() == 7 and not got[6]["ok"] and b.all(func(x) -> bool: return x.subs.is_empty() and x.message.get_connections().is_empty())
	return res


## (build 108, live: tools/chatbot/whole.sh) The whole way to GUS: a spoken
## sentence into the microphone (--say=, 48,000 a second), the real Worker code
## (--worker=), and his real program behind it.
func _guslive_check() -> Dictionary:
	var res := {}
	var g: ChatBot = m.chatbot
	var pf: PlayFab = m.playfab
	m.identity.finish()
	m.ui.my_id = m.identity.id
	Roles.test_owner_id = m.identity.id
	if _mp_arg("--name=") != "":
		P.pname = _mp_arg("--name=")
	if _mp_arg("--guspass=") != "":
		# (a friend the owner lets see him: whole.mjs stamped it, the Worker checks it)
		Roles.test_owner_id = "Q5HW2N8YD3RJ6KP4TZ9C"
		m.profile.set_value("roles", "gus", FileAccess.get_file_as_string(_mp_arg("--guspass=")))
	m.roles.refresh()
	m.roles.gus = _mp_arg("--guspass=") != ""
	pf.state = "in"
	pf.worker = _mp_arg("--worker=")
	pf.ticket = _mp_arg("--ticket=")
	m.voice.on = true
	m.voice.mic_on = true
	m.voice.test_mode = true
	# (in real time: his PC answers when it answers)
	var wait := func(seconds: float, until: Callable) -> bool:
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < seconds * 1000.0:
			await m.get_tree().process_frame
			now += 1.0 / 60.0
			m.net.pump(Time.get_ticks_msec() / 1000.0)
			m.voice.update(1.0 / 60.0, now)
			g.update(1.0 / 60.0, now)
			if until.call():
				return true
		return false
	m.test_place.enter()
	res["there"] = await wait.call(20.0, func() -> bool: return g.state == ChatBot.READY or g.state == ChatBot.ERROR)
	res["ready"] = g.state == ChatBot.READY
	res["why"] = g.why
	if g.state == ChatBot.READY and _mp_arg("--say=") != "":
		var snd := FileAccess.get_file_as_bytes(_mp_arg("--say=")).to_float32_array()
		m.voice.step = 48000.0 / VoiceChat.RATE
		var t1 := Time.get_ticks_msec()
		var at := [0]
		var fed := func() -> bool:
			# (800 of them every 60th of a second, like a real microphone)
			if at[0] < snd.size() + 48000:
				var bit := snd.slice(at[0], at[0] + 800)
				bit.resize(800)
				m.voice.fake_mic.append_array(bit)
				at[0] += 800
			return g.state == ChatBot.TALKING or g.state == ChatBot.ERROR
		res["he_answers"] = await wait.call(60.0, fed) and g.state == ChatBot.TALKING
		res["took_ms"] = Time.get_ticks_msec() - t1
		res["heard"] = g.you_label.text
		res["says"] = g.say_label.text
		res["voice_seconds"] = snappedf(g.sound_len, 0.01)
		res["with_a_voice"] = g.sound_len > 0.4 and g.voice.stream is AudioStreamWAV
	m.test_place.leave()
	return res


func _through_proxy(pf: PlayFab) -> void:
	var proxy := OS.get_environment("HTTPS_PROXY")
	if proxy != "":
		var hp := proxy.trim_prefix("http://").trim_prefix("https://").trim_suffix("/").split(":")
		pf.proxy_host = hp[0]
		pf.proxy_port = int(hp[1]) if hp.size() > 1 else 80
		var ca := X509Certificate.new()
		if ca.load(OS.get_environment("SSL_CERT_FILE") if OS.get_environment("SSL_CERT_FILE") != "" else "/root/.ccr/ca-bundle.crt") == OK:
			pf.tls = TLSOptions.client(ca)


## The real PlayFab, asked for a headset nobody has (it only asks: no account
## is made): -- --selftest --only=onlinelive
func _onlinelive_check() -> Dictionary:
	var pf: PlayFab = m.playfab
	_through_proxy(pf)
	OnlineSave.test_headset = Crypto.new().generate_random_bytes(8).hex_encode()
	var r: Dictionary = await m.online._ask()
	var a = m.online._answer(r)
	OnlineSave.test_headset = ""
	return {"reached_it": r.get("net", false), "code": r.get("code", 0), "says": str(PlayFab._dict(r.get("json")).get("error", r.get("why", ""))), "knows_nobody": typeof(a) == TYPE_STRING and a == ""}


func _playfab_live() -> Dictionary:
	var res := {}
	var pf: PlayFab = m.playfab
	_through_proxy(pf)
	P.pname = "TESTFUZZ"
	pf.state = "off"
	pf.sign_in()
	var t0 := Time.get_ticks_msec()
	while pf.busy and Time.get_ticks_msec() - t0 < 20000:
		await m.get_tree().process_frame
	res["signed_in"] = pf.state == "in" and pf.ticket != "" and pf.playfab_id != ""
	res["playfab_id"] = pf.playfab_id
	res["board"] = pf.board_text()
	if pf.state != "in":
		return res
	pf.send_name()
	t0 = Time.get_ticks_msec()
	while pf.busy and Time.get_ticks_msec() - t0 < 20000:
		await m.get_tree().process_frame
	var r: Dictionary = await pf._call("Client/GetPlayerProfile", {"PlayFabId": pf.playfab_id,
		"ProfileConstraints": {"ShowDisplayName": true}}, true)
	var shown := str(PlayFab._dict(PlayFab._dict(PlayFab._dict(r.get("json")).get("data")).get("PlayerProfile")).get("DisplayName", ""))
	res["name_on_playfab"] = shown
	res["name_matches"] = shown == "TESTFUZZ" or shown.begins_with("TESTFUZZ-")
	res["worker_known"] = pf.worker != ""
	# the leaderboard (just reading it: the test player doesn't go on it)
	pf.update_leaderboard(false)
	t0 = Time.get_ticks_msec()
	while pf.busy and Time.get_ticks_msec() - t0 < 20000:
		await m.get_tree().process_frame
	res["leaderboard"] = pf.lb_state
	res["leaderboard_rows"] = pf.leaderboard.size()
	res["leaderboard_problem"] = pf.lb_problem
	# your role (none here) through the Worker: it checks you're signed in
	if pf.worker != "":
		pf.role_sent = "?"
		pf.pass_raw = "?"
		pf.problem = ""
		pf.send_role()
		t0 = Time.get_ticks_msec()
		while pf.busy and Time.get_ticks_msec() - t0 < 20000:
			await m.get_tree().process_frame
		res["worker_took_the_role"] = pf.role_sent == pf.role_key() and pf.problem == ""
		res["worker_problem"] = pf.problem
	return res


## Role passes stamped by the game, for testing the Worker's stamp check:
## -- --selftest --only=pfpasses --out=FILE
func _pf_passes() -> Dictionary:
	var mk := func(path: String) -> Identity:
		var i := Identity.new()
		i.setup(false, path)
		i.finish()
		return i
	var own: Identity = mk.call("user://selftest_w_own.pem")
	var lap: Identity = mk.call("user://selftest_w_lap.pem")
	var kid: Identity = mk.call("user://selftest_w_kid.pem")
	Roles.test_owner_id = own.id
	var rr := func(who: Identity, owner: bool) -> Roles:
		var x := Roles.new()
		x.main = m
		x.identity = who
		x.player = P
		x.is_owner = owner
		return x
	var by_owner: Roles = rr.call(own, true)
	var saved = m.profile.get_value("roles", "pass", "")
	var lap_pass := by_owner.make_pass(lap.id, "OWNER")
	m.profile.set_value("roles", "pass", JSON.stringify(lap_pass))
	var by_lap: Roles = rr.call(lap, false)
	var out := {
		"owner_id": own.id, "kid_id": kid.id,
		"mod": by_owner.make_pass(kid.id, "MODERATOR"),
		"custom": by_owner.make_pass(kid.id, "CUSTOM", "Big Helper!", {"test": true}),
		"coowner_from_owner_made_owner": by_lap.make_pass(kid.id, "CO-OWNER"),
		"by_kid_himself": rr.call(kid, true).make_pass(kid.id, "OWNER"),
		"owner_self": by_owner.make_pass(own.id, "OWNER"),
	}
	var forged: Dictionary = (out["mod"] as Dictionary).duplicate(true)
	forged["p"]["role"] = "OWNER"
	out["forged"] = forged
	out["godot_says"] = {"mod": not Roles.check_pass(out["mod"], kid.id).is_empty(),
		"coowner": not Roles.check_pass(out["coowner_from_owner_made_owner"], kid.id).is_empty(),
		"forged": not Roles.check_pass(forged, kid.id).is_empty(),
		"by_kid": not Roles.check_pass(out["by_kid_himself"], kid.id).is_empty()}
	m.profile.set_value("roles", "pass", saved)
	Roles.test_owner_id = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			var f := FileAccess.open(a.substr(6), FileAccess.WRITE)
			f.store_string(JSON.stringify(out))
			f.close()
	for p in ["user://selftest_w_own.pem", "user://selftest_w_lap.pem", "user://selftest_w_kid.pem"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	return out["godot_says"]


## The VENTS live, between two copies: the host (a stand-in owner) goes into
## the vents (the joiner can't see it), comes back out with the JUMPSCARE (the
## joiner's screen goes white), then as DEATH walks up to the joiner (whose
## game closes).
##   -- --selftest --only=mp5host --brokers=ws://127.0.0.1:8883/mqtt --ownerfile=PATH
##   -- --selftest --only=mp5join --brokers=ws://127.0.0.1:8883/mqtt --ownerfile=PATH
func _mp5_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	_mp3_owner_setup(m.identity.id)
	P.owned.append("owner_badge")
	m.roles.load_saved()
	res["i_am_owner"] = m.roles.is_owner
	var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.WRITE)
	f.store_string(m.identity.id)
	f.close()
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	_mp2_run(4.0)
	# 1. into the vents for a while
	v.enter()
	res["in_vents"] = v.inside
	_mp2_run(6.0)
	v.leave()
	_mp2_run(4.0)
	# 2. the JUMPSCARE: our hand on their head
	v.set_item("scare")
	var av: RemoteAvatar = net.avatars.get(s)
	res["see_them"] = av != null
	if av:
		res["scared_them"] = _mp2_run(10.0, func() -> bool:
			v.fake_hands = [Vector3(0, -100, 0), av.sph_pos[0]]
			return v.sent_hits.any(func(e) -> bool: return e[1] == "scare"))
		v.fake_hands = []
	v.set_item("")
	_mp2_run(4.0)
	# 3. DEATH, right next to them
	v.set_death(true)
	_mp2_run(3.0)
	if av and is_instance_valid(av):
		v._move_to(av.sph_pos[0] + Vector3(0.45, 0.0, 0.0), Vector3(-1, 0, 0))
	res["kicked_them"] = _mp2_run(10.0, func() -> bool: return v.sent_hits.any(func(e) -> bool: return e[1] == "kick"))
	res["they_left"] = _mp2_run(15.0, func() -> bool: return net.players.size() == 1)
	v.set_death(false)
	net.leave("")
	_mp2_run(1.0)
	P.owned.remove_at(P.owned.find("owner_badge"))
	Roles.test_owner_id = ""
	return res


func _mp5_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	_mp2_setup("JOINY", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.READ)
		if f:
			box["owner"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box.get("owner", ""))))
	_mp3_owner_setup(str(box.get("owner", "")))
	m.roles.load_saved()
	m.profile.set_value("roles", "pass", "")
	var quits := [0]
	m.roles.quit_fn = func() -> void: quits[0] += 1
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	res["host_shows"] = _mp2_run(8.0, func() -> bool: return net.avatars.has(0) and net.avatars[0].visible)
	# 1. the host goes into the vents: it just vanishes (no "away")
	res["host_vanishes_in_vents"] = _mp2_run(15.0, func() -> bool: return net.avatars.has(0) and not net.avatars[0].visible)
	res["no_away_for_vents"] = net.avatars.has(0) and not net.avatars[0].away
	res["host_back"] = _mp2_run(15.0, func() -> bool: return net.avatars.has(0) and net.avatars[0].visible)
	# 2. the JUMPSCARE: our screen goes white
	res["got_jumpscared"] = _mp2_run(25.0, func() -> bool: return v.scare_t >= 0.0)
	# 3. DEATH comes: our game closes
	res["host_is_death"] = _mp2_run(15.0, func() -> bool: return net.avatars.has(0) and net.avatars[0].death_on)
	res["kicked_game_closes"] = _mp2_run(25.0, func() -> bool: return quits[0] > 0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


## Pickles' JAR OF PICKLES live, between two copies over a local message
## board: Pickles (the joiner, no mod rank) holds the jar and the host (the
## owner) sees it in their hand; Pickles goes into the vents and vanishes for
## the host, then shows again; the host holds its own jar and Pickles sees it
## (and says so by putting theirs away).
##   -- --selftest --only=mp6host --brokers=ws://127.0.0.1:8883/mqtt --idkey=user://mp6_host.pem --ownerfile=PATH
##   -- --selftest --only=mp6join --brokers=ws://127.0.0.1:8883/mqtt --idkey=user://mp6_join.pem --ownerfile=PATH
func _mp6_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	_mp3_owner_setup(m.identity.id)
	P.owned.append("owner_badge")
	m.roles.load_saved()
	res["i_am_owner"] = m.roles.is_owner
	var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.WRITE)
	f.store_string(m.identity.id)
	f.close()
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	var jar_on := func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and av.visible and av.item_node != null and av.item_node.name == "PickleJar"
	res["see_pickles_jar"] = _mp2_run(30.0, jar_on)
	res["host_kept_it_for_pickles"] = str(net.players[s].get("item", "")) == Vents.PICKLES and bool(net.players[s].get("pickles", false))
	res["pickles_vanish_in_vents"] = _mp2_run(30.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and not av.visible and bool(net.players[s].get("vents", false)))
	res["pickles_back_with_jar"] = _mp2_run(30.0, jar_on)
	v.set_item(Vents.PICKLES)
	res["host_jar_on"] = v.item == Vents.PICKLES
	res["pickles_saw_ours"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and av.item_node == null)
	v.set_item("")
	_mp2_run(3.0)
	net.leave("")
	_mp2_run(1.0)
	P.owned.remove_at(P.owned.find("owner_badge"))
	Roles.test_owner_id = ""
	return res


func _mp6_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	_mp2_setup("PICKLES", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.READ)
		if f:
			box["owner"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box.get("owner", ""))))
	_mp3_owner_setup(str(box.get("owner", "")))
	m.profile.set_value("roles", "pass", "")
	m.roles.load_saved()
	# we're Pickles (a stand-in PlayFab ID), with no mod rank
	v.pickles_pf = "TESTPICKLES".sha256_text()
	m.playfab.playfab_id = "TESTPICKLES"
	res["i_am_pickles"] = v.is_pickles() and not m.roles.can_vent() and not m.roles.is_owner
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	res["room_same_version"] = Net.same_version(net.rooms.get(box["id"], {}).get("v", ""))
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(3.0)
	# 1. the jar in our hand
	v.set_item(Vents.PICKLES)
	_mp2_run(8.0)
	# 2. into the vents (only the PICKLES BOARD in there), and back out
	v.enter()
	res["in_vents_pickles_board_only"] = v.inside and v.buttons.has("pickles") and not v.buttons.has("death")
	_mp2_run(8.0)
	v.leave()
	_mp2_run(6.0)
	res["still_holding_it"] = v.item == Vents.PICKLES
	# 3. the host's jar: we see it, then put ours away (so the host knows)
	res["see_host_jar"] = _mp2_run(40.0, func() -> bool:
		return net.avatars.has(0) and net.avatars[0].item_node != null and net.avatars[0].item_node.name == "PickleJar")
	v.set_item("")
	_mp2_run(10.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


## spiritB's bananas live, between two copies over a local message board:
## spiritB (the joiner, no mod rank) holds the SMILING BANANA and the host
## (the owner) sees it in their hand; spiritB goes into the vents (only the
## SPIRITB BOARD there) and vanishes for the host, then shows again; the host
## holds THE BANANA and spiritB sees it (and says so by putting theirs away).
##   -- --selftest --only=mp8host --brokers=ws://127.0.0.1:8883/mqtt --idkey=user://mp8_host.pem --ownerfile=PATH
##   -- --selftest --only=mp8join --brokers=ws://127.0.0.1:8883/mqtt --idkey=user://mp8_join.pem --ownerfile=PATH
func _mp8_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	_mp3_owner_setup(m.identity.id)
	P.owned.append("owner_badge")
	m.roles.load_saved()
	res["i_am_owner"] = m.roles.is_owner
	var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.WRITE)
	f.store_string(m.identity.id)
	f.close()
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	var banana_on := func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and av.visible and av.item_node != null and av.item_node.name == "Banana" \
			and (av.item_node.get_child(0) as MeshInstance3D).mesh.resource_path == DeathLook.BANANA_MODELS["banana_smile"]
	res["see_spirits_banana"] = _mp2_run(30.0, banana_on)
	res["host_kept_it_for_spirit"] = str(net.players[s].get("item", "")) == "banana_smile" and bool(net.players[s].get("spirit", false))
	res["spirit_vanishes_in_vents"] = _mp2_run(30.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and not av.visible and bool(net.players[s].get("vents", false)))
	res["spirit_back_with_banana"] = _mp2_run(30.0, banana_on)
	v.set_item("banana")
	res["host_banana_on"] = v.item == "banana"
	res["spirit_saw_ours"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and av.item_node == null)
	v.set_item("")
	# V2.1: spiritB goes into the Testing place (hidden in there too), comes
	# back out as the Monk, puts the OG BADGE on, then turns back into its fuzz
	var them := func() -> RemoteAvatar: return net.avatars.get(s)
	res["spirit_vanishes_in_test"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = them.call()
		var pose: Dictionary = net.players[s].get("pose", {})
		return av != null and not av.visible and bool(net.players[s].get("vents", false)) and pose.has("h") \
			and TestPlace.holds(pose["h"]))
	res["spirit_back_as_the_monk"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = them.call()
		return av != null and av.visible and av.monk_on and av.monk != null and av.monk.visible and not av.body_root.visible \
			and av.name_tag.visible)
	res["spirit_wears_og_badge"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = them.call()
		return av != null and str(net.players[s].get("badge", "")) == "og_badge" and av.face_node != null)
	res["spirit_fuzz_again"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = them.call()
		return av != null and av.visible and not av.monk_on and av.body_root.visible)
	_mp2_run(3.0)
	net.leave("")
	_mp2_run(1.0)
	P.owned.remove_at(P.owned.find("owner_badge"))
	Roles.test_owner_id = ""
	return res


func _mp8_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	_mp2_setup("SPIRITB", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.READ)
		if f:
			box["owner"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box.get("owner", ""))))
	_mp3_owner_setup(str(box.get("owner", "")))
	m.profile.set_value("roles", "pass", "")
	m.roles.load_saved()
	# we're spiritB by our in-game ID (no PlayFab sign-in), with no mod rank
	v.spirit_id = m.identity.id.sha256_text()
	m.playfab.playfab_id = ""
	res["i_am_spirit"] = v.is_spirit() and not m.roles.can_vent() and not m.roles.is_owner
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(3.0)
	# 1. the SMILING BANANA in our hand
	v.set_item("banana_smile")
	_mp2_run(8.0)
	# 2. into the vents (only the SPIRITB BOARD in there), and back out
	v.enter()
	res["in_vents_spirit_board_only"] = v.inside and v.buttons.has("banana") and not v.buttons.has("death") and not v.buttons.has("pickles")
	_mp2_run(8.0)
	v.leave()
	_mp2_run(6.0)
	res["still_holding_it"] = v.item == "banana_smile"
	# 3. the host's banana (the plain one): we see it, then put ours away (so the host knows)
	res["see_host_banana"] = _mp2_run(40.0, func() -> bool:
		return net.avatars.has(0) and net.avatars[0].item_node != null and net.avatars[0].item_node.name == "Banana" \
			and (net.avatars[0].item_node.get_child(0) as MeshInstance3D).mesh.resource_path == DeathLook.BANANA_MODELS["banana"])
	v.set_item("")
	_mp2_run(4.0)
	# 4. V2.1: the Testing place (through the vents): the host can't see us in
	# there; PLAYER MODEL on and BACK to the spawn: the host sees the Monk; the
	# OG BADGE on our face; then the toggle off: our fuzz again
	v.enter()
	v.go_test()
	res["in_test"] = m.test_place.inside and not v.inside and v.hidden()
	_mp2_run(8.0)
	m.test_place.set_monk(true)
	m.test_place.leave()
	res["back_as_the_monk"] = P.monk_on and not m.test_place.inside and not v.hidden()
	_mp2_run(8.0)
	P.owned.append("og_badge")
	P.set_face_badge("og_badge")
	net.profile_changed()
	_mp2_run(8.0)
	m.test_place.set_monk(false)
	_mp2_run(10.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


## The NonSaver's hidden menu live, between two copies over a local message
## board: the host is a NonSaver, the joiner the normal game (and the owner,
## KICKABLE off). With GHOST MONKE on, the joiner keeps seeing the host where
## it turned it on while the host goes somewhere else, then sees it jump there
## once it's off. Then the host kicks the joiner (owner or not) from the KICK
## page: the joiner's game says "You were kicked from the room", and trying
## again it's turned away ("You were kicked from this room"). (The two copies
## take turns through a file and its ".j"; the joiner's ID is in its ".id".)
##   -- --selftest --only=mp7host --nonsaver --brokers=ws://127.0.0.1:8883/mqtt --idkey=user://mp7_host.pem --ownerfile=PATH
##   -- --selftest --only=mp7join --brokers=ws://127.0.0.1:8883/mqtt --idkey=user://mp7_join.pem --ownerfile=PATH
func _mp7_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var hm: HiddenMenu = m.advmenu
	res["nonsaver_with_menu"] = m.nonsaver and hm != null
	if hm == null:
		return res
	var path := _mp_arg("--ownerfile=")
	var say := func(t: String) -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(t)
		f.close()
	var heard := func(t: String) -> bool:
		var f := FileAccess.open(path + ".j", FileAccess.READ)
		return f != null and f.get_as_text().strip_edges() == t
	say.call("0")
	_mp2_setup("HACKER", Vector3(0.0, 1.5, 15.0))
	# the joiner is the owner (by its ID and the name TARGET)
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(path + ".id", FileAccess.READ)
		if f:
			box["id"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box["id"])))
	Roles.test_owner_id = str(box["id"])
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	_mp2_run(4.0)
	res["they_are_owner_not_kickable"] = bool(net.players[s].get("owner", false)) and not bool(net.players[s].get("kickable", true))
	# GHOST MONKE on, then off somewhere else
	hm.set_mod("ghost", true)
	var frozen: Vector3 = net.ghost_pose["h"]
	_place(Vector3(2.0, 1.0, 9.0), 0.0)
	_mp2_run(1.0)
	res["really_moved"] = P.head.distance_to(frozen) > 4.0
	say.call("1")
	res["joiner_saw_frozen"] = _mp2_run(40.0, func() -> bool: return heard.call("2"))
	hm.set_mod("ghost", false)
	say.call("3")
	res["joiner_saw_real_spot"] = _mp2_run(40.0, func() -> bool: return heard.call("4"))
	# KICK > on the menu: their name, poke it
	hm.set_open(true)
	hm.press({"id": "kick"})
	var b := {}
	for x in hm.buttons:
		if x["id"] == "kickp" and int(x["slot"]) == s:
			b = x
	res["kick_page_lists_them"] = not b.is_empty() and (b["label"] as Label3D).text == "KICK\nTARGET"
	if b.is_empty():
		return res
	var k0 := net.kicks
	hm.press(b)
	res["kicked_out"] = net.players.size() == 1 and not net.players.has(s) and net.kicked_ids.size() == 1
	# they try again: turned away
	res["turned_away_after"] = _mp2_run(60.0, func() -> bool: return net.kicks >= k0 + 2) and net.players.size() == 1
	_mp2_run(3.0)
	hm.set_open(false)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


func _mp7_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var path := _mp_arg("--ownerfile=")
	var said := func(t: String) -> bool:
		var f := FileAccess.open(path, FileAccess.READ)
		return f != null and f.get_as_text().strip_edges() == t
	var reply := func(t: String) -> void:
		var f := FileAccess.open(path + ".j", FileAccess.WRITE)
		f.store_string(t)
		f.close()
	reply.call("0")
	res["normal_game"] = not m.nonsaver and m.advmenu == null
	_mp2_setup("TARGET", Vector3(3.0, 1.5, 12.0))
	# we're the owner here (KICKABLE off), and the host gets our ID
	Roles.test_owner_id = m.identity.id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	m.roles.load_saved()
	m.vents.set_kickable(false)
	res["i_am_owner_not_kickable"] = m.roles.is_owner and not m.vents.kickable
	var idf := FileAccess.open(path + ".id", FileAccess.WRITE)
	idf.store_string(m.identity.id)
	idf.close()
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HACKER's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	# GHOST MONKE: the host stays put for us while it's on
	var host_at := func() -> Vector3:
		var av: RemoteAvatar = net.avatars.get(0)
		return av.cur.get("h", Vector3.ZERO) if av != null and not av.cur.is_empty() else Vector3.ZERO
	res["host_ghosted"] = _mp2_run(40.0, func() -> bool: return said.call("1"))
	_mp2_run(1.0)
	var a0: Vector3 = host_at.call()
	var drift := [0.0]
	_mp2_run(5.0, func() -> bool:
		drift[0] = maxf(drift[0], (host_at.call() as Vector3).distance_to(a0))
		return false)
	res["host_looks_frozen"] = a0 != Vector3.ZERO and drift[0] < 0.5
	reply.call("2")
	res["host_unghosted"] = _mp2_run(40.0, func() -> bool: return said.call("3"))
	res["host_jumps_to_real_spot"] = _mp2_run(20.0, func() -> bool: return (host_at.call() as Vector3).distance_to(a0) > 4.0)
	reply.call("4")
	# kicked
	res["got_kicked"] = _mp2_run(40.0, func() -> bool: return m.ui.toast_text == "You were kicked from the room")
	res["offline_after"] = _mp2_run(5.0, func() -> bool: return net.mode == Net.OFFLINE)
	# trying again: turned away
	_mp2_run(3.0)
	net.join_room(box["id"])
	res["cant_come_back"] = _mp2_run(40.0, func() -> bool: return m.ui.toast_text == "You were kicked from this room") \
		and net.mode != Net.JOINED
	_mp2_run(2.0)
	P.owned.remove_at(P.owned.find("owner_badge"))
	Roles.test_owner_id = ""
	return res


## Voice chat live, between two copies (each "talks" a made-up sound instead
## of using a microphone) and checks it hears the other:
##   -- --selftest --only=mp4host --brokers=ws://127.0.0.1:8883/mqtt
##   -- --selftest --only=mp4join --brokers=ws://127.0.0.1:8883/mqtt
func _mp4_talk(secs: float) -> void:
	var vc: VoiceChat = m.voice
	var rate := AudioServer.get_mix_rate()
	var end := Time.get_ticks_msec() * 0.001 + secs
	var t := 0
	while Time.get_ticks_msec() * 0.001 < end:
		var n := int(rate / 60.0)
		var buf := PackedFloat32Array()
		buf.resize(n)
		for i in range(n):
			buf[i] = 0.3 * sin(TAU * 220.0 * float(t + i) / rate)
		t += n
		vc.fake_mic = buf
		var ts := Time.get_ticks_msec() * 0.001
		m.clock = ts
		m.net._reset_afk()
		m.step(1.0 / 60.0, ts)
		OS.delay_msec(16)


func _mp4_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var vc: VoiceChat = m.voice
	vc.test_mode = true
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	# they talk first: we hear them, out of their fuzz
	res["heard_them"] = _mp2_run(30.0, func() -> bool: return vc.heard >= 20)
	res["their_voice_on_their_fuzz"] = vc.voices.has(s)
	res["heard_count"] = vc.heard
	# then we talk
	_mp4_talk(3.0)
	res["we_sent"] = vc.sent >= 20
	_mp2_run(8.0)
	net.leave("")
	_mp2_run(1.0)
	vc.test_mode = false
	return res


func _mp4_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var vc: VoiceChat = m.voice
	vc.test_mode = true
	_mp2_setup("JOINY", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(2.0)
	# we talk: a made-up voice for 3 s
	_mp4_talk(3.0)
	res["we_sent"] = vc.sent >= 20
	# then the host talks: we hear it, out of the host's fuzz
	res["heard_host"] = _mp2_run(30.0, func() -> bool: return vc.heard >= 20)
	res["host_voice_on_host_fuzz"] = vc.voices.has(0)
	res["heard_count"] = vc.heard
	_mp2_run(3.0)
	net.leave("")
	_mp2_run(1.0)
	vc.test_mode = false
	return res


## (V2.7.0) The owner watching a room unseen, live between three copies of
## the game over a local message board: a host with a PRIVATE room, the
## owner (a stand-in stamp) who watches it from the SERVERS board, and
## someone else who tries the same and is turned away.
##   live70.sh: mp9host, mp9watch, mp9snoop
func _mp9_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var vc: VoiceChat = m.voice
	vc.test_mode = true
	var wk := CryptoKey.new()
	if wk.load("user://mp9_watch.pem") != OK:
		wk = Crypto.new().generate_rsa(2048)
		wk.save("user://mp9_watch.pem")
	Roles.test_owner_id = Identity.id_of(wk.save_to_string(true))
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	net.host_room(true)
	res["hosting_private"] = _mp2_run(10.0, func() -> bool: return net.in_room()) and net.private_room
	res["owner_watching"] = _mp2_run(60.0, func() -> bool: return net.watchers.size() == 1)
	res["owner_not_a_player"] = net.players.size() == 1
	res["someone_else_turned_away"] = _mp2_run(40.0, func() -> bool: return net.kicks >= 1)
	res["still_just_us"] = net.players.size() == 1 and net.watchers.size() == 1
	# we talk: the owner hears it
	_mp4_talk(3.0)
	res["we_sent"] = vc.sent >= 20
	# the owner leaves: gone, quietly
	res["owner_gone_quietly"] = _mp2_run(60.0, func() -> bool: return net.watchers.is_empty()) and net.players.size() == 1
	res["never_heard_the_owner"] = vc.heard == 0
	net.leave("")
	_mp2_run(1.0)
	vc.test_mode = false
	Roles.test_owner_id = ""
	return res


func _mp9_watch() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var vc: VoiceChat = m.voice
	vc.test_mode = true
	# (this copy's stamp stands in for the owner's)
	Roles.test_owner_id = m.identity.id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	_mp2_setup("WATCHY", Vector3(3.0, 1.5, 12.0))
	m.roles.refresh()
	res["owner"] = m.roles.is_owner
	net.see_private(true)
	var box := {"id": ""}
	res["sees_the_private_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.all_rooms():
			if e[1]["name"] == "HOSTY's room" and e[1]["private"]:
				box["id"] = e[0]
				return true
		return false)
	res["not_on_the_public_list"] = net.room_list().filter(func(e): return e[1]["name"] == "HOSTY's room").is_empty()
	net.watch_room(box["id"])
	res["watching"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED) and net.watching and net.my_slot == -1
	res["sees_the_host"] = _mp2_run(10.0, func() -> bool: return net.avatars.has(0))
	res["not_on_their_list"] = net.players.size() == 1 and net.players.has(0)
	# the host talks: we hear it, out of the host's fuzz
	res["heard_the_host"] = _mp2_run(60.0, func() -> bool: return vc.heard >= 20)
	# we talk: nothing goes out (the host checks it heard nothing)
	_mp4_talk(2.0)
	_mp2_run(2.0)
	net.leave("")
	res["left"] = _mp2_run(5.0, func() -> bool: return net.mode == Net.OFFLINE) and not net.watching
	vc.test_mode = false
	Roles.test_owner_id = ""
	return res


func _mp9_snoop() -> Dictionary:
	var res := {}
	var net: Net = m.net
	# (not the owner: it tries anyway, as if its game had been changed)
	_mp2_setup("SNOOPY", Vector3(-3.0, 1.5, 12.0))
	net.see_private(true)
	var box := {"id": ""}
	res["sees_the_private_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.all_rooms():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.watching = true
	net.join_room(box["id"])
	res["turned_away"] = _mp2_run(40.0, func() -> bool: return net.mode == Net.OFFLINE) and not net.watching
	res["never_in"] = not net.in_room()
	return res


## Multiplayer part 2, live between two real copies of the game over a local
## message board: the whole game runs (bots, rounds, the pickaxe...).
##   -- --selftest --only=mp2host --brokers=ws://127.0.0.1:8883/mqtt
##   -- --selftest --only=mp2join --brokers=ws://127.0.0.1:8883/mqtt
func _mp2_run(seconds: float, until := Callable()) -> bool:
	var end := Time.get_ticks_msec() * 0.001 + seconds
	while Time.get_ticks_msec() * 0.001 < end:
		var t := Time.get_ticks_msec() * 0.001
		m.clock = t
		m.net._reset_afk() # (not testing AFK here: the test stands still a lot)
		m.step(1.0 / 60.0, t)
		if until.is_valid() and until.call():
			return true
		OS.delay_msec(16)
	return false


func _mp2_setup(pname: String, at: Vector3) -> void:
	m.mode = "vrsim"
	m.sim_step = Callable()
	P.pname = pname
	_reset(at)
	_place(at + Vector3(0, 0.1, 0), 0.0)
	m.game.set_human(true)


func _mp2_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var g: Game = m.game
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	g.mode_idx = 0
	g.bot_count_idx = 1
	g.apply_bot_count()
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	# (hosting starts at 0 bots: this test plays with 3)
	res["hosting_starts_at_0_bots"] = g.bot_count() == 0
	g.bot_count_idx = 1
	g.apply_bot_count()
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	var box := {}
	# free play: they're on the scoreboard
	res["board_shows_them"] = _mp2_run(10.0, func() -> bool:
		box["av"] = net.avatars.get(s)
		return box["av"] != null and g.ents.has(box["av"]))
	var av: RemoteAvatar = box["av"]
	# Spore Tag needs 4 real players: START says so
	g.mode_idx = 1
	g._changed()
	m.ui.round_button("start")
	res["spore_tag_needs_4"] = g.state == "free" and m.ui.toast_text == "NEED 2 MORE PLAYERS"
	# 1. TAG with 3 bots
	g.mode_idx = 0
	g._changed()
	_mp2_run(1.0)
	m.ui.round_button("start")
	res["tag_round_starts"] = _mp2_run(8.0, func() -> bool: return g.state == "play")
	res["they_play"] = g.ents.has(av)
	# the dice pick them as IT (forced here), then they tag me on their screen
	for e in g.ents:
		if e.it:
			e.it = false
			e.set_status_look("")
	g._net({"e": "itnow", "k": g._k(av)})
	g.make_it(av)
	res["their_tag_on_me_counted"] = _mp2_run(20.0, func() -> bool: return P.it)
	res["reports_in"] = m.netgame.stats["reports"]
	# now I'm IT: once they're not immune, my own touch tags them back
	res["my_tag_on_them"] = _mp2_run(15.0, func() -> bool: return av.it)
	_mp2_run(2.0)
	# 2. LAVA RISE: they drop under the island and melt (their headset says so)
	m.ui.round_button("start")
	_mp2_run(1.0)
	g.mode_idx = 3
	g._changed()
	_mp2_run(1.0)
	m.ui.round_button("start")
	res["lava_round_starts"] = _mp2_run(8.0, func() -> bool: return g.state == "play")
	res["they_melt"] = _mp2_run(25.0, func() -> bool: return not av.alive)
	res["melt_how"] = av.out_how
	_mp2_run(2.0)
	m.ui.round_button("start")
	_mp2_run(1.0)
	# 3. ORB RUSH: they grab an orb on their screen, it's theirs
	g.mode_idx = 2
	g._changed()
	_mp2_run(1.0)
	m.ui.round_button("start")
	res["orb_round_starts"] = _mp2_run(8.0, func() -> bool: return g.state == "play")
	res["they_got_an_orb"] = _mp2_run(20.0, func() -> bool: return av.score > 0)
	_mp2_run(2.0)
	m.ui.round_button("start")
	# 4. the pickaxe: they pick it up (it's in their hand here) and dig
	res["they_hold_pick"] = _mp2_run(25.0, func() -> bool: return m.mining.other_holder == av)
	res["their_dig_shows"] = _mp2_run(10.0, func() -> bool: return m.mining.hits >= 1)
	res["they_drop_pick"] = _mp2_run(20.0, func() -> bool: return m.mining.other_holder == null)
	# 5. the wardrobe: their tag says so
	res["in_wardrobe_tag"] = _mp2_run(20.0, func() -> bool: return av.name_tag.text.ends_with("(In wardrobe)"))
	res["back_from_wardrobe"] = _mp2_run(20.0, func() -> bool: return not av.away)
	# 6. a glowshroom: in their hand, eaten, they turn purple and (while off in
	# a weird place) still stand where they were
	var gs: Glowshrooms = m.glowshrooms
	res["shroom_in_their_hand"] = _mp2_run(20.0, func() -> bool: return not gs.others_hold.is_empty())
	box["k"] = gs.others_hold.keys()[0] if not gs.others_hold.is_empty() else -1
	res["shroom_eaten"] = _mp2_run(15.0, func() -> bool: return box["k"] >= 0 and not gs.shrooms[box["k"]]["alive"])
	res["they_turn_purple"] = _mp2_run(10.0, func() -> bool: return av.tint > 0.5)
	box["at"] = av.body_pos
	_mp2_run(9.0)
	res["still_there_while_tripping_m"] = snappedf(av.body_pos.distance_to(box["at"]), 0.01)
	res["not_up_in_the_sky"] = av.body_pos.y < 20.0
	res["stats"] = m.netgame.stats.duplicate()
	res["log"] = m.netgame.ev_log.duplicate()
	_mp2_run(3.0)
	net.leave("")
	_mp2_run(1.0)
	res["my_bots_kept"] = m.bots[0].active and not m.bots[0].puppet
	return res


func _mp2_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var g: Game = m.game
	_mp2_setup("JOINY", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				box["mode"] = e[1]["mode"]
				return true
		return false)
	res["room_says_mode"] = box.get("mode", "")
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		res["status"] = net.status
		return res
	res["board_shows_host"] = _mp2_run(10.0, func() -> bool:
		box["host"] = net.avatars.get(0)
		return box["host"] != null and g.ents.has(box["host"]))
	var ha: RemoteAvatar = box["host"]
	res["host_bots_here"] = _mp2_run(10.0, func() -> bool:
		var n := 0
		for b in m.bots:
			if b.active and b.puppet and b.visible:
				n += 1
		return n == 3)
	var b0: Bot = null
	for b in m.bots:
		if b.active:
			b0 = b
			break
	var p0: Vector3 = b0.pos if b0 else Vector3.ZERO
	_mp2_run(2.0)
	res["host_bot_moves_m"] = snappedf(b0.pos.distance_to(p0), 0.01) if b0 else -1.0
	# 1. the host's TAG round
	res["tag_round_here"] = _mp2_run(40.0, func() -> bool: return g.state == "play" and g.mode()["id"] == "tag")
	res["i_play"] = g.ents.has(P)
	res["im_it"] = _mp2_run(15.0, func() -> bool: return P.it)
	_mp2_run(0.8)
	# run up to the host: heads touch, so on my screen that's a tag
	var hh: Vector3 = ha.cur.get("h", Vector3(0, 1.6, 15))
	_place(hh + Vector3(0, 0, 0.45), 0.0)
	res["my_tag_counted"] = _mp2_run(10.0, func() -> bool: return not P.it and ha.it)
	res["host_tagged_me_back"] = _mp2_run(15.0, func() -> bool: return P.it)
	# 2. LAVA RISE: drop under the island
	res["lava_round_here"] = _mp2_run(40.0, func() -> bool: return g.state == "play" and g.mode()["id"] == "lava")
	_mp2_run(1.5)
	res["lava_here_y"] = snappedf(g.lava_y, 0.01)
	_place(Vector3(14.0, -7.0, 15.0), 0.0)
	res["i_melted"] = _mp2_run(10.0, func() -> bool: return not P.alive)
	res["free_again"] = _mp2_run(20.0, func() -> bool: return g.state == "free")
	# 3. ORB RUSH: jump onto an orb
	res["orb_round_here"] = _mp2_run(40.0, func() -> bool: return g.state == "play" and g.mode()["id"] == "orbs")
	_mp2_run(0.5)
	var oi := -1
	for i in range(Game.ORB_COUNT):
		if g.orb_active[i] == 1:
			oi = i
			break
	res["orbs_here"] = oi >= 0
	if oi >= 0:
		_reset(g.orb_pos[oi] + Vector3(0, 0.1, 0))
		_place(g.orb_pos[oi] + Vector3(0, 0.1, 0), 0.0)
	res["my_orb_counted"] = _mp2_run(10.0, func() -> bool: return P.score > 0)
	res["free_again_2"] = _mp2_run(20.0, func() -> bool: return g.state == "free")
	# 4. pick up the pickaxe, take a swing at the rock, drop it
	_reset(_open(Vector3(2, 1.5, 9)))
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.78, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.45, -0.35)
	_place(Vector3(2, 0.95, 9), 0.0)
	_mp2_run(0.5)
	m.mining.pick.global_transform = Transform3D(Basis.IDENTITY, P.hands[1].pos + Vector3(0, 0, 0.15))
	m.mining.fake["1:grip"] = 1.0
	res["i_hold_pick"] = _mp2_run(3.0, func() -> bool: return m.mining.held == 1)
	_mp2_run(1.0)
	var rock := Vector3(0, -11.26, 18)
	m.mining.hit(rock, m.level.phys.normal_at(Mining.ISLAND_ROCK, rock.x, rock.y, rock.z))
	_mp2_run(2.0)
	m.mining.fake["1:grip"] = 0.0
	_mp2_run(3.0)
	# 5. into the wardrobe and back
	m.wardrobe.enter(false)
	_mp2_run(5.0)
	m.wardrobe.exit_room()
	_mp2_run(6.0)
	# 6. grab a glowshroom and eat it
	var gs: Glowshrooms = m.glowshrooms
	var sk := -1
	for k in range(gs.shrooms.size()):
		if gs.shrooms[k]["alive"] and not gs.others_hold.has(k):
			sk = k
			break
	if sk >= 0:
		var sp: Vector3 = gs.shrooms[sk]["pos"]
		_reset(sp + Vector3(0, 1.6, 0.3))
		_place(sp + Vector3(0, 1.0, 0.3), 0.0)
		P.hands[1].local = (sp + Vector3(0, 0.1, 0)) - P.rig_pos
		_mp2_run(1.0)
	res["i_hold_shroom"] = gs.held.has(sk) and sk >= 0
	P.hands[1].local = P.head_local + Vector3(0, -0.08, -0.07)
	res["i_ate_it"] = _mp2_run(5.0, func() -> bool: return gs.tripping)
	_mp2_run(12.0)
	res["stats"] = m.netgame.stats.duplicate()
	res["log"] = m.netgame.ev_log.duplicate()
	net.leave("")
	_mp2_run(1.5)
	res["left"] = net.mode == Net.OFFLINE
	# (back to our own bots: none, after a server)
	res["no_bots_after_a_server"] = not m.bots[0].puppet and not m.bots[0].active and m.game.bot_count() == 0
	return res


## V1.1.4 live, two copies (each with its own stamp, --idkey=...): the host
## plays the owner (a stand-in owner ID, shared through --ownerfile=PATH).
## The joiner first tries with a wrong stamp mark (kicked), then joins for
## real; the owner's ID stays hidden, the owner gives them MODERATOR, then
## bans them for a minute: their game "closes" and the board turns red.
func _mp3_owner_setup(owner_id: String) -> void:
	Roles.test_owner_id = owner_id


func _mp3_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	_mp3_owner_setup(m.identity.id)
	P.owned.append("owner_badge")
	m.roles.load_saved()
	res["i_am_owner"] = m.roles.is_owner
	var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.WRITE)
	f.store_string(m.identity.id)
	f.close()
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	# the joiner's first try has a wrong stamp mark: kicked, never in the room
	res["bad_stamp_kicked"] = _mp2_run(40.0, func() -> bool: return net.kicks > 0)
	res["bad_stamp_never_in"] = net.players.size() == 1
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	res["their_id_checked"] = Identity.is_id(str(net.players[s].get("pid", "")))
	res["their_id"] = str(net.players[s].get("pid", ""))
	_mp2_run(2.0)
	var av: RemoteAvatar = net.avatars.get(s)
	res["their_id_on_tag"] = av != null and av.id_tag.text == "Id: " + res["their_id"]
	# give them MODERATOR, then ban them for a minute
	m.rolegiver.target = s
	m.rolegiver._give("MODERATOR", "", {})
	_mp2_run(4.0)
	# (build 110) and let them see GUS, on top of it
	m.rolegiver.target = s
	m.rolegiver.press("GUS")
	res["they_see_gus"] = m.roles.is_developer and m.roles.sees_gus(str(net.players[s].get("pid", "")))
	_mp2_run(3.0)
	m.rolegiver.target = s
	m.rolegiver.typed = "1m"
	# (build 81) a reason has to be picked
	m.rolegiver.ban_reason = Roles.BAN_REASONS[1]
	m.rolegiver._ban()
	res["banned_one_left"] = _mp2_run(15.0, func() -> bool: return net.players.size() == 1)
	net.leave("")
	_mp2_run(1.0)
	P.owned.remove_at(P.owned.find("owner_badge"))
	Roles.test_owner_id = ""
	return res


func _mp3_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	_mp2_setup("JOINY", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.READ)
		if f:
			box["owner"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box.get("owner", ""))))
	_mp3_owner_setup(str(box.get("owner", "")))
	m.roles.load_saved()
	m.profile.set_value("roles", "pass", "")
	m.roles.ban = {}
	var quits := [0]
	m.roles.quit_fn = func() -> void: quits[0] += 1
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	# 1. a wrong stamp mark: the host kicks us
	net.test_bad_stamp = true
	net.join_room(box["id"])
	res["bad_stamp_kicked"] = _mp2_run(20.0, func() -> bool: return net.mode == Net.OFFLINE)
	net.test_bad_stamp = false
	_mp2_run(2.0)
	# 2. for real
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		res["status"] = net.status
		return res
	_mp2_run(2.0)
	var ha: RemoteAvatar = net.avatars.get(0)
	res["host_is_owner"] = bool(net.players[0].get("owner", false)) and ha != null and ha.is_owner
	res["owner_id_hidden"] = str(net.players[0].get("pid", "x")) == "" and ha != null and ha.id_tag.text == ""
	# the owner gives us MODERATOR (counts from our next start)
	res["got_moderator_pass"] = _mp2_run(20.0, func() -> bool:
		var pk = JSON.parse_string(str(m.profile.get_value("roles", "pass", "")))
		return typeof(pk) == TYPE_DICTIONARY and Roles.check_pass(pk, m.identity.id).get("role", "") == "MODERATOR")
	res["role_counts_next_start"] = m.roles.role.is_empty()
	m.roles.load_saved()
	res["next_start_moderator"] = m.roles.role_name() == "MODERATOR" and m.roles.can_test() and not m.roles.can("ban")
	# (build 110) and lets us see GUS: at once, and we're still a MODERATOR
	res["got_gus"] = _mp2_run(20.0, func() -> bool: return m.roles.gus)
	m.roles.load_saved()
	res["gus_and_still_moderator"] = m.roles.gus and m.roles.role_name() == "MODERATOR" and m.chatbot.mine()
	# then bans us for a minute: saved, the game "closes", the board turns red
	res["got_banned"] = _mp2_run(20.0, func() -> bool: return m.roles.ban_left() > 0.0)
	res["ban_left_s"] = snappedf(m.roles.ban_left(), 1.0)
	_mp2_run(2.0)
	res["game_closed"] = quits[0] > 0
	m.server_board.refresh()
	res["board_red"] = m.server_board.title.text == "You have been banned" and m.server_board.info_label.text.begins_with("You can not play until the ban expires") \
		and m.server_board.info_label.text.contains("Reason: Toxicity") and m.server_board.info_label.text.contains("Time: ")
	res["board_text"] = m.server_board.info_label.text
	net.leave("")
	_mp2_run(1.0)
	net.host_room(false)
	res["cant_host_while_banned"] = net.mode == Net.OFFLINE
	# tidy up the test profile
	m.roles.unban()
	m.profile.set_value("roles", "pass", "")
	m.profile.save(m.profile_path)
	Roles.test_owner_id = ""
	return res


## First launch name entry, then the WARDROBE (color + EXIT), plus saving.
## (build 98) On a computer: Enter agrees to the rules, then your name on the
## real keyboard.
func _real_keys(w: Wardrobe) -> bool:
	var was := [m.mode, m.desk_test, P.pname, m.clock, w.on_tos_agreed]
	m.mode = "desktop"
	m.desk_test = false
	w.on_tos_agreed = Callable()
	m.clock = maxf(m.clock, now) + 1.0
	var key := func(k: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = true
		m.clock += 0.3
		m._input(e)
	w.enter(true, true)
	key.call(KEY_TAB)
	var tabbed: bool = w.tos_tab == "MULTIPLAYER"
	w.tos_t0 = 0.0
	w.clock = 20.0
	key.call(KEY_ENTER)
	var named: bool = w.view == "name"
	w.typed = ""
	for k in [KEY_B, KEY_O, KEY_X, KEY_BACKSPACE, KEY_7]:
		key.call(k)
	var typed: String = w.typed
	key.call(KEY_ENTER)
	while w.looking >= 0.0:
		NameCheck.ready()
		m.clock += DT
		w.update(DT, m.clock)
	var ok: bool = tabbed and named and typed == "BO7" and P.pname == "BO7" and not w.active
	m.mode = was[0]
	m.desk_test = was[1]
	P.pname = was[2]
	now = maxf(now, m.clock) + 1.0
	m.clock = was[3]
	w.on_tos_agreed = was[4]
	return ok


## (build 98) A button that comes up under your hand waits till it's been away:
## BACK, and your hand stays there while the menu comes.
func _hand_stays(w: Wardrobe) -> bool:
	w.enter(false)
	_tap_key(w, "COLOR")
	var k: Dictionary = w.find_key("BACK")
	P.hands[1].local = P.rig_basis.inverse() * ((k["mesh"] as Node3D).global_position + w.panel.global_transform.basis.z * (Wardrobe.KEY_D * 0.5 + 0.02) - P.rig_pos)
	for i in range(40):
		P.update_room(DT, now)
		w.update(DT, now)
		now += DT
	var ok: bool = w.active and w.view == "menu"
	P.hands[1].local = Vector3(0.25, 0.9, -0.1)
	P.update_room(DT, now)
	w.exit_room()
	return ok


## (build 98) The new map's wardrobe: a room of its own with its own light,
## which is gone again outside; every button in reach, none over another, and
## none of them in front of you in the mirror.
func _new_wardrobe(w: Wardrobe) -> Dictionary:
	var lv: Level = m.level
	var res := {}
	var env: Environment = lv.env
	var was := [env.ambient_light_color, env.ambient_light_energy, lv.sun.visible, lv.sky_fill.visible, lv.ground_fill.visible]
	var owned := P.owned.duplicate()
	P.owned = PackedStringArray(Wardrobe.ITEMS.filter(func(q: String) -> bool: return q != "badge"))
	w.fin_hat_ok = true
	w.enter(false)
	res["its_own_light"] = w.own_light() and w.lights.visible and not lv.sun.visible
	var reach := true
	var apart := true
	var not_in_mirror := true
	for v in ["menu", "name", "color", "cosmetics", "tos"]:
		for t in (["HATS", "BADGES", "NAMETAGS"] if v == "cosmetics" else [""]):
			if t != "":
				w.tab = t
			w._show_view(v)
			var ks: Array = w.keys.filter(func(k) -> bool: return k["view"] == v and not k.get("hidden", false))
			for i in range(ks.size()):
				var a: Dictionary = ks[i]
				reach = reach and (a["mesh"] as Node3D).global_position.distance_to(P.head) < 0.85
				not_in_mirror = not_in_mirror and (a["mesh"] as VisualInstance3D).layers == Mirror.EYES_ONLY and (a["label"] as VisualInstance3D).layers == Mirror.EYES_ONLY
				for j in range(i):
					var b: Dictionary = ks[j]
					if absf(a["x"] - b["x"]) < (a["w"] + b["w"]) * 0.5 - 0.001 and absf(a["y"] - b["y"]) < (a["h"] + b["h"]) * 0.5 - 0.001:
						apart = false
						res["over_each_other"] = [a["id"], b["id"]]
			if t == "HATS":
				res["all_hats_on_two_shelves"] = ks.filter(func(k) -> bool: return str(k["id"]).begins_with("H:")).size() == 11 and w.shelves[1].visible and not w.shelves[0].visible
	# (its file is what the code makes: tools/map2/pack_wardrobe.gd was run)
	var kept_room: ArrayMesh = load(NewWardrobe.FILE)
	var fresh := NewWardrobe.make()
	res["file_up_to_date"] = kept_room.get_surface_count() == 3 and range(3).all(func(i: int) -> bool:
		return kept_room.surface_get_array_len(i) == fresh.surface_get_array_len(i) and kept_room.surface_get_array_index_len(i) == fresh.surface_get_array_index_len(i)) \
		and kept_room.get_aabb().is_equal_approx(fresh.get_aabb())
	res["triangles"] = range(3).reduce(func(n: int, i: int) -> int: return n + fresh.surface_get_array_index_len(i) / 3, 0)
	res["corners"] = range(3).reduce(func(n: int, i: int) -> int: return n + fresh.surface_get_array_len(i), 0)
	var t0 := Time.get_ticks_msec()
	var other := Wardrobe.new()
	m.add_child(other)
	other.setup(P, m.sfx, m.ui, m.fonts, func() -> void: pass, lv)
	res["takes_ms"] = Time.get_ticks_msec() - t0
	other.free()
	res["in_reach"] = reach
	res["none_over_another"] = apart
	res["not_in_front_of_you_in_the_mirror"] = not_in_mirror
	w.tab = "HATS"
	w.exit_room()
	P.owned = owned
	w.fin_hat_ok = false
	res["the_maps_light_is_back"] = was == [env.ambient_light_color, env.ambient_light_energy, lv.sun.visible, lv.sky_fill.visible, lv.ground_fill.visible] and not w.own_light()
	return res


func _wardrobe_check() -> Dictionary:
	var w: Wardrobe = m.wardrobe
	m.profile_path = "user://selftest_profile.cfg"
	var res := {}
	P.head_local = Vector3(0, 1.6, 0)
	P.head_basis_local = Basis.IDENTITY
	P.hands[0].local = Vector3(-0.25, 0.9, -0.1)
	P.hands[1].local = Vector3(0.25, 0.9, -0.1)
	P.needs_spawn = true
	P.pname = "YOU"
	w.enter(true)
	res["first_view"] = w.view
	for id in ["S", "H", "R", "M", "O", "N", "X"]:
		_tap_key(w, id)
	_tap_key(w, "DEL")
	_tap_key(w, "K")
	res["typed"] = w.typed
	_tap_key(w, "ENTER")
	res["name"] = P.pname
	res["left_room"] = not w.active and not P.room_mode
	_steps(0.3, func(_t): pass)
	res["spawned_on_island"] = P.head.y < 50.0 and not P.needs_spawn
	var before := P.head
	w.enter(false)
	res["wardrobe_view"] = w.view
	res["in_dark_room"] = P.head.distance_to(Wardrobe.ROOM_POS) < 0.01
	_tap_key(w, "COLOR")
	res["color_view"] = w.view
	_tap_key(w, "C3")
	res["color_idx"] = P.color_idx
	_tap_key(w, "BACK")
	_tap_key(w, "EXIT")
	res["exited"] = not w.active
	res["back_where_we_were"] = P.head.distance_to(before) < 0.05
	var cfg := ConfigFile.new()
	res["saved_to_disk"] = cfg.load(m.profile_path) == OK and cfg.get_value("player", "name", "") == "SHRMONK" and int(cfg.get_value("player", "color", -1)) == 3
	res["back_doesnt_press_exit"] = _hand_stays(w)
	res["types_on_a_real_keyboard"] = _real_keys(w)
	res.merge(_new_wardrobe(w))
	# the TOS: I AGREE is grey for 10 s, then agrees and goes on to the name
	var agreed := {"n": 0}
	var was_agreed: Callable = w.on_tos_agreed
	w.on_tos_agreed = func() -> void: agreed["n"] += 1
	w.enter(true, true)
	res["tos_first"] = w.view == "tos" and w.tos_label.text == Wardrobe.TOS_GAME
	_tap_key(w, "TOS:MULTI")
	res["tos_multi_tab"] = w.tos_tab == "MULTIPLAYER" and w.tos_label.text == Wardrobe.TOS_MULTI
	_tap_key(w, "AGREE")
	res["tos_agree_waits"] = agreed["n"] == 0 and w.view == "tos" and w.find_key("AGREE")["label"].text.begins_with("I AGREE (")
	for i in range(int(10.2 / DT)):
		w.update(DT, now)
		now += DT
	res["tos_agree_turns_green"] = w.find_key("AGREE")["label"].text == "I AGREE"
	_tap_key(w, "AGREE")
	res["tos_agreed_then_name"] = agreed["n"] == 1 and w.view == "name"
	w.on_tos_agreed = was_agreed
	_tap_key(w, "Z")
	_tap_key(w, "ENTER")
	res["tos_then_left_room"] = not w.active
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	return res


## A stand-in Worker for the SIGNED IN board: 10 players (the owner one of
## them), newest first; bans kept in `banned` (id -> hours, -1 forever).
func _si_worker(banned: Dictionary) -> Callable:
	var list := []
	for i in range(10):
		list.append({"id": "AB12CD34EF56A%03d" % i, "name": "P%d" % i, "color": i % 8 if i != 5 else -1,
			"first": "2026-12-%02dT10:00:00Z" % (12 - i), "me": i == 3})
	return func(url: String, body: Dictionary) -> Dictionary:
		if url.ends_with("/players"):
			var out := []
			for e in list:
				var d: Dictionary = e.duplicate()
				d["banned"] = banned.has(d["id"])
				d["until"] = banned.get(d["id"], 0)
				out.append(d)
			return {"net": true, "code": 200, "json": {"ok": true, "players": out}}
		if url.ends_with("/ban"):
			if body.get("unban", false):
				banned.erase(body["target"])
				# (build 77: the game's own ban lifted now, for /myban)
				banned["_lifted"] = 1797700005
			else:
				banned[body["target"]] = -1 if int(body.get("hours", 0)) == 0 else int(body["hours"])
			return {"net": true, "code": 200, "json": {"ok": true}}
		if url.ends_with("/myban"):
			# (build 77) your own ban, told; back: when it was last lifted
			banned["_told"] = [int(body.get("until", 0)), int(body.get("at", 0))]
			return {"net": true, "code": 200, "json": {"ok": true, "unbanned": int(banned.get("_lifted", 0))}}
		return {"net": true, "code": 404, "json": {}}


## The owner's SIGNED IN board (mod vents, the wall behind where you come
## in): only the owner; every player from the Worker's list (color, name,
## BAN, PlayFab ID, first signed in), 8 a page; BAN asks how long, then bans
## through the Worker; UNBAN; your color goes up with the candy canes; a
## banned account signing in: BANNED, and the game closes.
func _signedin_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var r: Roles = m.roles
	var pf: PlayFab = m.playfab
	var was_owner := r.is_owner
	var was_role: Dictionary = r.role
	# (build 77: only the owner's own headsets ban: this game stands in)
	var keep_tid := Roles.test_owner_id
	Roles.test_owner_id = m.identity.id
	var was := {"state": pf.state, "worker": pf.worker, "ticket": pf.ticket, "fake": pf.fake, "lb": pf.lb_next, "test": pf.test_run,
		"role_retry": pf.role_retry_at, "role_sent": pf.role_sent, "retry": pf.retry_at, "name_sent": pf.name_sent,
		"color_sent": pf.color_sent, "ban_check": pf.ban_check_at, "busy": pf.busy}
	var banned := {}
	pf.fake = _si_worker(banned)
	pf.state = "in"
	pf.worker = "https://w.example.workers.dev"
	pf.ticket = "T1"
	# a MODERATOR: no board
	r.is_owner = false
	r.role = {"role": "MODERATOR"}
	v._load_hall()
	res["not_for_moderators"] = v.si_board == null and not v.buttons.has("si_refresh")
	v._unload_hall()
	# the owner: on the wall behind where you come in, facing the room
	r.is_owner = true
	v._load_hall()
	v.update(DT, now)
	res["owner_board_behind"] = v.si_board != null and v.si_board.position.z > 1.5 \
		and (v.si_board.global_transform.basis * Vector3(0, 0, 1)).z < -0.9
	res["page_of_8_newest_first"] = v.si_shown.size() == 8 and v.si_shown[0] == "AB12CD34EF56A000" and v.si_shown[7] == "AB12CD34EF56A007"
	# (V2.8.0, build 73) no BAN buttons on this board any more
	res["no_ban_buttons"] = not v.buttons.keys().any(func(k): return str(k).begins_with("si_ban:")) \
		and not v.buttons.has("si_unban:AB12CD34EF56A001")
	res["day"] = Vents._day("2026-12-06T16:35:12Z") == "Dec 6, 2026"
	# PlayFab names without the 4 letters the game added to make them unique
	res["you_is_you"] = PlayFab.shown_name("YOU-NGEW") == "YOU" and PlayFab.shown_name("ENTITYVR-M326") == "ENTITYVR" \
		and PlayFab.shown_name("DEVELOPER") == "DEVELOPER" and PlayFab.shown_name("AB-K7M2") == "AB" and PlayFab.shown_name("-K7M2") == "-K7M2"
	v.press("si_next")
	res["page_2"] = v.si_shown == ["AB12CD34EF56A008", "AB12CD34EF56A009"]
	v.press("si_prev")
	# someone banned (their PlayFab account, through the Worker) still gets
	# UNBAN here, and it lets them back in
	pf.calls.clear()
	pf.ban_player("AB12CD34EF56A001", 24, false, "P1")
	v.update(DT, now)
	var bc: Array = pf.calls.filter(func(c): return str(c[0]).ends_with("/ban"))
	res["ban_sent_1d"] = bc.size() == 1 and bc[0][1].get("target") == "AB12CD34EF56A001" and int(bc[0][1].get("hours", -1)) == 24 \
		and banned.get("AB12CD34EF56A001", 0) == 24
	# (V2.8.0) it says so once the Worker answers (not before)
	res["says_banned_after"] = m.ui.toast_text == "Banned P1 for 1d"
	res["shows_unban"] = v.buttons.has("si_unban:AB12CD34EF56A001") and not v.buttons.has("si_ban:AB12CD34EF56A001")
	v.press("si_unban:AB12CD34EF56A001")
	v.update(DT, now)
	res["unbanned"] = not v.buttons.has("si_unban:AB12CD34EF56A001") and not v.buttons.has("si_ban:AB12CD34EF56A001") \
		and not banned.has("AB12CD34EF56A001")
	res["still_no_ban_buttons"] = not v.buttons.keys().any(func(k): return str(k).begins_with("si_ban:"))
	# (new buttons wait for your hand to come off first)
	res["new_buttons_wait"] = v.buttons.keys().filter(func(k): return str(k).begins_with("si_")).all(func(k): return v.buttons[k]["inside"] == [true, true])
	# (V2.8.0) the Worker says no: you're told why (and that its code is old)
	var keep_fake: Callable = pf.fake
	pf.fake = func(url: String, body: Dictionary) -> Dictionary:
		if url.ends_with("/ban"):
			return {"net": true, "code": 403, "json": {"ok": false, "problem": "only the owner"}}
		return keep_fake.call(url, body)
	pf.ban_player("AB12CD34EF56A005", 24, false, "P5")
	res["ban_refused_says_why"] = m.ui.toast_text.begins_with("Couldn't ban: only the owner") and m.ui.toast_text.contains("Cloudflare Worker")
	pf.fake = keep_fake
	# ...and not signed in yet: you're told that too
	pf.state = "signing_in"
	pf.ban_player("AB12CD34EF56A005", 24, false, "P5")
	res["not_signed_in_says_so"] = m.ui.toast_text == "Couldn't ban: PlayFab isn't signed in yet"
	pf.state = "in"
	# (build 77) a CO-DEVELOPER: the board with UNBAN (lifting works), but no banning
	var dev_pk := r.make_pass(m.identity.id, "CO-DEVELOPER")
	r.is_owner = false
	r.role = Roles.check_pass(dev_pk, m.identity.id)
	banned["AB12CD34EF56A002"] = 5
	v._unload_hall()
	v._load_hall()
	v.update(DT, now)
	var dev_sees_unban := v.si_board != null and v.buttons.has("si_unban:AB12CD34EF56A002")
	v.press("si_unban:AB12CD34EF56A002")
	v.update(DT, now)
	res["devs_unban_others"] = dev_sees_unban and not banned.has("AB12CD34EF56A002") and m.ui.toast_text == "UNBANNED"
	pf.calls.clear()
	pf.ban_player("AB12CD34EF56A004", 24, false, "P4")
	res["devs_cant_ban"] = pf.calls.is_empty() and m.ui.toast_text.begins_with("Couldn't ban: that's only for the owner") and not banned.has("AB12CD34EF56A004")
	r.is_owner = true
	r.role = {}
	v._unload_hall()
	res["gone_with_the_room"] = v.si_board == null
	# your color goes up with the candy canes (the Worker writes it on the list)
	pf.calls.clear()
	pf.update_leaderboard()
	res["color_sent"] = not pf.calls.is_empty() and int(pf.calls[-1][1].get("color", -1)) == P.color_idx
	# a banned account signing in: BANNED, and the game closes
	var was_quit: Callable = r.quit_fn
	var quits := [0]
	r.quit_fn = func() -> void: quits[0] += 1
	pf.fake = func(_url: String, _body: Dictionary) -> Dictionary:
		return {"net": true, "code": 400, "json": {"code": 400, "error": "AccountBanned", "errorCode": 1002,
			"errorMessage": "The account making this request is currently banned"}}
	pf.state = "off"
	pf.sign_in()
	res["banned_sign_in_closes_game"] = pf.state == "banned" and r.quit_at > 0.0 and pf.board_text() == "PlayFab: this account is banned"
	r.quit_at = -1.0
	# (V2.8.0) banned while already playing: the quiet check every 4 minutes
	# finds it, and the game closes
	pf.state = "in"
	pf.test_run = true
	pf.busy = false
	pf.retry_at = 0.0
	pf.role_retry_at = 1e9
	pf.name_sent = pf._want_name()
	pf.role_sent = pf.role_key()
	pf.myban_sent = pf.myban_key()
	pf.lb_next = 1e9
	pf.color_sent = P.color_idx
	pf.ban_check_at = now + PlayFab.BAN_CHECK
	var keep_has_name: bool = m.has_saved_name
	m.has_saved_name = true
	pf.calls.clear()
	pf.update(now + 10.0)
	var not_yet := pf.calls.is_empty() and pf.state == "in"
	pf.update(now + PlayFab.BAN_CHECK + 1.0)
	res["banned_while_playing_closes_game"] = not_yet and pf.state == "banned" and r.quit_at > 0.0 \
		and pf.calls.size() == 1 and str(pf.calls[0][0]).ends_with("Client/LoginWithCustomID") and pf.calls[0][1].get("CreateAccount") == false
	# (build 77) banned by the owner's BAN (in this game): it's told to the
	# Worker for the SIGNED IN board, and once UNBAN is pressed there, the
	# game hears it and the ban's gone
	pf.state = "in"
	pf.fake = _si_worker(banned)
	banned.erase("_lifted")
	var keep_ban: Dictionary = r.ban
	r.ban = {"until": 1797700000 + 86400, "at": 1797700000, "left": 86400.0}
	m.identity.test_net_now = 1797700000.0 + 60.0
	pf.busy = false
	pf.retry_at = 0.0
	pf.calls.clear()
	pf.update(now + PlayFab.BAN_CHECK * 0.5)
	var told: Array = banned.get("_told", [])
	res["ban_told_to_the_worker"] = told == [1797700000 + 86400, 1797700000] and not r.ban.is_empty()
	banned["_lifted"] = 1797700005
	pf.busy = false
	pf.update(now + PlayFab.BAN_CHECK * 0.5 + PlayFab.MYBAN_EVERY + 1.0)
	res["unban_reaches_this_game"] = r.ban.is_empty() and m.ui.toast_text == "You were unbanned!"
	pf.busy = false
	pf.update(now + PlayFab.BAN_CHECK * 0.5 + PlayFab.MYBAN_EVERY + 2.0)
	res["then_told_its_gone"] = banned.get("_told", []) == [0, 0]
	m.identity.test_net_now = 0.0
	r.ban = keep_ban
	m.has_saved_name = keep_has_name
	r.quit_at = -1.0
	r.quit_fn = was_quit
	# (tidy up)
	pf.state = was["state"]
	pf.worker = was["worker"]
	pf.ticket = was["ticket"]
	pf.fake = was["fake"]
	pf.lb_next = was["lb"]
	pf.test_run = was["test"]
	pf.role_retry_at = was["role_retry"]
	pf.role_sent = was["role_sent"]
	pf.retry_at = was["retry"]
	pf.name_sent = was["name_sent"]
	pf.color_sent = was["color_sent"]
	pf.ban_check_at = was["ban_check"]
	pf.busy = was["busy"]
	pf.players_list.clear()
	pf.players_state = ""
	pf.myban_sent = "?"
	r.is_owner = was_owner
	r.role = was_role
	Roles.test_owner_id = keep_tid
	return res


## Pickles' JAR OF PICKLES: the model (9 parts, 20 cm tall); only for the owner
## and Pickles (their PlayFab ID, hashed); Pickles without a mod rank gets into
## the vents with only the PICKLES BOARD; held like a cup against the palm;
## the host keeps it on for them (nobody else); other players see it.
func _pickles_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var r: Roles = m.roles
	var pf: PlayFab = m.playfab
	var net: Net = m.net
	var was_owner := r.is_owner
	var was_role: Dictionary = r.role
	var was_pf := pf.playfab_id
	var was_hash := v.pickles_pf
	var mesh: ArrayMesh = load(DeathLook.PICKLE_JAR)
	var ab := mesh.get_aabb()
	res["jar_model"] = mesh.get_surface_count() == 9 and absf(ab.size.y - 0.2) < 0.005 and ab.size.x < 0.14
	# (build 85) the two test players named BOBBY aren't listed; others are
	res["test_bobbys_left_out"] = PlayFab.test_player("BOBBY", "2026-12-23T03:25:11.123Z") and not PlayFab.test_player("BOBBY", "2026-12-20T03:25:11.123Z") \
		and not PlayFab.test_player("BOBBY", "2026-12-24T18:00:00Z") and not PlayFab.test_player("PIP", "2026-12-23T03:25:11.123Z") and not PlayFab.test_player("BOBBY", "")
	# somebody else: no board, no jar, no vents
	r.is_owner = false
	r.role = {}
	v.pickles_pf = "TESTPICKLES".sha256_text()
	pf.playfab_id = "SOMEONEELSE"
	res["not_for_others"] = not v.pickles_ok() and not v.may_enter()
	v.press("pickles")
	res["others_cant_equip"] = v.item == ""
	# Pickles (by PlayFab ID), no mod rank: let in, with only the PICKLES BOARD
	pf.playfab_id = "TESTPICKLES"
	res["pickles_recognized"] = v.is_pickles() and v.pickles_ok() and v.may_enter()
	v.enter()
	res["pickles_let_in"] = v.inside and v.buttons.has("pickles") and not v.buttons.has("death") and not v.buttons.has("under") \
		and v.buttons.has("exit")
	v.press("pickles")
	res["jar_in_hand"] = v.item == Vents.PICKLES and v.held != null and v.held.name == "PickleJar" \
		and (v.buttons["pickles"]["label"] as Label3D).text == "JAR OF PICKLES (ON)"
	var jm: MeshInstance3D = v.held.get_child(0) if v.held else null
	res["held_like_a_cup"] = jm != null and (jm.basis * Vector3.UP).distance_to(Vector3(0, 0, -1)) < 0.01 and jm.position.x < -0.05
	# the model's pictures: bumpy skin on the pickles, frosted glass
	var tex := {}
	if jm:
		for i in range(jm.mesh.get_surface_count()):
			var mat := jm.get_surface_override_material(i) as StandardMaterial3D
			tex[jm.mesh.surface_get_name(i)] = mat.albedo_texture.resource_path if mat and mat.albedo_texture else ""
	res["jar_pictures"] = tex.get("Glass", "") == DeathLook.PICKLE_GLASS and tex.get("Sphere", "") == DeathLook.PICKLE_SKIN \
		and tex.get("Sphere_003", "") == DeathLook.PICKLE_SKIN and tex.get("top", "") == ""
	v.update(DT, now)
	res["pickles_keeps_it"] = v.item == Vents.PICKLES and v.inside
	res["profile_says_pickles"] = bool(net._profile_fields().get("pk", false)) and net._profile_fields().get("item") == Vents.PICKLES
	# not Pickles any more: the jar goes, and so do they (out of the vents)
	pf.playfab_id = "SOMEONEELSE"
	v.update(DT, now + 0.1)
	res["jar_goes_for_others"] = v.item == "" and not v.inside
	# the owner (their own headset): both boards
	r.is_owner = true
	var keep_oid := Roles.test_owner_id
	Roles.test_owner_id = m.identity.id
	v._load_hall()
	res["owner_both_boards"] = v.buttons.has("pickles") and v.buttons.has("death") and v.buttons.has("under")
	v._unload_hall()
	Roles.test_owner_id = keep_oid
	# (V2.8.0, build 73) his in-game ID is his too (not just his PlayFab ID);
	# DEVELOPERs don't get his jar
	r.is_owner = false
	r.role = {"role": "DEVELOPER"}
	pf.playfab_id = "SOMEONEELSE"
	var keep_pid := Roles.test_pickles_id
	Roles.test_pickles_id = m.identity.id
	var by_game_id: bool = v.is_pickles() and v.pickles_ok()
	Roles.test_pickles_id = keep_pid
	res["pickles_by_game_id_devs_not"] = by_game_id and not v.pickles_ok() and not v.spirit_ok()
	r.role = was_role
	r.is_owner = true
	# the host: keeps the jar on for Pickles' game, not for anyone else
	var p := {"name": "PK", "color": 1, "pid": "K7M2X9QP4RT8ZB3WN6HD", "owned": []}
	net._apply_profile(p, {"name": "PK", "item": Vents.PICKLES, "pk": true})
	res["host_keeps_pickles_jar"] = p["item"] == Vents.PICKLES
	var q := {"name": "RANDO", "color": 1, "pid": "Q5HW2N8YD3RJ6KP4TZ9C", "owned": []}
	net._apply_profile(q, {"name": "RANDO", "item": Vents.PICKLES})
	res["host_drops_anyone_elses"] = q["item"] == ""
	# multiplayer version 1.10.0 (V2.8.0: every game in a room knows PICKLES
	# is an owner and who the developer is): only the same one plays together
	# (older games sent a number)
	res["multiplayer_version"] = Net.PROTO == "P2-2" and not Net.same_version("1.18.0") and not Net.same_version("1.18.0-new") and Net.same_version("P2-2") and not Net.same_version("1.17.0") and not Net.same_version("1.7.9") \
		and not Net.same_version(4) and not Net.same_version(4.0) and not Net.same_version("1.76") and not Net.same_version("1.75")
	# the host hides Pickles (no mod rank) only while they're really in the vents room
	var in_room := {"pickles": true, "pose": {"h": Vents.HALL + Vector3(1.0, 0.9, -0.5)}}
	var on_island := {"pickles": true, "pose": {"h": Vector3(0, 1.5, 15)}}
	var not_them := {"pickles": false, "pose": {"h": Vents.HALL + Vector3(1.0, 0.9, -0.5)}}
	res["pickles_hidden_in_vents"] = Net._pickles_in_hall(in_room) and not Net._pickles_in_hall(on_island) \
		and not Net._pickles_in_hall(not_them)
	# everyone else sees it in their hand
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_vent_look(false, Vents.PICKLES)
	res["others_see_it"] = av.item_node != null and av.item_node.name == "PickleJar"
	av.queue_free()
	# (tidy up)
	v.set_item("")
	r.is_owner = was_owner
	r.role = was_role
	pf.playfab_id = was_pf
	v.pickles_pf = was_hash
	return res


## V2.0's sounds: the new main song plays in place of the wind (its
## Christmas version at Christmas), it loops, both versions match, and every
## sound effect is there.
func _audio_check() -> Dictionary:
	var res := {}
	var music: AudioStream = m.sfx.wind.stream
	res["song_plays_and_loops"] = music is AudioStreamOggVorbis and (music as AudioStreamOggVorbis).loop \
		and absf(music.get_length() - 60.0) < 0.5
	var ms: AudioStream = load("res://data/sfx/main_music.ogg")
	var xs: AudioStream = load("res://data/sfx/xmas_music.ogg")
	res["both_versions"] = ms != null and xs != null and absf(ms.get_length() - xs.get_length()) < 0.1
	res["all_sounds_there"] = Sfx.NAMES.all(func(n): return m.sfx.streams.has(n))
	# (P2's are layered, so they ring longer than V2.0's: the lava hit 0.75 s before)
	res["new_sounds"] = (m.sfx.streams["sizzle"] as AudioStream).get_length() > 1.3 and (m.sfx.streams["tap_crystal"] as AudioStream).get_length() > 0.9 and (m.sfx.streams["chomp"] as AudioStream).get_length() > 0.8
	# (P2) versions: every one there, a different one each time, all of a kind
	# about as loud
	var sx: Sfx = m.sfx
	res["every_version_there"] = Array(Sfx.files()).all(func(n: String) -> bool: return ResourceLoader.exists("res://data/sfx/%s.ogg" % n)) and Sfx.VERSIONS.keys().all(func(n: String) -> bool: return sx.kinds[n].size() == Sfx.VERSIONS[n])
	var twice := false
	var seen_v := {}
	var before: AudioStream = null
	for i in range(60):
		var v := sx.version("sizzle")
		twice = twice or v == before
		before = v
		seen_v[v] = true
	res["never_the_same_twice_in_a_row"] = not twice and seen_v.size() == 4
	res["one_version_ones_too"] = sx.version("beep") == sx.streams["beep"] and sx.streams.has("fatal")
	return res


## V2.0's fuzz: the new body (same size, fluffy), eyes centered for blinks,
## left and right paws (mirrors of each other, fingers below the palm), arms
## with elbows (bent when the hand is near, straight when far), and mouths
## that open while someone talks (others by their voice, yours in the mirror).
func _fuzz_check() -> Dictionary:
	var res := {}
	var ms: Dictionary = m.level.meshes
	res["new_meshes"] = ["bot_body", "bot_eyes", "fuzz_mouth", "player_mitt_r", "player_mitt_l", "player_thumb",
		"player_arm", "fuzz_joint", "bot_hand"].all(func(k): return ms.has(k))
	var body: ArrayMesh = ms["bot_body"]
	var ab := body.get_aabb()
	res["same_size_fluffy_body"] = absf(ab.size.y - 0.72) < 0.08 and ab.size.x < 0.82 and body.get_faces().size() / 3 >= 1000
	var eb := (ms["bot_eyes"] as ArrayMesh).get_aabb()
	res["eyes_centered_for_blinks"] = absf(eb.get_center().y) < 0.03 and eb.position.z > 0.2 and eb.size.x > 0.3
	var rb := (ms["player_mitt_r"] as ArrayMesh).get_aabb()
	var lb := (ms["player_mitt_l"] as ArrayMesh).get_aabb()
	res["paws_mirror_each_other"] = absf(rb.position.x + lb.end.x) < 0.002 and absf(rb.size.y - lb.size.y) < 0.002
	res["fingers_below_the_palm"] = rb.position.y < -0.08 and rb.end.y < 0.07
	# elbows
	var sh := Vector3(0, 1, 0)
	var near := Vector3(0.0, 0.75, 0.3)
	var e := FuzzModel.elbow(sh, near, Vector3.DOWN)
	res["elbow_bends_when_near"] = e.y < (sh.y + near.y) * 0.5 - 0.05
	var far := Vector3(0, 1, 0.95)
	res["straight_when_far"] = FuzzModel.elbow(sh, far, Vector3.DOWN).distance_to((sh + far) * 0.5) < 0.001
	# someone else's fuzz: an elbow on each arm, and a mouth that talks
	var av := RemoteAvatar.new()
	m.net.avatars_root.add_child(av)
	av.setup(ms, m.fonts, m.level.phys, null)
	res["arms_have_elbows"] = av.arms.all(func(a): return a.get_node_or_null("Forearm") != null and a.get_node_or_null("Elbow") != null)
	# three fingers in all: the paw, and no thumb
	var no_thumb := func(n: Node) -> bool:
		return not n.get_children().any(func(c): return c is MeshInstance3D and (c as MeshInstance3D).mesh == ms["player_thumb"])
	res["three_fingers_no_thumb"] = no_thumb.call(av.hands[0]) and no_thumb.call(av.hands[1]) and no_thumb.call(P.hands[0].node) \
		and no_thumb.call(P.hands[1].node) and (av.hands[0].get_child(0) as MeshInstance3D).mesh == ms["player_mitt_l"]
	# (build 90) the shrmonks too: with a thumb on one side they had four
	var bh := (ms["bot_hand"] as ArrayMesh).get_aabb()
	res["bots_three_fingers"] = absf(bh.position.x + bh.end.x) < 0.004
	# (build 90) no holes in them: every edge has a triangle on both its sides
	var open_edges := {}
	for n in ["bot_hand", "player_mitt_l", "player_mitt_r", "player_thumb"]:
		var pts: PackedVector3Array = (ms[n] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var idx = (ms[n] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var edges := {}
		var count := (idx as PackedInt32Array).size() if idx != null else pts.size()
		for i in range(0, count - 2, 3):
			var tri := []
			for k in range(3):
				var v: Vector3 = pts[idx[i + k]] if idx != null else pts[i + k]
				tri.append(Vector3i((v * 20000.0).round()))
			if tri[0] == tri[1] or tri[1] == tri[2] or tri[0] == tri[2]:
				continue
			for k in range(3):
				var a: Vector3i = tri[k]
				var b: Vector3i = tri[(k + 1) % 3]
				edges[[a, b]] = int(edges.get([a, b], 0)) + 1
				edges[[b, a]] = int(edges.get([b, a], 0)) - 1
		var bad := 0
		for q in edges:
			if edges[q] != 0:
				bad += 1
		if bad > 0:
			open_edges[n] = bad
	res["no_holes_in_hands"] = open_edges.is_empty()
	if not open_edges.is_empty():
		res["open_edges"] = open_edges
	var hd := Vector3(0, 1.4, 0)
	for k in range(4):
		av.push_pose(100.0 + k * 0.05, {"h": hd, "hq": Quaternion.IDENTITY, "l": hd + Vector3(-0.3, -0.35, -0.2),
			"lq": Quaternion.IDENTITY, "r": hd + Vector3(0.3, -0.35, -0.2), "rq": Quaternion.IDENTITY})
	av.update(0.016, 100.3)
	var ball := av.arms[1].get_node("Elbow") as Node3D
	var fore := av.arms[1].get_node("Forearm") as Node3D
	res["elbow_between_shoulder_and_hand"] = ball.global_position.y < hd.y - 0.1 and fore.global_position.distance_to(ball.global_position) < 0.001
	res["mouth_shut_quiet"] = av.mouth_node != null and absf(av.mouth_node.scale.y - 1.0) < 0.05 and av.mouth_node.position == FuzzModel.MOUTH_AT
	av.set_talk(VoiceChat.talk_open_of(0.1), 100.31)
	for k in range(4):
		av.update(0.016, 100.32 + k * 0.01)
	res["mouth_opens_talking"] = av.mouth_node.scale.y > 1.4
	for k in range(10):
		av.update(0.016, 101.0 + k * 0.02)
	res["mouth_closes_after"] = av.mouth_node.scale.y < 1.05
	res["voice_to_mouth"] = VoiceChat.talk_open_of(0.0) == 0.0 and VoiceChat.talk_open_of(0.1) == 1.0 and VoiceChat.talk_open_of(0.03) > 0.0
	av.queue_free()
	# your mirror self: your voice opens your mouth
	P.talk = 1.0
	for k in range(4):
		P.update_visuals()
	res["mirror_mouth_talks"] = P.mouth_node != null and P.mouth_node.scale.y > 1.4
	P.talk = 0.0
	for k in range(10):
		P.update_visuals()
	res["mirror_mouth_shuts"] = P.mouth_node.scale.y < 1.05
	# the fur: soft edges and the fur's light and dark
	var fm := Level.fur(Color.RED)
	res["fur_material"] = fm.rim_enabled and fm.vertex_color_use_as_albedo and fm.albedo_color == Color.RED
	return res


## spiritB's two bananas (THE BANANA, the SMILING BANANA, from the Prisma3D
## models: boxes in 5 colors, 22 cm tall); only for the owner and spiritB
## (their PlayFab ID, hashed); spiritB without a mod rank gets into the vents
## with only the SPIRITB BOARD; held like the jar; the host keeps it on for
## them (nobody else); other players see it.
func _spirit_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var r: Roles = m.roles
	var pf: PlayFab = m.playfab
	var net: Net = m.net
	var was_owner := r.is_owner
	var was_role: Dictionary = r.role
	var was_pf := pf.playfab_id
	var was_hash := v.spirit_pf
	var was_sid := v.spirit_id
	var ok_models := true
	for id in Vents.BANANAS:
		var mesh: ArrayMesh = load(DeathLook.BANANA_MODELS[id])
		var ab := mesh.get_aabb()
		var names := range(mesh.get_surface_count()).map(func(i): return mesh.surface_get_name(i))
		ok_models = ok_models and names == ["dark", "yellow", "red", "white", "stem"] and absf(ab.size.y - 0.22) < 0.005 \
			and ab.size.x < 0.24 and ab.size.z < 0.1
	res["banana_models"] = ok_models and Vents.BANANAS.size() == 2
	res["real_spiritb_id_hashed"] = v.spirit_pf == "78f59adeaa6923b9c0d47ffff94383d60a2cb46e9e8628a49c760b6866cee96a" \
		and v.spirit_id == "7e9af11dd885543d8b6787264d4d8ca6cfc78eccffcd138297a8ebcf74fd39af"
	# somebody else: no board, no bananas, no vents
	r.is_owner = false
	r.role = {}
	v.spirit_pf = "TESTSPIRIT".sha256_text()
	v.spirit_id = "W6HD9QP4RT8ZB3NK7M2X".sha256_text()
	pf.playfab_id = "SOMEONEELSE"
	res["not_for_others"] = not v.spirit_ok() and not v.may_enter()
	v.press("banana")
	res["others_cant_equip"] = v.item == ""
	# spiritB (by PlayFab ID), no mod rank: let in, with only the SPIRITB BOARD
	pf.playfab_id = "TESTSPIRIT"
	res["spirit_recognized"] = v.is_spirit() and v.spirit_ok() and v.may_enter() and not v.is_pickles()
	v.enter()
	res["spirit_let_in"] = v.inside and v.buttons.has("banana") and v.buttons.has("banana_smile") and not v.buttons.has("death") \
		and not v.buttons.has("pickles") and not v.buttons.has("under") and v.buttons.has("exit")
	v.press("banana_smile")
	res["banana_in_hand"] = v.item == "banana_smile" and v.held != null and v.held.name == "Banana" \
		and (v.buttons["banana_smile"]["label"] as Label3D).text == "SMILING BANANA (ON)" \
		and (v.buttons["banana"]["label"] as Label3D).text == "THE BANANA"
	var bm: MeshInstance3D = v.held.get_child(0) if v.held else null
	res["held_like_the_jar"] = bm != null and (bm.basis * Vector3.UP).distance_to(Vector3(0, 0, -1)) < 0.01 and bm.position.x < -0.03 \
		and bm.mesh.resource_path == DeathLook.BANANA_MODELS["banana_smile"]
	var cols := []
	if bm:
		for i in range(bm.mesh.get_surface_count()):
			cols.append((bm.get_surface_override_material(i) as StandardMaterial3D).albedo_color.to_html(false))
	res["banana_colors"] = cols.size() == 5 and cols[1] == DeathLook.BANANA_COLORS["yellow"].to_html(false) \
		and cols[2] == DeathLook.BANANA_COLORS["red"].to_html(false)
	v.press("banana")
	res["swap_to_the_other"] = v.item == "banana" and v.held != null and (v.held.get_child(0) as MeshInstance3D).mesh.resource_path == DeathLook.BANANA_MODELS["banana"]
	v.update(DT, now)
	res["spirit_keeps_it"] = v.item == "banana" and v.inside
	res["profile_says_spirit"] = bool(net._profile_fields().get("sb", false)) and not bool(net._profile_fields().get("pk", true)) \
		and net._profile_fields().get("item") == "banana"
	v.press("banana")
	res["press_again_takes_it_off"] = v.item == "" and v.held == null
	v.press("banana")
	# not spiritB any more: the banana goes, and so do they (out of the vents)
	pf.playfab_id = "SOMEONEELSE"
	v.update(DT, now + 0.1)
	res["banana_goes_for_others"] = v.item == "" and not v.inside
	# the owner (their own headset): all three boards; PICKLES, an owner
	# too, doesn't get spiritB's
	r.is_owner = true
	var keep_oid := Roles.test_owner_id
	Roles.test_owner_id = m.identity.id
	v._load_hall()
	res["owner_all_boards"] = v.buttons.has("banana") and v.buttons.has("banana_smile") and v.buttons.has("pickles") \
		and v.buttons.has("death") and v.buttons.has("under")
	v._unload_hall()
	Roles.test_owner_id = keep_oid
	var keep_pid := Roles.test_pickles_id
	Roles.test_pickles_id = m.identity.id
	res["pickles_no_bananas"] = not v.spirit_ok() and v.pickles_ok()
	Roles.test_pickles_id = keep_pid
	# the host: keeps a banana on for spiritB's game and the owner's, not for anyone else
	var p := {"name": "SB", "color": 1, "pid": "K7M2X9QP4RT8ZB3WN6HD", "owned": []}
	net._apply_profile(p, {"name": "SB", "item": "banana_smile", "sb": true})
	res["host_keeps_spirit_banana"] = p["item"] == "banana_smile" and bool(p["spirit"])
	var q := {"name": "RANDO", "color": 1, "pid": "Q5HW2N8YD3RJ6KP4TZ9C", "owned": []}
	net._apply_profile(q, {"name": "RANDO", "item": "banana"})
	res["host_drops_anyone_elses"] = q["item"] == ""
	# (spiritB by their checked in-game ID, even without saying so)
	var sid := {"name": "SB2", "color": 1, "pid": "W6HD9QP4RT8ZB3NK7M2X", "owned": []}
	net._apply_profile(sid, {"name": "SB2", "item": "banana"})
	res["host_knows_spirit_by_game_id"] = sid["item"] == "banana" and bool(sid["spirit"])
	# spiritB's own game by its in-game ID (no PlayFab sign-in)
	pf.playfab_id = ""
	v.spirit_id = m.identity.id.sha256_text()
	res["spirit_by_game_id"] = v.is_spirit() and v.spirit_ok() and bool(net._profile_fields().get("sb", false))
	v.spirit_id = "W6HD9QP4RT8ZB3NK7M2X".sha256_text()
	res["not_spirit_otherwise"] = not v.is_spirit()
	var pk := {"name": "PK", "color": 1, "pid": "Z9QP4RT8ZB3WN6HDK7M2", "owned": []}
	net._apply_profile(pk, {"name": "PK", "item": "banana", "pk": true})
	res["pickles_cant_have_it"] = pk["item"] == ""
	# (multiplayer version 1.10.0 since V2.8.0; older games just don't show it)
	res["multiplayer_version"] = Net.PROTO == "P2-2"
	# the host hides spiritB (no mod rank) only while they're really in the vents room
	var in_room := {"spirit": true, "pose": {"h": Vents.HALL + Vector3(1.0, 0.9, -0.5)}}
	var on_island := {"spirit": true, "pose": {"h": Vector3(0, 1.5, 15)}}
	res["spirit_hidden_in_vents"] = Net._pickles_in_hall(in_room) and not Net._pickles_in_hall(on_island)
	# everyone else sees it in their hand
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_vent_look(false, "banana_smile")
	res["others_see_it"] = av.item_node != null and av.item_node.name == "Banana"
	av.queue_free()
	# (tidy up)
	v.set_item("")
	r.is_owner = was_owner
	r.role = was_role
	pf.playfab_id = was_pf
	v.spirit_pf = was_hash
	v.spirit_id = was_sid
	return res


## (SteamVR copy) VR on computers: the SteamVR copy keeps OpenXR on (the
## keyboard copies turn it off with their own tag, "noxr": every computer
## has the "pc" tag, so turning it off for "pc" turned it off for SteamVR
## too), real OpenGL (VR can't use ANGLE), and the controllers SteamVR uses
## have their buttons (Index: the menu on the left trackpad, its system
## button is SteamVR's).
## (REAL SCRAMBLE, the SteamVR copy) the graphics card check, the setting on
## its own page at the very end, BLOCKED, the warning, and what it opens.
func _real_check() -> Dictionary:
	var res := {}
	var G = load("res://scripts/real/real_gate.gd")
	var yes := ["NVIDIA GeForce GTX 1080 Ti", "NVIDIA GeForce GTX 1080 Ti/PCIe/SSE2", "NVIDIA GeForce RTX 2070", "NVIDIA GeForce RTX 2080 SUPER",
		"NVIDIA GeForce RTX 3060", "NVIDIA GeForce RTX 3060 Ti", "NVIDIA GeForce RTX 3070 Laptop GPU", "NVIDIA GeForce RTX 3090", "NVIDIA GeForce RTX 4060",
		"NVIDIA GeForce RTX 4060 Laptop GPU", "NVIDIA GeForce RTX 4070 SUPER", "NVIDIA GeForce RTX 4090", "NVIDIA GeForce RTX 5050", "NVIDIA GeForce RTX 5070 Ti",
		"NVIDIA TITAN Xp", "NVIDIA TITAN RTX", "NVIDIA RTX A4000", "NVIDIA RTX 6000 Ada Generation", "AMD Radeon RX 5700 XT", "AMD Radeon RX 6600 XT",
		"AMD Radeon RX 6700 XT", "AMD Radeon RX 7600", "AMD Radeon RX 7900 XTX", "AMD Radeon RX 9070 XT", "AMD Radeon VII", "Intel(R) Arc(TM) A770 Graphics", "Intel(R) Arc(TM) B580 Graphics",
		"ANGLE (NVIDIA, NVIDIA GeForce GTX 1080 Ti (0x00001B06) Direct3D11 vs_5_0 ps_5_0, D3D11)"]
	var no := ["NVIDIA GeForce GTX 1080", "NVIDIA GeForce GTX 1070 Ti", "NVIDIA GeForce GTX 1060 6GB", "NVIDIA GeForce GTX 1050 Ti", "NVIDIA GeForce GTX 1650", "NVIDIA GeForce GTX 1660 SUPER",
		"NVIDIA GeForce GTX 980 Ti", "NVIDIA GeForce RTX 2060", "NVIDIA GeForce RTX 3050", "NVIDIA GeForce RTX 3050 Laptop GPU", "NVIDIA GeForce RTX 3060 Laptop GPU", "NVIDIA GeForce RTX 4050 Laptop GPU",
		"NVIDIA GeForce RTX 2070 with Max-Q Design", "NVIDIA GeForce MX450", "NVIDIA GeForce GT 1030", "AMD Radeon RX 580", "AMD Radeon RX Vega 64", "AMD Radeon RX 6500 XT", "AMD Radeon RX 6600", "AMD Radeon RX 5700",
		"AMD Radeon(TM) Graphics", "AMD Radeon 780M Graphics", "Intel(R) UHD Graphics 630", "Intel(R) Iris(R) Xe Graphics", "Intel(R) Arc(TM) A380 Graphics", "llvmpipe (LLVM 19.1.7, 256 bits)", ""]
	var wrong := []
	for n in yes:
		if not G.good(G.clean(n)):
			wrong.append("should pass: " + n)
	for n in no:
		if G.good(G.clean(n)):
			wrong.append("should not: " + n)
	res["graphics_cards"] = wrong.is_empty()
	if not wrong.is_empty():
		res["wrong"] = wrong
	# the setting: the very last one, on the last page
	var last: Array = Settings.SVR_ROWS[Settings.SVR_ROWS.size() - 1]
	res["very_last_setting"] = last[0] == "REAL SCRAMBLE" and Settings.SVR_PAGE_OF["real"] == Settings.SVR_PAGES - 1 and Settings.SVR_DEFAULTS["real"] == 0
	var was_path: String = m.profile_path
	var was_args: PackedStringArray = m.args
	var was_svr: bool = m.steamvr
	var was_gate = m.real_gate
	m.profile_path = "user://selftest_real.cfg"
	m.steamvr = true
	var gate = G.new()
	m.add_child(gate)
	gate.setup(m)
	gate.dry = true
	m.real_gate = gate
	var st: Settings = m.settings
	if st.open:
		st.toggle()
	if st.panel:
		st.panel.queue_free()
		st.panel = null
	st.toggle()
	st.select_tab(st.built_tabs.find(Settings.SVR_TAB))
	var first: bool = st.svr_page == 0 and (st.svr_pages[0] as Node3D).visible and not (st.svr_pages[1] as Node3D).visible
	# the > arrow, touched with a hand
	var at: Vector3 = st.panel.global_transform * Vector3(Settings.SVR_ARROW_X, Settings.SVR_ARROW_Y, 0.0)
	st.fake_hands = [st.panel.global_transform * Vector3(0, 0, 0.5), at]
	st.svr_cool = 0.0
	st.update(0.016, 50.0)
	res["pages_turn"] = first and st.svr_page == 1 and (st.svr_pages[1] as Node3D).visible and st.svr_page_label.text == "PAGE 2 / 2"
	st.fake_hands = []
	# BRIGHTNESS: slid with a hand, the middle is normal, saved, and it's
	# above REAL SCRAMBLE
	var lv_env: Environment = m.level.env
	var bx := func(k: float) -> Vector3: return st.panel.global_transform * Vector3(Settings.BRIGHT_X + (k - 0.5) * Settings.BRIGHT_W, Settings.BRIGHT_Y, 0.0)
	var normal: bool = st.brightness() == 50 and is_equal_approx(lv_env.tonemap_exposure, 1.0)
	st.fake_hands = [st.panel.global_transform * Vector3(0, 0, 0.5), bx.call(1.0)]
	st.update(0.016, 51.0)
	var brighter: bool = st.brightness() == 100 and lv_env.tonemap_exposure > 2.0 and (st.bright_bar["pct"] as Label3D).text == "100%"
	st.fake_hands[1] = bx.call(0.0)
	st.update(0.016, 51.1)
	var darker: bool = st.brightness() == 0 and lv_env.tonemap_exposure < 0.5
	st.fake_hands[1] = bx.call(0.52)
	st.update(0.016, 51.2)
	var middle: bool = st.brightness() == 50 and is_equal_approx(lv_env.tonemap_exposure, 1.0)
	st.fake_hands[1] = bx.call(0.8)
	st.update(0.016, 51.3)
	st.fake_hands = []
	st.update(0.016, 52.5)
	var saved_cf := ConfigFile.new()
	saved_cf.load(m.profile_path)
	res["brightness"] = normal and brighter and darker and middle and int(saved_cf.get_value("steamvr", "bright", 50)) == 80 and Settings.BRIGHT_Y > float(last[2])
	st.set_brightness(50)
	# a card that's too weak: BLOCKED, and it stays off
	m.args = PackedStringArray(["--gpu=NVIDIA GeForce GTX 1650"])
	st.press_svr("real")
	var words := ""
	for c in gate.panel.get_children():
		if c is Label3D:
			words += (c as Label3D).text + "|"
	res["blocked"] = gate.kind == "blocked" and words.contains("BLOCKED") and words.contains("GTX 1080 Ti") and words.contains("GTX 1650") and not gate.value() and gate.launched.is_empty()
	gate.press_button("ok")
	res["blocked_closes"] = gate.panel == null
	# a good one: it turns on and opens again in the stronger engine
	m.args = PackedStringArray(["--gpu=NVIDIA GeForce GTX 1080 Ti"])
	st.press_svr("real")
	var a: PackedStringArray = gate.launched[0] if gate.launched.size() == 1 else PackedStringArray()
	res["turns_on"] = gate.value() and a.size() > 3 and a[0] == "--rendering-method" and a[1] == "forward_plus" and "--real" in a and st.svr_text("real") == "ON"
	# the warning, the first time
	gate.show_panel("warning")
	words = ""
	for c in gate.panel.get_children():
		if c is Label3D:
			words += (c as Label3D).text + "|"
	var warned: bool = words.contains("PLEASE READ THIS WARNING") and words.contains("lag BADLY")
	gate.press_button("ok")
	res["warning"] = warned and gate.panel == null and int(m.profile.get_value("steamvr", "real_warn", 1)) == 0
	# off again: the normal engine
	gate.launched.clear()
	m.real = Node.new()
	st.press_svr("real")
	(m.real as Node).free()
	m.real = null
	a = gate.launched[0] if gate.launched.size() == 1 else PackedStringArray()
	res["turns_off"] = not gate.value() and not "--rendering-method" in a and not "--real" in a
	# twice without getting going: it turns itself off (never stuck)
	gate._save("real", 1)
	gate._save("real_try", 2)
	var failed_was: bool = m.real_failed
	m.args = PackedStringArray()
	var again: bool = G.at_start(m)
	m.profile.load(m.profile_path)
	res["never_stuck"] = not again and m.real_failed and not gate.value()
	m.real_failed = failed_was
	if st.open:
		st.toggle()
	st.panel.queue_free()
	st.panel = null
	gate.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://selftest_real.cfg"))
	m.profile_path = was_path
	m.args = was_args
	m.steamvr = was_svr
	m.real_gate = was_gate
	m.profile = ConfigFile.new()
	m.profile.load(was_path)
	# the warning waits until the rules, the tutorial and the wardrobe are done
	var g2 = m.real_gate if m.real_gate else null
	if g2 == null:
		g2 = load("res://scripts/real/real_gate.gd").new()
		m.add_child(g2)
		g2.setup(m)
	g2.close()
	var tos_was: int = m.profile.get_value("roles", "tos", 0)
	m.profile.set_value("roles", "tos", 0)
	g2.waiting = true
	g2.update(0.02, now)
	var early: bool = g2.panel != null
	m.profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
	m.wardrobe.enter(false)
	g2.update(0.02, now)
	early = early or g2.panel != null
	m.wardrobe.exit_room()
	g2.update(0.02, now)
	res["warning_after_the_rules"] = not early and g2.panel != null and g2.kind == "warning" and not g2.waiting
	g2.close()
	m.profile.set_value("roles", "tos", tos_was)
	if g2 != m.real_gate:
		g2.queue_free()
	return res


## (build 119) A tiny web server for the download tests: one file, in bits.
class MiniWeb:
	var s := TCPServer.new()
	var port := 0
	var body := PackedByteArray()
	var c: StreamPeerTCP
	var at := -1
	var code := 200
	var asked := 0

	func open() -> void:
		for p in range(28400, 28460):
			if s.listen(p, "127.0.0.1") == OK:
				port = p
				return

	func step() -> void:
		if s.is_connection_available():
			c = s.take_connection()
			at = -1
			asked += 1
		if c == null:
			return
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			c = null
			return
		if at < 0 and c.get_available_bytes() > 0:
			c.get_data(c.get_available_bytes())
			c.put_data(("HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, body.size()]).to_utf8_buffer())
			at = 0
		if at >= 0 and at < body.size():
			var r: Array = c.put_partial_data(body.slice(at, at + 65536))
			at += int(r[1])


## (build 119) REAL SCRAMBLE's files, in the PC game for everyone: they come
## the first time it's switched on, with a bar; broken ones and no internet are
## noticed; the numbers in the game are those of the file that's out; and that
## PC game's settings.
func _realpack_check() -> Dictionary:
	var res := {}
	var was_path: String = m.profile_path
	var was_args: PackedStringArray = m.args
	var was_gate = m.real_gate
	var was_prof: ConfigFile = m.profile
	m.profile_path = "user://selftest_pack.cfg"
	m.profile = ConfigFile.new()
	m.profile.set_value("roles", "tos", Wardrobe.TOS_VERSION)
	m.args = PackedStringArray(["--gpu=NVIDIA GeForce GTX 1080 Ti"])
	var RP = load("res://scripts/real/real_pack.gd")
	var G = load("res://scripts/real/real_gate.gd")
	var gate = G.new()
	m.add_child(gate)
	gate.setup(m)
	gate.dry = true
	m.real_gate = gate
	res["here_anyway"] = RP.inside() and RP.have() and RP.mount()
	# a small one, made like tools/real_pack.py makes it
	var raw := Crypto.new().generate_random_bytes(900000) + "trees ".repeat(200000).to_utf8_buffer()
	var pieces := [raw.slice(0, 1000000), raw.slice(1000000)]
	var pk := StreamPeerBuffer.new()
	pk.put_data("SSRP".to_ascii_buffer())
	pk.put_32(2)
	var z: Array = pieces.map(func(b: PackedByteArray) -> PackedByteArray: return b.compress(FileAccess.COMPRESSION_ZSTD))
	for i in range(2):
		pk.put_32(pieces[i].size())
		pk.put_32(z[i].size())
	for i in range(2):
		pk.put_data(z[i])
	var web := MiniWeb.new()
	web.open()
	web.body = pk.data_array
	var sha := HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(web.body)
	RP.test = {"outside": true, "url": "http://127.0.0.1:%d/x.pack" % web.port, "size": web.body.size(), "sha": sha.finish().hex_encode(), "raw": raw.size(), "dir": "user://rptest/"}
	for f in DirAccess.get_files_at("user://rptest/") if DirAccess.dir_exists_absolute("user://rptest/") else PackedStringArray():
		DirAccess.remove_absolute("user://rptest/" + f)
	res["not_here"] = not RP.have()
	# at the start: on, but its files aren't here: the normal game, which gets them
	gate._save("real", 1)
	var cf := ConfigFile.new()
	m.args = PackedStringArray()
	var again: bool = G.at_start(m)
	cf.load(m.profile_path)
	res["starts_normally_without_them"] = not again and m.real_missing and int(cf.get_value("steamvr", "real", 0)) == 1
	m.real_missing = false
	gate._save("real", 0)
	m.args = PackedStringArray(["--gpu=NVIDIA GeForce GTX 1080 Ti"])
	var words := func() -> String:
		var t := ""
		for c in gate.panel.get_children() if gate.panel else []:
			if c is Label3D:
				t += (c as Label3D).text + "|"
		return t
	# run till it's in this state (or 6 s)
	var until := func(want: Array) -> Array:
		var bars := []
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 6000:
			web.step()
			now += 0.02
			gate.update(0.02, now)
			if gate.bar and not bars.has(snappedf(gate.bar.scale.x, 0.01)):
				bars.append(snappedf(gate.bar.scale.x, 0.01))
			if gate.pack.state in want or (gate.kind == "" and "" in want):
				break
			await m.get_tree().process_frame
		gate.update(0.02, now)
		return bars
	# no internet
	RP.test["url"] = "http://127.0.0.1:1/x.pack"
	gate.press()
	res["says_what_its_doing"] = gate.kind == "load" and words.call().contains("REAL SCRAMBLE") and words.call().contains("MB. Only this one time.") and gate.launched.is_empty() and not gate.value()
	await until.call(["offline"])
	res["no_internet"] = gate.pack.state == "offline" and words.call().contains("Is there internet?") and words.call().contains("TRY AGAIN") and gate.buttons.size() == 2
	# broken on the way
	RP.test["url"] = "http://127.0.0.1:%d/x.pack" % web.port
	web.body[web.body.size() - 9] ^= 1
	gate.press_button("again")
	await until.call(["broken"])
	res["a_broken_one_isnt_used"] = gate.pack.state == "broken" and not RP.have() and not FileAccess.file_exists("user://rptest/real-%d.part" % RP.N)
	web.body[web.body.size() - 9] ^= 1
	# CANCEL
	gate.press_button("again")
	gate.press_button("stop")
	res["cancel"] = gate.kind == "" and gate.pack.state == "" and gate.launched.is_empty() and not gate.value()
	# it isn't there (404)
	web.code = 404
	gate.press()
	await until.call(["offline"])
	res["not_found"] = gate.pack.state == "offline"
	web.code = 200
	# and now it works: an older one goes, and the game opens again in REAL
	FileAccess.open("user://rptest/real-0.pck", FileAccess.WRITE).store_string("old")
	gate.press_button("again")
	var bars: Array = await until.call([""])
	res["bar_moves"] = bars.size() >= 3
	res["comes_in"] = RP.have() and FileAccess.get_file_as_bytes(RP.path()) == raw and DirAccess.get_files_at("user://rptest/").size() == 1
	res["then_opens_again"] = gate.value() and gate.launched.size() == 1 and "--real" in gate.launched[0] and gate.kind == ""
	var asked := web.asked
	gate._save("real", 0)
	gate.launched.clear()
	gate.press()
	res["only_once"] = gate.launched.size() == 1 and web.asked == asked and gate.kind == ""
	m.args = PackedStringArray()
	gate._save("real", 1)
	# (tidy up)
	for f in DirAccess.get_files_at("user://rptest/"):
		DirAccess.remove_absolute("user://rptest/" + f)
	DirAccess.remove_absolute("user://rptest")
	RP.test = {}
	gate.queue_free()
	web.s.stop()
	DirAccess.remove_absolute("user://selftest_pack.cfg")
	m.profile_path = was_path
	m.profile = was_prof
	m.args = was_args
	m.real_gate = was_gate
	# the file that's out is the one the game knows (if it's here to look at)
	var file := ProjectSettings.globalize_path("res://").path_join("../releases/RealScramble-%d.pack" % RP.N)
	if FileAccess.file_exists(file):
		var fo := FileAccess.open(file, FileAccess.READ)
		res["the_one_thats_out"] = fo.get_length() == RP.SIZE and FileAccess.get_sha256(file) == RP.SHA and RP.SIZE < 100000000
	# the PC game's own settings
	var ps := ConfigFile.new()
	if ps.load("res://export_presets.cfg") == OK:
		var fine := false
		for i in range(12):
			if str(ps.get_value("preset.%d" % i, "name", "")) == "WindowsPC":
				var fe := str(ps.get_value("preset.%d" % i, "custom_features")).split(",")
				var ex := str(ps.get_value("preset.%d" % i, "exclude_filter"))
				fine = Array(fe) == ["steamvr", "public"] and ex.contains("data/real/*") and ps.get_value("preset.%d.options" % i, "binary_format/embed_pck") == true
		res["nothing_private_in_it"] = fine
	# its red screen has its own link
	var lk: UpdateLock = m.update_lock
	var ul: UpdateLog = m.update_log
	var was_pc := ul.pc
	ul.pc = ""
	var plain: String = lk.url(true)
	ul.pc = "https://evil.example/x.zip"
	var evil: String = lk.url(true)
	ul.pc = "https://github.com/blstover9669-spec/other.zip"
	res["update_goes_to_the_pc_game"] = plain == UpdateLock.PC_URL and evil == plain and lk.url(true) == ul.pc and lk.url(false) != ul.pc \
		and UpdateLog.parse_meta('{"build": 5, "pc": "https://x"}')["pc"] == "https://x"
	ul.pc = was_pc
	return res


func _steamvr_check() -> Dictionary:
	var res := {}
	res["openxr_on_by_default"] = bool(ProjectSettings.get_setting("xr/openxr/enabled"))
	res["not_off_for_every_computer"] = not ProjectSettings.has_setting("xr/openxr/enabled.pc") \
		and ProjectSettings.has_setting("xr/openxr/enabled.noxr") and not bool(ProjectSettings.get_setting("xr/openxr/enabled.noxr"))
	res["steamvr_real_opengl"] = ProjectSettings.has_setting("rendering/gl_compatibility/fallback_to_angle.steamvr") \
		and not bool(ProjectSettings.get_setting("rendering/gl_compatibility/fallback_to_angle.steamvr")) \
		and (ProjectSettings.get_setting("rendering/gl_compatibility/force_angle_on_devices.steamvr", [0]) as Array).is_empty()
	var cf := ConfigFile.new()
	var presets := {}
	if cf.load("res://export_presets.cfg") == OK:
		for sec in cf.get_sections():
			if cf.has_section_key(sec, "name"):
				presets[str(cf.get_value(sec, "name"))] = {"features": str(cf.get_value(sec, "custom_features", "")).split(","), "sec": sec}
	var svr: Dictionary = presets.get("WindowsSteamVR", {})
	var sf: PackedStringArray = svr.get("features", PackedStringArray())
	res["steamvr_preset"] = sf.has("steamvr") and sf.has("owner_exe") and not sf.has("noxr") \
		and str(cf.get_value(str(svr.get("sec", "")), "platform", "")) == "Windows Desktop" \
		and int(cf.get_value(str(svr.get("sec", "")) + ".options", "application/export_angle", 0)) == 2
	var flat := true
	for n in ["Windows", "WindowsOwner"]:
		flat = flat and (presets.get(n, {}).get("features", PackedStringArray()) as PackedStringArray).has("noxr")
	var quest_vr := true
	for n in ["Quest", "QuestMod", "QuestNonSaver"]:
		quest_vr = quest_vr and presets.has(n) and not (presets[n]["features"] as PackedStringArray).has("noxr")
	res["keyboard_copies_no_vr_quest_vr"] = flat and quest_vr
	# the controllers' buttons
	var am: OpenXRActionMap = load("res://openxr_action_map.tres")
	var bound := {}
	for ip in am.get_interaction_profiles():
		var prof: OpenXRInteractionProfile = ip
		var acts := {}
		for i in range(prof.get_binding_count()):
			var b: OpenXRIPBinding = prof.get_binding(i)
			if b.action:
				acts[b.action.resource_name] = acts.get(b.action.resource_name, []) + [str(b.get("binding_path"))]
		bound[prof.interaction_profile_path] = acts
	var all := ["grip", "trigger", "primary", "ax_button", "by_button", "menu_button"]
	var need := {"/interaction_profiles/oculus/touch_controller": all, "/interaction_profiles/valve/index_controller": all,
		"/interaction_profiles/htc/vive_controller": ["grip", "trigger", "primary", "menu_button"],
		"/interaction_profiles/microsoft/motion_controller": ["grip", "trigger", "primary", "menu_button"]}
	var ok := true
	for path in need:
		for a in need[path]:
			ok = ok and bound.has(path) and (bound[path] as Dictionary).has(a)
	res["steamvr_controllers_bound"] = ok
	res["index_menu_on_left_trackpad"] = bound.get("/interaction_profiles/valve/index_controller", {}).get("menu_button", []).has("/user/hand/left/input/trackpad/force")
	res["a_computer"] = m.pc
	# VR didn't start: SteamVR's runtime file is found (there: opens again
	# with it, once); not there: no opening again, the card says why
	var keep_args = m.args
	m.args = PackedStringArray(["--steamvr-json=res://project.godot"])
	var found: bool = m.steamvr_runtime_json() == "res://project.godot"
	m.args = PackedStringArray(["--steamvr-json=res://no_such_runtime.json"])
	var not_found: bool = m.steamvr_runtime_json() == "" and not m._steamvr_retry()
	m.args = PackedStringArray(["--xr-retry", "--steamvr-json=res://project.godot"])
	var only_once: bool = not m._steamvr_retry()
	m.args = keep_args
	res["steamvr_runtime_found_once"] = found and not_found and only_once
	res["card_says_why"] = m.vr_why() is String
	# (build 83) the map's textures: a class for every triangle of the map,
	# the ten textures, the class surviving the color's 8 bits, and the
	# shaders with the textures in
	var lv: Level = m.level
	# (it's in the color)
	var cls := PackedByteArray()
	var nones := 0
	cls.resize(lv.solid_cols.size() / 3)
	for i in range(cls.size()):
		cls[i] = clampi(floori((lv.solid_cols[i * 3].a - 0.5) * 64.0), 0, 255)
		nones += int(cls[i] > 9)
	res["without_a_texture"] = snappedf(float(nones) / cls.size(), 0.001)
	res["every_triangle_a_texture"] = cls.size() * 3 == lv.solid_verts.size() and nones < cls.size() / 10
	var arr = load(Level.WORLD_TEX)
	res["ten_textures"] = arr is TextureLayered and (arr as TextureLayered).get_layers() == 10 and (arr as TextureLayered).get_width() == 512 \
		and (arr as TextureLayered).has_mipmaps()
	var survives := true
	for c in range(10):
		var q := roundf((0.5 + (float(c) + 0.5) / 64.0) * 255.0) / 255.0
		survives = survives and q > 0.5 and q < 0.74 and int((q - 0.5) * 64.0) == c
	var none_q := roundf((0.5 + 15.5 / 64.0) * 255.0) / 255.0
	res["class_survives_8_bits"] = survives and none_q >= 0.74 and none_q < 0.99
	var world := Level.with_textures(Level.WORLD_SHADER % Level.DETAIL_FN, "ALBEDO = detailed(COLOR.rgb, normalize(wnorm), wpos, true);",
		"ALBEDO = detailed(textured(COLOR.rgb, COLOR.a, normalize(wnorm), wpos), normalize(wnorm), wpos, true);")
	var snow := Level.with_textures(Level.SNOW_WORLD_SHADER % [Level.SNOW_FN, Level.DETAIL_FN], Level.SNOW_BASE, Level.SNOW_BASE_TEX)
	res["shaders_have_textures"] = world.contains("sampler2DArray world_tex") and world.contains("ALBEDO = detailed(textured(") \
		and snow.contains("vec3 base = detailed(textured(") and not lv.textured and lv.tex_mats.is_empty()
	# (build 83) the STEAMVR tab: in the SteamVR copy only; its buttons change
	# things and are saved
	var st: Settings = m.settings
	var keep_svr: bool = m.steamvr
	# (its own save file while it presses buttons: nothing left in the real one)
	var keep_ppath: String = m.profile_path
	m.profile_path = "user://selftest_steamvr.cfg"
	var keep_vals := {}
	for k in Settings.SVR_DEFAULTS:
		keep_vals[k] = m.profile.get_value("steamvr", k, null)
	var keep_snap: bool = P.snap_turn
	var keep_msaa := st.get_viewport().msaa_3d
	res["no_steamvr_tab_on_quest"] = not st.tabs().has(Settings.SVR_TAB)
	m.steamvr = true
	var four: bool = st.tabs().has(Settings.SVR_TAB)
	for k in Settings.SVR_DEFAULTS:
		m.profile.set_value("steamvr", k, Settings.SVR_DEFAULTS[k])
	st.apply_steamvr()
	var defaults_ok: bool = P.snap_turn and not P.smooth_turn and st.get_viewport().msaa_3d == Viewport.MSAA_4X and st.svr_text("textures") == "ON" \
		and st.svr_text("shadows") == "OFF" and st.svr_text("fps") == "OFF"
	st.press_svr("turn")
	var smooth: bool = P.snap_turn and P.smooth_turn and st.svr_text("turn") == "SMOOTH"
	st.press_svr("turn")
	var off: bool = not P.snap_turn and st.svr_text("turn") == "OFF"
	st.press_svr("turn")
	var snap: bool = P.snap_turn and not P.smooth_turn
	st.press_svr("msaa")
	var aa8: bool = st.get_viewport().msaa_3d == Viewport.MSAA_8X and st.svr_text("msaa") == "8X"
	st.press_svr("msaa")
	var aa0: bool = st.get_viewport().msaa_3d == Viewport.MSAA_DISABLED
	st.press_svr("fps")
	st._fps_update()
	var fps_on: bool = st.fps_label != null and st.fps_label.visible
	st.press_svr("fps")
	st.press_svr("textures")
	var tex_off: bool = not lv.textures_on and int(m.profile.get_value("steamvr", "textures", 1)) == 0
	st.press_svr("textures")
	st.press_svr("shadows")
	var shadows_on: bool = lv.sun.shadow_enabled
	st.press_svr("shadows")
	var shadows_off: bool = not lv.sun.shadow_enabled and is_equal_approx(lv.sun.light_energy, Level.SUN_ENERGY)
	res["steamvr_tab_settings"] = four and defaults_ok and smooth and off and snap and aa8 and aa0 and fps_on and not st.fps_label.visible \
		and tex_off and lv.textures_on and shadows_on and shadows_off
	# MORE REALISTIC SHADERS: off at first; on, the shaders swap and the
	# colors and shadows step up; off again, back as they were
	var real_off_first: bool = st.svr_text("realistic") == "OFF" and not lv.realistic
	st.press_svr("realistic")
	var real_on: bool = lv.realistic and lv.env.adjustment_enabled and lv.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	st.press_svr("realistic")
	res["realistic_setting"] = real_off_first and real_on and not lv.realistic and not lv.env.adjustment_enabled \
		and lv.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var hi_world := Level.realistic_code(world)
	var hi_snow := Level.realistic_code(snow)
	var mine_snow := Level.with_textures((Level.SNOW_WORLD_SHADER % [Level.SNOW_FN, Level.DETAIL_FN]).replace(
		"vec3 c = snowy(base, n, wpos);", "vec3 c = mix(base, snowy(base, n, wpos), COLOR.a);"), Level.SNOW_BASE, Level.SNOW_BASE_TEX)
	var hi_mine := Level.realistic_code(mine_snow)
	res["realistic_shaders"] = hi_world.contains("render_mode diffuse_burley, specular_schlick_ggx;") and hi_world.contains("textured_hi(COLOR.rgb") \
		and hi_world.contains("NORMAL = normalize((VIEW_MATRIX * vec4(bn_hi, 0.0)).xyz);") and hi_world.contains("ROUGHNESS = rg_hi;") \
		and not hi_world.contains("ROUGHNESS = 1.0;") and hi_snow.contains("ROUGHNESS = mix(rg_hi, 0.5, on_snow);") \
		and hi_snow.contains("textured_hi(COLOR.rgb, COLOR.a, n, wpos, bn_hi, rg_hi)") and hi_mine.contains("ROUGHNESS = mix(rg_hi, 0.5, on_snow);") \
		and not world.contains("textured_hi(COLOR.rgb")
	# (SteamVR copy, in VR) a quick tap of B opens and closes the menu; not
	# with X, not held long (that's the Developer menu's)
	var keep_mode: String = m.mode
	var keep_open: bool = st.open
	m.mode = "vr"
	if st.open:
		st.toggle()
	st.b_was = false
	st.fake = {"b": true, "x": false, "y": false, "a": false}
	st._b_tap(10.0)
	st.fake["b"] = false
	st._b_tap(10.2)
	var tap_opens: bool = st.open
	st.fake["b"] = true
	st._b_tap(11.0)
	st.fake["b"] = false
	st._b_tap(11.1)
	var tap_closes: bool = not st.open
	st.fake = {"b": true, "x": true, "y": false, "a": false}
	st._b_tap(12.0)
	st.fake["b"] = false
	st._b_tap(12.1)
	var not_with_x: bool = not st.open
	st.fake = {"b": true, "x": false, "y": false, "a": false}
	st._b_tap(13.0)
	st.fake["b"] = false
	st._b_tap(13.9)
	var not_held: bool = not st.open
	# (and the Developer menu: B held, for a developer)
	var dm: DevMenu = m.devmenu
	var keep_dev := [m.roles.is_owner, m.roles.is_developer, m.profile.get_value("dev", "menu", false), dm.open]
	m.roles.is_owner = true
	m.roles.is_developer = true
	m.profile.set_value("dev", "menu", true)
	if dm.open:
		dm.set_open(false)
	dm.b_was = false
	dm.fake = {"1:by_button": true, "0:ax_button": false, "0:by_button": false, "1:ax_button": false}
	dm.update(DT, 20.0)
	var not_yet: bool = not dm.open
	dm.update(DT, 20.6)
	var held_opens: bool = dm.open
	dm.fake["1:by_button"] = false
	dm.update(DT, 20.7)
	var stays_open: bool = dm.open
	dm.set_open(false)
	dm.fake = {}
	m.roles.is_owner = keep_dev[0]
	m.roles.is_developer = keep_dev[1]
	m.profile.set_value("dev", "menu", keep_dev[2])
	res["b_opens_the_menu"] = tap_opens and tap_closes and not_with_x and not_held
	res["b_held_developer_menu"] = not_yet and held_opens and stays_open
	st.fake = {}
	m.mode = keep_mode
	if st.open != keep_open:
		st.toggle()
	for k in keep_vals:
		if keep_vals[k] == null:
			if m.profile.has_section_key("steamvr", k):
				m.profile.erase_section_key("steamvr", k)
		else:
			m.profile.set_value("steamvr", k, keep_vals[k])
	m.steamvr = keep_svr
	P.snap_turn = keep_snap
	P.smooth_turn = false
	st.get_viewport().msaa_3d = keep_msaa
	lv.set_textures(true)
	lv.set_realistic(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_ppath
	# (build 83) the SteamVR logo over the name: yours in the mirror (higher
	# over a nametag), and on everyone else who plays through SteamVR
	P.set_steamvr_logo(true)
	var mine_ok: bool = P.svr_logo != null and P.svr_logo.visible and P.svr_logo.texture != null \
		and is_equal_approx(P.svr_logo.position.y, VRPlayer.logo_y(P.role_tag.visible))
	P.set_steamvr_logo(false)
	res["my_steamvr_logo"] = mine_ok and not P.svr_logo.visible
	var av := RemoteAvatar.new()
	m.net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_role("", true, "OWNER", Roles.ROLE_INFO["OWNER"]["color"], true)
	av.set_steamvr(true)
	av._place_tags(Vector3(0, 2, 0))
	var theirs: bool = av.svr_logo != null and av.svr_logo.visible and av.svr_logo.billboard == BaseMaterial3D.BILLBOARD_ENABLED \
		and is_equal_approx(av.svr_logo.global_position.y, 2.0 + VRPlayer.logo_y(true))
	av.dissolve(1.0)
	res["their_steamvr_logo"] = theirs and not av.svr_logo.visible
	av.queue_free()
	# (build 83) the room knows who plays through SteamVR
	var sp := {"name": "VRKID", "color": 1, "pid": "Q5HW2N8YD3RJ6KP4TZ9C", "owned": []}
	m.net._apply_profile(sp, {"name": "VRKID", "svr": true})
	var keep_players: Dictionary = m.net.players
	m.net.players = {0: m.net._me_entry(), 2: sp}
	var listed := {}
	for e in m.net.roster_list(false):
		listed[int(e["slot"])] = e
	m.net.players = keep_players
	res["room_knows_steamvr"] = bool(sp["svr"]) and bool(listed.get(2, {}).get("svr", false)) and not bool(listed.get(0, {}).get("svr", true)) \
		and m.net._profile_fields().has("svr") and Net.PROTO == "P2-2"
	return res


## (build 82) FIN: an owner like PICKLES by his ID (here in the game: no pass,
## nothing on the Worker), with the developer's things (the Developer menu,
## its Objects tab, the DEVELOPER cap) but the OWNER nametag; his SHARK FIN
## (from his model) on the one SPECIAL BOARD with Pickles' jar and spiritB's
## bananas, each only for whoever it's for; and he wears only his own things.
func _fin_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var r: Roles = m.roles
	var pf: PlayFab = m.playfab
	var net: Net = m.net
	var w: Wardrobe = m.wardrobe
	var pl: VRPlayer = m.player
	var keep := {"owner": r.is_owner, "dev": r.is_developer, "fin": r.is_fin, "role": r.role, "pf": pf.playfab_id, "fin_pf": v.fin_pf,
		"name": pl.pname, "owned": pl.owned.duplicate(), "hat": pl.hat, "face": pl.face_badge, "badge": pl.badge, "badge_on": pl.badge_on,
		"tag": pl.nametag_on, "rb": Badges.role_badge.duplicate(), "only": w.only, "fin_hat_ok": w.fin_hat_ok, "item": v.item}
	var keep_fin := Roles.test_fin_id
	var keep_oid := Roles.test_owner_id
	var keep_pid := Roles.test_pickles_id
	# 1. the model: his fin, gray-blue, on top of the head (the body's space)
	var mesh: ArrayMesh = load(Level.SHARK_FIN_MESH)
	var ab := mesh.get_aabb() if mesh else AABB()
	var cols: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] if mesh else PackedColorArray()
	res["fin_model"] = mesh != null and mesh.get_surface_count() == 1 and mesh.surface_get_array_len(0) == 504 * 3 \
		and ab.size.x < 0.07 and ab.position.y > 0.2 and ab.end.y > 0.5 and ab.end.y < 0.55 and absf(ab.get_center().x) < 0.01 \
		and not cols.is_empty() and cols[0].is_equal_approx(Color("#62747e"))
	res["fin_is_a_hat"] = m.level.meshes.get("hatonly_" + Vents.SHARK_FIN) == mesh and Wardrobe.TABS["HATS"].has(Vents.SHARK_FIN) \
		and Wardrobe.ITEMS.has(Vents.SHARK_FIN) and not Wardrobe.PRICES.has(Vents.SHARK_FIN)
	# 2. his ID (a fingerprint only: it isn't in the game as it is)
	res["fin_id_hidden"] = Roles.FIN_ID_SHA.length() == 64 and not Roles.is_fin_id("") and not Roles.is_fin_id("Q5HW2N8YD3RJ6KP4TZ9C")
	Roles.test_fin_id = "FN7K2Q9X4RT8ZB3WP6HD"
	res["fin_is_an_owner_id"] = Roles.is_owner_id("FN7K2Q9X4RT8ZB3WP6HD") and Roles.is_fin_id("FN7K2Q9X4RT8ZB3WP6HD") \
		and not Roles.is_main_owner_id("FN7K2Q9X4RT8ZB3WP6HD") and not Roles.is_developer_id("FN7K2Q9X4RT8ZB3WP6HD")
	# 3. this game is FIN's: an owner (his ID, the name FIN, the OWNER badge),
	# the developer's things, the OWNER nametag, the DEVELOPER cap
	Roles.test_fin_id = m.identity.id
	pl.pname = "FIN"
	pl.owned = PackedStringArray(["horns", "og_badge"])
	pl.set_hat("horns")
	pl.set_face_badge("og_badge")
	r.load_saved()
	res["fin_owner"] = r.is_owner and r.is_fin and not r.is_developer and not r.main_owner() and pl.owned.has("owner_badge")
	# (build 107: by the ID, whatever the name)
	pl.pname = "SHARKY"
	r.refresh()
	res["fin_any_name"] = r.is_owner and r.is_fin
	pl.pname = "FIN"
	r.refresh()
	res["fin_shown_as_owner"] = r.role_name() == "OWNER" and r.role_color() == Roles.ROLE_INFO["OWNER"]["color"]
	res["fin_developer_cap"] = r.cap_text() == "DEVELOPER" and r.cap_color() == Roles.DEV_COLOR \
		and str(Badges.role_badge.get("cap", "")) == "DEVELOPER" and str(Badges.role_badge.get("text", "")) == "OWNER" \
		and w._item_name("role_hat") == "DEVELOPER CAP"
	res["fin_developer_things"] = r.perms() == Roles.DEV_OWNER_PERMS and r.can_dev() and r.can_dev_objects() and r.can("hat") \
		and r.can("ban") and r.can_give() and r.can_unban() and r.owner_things() and r.can_vent()
	res["fin_cap_and_nametag_no_badge"] = pl.owned.has("role_hat") and pl.owned.has("nametag") and not pl.owned.has("role_badge")
	# (his stamps count like an owner's: bans, roles he gives; not DEVELOPER)
	var bk := r.make_ban("K7M2X9QP4RT8ZB3WN6HD", 120, {}, "Toxicity")
	var mod_pass := r.make_pass("K7M2X9QP4RT8ZB3WN6HD", "MODERATOR")
	var dev_pass := r.make_pass("K7M2X9QP4RT8ZB3WN6HD", "DEVELOPER")
	res["fin_stamps_count"] = not Roles.check_ban(bk, "K7M2X9QP4RT8ZB3WN6HD").is_empty() \
		and str(Roles.check_pass(mod_pass, "K7M2X9QP4RT8ZB3WN6HD").get("role", "")) == "MODERATOR" \
		and Roles.check_pass(dev_pass, "K7M2X9QP4RT8ZB3WN6HD").is_empty()
	# 4. only his own things: the shop hat and the badge come off, the SHARK
	# FIN is his, the wardrobe shows him only the fin, his cap and his nametag
	pl.badge = true
	pl.set_badge_on(true)
	r.fin_seen = ""
	r.keep_fin_things()
	res["fin_gets_the_fin"] = pl.owned.has(Vents.SHARK_FIN) and v.is_fin() and v.fin_ok()
	res["fin_other_things_off"] = pl.hat == "" and pl.face_badge == "" and not pl.badge_on and pl.owned.has("horns")
	res["fin_wardrobe_only_his"] = w._available(Vents.SHARK_FIN) and w._available("role_hat") and w._available("nametag") \
		and not w._available("horns") and not w._available("badge") and not w._available("og_badge") and not w._available("cap") \
		and not w._available("role_badge")
	w._tap_item("horns")
	w._start_hold("cap", null)
	var tried_hat := pl.hat
	w._tap_item(Vents.SHARK_FIN)
	res["fin_wears_only_his"] = tried_hat == "" and pl.hat == Vents.SHARK_FIN and w.hold_id == ""
	pl.set_hat("horns")
	pl.set_face_badge("og_badge")
	r.keep_fin_things()
	res["fin_cant_put_them_back_on"] = pl.hat == "" and pl.face_badge == ""
	pl.set_hat("role_hat")
	r.keep_fin_things()
	res["fin_keeps_his_cap"] = pl.hat == "role_hat"
	# 5. the SPECIAL BOARD: FIN sees only his SHARK FIN; it goes on his head
	v._load_hall()
	res["fin_special_board"] = v.buttons.has(Vents.SHARK_FIN) and not v.buttons.has("pickles") and not v.buttons.has("banana") \
		and not v.buttons.has("banana_smile") and v.buttons.has("death")
	v.press(Vents.SHARK_FIN)
	var on_head := pl.hat == Vents.SHARK_FIN and (v.buttons[Vents.SHARK_FIN]["label"] as Label3D).text == "SHARK FIN (ON)"
	v.press(Vents.SHARK_FIN)
	res["fin_board_wears_it"] = on_head and pl.hat == "" and (v.buttons[Vents.SHARK_FIN]["label"] as Label3D).text == "SHARK FIN"
	v.press("pickles")
	v.press("banana")
	res["fin_no_jar_no_bananas"] = v.item == ""
	var titles := []
	for n in v.hall.find_children("*", "Label3D", true, false):
		titles.append((n as Label3D).text)
	res["one_special_board"] = titles.has("SPECIAL BOARD") and not titles.has("PICKLES BOARD") and not titles.has("SPIRITB BOARD")
	v._unload_hall()
	res["profile_says_fin"] = bool(net._profile_fields().get("fn", false)) and bool(net._me_entry().get("fin", false))
	# 6. not FIN (and not by his PlayFab ID either): none of it
	Roles.test_fin_id = "FN7K2Q9X4RT8ZB3WP6HD"
	pf.playfab_id = "SOMEONEELSE"
	v.fin_pf = "TESTFIN".sha256_text()
	pl.pname = "SHRMONK"
	r.load_saved()
	r.fin_seen = ""
	r.keep_fin_things()
	pl.owned = PackedStringArray(["horns"])
	pl.set_hat("horns")
	r.keep_fin_things()
	res["not_fin"] = not r.is_owner and not r.is_fin and not v.is_fin() and not v.fin_ok() and not w._available(Vents.SHARK_FIN) \
		and w.only.is_empty() and w._available("horns") and pl.hat == "horns"
	v.press(Vents.SHARK_FIN)
	res["others_cant_wear_it"] = pl.hat == "horns"
	# (his PlayFab ID is his too: the fin, and his own things only; no owner)
	pf.playfab_id = "TESTFIN"
	r.keep_fin_things()
	res["fin_by_playfab_id"] = v.is_fin() and v.fin_ok() and pl.owned.has(Vents.SHARK_FIN) and pl.hat == "" and not r.is_owner \
		and v.may_enter() and v.special_ids() == [Vents.SHARK_FIN]
	pf.playfab_id = "SOMEONEELSE"
	# 7. the owner (their own headset): everything on the SPECIAL BOARD
	Roles.test_owner_id = m.identity.id
	pl.pname = "OWNERTEST"
	pl.owned = PackedStringArray(["owner_badge"])
	r.load_saved()
	r.fin_seen = ""
	r.keep_fin_things()
	v._load_hall()
	res["owner_everything"] = r.main_owner() and v.special_ids() == ["pickles", "banana", "banana_smile", Vents.SHARK_FIN] \
		and v.buttons.has("pickles") and v.buttons.has("banana") and v.buttons.has("banana_smile") and v.buttons.has(Vents.SHARK_FIN) \
		and pl.owned.has(Vents.SHARK_FIN) and w._available(Vents.SHARK_FIN) and w._available("horns")
	v._unload_hall()
	Roles.test_owner_id = keep_oid
	# Pickles: only his jar; spiritB: only the bananas
	r.is_owner = false
	r.role = {}
	Roles.test_pickles_id = m.identity.id
	res["pickles_only_jar"] = v.special_ids() == ["pickles"]
	Roles.test_pickles_id = keep_pid
	var keep_sid := v.spirit_id
	v.spirit_id = m.identity.id.sha256_text()
	res["spirit_only_bananas"] = v.special_ids() == ["banana", "banana_smile"]
	v.spirit_id = keep_sid
	# 8. hosting: FIN is an owner (shown OWNER, the developer's perms, may
	# change objects), keeps his cap and fin, nothing else of his shows;
	# nobody else (but the owner) keeps a fin
	Roles.test_fin_id = "FN7K2Q9X4RT8ZB3WP6HD"
	var fp := {"name": "FIN", "color": 0, "pid": "FN7K2Q9X4RT8ZB3WP6HD", "owned": ["owner_badge"]}
	net._apply_profile(fp, {"name": "FIN", "hat": "role_hat", "badge": "og_badge", "black": true, "owned": ["owner_badge", "og_badge"]})
	res["host_fin_owner"] = bool(fp["owner"]) and bool(fp["fin"]) and str(fp["role"]) == "OWNER" \
		and str(fp["rc"]) == (Roles.ROLE_INFO["OWNER"]["color"] as Color).to_html(false) and bool(fp["devobj"]) \
		and fp["perms"] == Roles.DEV_OWNER_PERMS
	res["host_fin_cap_kept_rest_off"] = fp["hat"] == "role_hat" and fp["badge"] == "" and not bool(fp["black"])
	net._apply_profile(fp, {"name": "FIN", "hat": "horns"})
	var no_horns: bool = fp["hat"] == ""
	net._apply_profile(fp, {"name": "FIN", "hat": Vents.SHARK_FIN})
	res["host_fin_his_fin_only"] = no_horns and fp["hat"] == Vents.SHARK_FIN
	var rp := {"name": "RANDO", "color": 1, "pid": "Q5HW2N8YD3RJ6KP4TZ9C", "owned": []}
	net._apply_profile(rp, {"name": "RANDO", "hat": Vents.SHARK_FIN})
	var rando_no_fin: bool = rp["hat"] == "" and not bool(rp["fin"])
	net._apply_profile(rp, {"name": "RANDO", "hat": "horns", "badge": "og_badge"})
	res["host_others_no_fin"] = rando_no_fin and rp["hat"] == "horns" and rp["badge"] == "og_badge"
	# (his game says it's his, by his PlayFab ID: his fin, his things only)
	var pp := {"name": "FINALT", "color": 2, "pid": "Z9QP4RT8ZB3WN6HDK7M2", "owned": []}
	net._apply_profile(pp, {"name": "FINALT", "hat": Vents.SHARK_FIN, "badge": "og_badge", "fn": true})
	var pf_fin: bool = pp["hat"] == Vents.SHARK_FIN and pp["badge"] == "" and not bool(pp["owner"])
	net._apply_profile(pp, {"name": "FINALT", "hat": "horns"})
	res["host_fin_by_playfab"] = pf_fin and pp["hat"] == ""
	res["host_hides_fin_in_vents"] = Net._pickles_in_hall({"fin_me": true, "pose": {"h": Vents.HALL + Vector3(1.0, 0.9, -0.5)}}) \
		and not Net._pickles_in_hall({"fin_me": true, "pose": {"h": Vector3(0, 1.5, 15)}})
	# the room's list says he's FIN (his cap: the DEVELOPER cap)
	var keep_players := net.players
	net.players = {0: net._me_entry(), 3: fp}
	var listed := {}
	for e in net.roster_list(false):
		listed[int(e["slot"])] = e
	net.players = keep_players
	res["roster_says_fin"] = bool(listed.get(3, {}).get("fin", false)) and str(listed.get(3, {}).get("pid", "x")) == "" \
		and not bool(listed.get(0, {}).get("fin", true))
	# 9. everyone sees him: the DEVELOPER cap (though OWNER on his nametag), his fin
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_role("", true, "OWNER", Roles.ROLE_INFO["OWNER"]["color"], true, true)
	av.set_profile("FIN", 0, "role_hat", "", false)
	var cap_ok: bool = av.cap_node != null and av.cap_id.begins_with("DEVELOPER|") and av.role_tag.text == "OWNER"
	av.set_profile("FIN", 0, Vents.SHARK_FIN, "", false)
	res["others_see_fin"] = cap_ok and av.cap_node == null and av.hat_mesh.visible and av.hat_mesh.mesh == mesh
	av.set_role("", true, "OWNER", Roles.ROLE_INFO["OWNER"]["color"], true, false)
	av.set_profile("PICKLES", 1, "role_hat", "", false)
	res["other_owners_owner_cap"] = av.cap_id.begins_with("OWNER|")
	av.queue_free()
	# multiplayer version 1.17.0 (build 82): FIN and the SHARK FIN
	res["multiplayer_version"] = Net.PROTO == "P2-2" and not Net.same_version("1.18.0") and not Net.same_version("1.18.0-new") and Net.same_version("P2-2") and not Net.same_version("1.17.0")
	# (tidy up)
	Roles.test_fin_id = keep_fin
	Roles.test_owner_id = keep_oid
	Roles.test_pickles_id = keep_pid
	pf.playfab_id = keep["pf"]
	v.fin_pf = keep["fin_pf"]
	pl.pname = keep["name"]
	pl.owned = keep["owned"]
	pl.badge = keep["badge"]
	pl.set_badge_on(keep["badge_on"])
	pl.set_hat(keep["hat"])
	pl.set_face_badge(keep["face"])
	pl.nametag_on = keep["tag"]
	r.load_saved()
	r.is_owner = keep["owner"]
	r.is_developer = keep["dev"]
	r.is_fin = keep["fin"]
	r.role = keep["role"]
	Badges.role_badge = keep["rb"]
	r.fin_seen = ""
	r.keep_fin_things()
	w.only = keep["only"]
	w.fin_hat_ok = keep["fin_hat_ok"]
	v.set_item(keep["item"])
	return res


## V1.3.3: the bots counter (0, 3, 5, 7, 9: joining or hosting a server
## starts at 0, and it stays 0 after); the FLING HAMMER (bots fly here, the
## host's bots through the host, players get a stamped fling, the OWNER rank
## only when KICKABLE); KICKABLE (only the OWNER rank has it).
func _hammer_check() -> Dictionary:
	var res := {}
	var g: Game = m.game
	var net: Net = m.net
	var v: Vents = m.vents
	var r: Roles = m.roles
	var was_idx := g.bot_count_idx
	var was_mode := net.mode
	var was_owner := r.is_owner
	var was_role: Dictionary = r.role
	var was_players: Dictionary = net.players
	# the bots counter: 0, 3, 5, 7, 9 (7 to begin with)
	res["bot_counts"] = Game.BOT_COUNTS == [0, 3, 5, 7, 9] and Game.new().bot_count() == 7
	g.bot_count_idx = Game.BOT_COUNTS.size() - 1
	g.cycle_bots()
	res["cycles_to_0"] = g.bot_count() == 0 and m.bots.all(func(b): return not b.active)
	g.cycle_bots()
	res["then_3"] = g.bot_count() == 3
	# hosting a server: 0 bots, and still 0 after
	g.bot_count_idx = 3
	g.apply_bot_count()
	net.mode = Net.HOSTING
	m.netgame.set_online(true)
	res["hosting_0_bots"] = g.bot_count() == 0 and not m.bots[0].active
	net.mode = Net.OFFLINE
	m.netgame.set_online(false)
	res["after_hosting_still_0"] = g.bot_count() == 0
	# joining someone's: the host's count while there (5 here), 0 after
	g.bot_count_idx = 3
	g.apply_bot_count()
	net.mode = Net.JOINED
	m.netgame.set_online(true)
	g.bot_count_idx = 2
	net.mode = Net.OFFLINE
	m.netgame.set_online(false)
	res["after_joining_still_0"] = g.bot_count() == 0 and not m.bots[0].active and not m.bots[0].puppet
	# the FLING HAMMER (as a stand-in owner), 7 bots
	Roles.test_owner_id = m.identity.id
	r.is_owner = true
	g.bot_count_idx = 3
	g.apply_bot_count()
	P.room_mode = false
	P.pinned = false
	v.set_item("hammer")
	res["hammer_in_hand"] = v.held != null and v.held.has_meta("head") and v.item == "hammer"
	var head: Vector3 = v.held.global_transform * (v.held.get_meta("head") as Vector3)
	for b in m.bots:
		(b as Bot).pos = head + Vector3(0, -50, 0)
	var b0: Bot = m.bots[0]
	b0.pos = head
	b0.vel = Vector3.ZERO
	b0.jumping = false
	v.hit_cool.clear()
	var f0 := v.flings
	v.hammer_prev = head - Vector3(0.005, 0, 0)
	v.hammer_has_prev = true
	v._hammer(DT, now)
	res["slow_doesnt_fling"] = v.flings == f0
	v.hammer_prev = head - Vector3(0.06, 0, 0)
	v._hammer(DT, now)
	res["swing_flings_the_bot"] = v.flings == f0 + 1 and b0.vel.x > 6.0 and b0.vel.y > 5.0 and b0.jumping
	v.hammer_prev = head - Vector3(0.06, 0, 0)
	v._hammer(DT, now + 0.1)
	res["not_again_right_away"] = v.flings == f0 + 1
	var p0 := b0.pos
	for i in range(30):
		b0.update(DT, now + 0.2 + i * DT)
	res["bot_flies_m"] = snappedf(b0.pos.distance_to(p0), 0.01)
	# in someone else's server: their bots are theirs, so the host is asked
	net.mode = Net.JOINED
	v.sent_flings.clear()
	var b1: Bot = m.bots[1]
	b1.pos = head
	v.hammer_prev = head - Vector3(0.06, 0, 0)
	v._hammer(DT, now + 5.0)
	res["joined_asks_the_host"] = v.sent_flings.size() == 1 and v.sent_flings[0][0] == "bot" and v.sent_flings[0][1] == 1 \
		and v.flings == f0 + 1
	net.mode = Net.OFFLINE
	# hosting: a joiner's hammer hit on our bot, and nobody flies too fast
	v.fling_bot(2, [1000, 600, 0])
	var b2: Bot = m.bots[2]
	res["host_flings_for_them"] = is_equal_approx(b2.vel.x, 10.0) and is_equal_approx(b2.vel.y, 6.0)
	v.fling_bot(3, [99999, 0, 0])
	res["not_too_fast"] = (m.bots[3] as Bot).vel.length() <= Vents.FLING_MAX + 0.01
	# players: a stamped fling (it survives the trip), not the owner unless KICKABLE
	net.mode = Net.HOSTING
	net.my_slot = 0
	var fp := func(nm: String, pid: String, owner: bool) -> Dictionary:
		return {"name": nm, "color": 3, "hat": "", "badge": "", "black": false, "last_rx": now + 1e6, "afk": false, "away": false,
			"wardrobe": false, "pose": {}, "pid": pid, "owner": owner, "role": "", "rc": "ffffff", "tag": false, "owned": [], "peer": 0}
	net.players = {0: fp.call("ME", m.identity.id, true), 5: fp.call("PIP", "K7M2X9QP4RT8ZB3WN6HD", false), 6: fp.call("BOSS", "", true)}
	var avs := []
	for s in [5, 6]:
		var av := RemoteAvatar.new()
		net.avatars_root.add_child(av)
		av.setup(m.level.meshes, m.fonts, m.level.phys, null)
		av.slot = s
		net.avatars[s] = av
		for k in range(3):
			av.push_pose(now - 0.3 + k * 0.1, {"h": head, "hq": Quaternion.IDENTITY, "l": head + Vector3(-0.3, -0.4, 0), "lq": Quaternion.IDENTITY,
				"r": head + Vector3(0.3, -0.4, 0), "rq": Quaternion.IDENTITY})
		av.update(DT, now)
		av.sph_pos[1] = head
		avs.append(av)
	var sent_to := func() -> Array:
		return v.sent_flings.filter(func(e): return e[0] == "player").map(func(e): return e[1])
	for b in m.bots:
		(b as Bot).pos = head + Vector3(0, -50, 0)
	v.hit_cool.clear()
	v.sent_flings.clear()
	v.hammer_prev = head - Vector3(0.06, 0, 0)
	v._hammer(DT, now + 10.0)
	var who: Array = sent_to.call()
	res["flings_players"] = who.has(5)
	res["owner_safe"] = not who.has(6)
	net.players[6]["kickable"] = true
	v.hit_cool.clear()
	v.sent_flings.clear()
	v.hammer_prev = head - Vector3(0.06, 0, 0)
	v._hammer(DT, now + 12.0)
	res["kickable_owner_flung"] = (sent_to.call() as Array).has(6)
	var hk := r.make_hit("K7M2X9QP4RT8ZB3WN6HD", "fling", {"f": Vents.fling_cm(Vector3(9.0, 6.0, -1.25))})
	var trip = JSON.parse_string(JSON.stringify(hk))
	var nu: float = m.identity.now_unix()
	res["fling_stamp_survives_the_trip"] = typeof(trip) == TYPE_DICTIONARY and str(Roles.check_hit(trip, "K7M2X9QP4RT8ZB3WN6HD", nu).get("kind", "")) == "fling"
	if typeof(trip) == TYPE_DICTIONARY:
		trip["h"]["f"] = [5000, 600, 0]
	res["changed_fling_fails"] = typeof(trip) == TYPE_DICTIONARY and Roles.check_hit(trip, "K7M2X9QP4RT8ZB3WN6HD", nu).is_empty()
	# a fling for me: as the OWNER rank, only when KICKABLE (so is a kick)
	var to_me := r.make_hit(m.identity.id, "fling", {"f": [900, 600, 0]})
	P.vel = Vector3.ZERO
	res["owner_not_flung"] = v.receive_hit(to_me) == "" and P.vel == Vector3.ZERO
	v._load_hall()
	v.set_kickable(true)
	res["kickable_button"] = v.kickable and (v.buttons["kickable"]["mesh"] as Node3D).visible \
		and (v.buttons["kickable"]["label"] as Label3D).text == "KICKABLE: ON"
	res["kickable_shared"] = bool(net._me_entry().get("kickable", false)) and bool(net._profile_fields().get("kickable", false))
	res["kickable_flung"] = v.receive_hit(to_me) == "fling" and is_equal_approx(P.vel.x, 9.0) and is_equal_approx(P.vel.y, 6.0) \
		and not P.hands[0].contact and not P.hands[1].contact
	var kick_me := r.make_hit(m.identity.id, "kick")
	res["kickable_kicked"] = v.receive_hit(kick_me) == "kick" and r.quit_at > 0.0
	r.quit_at = -1.0
	v.kicked = false
	# a MODERATOR: no KICKABLE (it goes off, its button hides), the hammer stays
	r.is_owner = false
	r.role = {"role": "MODERATOR"}
	v.update(DT, now + 20.0)
	res["not_owner_kickable_off"] = not v.kickable and not (v.buttons["kickable"]["mesh"] as Node3D).visible
	v.press("kickable")
	res["moderator_cant_turn_it_on"] = not v.kickable
	res["moderator_keeps_the_hammer"] = v.item == "hammer"
	# (tidy up)
	v.set_item("")
	v._unload_hall()
	for av in avs:
		net.avatars.erase((av as RemoteAvatar).slot)
		(av as Node).queue_free()
	net.players = was_players
	net.mode = was_mode
	r.role = was_role
	r.is_owner = was_owner
	Roles.test_owner_id = ""
	P.vel = Vector3.ZERO
	g.bot_count_idx = was_idx
	g.apply_bot_count()
	return res


## The NonSaver copy: it keeps its own save now (its own file: a restart
## remembers you, the tutorial is only the first time), and PlayFab never
## signs in (nothing sent, the board says so).
func _nonsaver_check() -> Dictionary:
	var res := {}
	var pf: PlayFab = m.playfab
	var was_path: String = m.profile_path
	var was_profile: ConfigFile = m.profile
	var was_named: bool = m.has_saved_name
	var was_name: String = P.pname
	var was_state := pf.state
	var was_fake := pf.fake
	var was_test := pf.test_run
	# (loading the NonSaver's save fills in the shop too: put it all back after)
	var keep := {"shrooms": P.shrooms, "owned": P.owned.duplicate(), "badge": P.badge, "badge_on": P.badge_on,
		"tag": P.tag_progress, "spore": P.spore_progress, "hat": P.hat, "face": P.face_badge, "tag_on": P.nametag_on,
		"color": P.color_idx, "voice": m.voice.on if m.voice else true}
	var last := ConfigFile.new()
	last.set_value("tutorial", "done", true)
	last.set_value("tutorial", "version", Tutorial.VERSION)
	last.set_value("player", "name", "OLDNAME")
	last.save("user://nonsaver_session.cfg")
	m.nonsaver_start()
	res["save_kept"] = m.nonsaver and m.profile_path == "user://nonsaver_session.cfg" \
		and FileAccess.file_exists("user://nonsaver_session.cfg")
	m.load_profile()
	res["remembers_you"] = not m.tutorial_needed() and m.has_saved_name and P.pname == "OLDNAME"
	pf.setup(m)
	var calls := {"n": 0}
	pf.fake = func(_url: String, _body: Dictionary) -> Dictionary:
		calls["n"] += 1
		return {"net": true, "code": 200, "json": {}}
	pf.test_run = true
	for i in range(3):
		pf.update(1.0 + i)
	res["playfab_never_signs_in"] = calls["n"] == 0 and pf.state == "disabled"
	res["board_says_off"] = pf.board_text() == "PlayFab: off in this copy" and pf.board_color() == PlayFab.GRAY
	# tidy up
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://nonsaver_session.cfg"))
	m.nonsaver = false
	m.profile_path = was_path
	m.profile = was_profile
	m.has_saved_name = was_named
	P.pname = was_name
	P.shrooms = keep["shrooms"]
	P.owned = keep["owned"]
	P.badge = keep["badge"]
	P.badge_on = keep["badge_on"]
	P.tag_progress = keep["tag"]
	P.spore_progress = keep["spore"]
	P.set_hat(keep["hat"])
	P.set_face_badge(keep["face"])
	P.nametag_on = keep["tag_on"]
	P.set_color(keep["color"])
	if m.voice:
		m.voice.on = keep["voice"]
	pf.state = was_state
	pf.fake = was_fake
	pf.test_run = was_test
	return res


## The NonSaver gets into the mod vents with no rank: the MOD BOARD (DEATH,
## MODMENU, the cosmetics) and the PICKLES BOARD are there, and the jar, the
## FLING HAMMER and DEATH stay on; the MODMENU works once it's on. No SIGNED IN
## board, no KICKABLE switch, and it never tells other games it's Pickles.
## Without the NonSaver (and no rank): no way in.
func _nsvents_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var r: Roles = m.roles
	var was_owner := r.is_owner
	var was_role: Dictionary = r.role
	r.is_owner = false
	r.role = {}
	v.update(DT, now)
	res["no_rank_no_way_in"] = not v.may_enter() and not v.mod_ok() and not v.pickles_ok()
	m.nonsaver = true
	res["nonsaver_gets_in"] = v.may_enter() and v.mod_ok() and v.pickles_ok() and not r.can_vent() and not r.is_owner
	v.enter()
	res["inside"] = v.inside
	res["mod_board_and_pickles_board"] = ["death", "modmenu", "pickles", "hammer", "scythe_s", "scythe_m", "scare", "under",
		"banana", "banana_smile"].all(func(id): return v.buttons.has(id))
	res["no_signed_in_board"] = v.si_board == null
	res["no_kickable_switch"] = not (v.buttons["kickable"]["mesh"] as Node3D).visible
	v.set_item(Vents.PICKLES)
	v.update(DT, now)
	res["jar_stays"] = v.item == Vents.PICKLES
	res["not_pickles_to_others"] = not v.is_pickles()
	v.set_item("hammer")
	v.update(DT, now)
	res["hammer_stays"] = v.item == "hammer"
	v.set_death(true)
	v.update(DT, now)
	res["death_stays"] = v.death
	v.set_death(false)
	v.set_modmenu(true)
	v.update(DT, now)
	res["modmenu_works"] = v.modmenu_on and m.modmenu.allowed()
	v.set_modmenu(false)
	v.set_item("")
	v.leave()
	m.nonsaver = false
	v.update(DT, now)
	res["back_to_normal"] = not v.may_enter() and not v.inside
	r.is_owner = was_owner
	r.role = was_role
	v.update(DT, now)
	return res


## The NonSaver's hidden ADVANCED MODS menu (made here by hand: the normal
## game never has one). A tap of Y opens it (not Y with A or B: those are
## other menus) and another closes it; FLY, FAST FLY (2.5 times as fast), SPEED
## BOOST, GHOST MONKE (what everyone else gets stays frozen), RIG SPAM
## (copies of you, only on your screen, 12 at most, gone when it's off),
## TELE POINTER (the white ball where you point; the trigger takes you
## there), UNBAN, and KICK > (only in a room you host).
func _adv_check() -> Dictionary:
	var res := {}
	res["normal_game_has_none"] = m.advmenu == null
	var hm := HiddenMenu.new()
	m.add_child(hm)
	hm.setup(m)
	var mm: ModMenu = m.modmenu
	var run := func(frames: int, each := Callable()) -> void:
		for i in range(frames):
			if each.is_valid():
				each.call()
			# (the real order: the Modmenu first, which turns its own fly off every frame)
			mm.update(DT, now)
			hm.update(DT, now)
			P.update_vr(DT, now)
			now += DT
	var ids := func() -> Array:
		return hm.buttons.map(func(b): return b["id"])
	var poke := func(id: String) -> void:
		run.call(30) # (a button waits 0.3 s before it can be poked again)
		var b: MeshInstance3D = hm.buttons[ids.call().find(id)]["mesh"]
		var aim_at := func() -> void:
			var face: Vector3 = b.global_position + hm.panel.global_transform.basis.z * (HiddenMenu.BTN_D * 0.5 + 0.02)
			P.hands[1].local = P.rig_basis.inverse() * (face - P.rig_pos)
		run.call(4, aim_at)
		P.hands[1].local = P.head_local + Vector3(0.3, -0.5, 0.05)
		run.call(4)
	var tap := func(keys: Dictionary) -> void:
		hm.fake = keys
		run.call(3)
		hm.fake = {}
		run.call(3)
	var home := _open(Vector3(2, 0.9, 9))
	_place(home, 0.0)
	P.hands[0].local = P.head_local + Vector3(-0.1, -0.3, -0.3)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.78, -0.2)
	run.call(60)
	res["closed_at_first"] = not hm.open and not hm.panel.visible
	tap.call({"0:by_button": true, "1:ax_button": true})
	res["y_with_a_isnt_it"] = not hm.open
	tap.call({"0:by_button": true, "1:by_button": true})
	res["y_with_b_isnt_it"] = not hm.open
	tap.call({"0:ax_button": true})
	res["x_isnt_it"] = not hm.open
	tap.call({"0:by_button": true})
	res["y_tap_opens_it"] = hm.open and hm.panel.visible and m.ui.hide_watch
	res["the_buttons"] = ids.call() == ["fly", "fast", "speed", "ghost", "rig", "tele", "unban", "kick"]
	# FLY: the right trigger, pointing straight up
	poke.call("fly")
	res["fly_on"] = hm.on["fly"] and hm.buttons[ids.call().find("fly")]["label"].text == "FLY\nON"
	hm.test_aim = Vector3.UP
	var top := [0.0]
	var y0 := P.head.y
	hm.fake = {"1:trigger": 1.0}
	run.call(90, func() -> void: top[0] = maxf(top[0], P.vel.length()))
	hm.fake = {}
	res["fly_goes_where_you_point"] = P.head.y - y0 > 5.0 and top[0] < VRPlayer.FLY_SPEED * 1.1
	poke.call("fly")
	res["fly_off"] = not hm.on["fly"] and P.fly_dir == Vector3.ZERO
	# FAST FLY: the same, 2.5 times as fast
	_place(home, 0.0)
	run.call(20)
	poke.call("fast")
	top[0] = 0.0
	hm.fake = {"1:trigger": 1.0}
	run.call(90, func() -> void: top[0] = maxf(top[0], P.vel.length()))
	hm.fake = {}
	res["fast_fly_faster"] = P.fly_mult == HiddenMenu.FAST and top[0] > VRPlayer.FLY_SPEED * 2.0
	poke.call("fast")
	res["fast_fly_off"] = P.fly_mult == 1.0 and P.fly_dir == Vector3.ZERO
	hm.test_aim = Vector3.ZERO
	# SPEED BOOST: throws (and the speed limit) 1.6 times
	_place(home, 0.0)
	run.call(30)
	poke.call("speed")
	res["speed_boost_on"] = hm.on["speed"] and P.mod_boost == HiddenMenu.BOOST
	poke.call("speed")
	res["speed_boost_off"] = P.mod_boost == 1.0
	# GHOST MONKE: everyone else keeps getting the pose from when it went on
	poke.call("ghost")
	var frozen: Dictionary = m.net.my_pose()
	_place(home + Vector3(0, 0, -5), 0.0)
	run.call(10)
	res["ghost_monke_freezes_you"] = hm.on["ghost"] and (m.net.my_pose()["h"] as Vector3).distance_to(frozen["h"]) < 0.01 \
		and P.head.distance_to(frozen["h"]) > 3.0
	poke.call("ghost")
	res["ghost_monke_off"] = m.net.ghost_pose.is_empty() and (m.net.my_pose()["h"] as Vector3).distance_to(P.head) < 0.05
	# RIG SPAM: copies of you (only here), 12 at most, gone when it's off
	_place(home, 0.0)
	run.call(20)
	poke.call("rig")
	run.call(150)
	var n1 := hm.rigs.size()
	run.call(300)
	res["rig_spam_copies"] = n1 >= 5 and hm.rigs.size() == HiddenMenu.RIG_MAX \
		and hm.rigs.all(func(a) -> bool: return is_instance_valid(a) and (a as RemoteAvatar).pname == P.pname)
	res["rig_spam_only_here"] = m.net.avatars.is_empty() and hm.rigs.all(func(a) -> bool: return (a as Node).get_parent() == hm)
	poke.call("rig")
	res["rig_spam_off_clears"] = hm.rigs.is_empty()
	# TELE POINTER: the white ball where the right hand points, the trigger takes you there
	_place(home, 0.0)
	run.call(30)
	poke.call("tele")
	P.hands[1].local = P.head_local + Vector3(0.25, -0.1, -0.3)
	hm.test_aim = Vector3(0, -0.3, -1).normalized()
	run.call(3)
	res["tele_ball_shows"] = hm.ball.visible and not hm.tele_hit.is_empty()
	var target: Vector3 = hm.tele_hit.get("p", P.head)
	var before := P.head
	hm.fake = {"1:trigger": 1.0}
	run.call(2)
	hm.fake = {}
	run.call(20)
	res["tele_takes_you_there"] = Vector2(P.head.x, P.head.z).distance_to(Vector2(target.x, target.z)) < 0.6 \
		and Vector2(before.x, before.z).distance_to(Vector2(target.x, target.z)) > 1.5
	hm.test_aim = Vector3.ZERO
	P.hands[1].local = P.head_local + Vector3(0.25, -0.78, -0.2)
	poke.call("tele")
	res["tele_off"] = not hm.ball.visible
	# UNBAN (a button)
	m.roles.ban = {"until": m.identity.now_unix() + 3600.0}
	poke.call("unban")
	res["unban_lifts_it"] = m.roles.ban.is_empty() and m.roles.ban_left() == 0.0 and not hm.on.values().has(true)
	# KICK >: not hosting, it says so; < BACK
	poke.call("kick")
	res["kick_needs_your_room"] = hm.page == "kick" and hm.note.visible and hm.note.text.begins_with("Host a room") \
		and ids.call() == ["back"]
	poke.call("back")
	res["back_to_mods"] = hm.page == "mods" and ids.call().size() == 8
	tap.call({"0:by_button": true})
	res["y_tap_again_closes_it"] = not hm.open and not hm.panel.visible and not m.ui.hide_watch
	# tidy up
	hm.panel.queue_free()
	hm.queue_free()
	P.fly_mult = 1.0
	P.mod_boost = 1.0
	P.fly_dir = Vector3.ZERO
	_place(home, 0.0)
	run.call(2)
	return res


## The tutorial's steps, like the game's frames: you (floating or not), the
## tutorial and the wardrobe; fn(t) first, each step.
func _tut_run(seconds: float, fn := Callable()) -> void:
	var t: Tutorial = m.tutorial
	for i in range(int(round(seconds / DT))):
		if fn.is_valid():
			fn.call(i * DT)
		if P.room_mode:
			P.update_room(DT, now)
		else:
			P.update_vr(DT, now)
		t.update(DT, now)
		m.wardrobe.update(DT, now)
		now += DT


## The tutorial's five lessons, each played with scripted hands like a real
## player: run to the ring, jump onto the step, climb the block hand over hand,
## drop onto the pink mushroom and bounce onto the ledge, and swing over the
## goo on the rope (letting go over the far side). Also: falling in the goo
## puts you back on the ledge with the rope hooked again.
## TEST, the Testing place: through the vent left of EXIT; its room (ropes,
## the EXAMPLE BUTTON, the player model and its one toggle, a mirror, BACK);
## turning into the Monk and back, and how everyone else sees it.
func _testplace_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var t: TestPlace = m.test_place
	var r: Roles = m.roles
	var net: Net = m.net
	var rp: Ropes = m.ropes
	var ph: Phys = m.level.phys
	var far := Vector3(0, -100, 0)
	var at_ := TestPlace.AT
	var base_ropes := rp.defs.size()
	r.is_owner = false
	r.role = {"role": "MODERATOR"}
	_reset(m.level.spawn)
	v.enter()
	res["vent_in_the_vents"] = v.inside and v.buttons.has("test") and v.buttons.has("exit")
	if not res["vent_in_the_vents"]:
		return res
	var ef: Node3D = v.buttons["exit"]["frame"]
	var tf: Node3D = v.buttons["test"]["frame"]
	# facing EXIT (the vents face into the room): your left
	var facing := -ef.global_transform.basis.z
	var left := Vector3.UP.cross(facing)
	var off := tf.global_position - ef.global_position
	res["left_of_exit"] = off.dot(left) > 0.9 and absf(off.dot(facing)) < 0.01 and absf(off.y) < 0.01
	var words := ""
	for c in tf.get_children():
		if c is Label3D:
			words = (c as Label3D).text
	res["says_testing_place"] = words == "Testing place"
	var poke_v := func(at: Vector3) -> void:
		v.fake_hands = [far, at]
		v.update(DT, now)
		t.update(DT, now)
		v.fake_hands = [far, far]
		now += 0.5
		v.update(DT, now)
		t.update(DT, now)
	poke_v.call(tf.global_position + tf.global_transform.basis.z * 0.02)
	var head := P.rig_pos + P.rig_basis * P.head_local
	res["poke_goes_in"] = t.inside and t.room != null and not v.inside and v.hall == null
	res["in_test_facing_the_mirror"] = head.distance_to(at_ + TestPlace.ARRIVE) < 0.05 \
		and (P.rig_basis * P.head_basis_local * Vector3.FORWARD).dot(Vector3.FORWARD) > 0.95
	res["hidden_like_the_vents"] = v.hidden() and v.in_test()
	res["named_test"] = t.room.name == "Test"
	# the room: a floor to stand on, the mirror, two ropes, the Monk, its toggle, the button, BACK
	var lst := ph.gather(at_.x, at_.y, at_.z, 3.0)
	res["floor"] = ph.sdf(at_.x, at_.y - 0.02, at_.z, lst) < 0.01 and ph.sdf(at_.x, at_.y + 0.5, at_.z, lst) > 0.3
	res["mirror"] = t.mirror != null and t.mirror.vps.size() == 2 and t.mirror.global_transform.basis.z.dot(Vector3.BACK) > 0.99
	res["mirror_shows_you"] = t.mirror != null and t.mirror.update([head], Vector3.FORWARD)
	res["two_ropes"] = rp.defs.size() == base_ropes + 2 and t.ropes_added.size() == 2
	for i in range(int(2.0 / DT)):
		rp.update(DT, now)
		now += DT
	var low := INF
	for k in t.ropes_added:
		var pts: PackedVector3Array = rp.pts[int(k)]
		low = minf(low, pts[pts.size() - 1].y - at_.y)
	res["ropes_hang_down_to_grab"] = absf(low - (TestPlace.H - TestPlace.ROPE_LEN)) < 0.15
	var st := t.statue
	res["player_model_on_its_stand"] = st != null and absf(st.position.y + st.rest_box().position.y - TestPlace.STAND_H) < 0.01
	var gm: StandardMaterial3D = st.mesh.get_surface_override_material(0) if st else null
	res["full_gray_no_textures"] = gm != null and gm.albedo_color.is_equal_approx(MonkBody.GRAY) and gm.albedo_texture == null
	var col := func(id: String) -> Color: return (t.buttons[id]["mat"] as ShaderMaterial).get_shader_parameter("color")
	res["one_toggle_player_model"] = t.buttons.keys().filter(func(k): return k != "back" and k != "example" and k != "craft") == ["monk"] \
		and (t.buttons["monk"]["label"] as Label3D).text == "Player model" and col.call("monk") == TestPlace.RED and not P.monk_on
	var at_btn := func(id: String) -> Vector3:
		var b: Dictionary = t.buttons[id]
		var fr: Node3D = b["frame"]
		var pos: Vector3 = (b["mesh"] as Node3D).global_position if b["mesh"] else fr.global_position
		return pos + fr.global_transform.basis.z * 0.02
	var poke := func(at: Vector3) -> void:
		t.fake_hands = [far, at]
		t.update(DT, now)
		t.fake_hands = [far, far]
		now += 0.5
		t.update(DT, now)
	poke.call(at_btn.call("monk"))
	res["green_you_are_the_monk"] = P.monk_on and col.call("monk") == TestPlace.GREEN and P.monk != null and P.monk.visible \
		and not P.body_mesh.visible and not (P.paws[0] as Node3D).visible
	res["your_name_still_shows"] = P.body_root.visible and P.name_tag.is_visible_in_tree()
	res["sent_to_everyone"] = bool(net._profile_fields().get("mk", false)) and bool(net._me_entry().get("mk", false))
	# it moves with you: the cap where your head is, each arm to its hand
	_steps(0.3, func(_tt: float) -> void:
		P.hands[0].local = Vector3(-0.35, 1.05, -0.3)
		P.hands[1].local = Vector3(0.35, 1.3, -0.35))
	var mk := P.monk
	res["model_follows_you"] = mk.hand_at(0).distance_to(P.hands[0].pos) < 0.02 and mk.hand_at(1).distance_to(P.hands[1].pos) < 0.02 \
		and (mk.global_transform * mk.head_at).distance_to(P.head) < 0.02
	res["monk_err"] = [snappedf(mk.hand_at(0).distance_to(P.hands[0].pos), 0.001), snappedf(mk.hand_at(1).distance_to(P.hands[1].pos), 0.001)]
	poke.call(at_btn.call("monk"))
	res["red_your_fuzz_again"] = not P.monk_on and col.call("monk") == TestPlace.RED and not P.monk.visible \
		and P.body_mesh.visible and (P.paws[0] as Node3D).visible and not bool(net._profile_fields().get("mk", true))
	# the EXAMPLE BUTTON: pushed from above, it goes down, lights up and counts
	var top: Node3D = t.buttons["example"]["frame"]
	var n0 := t.ex_count
	t.fake_hands = [far, top.global_position + Vector3(0, TestPlace.EX_H + 0.02, 0)]
	t.update(DT, now)
	now += 0.1
	t.update(DT, now)
	var down: bool = t.ex_cap.position.y < TestPlace.EX_TOP + TestPlace.EX_H * 0.5 - 0.01 and t.ex_mat.albedo_color.g > 0.6
	t.fake_hands = [far, far]
	now += 0.5
	t.update(DT, now)
	res["example_button"] = t.ex_count == n0 + 1 and down and t.ex_label.text == "Pressed %d time%s" % [n0 + 1, "" if n0 == 0 else "s"] \
		and absf(t.ex_cap.position.y - (TestPlace.EX_TOP + TestPlace.EX_H * 0.5)) < 0.001
	# BACK: to the spawn (the room goes away; if you're the Monk, you stay it)
	poke.call(at_btn.call("monk"))
	poke.call(at_btn.call("back"))
	head = P.rig_pos + P.rig_basis * P.head_local
	res["back_to_the_spawn"] = not t.inside and t.room == null and head.distance_to(m.level.spawn) < 0.05 and not v.hidden()
	res["room_gone"] = rp.defs.size() == base_ropes and t.mirror == null and ph.sdf(at_.x, at_.y - 0.02, at_.z, lst) > 1.0
	res["still_the_monk_outside"] = P.monk_on and P.monk.visible
	t.set_monk(false)
	# everyone else: the host keeps it, their fuzz turns into it (and back)
	var p := {"name": "MK", "color": 2, "pid": "M4RT8ZB3WN6HDK7Q2X9P", "owned": []}
	net._apply_profile(p, {"name": "MK", "mk": true})
	var kept := bool(p.get("monk", false))
	net._apply_profile(p, {"name": "MK"})
	var stays := bool(p.get("monk", false))
	net._apply_profile(p, {"name": "MK", "mk": false})
	res["host_keeps_it"] = kept and stays and not bool(p.get("monk", true))
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_monk(true)
	var h: Vector3 = m.level.spawn + Vector3(1, 0, -1)
	for k in range(3):
		av.push_pose(now - 0.3 + k * 0.1, {"h": h, "hq": Quaternion.IDENTITY, "l": h + Vector3(-0.3, -0.4, -0.2), "lq": Quaternion.IDENTITY,
			"r": h + Vector3(0.3, -0.4, -0.2), "rq": Quaternion.IDENTITY})
	av.update(DT, now)
	res["others_see_the_monk"] = av.monk != null and av.monk.visible and not av.body_root.visible and av.name_tag.visible \
		and av.monk.hand_at(1).distance_to(av.hands[1].global_position) < 0.03
	av.set_monk(false)
	res["others_back_to_fuzz"] = not av.monk.visible and av.body_root.visible
	av.queue_free()
	# not allowed in the vents any more while in there: back to the spawn
	_reset(m.level.spawn)
	t.enter()
	r.role = {}
	t.update(DT, now)
	res["no_rank_no_test"] = not t.inside and t.room == null
	# the void sends you back to the spawn: it unloads
	r.role = {"role": "MODERATOR"}
	t.enter()
	var entered := t.inside
	P.rig_pos = m.level.spawn - P.rig_basis * P.head_local
	t.update(DT, now)
	res["unloads_if_you_go_some_other_way"] = entered and not t.inside and t.room == null and rp.defs.size() == base_ropes
	# Pickles or spiritB in TEST: the host hides them too
	res["pickles_hidden_in_test"] = Net._pickles_in_hall({"pickles": true, "pose": {"h": at_ + Vector3(1, 0.9, -1)}}) \
		and Net._pickles_in_hall({"spirit": true, "pose": {"h": at_ + Vector3(-2, 0.9, 2)}}) \
		and not Net._pickles_in_hall({"pickles": true, "pose": {"h": m.level.spawn}})
	r.role = {}
	t.fake_hands = []
	v.fake_hands = []
	return res


## (build 95) Up a mountain of blocks (toward -Z) like someone who looks where
## they put their hands: one after the other on top of the blocks ahead, as high
## as it reaches, and pushed down until you're over it.
func _block_climb(seconds: float, each: Callable) -> void:
	var w: BlockWorld = m.shroomcraft.world
	var until := now + seconds
	var k := 0
	while now < until:
		var side := -0.2 if k == 0 else 0.2
		var hold := P.head + Vector3(side, -0.6, -0.4)
		for d in [0.95, 0.75, 0.55, 0.35]:
			var b := w.block_of(P.head + Vector3(side, 0, -d))
			var y := ShroomCraft.AT.y + (w.top_at(b.x, b.z) + 1) * BlockWorld.B
			if y < P.head.y + 0.75 and y > P.head.y - 1.05:
				hold = Vector3(P.head.x + side, y, P.head.z - d)
				break
		var hand = P.hands[k]
		# up over it, and down on it
		for q in [[hold + Vector3(0, 0.3, 0.1), 0.12], [hold, 0.09]]:
			var from: Vector3 = P.rig_pos + P.rig_basis * hand.local
			var n := int(float(q[1]) / DT)
			for i in range(n):
				hand.local = P.rig_basis.inverse() * (from.lerp(q[0], (i + 1.0) / n) - P.rig_pos)
				P.update_vr(DT, now)
				each.call()
				now += DT
		# push, till your head's over it
		var way := hold + Vector3(-side, 0.75, -0.2) - P.head
		var steps := int(maxf(way.length() / 3.0, 0.1) / DT)
		for i in range(steps):
			hand.local -= P.rig_basis.inverse() * way / steps
			# (the other one's up already, for the next)
			P.hands[1 - k].local = P.hands[1 - k].local.lerp(Vector3(-side, 1.75, -0.3), 0.25)
			P.update_vr(DT, now)
			each.call()
			now += DT
		k = 1 - k


## (build 95) ShroomCraft BETA: the button in the Testing place, a world of only
## grass, dirt and stone that makes itself, blocks as solid as they look, its
## day and night, EXIT, and everything given back afterwards.
func _craft_check() -> Dictionary:
	var res := {}
	var v: Vents = m.vents
	var t: TestPlace = m.test_place
	var c: ShroomCraft = m.shroomcraft
	var lv: Level = m.level
	var ph: Phys = lv.phys
	var env: Environment = lv.env
	var far := Vector3(0, -100, 0)
	m.roles.is_owner = false
	m.roles.role = {"role": "MODERATOR"}
	lv.set_night(0.0)
	var sky0 := [env.fog_light_color, env.fog_depth_begin, env.fog_depth_end, lv.sun.basis, lv.sky.visible, lv.bare, lv.night]
	_reset(lv.spawn)
	seed(95)
	t.enter()
	# its button, on the right wall, where you can reach it from the floor
	var b: Dictionary = t.buttons.get("craft", {})
	res["button_text"] = (b["label"] as Label3D).text if not b.is_empty() else ""
	res["button_says_it"] = res["button_text"] == "ShroomCraft BETA V1.4"
	if b.is_empty():
		return res
	var at_btn: Vector3 = (b["mesh"] as Node3D).global_position + (b["frame"] as Node3D).global_transform.basis.z * 0.02
	res["on_the_wall_in_reach"] = absf(at_btn.x - TestPlace.AT.x - TestPlace.HX) < 0.15 and at_btn.y - TestPlace.AT.y > 0.9 and at_btn.y - TestPlace.AT.y < 1.5
	res["starts_making_itself"] = c.world != null and not c.inside
	var first_world := c.world
	for i in range(60):
		c.update(DT, now)
		OS.delay_msec(3)
		now += DT
	res["ready_before_you_push"] = c.shown.size() >= 9
	t.fake_hands = [far, at_btn]
	t.update(DT, now)
	t.fake_hands = []
	now += 0.5
	var w := c.world
	var head := P.rig_pos + P.rig_basis * P.head_local
	res["pushed_youre_in"] = c.inside and w == first_world and not t.inside and t.room == null and ShroomCraft.holds(head) and v.hidden() and v.in_test()
	if not c.inside:
		return res
	# the ground catches you, and you stand on it
	var none := func(_x: float) -> void: pass
	_steps(2.0, none)
	var bk := w.block_of(P.head)
	var floor_y := ShroomCraft.AT.y + (w.top_at(bk.x, bk.z) + 1) * BlockWorld.B
	res["stand"] = [snappedf(P.head.y - floor_y, 0.01), snappedf(P.vel.length(), 0.01)]
	res["you_stand_on_the_ground"] = P.head.y - floor_y > VRPlayer.HEAD_R - 0.02 and P.head.y - floor_y < 1.2 and P.vel.length() < 0.1
	res["starts_on_grass"] = w.at(c.start.x, w.top_at(c.start.x, c.start.z), c.start.z) == BlockWorld.GRASS
	res["in_the_morning"] = c.time < 0.12 and ShroomCraft.daylight(c.time) > 0.8
	# all of it round you
	var t0 := Time.get_ticks_msec()
	while c.shown.size() < c.order.size() and Time.get_ticks_msec() - t0 < 20000:
		c._grow(4)
		OS.delay_msec(1)
	res["made"] = [c.shown.size(), c.order.size(), Time.get_ticks_msec() - t0, c.worst_us]
	res["all_round_you"] = c.shown.size() >= c.order.size()
	# only the kinds there are: grass, dirt, stone, and the trees' wood and leaves
	# (a column's last byte is how high its top block is)
	var kinds := {}
	var bare_dirt := 0
	for k in w.chunks:
		var bs: PackedByteArray = w.chunks[k]
		for i in range(0, bs.size(), BlockWorld.H):
			for y in range(BlockWorld.TOP):
				kinds[bs[i + y]] = int(kinds.get(bs[i + y], 0)) + 1
				bare_dirt += int(bs[i + y] == BlockWorld.DIRT and bs[i + y + 1] == BlockWorld.AIR)
	var ids := kinds.keys()
	ids.sort()
	res["kinds"] = kinds
	res["only_these_kinds"] = ids == [BlockWorld.AIR, BlockWorld.GRASS, BlockWorld.DIRT, BlockWorld.STONE, BlockWorld.WOOD, BlockWorld.LEAVES] and ShroomCraft.tiles().get_layers() == 8
	res.merge(_craft_trees_check(c))
	# (build 96) dirt never lies on top without grass, in any world
	for s in range(12):
		var piece: PackedByteArray = BlockWorld.build(s * 5231, Vector2i(s * 7 - 40, 31 - s * 5))["blocks"]
		for i in range(0, piece.size(), BlockWorld.H):
			for y in range(BlockWorld.H - 2):
				bare_dirt += int(piece[i + y] == BlockWorld.DIRT and piece[i + y + 1] == BlockWorld.AIR)
			bare_dirt += int(piece[i + piece[i + BlockWorld.TOP]] == BlockWorld.AIR and piece[i + BlockWorld.TOP] > 0)
	res["bare_dirt_on_top"] = bare_dirt
	res["dirt_on_top_has_grass"] = bare_dirt == 0
	# the world generation: 16-bit, the same from the same seed, another from another
	var one := BlockWorld.build(1234, Vector2i(3, -2))
	var again := BlockWorld.build(1234, Vector2i(3, -2))
	var other := BlockWorld.build(1235, Vector2i(3, -2))
	res["same_seed_same_world"] = one["blocks"] == again["blocks"] and one["blocks"] != other["blocks"]
	var lo := 1 << 30
	var hi := -1
	var low := 99
	var high := 0
	var grown := true
	for s in [w.seed_num, 0, 65535, 40000]:
		var ns := BlockWorld.noises(s)
		for i in range(1500):
			var x := (i % 50) * 14 - 350
			var z := (i / 50) * 23 - 350
			var h16 := BlockWorld.height16(ns, x, z)
			lo = mini(lo, h16)
			hi = maxi(hi, h16)
			var h := BlockWorld.height(ns, x, z)
			low = mini(low, h)
			high = maxi(high, h)
			grown = grown and h == clampi(h16 * BlockWorld.H / 65536, 4, BlockWorld.H - 5)
	res["heights"] = [lo, hi, low, high]
	res["sixteen_bit"] = w.seed_num >= 0 and w.seed_num <= 65535 and lo >= 0 and hi <= 65535 and grown
	res["plains_and_mountains"] = low < 14 and high > 45
	var caves := 0
	for k in w.chunks:
		var bs: PackedByteArray = w.chunks[k]
		for i in range(0, bs.size(), BlockWorld.H * 5):
			for y in range(1, bs[i + BlockWorld.TOP]):
				caves += int(bs[i + y] == BlockWorld.AIR)
	res["cave_blocks"] = caves
	res["there_are_caves"] = caves > 50
	# what you see is what's solid: on the sides of the blocks, and in front of them
	var off := 0.0
	var wrong := 0
	var sides := 0
	var lst := PackedInt32Array([c.col])
	for k in c.shown:
		var am := (c.shown[k] as MeshInstance3D).mesh as ArrayMesh
		# (not at the very edge, where the next blocks aren't made yet)
		if am == null or not c._ready_round(Vector3i(k.x * BlockWorld.CS, 0, k.y * BlockWorld.CS)):
			continue
		var ar := am.surface_get_arrays(0)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var o: Vector3 = (c.shown[k] as Node3D).position
		for i in range(0, vs.size(), 4 * 23):
			var p := o + (vs[i] + vs[i + 1] + vs[i + 2] + vs[i + 3]) * 0.25
			var n := (vs[i + 2] - vs[i]).cross(vs[i + 1] - vs[i]).normalized()
			sides += 1
			off = maxf(off, absf(ph.sdf(p.x, p.y, p.z, lst)))
			var a := p + n * 0.1
			var z := p - n * 0.1
			if absf(ph.sdf(a.x, a.y, a.z, lst) - 0.1) > 0.002 or ph.sdf(z.x, z.y, z.z, lst) > -0.09:
				wrong += 1
	res["sides"] = [sides, snappedf(off, 0.0001), wrong]
	res["seen_is_solid"] = sides > 1000 and off < 0.001 and wrong == 0
	# (and every side with air in front of it is there)
	var here := Vector2i(w.block_of(P.head).x >> 4, w.block_of(P.head).z >> 4)
	var want := 0
	for x in range(here.x * 16, here.x * 16 + 16):
		for z in range(here.y * 16, here.y * 16 + 16):
			for y in range(1, BlockWorld.H):
				if w.at(x, y, z) == BlockWorld.AIR:
					continue
				for f in BlockWorld.WAY:
					want += int(w.at(x + f.x, y + f.y, z + f.z) == BlockWorld.AIR)
	var have: int = ((c.shown[here] as MeshInstance3D).mesh as ArrayMesh).surface_get_array_index_len(0) / 6
	res["every_side"] = [want, have]
	res["no_holes_to_look_through"] = want == have and want > 256
	# running along on your hands, each way: you get somewhere, never into the blocks
	var from := P.head
	var deep := [9.0]
	var ran := []
	for way in range(4):
		P.rig_basis = Basis(Vector3.UP, way * PI * 0.5)
		P.yaw = way * PI * 0.5
		P.rig_pos = from - P.rig_basis * P.head_local
		P.vel = Vector3.ZERO
		P.reset_hands()
		_steps(4.0, func(x: float) -> void:
			var a := _run_path(x, 0.0)
			var z := _run_path(x, 0.5)
			P.hands[0].local = Vector3(-0.22, a.y, a.x)
			P.hands[1].local = Vector3(0.22, z.y, z.x)
			c.update(DT, now)
			deep[0] = minf(deep[0], ph.sdf(P.head.x, P.head.y, P.head.z, lst)))
		ran.append(snappedf(Vector2(P.head.x - from.x, P.head.z - from.z).length(), 0.1))
	res["run"] = [ran, snappedf(deep[0], 0.01)]
	res["you_get_along"] = ran.max() > 6.0 and deep[0] > VRPlayer.HEAD_R - 0.03
	# up a mountain, hand over hand: every step's one you can get up
	var up_at := Vector3i.ZERO
	var most := 0
	for i in range(3600):
		var x := c.start.x + (i % 60) * 9 - 270
		var z := c.start.z + (i / 60) * 9 - 270
		var h := BlockWorld.height(w.ns, x, z)
		var rise := BlockWorld.height(w.ns, x, z - 9) - h
		if rise > most and rise < 11 and BlockWorld.made_at(w.ns, x, h, z) == BlockWorld.GRASS:
			most = rise
			up_at = Vector3i(x, h, z)
	P.rig_basis = Basis.IDENTITY
	P.yaw = 0.0
	P.rig_pos = ShroomCraft.AT + (Vector3(up_at) + Vector3(0.5, 1.0, 0.5)) * BlockWorld.B + Vector3(0, 0.9, 0) - P.head_local
	P.vel = Vector3.ZERO
	P.reset_hands()
	P.update_vr(DT, now)
	t0 = Time.get_ticks_msec()
	while not c._ready_round(w.block_of(P.head), 2) and Time.get_ticks_msec() - t0 < 9000:
		c._grow(4)
		OS.delay_msec(1)
	var y0 := P.head.y
	var best := [0.0]
	_block_climb(8.0, func() -> void:
		c.update(DT, now)
		best[0] = maxf(best[0], P.head.y - y0)
		deep[0] = minf(deep[0], ph.sdf(P.head.x, P.head.y, P.head.z, lst)))
	res["climb"] = [most, snappedf(best[0], 0.1), snappedf(deep[0], 0.01)]
	res["you_can_climb"] = most > 5 and best[0] > 2.0 and deep[0] > VRPlayer.HEAD_R - 0.03
	# dropped all over the place: always caught
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7
	var fell := 0
	for i in range(12):
		var x := w.block_of(P.head).x + rnd.randi_range(-30, 30)
		var z := w.block_of(P.head).z + rnd.randi_range(-30, 30)
		var y := ShroomCraft.AT.y + (w.top_at(x, z) + 1) * BlockWorld.B
		P.rig_pos = Vector3(ShroomCraft.AT.x + (x + 0.5) * BlockWorld.B, y + 4.0, ShroomCraft.AT.z + (z + 0.5) * BlockWorld.B) - P.rig_basis * P.head_local
		P.vel = Vector3(0, -12, 0)
		P.reset_hands()
		_steps(1.2, none)
		fell += int(ph.sdf(P.head.x, P.head.y, P.head.z, lst) < VRPlayer.HEAD_R - 0.03 or P.head.y < y - 8.0)
	res["always_caught"] = fell == 0
	# as far as you go: there's always more, what's far behind goes, and EXIT comes along
	var worst := 0.0
	var gap := 0
	from = P.head
	for i in range(90):
		var x := P.rig_pos + P.rig_basis * P.head_local + Vector3(1.6, 0, 0.7)
		var q := w.block_of(x)
		var up_to := 0
		for j in range(9):
			up_to = maxi(up_to, w.top_at(q.x + j % 3 - 1, q.z + j / 3 - 1))
		x.y = ShroomCraft.AT.y + (up_to + 1) * BlockWorld.B + 0.9
		P.rig_pos = x - P.rig_basis * P.head_local
		P.vel = Vector3.ZERO
		P.reset_hands()
		# (the time you'd need for that, as fast as anyone can go)
		var t1 := Time.get_ticks_msec()
		for j in range(6):
			P.update_vr(DT, now)
			c.update(DT, now)
			now += DT
		while not c.busy.is_empty() and Time.get_ticks_msec() - t1 < 1700.0 / VRPlayer.MAX_SPEED:
			c._grow(1)
			OS.delay_msec(1)
		c.update(DT, now)
		gap += int(not w.chunks.has(Vector2i(q.x >> 4, q.z >> 4)))
		worst = maxf(worst, Vector2(c.sign.global_position.x - P.head.x, c.sign.global_position.z - P.head.z).length())
	var far_off := 0
	for k in c.shown:
		far_off = maxi(far_off, maxi(absi(k.x - (w.block_of(P.head).x >> 4)), absi(k.y - (w.block_of(P.head).z >> 4))))
	res["far"] = [snappedf(P.head.x - from.x, 1.0), c.shown.size(), far_off, snappedf(worst, 0.1), gap]
	res["it_goes_on"] = P.head.x - from.x > 100.0 and gap == 0 and far_off <= ShroomCraft.GONE and c.shown.size() < 240 and w.chunks.size() == c.shown.size()
	res["exit_comes_along"] = worst < ShroomCraft.SIGN_FAR + 3.0
	res.merge(_craft_build_check(c))
	res.merge(_craft_table_check(c))
	res.merge(_craft_share_check(c))
	# out through the bottom (NOCLIP): back on top
	P.rig_pos = ShroomCraft.AT + Vector3(5, -9, 5) - P.rig_basis * P.head_local
	c.update(DT, now)
	head = P.rig_pos + P.rig_basis * P.head_local
	res["back_on_top"] = c.inside and ph.sdf(head.x, head.y, head.z, lst) > VRPlayer.HEAD_R and w.block_of(head).y > w.top_at(w.block_of(head).x, w.block_of(head).z)
	P.update_vr(DT, now)
	for i in range(80):
		c._grow(4)
		OS.delay_msec(2)
	# day and night
	c.time = 0.25
	c._paint_sky(true)
	var noon := [lv.night, lv.sun.light_energy, (c.mat.get_shader_parameter("sky_light") as Vector3).x]
	c.time = 0.75
	c._paint_sky(true)
	var midnight := [lv.night, lv.sun.light_energy, (c.mat.get_shader_parameter("sky_light") as Vector3).x]
	res["noon_midnight"] = [noon, midnight]
	res["day_and_night"] = noon[0] < 0.02 and midnight[0] > 0.98 and noon[1] > float(midnight[1]) * 2.0 and noon[2] > 0.95 and midnight[2] < 0.35
	c.time = 0.3
	var nights := 0
	var was := false
	for i in range(int(ShroomCraft.DAY_LEN * 2.0 / 0.5)):
		c._tick(0.5)
		var dark := ShroomCraft.daylight(c.time) < 0.1
		nights += int(dark and not was)
		was = dark
	res["it_goes_round"] = nights == 2 and absf(c.time - 0.3) < 0.01
	res["its_own_sky"] = c.sky.visible and not lv.sky.visible
	# EXIT, poked: back in the Testing place, by its button; all given back
	c.update(DT, now)
	var ex := c.sign.global_transform * Vector3(0, ShroomCraft.SIGN_H, 0.06)
	res["exit_says_exit"] = c.sign.find_children("*", "Label3D", true, false).map(func(l) -> String: return l.text) == ["EXIT"]
	c.fake_hands = [far, ex]
	c.update(DT, now)
	c.fake_hands = []
	now += 0.5
	head = P.rig_pos + P.rig_basis * P.head_local
	res["exit_works"] = not c.inside and t.inside and head.distance_to(at_btn) < 2.2 and c.sign == null and P.phys_only.is_empty()
	t.leave()
	c.update(DT, now)
	res["gone_when_you_leave"] = c.world == null and c.shown.is_empty() and not v.hidden()
	lv.set_night(0.0)
	var sky1 := [env.fog_light_color, env.fog_depth_begin, env.fog_depth_end, lv.sun.basis, lv.sky.visible, lv.bare, lv.night]
	res["sky_given_back"] = sky0 == sky1 and not c.sky.visible
	# in a room: everyone the same world, at the same time of day
	var net: Net = m.net
	var keep := [net.mode, net.my_id, net.host_id]
	net.mode = Net.HOSTING
	net.my_id = "room-a"
	var host_seed := int(c.store(c.which())["seed"])
	c._tick(0.0)
	var host_time := c.time
	net.mode = Net.JOINED
	net.my_id = "someone"
	net.host_id = "room-a"
	var join_seed := int(c.store(c.which())["seed"])
	c._tick(0.0)
	res["a_room_shares_it"] = host_seed == join_seed and absf(host_time - c.time) < 0.01
	net.host_id = "room-b"
	res["another_room_another_world"] = int(c.store(c.which())["seed"]) != host_seed
	net.mode = keep[0]
	net.my_id = keep[1]
	net.host_id = keep[2]
	# not allowed any more, or gone some other way: out, and it all goes
	t.enter()
	t.press("craft")
	var was_in := c.inside
	m.roles.role = {}
	c.update(DT, now)
	head = P.rig_pos + P.rig_basis * P.head_local
	res["no_rank_no_craft"] = was_in and not c.inside and head.distance_to(lv.spawn) < 0.1 and P.phys_only.is_empty()
	c.enter()
	res["not_without_a_rank"] = not c.inside
	m.roles.role = {"role": "MODERATOR"}
	t.enter()
	t.press("craft")
	was_in = c.inside
	P.rig_pos = lv.spawn - P.rig_basis * P.head_local
	c.update(DT, now)
	res["unloads_if_you_go_some_other_way"] = was_in and not c.inside and c.world == null and P.phys_only.is_empty() and lv.sky.visible
	res["pickles_hidden_in_there"] = Net._pickles_in_hall({"pickles": true, "pose": {"h": ShroomCraft.AT + Vector3(300, 20, -90)}})
	# with a keyboard: the blocks hold you up too
	var keep_mode: String = m.mode
	m.mode = "desktop"
	t.enter()
	t.press("craft")
	for i in range(int(1.5 / DT)):
		P.update_desktop(DT, now, m.desk)
		c.update(DT, now)
		now += DT
	var db := c.world.block_of(P.desk_body) if c.world else Vector3i.ZERO
	var dy := P.desk_body.y - ShroomCraft.AT.y - (c.world.top_at(db.x, db.z) + 1) * BlockWorld.B if c.world else 99.0
	res["desk"] = snappedf(dy, 0.01)
	res["keys_stand_too"] = c.inside and dy > 0.2 and dy < 0.5
	c.leave()
	t.leave()
	m.mode = keep_mode
	_reset(lv.spawn)
	# the start: always grass, about flat, in every world
	var bumpy := 0
	var not_grass := 0
	for s in range(40):
		var sw := BlockWorld.new()
		sw.setup(s * 1637, Vector3.ZERO)
		var st := sw.start_block()
		var got := BlockWorld.build(s * 1637, Vector2i(st.x >> 4, st.z >> 4))
		sw.put(got)
		not_grass += int(sw.at(st.x, st.y, st.z) != BlockWorld.GRASS or sw.at(st.x, st.y + 1, st.z) != BlockWorld.AIR)
		for q in [[2, 0], [-2, 0], [0, 2], [0, -2]]:
			bumpy += int(absi(BlockWorld.height(sw.ns, st.x + int(q[0]), st.z + int(q[1])) - st.y) > 1)
	res["starts"] = [not_grass, bumpy]
	res["a_good_start_in_every_world"] = not_grass == 0 and bumpy < 6
	# whoever has the newest build never gets the PLEASE UPDATE screen (the
	# owner turns it on for older ones: updates.json's "build" may be this one)
	if FileAccess.file_exists("res://../updates.json"):
		var up = JSON.parse_string(FileAccess.get_file_as_string("res://../updates.json"))
		res["update_board_asks_for"] = [int(up["build"]) if up is Dictionary else -1, UpdateLock.BUILD]
		res["no_red_screen_on_the_newest"] = up is Dictionary and int(up["build"]) <= UpdateLock.BUILD
	m.roles.role = {}
	c.update(DT, now)
	return res


## Its trigger, grip and Y, by hand (what: "0:by_button", "1:trigger", ...), for
## a while.
func _craft_hold(c: ShroomCraft, what: Dictionary, seconds: float) -> void:
	var f := CraftBuild.keys(false, false, false)
	f.merge(what, true)
	c.build.fake = f
	for i in range(maxi(1, int(round(seconds / DT)))):
		P.update_vr(DT, now)
		c.update(DT, now)
		now += DT


## What you see is all made (nothing on its way).
func _craft_settle(c: ShroomCraft) -> void:
	var t0 := Time.get_ticks_msec()
	while (not c.jobs.is_empty() or not c.stale.is_empty() or not c.busy.is_empty() or c.full_at != c._here()) and Time.get_ticks_msec() - t0 < 15000:
		c._grow(6)
		OS.delay_msec(1)


## Is what you see of the pieces round here just what's there now? (Made again
## from nothing, and compared.)
func _craft_looks_right(c: ShroomCraft, keys: Array) -> bool:
	_craft_settle(c)
	for k in keys:
		var fresh := BlockWorld.build(c.world.seed_num, k, c.world.changed_near(k))
		if fresh["blocks"] != c.world.chunks[k]:
			return false
		var am := (c.shown[k] as MeshInstance3D).mesh as ArrayMesh
		var ar := am.surface_get_arrays(0)
		if ar[Mesh.ARRAY_VERTEX] != fresh["verts"] or ar[Mesh.ARRAY_INDEX] != fresh["idx"]:
			return false
	return true


## (build 97) Trees: on grass, a trunk of wood with leaves on it, not where you
## start; more of them in the woods; the same for everyone; solid, and you get
## wood and leaves from them. And a kind of block this game doesn't know (from a
## newer one in your room) shows MISSING TEXTURE, and works.
func _craft_trees_check(c: ShroomCraft) -> Dictionary:
	var res := {}
	var w := c.world
	var ph: Phys = m.level.phys
	var lst := PackedInt32Array([c.col])
	var trees := []
	var in_a_wood := 0
	var few := 99
	for q in range(16):
		# (squares of 50 x 50 blocks)
		var n := 0
		for i in range(100):
			var t := BlockWorld.tree_in(w.ns, q % 4 * 10 - 20 + i % 10, q / 4 * 10 - 20 + i / 10)
			if not t.is_empty():
				n += 1
				trees.append(t)
		in_a_wood = maxi(in_a_wood, n)
		few = mini(few, n)
	res["trees"] = [trees.size(), in_a_wood, few]
	res["there_are_trees"] = trees.size() > 60 and in_a_wood > few * 2 and in_a_wood > 12
	var right := 0
	var near := 99
	var one := PackedInt32Array()
	for t: PackedInt32Array in trees:
		near = mini(near, maxi(absi(t[0] - c.start.x), absi(t[1] - c.start.z)))
		var k := BlockWorld.key_of(Vector3i(t[0], 0, t[1]))
		if not w.chunks.has(k):
			continue
		var ok: bool = w.at(t[0], t[2], t[1]) == BlockWorld.GRASS and t[3] >= 4 and t[3] <= 6
		for y in range(t[2] + 1, t[2] + t[3] + 1):
			ok = ok and w.at(t[0], y, t[1]) == BlockWorld.WOOD
		ok = ok and w.at(t[0], t[2] + t[3] + 1, t[1]) == BlockWorld.LEAVES
		right += int(ok) if ok else -1000
		if c._ready_round(Vector3i(t[0], 0, t[1])):
			one = t
	res["trees_right"] = right
	res["a_trunk_with_leaves_on_grass"] = right > 5
	res["none_where_you_start"] = near > 5
	# one by one the same as all at once (what's sent to others counts on it)
	var other := 0
	for i in range(1500):
		var t: PackedInt32Array = trees[i % trees.size()]
		var p := Vector3i(t[0] + i % 7 - 3, t[2] + (i / 7) % 9, t[1] + (i / 49) % 7 - 3)
		if w.chunks.has(BlockWorld.key_of(p)):
			other += int(BlockWorld.made_at(w.ns, p.x, p.y, p.z) != w.at(p.x, p.y, p.z))
	res["the_same_for_everyone"] = other == 0
	# solid; and you get them
	var trunk := Vector3i(one[0], one[2] + 2, one[1])
	var mid := w.middle(trunk)
	res["solid"] = ph.sdf(mid.x, mid.y, mid.z, lst) < -0.2
	var bag: Array = (c.here["bag"] as Array).duplicate()
	var bar: Array = (c.here["bar"] as Array).duplicate()
	c.build._break(trunk, 1)
	c.build._break(trunk + Vector3i(0, one[3] - 1, 0), 1)
	res["you_get_wood_and_leaves"] = int(c.here["bag"][4]) == int(bag[4]) + 1 and int(c.here["bag"][5]) == int(bag[5]) + 1 and 4 in c.here["bar"] and 5 in c.here["bar"]
	res["no_hole_where_it_was"] = _craft_looks_right(c, [BlockWorld.key_of(trunk)])
	# a kind from a newer game
	res["takes_new_kinds"] = ShroomCraft._cell([1, 20, 3, 9]) != null and ShroomCraft._cell([1, 20, 3, 16]) == null and ShroomCraft._cell([1, 20, 3, -1]) == null
	c.change(trunk, 9)
	var am := BlockWorld.mesh(w.with_border(BlockWorld.key_of(trunk)))
	var shows := 0
	for col: Color in am["cols"]:
		shows += int(roundi(col.b * 8.0) == BlockWorld.PIC_MISSING)
	res["unknown_shows_missing_texture"] = shows >= 16 and BlockWorld.name_of(9) == "Missing texture" \
		and c.mat.get_shader_parameter("missing") == MissingTexture.tile()
	c.build._break(trunk, 1)
	res["and_works"] = w.at(trunk.x, trunk.y, trunk.z) == BlockWorld.AIR and int(c.here["bag"][9]) == 1 and 9 in c.here["bar"]
	# (as it was)
	c.change(trunk, BlockWorld.WOOD)
	c.change(trunk + Vector3i(0, one[3] - 1, 0), BlockWorld.LEAVES)
	for i in range(bag.size()):
		c.here["bag"][i] = bag[i]
	for i in range(bar.size()):
		c.here["bar"][i] = bar[i]
	c.here["held"] = 0
	if c.build.in_hand:
		c.build.in_hand.queue_free()
		c.build.in_hand = null
		c.build.in_hand_kind = 0
	c.build.broken_n = 0
	return res


## (build 97) MISSING TEXTURE: in the game's own code, and wherever a texture's
## file isn't there (or broken).
func _missing_check() -> Dictionary:
	var res := {}
	var im := MissingTexture.picture()
	var dark := 0
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			dark += int(im.get_pixel(x, y).r < 0.5)
	res["the_picture"] = [im.get_width(), im.get_height(), dark]
	res["its_the_one_you_sent"] = im.get_size() == Vector2i(206, 50) and dark > 500 and im.get_pixel(2, 2) == Color.WHITE
	res["not_a_file"] = FileAccess.get_file_as_string("res://scripts/missing_texture.gd").contains("iVBORw0KGgo") if FileAccess.file_exists("res://scripts/missing_texture.gd") else true
	# a file that's there: itself; one that isn't, or is broken: the picture
	var there := MissingTexture.of("res://data/vent.jpg")
	res["there_shows_itself"] = there != MissingTexture.tile() and there.get_width() > 16
	MissingTexture.gone.clear()
	res["gone_shows_it"] = MissingTexture.of("res://data/no_such_texture.png") == MissingTexture.tile() and MissingTexture.gone.size() == 1
	res["wide_ones_too"] = MissingTexture.of("res://data/no_such_logo.png", true) == MissingTexture.wide()
	res["not_a_texture"] = MissingTexture.of("res://data/level2.json") == MissingTexture.tile()
	res["layers_too"] = MissingTexture.layers_of("res://data/no_such_layers.png").get_layers() == 1
	res["flat_bumps"] = MissingTexture.bumps_of("res://data/no_such_n.webp") != MissingTexture.tile()
	# every one of the game's textures: taken away, it shows the picture
	var all := {"vents": MissingTexture.of("res://data/vent.jpg"), "tutorial": Tutorial._tex_mat("res://data/tut_grass.png", 1.0, true).albedo_texture}
	var plain := true
	for k in all:
		plain = plain and all[k] != MissingTexture.tile()
	MissingTexture.pretend = ["vent", "tut_grass", "pickle_skin", "pickle_glass", "jumpscare", "steamvr_logo"]
	var gone := [MissingTexture.of("res://data/vent.jpg"), Tutorial._tex_mat("res://data/tut_grass.png", 1.0, true).albedo_texture]
	var logo := VRPlayer.make_steamvr_logo(true)
	var card := DeathLook.scare_card()
	var on_card := (card.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override as StandardMaterial3D
	res["every_texture_of_the_game"] = plain and gone.all(func(t) -> bool: return t == MissingTexture.tile()) and logo.texture == MissingTexture.wide() \
		and on_card != null and on_card.albedo_texture == MissingTexture.tile()
	MissingTexture.pretend = []
	# the copy with no textures at all: all of them (this game: none of that)
	res["normal_copy"] = not MissingTexture.none and m.shroomcraft != null
	MissingTexture.none = true
	res["none_at_all"] = MissingTexture.of("res://data/vent.jpg") == MissingTexture.tile() and MissingTexture.layers_of(Level.WORLD_TEX).get_layers() == 1
	MissingTexture.none = false
	logo.free()
	card.free()
	# sounds the same: one that's there, one that isn't (silence), and nobody
	# loads one past it
	var tap := MissingSound.of("res://data/sfx/tap_grass.ogg")
	res["sound_there"] = tap is AudioStreamOggVorbis and tap.get_length() > 0.01
	MissingSound.gone.clear()
	var none_there := MissingSound.of("res://data/sfx/no_such_sound.ogg") as AudioStreamWAV
	res["gone_sound_is_silence"] = none_there != null and none_there.data.count(0) == none_there.data.size() and Sfx.looped(none_there).get_length() > 0.2 and MissingSound.gone.size() == 1
	MissingSound.none = true
	res["no_sounds_at_all"] = MissingSound.of("res://data/sfx/tap_grass.ogg") is AudioStreamWAV and MissingSound.quiet("Sfx") and MissingSound.quiet("Music") and not MissingSound.quiet("Voice")
	MissingSound.none = false
	res["normal_copy_is_heard"] = not MissingSound.quiet("Sfx") and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Sfx"))
	# nobody loads a texture (or a sound) past it (looked up in the game's own code)
	var past := []
	var dir := DirAccess.open("res://scripts")
	if dir != null and FileAccess.file_exists("res://scripts/level.gd"):
		for f in Array(dir.get_files()).filter(func(n: String) -> bool: return n.ends_with(".gd") and not n in ["selftest.gd", "missing_texture.gd", "missing_sound.gd"]):
			for l in FileAccess.get_file_as_string("res://scripts/" + f).split("\n"):
				if l.contains("texture = load(") or l.contains("_tex = load(") or l.contains("_tex\", load(") or (l.contains(" load(") or l.contains("(load(")) and (l.contains(".ogg") or l.contains("MUSIC") or l.contains("VOICE")):
					past.append(f + ": " + l.strip_edges())
	res["loaded_past_it"] = past
	res["nothing_loads_past_it"] = past.is_empty()
	return res


## (V1.4) Flashlights, and seeing everything the others do.
func _craft_share_check(c: ShroomCraft) -> Dictionary:
	var res := {}
	var b := c.build
	var li := c.light
	var sh := c.share
	var net: Net = m.net
	var bag: Array = c.here["bag"]
	var keep := [net.mode, net.players, net.avatars, net.my_slot, c.hold, c.told, c.have_all]
	var torches := func() -> int: return int(c.mat.get_shader_parameter("torches"))
	b.test_aim = [Vector3(0.2, -0.3, -1.0), Vector3.ZERO]
	b.fake_hands = []
	li.start()
	_craft_hold(c, {}, 0.1)
	# a click of the left thumbstick: on; another: off. It's in your hand
	res["off_at_first"] = not li.on and torches.call() == 0 and li.lamps.is_empty()
	_craft_hold(c, {"0:primary_click": true}, 0.3)
	_craft_hold(c, {}, 0.1)
	var lamp: Node3D = li.lamps[-1]["node"] if li.lamps.has(-1) else null
	res["a_click_turns_it_on"] = li.on and torches.call() == 1 and lamp != null and lamp.get_parent() == P.hands[0].node and li.clicks == 1
	if lamp == null:
		return res
	var at: PackedVector4Array = c.mat.get_shader_parameter("torch_at")
	var way: PackedVector3Array = c.mat.get_shader_parameter("torch_way")
	res["it_shines_where_you_point"] = way[0].distance_to(b.test_aim[0].normalized()) < 0.02 and Vector3(at[0].x, at[0].y, at[0].z).distance_to(P.hands[0].pos) < 0.2 and at[0].w == 1.0
	res["players_light_up_too"] = (li.lamps[-1]["spot"] as SpotLight3D).is_visible_in_tree() and (-(li.lamps[-1]["spot"] as Node3D).global_basis.z).normalized().distance_to(way[0]) < 0.02
	_craft_hold(c, {"0:primary_click": true}, 0.3)
	_craft_hold(c, {}, 0.1)
	res["another_turns_it_off"] = not li.on and torches.call() == 0 and not li.lamps.has(-1)
	# its button on the inventory does the same
	b.set_open(true)
	_craft_hold(c, {}, 0.1)
	var spot: Dictionary = b.table.spots.filter(func(s: Dictionary) -> bool: return s["what"] == "light")[0]
	b.fake_hands = [P.hands[0].pos, P.hands[0].pos + Vector3(0, 0, 3)]
	_craft_hold(c, {}, 0.1)
	b.fake_hands = [P.hands[0].pos, b.panel.global_transform * ((spot["at"] as Vector3) + Vector3(0, 0, 0.03))]
	_craft_hold(c, {}, 0.05)
	res["its_button_too"] = li.on and (spot["pic"] as Node3D).visible and (spot["pic"] as MeshInstance3D).material_override == b.icon_mat
	b.fake_hands = []
	b.set_open(false)
	li.on = false
	# when it gets dark it tells you how (once)
	li.start()
	c.hold = 0.25
	b.hinted_at = now - 20.0
	_craft_hold(c, {}, 0.1)
	m.ui.toast_text = ""
	_craft_hold(c, {}, 0.1)
	var by_day: String = m.ui.toast_text
	c.hold = 0.75
	_craft_hold(c, {}, 0.2)
	res["says_it_in_the_dark"] = by_day == "" and m.ui.toast_text == "It's dark! Click your left thumbstick: flashlight"
	m.ui.toast_text = ""
	_craft_hold(c, {}, 0.2)
	res["says_it_once"] = m.ui.toast_text == ""
	# someone else in there: a pretend one, right in front of you
	net.avatars = {}
	net.my_slot = 0
	var friend := func(s: int, where: Vector3) -> RemoteAvatar:
		var av := RemoteAvatar.new()
		m.add_child(av)
		av.setup(m.level.meshes, m.fonts, m.level.phys, m.fx)
		av.set_profile("FRIEND", 2, "", "", false)
		var q := Quaternion(Vector3.UP, 0.7)
		av._show_pose({"h": where, "hq": q, "l": where + Vector3(-0.3, -0.2, -0.3), "lq": q, "r": where + Vector3(0.3, -0.2, -0.3), "rq": q}, now)
		av.visible = true
		net.avatars[s] = av
		return av
	var av: RemoteAvatar = friend.call(3, P.head + Vector3(0, 0, -1.5))
	var under := c.world.block_of(P.head + Vector3(0, 0, -2.2))
	under.y = c.world.top_at(under.x, under.z)
	c.change(under, BlockWorld.STONE)
	var say := {"t": "ch", "s": 3, "k": BlockWorld.PICKAXE, "d": [under.x, under.y, under.z], "h": 1, "f": [0.0, 0.0, -1.0]}
	var mine_ := sh.sent
	sh.heard(3, say, now)
	_craft_hold(c, {}, 0.1)
	var w: Dictionary = sh.who[3]
	res["you_see_their_pickaxe"] = w["item"] != null and (w["item"] as Node3D).is_visible_in_tree() and (w["item"] as Node3D).get_parent() == av.hands[1] and (w["item"] as MeshInstance3D).mesh == CraftTable.pickaxe()
	var half: float = ((w["over"] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("broken") if w["over"] != null else -1.0
	_craft_hold(c, {}, 0.1)
	var more: float = ((w["over"] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("broken") if w["over"] != null else -1.0
	res["you_see_the_cracks"] = w["over"] != null and (w["over"] as Node3D).visible and half > 0.1 and more > half + 0.2 and (w["over"] as Node3D).global_position.distance_to(c.world.middle(under)) < 0.01
	res["it_swings"] = float(w["swing"]) > 0.0
	way = c.mat.get_shader_parameter("torch_way")
	res["their_light_shines_for_you"] = torches.call() == 1 and li.lamps.has(3) and (li.lamps[3]["node"] as Node3D).get_parent() == av.hands[0] \
		and way[0].distance_to(Basis(Vector3.UP, 0.7) * Vector3(0, 0, -1)) < 0.02
	c.change(under, BlockWorld.AIR)
	_craft_hold(c, {}, 0.05)
	res["gone_when_its_broken"] = not (w["over"] as Node3D).visible
	sh.heard(3, {"k": BlockWorld.PLANKS, "h": 1}, now)
	_craft_hold(c, {}, 0.05)
	res["you_see_their_block"] = (w["item"] as Node3D).visible and (w["item"] as MeshInstance3D).material_override == c.mat and torches.call() == 0 and not li.lamps.has(3)
	sh.heard(3, {"k": 0}, now)
	_craft_hold(c, {}, 0.05)
	res["empty_hand"] = not (w["item"] as Node3D).visible
	# only what makes sense counts
	var ok := true
	for bad in [{}, {"k": "x", "d": "y", "f": 5}, {"k": 9999, "d": [1, 2], "f": [1, 2]}, {"k": -4, "d": [1, -9, 2], "h": "q", "f": [NAN, 0, 0]}, {"k": [1], "d": [{}, 1, 2], "f": [INF, 0, 0]}, {"k": 2.0, "d": [1e12, 5, 3], "f": [9, 9, 9]}]:
		sh.heard(3, bad, now)
		_craft_hold(c, {}, 0.02)
		ok = ok and w["c"] == null and w["f"] == Vector3.ZERO and int(w["k"]) in [0, 2]
	res["nonsense_does_nothing"] = ok
	# lots of lights: the four nearest shine on the blocks, yours always
	li.on = true
	for i in range(6):
		friend.call(10 + i, P.head + Vector3(1.0 + i * 1.5, 0, 0))
		sh.heard(10 + i, {"k": 0, "f": [0, 0, -1]}, now)
	_craft_hold(c, {}, 0.05)
	at = c.mat.get_shader_parameter("torch_at")
	res["four_at_once"] = torches.call() == 4 and li.lamps.size() == 7 and Vector3(at[0].x, at[0].y, at[0].z).distance_to(P.hands[0].pos) < 0.2 and at[3].x < P.head.x + 4.4
	# nothing heard for a while, or they're gone: nothing left of it
	net.avatars[10].queue_free()
	net.avatars.erase(10)
	_craft_hold(c, {}, 0.05)
	var one_less: bool = not sh.who.has(10) and not li.lamps.has(10)
	now += CraftShare.GONE + 1.0
	_craft_hold(c, {}, 0.05)
	res["gone_when_they_are"] = one_less and sh.who.is_empty() and li.lamps.keys() == [-1]
	for s in net.avatars:
		net.avatars[s].queue_free()
	net.avatars = {}
	li.on = false
	# what you say about yourself: only when something changes, and now and then
	# (nobody's listening while you're alone)
	res["alone_you_say_nothing"] = sh.sent == mine_
	bag.fill(0)
	c.here["bar"].fill(0)
	CraftBuild.give(c.here, BlockWorld.PICKAXE)
	c.here["held"] = BlockWorld.PICKAXE
	li.on = true
	b.breaks[1] = true
	b.hit[1] = {"c": under, "n": Vector3i.UP, "d": 1.0}
	b.dig[1] = under
	b.dig_t[1] = 0.1
	var ev := sh.mine()
	sh.heard(4, ev, now)
	var back: Dictionary = sh.who[4]
	res["what_you_say_is_what_they_get"] = back["k"] == BlockWorld.PICKAXE and back["c"] == under and back["h"] == 1 and (back["f"] as Vector3).distance_to(li.way_in_hand()) < 0.06 \
		and CraftShare.clean(back)["d"] == [under.x, under.y, under.z]
	sh.who.erase(4)
	b.breaks[1] = false
	b.hit[1] = {}
	b.dig_t[1] = 0.0
	# hosting: whoever's in there counts, with a rank or not
	net.mode = Net.HOSTING
	var st: Dictionary = c.store(c.which())
	# (high up, where there's only air in any world)
	var cell := Vector3i(under.x, BlockWorld.HIGHEST - 1, under.z)
	net.players = {5: {"peer": 77, "pose": {"h": c.world.middle(cell) + Vector3(0, 1.0, 0)}}}
	c.told = {}
	c.told_room = ""
	c.host_event(5, {"t": "cbq"})
	c.host_event(5, {"t": "cb", "e": [cell.x, cell.y, cell.z, BlockWorld.PLANKS], "w": 0})
	res["no_rank_is_fine_in_there"] = c.told.has(5) and int((st["edits"].get(BlockWorld.key_of(cell), {}) as Dictionary).get(cell, -1)) == BlockWorld.PLANKS
	c.host_event(5, {"t": "ch", "k": BlockWorld.PICKAXE, "f": [0, 0, -1]})
	res["the_host_hears_them"] = sh.who.has(5) and sh.who[5]["k"] == BlockWorld.PICKAXE
	sh.who.erase(5)
	# ...but not from somewhere else
	net.players[5]["pose"]["h"] = m.level.spawn
	c.host_event(5, {"t": "ch", "k": BlockWorld.PICKAXE})
	c.host_event(5, {"t": "cb", "e": [cell.x, cell.y, cell.z, 0], "w": PI})
	res["only_from_in_there"] = not sh.who.has(5) and int(st["edits"][BlockWorld.key_of(cell)][cell]) == BlockWorld.PLANKS
	# in someone's room: a block you both broke is only one of yours; and until
	# their blocks are here you can't change any (a few seconds at most)
	net.mode = Net.JOINED
	st = c.store(c.which())
	c.have_all = true
	CraftBuild.give(st, BlockWorld.DIRT, 2)
	c.client_event({"t": "cbn", "e": [cell.x, cell.y, cell.z, 0], "w": 0, "b": BlockWorld.DIRT})
	res["one_block_for_two"] = int(st["bag"][BlockWorld.DIRT]) == 1
	c.have_all = false
	c.asked_at = c.clock
	var wait0 := c.waiting()
	c.asked_at = c.clock - 7.0
	res["waits_for_their_blocks"] = wait0 and not c.waiting()
	net.mode = keep[0]
	net.players = keep[1]
	net.avatars = keep[2]
	net.my_slot = keep[3]
	c.hold = keep[4]
	c.told = keep[5]
	c.have_all = keep[6]
	li.on = false
	bag.fill(0)
	c.here["bar"].fill(0)
	c.here["held"] = 0
	b.test_aim = [Vector3.ZERO, Vector3.ZERO]
	_craft_hold(c, {}, 0.05)
	return res


## (V1.3) Crafting: planks out of wood, a pickaxe out of planks.
func _craft_table_check(c: ShroomCraft) -> Dictionary:
	var res := {}
	var b := c.build
	var t := b.table
	var w := c.world
	const W := BlockWorld.WOOD
	const PL := BlockWorld.PLANKS
	const PICK := BlockWorld.PICKAXE
	var bag: Array = c.here["bag"]
	var bar: Array = c.here["bar"]
	var clean := func() -> void:
		bag.fill(0)
		bar.fill(0)
		c.here["held"] = 0
		t.grid.fill(0)
		t.ghost.fill(0)
		b.fake_hands = []
	var grid_of := func(rows: String) -> Array: return Array(rows.replace("/", "").split("")).map(func(ch: String) -> int: return {".": 0, "W": W, "P": PL, "D": BlockWorld.DIRT, "K": PICK}[ch])
	# the recipes: one tree block, wherever it is, makes planks; five planks
	# make a pickaxe, in its shape; nothing else makes anything
	var anywhere := true
	for i in range(9):
		var g := [0, 0, 0, 0, 0, 0, 0, 0, 0]
		g[i] = W
		anywhere = anywhere and CraftTable.makes(g) == 0
	res["planks_need_one_tree_block"] = anywhere and CraftTable.recipes()[0]["id"] == PL and CraftTable.recipes()[0]["n"] == 4
	res["pickaxe_needs_its_shape"] = CraftTable.makes(grid_of.call("PPP/.P./.P.")) == 1 and CraftTable.recipes()[1]["id"] == PICK and CraftTable.recipes()[1]["n"] == 1
	var nope := []
	for g in [".../.../...", "WW./.../...", "W.W/.../...", "P../.../...", "D../.../...", "WD./.../...", "PPP/.P./...", "PP./.P./.P.", ".P./.P./PPP", "PPP/.P./.W.", "WWW/.W./.W.", "PPP/PPP/PPP", "PPP/.P./.PP", "K../.../...", "P../PPP/P.."]:
		nope.append(CraftTable.makes(grid_of.call(g)))
	res["nothing_else_makes_anything"] = nope.count(-1) == nope.size()
	# the panel: everything's on it, in its own place, and nothing overlaps
	clean.call()
	b.set_open(true)
	var all := t.spots.map(func(s: Dictionary) -> Array: return [s["at"], s["half"]]) + b.slots.map(func(s: Dictionary) -> Array: return [s["at"], CraftBuild.SLOT * 0.5 + 0.002])
	var fits := t.spots.size() == 13
	for i in range(all.size()):
		var p: Vector3 = all[i][0] - CraftBuild.PANEL_MID
		fits = fits and absf(p.x) + all[i][1] < CraftBuild.PANEL_SIZE.x * 0.5 and absf(p.y) + all[i][1] < CraftBuild.PANEL_SIZE.y * 0.5
		for j in range(i):
			var q: Vector3 = all[i][0] - all[j][0]
			fits = fits and maxf(absf(q.x), absf(q.y)) > float(all[i][1]) + float(all[j][1])
	res["crafting_fits_on_the_panel"] = fits
	res["a_hand_at_its_top_is_at_the_menu"] = m.open_menus().any(func(e: Array) -> bool: return e[0] == b.panel and Vector2(0.21, 0.40).length() < float(e[2]))
	# a hand: what it touches, and off it again
	var at := func(s: Dictionary) -> Vector3: return b.panel.global_transform * ((s["at"] as Vector3) + Vector3(0, 0, 0.03))
	var spot := func(what: String, i := 0) -> Dictionary:
		return b.slots[i] if what == "slot" else t.spots.filter(func(s: Dictionary) -> bool: return s["what"] == what and s["i"] == i)[0]
	var off := func(seconds := 0.1) -> void:
		b.fake_hands = [P.hands[0].pos, P.hands[0].pos + Vector3(0, 0, 3)]
		_craft_hold(c, {}, seconds)
	var slide := func(what: String, i := 0) -> void:
		b.fake_hands = [P.hands[0].pos, at.call(spot.call(what, i))]
		_craft_hold(c, {}, 0.05)
	var touch := func(what: String, i := 0) -> void:
		slide.call(what, i)
		off.call(0.25)
	var shown := func(what: String, i := 0) -> bool: return (spot.call(what, i)["pic"] as Node3D).visible
	# planks, by hand: pick the wood, put one in, take what comes out
	CraftBuild.give(c.here, W, 3)
	b._paint()
	off.call()
	touch.call("place", 4)
	res["pick_something_first"] = t.grid.max() == 0 and t.words.text == "Pick a block below first"
	touch.call("slot", 0)
	touch.call("place", 4)
	res["one_goes_in"] = t.grid == [0, 0, 0, 0, W, 0, 0, 0, 0] and bag[W] == 2 and shown.call("place", 4) and shown.call("out") and t.count.text == "4"
	touch.call("out")
	res["four_planks_come_out"] = bag[PL] == 4 and t.words.text == "+4 Planks" and bar == [W, PL, 0, 0, 0, 0, 0, 0, 0, 0]
	res["the_next_ones_in_already"] = t.grid[4] == W and bag[W] == 1
	touch.call("out")
	touch.call("out")
	res["until_its_used_up"] = bag[PL] == 12 and bag[W] == 0 and t.grid.max() == 0 and not shown.call("out") and not W in bar
	touch.call("out")
	res["nothing_out_of_nothing"] = bag[PL] == 12
	# a pickaxe, by hand: slide over the top row, then down the middle
	touch.call("slot", 1)
	res["planks_picked"] = int(c.here["held"]) == PL
	for i in [0, 1, 2]:
		slide.call("place", i)
	slide.call("place", 1)
	res["sliding_fills_and_never_empties"] = t.grid == [PL, PL, PL, 0, 0, 0, 0, 0, 0]
	slide.call("place", 4)
	slide.call("place", 7)
	off.call(0.5)
	res["it_shows_a_pickaxe"] = shown.call("out") and t.grid == grid_of.call("PPP/.P./.P.") and bag[PL] == 7 and t.count.text == ""
	touch.call("place", 7)
	res["touch_again_takes_it_back"] = t.grid[7] == 0 and bag[PL] == 8 and not shown.call("out")
	touch.call("out")
	res["says_when_its_nothing"] = bag[PICK] == 0 and t.words.text == "That doesn't make anything"
	touch.call("place", 7)
	touch.call("out")
	res["a_pickaxe_comes_out"] = bag[PICK] == 1 and bag[PL] == 7 and t.grid.max() == 0 and PICK in bar
	res["its_in_your_hand"] = int(c.here["held"]) == PICK and b.tool_node != null and b.tool_node.visible and not b.in_hand.visible and b.held_words.text == "In your hand: Pickaxe"
	# the recipes: they fill it in; what's missing is faint, and it's said
	touch.call("recipe", 1)
	res["a_recipe_fills_in"] = t.grid == grid_of.call("PPP/.P./.P.") and bag[PL] == 2
	touch.call("recipe", 0)
	res["another_one_gives_it_back_first"] = t.grid.max() == 0 and bag[PL] == 7 and t.ghost == [0, 0, 0, 0, W, 0, 0, 0, 0] and t.words.text == "You need 1 more: Wood"
	bag[PL] = 3
	touch.call("recipe", 1)
	res["says_whats_missing"] = t.words.text == "You need 2 more: Planks" and t.grid == grid_of.call("PPP/.../...") and t.ghost == grid_of.call(".../.P./.P.") and shown.call("place", 7) and not shown.call("out")
	res["the_missing_ones_are_faint"] = (spot.call("place", 7)["pic"] as MeshInstance3D).material_override == b.pic_faint and (spot.call("place", 0)["pic"] as MeshInstance3D).material_override == b.pic_mat
	# closing it gives everything back
	b.set_open(false)
	res["closing_gives_it_back"] = bag[PL] == 3 and t.grid.max() == 0 and t.ghost.max() == 0
	# a lot of random touching: nothing's lost, and nothing comes from nowhere
	clean.call()
	CraftBuild.give(c.here, W, 40)
	CraftBuild.give(c.here, PL, 11)
	CraftBuild.give(c.here, BlockWorld.DIRT, 5)
	var worth := func() -> int: return (int(bag[W]) + t.grid.count(W)) * 4 + int(bag[PL]) + t.grid.count(PL) + (int(bag[PICK]) + t.grid.count(PICK)) * 5
	var had: int = worth.call()
	var wrong := 0
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 13
	b.set_open(true)
	for n in range(3000):
		t.stroke = ""
		match rnd.randi() % 9:
			0, 1, 2, 3:
				t._place(rnd.randi() % 9)
			4, 5:
				t._make()
			6:
				t._recipe(rnd.randi() % 2)
			7:
				var k := rnd.randi() % 10
				if int(bar[k]) != 0:
					b.pick(int(bar[k]))
			8:
				if n % 7 == 0:
					b.set_open(false)
					wrong += int(t.grid.max() != 0)
					b.set_open(true)
		wrong += int(worth.call() != had or int(bag[BlockWorld.DIRT]) + t.grid.count(BlockWorld.DIRT) != 5 or bag.min() < 0)
		for id in range(1, BlockWorld.ALL_KINDS):
			wrong += int(bar.count(id) != int(int(bag[id]) > 0))
	b.set_open(false)
	res["random_touching"] = [t.made_n, wrong, int(bag[PL]), int(bag[PICK])]
	res["nothing_lost_or_from_nowhere"] = wrong == 0 and t.made_n > 20 and worth.call() == had
	# the pickaxe: stone in a quarter of the time, the rest in half; only the
	# hand it's in; a grip places nothing with it
	clean.call()
	b.fake_hands = []
	res["pickaxe_is_faster"] = is_equal_approx(CraftBuild.time_of(BlockWorld.STONE, PICK), float(CraftBuild.TIME[BlockWorld.STONE]) * 0.25) \
		and is_equal_approx(CraftBuild.time_of(BlockWorld.DIRT, PICK), float(CraftBuild.TIME[BlockWorld.DIRT]) * 0.5) and CraftBuild.time_of(PL) == float(CraftBuild.TIME[PL])
	P.rig_basis = Basis.IDENTITY
	P.head_basis_local = Basis.IDENTITY
	P.hands[1].local = Vector3(0.3, 1.7, -0.3)
	P.rig_pos = c._on_top(Vector3i(c.start.x - 6, 0, c.start.z + 5)) - P.head_local
	P.vel = Vector3.ZERO
	P.reset_hands()
	b.test_aim[1] = Vector3(0.15, -1.0, -0.5)
	_craft_hold(c, {}, 1.2)
	_craft_settle(c)
	var hit: Dictionary = b.hit[1]
	res["points_at_the_ground"] = not hit.is_empty()
	if hit.is_empty():
		return res
	var cell: Vector3i = hit["c"]
	var with := []
	for tool in [0, PICK]:
		clean.call()
		if tool != 0:
			CraftBuild.give(c.here, PICK)
			c.here["held"] = PICK
		c.change(cell, BlockWorld.AIR)
		c.change(cell, BlockWorld.STONE)
		_craft_hold(c, {}, 0.4)
		var n := 0
		while w.at(cell.x, cell.y, cell.z) == BlockWorld.STONE and n < 200:
			_craft_hold(c, {"1:trigger": 1.0}, DT)
			n += 1
		with.append(snappedf(n * DT, 0.01))
		_craft_hold(c, {}, 0.3)
	res["stone_by_hand_and_with_it_s"] = with
	res["stone_breaks_fast_with_it"] = with[0] > 0.9 and with[0] < 1.1 and with[1] > 0.2 and with[1] < 0.3
	res["you_keep_holding_it"] = int(c.here["held"]) == PICK and bag[BlockWorld.STONE] == 1 and b.tool_node.visible and b._tool(1) == PICK and b._tool(0) == 0
	var put := b.placed_n
	b.said_at = -99.0
	_craft_hold(c, {"1:grip": 1.0}, 0.1)
	_craft_hold(c, {}, 0.1)
	res["you_cant_place_a_pickaxe"] = b.placed_n == put and m.ui.toast_text == "Y: pick a block" and bag[PICK] == 1
	# planks in the world: they're placed, solid, look like planks, and come back
	clean.call()
	CraftBuild.give(c.here, PL, 2)
	c.here["held"] = PL
	_craft_hold(c, {}, 0.3)
	hit = b.hit[1]
	var into: Vector3i = (hit["c"] as Vector3i) + (hit["n"] as Vector3i) if not hit.is_empty() else Vector3i.ZERO
	_craft_hold(c, {"1:grip": 1.0}, 0.1)
	_craft_hold(c, {}, 0.1)
	var mid := w.middle(into)
	res["planks_are_placed"] = w.at(into.x, into.y, into.z) == PL and bag[PL] == 1 and m.level.phys.sdf(mid.x, mid.y, mid.z, PackedInt32Array([c.col])) < -0.2
	_craft_settle(c)
	var pics := {}
	for q in (BlockWorld.mesh(w.with_border(BlockWorld.key_of(into)))["cols"] as PackedColorArray):
		pics[roundi(q.b * 8.0)] = true
	res["they_look_like_planks"] = pics.has(BlockWorld.PIC_PLANKS) and not pics.has(BlockWorld.PIC_MISSING) and BlockWorld.pic_of(PL, 2) == BlockWorld.PIC_PLANKS and BlockWorld.pic_of(9, 2) == BlockWorld.PIC_MISSING \
		and BlockWorld.name_of(PL) == "Planks" and BlockWorld.name_of(PICK) == "Pickaxe" and BlockWorld.sound_of(PL) == "wood"
	_craft_hold(c, {"1:trigger": 1.0}, float(CraftBuild.TIME[PL]) + 0.05)
	_craft_hold(c, {}, 0.1)
	res["and_come_back"] = w.at(into.x, into.y, into.z) == BlockWorld.AIR and bag[PL] == 2
	# in a room: planks go through, a pickaxe never is a block
	res["in_a_room"] = ShroomCraft._cell([3, 20, 4, PL]) == Vector3i(3, 20, 4) and ShroomCraft._cell([3, 20, 4, PICK]) == null
	clean.call()
	b.test_aim[1] = Vector3.ZERO
	return res


## (build 96) Breaking, placing and the inventory (you're in ShroomCraft).
func _craft_build_check(c: ShroomCraft) -> Dictionary:
	var res := {}
	var w := c.world
	var b := c.build
	var ph: Phys = m.level.phys
	var lst := PackedInt32Array([c.col])
	var bag: Array = c.here["bag"]
	var stand := func(col: Vector3i) -> void:
		P.rig_basis = Basis.IDENTITY
		P.yaw = 0.0
		P.head_basis_local = Basis.IDENTITY
		P.hands[0].local = Vector3(-0.3, 1.35, -0.3)
		# (the right one's up, pointing)
		P.hands[1].local = Vector3(0.3, 1.7, -0.3)
		P.rig_pos = c._on_top(Vector3i(col.x, 0, col.z)) - P.head_local
		P.vel = Vector3.ZERO
		P.reset_hands()
	c.leave()
	m.test_place.press("craft")
	w = c.world
	stand.call(c.start)
	_craft_hold(c, {}, 1.5)
	_craft_settle(c)
	var bar: Array = c.here["bar"]
	res["empty_at_first"] = bag.max() == 0 and bar == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] and int(c.here["held"]) == 0 and b.in_hand == null
	# nothing to place yet: it says so
	b.test_aim[1] = Vector3(0.15, -1.0, -0.5)
	_craft_hold(c, {"1:grip": 1.0}, 0.1)
	res["nothing_to_place_yet"] = m.ui.toast_text == "Break a block first" and b.placed_n == 0
	_craft_hold(c, {}, 0.6)
	# the block the right hand points at, with a line round it
	var got: Dictionary = b.hit[1]
	res["points_at_a_block"] = not got.is_empty() and w.at(got["c"].x, got["c"].y, got["c"].z) == BlockWorld.GRASS and got["n"] == Vector3i.UP
	if not res["points_at_a_block"]:
		return res
	var cell: Vector3i = got["c"]
	res["line_round_it"] = b.over[1].visible and b.over[1].global_position.distance_to(w.middle(cell)) < 0.001
	# hold the trigger: it cracks, then it's gone, and it's yours
	_craft_hold(c, {"1:trigger": 1.0}, float(CraftBuild.TIME[1]) - 0.1)
	res["cracks_first"] = w.at(cell.x, cell.y, cell.z) == BlockWorld.GRASS and float(b.over_mat[1].get_shader_parameter("broken")) > 0.6
	_craft_hold(c, {"1:trigger": 1.0}, 0.14)
	_craft_hold(c, {}, 0.05)
	var mid := w.middle(cell)
	res["it_breaks"] = w.at(cell.x, cell.y, cell.z) == BlockWorld.AIR and ph.sdf(mid.x, mid.y, mid.z, lst) > 0.2 and b.broken_n == 1
	res["its_yours"] = bag[1] == 1 and bag.max() == 1 and bar == [1, 0, 0, 0, 0, 0, 0, 0, 0, 0] and int(c.here["held"]) == BlockWorld.GRASS and b.in_hand.visible
	res["dirt_under_it"] = w.at(cell.x, cell.y - 1, cell.z) == BlockWorld.DIRT
	res["you_see_the_hole"] = _craft_looks_right(c, [BlockWorld.key_of(cell)])
	# grip: it goes back where you point (into the hole)
	_craft_hold(c, {}, 0.3)
	var into: Vector3i = (b.hit[1]["c"] as Vector3i) + (b.hit[1]["n"] as Vector3i) if not (b.hit[1] as Dictionary).is_empty() else Vector3i.ZERO
	_craft_hold(c, {"1:grip": 1.0}, 0.4)
	res["you_place_it"] = b.placed_n == 1 and w.at(into.x, into.y, into.z) == BlockWorld.GRASS and bag.max() == 0 and bar.max() == 0 and not b.in_hand.visible
	var im := w.middle(into)
	res["its_solid"] = ph.sdf(im.x, im.y, im.z, lst) < -0.2
	res["you_see_it"] = _craft_looks_right(c, [BlockWorld.key_of(into)])
	_craft_hold(c, {}, 0.1)
	# one squeeze, one block; none left: it says so
	b.said_at = -99.0
	_craft_hold(c, {"1:grip": 1.0}, 0.1)
	res["only_what_you_have"] = b.placed_n == 1 and m.ui.toast_text == "Break a block first"
	_craft_hold(c, {}, 0.1)
	# never where your head is, or the EXIT sign
	CraftBuild.give(c.here, 3, 9)
	c.here["held"] = 3
	var hb := w.block_of(P.head)
	res["not_in_your_head"] = b.somebody_in(hb) and not b.somebody_in(hb + Vector3i(0, 4, 0))
	res["not_in_the_exit"] = c.sign_at(w.block_of(c.sign.global_position + Vector3(0, 0.2, 0)))
	# stone takes longer than dirt; the very bottom doesn't break
	res["stone_takes_longer"] = float(CraftBuild.TIME[3]) > float(CraftBuild.TIME[2]) * 1.5
	res["the_bottom_stays"] = not c.change(Vector3i(cell.x, 0, cell.z), BlockWorld.AIR) and not c.change(Vector3i(cell.x, BlockWorld.HIGHEST + 1, cell.z), BlockWorld.STONE) \
		and c.change(Vector3i(cell.x, BlockWorld.HIGHEST, cell.z), BlockWorld.STONE) and c.change(Vector3i(cell.x, BlockWorld.HIGHEST, cell.z), BlockWorld.AIR)
	# Y: the inventory: ten slots; what you have and how many, in the order you
	# got it, and nothing at all in the others (9 stones in the first one by now)
	CraftBuild.give(c.here, 3, 121)
	CraftBuild.give(c.here, 1, 24)
	CraftBuild.give(c.here, 4, 1)
	res["closed_at_first"] = not b.open
	_craft_hold(c, {"0:by_button": true}, 0.1)
	_craft_hold(c, {}, 0.1)
	res["y_opens_the_inventory"] = b.open and b.panel.visible and m.ui.hide_watch
	var words := b.panel.find_children("*", "Label3D", true, false).map(func(l) -> String: return l.text)
	res["inventory_says"] = words
	var icons := func() -> Array: return b.slots.map(func(s: Dictionary) -> int: return int(s["kind"]) if (s["pic"] as Node3D).visible else 0)
	var numbers := func() -> Array: return b.slots.map(func(s: Dictionary) -> String: return (s["count"] as Label3D).text)
	res["ten_slots"] = b.slots.size() == 10
	res["shows_what_you_have"] = "INVENTORY" in words and "In your hand: Stone" in words and icons.call() == [3, 1, 4, 0, 0, 0, 0, 0, 0, 0] \
		and numbers.call() == ["130", "24", "1", "", "", "", "", "", "", ""]
	# all of it on the panel, every slot in its own place
	var fits := true
	for i in range(10):
		var p: Vector3 = b.slots[i]["at"]
		fits = fits and absf(p.x) + CraftBuild.SLOT * 0.5 < CraftBuild.PANEL_SIZE.x * 0.5 and absf(p.y) + CraftBuild.SLOT * 0.5 < CraftBuild.PANEL_SIZE.y * 0.5
		for j in range(i):
			var q: Vector3 = b.slots[j]["at"]
			fits = fits and maxf(absf(p.x - q.x), absf(p.y - q.y)) > CraftBuild.SLOT
	res["slots_fit"] = fits
	# touch one with your right hand: that's what you place now
	var at_slot := func(k: int) -> Vector3: return b.panel.global_transform * ((b.slots[k]["at"] as Vector3) + Vector3(0, 0, 0.03))
	b.fake_hands = [P.hands[0].pos, at_slot.call(0) + Vector3(0, 0.5, 0)]
	_craft_hold(c, {}, 0.1)
	b.fake_hands = [P.hands[0].pos, at_slot.call(1)]
	_craft_hold(c, {}, 0.05)
	res["touch_picks_grass"] = int(c.here["held"]) == 1
	b.fake_hands = [P.hands[0].pos, at_slot.call(7)]
	_craft_hold(c, {}, 0.05)
	res["an_empty_slot_is_nothing"] = int(c.here["held"]) == 1
	b.fake_hands = [P.hands[0].pos, at_slot.call(2)]
	_craft_hold(c, {}, 0.05)
	res["touch_picks_wood"] = int(c.here["held"]) == 4 and b.in_hand.visible
	# your last one: at 0 its slot is empty; the next new kind goes in there
	CraftBuild.take(c.here, 4)
	b._paint()
	res["empty_at_0"] = icons.call() == [3, 1, 0, 0, 0, 0, 0, 0, 0, 0] and numbers.call()[2] == ""
	CraftBuild.give(c.here, 5)
	b._paint()
	res["first_free_slot"] = icons.call() == [3, 1, 5, 0, 0, 0, 0, 0, 0, 0] and numbers.call()[2] == "1"
	CraftBuild.take(c.here, 5)
	b.pick(3)
	# (at the inventory your trigger breaks nothing)
	var n0 := b.broken_n
	_craft_hold(c, {"1:trigger": 1.0}, 1.2)
	res["no_breaking_at_the_inventory"] = b.broken_n == n0
	b.fake_hands = []
	_craft_hold(c, {}, 0.1)
	# Y with A or B is another menu; Y closes it; another menu closes it too
	_craft_hold(c, {"0:by_button": true, "1:ax_button": true}, 0.1)
	_craft_hold(c, {}, 0.1)
	res["not_with_other_buttons"] = b.open
	_craft_hold(c, {"0:by_button": true}, 0.1)
	_craft_hold(c, {}, 0.1)
	res["y_closes_it"] = not b.open and not b.panel.visible and not m.ui.hide_watch
	b.set_open(true)
	m.console.set_open(true)
	res["one_menu_at_a_time"] = m.console.open and not b.open
	m.console.set_open(false)
	# FLY's trigger: it's for blocks while you point at one, for flying when not
	b.test_aim[1] = Vector3(0, -1, -0.4)
	_craft_hold(c, {}, 0.3)
	_craft_hold(c, {"1:trigger": 1.0}, 0.06)
	var on_block := c.uses(1, "trigger")
	_craft_hold(c, {}, 0.06)
	b.test_aim[1] = Vector3(0, 1, 0)
	_craft_hold(c, {"1:trigger": 1.0}, 0.06)
	res["fly_when_you_point_at_the_sky"] = on_block and not c.uses(1, "trigger")
	_craft_hold(c, {}, 0.06)
	# the block you stand on breaks: down you go
	b.test_aim[1] = Vector3.ZERO
	stand.call(c.start + Vector3i(3, 0, 0))
	_craft_hold(c, {}, 0.8)
	var under := w.block_of(P.head)
	under.y = w.top_at(under.x, under.z)
	var y0 := P.head.y
	for k in range(3):
		c.change(under - Vector3i(0, k, 0), BlockWorld.AIR)
	P.hands[0].local = Vector3(-0.1, 1.9, -0.1)
	P.hands[1].local = Vector3(0.1, 1.9, -0.1)
	_craft_hold(c, {}, 1.2)
	res["you_fall_in"] = snappedf(y0 - P.head.y, 0.1)
	res["down_you_go"] = y0 - P.head.y > 1.5 and ph.sdf(P.head.x, P.head.y, P.head.z, lst) > VRPlayer.HEAD_R - 0.03
	# deep down in a shaft there's no room for the EXIT sign: it isn't put in the
	# rock; with a bit of room it comes
	var pit := c.start + Vector3i(-4, 0, 3)
	pit.y = w.top_at(pit.x, pit.z)
	for y in range(1, pit.y + 1):
		c.change(Vector3i(pit.x, y, pit.z), BlockWorld.AIR)
	var in_rock := func() -> bool:
		var s := w.block_of(c.sign.global_position + Vector3(0, 0.1, 0))
		return w.at(s.x, s.y, s.z) != BlockWorld.AIR or w.at(s.x, s.y + 1, s.z) != BlockWorld.AIR
	P.rig_pos = w.middle(Vector3i(pit.x, 1, pit.z)) - P.head_local
	P.vel = Vector3.ZERO
	P.reset_hands()
	c.sign.global_position += Vector3(30, 0, 0)
	c.sign_next = 0.0
	_craft_hold(c, {}, 1.3)
	res["exit_not_in_the_rock"] = c.sign.global_position.distance_to(P.head) > 20.0
	for x in range(-4, 5):
		for y in range(1, 4):
			for z in range(-4, 5):
				c.change(Vector3i(pit.x + x, y, pit.z + z), BlockWorld.AIR)
	_craft_hold(c, {}, 1.3)
	res["exit_comes_with_some_room"] = c.sign.global_position.distance_to(P.head) < 6.0 and not in_rock.call()
	# lots at once, all over, at the pieces' edges too: what you see is right
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 11
	for i in range(260):
		var q := c.start + Vector3i(rnd.randi_range(-14, 14), 0, rnd.randi_range(-14, 14))
		q.y = maxi(1, w.top_at(q.x, q.z) + rnd.randi_range(-3, 1))
		c.change(q, 0 if rnd.randf() < 0.55 else rnd.randi_range(1, 3))
	var near := []
	for z in range(-1, 2):
		for x in range(-1, 2):
			near.append(BlockWorld.key_of(c.start) + Vector2i(x, z))
	var changes := 0
	for k in w.edits:
		changes += (w.edits[k] as Dictionary).size()
	res["changes"] = changes
	res["lots_at_once_look_right"] = changes > 100 and _craft_looks_right(c, near)
	# sent to someone and back: the same
	var raw := ShroomCraft.pack(w.edits)
	var again := CraftBuild.fresh(w.seed_num)
	c._take_all(again, raw)
	var same := raw.size() == changes * 10
	for k in w.edits:
		same = same and ((w.edits[k] as Dictionary).is_empty() or again["edits"].get(k, {}) == w.edits[k])
	res["everyone_gets_them_all"] = same
	# far away and back, and out through EXIT and in again: all still there
	var keep_edits := raw
	var keep_seed := w.seed_num
	stand.call(c.start + Vector3i(260, 0, 40))
	_craft_hold(c, {}, 0.1)
	_craft_settle(c)
	var gone_far := not w.chunks.has(BlockWorld.key_of(c.start))
	stand.call(c.start)
	_craft_hold(c, {}, 0.1)
	_craft_settle(c)
	res["there_when_you_come_back"] = gone_far and _craft_looks_right(c, near) and ShroomCraft.pack(w.edits) == keep_edits
	c.leave()
	res["gone_from_your_hands"] = not b.in_hand.is_visible_in_tree() or not b.in_hand.visible
	m.test_place.leave()
	c.update(DT, now)
	m.test_place.enter()
	m.test_place.press("craft")
	_craft_settle(c)
	res["the_same_world_next_time"] = c.world.seed_num == keep_seed and ShroomCraft.pack(c.world.edits) == keep_edits and c.here["bag"].slice(0, 6) == [0, 24, 0, 130, 0, 0] and c.here["bar"][0] == 3 \
		and _craft_looks_right(c, near)
	# with a computer's keys: click breaks, right click places
	res.merge(_craft_desk_check(c))
	stand.call(c.start)
	_craft_hold(c, {}, 0.2)
	b.fake = CraftBuild.keys(false, false, false)
	return res


func _craft_desk_check(c: ShroomCraft) -> Dictionary:
	var res := {}
	var b := c.build
	var keep: String = m.mode
	m.mode = "desktop"
	P.desk_body = c._on_top(c.start) - Vector3(0, VRPlayer.DESK_EYE, 0)
	P.vel = Vector3.ZERO
	var run := func(left: bool, right: bool, y: bool, seconds: float) -> void:
		b.fake = CraftBuild.keys(left, right, y)
		for i in range(maxi(1, int(round(seconds / DT)))):
			P.update_desktop(DT, now, {"fwd": 0.0, "strafe": 0.0, "jump": false, "sprint": false, "reach": left, "yaw": 0.4, "pitch": -0.9, "down": false})
			c.update(DT, now)
			now += DT
	run.call(false, false, false, 1.0)
	var got: Dictionary = b.hit[1]
	res["desk_points_at"] = not got.is_empty()
	if got.is_empty():
		m.mode = keep
		return res
	var cell: Vector3i = got["c"]
	var n0 := b.broken_n
	run.call(true, false, false, 1.1)
	run.call(false, false, false, 0.2)
	res["click_breaks"] = b.broken_n > n0 and c.world.at(cell.x, cell.y, cell.z) == BlockWorld.AIR
	c.here["held"] = 3
	CraftBuild.give(c.here, 3, 5 - int(c.here["bag"][3]))
	var p0 := b.placed_n
	run.call(false, true, false, 0.2)
	res["right_click_places"] = b.placed_n == p0 + 1 and int(c.here["bag"][3]) == 4
	run.call(false, false, true, 0.1)
	run.call(false, false, false, 0.1)
	res["y_key_opens"] = b.open
	# (V1.3) look at a spot on the panel, and click it: it stays where it is
	c.here["bag"].fill(0)
	c.here["bar"].fill(0)
	CraftBuild.give(c.here, BlockWorld.DIRT, 2)
	CraftBuild.give(c.here, BlockWorld.WOOD, 2)
	c.here["held"] = BlockWorld.DIRT
	b._paint()
	P.desk_panel = true # (the game sets this every frame, for any open panel)
	var look := {"yaw": 0.4, "pitch": -0.9}
	var see := func(click: bool, seconds: float) -> void:
		b.fake = CraftBuild.keys(click, false, false)
		for i in range(maxi(1, int(round(seconds / DT)))):
			P.update_desktop(DT, now, {"fwd": 0.0, "strafe": 0.0, "jump": false, "sprint": false, "reach": click, "yaw": look["yaw"], "pitch": look["pitch"], "down": false})
			c.update(DT, now)
			now += DT
	var click_on := func(s: Dictionary) -> void:
		for n in range(3):
			var d: Vector3 = (b.panel.global_transform * (s["at"] as Vector3) - P.head).normalized()
			look["yaw"] = atan2(-d.x, -d.z)
			look["pitch"] = asin(d.y)
			see.call(false, 0.05)
		see.call(true, 0.1)
		see.call(false, 0.25)
	var find := func(what: String, i: int) -> Dictionary: return b.table.spots.filter(func(s: Dictionary) -> bool: return s["what"] == what and s["i"] == i)[0]
	var n1 := b.broken_n
	click_on.call(b.slots[1])
	res["click_picks_a_slot"] = int(c.here["held"]) == BlockWorld.WOOD
	click_on.call(find.call("place", 0))
	res["click_puts_it_in"] = b.table.grid == [BlockWorld.WOOD, 0, 0, 0, 0, 0, 0, 0, 0]
	click_on.call(find.call("out", 0))
	click_on.call(find.call("recipe", 1))
	res["click_makes_planks"] = int(c.here["bag"][BlockWorld.PLANKS]) + b.table.grid.count(BlockWorld.PLANKS) == 4 and b.table.words.text == "You need 1 more: Planks"
	res["no_block_broke_meanwhile"] = b.broken_n == n1
	# (look far away: it comes along)
	look["yaw"] = 2.6
	look["pitch"] = 0.3
	see.call(false, 0.1)
	var mid_at: Vector3 = b.panel.global_transform * CraftBuild.PANEL_MID - P.head
	P.desk_panel = false
	res["it_comes_along"] = mid_at.normalized().dot(P.head_basis * Vector3(0, 0, -1)) > 0.75
	run.call(false, false, true, 0.1)
	run.call(false, false, false, 0.1)
	res["y_key_closes"] = not b.open and P.desk_panel_at == null
	m.mode = keep
	return res


## (build 95) ShroomCraft live, between two copies over a local message board:
## Pickles (the joiner) goes in and vanishes for the host (the owner), then the
## host goes in too: the same world, the same time of day, and they see each
## other there.
##   live.sh mp16, with --ownerfile=PATH
## (build 96) ...and they build there together: what one breaks or places, the
## other sees; the host keeps it all while it's outside, says no to whoever
## came second or reaches too far; and it's all there for who comes back in.
func _mp16_cells(c: ShroomCraft) -> Array:
	# (the same for both: from the world as it was made)
	var out := []
	for q in [[2, -2], [-2, -2], [2, 2], [-2, 1], [1, -3], [-3, -1]]:
		var x: int = c.start.x + int(q[0])
		var z: int = c.start.z + int(q[1])
		out.append(Vector3i(x, BlockWorld.height(c.world.ns, x, z), z))
	return out


func _mp16_place(c: ShroomCraft, on: Vector3i, kind: int) -> void:
	CraftBuild.give(c.here, kind, 3 - int(c.here["bag"][kind]))
	c.here["held"] = kind
	c.build.hit[1] = {"c": on, "n": Vector3i.UP, "d": 1.0}
	c.build._place(1, now)


func _mp16_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var c: ShroomCraft = m.shroomcraft
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	_mp3_owner_setup(m.identity.id)
	P.owned.append("owner_badge")
	m.roles.load_saved()
	res["i_am_owner"] = m.roles.is_owner
	var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.WRITE)
	f.store_string(m.identity.id)
	f.close()
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["someone_joined"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 2)
	if not res["someone_joined"]:
		return res
	var s: int = net.players.keys().filter(func(k) -> bool: return k != 0)[0]
	var them := func() -> Vector3: return net.players.get(s, {}).get("pose", {}).get("h", Vector3.ZERO)
	res["they_vanish_in_there"] = _mp2_run(40.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and not av.visible and bool(net.players[s].get("vents", false)) and ShroomCraft.holds(them.call()))
	# (build 96) they broke one while we're still outside: we keep it for them
	var st := func() -> Dictionary: return c.store(c.which())
	res["kept_while_im_outside"] = _mp2_run(15.0, func() -> bool:
		return st.call()["edits"].values().any(func(e: Dictionary) -> bool: return not e.is_empty()))
	_mp2_run(1.0)
	m.test_place.enter()
	m.test_place.press("craft")
	res["im_in"] = c.inside
	var cells := _mp16_cells(c)
	_mp2_run(0.5)
	res["i_see_their_hole"] = c.world.at(cells[0].x, cells[0].y, cells[0].z) == BlockWorld.AIR
	res["i_see_them_in_there"] = _mp2_run(10.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(s)
		return av != null and av.visible and av.sph_pos[0].distance_to(P.head) < 4.0)
	res["seed"] = c.world.seed_num if c.world else -1
	res["time_is_right"] = absf(c.time - fposmod(m.identity.now_unix() / ShroomCraft.DAY_LEN, 1.0)) < 0.002
	# we place a stone and break a block; they see it, then try things
	_mp16_place(c, cells[1], BlockWorld.STONE)
	c.build._break(cells[2], 1)
	var up: Vector3i = cells[1] + Vector3i.UP
	res["my_stone"] = c.world.at(up.x, up.y, up.z) == BlockWorld.STONE and int(c.here["bag"][3]) == 2
	# (V1.4) our flashlight's on, and there's a stone in our hand
	c.light.on = true
	res["i_see_their_planks"] = _mp2_run(20.0, func() -> bool: return c.world.at(cells[3].x, cells[3].y + 1, cells[3].z) == BlockWorld.PLANKS)
	# (V1.4) their pickaxe, their flashlight, and what they dig, here too; and the
	# block of a friend who has no rank (who may only see GUS)
	var who := c.share.who
	res["i_see_their_pickaxe"] = _mp2_run(20.0, func() -> bool: return who.has(s) and int(who[s]["k"]) == BlockWorld.PICKAXE and who[s]["item"] != null and (who[s]["item"] as Node3D).is_visible_in_tree())
	res["i_see_their_light"] = _mp2_run(5.0, func() -> bool: return c.light.lamps.has(s) and c.light.shining >= 2)
	res["i_see_them_dig"] = _mp2_run(15.0, func() -> bool: return who.has(s) and who[s]["over"] != null and (who[s]["over"] as Node3D).visible \
		and float(((who[s]["over"] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("broken")) > 0.05)
	# (in a room of two there's no such friend: an older build with this one)
	if _mp2_run(8.0, func() -> bool: return net.players.size() >= 3):
		res["i_see_the_friends_leaves"] = _mp2_run(50.0, func() -> bool: return c.world.at(cells[5].x, cells[5].y + 1, cells[5].z) == BlockWorld.LEAVES)
	_mp2_run(4.0)
	res["my_stone_stays"] = c.world.at(up.x, up.y, up.z) == BlockWorld.STONE
	var far_x: int = cells[4].x + 60
	var far_one := Vector3i(far_x, BlockWorld.height(c.world.ns, far_x, cells[4].z), cells[4].z)
	res["not_from_far_away"] = not (st.call()["edits"].get(BlockWorld.key_of(far_one), {}) as Dictionary).has(far_one)
	_mp2_run(6.0)
	c.leave()
	res["back_in_test"] = m.test_place.inside
	m.test_place.leave()
	_mp2_run(4.0)
	net.leave("")
	_mp2_run(1.0)
	P.owned.remove_at(P.owned.find("owner_badge"))
	Roles.test_owner_id = ""
	return res


## (V1.4) The third one in there: no rank, but they may see GUS. Everything the
## two others do reaches them (through the host), and their block everyone.
func _mp16_friend() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var c: ShroomCraft = m.shroomcraft
	_mp2_setup("FRIENDY", Vector3(-3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.READ)
		if f:
			box["owner"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box.get("owner", ""))))
	_mp3_owner_setup(str(box.get("owner", "")))
	m.profile.set_value("roles", "pass", "")
	m.roles.load_saved()
	m.roles.gus = true
	res["no_rank"] = not m.vents.mod_ok() and not m.vents.pickles_ok() and not m.vents.spirit_ok() and m.vents.may_enter()
	res["sees_room_with_two"] = _mp2_run(60.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room" and int(e[1]["n"]) >= 2:
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(2.0)
	m.roles.gus = true
	m.test_place.enter()
	m.test_place.press("craft")
	res["im_in"] = c.inside
	res["have_them_all"] = _mp2_run(15.0, func() -> bool: return c.have_all)
	res["i_see_the_hosts_light"] = _mp2_run(50.0, func() -> bool: return c.light.lamps.has(0) and int(c.share.who[0]["k"]) == BlockWorld.STONE)
	res["i_see_the_others_pickaxe"] = _mp2_run(50.0, func() -> bool: return c.share.who.keys().any(func(s: int) -> bool: return s != 0 and int(c.share.who[s]["k"]) == BlockWorld.PICKAXE \
		and c.share.who[s]["item"] != null and (c.share.who[s]["item"] as Node3D).is_visible_in_tree() and c.light.lamps.has(s)))
	var cells := _mp16_cells(c)
	res["i_see_their_planks"] = _mp2_run(20.0, func() -> bool: return c.world.at(cells[3].x, cells[3].y + 1, cells[3].z) == BlockWorld.PLANKS)
	_mp16_place(c, cells[5], BlockWorld.LEAVES)
	_mp2_run(5.0)
	res["my_leaves_stay"] = c.world.at(cells[5].x, cells[5].y + 1, cells[5].z) == BlockWorld.LEAVES and int(c.here["bag"][BlockWorld.LEAVES]) == 2
	c.leave()
	m.test_place.leave()
	_mp2_run(1.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


func _mp16_join() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var v: Vents = m.vents
	var c: ShroomCraft = m.shroomcraft
	_mp2_setup("PICKLES", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["got_owner_id"] = _mp2_run(40.0, func() -> bool:
		var f := FileAccess.open(_mp_arg("--ownerfile="), FileAccess.READ)
		if f:
			box["owner"] = f.get_as_text().strip_edges()
		return Identity.is_id(str(box.get("owner", ""))))
	_mp3_owner_setup(str(box.get("owner", "")))
	m.profile.set_value("roles", "pass", "")
	m.roles.load_saved()
	v.pickles_pf = "TESTPICKLES".sha256_text()
	m.playfab.playfab_id = "TESTPICKLES"
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(3.0)
	v.enter()
	v.go_test()
	res["in_test"] = m.test_place.inside
	_mp2_run(2.0)
	m.test_place.press("craft")
	res["im_in"] = c.inside
	res["seed"] = c.world.seed_num if c.world else -1
	res["time_is_right"] = absf(c.time - fposmod(m.identity.now_unix() / ShroomCraft.DAY_LEN, 1.0)) < 0.002
	# (build 96) we break a block while the host's still outside
	var cells := _mp16_cells(c)
	_mp2_run(1.5)
	res["have_them_all"] = c.have_all
	c.build._break(cells[0], 1)
	res["i_broke_one"] = c.world.at(cells[0].x, cells[0].y, cells[0].z) == BlockWorld.AIR and int(c.here["bag"][1]) == 1
	res["the_host_comes_in"] = _mp2_run(30.0, func() -> bool:
		return net.avatars.has(0) and net.avatars[0].visible and net.avatars[0].sph_pos[0].distance_to(P.head) < 4.0)
	res["we_stand_on_the_same_ground"] = absf(net.avatars[0].sph_pos[0].y - P.head.y) < 0.5 if net.avatars.has(0) else false
	# their stone, and the block they broke
	var up: Vector3i = cells[1] + Vector3i.UP
	res["i_see_their_stone"] = _mp2_run(20.0, func() -> bool: return c.world.at(up.x, up.y, up.z) == BlockWorld.STONE)
	res["i_see_their_hole"] = _mp2_run(5.0, func() -> bool: return c.world.at(cells[2].x, cells[2].y, cells[2].z) == BlockWorld.AIR)
	# (V1.4) the stone in their hand, and their flashlight
	res["i_see_their_light_and_stone"] = _mp2_run(15.0, func() -> bool: return c.light.lamps.has(0) and int(c.share.who[0]["k"]) == BlockWorld.STONE and (c.share.who[0]["item"] as Node3D).is_visible_in_tree())
	# (as if we hadn't seen their stone yet: they were quicker, we keep our dirt)
	c.change(up, BlockWorld.AIR)
	_mp16_place(c, cells[1], BlockWorld.DIRT)
	var tried := c.world.at(up.x, up.y, up.z) == BlockWorld.DIRT and int(c.here["bag"][2]) == 2
	res["who_came_first_stays"] = tried and _mp2_run(8.0, func() -> bool:
		return c.world.at(up.x, up.y, up.z) == BlockWorld.STONE and int(c.here["bag"][2]) == 3)
	# one far away from us isn't taken
	var x: int = cells[4].x + 60
	net.send_event_host({"t": "cb", "e": [x, BlockWorld.height(c.world.ns, x, cells[4].z), cells[4].z, 0], "w": 1})
	_mp2_run(0.5)
	# and one they see
	# (V1.3) planks, made out of a tree block in here
	CraftBuild.give(c.here, BlockWorld.WOOD)
	c.build.table._recipe(0)
	res["i_made_planks"] = c.build.table._make() and int(c.here["bag"][BlockWorld.PLANKS]) == 4
	_mp16_place(c, cells[3], BlockWorld.PLANKS)
	_mp2_run(1.0)
	# (V1.4) a pickaxe and a flashlight: dig a bit with them (right in front of us)
	CraftBuild.give(c.here, BlockWorld.PICKAXE)
	c.here["held"] = BlockWorld.PICKAXE
	c.light.on = true
	P.hands[1].local = Vector3(0.1, 1.5, -0.3)
	c.build.test_aim[1] = Vector3(0.0, -1.0, -0.35)
	for i in range(4):
		c.build.fake = {"1:trigger": 0.0}
		_mp2_run(0.4)
		c.build.fake = {"1:trigger": 1.0}
		_mp2_run(0.9)
	c.build.fake = {}
	c.build.test_aim[1] = Vector3.ZERO
	res["i_dug_something"] = c.build.broken_n >= 2
	# (in a room of two there's no such friend: an older build with this one)
	if _mp2_run(8.0, func() -> bool: return net.players.size() >= 3):
		res["i_see_the_friends_leaves"] = _mp2_run(50.0, func() -> bool: return c.world.at(cells[5].x, cells[5].y + 1, cells[5].z) == BlockWorld.LEAVES)
	_mp2_run(1.0)
	# out and in again: it's all there
	c.leave()
	m.test_place.leave()
	c.update(DT, now)
	_mp2_run(0.5)
	v.enter()
	v.go_test()
	m.test_place.press("craft")
	res["all_there_again"] = _mp2_run(6.0, func() -> bool:
		return c.have_all and c.world.at(up.x, up.y, up.z) == BlockWorld.STONE and c.world.at(cells[2].x, cells[2].y, cells[2].z) == BlockWorld.AIR \
			and c.world.at(cells[0].x, cells[0].y, cells[0].z) == BlockWorld.AIR and c.world.at(cells[3].x, cells[3].y + 1, cells[3].z) == BlockWorld.PLANKS)
	_mp2_run(0.5)
	res["and_you_see_it"] = _craft_looks_right(c, [BlockWorld.key_of(up), BlockWorld.key_of(cells[2])])
	res["the_host_goes_again"] = _mp2_run(30.0, func() -> bool:
		return net.avatars.has(0) and net.avatars[0].sph_pos[0].distance_to(P.head) > 100.0)
	c.leave()
	m.test_place.leave()
	_mp2_run(3.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


## The OG BADGE stand behind the spawn: there any time on Dec 11th, its
## countdown, FREE (into the wardrobe, saved, everyone sees it), gone for good
## at Dec 14th 12:00 PM, and a clock set wrong can't take it away for good.
func _og_check() -> Dictionary:
	var res := {}
	var o: OGStand = m.og_stand
	var w: Wardrobe = m.wardrobe
	var ph: Phys = m.level.phys
	var far := Vector3(0, -100, 0)
	var keep_owned := P.owned.duplicate()
	var keep_face := P.face_badge
	var keep_path: String = m.profile_path
	var keep_known: bool = m.identity.time_known
	m.profile_path = "user://selftest_profile.cfg"
	if m.profile.has_section("og"):
		m.profile.erase_section("og")
	# (and what the stand loaded at the start: this computer's own save may
	# already say it's gone, now that it's past the 14th)
	var keep_gone: bool = o.gone
	o.gone = false
	var at := func(y: int, mo: int, d: int, hr: int, mi: int, sec: int) -> float:
		return float(Time.get_unix_time_from_datetime_dict({"year": y, "month": mo, "day": d, "hour": hr, "minute": mi, "second": sec}))
	var texts := [OGStand.leaves_text(at.call(2026, 12, 11, 15, 0, 0)), OGStand.leaves_text(at.call(2026, 12, 12, 9, 0, 0)),
		OGStand.leaves_text(at.call(2026, 12, 13, 23, 59, 0)), OGStand.leaves_text(at.call(2026, 12, 14, 9, 30, 0)),
		OGStand.leaves_text(at.call(2026, 12, 14, 11, 59, 30)), OGStand.leaves_text(at.call(2026, 12, 14, 12, 0, 0))]
	res["countdown"] = texts == ["Leaves in 3 days (14th)", "Leaves in 2 days (14th)", "Leaves in 1 day (14th)",
		"Leaves in 2h 30m (12:00 PM)", "Leaves in 1m (12:00 PM)", ""]
	if not res["countdown"]:
		res["texts"] = texts
	var check := func(t: float) -> void:
		o.fake_now = t
		o._check()
		o._text()
	# (the internet's time is known)
	m.identity.time_known = true
	# not there yet on the 10th; there any time on the 11th
	check.call(at.call(2026, 12, 10, 23, 59, 0))
	res["not_before_the_11th"] = not o.shown and o.root == null and not o.gone
	check.call(at.call(2026, 12, 11, 0, 0, 0))
	res["there_from_the_11th"] = o.shown and o.root != null
	check.call(at.call(2026, 12, 11, 15, 0, 0))
	var sp: Vector3 = m.level.spawn
	var pos := o.root.global_position
	res["behind_the_spawn"] = absf(pos.x - sp.x) < 0.01 and absf(pos.z - (sp.z + OGStand.BEHIND)) < 0.01
	res["faces_the_spawn"] = o.root.global_transform.basis.z.dot(Vector3.FORWARD) > 0.99
	var gl := ph.gather(pos.x, pos.y, pos.z, 3.0)
	var ground := PackedInt32Array()
	for i in gl:
		if not o.cols.has(i):
			ground.append(i)
	res["on_the_ground"] = ph.sdf(pos.x, pos.y - 0.06, pos.z, ground) < 0.0 and ph.sdf(pos.x, pos.y + 0.06, pos.z, ground) > 0.0
	res["solid"] = ph.sdf(pos.x, pos.y + 0.6, pos.z, gl) < 0.0
	res["text_on_top_faces_you"] = o.label.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and o.label.text == "Leaves in 3 days (14th)" \
		and o.label.global_position.y > o.badge.global_position.y
	res["og_badge_on_top"] = o.badge.get_child_count() == 2 and o.badge.global_position.y > pos.y + 1.2
	res["free_at_the_bottom"] = o.btn_label.text == "FREE" and o.btn_mesh.global_position.y - pos.y < 0.5
	P.owned = PackedStringArray()
	P.set_face_badge("")
	res["not_in_the_wardrobe_before"] = not w._available("og_badge") and (Wardrobe.TABS["BADGES"] as Array).has("og_badge")
	var face_pt := o.btn_mesh.global_position + o.face.global_transform.basis.z * (OGStand.BTN_D * 0.5 + 0.02)
	var poke := func() -> void:
		o.fake_hands = [far, face_pt]
		o.update(DT, now)
		o.fake_hands = [far, far]
		now += 0.6
		o.update(DT, now)
	poke.call()
	var cfg := ConfigFile.new()
	res["free_gives_it"] = P.owned.has("og_badge") and w._available("og_badge") and o.btn_label.text == "CLAIMED"
	res["saved"] = cfg.load(m.profile_path) == OK and PackedStringArray(cfg.get_value("shop", "owned", PackedStringArray())).has("og_badge")
	poke.call()
	res["only_once"] = P.owned.count("og_badge") == 1
	# wear it: on your face (in mirrors), and everyone sees it
	P.set_face_badge("og_badge")
	res["wear_it"] = P.face_badge == "og_badge" and P.face_node != null
	var p := {"name": "OG", "color": 1, "pid": "P2X9QK7M4RT8ZB3WN6HD", "owned": ["og_badge"]}
	m.net._apply_profile(p, {"name": "OG", "badge": "og_badge"})
	var av := RemoteAvatar.new()
	m.net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_profile("OG", 1, "", "og_badge", false)
	res["others_see_it"] = p["badge"] == "og_badge" and av.face_node != null
	av.queue_free()
	# a clock set ahead, before the internet's time is in: hidden, but not for good
	m.identity.time_known = false
	check.call(at.call(2026, 12, 20, 10, 0, 0))
	res["clock_ahead_hides_it_for_now"] = not o.shown and o.root == null and not o.gone and ph.sdf(pos.x, pos.y + 0.6, pos.z, gl) > 0.5
	# then the internet's time says it's the 12th: it's back
	m.identity.time_known = true
	check.call(at.call(2026, 12, 12, 10, 0, 0))
	res["back_on_the_real_time"] = o.shown and o.root != null and ph.sdf(pos.x, pos.y + 0.6, pos.z, gl) < 0.0
	# Dec 14th, 11:59 AM: still there; 12:00 PM: gone, for good (the badge stays yours)
	check.call(at.call(2026, 12, 14, 11, 59, 0))
	res["there_until_noon_on_the_14th"] = o.shown and o.root != null and o.label.text == "Leaves in 1m (12:00 PM)"
	check.call(at.call(2026, 12, 14, 12, 0, 0))
	cfg = ConfigFile.new()
	res["gone_at_noon_on_the_14th"] = o.gone and not o.shown and o.root == null and ph.sdf(pos.x, pos.y + 0.6, pos.z, gl) > 0.5 \
		and cfg.load(m.profile_path) == OK and bool(cfg.get_value("og", OGStand.GONE_KEY, false))
	res["badge_kept"] = P.owned.has("og_badge") and w._available("og_badge")
	# never back: not with the clock set back (it's saved), not next month on the 11th
	check.call(at.call(2026, 12, 12, 10, 0, 0))
	res["never_back_clock_set_back"] = o.gone and not o.shown and o.root == null
	m.profile.erase_section("og")
	var o2 := OGStand.new()
	m.add_child(o2)
	o2.fake_now = at.call(2027, 1, 11, 15, 0, 0)
	o2.setup(m)
	res["never_back_next_month"] = not o2.shown and o2.root == null
	# V2.1.0's own "gone" (it could come from a clock set ahead) doesn't hide it
	m.profile.erase_section("og")
	m.profile.set_value("og", "gone", true)
	var o3 := OGStand.new()
	m.add_child(o3)
	o3.fake_now = at.call(2026, 12, 12, 10, 0, 0)
	o3.setup(m)
	res["old_gone_ignored"] = o3.shown and o3.root != null
	o3._hide()
	o2.queue_free()
	o3.queue_free()
	o.fake_hands = []
	m.identity.time_known = keep_known
	if m.profile.has_section("og"):
		m.profile.erase_section("og")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	P.owned = keep_owned
	P.set_face_badge(keep_face)
	o.gone = keep_gone
	o.fake_now = -1.0
	o._check()
	return res


## The DEATH dream (1 in 10 glowshrooms): the broken world, Christmas
## reversed, the fall into the Backrooms and the thing; waking up at 1:15 when
## it doesn't catch you; and when it does, DEATH for good (saved), the map
## broken, "You are in: DEATH", still able to move. (Only with
## --only=deathdream: DEATH can't be undone in the same game.)
func _deathdream_check() -> Dictionary:
	var res := {}
	var dd: DeathDream = m.death_dream
	var gl: Glowshrooms = m.glowshrooms
	var ui: GameUI = m.ui
	var sb: ServerBoard = m.server_board
	var ph: Phys = m.level.phys
	var solid := m.level.get_node("world_solid") as MeshInstance3D
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	dd.chance = DeathDream.CHANCE
	res["one_in_ten"] = DeathDream.CHANCE == 0.1 and dd.rolls(0.099) and not dd.rolls(0.1)
	dd.chance = 0.0
	var run := func(sec: float) -> void:
		for i in range(int(round(sec / DT))):
			P.update_vr(DT, now)
			dd.update(DT, now)
			now += DT
	var head_now := func() -> Vector3: return P.rig_pos + P.rig_basis * P.head_local
	var flat := func(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()
	_reset(Vector3(3, 1.5, 9))
	_steps(0.5, func(_t): pass)
	var home: Vector3 = head_now.call()
	# eat a glowshroom: this time it's the DEATH dream
	dd.force = true
	gl.shrooms[0]["alive"] = true
	gl.held[1] = 0
	gl._eat(1, now)
	res["glowshroom_gives_the_dream"] = dd.active and not gl.tripping
	run.call(1.5)
	var head: Vector3 = head_now.call()
	res["you_wake_at_the_spawn"] = dd.phase == "broken" and flat.call(head, m.level.spawn) < 0.3
	res["board_snapped_in_half"] = not ui.board_mesh.visible and dd.board_halves.size() == 2
	res["servers_board_broken"] = sb.broken and sb.title.text == "ERROR" and dd.sb_crack != null and not sb.buttons["host"]["mesh"].visible
	res["mirror_cracked"] = not m.spawn_mirror.enabled and (m.spawn_mirror.glass.material_override as ShaderMaterial).shader.code == Mirror.CRACK_SHADER
	# (the console redraws its buttons, as it does on its next update)
	ui._draw_labels()
	var all_red := true
	for b in ui.buttons:
		all_red = all_red and (b["mat"] as ShaderMaterial).get_shader_parameter("color") == Color("#d61f1f")
	res["console_error"] = ui.error_mode and all_red
	res["dead_gray_world"] = (solid.material_override as ShaderMaterial).shader.code == Level.GRAY_SHADER and not m.level.sky.visible and dd.red_sun != null
	res["others_see_you_at_home"] = (dd.home_xform() * head).distance_to(home) < 0.05
	run.call(20.0)
	res["xmas_reversed"] = dd.phase == "xmas" and dd.flakes != null \
		and (dd.flakes.material_override as ShaderMaterial).shader.code.contains("t * (0.9") \
		and not (dd.flakes.material_override as ShaderMaterial).shader.code.contains("-t * (0.9") \
		and (solid.material_override as ShaderMaterial).shader.code.contains("vec3(1.0) - clamp(c") and dd.music.playing
	run.call(10.0)
	head = head_now.call()
	res["in_the_backrooms"] = dd.phase == "back" and dd.back != null and head.distance_to(DeathDream.BACK_AT) < DeathDream.GRID * DeathDream.CELL \
		and P.phys_only.size() > 10
	res["floor_under_you"] = ph.sdf(head.x, DeathDream.BACK_AT.y - 0.02, head.z, P.phys_only) < 0.01 \
		and ph.sdf(head.x, head.y, head.z, P.phys_only) > 0.05
	res["island_back_to_normal"] = ui.board_mesh.visible and dd.board_halves.is_empty() and not ui.error_mode and m.spawn_mirror.enabled \
		and not sb.broken and (solid.material_override as ShaderMaterial).shader.code != Level.GRAY_SHADER
	# (V2.6.2) every console button back to its own color (only START came back)
	ui._draw_labels()
	var own_colors := true
	for b in ui.buttons:
		var want: Color = b["color"]
		if b["id"] == "start":
			want = Color("#51cf66") if m.game.state == "free" else Color("#ff6b6b")
		own_colors = own_colors and ((b["mat"] as ShaderMaterial).get_shader_parameter("color") as Color).is_equal_approx(want) \
			and (b["label"] as Label3D).modulate == GameUI.INK
	res["buttons_back_to_their_colors"] = own_colors
	res["only_the_hum"] = not m.sfx.enabled and m.sfx.wind.stream_paused and dd.hum.playing and not dd.music.playing
	var steps0: int = dd._steps_from(dd.cell_of(head))[dd._idx(dd.cell_of(dd.mon_pos))]
	res["thing_far_away"] = dd.monster != null and steps0 >= 3
	run.call(DeathDream.GRACE + 2.0)
	head = head_now.call()
	var steps1: int = dd._steps_from(dd.cell_of(head))[dd._idx(dd.cell_of(dd.mon_pos))]
	res["it_comes_for_you"] = steps1 < steps0 and dd.mon_speed > DeathDream.SPEED
	# V2.3: the radar on your hand shows where it is (ahead is up) and how far
	dd.mon_frozen = true
	var me: Vector3 = P.head
	var fwd := P.head_basis * Vector3(0, 0, -1)
	fwd.y = 0.0
	fwd = fwd.normalized()
	dd.mon_pos = Vector3(me.x, DeathDream.BACK_AT.y, me.z) + fwd * 8.0
	run.call(DT)
	var bl: Vector2 = dd.radar_mat.get_shader_parameter("blip")
	res["radar_on_your_hand"] = dd.radar.visible and dd.radar.get_parent() == P.hands[0].node
	res["radar_shows_where_and_how_far"] = absf(bl.x) < 0.05 and absf(bl.y - 8.0 / DeathDream.RADAR_RANGE) < 0.05 and dd.radar_label.text == "8 m"
	dd.mon_pos = Vector3(me.x, DeathDream.BACK_AT.y, me.z) - fwd.cross(Vector3.UP) * 4.0
	run.call(DT)
	bl = dd.radar_mat.get_shader_parameter("blip")
	res["radar_left_is_left"] = bl.x < -0.1 and absf(bl.y) < 0.05 and dd.radar_label.modulate.r > 0.9 and dd.radar_label.modulate.g < 0.4
	dd.mon_frozen = false
	# keep away from it: you wake up at 1:15, where you ate the glowshroom
	dd.mon_frozen = true
	var dist: PackedInt32Array = dd._steps_from(dd.cell_of(head))
	var far := 0
	for k in range(dist.size()):
		if dist[k] > dist[far]:
			far = k
	dd.mon_pos = dd.cell_pos(Vector2i(far % DeathDream.GRID, far / DeathDream.GRID))
	run.call(DeathDream.LENGTH - dd.t + DeathDream.FADE * 2.0 + 0.3)
	head = head_now.call()
	res["wake_up_where_you_were"] = not dd.active and not dd.away and flat.call(head, home) < 0.25
	res["all_back"] = dd.back == null and P.phys_only.is_empty() and m.sfx.enabled and not m.sfx.wind.stream_paused and not dd.radar.visible \
		and not dd.cursed and not DeathDream.is_cursed(m.profile) and ui.board_mesh.visible and not ui.error_mode
	# again, and this time it catches you
	dd.mon_frozen = false
	dd.force = true
	res["starts_again"] = dd.maybe_start()
	run.call(1.0)
	dd.t = DeathDream.FALL_AT - 0.05
	run.call(2.0)
	head = head_now.call()
	dd.mon_pos = Vector3(head.x + 0.3, DeathDream.BACK_AT.y, head.z)
	run.call(DT)
	res["caught"] = dd.phase == "caught" and dd.scream.playing
	run.call(DeathDream.CURSE_AT + 0.5)
	head = head_now.call()
	var cfg := ConfigFile.new()
	res["death_saved_forever"] = dd.cursed and cfg.load(m.profile_path) == OK and bool(cfg.get_value("death", "cursed", false))
	res["notif_you_are_in_death"] = dd.notif.visible and dd.notif.text == "You are in: DEATH"
	res["broken_map"] = m.level.error_sun != null and m.level.wreck != null and ui.error_mode and sb.broken \
		and not m.spawn_mirror.enabled and dd.board_halves.size() == 2
	res["no_bots_ropes_shrooms"] = m.bots.all(func(b): return not b.active) and not m.ropes.enabled and not gl.visible
	res["back_at_the_spawn"] = flat.call(head, m.level.spawn) < 0.3 and not P.pinned and not P.room_mode and P.phys_only.is_empty()
	var before: Vector3 = head_now.call()
	_steps(2.5, func(tt: float) -> void:
		var a := _run_path(tt, 0.0)
		var b := _run_path(tt, 0.5)
		P.hands[0].local = Vector3(-0.22, a.y, a.x)
		P.hands[1].local = Vector3(0.22, b.y, b.x))
	res["can_move_around"] = flat.call(head_now.call(), before) > 0.5
	dd.force = true
	res["no_more_dreams"] = not dd.maybe_start()
	m.vents.update(DT, now)
	res["no_vents_no_og_stand"] = not m.vents.door.visible and m.og_stand.root == null
	res["still_death_next_start"] = DeathDream.is_cursed(cfg)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	return res


## Content Creator (V2.3): two roles with the same name, green (5 likes 100
## views) and red (15 likes 500 views), on the role giver; the CC badge, the CC
## cap and the nametag; everyone else sees them; the host keeps the cap only
## for a role that has one.
func _cc_check() -> Dictionary:
	var res := {}
	var r: Roles = m.roles
	var net: Net = m.net
	var w: Wardrobe = m.wardrobe
	var g: Dictionary = Roles.ROLE_INFO["CONTENT CREATOR"]
	var red: Dictionary = Roles.ROLE_INFO["CONTENT CREATOR+"]
	res["two_with_the_same_name"] = Roles.display({"role": "CONTENT CREATOR"}) == "Content Creator" \
		and Roles.display({"role": "CONTENT CREATOR+"}) == "Content Creator"
	res["green_and_red"] = (g["color"] as Color).g > 0.6 and (g["color"] as Color).r < 0.4 and (red["color"] as Color).r > 0.9 and (red["color"] as Color).g < 0.45
	res["likes_and_views"] = g["need"] == "5 likes 100 views" and red["need"] == "15 likes 500 views"
	res["badge_says_cc"] = Roles.badge_of("Content Creator") == "CC" and Roles.badge_of("MODERATOR") == "MODERATOR"
	var keep_owner := Roles.test_owner_id
	var keep_pass = m.profile.get_value("roles", "pass", "")
	var keep_owned := P.owned.duplicate()
	var keep_hat := P.hat
	var keep_face := P.face_badge
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	# the owner's role giver: both, in their colors
	Roles.test_owner_id = m.identity.id
	r.is_owner = true
	var rg: RoleGiver = m.rolegiver
	rg._show("roles")
	var found := {}
	for b in rg.buttons:
		if str(b["id"]).begins_with("G:CONTENT CREATOR"):
			found[b["id"]] = [(b["label"] as Label3D).text, (b["mat"] as ShaderMaterial).get_shader_parameter("color")]
	res["on_the_role_giver"] = found.size() == 2 and found["G:CONTENT CREATOR"][0] == "CC (5 likes 100 views)" \
		and found["G:CONTENT CREATOR+"][0] == "CC (15 likes 500 views)" \
		and (found["G:CONTENT CREATOR"][1] as Color).is_equal_approx(g["color"]) and (found["G:CONTENT CREATOR+"][1] as Color).is_equal_approx(red["color"])
	rg._show("list")
	# a pass stamped by the owner (someone else now), for this game: the role,
	# its badge, cap and nametag
	var boss := Identity.new()
	boss.setup(false, "user://selftest_cc_boss.pem")
	boss.finish()
	Roles.test_owner_id = boss.id
	r.refresh()
	var rb := Roles.new()
	rb.main = m
	rb.identity = boss
	rb.player = P
	rb.is_owner = true
	var pk := rb.make_pass(m.identity.id, "CONTENT CREATOR")
	var body := Roles.check_pass(pk, m.identity.id)
	res["pass_checks_out"] = not body.is_empty() and bool((body["perms"] as Dictionary).get("hat", false))
	m.profile.set_value("roles", "pass", JSON.stringify(pk))
	P.owned = PackedStringArray()
	r.load_saved()
	res["you_are_a_content_creator"] = r.role_name() == "Content Creator" and r.badge_text() == "CC" and r.role_color().is_equal_approx(g["color"])
	res["you_get_badge_cap_nametag"] = P.owned.has("role_badge") and P.owned.has("role_hat") and P.owned.has("nametag")
	P.set_hat("role_hat")
	var cap := P.role_cap_node
	res["cc_cap"] = _cap_says(cap) == "CC" and _cap_color(cap).is_equal_approx(g["color"])
	P.set_face_badge("role_badge")
	res["cc_badge"] = P.face_node != null and str(Badges.role_badge.get("text", "")) == "CC"
	res["nametag_content_creator"] = P.role_tag.text == "Content Creator"
	res["in_the_wardrobe"] = w._available("role_hat") and (Wardrobe.TABS["HATS"] as Array).has("role_hat") and w._item_name("role_hat") == "CC CAP"
	# the host keeps the cap (and badge) for a Content Creator, not for anyone else
	var p := {"name": "CC", "color": 1, "pid": "C4RT8ZB3WN6HDK7Q2X9P", "owned": [], "pass_perms": g["perms"],
		"pass_role": "Content Creator", "pass_rc": (g["color"] as Color).to_html(false)}
	net._apply_profile(p, {"name": "CC", "hat": "role_hat", "badge": "role_badge", "tag": true})
	var q := {"name": "NOPE", "color": 1, "pid": "N4RT8ZB3WN6HDK7Q2X9P", "owned": []}
	net._apply_profile(q, {"name": "NOPE", "hat": "role_hat", "badge": "role_badge"})
	res["host_keeps_the_cap_for_cc_only"] = p["hat"] == "role_hat" and p["badge"] == "role_badge" and p["role"] == "Content Creator" \
		and q["hat"] == "" and q["badge"] == ""
	# everyone else sees the cap, the CC badge and the nametag (the red one here)
	var av := RemoteAvatar.new()
	net.avatars_root.add_child(av)
	av.setup(m.level.meshes, m.fonts, m.level.phys, null)
	av.set_role("C4RT8ZB3WN6HDK7Q2X9P", false, "Content Creator", red["color"], true)
	av.set_profile("CC", 1, "role_hat", "role_badge", false)
	res["others_see_it"] = _cap_says(av.cap_node) == "CC" and av.face_node != null and av.role_tag.text == "Content Creator" and av.role_tag.visible \
		and _cap_color(av.cap_node).is_equal_approx(red["color"])
	av.queue_free()
	m.profile.set_value("roles", "pass", keep_pass)
	Roles.test_owner_id = keep_owner
	r.load_saved()
	P.owned = keep_owned
	P.set_hat(keep_hat)
	P.set_face_badge(keep_face)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	DirAccess.remove_absolute("user://selftest_cc_boss.pem")
	m.profile_path = keep_path
	return res


## Under construction (V2.3): until Monday (by the internet's time) everyone
## but the owner is in the "Under construction" room with the red box; the
## owner's ID and the owner's .exe play as normal; on Monday it goes by itself.
func _construction_check() -> Dictionary:
	var res := {}
	var uc: UnderConstruction = m.under_construction
	var keep_exe: bool = m.owner_exe
	var keep_owner := Roles.test_owner_id
	m.owner_exe = false
	Roles.test_owner_id = ""
	uc.force = 1
	var at := func(d: int, hr: int) -> float:
		return float(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": d, "hour": hr, "minute": 0, "second": 0}))
	uc.fake_now = at.call(13, 18)
	res["locked_until_monday"] = uc.locked() and not uc.allows_play()
	now += 1.0
	uc.update(DT, now)
	var head := P.rig_pos + P.rig_basis * P.head_local
	var texts := []
	if uc.room:
		for ch in uc.room.get_children():
			if ch is Label3D:
				texts.append((ch as Label3D).text)
	res["in_the_room"] = uc.inside and uc.room != null and uc.room.visible and uc.room.name == "Under construction" and P.room_mode \
		and head.distance_to(UnderConstruction.ROOM) < 3.0
	res["red_box_says"] = texts.has("UNDER CONSTRUCTION") and texts.has("Install the old version")
	Roles.test_owner_id = m.identity.id
	res["owner_plays_it"] = not uc.locked()
	Roles.test_owner_id = ""
	m.owner_exe = true
	res["owner_exe_plays_it"] = not uc.locked()
	m.owner_exe = false
	uc.fake_now = at.call(14, 0) + 5.0
	uc.waited = UnderConstruction.WAIT
	now += 1.0
	uc.update(DT, now)
	res["gone_on_monday"] = not uc.inside and not uc.room.visible and not P.room_mode and P.needs_spawn and uc.allows_play()
	uc.force = -1
	uc.fake_now = -1.0
	m.owner_exe = keep_exe
	Roles.test_owner_id = keep_owner
	return res


## The SHROOM MINE (V2.4.1): an island like the others, made of math (a grid
## of numbers) so the pickaxe really digs into it. Values and chances, the
## island's shape (flat grass top, rock underneath, round edge) and look (the
## map's grass green and purple rock, roots), solid to the physics (you stand
## on it), the bridge, five pickaxes at the top, a pickaxe swung into the
## ground digs a hole (the physics and the look both change, and you fall in),
## a tunnel you fit through, an ore dug out pays its Shrooms (saved), an ore
## lump sticking out can be hit, ground dug away under a pickaxe: it falls, all
## six piled: PickProfessor tunnels to half the ores in 5 seconds for you and
## puts the pickaxes back, and the island grows back as it was.
func _mine_island_check() -> Dictionary:
	var res := {}
	var mi: MineIsland = m.mine_island
	var mn: Mining = m.mining
	var ph: Phys = m.level.phys
	var vt: VoxelTerrain = mi.terrain
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	var keep_shrooms := P.shrooms
	var at := MineIsland.AT
	res["values"] = MineIsland.ORES["iron"]["value"] == 1 and MineIsland.ORES["gold"]["value"] == 6 and MineIsland.ORES["emerald"]["value"] == 10 \
		and MineIsland.ORES["diamond"]["value"] == 20 and MineIsland.ORES["shroom"]["value"] == 50
	res["chances"] = MineIsland.ORES["iron"]["chance"] == 70 and MineIsland.ORES["gold"]["chance"] == 40 and MineIsland.ORES["emerald"]["chance"] == 35 \
		and MineIsland.ORES["diamond"]["chance"] == 20 and MineIsland.ORES["shroom"]["chance"] == 5
	res["rolls_in_order"] = mi.roll_ore(0.0) == "iron" and mi.roll_ore(69.0 / 170.0) == "iron" and mi.roll_ore(71.0 / 170.0) == "gold" \
		and mi.roll_ore(111.0 / 170.0) == "emerald" and mi.roll_ore(146.0 / 170.0) == "diamond" and mi.roll_ore(0.99) == "shroom"
	mi.rng.seed = 4242
	var counts := {}
	for i in range(17000):
		var id := mi.roll_ore()
		counts[id] = int(counts.get(id, 0)) + 1
	res["iron_most_shroom_least"] = int(counts["iron"]) > int(counts["gold"]) and int(counts["gold"]) > int(counts["emerald"]) \
		and int(counts["emerald"]) > int(counts["diamond"]) and int(counts["diamond"]) > int(counts["shroom"]) \
		and absf(int(counts["iron"]) / 17000.0 - 70.0 / 170.0) < 0.02 and absf(int(counts["shroom"]) / 17000.0 - 5.0 / 170.0) < 0.01
	res["counts"] = counts
	# the starting ground (from its file) is the island's shape exactly
	var same := mi.ground_from_file
	var srng := RandomNumberGenerator.new()
	srng.seed = 9
	for k in range(600):
		var gi := srng.randi_range(0, vt.d0.size() - 1)
		var gx := gi % vt.nx
		var gy := (gi / vt.nx) % vt.ny
		var gz := gi / (vt.nx * vt.ny)
		var want_d := mi.shape(vt.point(gx, gy, gz))
		if gx == 0 or gy == 0 or gz == 0 or gx == vt.nx - 1 or gy == vt.ny - 1 or gz == vt.nz - 1:
			want_d = maxf(want_d, vt.h)
		same = same and absf(vt.d0[gi] - want_d) < 0.0005
	res["ground_file_matches"] = same
	res["ores_in_the_ground"] = mi.pockets.size() >= 40 and mi.pockets.all(func(pk): return pk["alive"] and vt.sample0((pk["pos"] as Vector3).x, (pk["pos"] as Vector3).y, (pk["pos"] as Vector3).z) < -0.45)
	# the whole island built (and how long that takes here)
	var t0 := Time.get_ticks_usec()
	vt.build_all()
	res["build_rest_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.1)
	res["fill_ms"] = snappedf(mi.fill_ms, 0.1)
	res["all_chunks_ms"] = snappedf(vt.build_us / 1000.0, 0.1)
	res["max_chunk_ms"] = snappedf(vt.max_chunk_us / 1000.0, 0.01)
	var tris := 0
	var meshes := 0
	for c in vt.chunk_mi:
		if c != null:
			meshes += 1
			tris += ((c as MeshInstance3D).mesh as ArrayMesh).surface_get_array_len(0) / 3
	res["triangles"] = tris
	res["chunk_meshes"] = meshes
	res["built"] = tris > 3000 and meshes > 20
	# its shape: a flat grass top, rock going down under it, a round edge, air around
	var flat := true
	for q in [Vector3(3, 0, -2), Vector3(-5, 0, 4), Vector3(6, 0, 5), Vector3(-7, 0, -3), Vector3(0, 0, 0)]:
		var tp: Vector3 = at + q
		flat = flat and vt.sample(tp.x, tp.y - 0.05, tp.z) < 0.0 and vt.sample(tp.x, tp.y + 0.05, tp.z) > 0.0
	res["flat_top"] = flat
	var bot := at.y - 1.9 - MineIsland.DEPTH
	res["rock_underneath"] = vt.sample(at.x, bot + 0.9, at.z) < 0.0 and vt.sample(at.x, bot - 0.9, at.z) > 0.0 \
		and vt.sample(at.x + 3.0, at.y - 8.5, at.z) < 0.0 and vt.sample(at.x + 6.8, at.y - 8.5, at.z) > 0.0 \
		and vt.sample(at.x + 6.5, at.y - 4.0, at.z) < 0.0
	res["round_edge"] = vt.sample(at.x + MineIsland.R - 0.5, at.y - 0.6, at.z) < 0.0 and vt.sample(at.x + MineIsland.R + 0.4, at.y - 0.6, at.z) > 0.0 \
		and vt.sample(at.x, at.y - 0.6, at.z - MineIsland.R + 0.5) < 0.0 and vt.sample(at.x + 0.7 * MineIsland.R, at.y - 0.6, at.z + 0.7 * MineIsland.R + 0.3) > 0.0
	# its look: the map's grass green on top, purple rock below, a dirt band, roots
	mi._near = []
	var top_c := mi._facet_color(at + Vector3(2, 0, 1), Vector3.UP)
	var band_c := mi._facet_color(at + Vector3(MineIsland.R, -0.8, 0), Vector3.RIGHT)
	var rock_c := mi._facet_color(at + Vector3(0, -6, 4), Vector3(0, -0.7, 0.7).normalized())
	res["green_top"] = top_c.g > top_c.r * 1.8 and top_c.g > top_c.b * 1.8 and is_equal_approx(top_c.a, 1.0)
	res["dirt_band"] = band_c.r > band_c.g and band_c.r > band_c.b and band_c.r < 0.25
	res["purple_rock"] = rock_c.b > rock_c.g and rock_c.r > rock_c.g
	res["roots_hang"] = mi.roots.size() >= 5 and mi.roots.all(func(rt): return (rt["at"] as Vector3).y < at.y - 2.5 and (rt["node"] as Node3D).visible)
	# solid: the physics reads the same numbers, and you stand on it
	var gl := ph.gather(at.x + 1.0, at.y, at.z + 1.0, 1.0)
	res["solid_ground"] = gl.has(mi.col) and ph.sdf(at.x + 1.0, at.y - 0.05, at.z + 1.0, gl) < 0.0 and ph.sdf(at.x + 1.0, at.y + 0.3, at.z + 1.0, gl) > 0.2
	_reset(at + Vector3(2.0, 1.7, 2.5))
	for i in range(int(1.0 / DT)):
		P.update_vr(DT, now)
		now += DT
	res["stand_on_it"] = P.head.y > at.y + 0.3 and P.head.y < at.y + 2.2
	res["stand_y"] = snappedf(P.head.y - at.y, 0.01)
	var d := Vector3(at.x, 0, at.z).normalized()
	var bm := d * 25.3
	var bl := ph.gather(bm.x, 0.3, bm.z, 3.0)
	res["bridge"] = ph.sdf(bm.x, 0.15, bm.z, bl) < 0.2 and ph.sdf(bm.x, 0.8, bm.z, bl) > 0.3
	res["five_pickaxes_at_the_top"] = mi.picks.size() == 5 and mi.picks.all(func(p): return absf((p["node"] as Node3D).global_position.y - (at.y + 0.035)) < 0.05 \
		and Vector2((p["node"] as Node3D).global_position.x - at.x, (p["node"] as Node3D).global_position.z - at.z).length() < 1.0)
	# (no ores in the way of these digs: ours go in by hand)
	var keep_pockets: Array = mi.pockets
	mi.pockets = []
	mi._place_nuggets()
	# a pick point swung fast into the ground digs; slowly, or in the air, no
	var g := at + Vector3(3.0, 0.0, -2.0)
	res["swing_digs"] = mi.tip_dig(g + Vector3(0, 0.6, 0), g + Vector3(0, -0.05, 0), DT) != null \
		and mi.tip_dig(g + Vector3(0, -0.04, 0), g + Vector3(0, -0.05, 0), DT) == null and mi.tip_dig(g + Vector3(0, 1.0, 0), g + Vector3(0, 0.6, 0), DT) == null
	# a dig: the ground there is gone, for the physics and for the look
	var ci := vt.chunk_at(g + Vector3(0, -0.3, 0))
	var mesh0: Mesh = (vt.chunk_mi[ci] as MeshInstance3D).mesh
	t0 = Time.get_ticks_usec()
	mi.dig(g, MineIsland.DIG_R)
	vt.build_all()
	res["dig_rebuild_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.01)
	var hl := ph.gather(g.x, g.y, g.z, 1.0)
	var deep := false
	var mesh1: ArrayMesh = (vt.chunk_mi[ci] as MeshInstance3D).mesh
	for v in mesh1.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if (v as Vector3).distance_to(g + Vector3(0, -0.5, 0)) < 0.25:
			deep = true
	res["dig_makes_a_hole"] = vt.sample(g.x, g.y - 0.25, g.z) > 0.1 and ph.sdf(g.x, g.y - 0.25, g.z, hl) > 0.1 and mesh1 != mesh0 and deep
	# dig a shaft and stand over it: you fall in
	var sh := at + Vector3(-4.5, 0.0, -4.0)
	for k in range(7):
		mi.dig(sh + Vector3(0, -k * 0.4, 0), MineIsland.DIG_R)
	_reset(sh + Vector3(0, 1.7, 0))
	for i in range(int(1.2 / DT)):
		P.update_vr(DT, now)
		now += DT
	res["fall_into_your_hole"] = P.head.y < at.y - 0.6
	res["hole_y"] = snappedf(P.head.y - at.y, 0.01)
	# a tunnel into the side, big enough to climb through (your head fits all along)
	var side := Vector3(1, 0, -0.35).normalized()
	var mouth := at + side * (MineIsland.R + 0.3) + Vector3(0, -1.8, 0)
	var inner := at + side * (MineIsland.R - 4.0) + Vector3(0, -1.8, 0)
	var steps := int(mouth.distance_to(inner) / 0.35) + 1
	for k in range(steps + 1):
		mi.dig(mouth.lerp(inner, float(k) / steps), MineIsland.DIG_R)
	var tl := ph.gather((mouth.x + inner.x) * 0.5, mouth.y, (mouth.z + inner.z) * 0.5, 4.0)
	var fits := true
	for k in range(9):
		var tp := mouth.lerp(inner, k / 8.0)
		fits = fits and ph.sdf(tp.x, tp.y, tp.z, tl) > VRPlayer.HEAD_R
	res["tunnel_fits_you"] = fits and ph.segment_clear(tl, mouth, inner, VRPlayer.HEAD_R, 0.2) \
		and vt.sample(inner.x, inner.y + 0.9, inner.z) < 0.0 and vt.sample(inner.x, inner.y - 0.9, inner.z) < 0.0
	# an ore: its colour shows in the ground near it; dig into it and it pays (saved)
	var ore_p := at + Vector3(-3.0, -1.6, 2.5)
	var k_ore := mi.add_pocket(ore_p, "gold")
	mi._place_nuggets()
	mi._chunk_begin(ore_p - Vector3.ONE, ore_p + Vector3.ONE)
	var tint := mi._facet_color(ore_p + Vector3(0.35, 0, 0), Vector3.RIGHT)
	var gold_lin: Color = (MineIsland.ORES["gold"]["color"] as Color).srgb_to_linear()
	res["ore_shows_in_the_ground"] = absf(tint.r - gold_lin.r) < 0.2 and absf(tint.g - gold_lin.g) < 0.2
	var before := P.shrooms
	mi.dig(ore_p + Vector3(0, 1.3, 0), MineIsland.DIG_R)
	var not_yet: bool = mi.pockets[k_ore]["alive"]
	mi.dig(ore_p + Vector3(0, 0.6, 0), MineIsland.DIG_R)
	var cfg := ConfigFile.new()
	res["dig_out_an_ore"] = not_yet and not mi.pockets[k_ore]["alive"] and P.shrooms == before + 6 \
		and cfg.load(m.profile_path) == OK and int(cfg.get_value("shop", "shrooms", -1)) == P.shrooms
	# an ore lump left sticking out (dug around, not into): hit it and it pays
	var lump_p := at + Vector3(4.0, -2.4, 3.0)
	var k_lump := mi.add_pocket(lump_p, "diamond")
	mi._place_nuggets()
	mi.dig(lump_p, 0.65, true, -2)
	var exposed: bool = mi.pockets[k_lump]["alive"] and vt.sample(lump_p.x, lump_p.y, lump_p.z) > 0.0
	before = P.shrooms
	var hit_at = mi.tip_dig(lump_p + Vector3(0, 0.3, 0.2), lump_p + Vector3(0, 0.05, 0), DT)
	if hit_at != null:
		mi.dig(hit_at, MineIsland.DIG_R)
	res["hit_an_ore_lump"] = exposed and hit_at != null and not mi.pockets[k_lump]["alive"] and P.shrooms == before + 20
	# pick one of the five up (grip near its handle): the Meadow's can't go in that hand too
	_reset(at + Vector3(1.0, 1.6, 1.5))
	var p0: Dictionary = mi.picks[0]
	var handle: Vector3 = (p0["node"] as Node3D).global_transform * Vector3(0, 0, -0.15)
	P.hands[1].pos = handle
	mi.fake = {"0:grip": 0.0, "1:grip": 1.0}
	mi.update(DT, now)
	res["pick_one_up"] = int(p0["held"]) == 1 and mn.busy_hands[1]
	# swing it down into the ground: a hole there
	var sw := at + Vector3(2.0, 0.0, 3.5)
	var bas := Basis.IDENTITY
	P.hands[1].world_basis = bas
	P.hands[1].pos = sw + Vector3(0, 0.7, 0) - bas * Vector3(0, 0.17, -0.4)
	now += DT
	mi.update(DT, now)
	P.hands[1].pos = sw + Vector3(0, -0.06, 0) - bas * Vector3(0, 0.17, -0.4)
	now += DT
	mi.update(DT, now)
	res["swung_into_the_ground"] = vt.sample(sw.x, sw.y - 0.2, sw.z) > 0.0
	mi.fake = {"0:grip": 0.0, "1:grip": 0.0}
	now += DT
	mi.update(DT, now)
	res["let_go"] = int(p0["held"]) == -1 and not mn.busy_hands[1]
	for i in range(int(2.0 / DT)):
		now += DT
		mi.update(DT, now)
	res["it_lands"] = bool(p0["resting"])
	# the ground under a pickaxe dug away: it drops into the hole
	var p1: Dictionary = mi.picks[1]
	var p1_at := (p1["node"] as Node3D).global_position
	mi.dig(p1_at + Vector3(0, -0.3, 0), MineIsland.DIG_R)
	var dropping := not bool(p1["resting"])
	for i in range(int(1.5 / DT)):
		now += DT
		mi.update(DT, now)
	res["pickaxe_drops_into_a_hole"] = dropping and bool(p1["resting"]) and (p1["node"] as Node3D).global_position.y < p1_at.y - 0.3
	# all six in a pile: PickProfessor tunnels to half the ores in 5 seconds
	mi.pockets = keep_pockets
	mi._place_nuggets()
	var pile := at + Vector3(-1.2, 0.04, -3.2)
	for k in range(mi.picks.size()):
		var pp: Dictionary = mi.picks[k]
		pp["held"] = -1
		pp["resting"] = true
		(pp["node"] as Node3D).global_transform = Transform3D(Basis(Vector3.UP, k * 0.9) * Basis(Vector3.BACK, PI / 2.0), pile + Vector3(0.05 * k, 0.05 * (k + 1), 0))
	mn._lay_down(pile, 0.4)
	mn.resting = true
	mn.held = -1
	mn.other_holder = null
	var alive0 := mi.alive_count()
	var want := int(ceil(alive0 / 2.0))
	var paid := P.shrooms
	now += DT
	mi.update(DT, now)
	res["pile_brings_pickprofessor"] = mi.prof_on and mi.prof != null and mi.prof_targets.size() == want
	var path: Array = mi.prof_path.duplicate()
	var solid_before := 0
	for k in range(1, path.size()):
		var mid: Vector3 = ((path[k - 1] as Vector3) + (path[k] as Vector3)) * 0.5
		if vt.sample(mid.x, mid.y, mid.z) < 0.0:
			solid_before += 1
	t0 = Time.get_ticks_usec()
	for i in range(int((MineIsland.PROF_TIME + 0.2) / DT)):
		now += DT
		mi.update(DT, now)
	res["prof_frames_ms"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0, 0.1)
	var dug_through := 0
	for k in range(1, path.size()):
		var mid: Vector3 = ((path[k - 1] as Vector3) + (path[k] as Vector3)) * 0.5
		if vt.sample(mid.x, mid.y, mid.z) > 0.0:
			dug_through += 1
	cfg = ConfigFile.new()
	res["half_the_mine_in_5s"] = not mi.prof_on and mi.prof == null and alive0 - mi.alive_count() == want and mi.prof_mined == want \
		and P.shrooms - paid == mi.prof_earned and mi.prof_earned >= want and cfg.load(m.profile_path) == OK and int(cfg.get_value("shop", "shrooms", -1)) == P.shrooms
	res["his_tunnels"] = solid_before > 0 and dug_through == path.size() - 1
	res["prof"] = {"ores": want, "of": alive0, "paid": mi.prof_earned, "tunnel_bits_in_ground": solid_before}
	res["pickaxes_put_back"] = mi.picks.all(func(p): return bool(p["resting"]) and (p["node"] as Node3D).global_transform.is_equal_approx(mi._home_of(p))) \
		and mn.resting and (mn.pick.global_position - Mining.PICK_SPOT).length() < 0.05
	# away from the island with the ores all dug out: it grows back, new ores in it
	_reset(Vector3(0, 1.6, 17.5))
	for pk in mi.pockets:
		pk["alive"] = false
	var refills0 := mi.refills
	now += DT
	mi.update(DT, now)
	vt.build_all()
	res["grows_back"] = mi.refills == refills0 + 1 and vt.sample(g.x, g.y - 0.25, g.z) < 0.0 and vt.sample(sh.x, sh.y - 1.5, sh.z) < 0.0 \
		and mi.alive_count() >= 40 and mi.picks.all(func(p): return bool(p["resting"])) and mi.roots.all(func(rt): return (rt["node"] as Node3D).visible)
	mi.fake = {}
	P.shrooms = keep_shrooms
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	return res


func _tut_lessons() -> Dictionary:
	var t: Tutorial = m.tutorial
	var rp: Ropes = m.ropes
	var R := Tutorial.ROOM
	var out := {}
	var until_next := func(limit: float, want: int, fn: Callable) -> float:
		var t0 := now
		var i := 0
		while t.lesson < want and now - t0 < limit:
			fn.call(i * DT)
			rp.update(DT, now)
			P.update_vr(DT, now)
			t.update(DT, now)
			now += DT
			i += 1
		return snappedf(now - t0, 0.01) if t.lesson >= want else -1.0
	var rest := func(hl: Vector3, hr: Vector3, secs: float) -> void:
		P.hands[0].local = hl
		P.hands[1].local = hr
		for i in range(int(secs / DT)):
			rp.update(DT, now)
			P.update_vr(DT, now)
			t.update(DT, now)
			now += DT
	# MOVE: run (pushing the grass) to the ring
	_place(R + Vector3(2.2, 1.05, 11.0), 0.0)
	rest.call(Vector3(-0.22, 0.6, -0.2), Vector3(0.22, 0.6, -0.2), 0.5)
	out["move_s"] = until_next.call(5.0, 1, func(tt: float):
		var a := _run_path(tt, 0.0)
		var b := _run_path(tt, 0.5)
		P.hands[0].local = Vector3(-0.22, a.y, a.x)
		P.hands[1].local = Vector3(0.22, b.y, b.x))
	out["move_cheer"] = t.guide_bubble.text in Tutorial.CHEERS
	# JUMP: push down and back, then yank the hands up: onto the step
	_place(R + Vector3(0, 0.9, 3.15), 0.0)
	rest.call(Vector3(-0.22, 0.75, -0.25), Vector3(0.22, 0.75, -0.25), 0.6)
	out["jump_s"] = until_next.call(2.0, 2, func(tt: float):
		# push down and back, swing the arms up beside you (clear of the step's
		# edge) and hold them there in the air, then put them down on the step
		var hy := 0.75
		var hz := -0.25
		if tt < 0.12:
			var k := tt / 0.12
			hy = 0.75 - 0.35 * k
			hz = -0.25 + 0.3 * k
		elif tt < 0.17:
			var k2 := (tt - 0.12) / 0.05
			hy = 0.4 + 0.9 * k2
			hz = 0.05 + 0.1 * k2
		elif tt < 0.6:
			hy = 1.3
			hz = 0.15
		else:
			hy = 0.95
			hz = -0.15
		P.hands[0].local = Vector3(-0.3, hy, hz)
		P.hands[1].local = Vector3(0.3, hy, hz))
	# CLIMB: hand over hand up the block's face (pulling in close, like you
	# would), then reach over its top and pull yourself onto it
	_place(R + Vector3(0, 1.0, -2.9), 0.0)
	rest.call(Vector3(-0.25, 0.9, -0.3), Vector3(0.25, 0.9, -0.3), 0.5)
	var ctrack := {"over": -1.0}
	out["climb_s"] = until_next.call(8.0, 3, func(tt: float):
		var hl: Vector3 = P.head - R
		if ctrack["over"] < 0.0 and hl.y > Tutorial.BLOCK_H + 0.4:
			ctrack["over"] = tt
		if ctrack["over"] >= 0.0:
			# over the top: reach out onto it, press, and pull back
			var u := fposmod((tt - ctrack["over"]) / 0.9, 1.0)
			var my := 1.2 if u < 0.2 else 0.8
			var mz := -0.8 if u < 0.35 else lerpf(-0.8, 0.3, clampf((u - 0.35) / 0.5, 0.0, 1.0))
			P.hands[0].local = Vector3(-0.25, my, mz)
			P.hands[1].local = Vector3(0.25, my, mz)
			return
		for side in range(2):
			var u2 := fposmod(tt / 0.9 + (0.5 if side == 1 else 0.0), 1.0)
			var y := 0.95
			var z := -0.55
			if u2 < 0.5:
				# grabbing close in front of you and pulling straight down
				y = 1.85 - 0.9 * (u2 / 0.5)
			else:
				# off the wall, back up for the next grab
				var k2 := (u2 - 0.5) / 0.5
				y = 0.95 + 0.9 * k2
				z = -0.55 + 0.35 * sin(k2 * PI)
			P.hands[side].local = Vector3(-0.25 if side == 0 else 0.25, y, z))
	# BOUNCE: drop onto the far side of the pink mushroom: up onto the ledge
	_place(R + Vector3(0, 3.4, Tutorial.CAP_Z - 0.4), 0.0)
	P.hands[0].local = Vector3(-0.2, 0.6, -0.15)
	P.hands[1].local = Vector3(0.2, 0.6, -0.15)
	var bounce_top := {"y": -99.0}
	var btrack := {"up": false}
	out["bounce_s"] = until_next.call(4.0, 4, func(tt: float):
		bounce_top["y"] = maxf(bounce_top["y"], P.head.y - R.y)
		# bounced: arms up out of the way (not snagging the ledge's face), then
		# down onto the ledge's top once you're over it
		if P.vel.y > 3.0:
			btrack["up"] = true
		if btrack["up"]:
			var over: bool = P.head.z - R.z < -11.9 and P.vel.y < 0.0
			P.hands[0].local = Vector3(-0.3, 0.9 if over else 1.5, -0.1 if over else 0.15)
			P.hands[1].local = Vector3(0.3, 0.9 if over else 1.5, -0.1 if over else 0.15))
	out["bounce_top_m"] = snappedf(bounce_top["y"], 0.01)
	# SWING: the rope's end on its peg; grab it from the ledge's edge
	rest.call(Vector3(-0.25, 0.9, -0.2), Vector3(0.25, 0.9, -0.2), 2.6)
	var hook: Vector3 = R + Tutorial._hook_at()
	var rope_end: Vector3 = rp.pts[t.tut_rope][Ropes.SEGS]
	out["rope_hooked"] = rope_end.distance_to(hook) < 0.1 and t.hook_post.visible
	# (fall in the goo first: back on the ledge, the rope hooked again)
	_place(R + Vector3(0, 1.0, -16.0), 0.0)
	t.update(DT, now)
	now += DT
	out["goo_back_to_ledge"] = t.goo_resets == 1 and P.head.distance_to(R + Tutorial.LESSONS[4]["start"]) < 0.05 \
		and t.guide_bubble.text == "Oops! Try again!"
	rest.call(Vector3(-0.25, 0.9, -0.2), Vector3(0.25, 0.9, -0.2), 1.6)
	var head_at: Vector3 = hook + Vector3(0, -0.18, 0.5)
	_place(head_at, 0.0)
	rp.fake = {"0:grip": 0.0, "1:grip": 0.0}
	rest.call(Vector3(-0.25, 0.9, -0.2), P.head_local + Vector3(0, 0.18, -0.5), 0.2)
	rp.fake["1:grip"] = 1.0
	var sw := {"grabbed": false, "unhooked": false, "far": 99.0, "let_go_z": 0.0}
	out["swing_s"] = until_next.call(8.0, 5, func(_tt: float):
		if rp.swing_rope == t.tut_rope:
			sw["grabbed"] = true
			sw["unhooked"] = rp.hooks.is_empty()
			sw["far"] = minf(sw["far"], P.hands[1].pos.z - R.z)
			# let go once you're over the far side
			if P.head.z - R.z < Tutorial.LESSONS[4]["goal"][1].z - 0.4:
				sw["let_go_z"] = P.head.z - R.z
				rp.fake["1:grip"] = 0.0)
	rp.fake = {}
	out["swing_grabbed"] = sw["grabbed"] and sw["unhooked"]
	out["swing_far_hand_z"] = snappedf(sw["far"], 0.01)
	out["swing_let_go_z"] = snappedf(sw["let_go_z"], 0.01)
	out["all_played"] = t.lessons_done == Tutorial.LESSONS.size() and t.phase == "wardrobe" \
		and out["move_s"] > 0.0 and out["jump_s"] > 0.0 and out["climb_s"] > 0.0 and out["bounce_s"] > 0.0 and out["swing_s"] > 0.0
	_tut_run(Tutorial.SHAKE + Tutorial.SINK + 0.2)
	return out


## Poke one of the tutorial's buttons with a hand, then pull back.
func _tut_poke(id: String) -> bool:
	var t: Tutorial = m.tutorial
	if not t.buttons.has(id):
		return false
	var b: Dictionary = t.buttons[id]
	var f: Node3D = b["frame"]
	var away: Vector3 = f.global_transform * Vector3(b["x"], b["y"], 0.5)
	var on: Vector3 = f.global_transform * Vector3(b["x"], b["y"], 0.015 + Tutorial.BTN_D + 0.02)
	var n0 := t.presses
	t.fake_hands = [away, on]
	t.update(DT, now)
	now += DT
	t.fake_hands = [away, away]
	t.update(DT, now)
	now += 0.35
	while t.looking >= 0.0:
		NameCheck.ready()
		t.update(DT, now)
		now += DT
	t.fake_hands = []
	return t.presses == n0 + 1


## The tutorial (the first time, after the rules): you fall into the room, the
## voice when you land, NAME (poked keys and a computer's keys), COLOR, CONTINUE,
## the WARDROBE with its arrows, START, the elevator out of the room and through
## the dark to over the spawn (the room closes and goes, the dark turns into
## the sky), the drop; then never again. SKIP; a player who had a name (only
## the last wall); holding on in the elevator (it lets go); on a computer.
func _tutorial_check() -> Dictionary:
	var t: Tutorial = m.tutorial
	var w: Wardrobe = m.wardrobe
	var ph: Phys = m.level.phys
	var res := {}
	m.profile_path = "user://selftest_profile.cfg"
	var was_mode: String = m.mode
	var was_named: bool = m.has_saved_name
	var was_name: String = P.pname
	var was_color: int = P.color_idx
	m.mode = "vrsim"
	m.sim_step = Callable()
	m.profile.set_value("tutorial", "done", false)
	m.has_saved_name = false
	P.pname = "YOU"
	P.set_color(0)
	_reset(_open(Vector3(2, 1.5, 9)))
	_steps(0.5, func(_t): pass)
	var snow: Node3D = m.level.snowfall
	var snow_on: bool = snow != null and snow.visible
	# the rules agreed (the wardrobe closes): the tutorial
	res["needed"] = m.tutorial_needed()
	m._on_room_exit(false)
	res["starts_after_rules"] = t.active and t.phase == "fall"
	res["falls_in"] = P.head.distance_to(Tutorial.ROOM + Vector3(0, Tutorial.FALL_Y, Tutorial.FALL_Z)) < 0.05
	res["walls"] = ",".join(t.walls.map(func(x): return x["id"]))
	res["no_snow_inside"] = snow == null or not snow.visible
	res["dark_around"] = t.void_ball != null and t.void_mat.albedo_color.a == 1.0
	_tut_run(2.0)
	res["landed_on_grass"] = absf(P.head.y - Tutorial.ROOM.y - 0.75) < 0.2 and P.vel.length() < 0.2
	res["voice"] = t.voiced and t.voice.stream != null and t.voice.stream.get_length() > 4.0 and t.phase == "walls"
	# NAME: nothing typed (no), poked keys, a computer's keys, DEL, ENTER
	res["typing"] = t.typing()
	_tut_poke("ENTER")
	res["empty_name_stays"] = float(t._find("name")["t0"]) < 0.0
	var poked := 0
	for id in ["K:S", "K:H", "K:R", "K:O"]:
		poked += int(_tut_poke(id))
	for kc in [KEY_O, KEY_M, KEY_X, KEY_BACKSPACE, KEY_Y]:
		t.key(kc)
	res["typed"] = t.typed
	res["keys_poked"] = poked
	var nw: Dictionary = t._find("name")
	var nnode: Node3D = nw["node"]
	_tut_poke("ENTER")
	var cfg := ConfigFile.new()
	res["name_saved"] = P.pname == "SHROOMY" and m.has_saved_name and cfg.load(m.profile_path) == OK \
		and cfg.get_value("player", "name", "") == "SHROOMY"
	res["not_typing_after"] = not t.typing()
	var seen := {"shake": 0.0, "low": 0.0}
	_tut_run(Tutorial.SHAKE + Tutorial.SINK + 0.2, func(_t):
		seen["shake"] = maxf(seen["shake"], absf(nnode.position.x))
		seen["low"] = minf(seen["low"], nnode.position.y))
	res["name_wall_shakes_sinks_goes"] = seen["shake"] > 0.02 and seen["low"] < -Tutorial.H and t._find("name").is_empty() \
		and ph.cy[nw["col"]] < -1000.0
	# COLOR
	_tut_poke("C3")
	res["color_picked"] = P.color_idx == 3 and is_equal_approx((t.buttons["C3"]["mesh"] as Node3D).scale.x, 1.15)
	_tut_poke("OK")
	_tut_run(Tutorial.SHAKE + Tutorial.SINK + 0.2)
	res["color_wall_goes"] = t._find("color").is_empty() and cfg.load(m.profile_path) == OK and int(cfg.get_value("player", "color", -1)) == 3
	# CONTINUE TUTORIAL: the lessons (V2.0.1), played for real
	_tut_poke("CONTINUE")
	res["lessons_start"] = t.phase == "lessons" and t.lesson == 0 and t.buttons.has("SKIP_move") \
		and t.guide != null and t.guide_bubble.text == Tutorial.LESSONS[0]["tip"]
	_tut_run(Tutorial.SHAKE + Tutorial.SINK + 0.2)
	res["lesson_walls"] = ",".join(t.walls.map(func(x): return x["id"]))
	res["lessons"] = _tut_lessons()
	res["continue"] = t.active and t.phase == "wardrobe" and t.walls.is_empty() and t.buttons.has("WARDROBE") \
		and t.top_text.text.begins_with("Click WARDROBE") and t.lessons_done == Tutorial.LESSONS.size()
	# (to the crate, for the wardrobe and the elevator)
	_place(Tutorial.ROOM + Tutorial.CRATE_START, 0.0)
	_tut_run(0.6)
	# the WARDROBE, with arrows (the menu's, then the cosmetics')
	_tut_poke("WARDROBE")
	res["wardrobe_opens"] = w.active and w.guide and w.view == "menu"
	res["menu_arrows"] = w.guide_nodes.has("menu") and w.guide_nodes["menu"].visible and not w.guide_nodes["cosmetics"].visible
	var texts: Array = []
	for g in w.guide_nodes:
		for l in (w.guide_nodes[g] as Node).find_children("*", "Label3D", true, false):
			texts.append((l as Label3D).text)
	res["arrow_texts"] = texts.size()
	_tap_key(w, "COSMETICS")
	res["cosmetics_arrows"] = w.view == "cosmetics" and w.guide_nodes["cosmetics"].visible \
		and not w.guide_nodes["menu"].visible
	_tap_key(w, "BACK")
	_tap_key(w, "EXIT")
	res["start_button"] = not w.active and not w.guide and t.phase == "start" and t.buttons.has("START") \
		and not t.buttons.has("WARDROBE") and t.top_text.text == "Press START"
	# START: the elevator
	var room_cols: Array = Array(t.room_cols) + [t.front["col"], t.crate["col"]]
	var fnode: Node3D = t.front["node"]
	_tut_poke("START")
	_tut_run(0.1)
	res["elevator_comes"] = t.phase == "car" and t.car != null and P.room_mode and P.pinned \
		and P.head.distance_to(t.car_pos + Vector3(0, Tutorial.CAR_HEAD, 0)) < 0.05
	var sp: Vector3 = m.level.spawn
	var ride := {"off": 0.0, "last": P.pin_at, "front_low": 0.0, "front_back": -99.0, "a_mid": -1.0, "room_gone_s": -1.0}
	_tut_run(3.0 + t.ride_time + 0.05, func(_t):
		if t.phase != "car":
			return
		ride["off"] = maxf(ride["off"], P.head.distance_to(ride["last"]))
		ride["last"] = P.pin_at
		if is_instance_valid(fnode) and t.room != null:
			ride["front_low"] = minf(ride["front_low"], fnode.position.y)
			if ride["front_low"] < -Tutorial.H:
				ride["front_back"] = maxf(ride["front_back"], fnode.position.y)
		if t.room == null and ride["room_gone_s"] < 0.0:
			ride["room_gone_s"] = t.car_pos.distance_to(t.path[0])
		if ride["a_mid"] < 0.0 and t.car_t - 3.0 >= t.ride_time * 0.5:
			ride["a_mid"] = t.void_mat.albedo_color.a)
	res["held_in_the_elevator"] = ride["off"] < 0.01
	res["front_opens_then_closes"] = ride["front_low"] < -Tutorial.H and ride["front_back"] > -0.05
	res["room_goes"] = t.room == null and t.room_cols.is_empty() and room_cols.all(func(c): return ph.cy[c] < -1000.0)
	res["room_gone_after_m"] = snappedf(ride["room_gone_s"], 0.1)
	res["dark_mid_ride"] = snappedf(ride["a_mid"], 0.01)
	res["ride_s"] = snappedf(3.0 + t.ride_time, 0.1)
	var dp: Vector3 = m.level.drop_spot()
	res["stops_over_spawn"] = t.phase == "drop" and Vector2(t.car_pos.x - dp.x, t.car_pos.z - dp.z).length() < 0.01 \
		and absf(t.car_pos.y - m.ground_y(dp.x, dp.z) - Tutorial.DROP_ABOVE) < 0.01
	res["sky_back"] = t.void_ball == null and t.void_mat.albedo_color.a < 0.01
	res["on_your_feet"] = not P.room_mode and not P.pinned
	# the floor opens: you fall onto the spawn, and that's it (never again)
	_tut_run(3.0)
	res["fell_onto_spawn"] = not t.active and Vector2(P.head.x - dp.x, P.head.z - dp.z).length() < 1.5 and P.head.y < m.ground_y(P.head.x, P.head.z) + 1.2
	res["done_saved"] = cfg.load(m.profile_path) == OK and bool(cfg.get_value("tutorial", "done", false))
	res["elevator_gone"] = t.car == null and t.car_parts.is_empty()
	res["snow_back"] = snow == null or snow.visible == snow_on
	m._on_room_exit(false)
	res["only_once"] = not t.active and not m.tutorial_needed()
	# a save from before the lessons (done, no version): the new one, once
	var cfg_old := ConfigFile.new()
	cfg_old.load(m.profile_path)
	res["saved_version"] = int(cfg_old.get_value("tutorial", "version", 0)) == Tutorial.VERSION
	m.profile.set_value("tutorial", "version", 1)
	res["old_save_gets_new_one"] = m.tutorial_needed()
	m.profile.set_value("tutorial", "version", Tutorial.VERSION)
	# the elevator's way clear of the island (its middle; the car is 2.2 x 2.6 x 2.2)
	var clear := 1e9
	var s := 0.0
	while s <= t.path_len:
		var p: Vector3 = t._path_at(s) + Vector3(0, Tutorial.CAR.y * 0.5, 0)
		clear = minf(clear, ph.sdf(p.x, p.y, p.z, ph.gather(p.x, p.y, p.z, 4.0)))
		s += 0.25
	res["way_clear_m"] = snappedf(clear, 0.01)
	# (its half: 1.1 wide, 1.3 high)
	res["way_clear"] = clear > 1.3
	res["path"] = str(t.path.map(func(v): return Vector3(snappedf(v.x, 0.1), snappedf(v.y, 0.1), snappedf(v.z, 0.1))))
	# a player who had a name: only CONTINUE / SKIP; SKIP: straight to the island
	m.profile.set_value("tutorial", "done", false)
	t.start()
	res["named_only_choice"] = ",".join(t.walls.map(func(x): return x["id"])) == "choice,move,jump,climb,bounce,swing"
	_tut_run(2.0)
	_tut_poke("SKIP")
	res["skip"] = not t.active and t.room == null and P.needs_spawn and not m.tutorial_needed()
	_tut_run(0.5)
	res["skip_to_island"] = P.head.y < 20.0 and not P.needs_spawn
	# holding on in the elevator: after a bit it lets go of you anyway
	m.profile.set_value("tutorial", "done", false)
	t.start()
	_tut_run(2.0)
	_tut_poke("CONTINUE")
	_tut_run(Tutorial.SHAKE + Tutorial.SINK + 0.2)
	# SKIP LESSON: on to the next one, standing at its start
	_tut_poke("SKIP_move")
	_tut_run(0.3)
	res["skip_lesson"] = t.lesson == 1 and t.lessons_done == 0 \
		and Vector2(P.head.x - Tutorial.ROOM.x, P.head.z - Tutorial.ROOM.z).distance_to(Vector2(0.0, Tutorial.LESSONS[1]["start"].z)) < 0.6
	t.lessons_now_done()
	_place(Tutorial.ROOM + Tutorial.CRATE_START, 0.0)
	_tut_run(0.6)
	t.wardrobe_closed()
	_tut_poke("START")
	_tut_run(3.0 + t.ride_time + 0.05)
	var cols: Array = t.car_parts.filter(func(p): return int(p["col"]) >= 0).map(func(p): return int(p["col"]))
	res["walls_solid_at_stop"] = cols.size() == 5
	var held := P.head
	for i in range(int((Tutorial.LET_GO + 0.3) / DT)):
		t.update(DT, now)
		now += DT
	res["lets_go"] = t.let_go and cols.all(func(c): return ph.cy[c] < -1000.0)
	# (you, still hanging on the whole time)
	for i in range(int(6.5 / DT)):
		t.update(DT, now)
		now += DT
	res["done_anyway"] = not t.active and held.distance_to(P.head) < 0.01
	# on a computer: you fall in, land, and SKIP sends you to the spawn
	m.profile.set_value("tutorial", "done", false)
	var was_desk_test: bool = m.desk_test
	m.mode = "desktop"
	m.desk_test = true
	P.spawn_point = sp
	P.start_desktop()
	m.desk = {"fwd": 0.0, "strafe": 0.0, "jump": false, "sprint": false, "reach": false, "yaw": 0.0, "pitch": -0.08}
	t.start()
	res["desk_falls_in"] = absf(P.desk_body.y + VRPlayer.DESK_EYE - Tutorial.ROOM.y - Tutorial.FALL_Y) < 0.05
	for i in range(int(2.0 / DT)):
		m.step(DT, now)
		now += DT
	res["desk_lands"] = t.voiced and P.head.y < Tutorial.ROOM.y + 1.0 and P.head.y > Tutorial.ROOM.y
	res["desk_typing"] = t.typing() == (not m.has_saved_name)
	_tut_poke("SKIP")
	for i in range(int(1.0 / DT)):
		m.step(DT, now)
		now += DT
	res["desk_skip_to_spawn"] = not t.active and P.head.distance_to(sp) < 3.0
	m.desk_test = was_desk_test
	# tidy up
	m.mode = was_mode
	_reset(_open(Vector3(2, 1.5, 9)))
	m.has_saved_name = was_named
	P.pname = was_name
	P.set_color(was_color)
	m.profile.set_value("tutorial", "done", true)
	m.profile.set_value("tutorial", "version", Tutorial.VERSION)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	return res


## The spawn mirror: when it renders, that its eye camera maps the glass onto
## the texture exactly (flipped), that a point in the room appears where the
## eye sees its reflection, and that it is solid and blocks bot paths.
func _mirror_check() -> Dictionary:
	var mir: Mirror = m.spawn_mirror
	var res := {}
	var xf := mir.global_transform
	var r := xf.basis.x
	var u := xf.basis.y
	var n := xf.basis.z
	var c := xf.origin
	res["live_behind"] = mir.update([c - n * 1.5], n)
	res["live_far"] = mir.update([c + n * 15.0], -n)
	res["live_looking_away"] = mir.update([c + n * 4.0], n)
	var eye := c + n * 1.7 + r * 0.4 - u * 0.2
	res["live_in_front"] = mir.update([eye], -n)
	var cam: Camera3D = mir.cams[0]
	var size := Vector2(mir.vps[0].size)
	var tl := cam.unproject_position(c - r * mir.half.x + u * mir.half.y) / size
	var br := cam.unproject_position(c + r * mir.half.x - u * mir.half.y) / size
	res["glass_top_left_on_tex"] = [snappedf(tl.x, 0.001), snappedf(tl.y, 0.001)]
	res["glass_bottom_right_on_tex"] = [snappedf(br.x, 0.001), snappedf(br.y, 0.001)]
	var worst := 0.0
	for p in [c + n * 0.9 - r * 0.3 + u * 0.25, c + n * 2.5 + r * 1.1 - u * 0.6, c + n * 0.3 + r * 0.05]:
		var s := (eye - c).dot(n)
		var dp: float = (p - c).dot(n)
		var mirrored: Vector3 = p - n * (2.0 * dp)
		var on_glass := eye + (mirrored - eye) * (s / (s + dp))
		var uq := ((on_glass - c).dot(r) + mir.half.x) / (2.0 * mir.half.x)
		var vq := (mir.half.y - (on_glass - c).dot(u)) / (2.0 * mir.half.y)
		var seen := cam.unproject_position(p) / size
		worst = maxf(worst, Vector2(seen.x - (1.0 - uq), seen.y - vq).length() * size.y)
	res["reflection_err_px"] = snappedf(worst, 0.01)
	res["body_hidden_from_eyes"] = (m.camera.cull_mask & Mirror.BODY_LAYER) == 0 and P.body_mesh.layers == Mirror.BODY_LAYER
	res["mirror_sees_body_not_glass"] = (cam.cull_mask & Mirror.BODY_LAYER) != 0 and (cam.cull_mask & Mirror.EYES_ONLY) == 0
	var blocked := 0
	var nav: Nav = m.level.nav
	for ei in range(nav.e_from.size()):
		if nav.e_cost[ei] == INF:
			blocked += 1
	res["bot_edges_blocked"] = blocked
	# reach into the glass: the hand stops on it
	_place(c + n * 0.75, atan2(n.x, n.z))
	var target := c - n * 0.15 + r * 0.2
	P.hands[1].local = P.rig_basis.inverse() * (target - P.rig_pos)
	for i in range(6):
		P.update_vr(DT, now)
		now += DT
	res["hand_stops_on_glass"] = P.hands[1].contact and P.hands[1].col == mir.collider
	res["hand_gap_cm"] = snappedf(((P.hands[1].pos - c).dot(n) - VRPlayer.HAND_R) * 100.0, 0.1)
	mir.update([c + n * 50.0], -n)
	return res


## The bug report: stand near the edge of the violet cap (underside y 4.2,
## top 4.9, radius 1.5), reach one hand over the rim to just under it, pull
## that hand up through the cap, hold, then pump it up and down. Counts touch
## spam and records how far/fast the body gets thrown.
func _under_cap_check(hand_i: int) -> Dictionary:
	var res := {}
	var free := _open(Vector3.ZERO)
	var cx := free.x
	var cz := free.z
	var violet: int = m.level.phys.add_ellipsoid(Vector3(cx, 4.2, cz), Vector3(1.5, 0.7, 1.5), "cap", 1.0)
	var side := 1.0 if hand_i == 1 else -1.0
	# crouch near the edge toward +x (right hand) or -x (left hand), facing -Z,
	# so a hand can reach over the rim and right under the cap
	var top_y := 4.2 + 0.7 * sqrt(1.0 - (1.2 / 1.5) * (1.2 / 1.5))
	_place(Vector3(cx + side * 1.2, top_y + 0.62, cz), 0.0)
	var o := P.head_local
	var other := 1 - hand_i
	P.hands[other].local = o + Vector3(-side * 0.25, -0.58, -0.1)
	P.hands[hand_i].local = o + Vector3(side * 0.05, -0.58, -0.1)
	_steps(1.0, func(_t): pass)
	var head0 := P.head
	var keys := [
		[0.0, Vector3(side * 0.05, -0.58, -0.1)],  # on the cap top
		[0.25, Vector3(side * 0.5, -0.5, -0.1)],   # out past the rim
		[0.5, Vector3(side * 0.5, -1.25, -0.1)],   # down below the rim
		[0.75, Vector3(side * 0.2, -1.25, -0.1)],  # in, under the cap
		[1.0, Vector3(side * 0.2, 0.45, -0.1)],    # pull straight up through it, overhead
		[1.8, Vector3(side * 0.2, 0.45, -0.1)],    # hold
	]
	var phase := {"contacts": P.stat_contacts, "taps": P.stat_taps, "dust": P.stat_dust}
	var st := {"max_speed": 0.0, "max_rise": 0.0, "max_step": 0.0, "min_cap_gap": 1e9}
	var last := [P.head]
	var ph: Phys = m.level.phys
	var track := func(_t: float) -> void:
		st["max_speed"] = maxf(st["max_speed"], P.vel.length())
		st["max_rise"] = maxf(st["max_rise"], P.head.y - head0.y)
		st["min_cap_gap"] = minf(st["min_cap_gap"], ph.sdf_one(violet, P.head.x, P.head.y, P.head.z))
		st["max_step"] = maxf(st["max_step"], P.head.distance_to(last[0]))
		last[0] = P.head
	_steps(1.8, func(t):
		var k := 0
		while k < keys.size() - 2 and t > keys[k + 1][0]:
			k += 1
		var a: Array = keys[k]
		var b: Array = keys[k + 1]
		var f := clampf((t - a[0]) / maxf(b[0] - a[0], 1e-4), 0.0, 1.0)
		P.hands[hand_i].local = o + (a[1] as Vector3).lerp(b[1], f)
		track.call(t))
	res["pull_up"] = {"touches": P.stat_contacts - phase["contacts"], "taps": P.stat_taps - phase["taps"], "dust": P.stat_dust - phase["dust"],
		"hand_stuck_under": P.hands[hand_i].pos.y < 4.2, "hand_contact": P.hands[hand_i].contact}
	phase = {"contacts": P.stat_contacts, "taps": P.stat_taps, "dust": P.stat_dust}
	# pump the hand between under-the-rim and up-through-the-cap, 2x a second
	_steps(2.0, func(t):
		var f := 0.5 - 0.5 * cos(t * TAU * 2.0)
		P.hands[hand_i].local = o + Vector3(side * 0.2, -1.25 + 1.7 * f, -0.1)
		track.call(t))
	res["pump"] = {"touches": P.stat_contacts - phase["contacts"], "taps": P.stat_taps - phase["taps"], "dust": P.stat_dust - phase["dust"]}
	# let go with both hands (raise them) and see where you end up
	P.hands[0].local = o + Vector3(-0.3, 0.3, -0.1)
	P.hands[1].local = o + Vector3(0.3, 0.3, -0.1)
	_steps(1.5, func(t): track.call(t))
	res["max_rise_m"] = snappedf(st["max_rise"], 0.01)
	res["max_speed"] = snappedf(st["max_speed"], 0.01)
	res["max_head_jump_per_frame_m"] = snappedf(st["max_step"], 0.001)
	# head centre to cap surface; under HEAD_R (0.2) means the head sank into the cap
	res["closest_head_to_cap_m"] = snappedf(st["min_cap_gap"], 0.001)
	res["not_thrown_or_stuck"] = float(st["max_speed"]) < 9.0 and float(st["min_cap_gap"]) > 0.15 and float(st["max_step"]) < 0.25
	for h in P.hands:
		P.let_go_of(violet)
	ph.park(violet)
	return res


## Falling into the void: harmless in free play; during a round it knocks you
## out (IT passes on, you rank last, and a spore round with no spores left ends).
func _void_check() -> Dictionary:
	var g: Game = m.game
	var res := {}
	var dt := 1.0 / 60.0
	var drop := func() -> void:
		# fall far below the islands, as if off the edge (then let the respawn
		# back to the meadow happen)
		P.needs_spawn = false
		P.rig_pos = Vector3(0.0, -40.0, 0.0) - P.rig_basis * P.head_local
		P.vel = Vector3.ZERO
		for h in P.hands:
			h.contact = false
		P.update_vr(DT, now)
		now += DT
		P.update_vr(DT, now)
		now += DT
	var run_until_play := func() -> void:
		for i in range(400):
			g.update(dt, now)
			now += dt
			if g.state == "play":
				break
	g.set_human(true)
	# free play: you just pop back in
	drop.call()
	res["free_play_still_in"] = P.alive and not P.ghost
	# tag, with you as IT: falling knocks you out and someone else becomes IT
	g.mode_idx = 0
	g.start_countdown()
	run_until_play.call()
	for e in g.ents:
		e.it = false
	P.it = true
	drop.call()
	var it_count := 0
	for e in g.ents:
		if e.it:
			it_count += 1
	res["tag_fell_out"] = not P.alive and P.out_how == "fell" and P.ghost
	res["tag_it_passed_on"] = it_count == 1 and not P.it
	# a bot falling in the same round is out too (and stays hidden)
	var b: Bot = m.bots[0]
	b.pos = Vector3(b.pos.x, -30.0, b.pos.z)
	b.update(dt, now)
	res["bot_fell_out"] = not b.alive and b.out_how == "fell" and not b.visible
	g.timer = 0.01
	g.update(dt, now)
	var last: Dictionary = g.results[g.results.size() - 1] if g.results.size() > 0 else {}
	var me_row := -1
	for i in range(g.results.size()):
		if g.results[i]["me"]:
			me_row = i
	res["fallen_rank_below_standing"] = me_row >= g.results.size() - 2 and String(g.results[me_row]["stat"]).ends_with("fell")
	res["results_tail"] = last.get("stat", "")
	# spore tag: if the only spore carrier falls, the clean ones win
	g.mode_idx = 1
	g.start_countdown()
	run_until_play.call()
	var carrier = null
	for e in g.ents:
		if e.infected:
			carrier = e
	if carrier != null and carrier.is_bot:
		carrier.pos = Vector3(carrier.pos.x, -30.0, carrier.pos.z)
		carrier.update(dt, now)
	elif carrier == P:
		drop.call()
	res["spores_gone_round_ends"] = g.state == "results"
	g.set_human(false)
	return res


## The Modmenu (X, mods only): a player gets nothing; a MODERATOR's X tap
## opens it (X with A or B doesn't: those are the console and the role
## giver), PLATFORMS (a held grip puts a platform under the hand that holds
## you up), FLY (a held trigger flies you where the hand points), GHOSTFUZZ
## (then A hides you), NOCLIP (no falling, and you glide through things); and
## everything's off again once the role is gone.
func _mod_check() -> Dictionary:
	var res := {}
	var mm: ModMenu = m.modmenu
	var r: Roles = m.roles
	r.is_owner = false
	r.role = {}
	var run := func(frames: int, each := Callable()) -> void:
		for i in range(frames):
			if each.is_valid():
				each.call()
			mm.update(DT, now)
			P.update_vr(DT, now)
			now += DT
	var idx := func(id: String) -> int:
		for i in range(mm.buttons.size()):
			if mm.buttons[i]["id"] == id:
				return i
		return -1
	var poke := func(id: String) -> void:
		var b: MeshInstance3D = mm.buttons[idx.call(id)]["mesh"]
		var aim_at := func() -> void:
			var face: Vector3 = b.global_position + mm.panel.global_transform.basis.z * (ModMenu.BTN_D * 0.5 + 0.02)
			P.hands[1].local = P.rig_basis.inverse() * (face - P.rig_pos)
		run.call(4, aim_at)
		P.hands[1].local = P.head_local + Vector3(0.3, -0.5, 0.05)
		run.call(4)
	var tap := func(keys: Dictionary) -> void:
		mm.fake = keys
		run.call(3)
		mm.fake = {}
		run.call(2)
	res["four_toggles"] = mm.full and mm.buttons.map(func(b): return b["id"]) == ["platforms", "fly", "ghost", "noclip"]
	_place(_open(Vector3(2, 0.9, 9)), 0.0)
	P.hands[0].local = P.head_local + Vector3(-0.1, -0.3, -0.3)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.78, -0.2)
	run.call(60)
	tap.call({"0:ax_button": true})
	res["no_modmenu_for_players"] = not mm.open and not mm.panel.visible
	r.role = {"role": "MODERATOR"}
	tap.call({"0:ax_button": true})
	res["not_until_equipped"] = not mm.open
	# equipped on the MOD BOARD
	m.vents.set_modmenu(true)
	tap.call({"0:ax_button": true, "1:ax_button": true})
	res["x_and_a_is_not_the_modmenu"] = not mm.open
	tap.call({"0:ax_button": true, "1:by_button": true})
	res["x_and_b_is_not_the_modmenu"] = not mm.open
	tap.call({"0:ax_button": true})
	res["x_tap_opens_it"] = mm.open and mm.panel.visible and m.ui.hide_watch
	tap.call({"0:ax_button": true})
	res["x_tap_again_closes_it"] = not mm.open and not mm.panel.visible
	tap.call({"0:ax_button": true})
	# FLY: hold the right trigger, pointing straight ahead (-Z)
	poke.call("fly")
	res["fly_on"] = mm.fly and mm.buttons[idx.call("fly")]["label"].text == "FLY: ON"
	var start := P.head
	mm.fake = {"1:trigger": 1.0}
	run.call(90)
	mm.fake = {}
	res["fly_goes_where_you_point"] = start.z - P.head.z > 5.0 and absf(P.head.y - start.y) < 0.3
	poke.call("fly")
	# PLATFORMS: hold the left grip in mid-air and push down on it
	poke.call("platforms")
	res["platforms_on"] = mm.platforms
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.6, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.2, 0.2, -0.2)
	_place(_open(Vector3(0, 6.0, 12)), 0.0)
	mm.fake = {"0:grip": 1.0}
	run.call(1)
	res["platform_appears"] = mm.plat_on[0] and mm.plat_mesh[0].visible
	var y0 := P.head.y
	run.call(60)
	res["platform_holds_you_up"] = absf(P.head.y - y0) < 0.15 and P.hands[0].contact and P.hands[0].col == mm.plat_col[0]
	mm.fake = {}
	run.call(2)
	res["platform_goes_on_release"] = not mm.plat_on[0] and not P.hands[0].contact
	# GHOSTFUZZ: from here now (then A hides you)
	_place(_open(Vector3(2, 0.9, 9)), 0.0)
	P.hands[0].local = P.head_local + Vector3(-0.1, -0.3, -0.3)
	run.call(30)
	poke.call("ghost")
	res["ghostfuzz_on"] = m.vents.ghost_on and mm.is_on("ghost")
	run.call(30)
	poke.call("ghost")
	res["ghostfuzz_off"] = not m.vents.ghost_on
	# NOCLIP: no falling, and a held trigger glides you right through the climbing cube
	poke.call("noclip")
	res["noclip_on"] = mm.noclip and P.noclip
	var solid_: Vector3 = Vector3(8.6, 0.9, -2.2)
	_place(solid_ + Vector3(0, 0.3, 4.0), 0.0)
	var hy := P.head.y
	run.call(60)
	res["noclip_no_falling"] = absf(P.head.y - hy) < 0.05
	var lst: PackedInt32Array = m.level.phys.gather(solid_.x, solid_.y, solid_.z, 4.0)
	var deepest := [1e9]
	mm.fake = {"1:trigger": 1.0}
	run.call(80, func() -> void:
		deepest[0] = minf(deepest[0], m.level.phys.sdf(P.head.x, P.head.y, P.head.z, lst)))
	mm.fake = {}
	res["noclip_through_things"] = deepest[0] < -0.2 and P.head.z < solid_.z - 2.0
	poke.call("noclip")
	res["noclip_off"] = not mm.noclip and not P.noclip
	# taken off on the MOD BOARD: the menu closes and everything turns off (GHOSTFUZZ too), X does nothing
	poke.call("fly")
	poke.call("ghost")
	var was_on: bool = mm.fly and m.vents.ghost_on
	m.vents.set_modmenu(false)
	run.call(2)
	res["taking_it_off_turns_all_off"] = was_on and not mm.open and not mm.fly and not m.vents.ghost_on and P.fly_dir == Vector3.ZERO
	tap.call({"0:ax_button": true})
	res["x_does_nothing_once_off"] = not mm.open
	# equipped again, then no role any more: all off, menu closed, taken off
	m.vents.set_modmenu(true)
	tap.call({"0:ax_button": true})
	poke.call("fly")
	r.role = {}
	run.call(2)
	m.vents.update(DT, now)
	res["role_gone_all_off"] = not mm.open and not mm.fly and not mm.platforms and not mm.noclip and P.fly_dir == Vector3.ZERO \
		and not m.vents.modmenu_on
	mm.fake.clear()
	_place(_open(Vector3(2, 0.9, 9)), 0.0)
	run.call(2)
	return res


## Glowshrooms: grab one, eat it, and get pulled into three weird places
## (with the body left behind at home), then come back to normal.
func _glow_check() -> Dictionary:
	var res := {}
	var gl: Glowshrooms = m.glowshrooms
	var st := {"max_y": -1e9, "away": 0}
	var run := func(frames: int, each := Callable()) -> void:
		for i in range(frames):
			if each.is_valid():
				each.call()
			if P.room_mode:
				P.update_room(DT, now)
			else:
				P.update_vr(DT, now)
			gl.update(DT, now)
			st["max_y"] = maxf(st["max_y"], P.head.y)
			if gl.away:
				st["away"] += 1
			now += DT
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.78, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.4, -0.3)
	_place(Vector3(2, 0.95, 9), 0.0)
	run.call(30)
	var s: Dictionary = gl.shrooms[0]
	s["alive"] = true
	s["node"].visible = true
	s["pos"] = P.hands[1].pos - Vector3(0, 0.1, 0)
	run.call(3)
	res["grabbed"] = gl.held[1] == 0
	run.call(30, func() -> void: P.hands[1].local = P.head_local + Vector3(0.0, -0.1, 0.0))
	res["ate_it"] = gl.eaten == 1 and gl.tripping
	P.hands[1].local = P.head_local + Vector3(0.25, -0.4, -0.3)
	var home := P.head
	var body_home := P.body_pos
	var body_stayed := [true]
	var drift := {"max": 0.0, "pin": Vector3.ZERO, "was_away": false}
	var t0 := now
	run.call(int(50.0 / DT), func() -> void:
		if gl.away and P.body_pos.distance_to(body_home) > 0.5:
			body_stayed[0] = false
		# walk around the real room while away: the head must stay put
		P.head_local = Vector3(sin((now - t0) * 2.0) * 0.6, 1.6, cos((now - t0) * 1.3) * 0.6 - 0.6) if gl.away else Vector3(0, 1.6, 0)
		if gl.away and P.pinned:
			if not drift["was_away"]:
				drift["pin"] = P.head
			drift["max"] = maxf(drift["max"], P.head.distance_to(drift["pin"]))
		drift["was_away"] = gl.away)
	P.head_local = Vector3(0, 1.6, 0)
	res["stays_floating_in_place_cm"] = snappedf(drift["max"] * 100.0, 0.1)
	res["weird_places_visited"] = gl.visits
	res["was_far_away"] = st["max_y"] > 800.0
	res["seconds_away"] = snappedf(st["away"] * DT, 0.1)
	res["body_stayed_home"] = body_stayed[0]
	res["back_home_m"] = snappedf(P.head.distance_to(home), 0.01)
	res["vision_and_color_back"] = not gl.tripping and gl.red == 0.0 and gl.tint == 0.0 and P.hand_mat.albedo_color.is_equal_approx(P.color)
	res["music_tracks_loaded"] = gl.tracks.size()
	res["music_played_in_places"] = gl.heard.keys()
	res["music_stopped_at_home"] = not gl.music.playing
	# the Gear Void: you land on the blue grid and can run about on it
	P.hands[0].local = P.head_local + Vector3(-0.22, -0.8, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.22, -0.8, -0.2)
	gl.here = Glowshrooms.VOID
	gl._go_away(Glowshrooms.VOID)
	var floor_y: float = gl.places[Glowshrooms.VOID].global_position.y
	run.call(int(1.5 / DT))
	res["void_stands_on_grid_m"] = snappedf(P.head.y - floor_y, 0.01)
	var v0 := P.head
	run.call(int(2.5 / DT), func() -> void:
		var a := _run_path(now, 0.0)
		var b := _run_path(now, 0.5)
		P.hands[0].local = Vector3(-0.22, a.y, a.x)
		P.hands[1].local = Vector3(0.22, b.y, b.x))
	res["void_ran_m"] = snappedf(Vector2(P.head.x - v0.x, P.head.z - v0.z).length(), 0.1)
	res["void_free_not_pinned"] = not P.pinned and not P.room_mode
	res["void_music_playing"] = gl.music.playing and gl.music.stream == gl.tracks[Glowshrooms.VOID]
	gl._go_home()
	gl.away = false
	return res


## The pickaxe: grab it, drop it, dig 5 times into the Meadow's rocky
## underside, climb into the red room, and get close to the black fuzz.
func _mine_check() -> Dictionary:
	var res := {}
	var mn: Mining = m.mining
	var ph: Phys = m.level.phys
	var crashes := [0]
	var real_crash: Callable = mn.crash_fn
	mn.crash_fn = func() -> void: crashes[0] += 1
	var t_idx := Time.get_ticks_usec()
	mn._finish_index()
	res["index_wait_ms"] = snappedf((Time.get_ticks_usec() - t_idx) / 1000.0, 0.1)
	res["rock_triangles"] = mn.rock_tris.size() / 3
	var run := func(frames: int) -> void:
		for i in range(frames):
			P.update_vr(DT, now)
			mn.update(DT, now)
			now += DT
	# wherever you dig (steep sides up by the grass, or right at the bottom),
	# the room fits wholly inside the island
	var o := Mining.ISLAND_ROCK * 13
	var rc0 := Vector3(ph.cx[Mining.ISLAND_ROCK], ph.cy[Mining.ISLAND_ROCK], ph.cz[Mining.ISLAND_ROCK])
	var worst_fit := -INF
	var walls := 0
	var probes := 0
	for yy in [-2.8, -4.0, -6.0, -9.0, -12.0, -15.0, -16.6]:
		for az in range(0, 360, 30):
			var ey: float = yy - rc0.y
			var rr: float = ph.cp[o] * sqrt(maxf(0.0, 1.0 - pow(ey / ph.cp[o + 1], 2.0)))
			var pp := Vector3(rc0.x + sin(deg_to_rad(az)) * rr, yy, rc0.z + cos(deg_to_rad(az)) * rr)
			var nn := ph.normal_at(Mining.ISLAND_ROCK, pp.x, pp.y, pp.z)
			mn._place_room(pp, nn)
			worst_fit = maxf(worst_fit, mn._room_clearance(mn.room_c))
			probes += 1
			if mn.door_local.y > -1.0:
				walls += 1
	res["rooms_fit_everywhere_m"] = snappedf(-worst_fit, 0.01)
	res["dig_spots_tried"] = probes
	res["wall_doorways"] = walls
	# grab it with grip, carry it, let go: it drops and lands on the ground
	P.hands[0].local = P.head_local + Vector3(-0.2, -0.78, -0.2)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.45, -0.35)
	_place(Vector3(2, 0.95, 9), 0.0)
	run.call(10)
	mn.held = -1
	mn.pick.global_transform = Transform3D(Basis.IDENTITY, P.hands[1].pos + Vector3(0, 0, 0.15))
	mn.fake["1:grip"] = 0.0
	run.call(3)
	res["not_grabbed_without_grip"] = mn.held == -1
	mn.fake["1:grip"] = 1.0
	run.call(3)
	res["grabbed_with_grip"] = mn.held == 1
	P.hands[1].local = P.head_local + Vector3(0.3, 0.1, -0.4)
	run.call(20)
	res["follows_hand_cm"] = snappedf(mn.pick.global_position.distance_to(P.hands[1].pos) * 100.0, 0.1)
	mn.fake["1:grip"] = 0.0
	run.call(int(2.0 / DT))
	res["dropped"] = mn.held == -1
	res["landed_on_ground"] = mn.resting and absf(mn.pick.global_position.y) < 0.15
	# swings at the underside of the Meadow, under the spawn side
	# (-- --side digs into the steep side just under the grass instead)
	var c := Vector3(0.8, -3.6, 22.9) if "--side" in OS.get_cmdline_user_args() else Vector3(0, -11.26, 18)
	var n := Vector3.UP
	for i in range(3):
		n = ph.normal_at(Mining.ISLAND_ROCK, c.x, c.y, c.z)
		c -= n * ph.sdf_one(Mining.ISLAND_ROCK, c.x, c.y, c.z)
	mn.cool = 0.0
	res["slow_push_ignored"] = not mn._swing(c + n * 0.8, c + n * 0.795, DT)
	res["pulling_out_ignored"] = not mn._swing(c - n * 0.8, c + n * 0.8, DT)
	var t_hit := Time.get_ticks_usec()
	res["first_swing_hit"] = mn._swing(c + n * 0.8, c - n * 0.8, DT)
	res["first_hit_ms"] = snappedf((Time.get_ticks_usec() - t_hit) / 1000.0, 0.1)
	res["look_vs_collider_cm"] = snappedf(ph.sdf_one(Mining.ISLAND_ROCK, mn.spot.x, mn.spot.y, mn.spot.z) * 100.0, 0.1)
	res["room_inside_rock_m"] = snappedf(-mn._room_clearance(mn.room_c), 0.01)
	res["door"] = "floor" if mn.door_local.y < -1.0 else "wall"
	res["not_open_after_1"] = not mn.opened
	var radii := [mn.hole_mat.get_shader_parameter("hole").w]
	var hits := 1
	while not mn.opened and hits < 10:
		mn.cool = 0.0
		var off := Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
		if mn._swing(c + n * 0.8 + off, c - n * 0.8 + off, DT):
			hits += 1
			radii.append(mn.hole_mat.get_shader_parameter("hole").w)
	res["hits_to_open"] = hits
	res["hole_grows"] = radii
	res["rock_shows_hole"] = mn.solid_mi.material_override == mn.hole_mat
	# the tunnel and room are hollow now, the rock around the hole isn't
	var ax: Vector3 = (mn.door_pos - mn.spot).normalized()
	var tun := 1e9
	for k in range(11):
		var q: Vector3 = mn.spot.lerp(mn.door_pos, k / 10.0)
		tun = minf(tun, ph.sdf(q.x, q.y, q.z, ph.gather(q.x, q.y, q.z, 0.2)))
	res["tunnel_clear_m"] = snappedf(tun, 0.01)
	var rc: Vector3 = mn.room_c
	res["room_clear_m"] = snappedf(ph.sdf(rc.x, rc.y, rc.z, ph.gather(rc.x, rc.y, rc.z, 0.2)), 0.01)
	var side := ax.cross(Vector3.UP).normalized()
	var beside: Vector3 = mn.spot + side * 2.0 - n * 0.4
	res["rock_beside_still_solid"] = ph.sdf(beside.x, beside.y, beside.z, ph.gather(beside.x, beside.y, beside.z, 0.2)) < 0.0
	# climb in: in the tunnel nothing happens...
	P.hands[0].local = P.head_local + Vector3(-0.25, -0.2, -0.3)
	P.hands[1].local = P.head_local + Vector3(0.25, -0.2, -0.3)
	_place(mn.spot.lerp(mn.door_pos, 0.4), 0.0)
	var inside := [true]
	for i in range(int(1.5 / DT)):
		P.update_vr(DT, now)
		mn.update(DT, now)
		now += DT
	res["no_crash_in_tunnel"] = crashes[0] == 0
	# ...in the room you stay inside it, and getting close to the fuzz crashes
	_place(rc + Vector3(0, -0.4, 0), 0.0)
	var room_inv := Transform3D(mn.room_basis, rc).affine_inverse()
	for i in range(int(1.0 / DT)):
		mn.fuzz_t = 0.0 # keep the fuzz still, away from the door
		P.update_vr(DT, now)
		var l := room_inv * P.head
		if absf(l.x) > Mining.ROOM_HALF.x or absf(l.y) > Mining.ROOM_HALF.y or absf(l.z) > Mining.ROOM_HALF.z:
			inside[0] = false
		now += DT
	res["player_stays_in_room"] = inside[0]
	# hold the fuzz still on the floor for the next bit
	mn.fuzz_to = mn.fuzz_from
	var fz: Vector3 = mn.fuzz_from
	res["fuzz_feet_on_floor_cm"] = snappedf((fz.y - mn.fuzz_lift - (rc.y - Mining.ROOM_HALF.y)) * 100.0, 0.1)
	res["fuzz_is_black"] = (mn.fuzz.material_override as StandardMaterial3D).albedo_color == Color.BLACK
	res["fuzz_stays_off_the_door"] = Vector2(fz.x - mn.door_pos.x, fz.z - mn.door_pos.z).length() > 1.5
	var step_near := func(head: Vector3) -> void:
		mn.fuzz_t = 0.0
		_place(head, 0.0)
		P.update_vr(DT, now)
		mn.update(DT, now)
		now += DT
	step_near.call(fz + (rc - fz).normalized() * 1.6 + Vector3(0, 0.3, 0))
	res["no_crash_1_6m_away"] = crashes[0] == 0
	step_near.call(fz + Vector3(0, 0.6, 0))
	res["crash_when_close"] = crashes[0] == 1 and mn.crashed
	res["index_ms"] = mn.index_ms
	# done: the real hook goes back (the Hollow One's ending, tested last)
	mn.crash_fn = real_crash
	return res


func _place(head_world: Vector3, yaw: float) -> void:
	P.needs_spawn = false
	P.yaw = yaw
	P.rig_basis = Basis(Vector3.UP, yaw)
	P.rig_pos = head_world - P.rig_basis * P.head_local
	P.vel = Vector3.ZERO
	P.reset_hands()
	P.hist_n = 0


## Puts both hands 10 cm into a surface (the tallest crystal, or the Great
## Shroom stem), holds them still for a second and returns how far the head dropped.
func _slide_check(on_crystal: bool) -> float:
	var ph: Phys = m.level.phys
	var face_point := Vector3(0, 3.5, -1.9)
	var out_dir := Vector3(0, 0, 1)
	if on_crystal:
		var best := -1
		for i in range(ph.count):
			if ph.cmat[i] == "crystal" and (best < 0 or ph.cbr[i] > ph.cbr[best]):
				best = i
		var o := best * 13
		var az := Vector3(ph.cp[o + 10], ph.cp[o + 11], ph.cp[o + 12])
		var hz := ph.cp[o + 2] + ph.cp[o + 3]
		out_dir = Vector3(az.x, 0, az.z).normalized()
		face_point = Vector3(ph.cx[best], ph.cy[best] + 0.6, ph.cz[best]) + az * hz
	P.head_local = Vector3(0, 1.6, 0)
	P.head_basis_local = Basis.IDENTITY
	var head := face_point + out_dir * 0.95
	_place(head, atan2(out_dir.x, out_dir.z))
	P.hands[0].local = Vector3(-0.18, 1.6, -1.05)
	P.hands[1].local = Vector3(0.18, 1.6, -1.05)
	_steps(0.15, func(_t): pass)
	var y0 := P.head.y
	_steps(1.0, func(_t): pass)
	return y0 - P.head.y


func _run_path(t: float, phase: float) -> Vector2:
	var period := 0.5
	var u := fposmod(t / period + phase, 1.0)
	if u < 0.5:
		var k := u / 0.5
		return Vector2(-0.55 + 0.75 * k, 0.6)
	var k2 := (u - 0.5) / 0.5
	return Vector2(0.2 - 0.75 * k2, 0.6 + sin(k2 * PI) * 0.3)


func _climb_hand(t: float, phase: float) -> Vector2:
	var u := fposmod(t / 0.9 + phase, 1.0)
	if u < 0.5:
		var k := u / 0.5
		return Vector2(-1.05, 1.9 - 0.85 * k)
	var k2 := (u - 0.5) / 0.5
	if k2 < 0.2:
		return Vector2(-1.05 + (k2 / 0.2) * 0.35, 1.05)
	if k2 < 0.8:
		return Vector2(-0.7, 1.05 + ((k2 - 0.2) / 0.6) * 0.85)
	return Vector2(-0.7 - ((k2 - 0.8) / 0.2) * 0.35, 1.9)


## Feeds controller poses through XR trackers exactly the way Godot's OpenXR
## module publishes them (grip_pose action -> "grip" pose on "left_hand" /
## "right_hand", head on "head"/"default") and checks the in-game hands follow.
func _xr_check() -> Dictionary:
	var conf := XRPose.XR_TRACKING_CONFIDENCE_HIGH
	var head := XRPositionalTracker.new()
	head.name = &"head"
	head.type = XRServer.TRACKER_HEAD
	var trk: Array[XRControllerTracker] = []
	for side in range(2):
		var t := XRControllerTracker.new()
		t.name = &"left_hand" if side == 0 else &"right_hand"
		t.type = XRServer.TRACKER_CONTROLLER
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == 0 else XRPositionalTracker.TRACKER_HAND_RIGHT
		trk.append(t)
	XRServer.add_tracker(head)
	for t in trk:
		XRServer.add_tracker(t)
	var res := {}
	# phase 1: hands waving above the head (never touching anything)
	P.spawn_point = _open(Vector3(2, 1.5, 9))
	P.needs_spawn = true
	P.vel = Vector3.ZERO
	var max_err := 0.0
	var max_ctrl_err := 0.0
	var tracked_frames := 0
	var moved := 0.0
	var first := Vector3.ZERO
	for i in range(240):
		var t := i * DT
		head.set_pose(&"default", Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), Vector3.ZERO, Vector3.ZERO, conf)
		var lp := Vector3(-0.3 + 0.12 * sin(t * 6.0), 1.85 + 0.1 * cos(t * 6.0), -0.3)
		var rp := Vector3(0.3 + 0.12 * cos(t * 5.0), 1.9 + 0.08 * sin(t * 5.0), -0.35)
		var lb := Basis.from_euler(Vector3(0.4 * sin(t * 2.0), 0.3, 0.2))
		var rb := Basis.from_euler(Vector3(-0.3, -0.25 * cos(t * 2.0), -0.1))
		trk[0].set_pose(&"grip", Transform3D(lb, lp), Vector3.ZERO, Vector3.ZERO, conf)
		trk[1].set_pose(&"grip", Transform3D(rb, rp), Vector3.ZERO, Vector3.ZERO, conf)
		P.read_xr()
		P.update_vr(DT, now)
		now += DT
		if i == 60:
			first = P.hands[1].pos
		if i > 60:
			moved = maxf(moved, P.hands[1].pos.distance_to(first))
			var poses := [Transform3D(lb, lp), Transform3D(rb, rp)]
			for s in range(2):
				var h: VRPlayer.Hand = P.hands[s]
				var pose: Transform3D = poses[s]
				if h.tracked:
					tracked_frames += 1
				if not h.contact:
					var expect := P.rig_pos + P.rig_basis * (pose.origin + pose.basis * VRPlayer.HAND_OFFSET)
					max_err = maxf(max_err, h.pos.distance_to(expect))
				var c: XRController3D = m.controllers[s]
				max_ctrl_err = maxf(max_ctrl_err, c.transform.origin.distance_to(pose.origin))
	res["hands_tracked_frames"] = tracked_frames
	res["pose_used"] = [String(P.hands[0].pose_name), String(P.hands[1].pose_name)]
	res["max_hand_error_m"] = snappedf(max_err, 0.0001)
	res["right_hand_travel_m"] = snappedf(moved, 0.01)
	res["controller_nodes_tracking"] = [m.controllers[0].get_has_tracking_data(), m.controllers[1].get_has_tracking_data()]
	res["max_controller_node_error_m"] = snappedf(max_ctrl_err, 0.0001)
	res["camera_follows_head"] = m.camera.transform.origin.distance_to(Vector3(0, 1.6, 0)) < 0.001
	# phase 2: run using nothing but controller poses
	P.spawn_point = _open(Vector3(2, 1.5, 9))
	P.needs_spawn = true
	P.vel = Vector3.ZERO
	for i in range(90):
		head.set_pose(&"default", Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), Vector3.ZERO, Vector3.ZERO, conf)
		trk[0].set_pose(&"grip", Transform3D(Basis.IDENTITY, Vector3(-0.22, 0.6, -0.2)), Vector3.ZERO, Vector3.ZERO, conf)
		trk[1].set_pose(&"grip", Transform3D(Basis.IDENTITY, Vector3(0.22, 0.6, -0.2)), Vector3.ZERO, Vector3.ZERO, conf)
		P.read_xr()
		P.update_vr(DT, now)
		now += DT
	var start := P.head
	for i in range(270):
		var t := i * DT
		var a := _run_path(t, 0.0)
		var b := _run_path(t, 0.5)
		head.set_pose(&"default", Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), Vector3.ZERO, Vector3.ZERO, conf)
		trk[0].set_pose(&"grip", Transform3D(Basis.IDENTITY, Vector3(-0.22, a.y, a.x)), Vector3.ZERO, Vector3.ZERO, conf)
		trk[1].set_pose(&"grip", Transform3D(Basis.IDENTITY, Vector3(0.22, b.y, b.x)), Vector3.ZERO, Vector3.ZERO, conf)
		P.read_xr()
		P.update_vr(DT, now)
		now += DT
	res["run_via_controllers_dz"] = snappedf(P.head.z - start.z, 0.01)
	# phase 3: a tracker that only reports the aim/default pose still drives the hand
	trk[0].invalidate_pose(&"grip")
	trk[0].set_pose(&"default", Transform3D(Basis.IDENTITY, Vector3(-0.3, 1.9, -0.3)), Vector3.ZERO, Vector3.ZERO, conf)
	P.read_xr()
	res["fallback_pose"] = String(P.hands[0].pose_name)
	res["fallback_tracked"] = P.hands[0].tracked
	XRServer.remove_tracker(head)
	for t in trk:
		XRServer.remove_tracker(t)
	return res


## (build 84) The 64 CONTROLLER: who may have it, and really playing both games
## with it: a robot that only has the stick and A, like you.
func _tv_check() -> Dictionary:
	seed(7) # (the same roads and bombs every time)
	var res := {}
	var v: Vents = m.vents
	var t: TVGames = m.tv_games
	var g: Gifts = m.gifts
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_tv.cfg"
	var was := Roles.test_owner_id
	var was_p := Roles.test_pickles_id
	# --- nobody else: not a mod, not another owner, not the NonSaver
	Roles.test_owner_id = "AAAAAAAAAAAAAAAAAAAA"
	Roles.test_pickles_id = "BBBBBBBBBBBBBBBBBBBB"
	m.roles.role = {"role": "MODERATOR"}
	res["not_for_mods"] = not v.pad_ok() and v.mod_ok()
	v.set_item(Pad64.ITEM)
	v.update(DT, now)
	res["taken_off_them"] = v.item == ""
	m.nonsaver = true
	res["not_for_the_nonsaver"] = not v.pad_ok()
	m.nonsaver = false
	m.roles.role = {}
	Roles.test_pickles_id = m.identity.id
	res["pickles_has_it"] = v.pad_ok() and not v.gift_box_ok()
	Roles.test_pickles_id = "BBBBBBBBBBBBBBBBBBBB"
	# --- the owner (their ID, their name, the OWNER badge)
	Roles.test_owner_id = m.identity.id
	P.pname = "BOSSY"
	P.owned = PackedStringArray(["owner_badge"])
	m.roles.refresh()
	res["owner_has_it"] = v.pad_ok() and v.gift_box_ok()
	# --- the presents: not yet, then there, two of them
	res["presents_there"] = g.here()
	_reset(m.level.spawn)
	m.mode = "vrsim"
	v.enter()
	res["not_on_the_board_yet"] = not v.buttons.has(Pad64.ITEM) and not v.buttons.has(GiftLooks.GIFT_BOX)
	g.pretend = true
	g.update(DT, now)
	res["presents_there"] = g.boxes.size() == 2 and g.boxes[0]["name"] == "FIN" and g.boxes[1]["name"] == "PICKLES"
	# your hand comes down on one
	var hit := func(i: int) -> void:
		var c: Vector3 = (g.boxes[i]["node"] as Node3D).global_position + Vector3(0, Gifts.SIZE.y, 0)
		for k in range(12):
			now += DT
			v.fake_hands = [Vector3(0, -50, 0), c + Vector3(0, 0.5 - k * 0.05, 0)]
			g.update(DT, now)
	# somebody else's: it only shakes
	Roles.test_owner_id = "AAAAAAAAAAAAAAAAAAAA"
	hit.call(1)
	res["not_yours_shakes"] = float(g.boxes[1]["open"]) < 0.0 and float(g.boxes[1]["shake"]) > 0.0 and v.item == "" and not g.opened(Pad64.ITEM)
	Roles.test_owner_id = m.identity.id
	# (build 100) the owner's openings are only tests: what they opened before
	# is closed again, nothing's saved, and the present shuts by itself
	P.owned.append("horns")
	P.set_hat("horns")
	m.save_shop()
	m.profile.set_value("gifts", Pad64.ITEM, true)
	g.tidied = false
	now += 1.0
	g.update(DT, now)
	res["opened_before_is_closed_again"] = not m.profile.has_section("gifts") and not g.opened(Pad64.ITEM) and not v.special_ids().has(Pad64.ITEM) and float(g.boxes[1]["open"]) < 0.0
	hit.call(1)
	now += 1.0
	hit.call(0)
	res["a_test_opens_it"] = float(g.boxes[0]["open"]) >= 0.0 and float(g.boxes[1]["open"]) >= 0.0 and g.got(Pad64.ITEM) and v.item == "" and P.hat == GiftLooks.GIFT_BOX
	m.save_shop()
	var saved := ConfigFile.new()
	saved.load(m.profile_path)
	res["a_test_isnt_saved"] = not saved.has_section("gifts") and not (saved.get_value("shop", "owned") as PackedStringArray).has(GiftLooks.GIFT_BOX) and saved.get_value("shop", "hat") == "horns" \
		and not g.opened(Pad64.ITEM) and not g.opened(GiftLooks.GIFT_BOX)
	v.fake_hands = [Vector3(0, -50, 0), Vector3(0, -50, 0)]
	for i in range(int(7.0 / DT)):
		now += DT
		g.update(DT, now)
	res["a_test_shuts_again"] = g.boxes.all(func(b: Dictionary) -> bool: return float(b["open"]) < 0.0 and (b["tag"] as Node3D).visible and not ((b["node"] as Node3D).get_node("inside") as Node3D).visible)
	hit.call(1)
	res["and_opens_again"] = float(g.boxes[1]["open"]) >= 0.0
	# (from here on the owner stands in for somebody whose openings count)
	g.count_me = true
	g.tried.clear()
	g.paper = null
	v.set_item("")
	P.owned = PackedStringArray(Array(P.owned).filter(func(q: String) -> bool: return q != GiftLooks.GIFT_BOX))
	P.set_hat("")
	g.load_into(v.hall)
	now += 1.0
	hit.call(1)
	res["pickles_present_opens"] = float(g.boxes[1]["open"]) >= 0.0 and v.item == "" and g.opened(Pad64.ITEM) and g.paper != null
	now += 1.0
	hit.call(0)
	res["fins_present_opens"] = float(g.boxes[0]["open"]) >= 0.0 and P.hat == GiftLooks.GIFT_BOX and P.role_cap_node is GiftLooks.Hat and g.opened(GiftLooks.GIFT_BOX)
	res["then_on_the_board"] = v.buttons.has(GiftLooks.GIFT_BOX) and not v.buttons.has(Pad64.ITEM)
	# after the 31st: nobody gets anything by itself. One you haven't opened
	# still waits for you, the opened one's gone, and other people see none
	g.pretend = false
	var keep_off: float = m.identity.time_offset
	m.identity.time_offset = Gifts.until_here() + 86400.0 - Time.get_unix_time_from_system()
	res["january_all_opened_all_gone"] = not g.here() and g.got(Pad64.ITEM) and g.got(GiftLooks.GIFT_BOX)
	m.profile.set_value("gifts", Pad64.ITEM, false)
	res["january_unopened_not_on_the_board"] = not g.got(Pad64.ITEM) and not v.special_ids().has(Pad64.ITEM)
	res["january_unopened_still_waits"] = g.there(Pad64.ITEM) and not g.there(GiftLooks.GIFT_BOX)
	Roles.test_owner_id = "AAAAAAAAAAAAAAAAAAAA"
	res["january_none_for_others"] = not g.here()
	Roles.test_owner_id = m.identity.id
	m.profile.set_value("gifts", Pad64.ITEM, true)
	m.identity.time_offset = keep_off
	g.pretend = true
	# the bow on your own head: smack it, the lid pops open
	var hat := P.role_cap_node as GiftLooks.Hat
	v.fake_hands = []
	P.update_body()
	P.update_visuals()
	var at := hat.global_transform * GiftLooks.HIT_AT
	P.hands[1].pos = at
	P.hands[1].vel = Vector3(0, -2.5, 0)
	g._bows(DT, now)
	res["bow_pops_the_lid"] = hat.t >= 0.0
	for k in range(60):
		hat.step(DT, now)
	res["controller_springs_up"] = (hat.parts["jack"] as Node3D).visible and (hat.parts["pad"] as Node3D).position.y > 0.25 and (hat.parts["hinge"] as Node3D).rotation.x < -1.0
	for k in range(400):
		hat.step(DT, now)
	res["and_shuts_again"] = hat.t < 0.0 and not (hat.parts["jack"] as Node3D).visible
	for i in range(300):
		now += DT
		g.update(DT, now)
	res["confetti_gone"] = g.paper == null
	# --- (build 101) the controller's holder: grip takes it, let go and it's back
	var hd: PadHolder = v.holder
	v.fake_hands = [Vector3(0, -50, 0), Vector3(0, -50, 0)]
	hd.fake = [false, false]
	hd.step(now)
	res["its_in_its_holder"] = hd.visible and hd.pad.visible and v.item == ""
	res["the_holder_is_solid"] = float(_how_solid(hd, 0.10, 1e9)["off"]) < 0.06
	hd.fake = [false, true]
	hd.step(now)
	res["too_far_to_take"] = v.item == ""
	hd.fake = [false, false]
	hd.step(now)
	v.fake_hands[1] = hd.pad.global_position + Vector3(0.05, 0.05, 0)
	hd.fake = [false, true]
	hd.step(now)
	res["grip_takes_it"] = v.item == Pad64.ITEM and v.held is Pad64 and not hd.pad.visible
	now += 2.0
	hd.step(now)
	var kept := v.item == Pad64.ITEM
	hd.fake = [false, false]
	hd.step(now)
	now += 0.2
	hd.step(now)
	kept = kept and v.item == Pad64.ITEM
	now += 0.3
	hd.step(now)
	res["let_go_and_its_back"] = kept and v.item == "" and hd.pad.visible
	hd.fake = [false, true]
	hd.step(now)
	# --- the TV
	var tv: Vector3 = v.tv_screen.global_position
	var sit := func() -> void:
		P.rig_pos = tv + Vector3(-0.4, -0.15, 2.4) - P.rig_basis * P.head_local
		P.vel = Vector3.ZERO
		P._update_head()
	var frame := func(stick: Vector2, a := false, b := false) -> void:
		now += DT
		m.clock = now
		t.fake = {"stick": stick, "a": a, "b": b}
		if P.room_mode:
			P.update_room(DT, now)
		v.update(DT, now)
		t.update(DT, now)
	var tap := func(a: bool, b: bool) -> void:
		frame.call(Vector2.ZERO, a, b)
		frame.call(Vector2.ZERO, a, b)
		frame.call(Vector2.ZERO)
		frame.call(Vector2.ZERO)
	P.rig_pos = Vents.HALL + Vector3(-5.0, 0.9, 0) - P.rig_basis * P.head_local
	P._update_head()
	tap.call(true, false)
	res["too_far_from_the_tv"] = t.me == -1 and not t.on
	sit.call()
	frame.call(Vector2.ZERO)
	res["says_press_a"] = v.tv_label.text == "PRESS A TO PLAY"
	tap.call(true, false)
	res["a_starts"] = t.me == 0 and t.on and t.screen == TVGames.MENU and P.room_mode and t.blocks()
	res["games_on_the_tv"] = not v.tv_live and t.vp != null and (v.tv_screen.material_override as StandardMaterial3D).albedo_texture == t.vp.get_texture() and v.tv_label.text == "NOW PLAYING"
	# --- TURBO KART, driven by a robot
	res["kart_first"] = t.game == 0
	hd.fake = [false, false]
	tap.call(true, false)
	res["counts_down"] = t.screen == TVGames.COUNT and t.gt < 0.0
	# (a worn stick: a bit off to the side the whole time does nothing)
	while t.screen == TVGames.COUNT:
		frame.call(Vector2(0.17, -0.12))
	for i in range(40):
		frame.call(Vector2(0.17, -0.12))
	res["no_stick_drift"] = absf(float(t.ps[0]["yaw"])) < 0.0001 and v.item == Pad64.ITEM
	# (build 101) a click on the thumbstick: X and A move you, the stick does
	# nothing any more, and a trigger is the button. A click again: the stick
	var xa := func(n: int, stick: Vector2, x: bool, a: bool, trigger: bool, click: bool) -> void:
		for i in range(n):
			now += DT
			m.clock = now
			t.fake = {"stick": stick, "x": x, "a": a, "b": false, "trigger": trigger, "click": click}
			P.update_room(DT, now)
			t.update(DT, now)
	xa.call(3, Vector2.ZERO, false, false, false, true)
	xa.call(1, Vector2.ZERO, false, false, false, false)
	res["a_click_switches"] = t.by_buttons and bool(m.profile.get_value("tv", "xa", false))
	xa.call(40, Vector2(1, 0), false, false, false, false)
	res["the_stick_does_nothing_now"] = absf(float(t.ps[0]["yaw"])) < 0.0001
	xa.call(25, Vector2.ZERO, true, false, false, false)
	var left := float(t.ps[0]["yaw"])
	xa.call(40, Vector2.ZERO, false, true, false, false)
	res["x_left_a_right"] = left < -0.1 and float(t.ps[0]["yaw"]) > 0.1
	t.ps[0]["hearts"] = 1
	t.ps[0]["turbo"] = 0.0
	t.ps[0]["stun"] = 0.0
	xa.call(1, Vector2.ZERO, false, false, false, false)
	xa.call(2, Vector2.ZERO, false, false, true, false)
	res["the_trigger_is_the_turbo"] = float(t.ps[0]["turbo"]) > 1.0 and int(t.ps[0]["hearts"]) == 0
	xa.call(3, Vector2.ZERO, false, false, false, true)
	xa.call(1, Vector2.ZERO, false, false, false, false)
	res["a_click_again_the_stick"] = not t.by_buttons
	# a whole race: a good driver wins, somebody who doesn't steer doesn't
	var race := func(good: bool) -> Dictionary:
		tap.call(false, true)
		tap.call(true, false)
		while t.screen == TVGames.COUNT:
			frame.call(Vector2.ZERO)
		var off := 0.0
		while t.screen == TVGames.PLAY and t.gt < 130.0:
			var q := TVWorlds.robot(t.world, t.ps[0], t.gt)
			frame.call(q[0] if good else Vector2.ZERO, q[1] if good else false)
			off = maxf(off, absf(float(t.ps[0]["x"])))
		return {"place": t.ps[0]["place"], "time": t.ps[0]["score"], "over": t.screen == TVGames.OVER and t.winner == 3, "best": int(t.new_best), "widest": snappedf(off, 0.1)}
	var r1: Dictionary = race.call(true)
	res["race_robot"] = r1
	res["a_good_driver_wins"] = r1["over"] and int(r1["place"]) == 1 and int(r1["time"]) > 2500 and float(r1["widest"]) < 6.5
	res["best_time_saved"] = int(r1["best"]) == 1 and int(t.best[0]) == int(r1["time"]) and int(m.profile.get_value("tv", "kart", 0)) == int(r1["time"])
	for i in range(90):
		frame.call(Vector2.ZERO)
	tap.call(true, false)
	res["a_again"] = t.screen == TVGames.COUNT and int(t.ps[0]["score"]) == 0
	var r2: Dictionary = race.call(false)
	res["race_nobody_steering"] = r2
	res["not_steering_you_lose"] = r2["over"] and int(r2["place"]) == 4 and int(r2["time"]) > int(r1["time"]) and int(t.best[0]) == int(r1["time"])
	for i in range(90):
		frame.call(Vector2.ZERO)
	tap.call(false, true)
	res["b_menu"] = t.screen == TVGames.MENU and t.me == 0
	# --- SPACE BLASTER
	frame.call(Vector2(1, 0))
	frame.call(Vector2.ZERO)
	res["stick_picks_space_blaster"] = t.game == 1
	tap.call(true, false)
	# (always the same level here)
	(t.world as TVWorlds.Blaster).begin(7919, false)
	var shoot := func(stick: Vector2, fire: bool) -> void:
		frame.call(stick, fire)
	while t.screen == TVGames.COUNT:
		shoot.call(Vector2.ZERO, false)
	while t.screen == TVGames.PLAY and t.gt < 62.0:
		var q := TVWorlds.robot(t.world, t.ps[0], t.gt)
		shoot.call(q[0], true)
	var bl := t.world as TVWorlds.Blaster
	res["blaster_robot"] = {"score": t.ps[0]["score"], "seconds": snappedf(t.gt, 0.1), "hearts": t.ps[0]["hearts"], "bosses": bl.boss_gone.size() if bl else -1}
	res["you_can_be_good_at_shooting"] = int(t.ps[0]["score"]) >= 700
	res["the_boss_can_be_beaten"] = bl != null and bl.boss_gone.size() >= 1
	while t.screen == TVGames.PLAY and t.gt < 150.0:
		shoot.call(Vector2.ZERO, false)
	res["doing_nothing_you_lose"] = t.screen == TVGames.OVER and not bool(t.ps[0]["alive"]) and t.winner == 3
	res["blaster_best_saved"] = int(t.best[1]) == int(t.ps[0]["score"]) and int(m.profile.get_value("tv", "blaster", 0)) == int(t.best[1])
	# --- the other menus stay shut meanwhile, and B, B lets you walk again
	res["other_menus_wait"] = t.blocks()
	for i in range(90):
		frame.call(Vector2.ZERO)
	tap.call(false, true)
	tap.call(false, true)
	res["b_stops"] = t.me == -1 and not t.on and not P.room_mode and v.tv_live and v.tv_label.text != "NOW PLAYING" and t.vp == null
	res["menus_work_again"] = not t.blocks()
	for i in range(int(0.6 / DT)):
		frame.call(Vector2.ZERO)
	res["then_its_back_in_the_holder"] = v.item == "" and hd.pad.visible
	v.fake_hands = [Vector3(0, -50, 0), hd.pad.global_position]
	hd.fake = [false, true]
	hd.step(now)
	# putting it away while playing
	sit.call()
	tap.call(true, false)
	var again := t.me == 0
	hd.put_back()
	frame.call(Vector2.ZERO)
	res["put_away_stops"] = again and v.item == "" and t.me == -1 and v.tv_live and not P.room_mode
	hd.fake = [false, false]
	hd.step(now)
	v.fake_hands = [Vector3(0, -50, 0), hd.pad.global_position]
	hd.fake = [false, true]
	hd.step(now)
	res["and_out_again"] = v.item == Pad64.ITEM
	sit.call()
	tap.call(true, false)
	v.leave()
	res["leaving_stops"] = v.item == "" and t.me == -1 and not t.on and not P.room_mode and g.root == null
	# --- packets there and back
	t.game = 1
	t.ps[0]["x"] = -1.25
	t.ps[0]["score"] = 321
	t.ps[0]["got"] = [3, 500, 65000]
	var b := t.pack(1)
	res["packet"] = b.size() == TVGames.HEAD + 6 and b.decode_float(16) == -1.25 and b.decode_u16(28) == 321 and b.decode_u16(TVGames.HEAD + 4) == 65000
	# only those two IDs through the host
	var pp := {"pid": "CCCCCCCCCCCCCCCCCCCC", "pass_rtype": "MODERATOR"}
	m.net._apply_profile(pp, {"name": "SNEAKY", "item": Pad64.ITEM, "pk": true})
	res["host_says_no"] = pp["item"] == ""
	pp = {"pid": m.identity.id}
	m.net._apply_profile(pp, {"name": "BOSS", "item": Pad64.ITEM})
	res["host_says_yes"] = pp["item"] == Pad64.ITEM
	pp = {"pid": "CCCCCCCCCCCCCCCCCCCC"}
	m.net._apply_profile(pp, {"name": "SNEAKY", "hat": GiftLooks.GIFT_BOX})
	res["gift_box_only_fins"] = pp["hat"] == ""
	v.set_item("")
	P.set_hat("")
	P.owned = PackedStringArray()
	g.pretend = false
	t.fake = {}
	t.update(DT, now)
	v.fake_hands = []
	m.profile.erase_section("gifts")
	m.profile.erase_section("tv")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	Roles.test_owner_id = was
	Roles.test_pickles_id = was_p
	P.pname = "YOU"
	m.roles.refresh()
	return res


## (build 84) The TV in the vents, in a room: the owner hosts and is player 1,
## Pickles joins and is player 2, and a MODERATOR watches: all three see the
## same game. who: "boss", "pickles" or "watch".
func _mp15(who: String) -> Dictionary:
	var res := {}
	var net: Net = m.net
	var t: TVGames = m.tv_games
	var v: Vents = m.vents
	var names := {"boss": "BOSSY", "pickles": "PICKLER", "watch": "MODDY"}
	m.profile_path = "user://mp15_%s.cfg" % who
	# (who's who: everyone's told the two IDs through files, like the real ones
	# are in the game)
	var dir := "/tmp/mp15ids"
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "/" + who, FileAccess.WRITE)
	f.store_string(m.identity.id)
	f.close()
	_mp2_run(30.0, func() -> bool: return FileAccess.file_exists(dir + "/boss") and FileAccess.file_exists(dir + "/pickles") and FileAccess.file_exists(dir + "/watch"))
	_mp2_run(0.3)
	Roles.test_owner_id = FileAccess.get_file_as_string(dir + "/boss")
	Roles.test_pickles_id = FileAccess.get_file_as_string(dir + "/pickles")
	P.owned = PackedStringArray(["owner_badge"]) if who == "boss" else PackedStringArray()
	_mp2_setup(names[who], m.level.spawn + Vector3({"boss": 0.0, "pickles": 1.0, "watch": -1.0}[who], 0, 0))
	m.roles.refresh()
	if who == "boss":
		net.host_room(false)
		res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	else:
		var box := {"id": ""}
		res["sees_room"] = _mp2_run(40.0, func() -> bool:
			for e in net.room_list():
				if e[1]["name"] == "BOSSY's room":
					box["id"] = e[0]
					return true
			return false)
		if who == "watch":
			_mp2_run(2.0)
		net.join_room(box["id"])
	res["three_of_us"] = _mp2_run(50.0, func() -> bool: return net.in_room() and net.players.size() == 3)
	if not res["three_of_us"]:
		return res
	if who == "watch":
		# (a mod by hand: the host's list says so too in this test)
		m.roles.role = {"role": "MODERATOR"}
	if who == "boss":
		for s in net.players:
			if str(net.players[s]["name"]) == "MODDY":
				net.players[s]["pass_rtype"] = "MODERATOR"
	var sit := func(x: float) -> void:
		P.rig_pos = v.tv_screen.global_position + Vector3(x, -0.15, 2.3) - P.rig_basis * P.head_local
		P.vel = Vector3.ZERO
		P._update_head()
	v.enter()
	res["in_the_vents"] = v.inside
	sit.call({"boss": -0.6, "pickles": 0.6, "watch": 0.0}[who])
	t.fake = {"stick": Vector2.ZERO, "a": false, "b": false}
	if who != "watch":
		# (out of its holder)
		if who == "boss":
			m.gifts.tried[Pad64.ITEM] = true
		else:
			m.profile.set_value("gifts", Pad64.ITEM, true)
		# (the holder puts it there on the next frame)
		_mp2_run(0.3)
		v.fake_hands = [Vector3(0, -50, 0), v.holder.pad.global_position]
		v.holder.fake = [false, false]
		_mp2_run(0.2)
		v.holder.fake = [false, true]
		_mp2_run(0.2)
		res["out_of_the_holder"] = v.item == Pad64.ITEM
	_mp2_run(2.5)
	if who == "watch":
		var pads := 0
		for s in net.avatars:
			var av: RemoteAvatar = net.avatars[s]
			if av.item_node is Pad64 and av.visible:
				pads += 1
		res["sees_both_controllers"] = pads == 2
	var press := func(a: bool, b: bool) -> void:
		t.fake = {"stick": Vector2.ZERO, "a": a, "b": b}
		_mp2_run(0.12)
		t.fake = {"stick": Vector2.ZERO, "a": false, "b": false}
		_mp2_run(0.12)
	if who == "boss":
		press.call(true, false)
		res["player_1"] = t.me == 0 and t.on
		res["player_2_joins"] = _mp2_run(12.0, func() -> bool: return int(t.slots[1]) > 0)
		_mp2_run(1.5)
		press.call(true, false)
	else:
		res["tv_turns_on"] = _mp2_run(12.0, func() -> bool: return t.on and t.screen == TVGames.MENU and not v.tv_live)
		if who == "pickles":
			_mp2_run(1.0)
			press.call(true, false)
			res["player_2"] = t.me == 1
	# TURBO KART, both robots (Pickles' one never uses a turbo)
	res["round_starts"] = _mp2_run(12.0, func() -> bool: return t.screen == TVGames.PLAY and t.two)
	res["same_track"] = str([(t.world as TVWorlds.Kart).pts[100], (t.world as TVWorlds.Kart).things[5]]).md5_text().substr(0, 8) if t.world is TVWorlds.Kart else "?"
	var race := func() -> bool:
		if t.me >= 0 and t.world != null:
			var q := TVWorlds.robot(t.world, t.ps[t.me], t.gt)
			t.fake = {"stick": q[0], "a": bool(q[1]) and t.me == 0, "b": false}
		return t.screen == TVGames.OVER
	res["round_ends"] = _mp2_run(75.0, race)
	t.fake = {"stick": Vector2.ZERO, "a": false, "b": false}
	_mp2_run(0.8)
	res["race"] = [snappedf(float(t.ps[0]["y"]), 1.0), snappedf(float(t.ps[1]["y"]), 1.0), t.winner, t.seed_now]
	res["player_1_wins_the_race"] = t.winner == 0
	# then SPACE BLASTER: after 14 seconds nobody does anything any more
	if who == "boss":
		press.call(false, true)
		t.fake = {"stick": Vector2(1, 0), "a": false, "b": false}
		_mp2_run(0.12)
		t.fake = {"stick": Vector2.ZERO, "a": false, "b": false}
		_mp2_run(0.8)
		press.call(true, false)
	res["blaster_starts"] = _mp2_run(12.0, func() -> bool: return t.screen == TVGames.PLAY and t.game == 1)
	res["same_enemies"] = str((t.world as TVWorlds.Blaster).foe(30)).md5_text().substr(0, 8) if t.world is TVWorlds.Blaster else "?"
	var shoot := func() -> bool:
		if t.me >= 0 and t.world != null:
			var q := TVWorlds.robot(t.world, t.ps[t.me], t.gt)
			var busy := t.gt < (14.0 if t.me == 0 else 6.0)
			t.fake = {"stick": q[0] if busy else Vector2.ZERO, "a": busy, "b": false}
		return t.screen == TVGames.OVER
	res["blaster_ends"] = _mp2_run(90.0, shoot)
	t.fake = {"stick": Vector2.ZERO, "a": false, "b": false}
	_mp2_run(0.8)
	res["blaster"] = [int(t.ps[0]["score"]), int(t.ps[1]["score"]), t.winner, (t.world as TVWorlds.Blaster).gone.size() if t.world is TVWorlds.Blaster else -1]
	res["most_points_wins"] = t.winner == (0 if int(t.ps[0]["score"]) > int(t.ps[1]["score"]) else 1)
	# player 1 puts it away: LIVE: SPAWN is back for everyone
	if who == "boss":
		_mp2_run(1.0)
		v.holder.fake = [false, false]
		v.holder.put_back()
	res["live_again"] = _mp2_run(8.0, func() -> bool: return not t.on and v.tv_live and t.me == -1)
	res["can_move"] = not P.room_mode
	_mp2_run({"boss": 4.0, "pickles": 1.0, "watch": 2.0}[who])
	v.leave()
	net.leave("")
	_mp2_run(0.5)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	return res


func run(main) -> void:
	m = main
	P = m.player
	# your ID and role first (as at a real start), so the checks below can
	# play the owner without the start-up check undoing it
	m.identity.finish()
	m.roles.load_saved()
	m.ui.my_id = m.identity.id
	# (no tutorial popping up in the other checks: its own check turns it on)
	m.profile.set_value("tutorial", "done", true)
	m.profile.set_value("tutorial", "version", Tutorial.VERSION)
	# (no DEATH dream out of the blue in the glowshroom checks: its own check)
	m.death_dream.chance = 0.0
	var out := {}
	out["load_ms"] = m.level.load_ms
	out["colliders"] = m.level.phys.count
	out["nav_nodes"] = m.level.nav.n
	out["nav_edges"] = m.level.nav.e_to.size()
	# -- --only=NAME runs just one check (mine, shop, ...); basics: just the
	# ones without a name of their own
	var basics := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			var only := a.substr(7)
			var checks := {"sim": _sim_check, "sim1": _sim_check.bind(1), "sim2": _sim_check.bind(2), "mine": _mine_check, "shop": _shop_check, "combo": _combo_check, "hard": _hard_check, "sword": _sword_check, "hollow": _hollow_check, "xmas": _xmas_check, "newmap": _newmap_check, "startload": _startload_check, "hats": _hats_check, "swim": _swim_check, "craft": _craft_check, "missing": _missing_check, "tv": _tv_check, "rope": _rope_check, "console": _console_check, "budget": _budget_check, "testing": _testing_check, "desktop": _desktop_check, "net": _net_check,
				"mphost": _mp_host.bind(false), "mpjoin": _mp_join.bind(false), "mpprivhost": _mp_host.bind(true), "mpprivjoin": _mp_join.bind(true),
				"mp2host": _mp2_host, "mp2join": _mp2_join, "id": _id_check, "roles": _roles_check, "wardrobe": _wardrobe_check,
				"mp3host": _mp3_host, "mp3join": _mp3_join, "voice": _voice_check, "horror": _horror_check, "reach": _reach_check, "settings": _settings_check, "notalone": _notalone_check,
				"mp4host": _mp4_host, "mp4join": _mp4_join, "vents": _vents_check, "mp5host": _mp5_host, "mp5join": _mp5_join,
				"mod": _mod_check, "playfab": _playfab_check, "onlinesave": _onlinesave_check, "pclogin": _pclogin_check, "pcloginlive": _pclogin_live, "realpack": _realpack_check, "onlinelive": _onlinelive_check, "services": _services_check, "names": _names_check, "langs": _langs_check, "tied": _tied_check, "crowd": _crowd_check, "crowdrounds": _crowdrounds_check, "discord": _discord_check, "gus": _gus_check, "gusway": _gusway_check, "guslive": _guslive_check, "pflive": _playfab_live, "pfpasses": _pf_passes,
				"leaderboard": _leaderboard_check, "tutorial": _tutorial_check, "nonsaver": _nonsaver_check, "advmenu": _adv_check, "nsvents": _nsvents_check, "hammer": _hammer_check, "pickles": _pickles_check, "spirit": _spirit_check, "fin": _fin_check, "steamvr": _steamvr_check, "real": _real_check, "realrope": _realrope_check, "realsound": _realsound_check, "realeat": _realeat_check, "realfuzz": _realfuzz_check, "fuzz": _fuzz_check, "audio": _audio_check, "moves": _moves_check,
					"mp6host": _mp6_host, "mp6join": _mp6_join, "signedin": _signedin_check,
					"mp7host": _mp7_host, "mp7join": _mp7_join, "mp8host": _mp8_host, "mp8join": _mp8_join,
					"testplace": _testplace_check, "og": _og_check, "deathdream": _deathdream_check,
					"cc": _cc_check, "construction": _construction_check, "mineisland": _mine_island_check,
					"updatelog": _updatelog_check, "minetrap": _minetrap_check,
					"mp9host": _mp9_host, "mp9watch": _mp9_watch, "mp9snoop": _mp9_snoop, "updatelogonline": _updatelog_online,
					"devmenu": _devmenu_check, "mp10host": _mp10_host, "mp10dev": _mp10_dev, "mp10late": _mp10_late,
					"mp11pickles": _mp11_pickles, "mp11dev": _mp11_dev, "mp11other": _mp11_other,
					"updatelock": _updatelock_check, "objphys": _objphys_check, "unbans": _unbans_check,
					"mp12boss": _mp12_boss, "mp12play": _mp12_play, "mp12dev": _mp12_dev,
					"mp16host": _mp16_host, "mp16join": _mp16_join, "mp16friend": _mp16_friend, "mp17host": _mp17_host, "mp17dev": _mp17_dev, "mp17late": _mp17_late, "mp15boss": _mp15.bind("boss"), "mp15pickles": _mp15.bind("pickles"), "mp15watch": _mp15.bind("watch"), "mp13host": _mp13_host, "mp13fin": _mp13_fin, "mp13other": _mp13_other}
			if only == "basics":
				basics = true
				break
			# (several, one after the other: --only=vents,roles)
			for one in only.split(","):
				var got = await checks[one].call()
				print("SELFTEST_%s " % one.to_upper(), JSON.stringify(got))
			return

	# 1. idle
	_reset(_open(Vector3(2, 1.5, 9)))
	_steps(2.0, func(_t): pass)
	out["idle"] = {"headY": snappedf(P.head.y, 0.001), "contacts": [P.hands[0].contact, P.hands[1].contact], "vel": snappedf(P.vel.length(), 0.001)}

	# 2. run toward -Z
	_reset(_open(Vector3(2, 1.5, 9)))
	_steps(1.0, func(_t): pass)
	var start := P.head
	var stats := {"max": 0.0}
	_steps(3.0, func(t):
		var a := _run_path(t, 0.0)
		var b := _run_path(t, 0.5)
		P.hands[0].local = Vector3(-0.22, a.y, a.x)
		P.hands[1].local = Vector3(0.22, b.y, b.x)
		stats["max"] = maxf(stats["max"], Vector2(P.vel.x, P.vel.z).length()))
	out["run"] = {"dz": snappedf(P.head.z - start.z, 0.01), "dx": snappedf(P.head.x - start.x, 0.01), "maxSpeed": snappedf(stats["max"], 0.01)}

	# 3. jump: shove down, then yank up
	_reset(_open(Vector3(2, 1.5, 9)))
	P.hands[0].local = Vector3(-0.22, 0.75, -0.25)
	P.hands[1].local = Vector3(0.22, 0.75, -0.25)
	_steps(1.0, func(_t): pass)
	var y0 := P.head.y
	_steps(0.12, func(t):
		var k := minf(1.0, t / 0.12)
		P.hands[0].local.y = 0.75 - 0.35 * k
		P.hands[1].local.y = 0.75 - 0.35 * k)
	_steps(0.05, func(t):
		var k := minf(1.0, t / 0.05)
		P.hands[0].local.y = 0.4 + 0.5 * k
		P.hands[1].local.y = 0.4 + 0.5 * k)
	var launch_vy := P.vel.y
	var jstats := {"peak": P.head.y}
	_steps(1.2, func(_t): jstats["peak"] = maxf(jstats["peak"], P.head.y))
	out["jump"] = {"launchVy": snappedf(launch_vy, 0.01), "rise": snappedf(jstats["peak"] - y0, 0.01)}

	# 4. climb the Great Shroom stem hand over hand
	_reset(Vector3(0, 1.2, -0.85))
	_steps(1.0, func(_t): pass)
	var cy0 := P.head.y
	var cstats := {"max": cy0}
	_steps(5.0, func(t):
		var a := _climb_hand(t, 0.0)
		var b := _climb_hand(t, 0.5)
		P.hands[0].local = Vector3(-0.25, a.y, a.x)
		P.hands[1].local = Vector3(0.25, b.y, b.x)
		cstats["max"] = maxf(cstats["max"], P.head.y))
	out["climb"] = {"startY": snappedf(cy0, 0.01), "maxY": snappedf(cstats["max"], 0.01)}

	# 5. bounce on the pink cap at (-5.8, 5.2)
	_reset(Vector3(-5.8, 3.6, 5.2))
	var bstats := {"up": 0.0, "max": -1e9}
	_steps(2.5, func(_t):
		bstats["up"] = maxf(bstats["up"], P.vel.y)
		bstats["max"] = maxf(bstats["max"], P.head.y))
	out["bounce"] = {"maxUpVel": snappedf(bstats["up"], 0.01), "maxY": snappedf(bstats["max"], 0.01)}

	# 6. head rest with hands raised
	_reset(Vector3(10, 3, 14))
	P.hands[0].local = Vector3(-0.3, 2.0, 0)
	P.hands[1].local = Vector3(0.3, 2.0, 0)
	_steps(2.5, func(_t): pass)
	out["headRest"] = {"headY": snappedf(P.head.y, 0.001)}

	# 6b. ice: hands held still on a crystal slide down; on the stem they stay put
	out["slide"] = {"crystal_drop": snappedf(_slide_check(true), 0.01), "stem_drop": snappedf(_slide_check(false), 0.01)}

	# 7. timing: one player update while running
	_reset(_open(Vector3(2, 1.5, 9)))
	var t0 := Time.get_ticks_usec()
	_steps(3.0, func(t):
		var a := _run_path(t, 0.0)
		var b := _run_path(t, 0.5)
		P.hands[0].local = Vector3(-0.22, a.y, a.x)
		P.hands[1].local = Vector3(0.22, b.y, b.x))
	out["ms_per_player_update"] = snappedf((Time.get_ticks_usec() - t0) / 1000.0 / 270.0, 0.0001)
	print("SELFTEST_LOCO ", JSON.stringify(out))
	print("SELFTEST_XR ", JSON.stringify(_xr_check()))
	print("SELFTEST_WARDROBE ", JSON.stringify(_wardrobe_check()))
	print("SELFTEST_MIRROR ", JSON.stringify(_mirror_check()))
	print("SELFTEST_UNDERCAP ", JSON.stringify({"right": _under_cap_check(1), "left": _under_cap_check(0)}))
	print("SELFTEST_VOID ", JSON.stringify(_void_check()))
	print("SELFTEST_MOD ", JSON.stringify(_mod_check()))
	print("SELFTEST_GLOW ", JSON.stringify(_glow_check()))
	if basics:
		return
	print("SELFTEST_MINE ", JSON.stringify(_mine_check()))
	print("SELFTEST_SHOP ", JSON.stringify(_shop_check()))
	print("SELFTEST_COMBO ", JSON.stringify(_combo_check()))
	print("SELFTEST_HARD ", JSON.stringify(_hard_check()))
	print("SELFTEST_SWORD ", JSON.stringify(_sword_check()))
	print("SELFTEST_XMAS ", JSON.stringify(_xmas_check()))
	print("SELFTEST_ROPE ", JSON.stringify(_rope_check()))
	print("SELFTEST_MOVES ", JSON.stringify(_moves_check()))
	print("SELFTEST_CONSOLE ", JSON.stringify(_console_check()))
	print("SELFTEST_BUDGET ", JSON.stringify(_budget_check()))
	print("SELFTEST_TESTING ", JSON.stringify(_testing_check()))
	print("SELFTEST_DESKTOP ", JSON.stringify(_desktop_check()))
	print("SELFTEST_NET ", JSON.stringify(_net_check()))
	print("SELFTEST_ID ", JSON.stringify(_id_check()))
	print("SELFTEST_VOICE ", JSON.stringify(_voice_check()))
	print("SELFTEST_HORROR ", JSON.stringify(_horror_check()))
	print("SELFTEST_SETTINGS ", JSON.stringify(_settings_check()))
	print("SELFTEST_DEVMENU ", JSON.stringify(_devmenu_check()))
	print("SELFTEST_OBJPHYS ", JSON.stringify(_objphys_check()))
	print("SELFTEST_UNBANS ", JSON.stringify(_unbans_check()))
	print("SELFTEST_UPDATELOCK ", JSON.stringify(_updatelock_check()))
	print("SELFTEST_UPDATELOG ", JSON.stringify(_updatelog_check()))
	print("SELFTEST_MINETRAP ", JSON.stringify(_minetrap_check()))
	print("SELFTEST_NOTALONE ", JSON.stringify(_notalone_check()))
	print("SELFTEST_VENTS ", JSON.stringify(_vents_check()))
	print("SELFTEST_PLAYFAB ", JSON.stringify(_playfab_check()))
	print("SELFTEST_LEADERBOARD ", JSON.stringify(_leaderboard_check()))
	print("SELFTEST_ROLES ", JSON.stringify(_roles_check()))
	print("SELFTEST_TUTORIAL ", JSON.stringify(_tutorial_check()))
	print("SELFTEST_NONSAVER ", JSON.stringify(_nonsaver_check()))
	print("SELFTEST_ADVMENU ", JSON.stringify(_adv_check()))
	print("SELFTEST_NSVENTS ", JSON.stringify(_nsvents_check()))
	print("SELFTEST_HAMMER ", JSON.stringify(_hammer_check()))
	print("SELFTEST_PICKLES ", JSON.stringify(_pickles_check()))
	print("SELFTEST_SPIRIT ", JSON.stringify(_spirit_check()))
	print("SELFTEST_FIN ", JSON.stringify(_fin_check()))
	print("SELFTEST_STEAMVR ", JSON.stringify(_steamvr_check()))
	print("SELFTEST_REAL ", JSON.stringify(_real_check()))
	print("SELFTEST_REALROPE ", JSON.stringify(_realrope_check()))
	print("SELFTEST_REALSOUND ", JSON.stringify(_realsound_check()))
	print("SELFTEST_REALEAT ", JSON.stringify(_realeat_check()))
	print("SELFTEST_REALFUZZ ", JSON.stringify(_realfuzz_check()))
	print("SELFTEST_FUZZ ", JSON.stringify(_fuzz_check()))
	print("SELFTEST_AUDIO ", JSON.stringify(_audio_check()))
	print("SELFTEST_SIGNEDIN ", JSON.stringify(_signedin_check()))
	print("SELFTEST_TESTPLACE ", JSON.stringify(_testplace_check()))
	print("SELFTEST_OG ", JSON.stringify(_og_check()))
	print("SELFTEST_CC ", JSON.stringify(_cc_check()))
	print("SELFTEST_CONSTRUCTION ", JSON.stringify(_construction_check()))
	print("SELFTEST_MINEISLAND ", JSON.stringify(_mine_island_check()))

	print("SELFTEST_SIM ", JSON.stringify(_sim_check()))
	# last, as it breaks the world on purpose
	print("SELFTEST_HOLLOW ", JSON.stringify(_hollow_check()))
	m.game.stop_round(true)


## (part 1, part 2: half of the modes each, so they can run at the same time)
func _sim_check(part := 0) -> Dictionary:
	# 8. bot-only rounds of every mode
	var g: Game = m.game
	var sim := {}
	var dt := 1.0 / 60.0
	var frames := 0
	var tb := Time.get_ticks_usec()
	var worst := 0.0
	var all_done := true
	for mi in range(Game.MODES.size()):
		if part != 0 and (mi % 2 == 0) != (part == 1):
			continue
		g.mode_idx = mi
		g.stop_round(true)
		g.start_countdown()
		var jumps := 0
		var max_y := 0.0
		var name: String = Game.MODES[mi]["id"]
		var steps := int((float(Game.MODES[mi]["time"]) + 4.0) / dt)
		var done := false
		for s in range(steps):
			var f0 := Time.get_ticks_usec()
			Bot.replans_left = 2
			for b in m.bots:
				var was: bool = b.jumping
				b.update(dt, now)
				if b.jumping and not was:
					jumps += 1
				if b.active and b.alive:
					max_y = maxf(max_y, b.pos.y)
			Bot.separate(m.bots)
			g.update(dt, now)
			worst = maxf(worst, (Time.get_ticks_usec() - f0) / 1000.0)
			now += dt
			frames += 1
			if g.state == "results" and not done:
				done = true
				var res := []
				for r in g.results:
					res.append("%s:%s" % [r["name"], r["stat"]])
				sim[name] = {"elapsed": snappedf(g.elapsed, 0.1), "results": res, "feed": g.feed.duplicate(), "jumps": jumps, "maxY": snappedf(max_y, 0.1)}
		all_done = all_done and done
		if not done:
			sim[name] = {"notFinished": true, "state": g.state, "feed": g.feed.duplicate()}
	sim["every_round_ends"] = all_done
	sim["ms_per_bot_frame"] = snappedf((Time.get_ticks_usec() - tb) / 1000.0 / frames, 0.001)
	sim["worst_frame_ms"] = snappedf(worst, 0.01)
	if part == 1:
		return sim
	# regression: bots that melt in Lava Rise must be back (and visible) next round
	g.mode_idx = 3
	g.start_countdown()
	var melted := 0
	for s in range(int(150.0 / dt)):
		Bot.replans_left = 2
		for b in m.bots:
			b.update(dt, now)
		Bot.separate(m.bots)
		g.update(dt, now)
		now += dt
		melted = 0
		for b in m.bots:
			if b.active and not b.alive:
				melted += 1
		if melted >= 3 or g.state == "results":
			break
	g.next_mode(-3)
	g.start_countdown()
	var hidden := 0
	for b in m.bots:
		if b.active and not (b.alive and b.visible and b.shadow.visible and b.hand_nodes[0].visible):
			hidden += 1
	sim["lava_melted_before_reset"] = melted
	sim["bots_hidden_after_reset"] = hidden
	sim["all_back_after_a_lava_round"] = hidden == 0
	return sim


## (V2.8.0) DEV SETTINGS and the Developer menu (B): who gets it, the switch,
## B, the tabs, the mods, the Objects tab (pick, move, size, collisions,
## delete, undo, redo, physics, the room) and the info; the DEATH dream as a
## dev trip; hand panels always facing you.
func _devmenu_check() -> Dictionary:
	var res := {}
	var dm: DevMenu = m.devmenu
	var ob: DevObjects = dm.objects
	var st: Settings = m.settings
	var r: Roles = m.roles
	var ph: Phys = m.level.phys
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_profile.cfg"
	var keep_owner := r.is_owner
	var keep_dev := r.is_developer
	var keep_role: Dictionary = r.role
	m.profile.set_value("dev", "menu", false)
	if st.open:
		st.toggle()
	_reset(Vector3(2, 1.6, 9))
	var run := func(frames: int, each := Callable()) -> void:
		for i in range(frames):
			if each.is_valid():
				each.call()
			m.modmenu.update(DT, now)
			dm.update(DT, now)
			P.update_vr(DT, now)
			now += DT
	var tap_b := func(extra: Dictionary) -> void:
		var k := {"1:by_button": true}
		k.merge(extra)
		dm.fake = k
		run.call(2)
		dm.fake = {}
		run.call(2)
	var poke := func(id: String) -> void:
		var c: Dictionary = dm.by_id[id]
		var xf: Transform3D = dm.panel.global_transform
		dm.fake_hands = [Vector3(0, -100, 0), xf * Vector3(c["x"], c["y"], 0.01)]
		run.call(1)
		dm.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
		run.call(1)
		dm.fake_hands = []
	var type_in := func(box: String, v: float) -> void:
		dm.press(box)
		for ch in String.num(v, 2):
			dm.press("k_" + ch)
		dm.press("k_OK")
	# players: no DEV SETTINGS, and B does nothing
	r.is_owner = false
	r.is_developer = false
	r.role = {}
	res["players_no_dev_tab"] = not st.tabs().has("DEV SETTINGS")
	tap_b.call({})
	res["players_b_does_nothing"] = not dm.open
	# the developer: DEV SETTINGS, but B does nothing until it's switched on
	r.is_owner = true
	r.is_developer = true
	res["developer_dev_tab"] = st.tabs() == ["SETTINGS", "UPDATE LOG", "PC LOGIN", "DEV SETTINGS"]
	tap_b.call({})
	res["switch_off_b_does_nothing"] = not dm.open
	# the switch, poked on the DEV SETTINGS tab
	st.fake = {"menu": false}
	st.update(DT, now)
	st.fake = {"menu": true}
	st.update(DT, now)
	st.fake = {"menu": false}
	st.update(DT, now)
	st.select_tab(3)
	res["dev_tab_shown"] = st.open and st.built_tabs.size() == 4 and (st.pages[3] as Node3D).visible \
		and (st.tab_buttons[3]["label"] as Label3D).text == "DEV SETTINGS"
	var sx: Transform3D = st.panel.global_transform
	st.fake_hands = [sx * Vector3(Settings.DEV_SW_X, Settings.DEV_SW_Y, 0.01), Vector3(0, -100, 0)]
	st.update(DT, now)
	now += DT
	st.fake_hands = []
	res["switch_turns_it_on"] = st.dev_menu_on() and (st.dev_switch["label"] as Label3D).text == "ON" \
		and ((st.dev_switch["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color == Color("#2ecc40")
	st.toggle()
	st.fake = {}
	# B opens it in front of you, facing you; X + B is something else; B closes
	tap_b.call({})
	var to_panel: Vector3 = dm.panel.global_position - P.head
	var fwd := P.head_basis * Vector3(0, 0, -1)
	res["b_opens_in_front"] = dm.open and dm.panel.visible and to_panel.length() < 0.8 and to_panel.normalized().dot(fwd) > 0.7
	res["faces_you_not_backwards"] = dm.panel.global_transform.basis.z.normalized().dot(-to_panel.normalized()) > 0.95
	var tabs: Array = dm.tab_labels.map(func(l): return (l as Label3D).text)
	res["title_and_tabs"] = tabs == ["Mods", "Objects", "Ingame\ninformation", "Bans", "Admin"] and dm.tab_labels[4].visible == dm.can_admin() and dm.page == 0 \
		and dm.panel.get_children().any(func(n): return n is Label3D and (n as Label3D).text == "Developer menu")
	res["black_white_text"] = dm.tab_labels.all(func(l): return not (l as Label3D).double_sided)
	tap_b.call({"0:ax_button": true})
	res["x_and_b_not_this"] = dm.open
	tap_b.call({})
	res["b_closes"] = not dm.open and not dm.panel.visible
	tap_b.call({})
	# Mods: FLY (poked), the right trigger flies the way that hand points
	poke.call("fly")
	var fc: Dictionary = dm.by_id["fly"]
	res["fly_poked_on"] = dm.fly and (fc["label"] as Label3D).text == "ON" \
		and (fc["fill"].material_override as StandardMaterial3D).albedo_color == DevMenu.ON
	dm.test_aim = [Vector3.ZERO, Vector3(0, 0.3, -1)]
	dm.fake = {"1:trigger": 1.0}
	run.call(2)
	res["fly_right_trigger"] = P.fly_dir.normalized().dot(Vector3(0, 0.3, -1).normalized()) > 0.95
	dm.fake = {}
	run.call(2)
	res["fly_stops"] = P.fly_dir == Vector3.ZERO
	run.call(30)
	poke.call("fly")
	res["fly_poked_off"] = not dm.fly and (fc["label"] as Label3D).text == "OFF" \
		and (fc["fill"].material_override as StandardMaterial3D).albedo_color == DevMenu.OFF
	dm.test_aim = [Vector3.ZERO, Vector3.ZERO]
	_reset(Vector3(2, 1.6, 9))
	# PLATFORMS: a grip, or X held a moment (a tap of X is still a tap)
	dm.press("platforms")
	dm.fake = {"1:grip": 1.0}
	run.call(2)
	var hy: float = P.hands[1].pos.y
	res["grip_platform"] = dm.plat_on[1] and ph.cy[dm.plat_col[1]] < hy and ph.cy[dm.plat_col[1]] > hy - 0.2
	dm.fake = {}
	run.call(2)
	res["let_go_no_platform"] = not dm.plat_on[1] and ph.cy[dm.plat_col[1]] < -500.0
	dm.fake = {"0:ax_button": true}
	run.call(5)
	var tap_no: bool = not dm.plat_on[0]
	run.call(30)
	res["x_held_platform"] = tap_no and dm.plat_on[0] and dm.face_busy()
	dm.fake = {}
	run.call(2)
	res["x_platform_gone"] = not dm.plat_on[0] and not m.modmenu.open and not dm.face_busy()
	dm.press("platforms")
	# LONG ARMS
	P.hands[1].local = P.head_local + Vector3(0.3, -0.3, -0.5)
	dm.press("arms")
	run.call(2)
	var raw: Vector3 = P.rig_pos + P.rig_basis * P.hands[1].local - P.head
	res["long_arms_reach"] = P.arm_scale == DevMenu.ARM_SCALE \
		and absf(P._target(P.hands[1]).distance_to(P.head) / raw.length() - DevMenu.ARM_SCALE) < 0.01
	dm.press("arms")
	run.call(2)
	res["long_arms_off"] = P.arm_scale == 1.0
	_reset(Vector3(2, 1.6, 9))
	# TELEPORT: hold the left trigger aiming at the ground ahead, let go
	dm.press("teleport")
	run.call(30)
	var before: Vector3 = P.head
	dm.test_aim = [Vector3(0.1, -0.12, -1.0).normalized(), Vector3.ZERO]
	dm.fake = {"0:trigger": 1.0}
	run.call(3)
	var aimed: Dictionary = dm.tele_hit[0]
	res["teleport_aims"] = not aimed.is_empty() and dm.line_tele.visible and dm.ring_tele.visible
	dm.fake = {}
	run.call(2)
	res["teleport_lands"] = not aimed.is_empty() and P.head.distance_to(aimed["p"]) < 1.6 and P.head.distance_to(before) > 1.0
	dm.press("teleport")
	dm.test_aim = [Vector3.ZERO, Vector3.ZERO]
	_reset(Vector3(2, 1.6, 9))
	run.call(2)
	# a CO-DEVELOPER: GHOSTFUZZ stays on (and the room lets it), no Objects
	r.is_owner = false
	r.is_developer = false
	r.role = {"role": "CO-DEVELOPER"}
	dm.press("ghost")
	m.vents.update(DT, now)
	res["junior_ghostfuzz"] = m.vents.ghost_on and Net._may_ghost({"pass_rtype": "CO-DEVELOPER"}) and Net._may_ghost({"pass_rtype": "JUNIOR-DEVELOPER"}) \
		and not Net._may_ghost({"pass_rtype": "CONTENT CREATOR"})
	dm.press("ghost")
	res["ghostfuzz_off"] = not m.vents.ghost_on
	dm.press("tab1")
	res["junior_no_objects"] = dm.page == 0 and dm.status_label.text.contains("only DEVELOPERs") and dm.lock_note.visible \
		and dm.role_label.text == "CO-DEVELOPER"
	dm.press("pointer")
	res["junior_no_pointer"] = not dm.pointer_on()
	dm.press("pointer")
	# (V2.9.0) a CO-DEVELOPER in the mod vents: the MOD BOARD and all the
	# owner's things (SIGNED IN, SERVERS, KICKABLE, PICKLES, SPIRITB)
	var v: Vents = m.vents
	var keep_np: bool = m.nonsaver
	m.nonsaver = false
	res["co_dev_vents_door"] = v.may_enter() and v.mod_ok() and v.owner_rank()
	v.enter()
	run.call(2)
	res["co_dev_in_the_mod_vents"] = v.inside and v.hall != null and v.buttons.has("death") and v.buttons.has("modmenu") \
		and v.buttons.has("under") and v.buttons.has("test") and v.si_board != null and v.sv_board != null \
		and not v.buttons.has("pickles") and not Vents.BANANAS.keys().any(func(k): return v.buttons.has(k)) \
		and (v.buttons["kickable"]["mesh"] as Node3D).visible
	v.leave()
	run.call(2)
	m.nonsaver = keep_np
	r.role = {"role": "MODERATOR"}
	res["moderator_no_owner_boards"] = not v.owner_rank() and not v.pickles_ok()
	r.role = {"role": "CO-DEVELOPER"}
	# the developer again: Ingame information
	r.is_owner = true
	r.is_developer = true
	r.role = {}
	dm.press("tab2")
	var iv: Array = dm.info_values.map(func(l): return (l as Label3D).text)
	res["info_offline"] = dm.page == 2 and iv[0] == "Not in a server" and iv[1] == "Offline" and iv[2] == m.identity.id \
		and str(iv[3]).contains(Net.clean_name(P.pname))
	var net: Net = m.net
	var keep_mode: int = net.mode
	var keep_players: Dictionary = net.players
	net.mode = Net.HOSTING
	net.private_room = true
	net.code = "4821"
	net.players = {0: {"name": "pip"}, 1: {"name": "trumble"}}
	dm._refresh_info()
	iv = dm.info_values.map(func(l): return (l as Label3D).text)
	res["info_in_a_room"] = iv[0] == str(net.my_id).to_upper() and iv[0] != "" and iv[1] == "Private (code 4821)" and iv[3] == "pip, trumble"
	net.mode = keep_mode
	net.private_room = false
	net.code = ""
	net.players = keep_players
	# Objects: the pointer picks a boulder (the first one a ray from above meets first)
	dm.press("tab1")
	res["objects_tab"] = dm.page == 1 and (dm.pages[1] as Node3D).visible and not dm.lock_note.visible
	dm.press("pointer")
	ob.know_all_now()
	var bi := -1
	var from := Vector3.ZERO
	var to_it := Vector3.ZERO
	for i in range(ob.objs.size()):
		if ob.kind(i) != "boulder" or not ob.has_cols(i):
			continue
		var c: Vector3 = (ob.boxes[i] as AABB).get_center()
		# (one that has room to fall, not one of the waterfall's pile)
		if c.distance_to(Vector3(-15, 3, -14)) < 9.0:
			continue
		var f := c + Vector3(0.0, 5.0, 0.4)
		var got := ob.pick(f, c - f)
		if not got.is_empty() and int(got["i"]) == i:
			bi = i
			from = f
			to_it = c - f
			break
	dm.set_open(false)
	dm.fake_hands = [Vector3(0, -100, 0), from]
	dm.test_aim = [Vector3.ZERO, to_it]
	dm.fake = {"1:trigger": 1.0}
	run.call(1)
	dm.fake = {}
	run.call(1)
	res["pointer_picks"] = bi >= 0 and ob.selected == bi and dm.obj_name.text == ob.names[bi] \
		and ob.highlight != null and ob.highlight.visible and (ob.highlight.material_override as StandardMaterial3D).albedo_color.b > 0.9
	res["pointer_line_blue"] = dm.line_point.visible and (dm.line_point.material_override as StandardMaterial3D).albedo_color == DevMenu.BLUE
	dm.fake_hands = []
	dm.test_aim = [Vector3.ZERO, Vector3.ZERO]
	dm.set_open(true)
	dm.press("tab1")
	if bi < 0 or ob.selected != bi:
		return res
	# Position X: typed, it moves (drawn, and its collisions with it)
	var c0 := int(ob.objs[bi]["c"][0])
	var p0: Vector3 = ob.state(bi)["p"]
	var want_x := snappedf(p0.x + 3.0, 0.01)
	type_in.call("px", want_x)
	run.call(1)
	var st1: Dictionary = ob.state(bi)
	var part: Dictionary = ob.parts.get(bi, {})
	res["typed_x_moves_it"] = absf((st1["p"] as Vector3).x - want_x) < 0.001 and not part.is_empty() \
		and (part["node"] as Node3D).global_position.distance_to(st1["p"]) < 0.001 and (part["node"] as Node3D).visible
	var solid := m.level.get_node("world_solid") as MeshInstance3D
	res["out_of_the_big_mesh"] = solid.mesh != m.level.meshes["world_solid"] and (part["node"] as Node).get_parent() == solid
	var oc: Vector3 = part["snaps"][0]["c"]
	var cp0: int = part["copies"][0]
	var nc := oc + Vector3((st1["p"] as Vector3).x - p0.x, 0, 0)
	res["collisions_follow"] = ph.cx[c0] > 1000.0 and Vector3(ph.cx[cp0], ph.cy[cp0], ph.cz[cp0]).distance_to(nc) < 0.01 \
		and ph.sdf(nc.x, nc.y, nc.z, ph.gather(nc.x, nc.y, nc.z, 0.5)) < 0.0
	# Scale Y 2, undo, redo, undo
	type_in.call("sy", 2.0)
	var sc: Vector3 = (part["node"] as Node3D).transform.basis.get_scale()
	res["typed_scale"] = (ob.state(bi)["s"] as Vector3).y == 2.0 and absf(sc.y - 2.0) < 0.001 and absf(sc.x - 1.0) < 0.001
	dm.press("undo")
	res["undo"] = (ob.state(bi)["s"] as Vector3).y == 1.0 and dm.status_label.text.begins_with("Undid")
	dm.press("redo")
	res["redo"] = (ob.state(bi)["s"] as Vector3).y == 2.0
	dm.press("undo")
	# (build 75) sizes up to 999.9 for everyone with the Objects tab: the
	# developer and DEVELOPERs alike (before: 20, more for the developer alone)
	type_in.call("sy", 999.9)
	var dev_most: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9) \
		and absf((part["node"] as Node3D).transform.basis.get_scale().y - 999.9) < 0.01
	type_in.call("sy", 2500.0)
	var dev_capped: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9) and dm.status_label.text.contains("(999.9 is the most for you)")
	r.is_owner = false
	r.is_developer = false
	r.role = {"role": "DEVELOPER"}
	type_in.call("sy", 2.0)
	type_in.call("sy", 999.9)
	var given_most: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9) and not dm.status_label.text.contains("is the most")
	type_in.call("sy", 2500.0)
	var given_capped: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9) and dm.status_label.text.contains("(999.9 is the most for you)")
	r.is_owner = true
	r.is_developer = true
	r.role = {}
	res["scale_999_9_for_everyone"] = dev_most and dev_capped and given_most and given_capped \
		and is_equal_approx((ob._clean({"p": Vector3.ZERO, "s": Vector3(5000, 5000, 5000), "d": false, "c": true, "f": false})["s"] as Vector3).x, 999.9)
	type_in.call("sy", 1.0)
	# Collisions off and on
	dm.press("collisions")
	res["collisions_off"] = not ob.state(bi)["c"] and ph.cy[cp0] < -4000.0 and (dm.by_id["collisions"]["label"] as Label3D).text == "OFF"
	dm.press("collisions")
	res["collisions_on"] = ob.state(bi)["c"] and ph.cy[cp0] > -100.0 and (dm.by_id["collisions"]["label"] as Label3D).text == "ON"
	# Delete, and Undo brings it back
	dm.press("delete")
	res["delete"] = ob.state(bi)["d"] and not (part["node"] as Node3D).visible and ph.cy[cp0] < -4000.0 and not ob.highlight.visible
	dm.press("undo")
	res["undo_brings_it_back"] = not ob.state(bi)["d"] and (part["node"] as Node3D).visible and ph.cy[cp0] > -100.0
	# Physics: 3 m up, it falls and lands; a hand knocks it; the room hears
	var lifted: Vector3 = (ob.state(bi)["p"] as Vector3) + Vector3(0, 3, 0)
	type_in.call("py", lifted.y)
	ob.sent.clear()
	dm.press("physics")
	for i in range(int(3.0 / DT)):
		ob.update(DT, now)
		now += DT
	var landed: Vector3 = ob.state(bi)["p"]
	res["physics_falls_and_lands"] = ob.state(bi)["f"] and landed.y < lifted.y - 2.0 and (part["vel"] as Vector3).length() < 0.3
	res["physics_sent_to_room"] = ob.sent.size() >= 3 and bool(ob.sent.back()["st"]["f"])
	var bb: AABB = ob.boxes[bi]
	var keep_h: Vector3 = P.hands[1].pos
	P.hands[1].pos = landed + Vector3(0, bb.size.y * 0.5, 0)
	P.hands[1].vel = Vector3(6, 0, 0)
	ob.update(DT, now)
	now += DT
	res["hand_knocks_it"] = (part["vel"] as Vector3).x > 3.0
	P.hands[1].pos = keep_h
	P.hands[1].vel = Vector3.ZERO
	dm.press("physics")
	res["physics_off_stops"] = not ob.state(bi)["f"] and not ob.sim.has(bi) and (part["vel"] as Vector3) == Vector3.ZERO
	# (build 76) Rotation: Y X Z boxes turn it (drawn, highlighted, solid and
	# picked where it's turned to), Undo turns it back, the Rotation switch;
	# physics turns it when it's hit off its middle (Rotation ON), not OFF
	res["rotation_boxes"] = dm.by_id.has("ry") and dm.by_id.has("rx") and dm.by_id.has("rz") and dm.box_values.has("rz")
	# (the fall and the knock above may have tipped it a little: straight first)
	for ax in ["rx", "ry", "rz"]:
		type_in.call(ax, 0.0)
	type_in.call("ry", 90.0)
	var rst: Dictionary = ob.state(bi)
	var want_b := DevObjects.basis_of(Vector3(0, 90, 0))
	var snap0: Dictionary = part["snaps"][0]
	var want_c: Vector3 = (rst["p"] as Vector3) + want_b * ((snap0["c"] as Vector3) - ob.pivots[bi])
	res["typed_rotation_turns_it"] = is_equal_approx((rst["r"] as Vector3).y, 90.0) \
		and (part["node"] as Node3D).transform.basis.orthonormalized().is_equal_approx(want_b) \
		and ob.highlight.global_transform.basis.orthonormalized().is_equal_approx(want_b) \
		and Vector3(ph.cx[cp0], ph.cy[cp0], ph.cz[cp0]).distance_to(want_c) < 0.01 \
		and (dm.box_values["ry"] as Label3D).text.begins_with("90") and dm.status_label.text.begins_with("Turned")
	# (tipped over: picked where it lies now)
	type_in.call("rx", 90.0)
	var rst2: Dictionary = ob.state(bi)
	var lies: Vector3 = (rst2["p"] as Vector3) + DevObjects.basis_of(rst2["r"]) * ((bb.get_center() - ob.pivots[bi]) * (rst2["s"] as Vector3))
	var got2 := ob.pick(lies + Vector3(0.05, 4.0, 0.05), Vector3(0, -1, 0))
	res["turned_one_picked_where_it_lies"] = not got2.is_empty() and int(got2["i"]) == bi
	dm.press("undo")
	dm.press("undo")
	res["undo_turns_it_back"] = (ob.state(bi)["r"] as Vector3).is_zero_approx() \
		and (part["node"] as Node3D).transform.basis.orthonormalized().is_equal_approx(Basis.IDENTITY)
	dm.press("turns")
	var ro_off: bool = not ob.state(bi)["ro"] and (dm.by_id["turns"]["label"] as Label3D).text == "OFF"
	dm.press("turns")
	res["rotation_switch"] = ro_off and ob.state(bi)["ro"] and (dm.by_id["turns"]["label"] as Label3D).text == "ON"
	# physics, Rotation ON: a hand hits its top sideways, it tips
	dm.press("physics")
	for k in range(int(1.0 / DT)):
		ob.update(DT, now)
		now += DT
	var r0: Vector3 = ob.state(bi)["r"]
	P.hands[1].pos = (ob.state(bi)["p"] as Vector3) + Vector3(0, bb.size.y * 0.85, 0)
	P.hands[1].vel = Vector3(5, 0, 0)
	ob.update(DT, now)
	now += DT
	var spun: bool = (part["spin"] as Vector3).length() > 0.5
	P.hands[1].pos = keep_h
	P.hands[1].vel = Vector3.ZERO
	for k in range(int(0.5 / DT)):
		ob.update(DT, now)
		now += DT
	var r1: Vector3 = ob.state(bi)["r"]
	var tipped := DevObjects.basis_of(r0).get_rotation_quaternion().angle_to(DevObjects.basis_of(r1).get_rotation_quaternion())
	res["physics_turns_it"] = spun and tipped > 0.2
	var sent_r: Vector3 = DevObjects.unpack(ob.sent.back()["st"])["r"]
	res["physics_turn_sent"] = DevObjects.basis_of(r0).get_rotation_quaternion().angle_to(DevObjects.basis_of(sent_r).get_rotation_quaternion()) > 0.1
	# Rotation OFF: hit off its middle again, it moves but keeps its turn
	dm.press("turns")
	for k in range(int(2.0 / DT)):
		ob.update(DT, now)
		now += DT
	var r2: Vector3 = ob.state(bi)["r"]
	var p2: Vector3 = ob.state(bi)["p"]
	var cen: Vector3 = p2 + DevObjects.basis_of(r2) * ((bb.get_center() - ob.pivots[bi]) * (ob.state(bi)["s"] as Vector3))
	P.hands[1].pos = cen + Vector3(0, 0.2, 0)
	P.hands[1].vel = Vector3(5, 0, 0)
	ob.update(DT, now)
	now += DT
	P.hands[1].pos = keep_h
	P.hands[1].vel = Vector3.ZERO
	for k in range(int(0.5 / DT)):
		ob.update(DT, now)
		now += DT
	res["rotation_off_keeps_its_turn"] = not ob.state(bi)["ro"] and (part["spin"] as Vector3) == Vector3.ZERO \
		and (ob.state(bi)["r"] as Vector3).is_equal_approx(r2) and (ob.state(bi)["p"] as Vector3).distance_to(p2) > 0.3
	dm.press("turns")
	dm.press("physics")
	# turned cylinders and ellipsoids are solid where they're turned to (and
	# put back, upright again)
	var ec := Vector3(0, -3000, 0)
	var e0 := ph.add_ellipsoid(ec, Vector3(2.0, 0.5, 0.5), "stone")
	var esnap := ph.snapshot(e0)
	ph.park(e0)
	var e1 := ph.add_copy(esnap)
	ph.place_copy(e1, esnap, ec, ec, Vector3.ONE, Basis(Vector3(0, 0, 1), PI / 2))
	var ell_ok := ph.sdf_one(e1, ec.x, ec.y + 1.5, ec.z) < 0.0 and ph.sdf_one(e1, ec.x + 1.5, ec.y, ec.z) > 0.0
	var csnap := {"t": Phys.CYL, "m": "wood", "sl": 0.0, "bo": 0.0, "neg": 0, "c": ec, "br": 1.6,
		"p": PackedFloat64Array([0.3, 1.5, 0.02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), "rot": 0}
	var c1 := ph.add_copy(csnap)
	ph.place_copy(c1, csnap, ec, ec, Vector3.ONE, Basis(Vector3(1, 0, 0), PI / 2))
	var cyl_ok := ph.sdf_one(c1, ec.x, ec.y, ec.z + 1.2) < 0.0 and ph.sdf_one(c1, ec.x, ec.y + 1.2, ec.z) > 0.0
	ph.restore(c1, csnap)
	var back_ok := ph.crot[c1] == 0 and ph.sdf_one(c1, ec.x, ec.y + 1.2, ec.z) < 0.0
	ph.park(e1)
	ph.park(c1)
	res["turned_shapes_solid"] = ell_ok and cyl_ok and back_ok
	# the turn goes to the room and back (and old packets mean not turned)
	var tpk := DevObjects.pack({"p": Vector3(1, 2, 3), "s": Vector3.ONE, "r": Vector3(10, -170, 45), "d": false, "c": true, "f": true, "ro": false})
	var tup = DevObjects.unpack(JSON.parse_string(JSON.stringify(tpk)))
	var old_up = DevObjects.unpack({"p": [1, 2, 3], "s": [1, 1, 1], "d": false, "c": true, "f": false})
	res["turn_sent_and_read"] = tup != null and (tup["r"] as Vector3).is_equal_approx(Vector3(10, -170, 45)) and not tup["ro"] \
		and old_up != null and old_up["r"] == Vector3.ZERO and old_up["ro"] \
		and DevObjects.wrap_deg(190.0) == -170.0 and DevObjects.wrap_deg(-180.0) == 180.0 and DevObjects.wrap_deg(360.0) == 0.0
	# the room: all of it for someone joining; the map back; the joiner's copy
	var evs := ob.all_events()
	var where: Vector3 = ob.state(bi)["p"]
	var where_r: Vector3 = ob.state(bi)["r"]
	res["room_gets_all"] = evs["t"] == "obs" and (evs["all"] as Array).size() == ob.states.size() and ob.states.has(bi)
	ob.reset_all()
	res["reset_puts_the_map_back"] = ob.states.is_empty() and ob.parts.is_empty() and solid.mesh == m.level.meshes["world_solid"] \
		and absf(ph.cx[c0] - oc.x) < 1e-6 and ph.cy[cp0] < -4000.0
	ob.client_event(JSON.parse_string(JSON.stringify(evs)))
	res["joiner_sees_it"] = ob.states.has(bi) and ob.parts.has(bi) and (ob.state(bi)["p"] as Vector3).distance_to(where) < 0.01
	res["joiner_sees_its_turn"] = not where_r.is_zero_approx() and (ob.state(bi)["r"] as Vector3).distance_to(where_r) < 0.05 \
		and ob.parts.has(bi) and (ob.parts[bi]["turn"] as Basis).is_equal_approx(DevObjects.basis_of(ob.state(bi)["r"]))
	ob.client_event({"t": "ob", "i": 99999, "st": DevObjects.pack(ob.base(0))})
	ob.client_event({"t": "ob", "i": 0, "st": {"p": ["x", 0, 0], "s": [1, 1, 1]}})
	res["bad_ones_ignored"] = not ob.states.has(0) and not ob.states.has(99999)
	# the host takes changes from the developer only
	ob.reset_all()
	var ev := {"t": "ob", "i": bi, "st": DevObjects.pack({"p": p0 + Vector3(0, 1, 0), "s": Vector3.ONE, "d": false, "c": true, "f": false})}
	var pkt := PackedByteArray([3])
	pkt.append_array(JSON.stringify(ev).to_utf8_buffer())
	net.players = {1: {"peer": 77, "role": "MODERATOR", "name": "mod"}}
	net._host_packet(77, pkt, now)
	var mod_refused := not ob.states.has(bi)
	# (V2.9.0: a custom role named DEVELOPER isn't one; a checked DEVELOPER is)
	net.players[1]["role"] = "DEVELOPER"
	net._host_packet(77, pkt, now)
	var name_refused := not ob.states.has(bi)
	net.players[1]["devobj"] = true
	net._host_packet(77, pkt, now)
	res["host_takes_developer_only"] = mod_refused and name_refused and ob.states.has(bi)
	# (build 75) the host keeps sizes up to 999.9 from a DEVELOPER and from
	# the developer, and no bigger
	ob.reset_all()
	var big := {"t": "ob", "i": bi, "st": DevObjects.pack({"p": p0, "s": Vector3(1, 999.9, 1), "d": false, "c": true, "f": false})}
	net.players = {1: {"peer": 77, "owner": false, "pid": "K7M2X9QP4RT8ZB3WN6HD", "devobj": true}}
	ob.host_event(1, big)
	var dev_role_kept: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9)
	ob.host_event(1, {"t": "ob", "i": bi, "st": DevObjects.pack({"p": p0, "s": Vector3(1, 5000, 1), "d": false, "c": true, "f": false})})
	var dev_role_capped: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9)
	ob.reset_all()
	net.players = {1: {"peer": 77, "owner": true, "pid": Roles.owner_id(), "devobj": true}}
	ob.host_event(1, big)
	var yours_kept: bool = is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9)
	# (and no bigger than 999.9, even from you)
	ob.host_event(1, {"t": "ob", "i": bi, "st": DevObjects.pack({"p": p0, "s": Vector3(1, 5000, 1), "d": false, "c": true, "f": false})})
	res["host_caps_size_at_999_9"] = dev_role_kept and dev_role_capped and yours_kept and is_equal_approx((ob.state(bi)["s"] as Vector3).y, 999.9)
	net.players = keep_players
	ob.reset_all()
	# no changes in the ERROR world
	var keep_wreck = m.level.wreck
	m.level.wreck = Wreck.new()
	dm.press("delete")
	res["not_in_the_error_world"] = not ob.state(bi)["d"] and dm.status_label.text.contains("ERROR world")
	m.level.wreck = keep_wreck
	dm.press("pointer")
	ob.select(-1)
	dm.set_open(false)
	# the dream as a dev trip: caught, you just wake up (no curse)
	var dd: DeathDream = m.death_dream
	var dd_run := func(sec: float) -> void:
		for i in range(int(round(sec / DT))):
			P.update_vr(DT, now)
			dd.update(DT, now)
			now += DT
	_reset(Vector3(3, 1.5, 9))
	_steps(0.3, func(_t): pass)
	res["dream_dev_trip"] = dd.dev_start() and dd.active and dd.dev_trip
	dd_run.call(1.0)
	dd.t = DeathDream.FALL_AT - 0.05
	dd_run.call(2.0)
	var hd: Vector3 = P.rig_pos + P.rig_basis * P.head_local
	dd.mon_pos = Vector3(hd.x + 0.3, DeathDream.BACK_AT.y, hd.z)
	dd_run.call(DT)
	var caught: bool = dd.phase == "caught"
	dd_run.call(DeathDream.CURSE_AT + DeathDream.FADE * 2.0 + 0.5)
	res["dream_caught_no_curse"] = caught and not dd.cursed and not DeathDream.is_cursed(m.profile) and not dd.active \
		and not dd.dev_trip and dd.back == null and not P.room_mode
	# the hand panels face you: the Modmenu's, with the hand turned any way
	var mm: ModMenu = m.modmenu
	_reset(Vector3(2, 1.6, 9))
	var keep_b: Basis = P.hands[0].basis_local
	P.hands[0].local = P.head_local + Vector3(-0.15, -0.35, -0.35)
	var ok := true
	for b in [Basis.IDENTITY, Basis(Vector3.FORWARD, PI * 0.5), Basis(Vector3.FORWARD, -PI * 0.5), Basis(Vector3.UP, PI)]:
		P.hands[0].basis_local = b
		P.update_vr(DT, now)
		now += DT
		ModMenu.face_you(mm.panel, P)
		var d: Vector3 = (P.head - mm.panel.global_position).normalized()
		var z: Vector3 = mm.panel.global_transform.basis.z.normalized()
		var up: Vector3 = mm.panel.global_transform.basis.y.normalized()
		# (facing your eyes, and as upright for you as it can be)
		var best_up: Vector3 = (P.head_basis.y - d * P.head_basis.y.dot(d)).normalized()
		if z.dot(d) < 0.99 or up.dot(best_up) < 0.99:
			ok = false
	res["hand_panels_face_you"] = ok
	P.hands[0].basis_local = keep_b
	# (V2.8.1) your paw shows over a menu it's at: in front of it, and pushed
	# into it; the hand holding a hand menu stays under that menu
	_reset(Vector3(2, 1.6, 9))
	dm.set_open(true)
	var dxf: Transform3D = dm.panel.global_transform
	var mitt: MeshInstance3D = P.paws[1]
	var paw_at := func(side: int, where: Vector3) -> Material:
		P.hands[side].node.global_position = where
		P.menus = m.open_menus()
		P.hands_over_menus()
		return (P.paws[side] as MeshInstance3D).material_override
	var front: Material = paw_at.call(1, dxf * Vector3(0.1, 0.05, 0.12))
	var into: Material = paw_at.call(1, dxf * Vector3(0.1, 0.05, -0.02))
	var away: Material = paw_at.call(1, dxf * Vector3(0.1, 0.05, 0.6))
	res["paw_over_menu"] = front == P.hand_over_mat and not P.hand_over_mat.no_depth_test \
		and P.hand_over_mat.render_priority > DevMenu.P_TEXT and P.hand_over_mat.albedo_color == P.hand_mat.albedo_color
	res["paw_into_menu"] = into == P.hand_thru_mat and P.hand_thru_mat.no_depth_test and P.hand_thru_mat.render_priority > DevMenu.P_TEXT
	res["paw_away_normal"] = away == P.hand_mat and mitt.material_override == P.hand_mat
	dm.set_open(false)
	P.menus = [[mm.panel, 0, 0.35]]
	mm.panel.visible = true
	var hp: Transform3D = mm.panel.global_transform
	P.hands[1].node.global_position = hp * Vector3(0, 0, 0.08)
	P.hands_over_menus()
	var right_over: bool = (P.paws[1] as MeshInstance3D).material_override == P.hand_over_mat
	var left_under: bool = (P.paws[0] as MeshInstance3D).material_override == P.hand_mat
	res["hand_menu_right_paw_over_left_under"] = right_over and left_under
	mm.panel.visible = mm.open
	P.menus = []
	P.hands_over_menus()
	res["paws_back_to_normal"] = (P.paws[0] as MeshInstance3D).material_override == P.hand_mat and (P.paws[1] as MeshInstance3D).material_override == P.hand_mat
	# all off when the switch goes off
	m.profile.set_value("dev", "menu", false)
	dm.press("arms")
	run.call(2)
	res["switch_off_all_off"] = not dm.open and P.arm_scale == 1.0 and not dm.arms
	r.is_owner = keep_owner
	r.is_developer = keep_dev
	r.role = keep_role
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	return res


## (V2.8.0, live: three games) The developer changes the map's objects in
## someone's room: the host sees each change (moved, deleted, falling with
## physics), someone joining later gets them all, nobody else can change
## anything, and the map is back when you leave.
func _mp10_objs(ob: DevObjects) -> Array:
	var out := []
	for i in range(ob.objs.size()):
		if ob.kind(i) == "boulder" and ob.has_cols(i):
			out.append(i)
			if out.size() == 3:
				break
	return out


func _mp10_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var ob: DevObjects = m.devmenu.objects
	# (the dev copy's stamp stands in for the developer's)
	var dk := CryptoKey.new()
	if dk.load("user://mp10_dev.pem") != OK:
		dk = Crypto.new().generate_rsa(2048)
		dk.save("user://mp10_dev.pem")
	Roles.test_owner_id = Identity.id_of(dk.save_to_string(true))
	var ids := _mp10_objs(ob)
	var i: int = ids[0]
	var base_i: Vector3 = ob.base(i)["p"]
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["developer_joined"] = _mp2_run(60.0, func() -> bool:
		return net.players.values().any(func(p): return str(p.get("role", "")) == "DEVELOPER"))
	res["sees_it_moved"] = _mp2_run(30.0, func() -> bool:
		return ob.states.has(i) and absf((ob.state(i)["p"] as Vector3).x - (base_i.x + 2.0)) < 0.01)
	# (build 76) turned 45 and 50 tall (not cut to 20), drawn turned
	res["sees_it_turned_and_50_tall"] = ob.states.has(i) and is_equal_approx((ob.state(i)["r"] as Vector3).y, 45.0) \
		and is_equal_approx((ob.state(i)["s"] as Vector3).y, 50.0) and ob.parts.has(i) \
		and (ob.parts[i]["turn"] as Basis).is_equal_approx(DevObjects.basis_of(Vector3(0, 45, 0)))
	if ob.parts.has(i):
		var c0 := int(ob.objs[i]["c"][0])
		var cp0: int = ob.parts[i]["copies"][0]
		res["drawn_and_solid_there"] = (ob.parts[i]["node"] as Node3D).global_position.distance_to(ob.state(i)["p"]) < 0.01 \
			and m.level.phys.cx[c0] > 1000.0 and m.level.phys.cy[cp0] > -100.0
	res["sees_it_deleted"] = _mp2_run(30.0, func() -> bool: return ob.states.has(ids[1]) and bool(ob.state(ids[1])["d"]))
	var k: int = ids[2]
	var ys := []
	res["sees_it_fall"] = _mp2_run(30.0, func() -> bool:
		if ob.parts.has(k) and ob.states.has(k) and bool(ob.state(k)["f"]):
			ys.append((ob.parts[k]["shown"] as Vector3).y)
		return ys.size() >= 2 and float(ys[0]) - float(ys[-1]) > 1.0)
	res["late_joined"] = _mp2_run(90.0, func() -> bool: return net.players.size() >= 3)
	_mp2_run(8.0)
	res["late_ones_change_refused"] = absf((ob.state(i)["p"] as Vector3).x - (base_i.x + 2.0)) < 0.01
	res["kept_after_developer_left"] = _mp2_run(40.0, func() -> bool:
		return not net.players.values().any(func(p): return str(p.get("role", "")) == "DEVELOPER")) and ob.states.has(i)
	_mp2_run(20.0, func() -> bool: return net.players.size() == 1)
	net.leave("")
	_mp2_run(1.5)
	res["map_back_after"] = ob.states.is_empty() and ob.parts.is_empty()
	Roles.test_owner_id = ""
	return res


func _mp10_dev() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var ob: DevObjects = m.devmenu.objects
	Roles.test_owner_id = m.identity.id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	_mp2_setup("DEVY", Vector3(3.0, 1.5, 12.0))
	m.roles.refresh()
	res["developer"] = m.roles.is_developer and m.roles.can_dev_objects()
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(2.0)
	var ids := _mp10_objs(ob)
	var st: Dictionary = ob.state(ids[0]).duplicate()
	st["p"] = (st["p"] as Vector3) + Vector3(2, 0, 0)
	# (build 76: turned, and bigger than the old 20)
	st["r"] = Vector3(0, 45, 0)
	st["s"] = Vector3(1, 50, 1)
	ob.change(ids[0], st, "Moved")
	_mp2_run(2.0)
	var st2: Dictionary = ob.state(ids[1]).duplicate()
	st2["d"] = true
	ob.change(ids[1], st2, "Deleted")
	_mp2_run(2.0)
	var st3: Dictionary = ob.state(ids[2]).duplicate()
	st3["p"] = (st3["p"] as Vector3) + Vector3(0, 3, 0)
	st3["f"] = true
	ob.change(ids[2], st3, "Physics on:")
	res["falls_and_rests_here"] = _mp2_run(12.0, func() -> bool: return ob.parts.has(ids[2]) and float(ob.parts[ids[2]]["rest"]) < 0.0)
	res["sent"] = ob.sent.size() >= 5
	# (stay until the one joining later is in)
	res["saw_the_late_one"] = _mp2_run(60.0, func() -> bool: return net.players.size() >= 3)
	_mp2_run(5.0)
	net.leave("")
	_mp2_run(1.5)
	res["my_map_back"] = ob.states.is_empty() and ob.parts.is_empty()
	Roles.test_owner_id = ""
	return res


func _mp10_late() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var ob: DevObjects = m.devmenu.objects
	_mp2_setup("LATEY", Vector3(-2.0, 1.5, 12.0))
	var box := {"id": ""}
	res["sees_room_with_two"] = _mp2_run(80.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room" and int(e[1]["n"]) >= 2:
				box["id"] = e[0]
				return true
		return false)
	# (the developer's changes happen meanwhile)
	_mp2_run(16.0)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	var ids := _mp10_objs(ob)
	res["got_all_the_changes"] = _mp2_run(10.0, func() -> bool:
		return ob.states.has(ids[0]) and ob.states.has(ids[1]) and ob.states.has(ids[2]) and bool(ob.state(ids[1])["d"]))
	if ob.parts.has(ids[0]) and ob.parts.has(ids[1]):
		res["moved_one_there"] = absf((ob.state(ids[0])["p"] as Vector3).x - ((ob.base(ids[0])["p"] as Vector3).x + 2.0)) < 0.01 \
			and (ob.parts[ids[0]]["node"] as Node3D).visible
		res["turned_and_50_tall_here_too"] = is_equal_approx((ob.state(ids[0])["r"] as Vector3).y, 45.0) \
			and is_equal_approx((ob.state(ids[0])["s"] as Vector3).y, 50.0)
		res["deleted_one_gone"] = not (ob.parts[ids[1]]["node"] as Node3D).visible
	# not the developer: a change from here goes nowhere
	var st: Dictionary = ob.state(ids[0]).duplicate()
	st["p"] = (st["p"] as Vector3) + Vector3(50, 0, 0)
	net.send_event_host({"t": "ob", "i": ids[0], "st": DevObjects.pack(st)})
	_mp2_run(4.0)
	res["own_change_not_echoed"] = absf((ob.state(ids[0])["p"] as Vector3).x - ((ob.base(ids[0])["p"] as Vector3).x + 2.0)) < 0.01
	_mp2_run(10.0)
	net.leave("")
	_mp2_run(1.5)
	res["map_back_after_leaving"] = ob.states.is_empty() and ob.parts.is_empty()
	return res


## (V2.9.1, live: three games; build 80: PICKLES is an owner again) The
## developer gives PICKLES (an owner) a role: the room shows the developer his
## ID (nobody else), the role (a pass stamped after the roles reset) reaches
## his game, it's the developer's own stamp, and he can't ban.
func _mp11_pickles() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var dk := CryptoKey.new()
	if dk.load("user://mp11_dev.pem") != OK:
		dk = Crypto.new().generate_rsa(2048)
		dk.save("user://mp11_dev.pem")
	Roles.test_owner_id = Identity.id_of(dk.save_to_string(true))
	Roles.test_pickles_id = m.identity.id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	var keep_path: String = m.profile_path
	m.profile_path = "user://mp11_pickles_profile.cfg"
	m.profile.set_value("roles", "pass", "")
	_mp2_setup("PICKLES", Vector3(0.0, 1.5, 15.0))
	m.roles.refresh()
	res["pickles_is_an_owner"] = m.roles.is_owner and not m.roles.is_developer and m.roles.role_name() == "OWNER"
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["developer_joined"] = _mp2_run(60.0, func() -> bool:
		return net.players.values().any(func(p): return str(p.get("role", "")) == "DEVELOPER"))
	res["got_developer"] = _mp2_run(40.0, func() -> bool:
		var pk = JSON.parse_string(str(m.profile.get_value("roles", "pass", "")))
		return typeof(pk) == TYPE_DICTIONARY and str(Roles.check_pass(pk, m.identity.id).get("role", "")) == "DEVELOPER")
	var got = JSON.parse_string(str(m.profile.get_value("roles", "pass", "")))
	res["stamped_after_the_reset"] = typeof(got) == TYPE_DICTIONARY and float(got["p"].get("at", 0)) >= Roles.ROLES_RESET_AT
	res["told_to_restart"] = m.ui.toast_text.begins_with("You got DEVELOPER")
	# (next start) an owner who's a DEVELOPER too (build 80: an owner again;
	# still no bans: only the owner's own headsets ban)
	m.roles.load_saved()
	res["now_developer_and_owner"] = m.roles.is_owner and m.roles.role_name() == "DEVELOPER" and m.roles.can_dev_objects() \
		and m.roles.owner_things() and m.roles.can_unban() and m.roles.can("ban")
	_mp2_run(20.0, func() -> bool: return net.players.size() == 1)
	net.leave("")
	_mp2_run(1.0)
	m.profile.set_value("roles", "pass", "")
	m.roles.role = {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	Roles.test_owner_id = ""
	Roles.test_pickles_id = ""
	return res


func _mp11_dev() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var hk := CryptoKey.new()
	res["pickles_key"] = hk.load("user://mp11_pk.pem") == OK
	var pk_id := Identity.id_of(hk.save_to_string(true)) if res["pickles_key"] else ""
	Roles.test_owner_id = m.identity.id
	Roles.test_pickles_id = pk_id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	_mp2_setup("DEVY", Vector3(3.0, 1.5, 12.0))
	m.roles.refresh()
	res["developer"] = m.roles.is_developer and m.roles.can_give()
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "PICKLES's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	# the room shows us his ID (he's an owner: nobody else sees it)
	res["sees_pickles_id"] = _mp2_run(10.0, func() -> bool:
		return net.players.has(0) and str(net.players[0].get("pid", "")) == pk_id and bool(net.players[0].get("owner", false)))
	var rg: RoleGiver = m.rolegiver
	rg.target = 0
	rg._give("MODERATOR", "", {})
	res["moderator_refused_for_an_owner"] = m.ui.toast_text.begins_with("They're an owner")
	rg._give("DEVELOPER", "", {})
	res["gave_developer"] = m.ui.toast_text == "Gave DEVELOPER to PICKLES"
	_mp2_run(8.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	Roles.test_pickles_id = ""
	return res


## (V2.9.1, live) Someone else in PICKLES' room doesn't see his ID.
func _mp11_other() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var hk := CryptoKey.new()
	var pk_id := Identity.id_of(hk.save_to_string(true)) if hk.load("user://mp11_pk.pem") == OK else "?"
	Roles.test_pickles_id = pk_id
	_mp2_setup("JOINY", Vector3(-2.0, 1.5, 12.0))
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "PICKLES's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	_mp2_run(3.0)
	res["pickles_id_hidden"] = net.players.has(0) and str(net.players[0].get("pid", "")) == "" and bool(net.players[0].get("owner", false))
	_mp2_run(6.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_pickles_id = ""
	return res


## (build 82, live: three games) FIN joins a room wearing his SHARK FIN, then
## his DEVELOPER cap: the host checks him (an owner shown as OWNER, the
## developer's perms, may change objects, his fin and cap kept) and everyone
## else sees him that way (his ID hidden like an owner's).
func _mp13_fin_id() -> String:
	var fk := CryptoKey.new()
	return Identity.id_of(fk.save_to_string(true)) if fk.load("user://mp13_fin.pem") == OK else "?"


func _mp13_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	Roles.test_fin_id = _mp13_fin_id()
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	var box := {"s": -1}
	res["fin_joined"] = _mp2_run(60.0, func() -> bool:
		for s in net.players:
			if s != 0 and str(net.players[s].get("pid", "")) == Roles.test_fin_id:
				box["s"] = s
				return true
		return false)
	if not res["fin_joined"]:
		return res
	var fp: Dictionary = net.players[box["s"]]
	res["host_sees_fin_wearing_his_fin"] = _mp2_run(10.0, func() -> bool: return str(fp.get("hat", "")) == Vents.SHARK_FIN)
	res["fin_an_owner_here"] = bool(fp.get("owner", false)) and bool(fp.get("fin", false)) and str(fp.get("role", "")) == "OWNER" \
		and bool(fp.get("devobj", false)) and fp.get("perms", {}) == Roles.DEV_OWNER_PERMS and str(fp.get("badge", "x")) == ""
	res["his_fin_on_his_head_here"] = _mp2_run(5.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(box["s"])
		return av != null and av.hat_mesh.visible and av.hat_mesh.mesh == m.level.meshes["hatonly_" + Vents.SHARK_FIN])
	res["then_his_developer_cap"] = _mp2_run(30.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(box["s"])
		return str(fp.get("hat", "")) == "role_hat" and av != null and av.cap_node != null and av.cap_id.begins_with("DEVELOPER|") \
			and av.role_tag.text == "OWNER")
	_mp2_run(30.0, func() -> bool: return net.players.size() == 1)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_fin_id = ""
	return res


func _mp13_fin() -> Dictionary:
	var res := {}
	var net: Net = m.net
	Roles.test_fin_id = m.identity.id
	var keep_path: String = m.profile_path
	m.profile_path = "user://mp13_fin_profile.cfg"
	m.profile.set_value("roles", "pass", "")
	_mp2_setup("FIN", Vector3(3.0, 1.5, 12.0))
	P.owned = PackedStringArray(["horns"])
	m.roles.load_saved()
	_mp2_run(0.5)
	res["fin_here"] = m.roles.is_owner and m.roles.is_fin and m.roles.role_name() == "OWNER" and m.roles.can_dev_objects() \
		and P.owned.has(Vents.SHARK_FIN) and P.owned.has("role_hat")
	P.set_hat(Vents.SHARK_FIN)
	m.save_shop()
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(10.0)
	# now the DEVELOPER cap
	P.set_hat("role_hat")
	m.save_shop()
	res["wearing_his_cap"] = P.hat == "role_hat"
	_mp2_run(14.0)
	net.leave("")
	_mp2_run(1.0)
	m.profile.set_value("roles", "pass", "")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	Roles.test_fin_id = ""
	return res


func _mp13_other() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var fin_id := _mp13_fin_id()
	Roles.test_fin_id = fin_id
	_mp2_setup("JOINY", Vector3(-2.0, 1.5, 12.0))
	var box := {"id": "", "s": -1}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	res["sees_fin"] = _mp2_run(20.0, func() -> bool:
		for s in net.players:
			if str(net.players[s].get("name", "")) == "FIN" and bool(net.players[s].get("fin", false)):
				box["s"] = s
				return true
		return false)
	if not res["sees_fin"]:
		return res
	var fp: Dictionary = net.players[box["s"]]
	res["fin_owner_id_hidden"] = bool(fp.get("owner", false)) and str(fp.get("pid", "x")) == "" and str(fp.get("role", "")) == "OWNER"
	res["sees_his_fin"] = _mp2_run(10.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(box["s"])
		return av != null and av.hat_mesh.visible and av.hat_mesh.mesh == m.level.meshes["hatonly_" + Vents.SHARK_FIN])
	res["sees_his_developer_cap"] = _mp2_run(30.0, func() -> bool:
		var av: RemoteAvatar = net.avatars.get(box["s"])
		return av != null and av.cap_node != null and av.cap_id.begins_with("DEVELOPER|"))
	_mp2_run(4.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_fin_id = ""
	return res



## (V2.8.0, build 72) The update detector: a copy older than the newest build
## on GitHub goes to the PLEASE UPDATE YOUR GAME room, and UPDATE opens the
## new APK's download (only on the game's GitHub); up to date, nothing.
func _updatelock_check() -> Dictionary:
	var res := {}
	var ul: UpdateLog = m.update_log
	var lk: UpdateLock = m.update_lock
	var meta := UpdateLog.parse_meta('{"build": 75, "apk": "https://github.com/blstover9669-spec/x.apk", "updates": []}')
	res["reads_build_and_apk"] = meta["build"] == 75 and meta["apk"] == "https://github.com/blstover9669-spec/x.apk"
	res["bad_build_ignored"] = UpdateLog.parse_meta('{"build": "lots"}')["build"] == 0 and UpdateLog.parse_meta("nope")["build"] == 0 \
		and UpdateLog.parse_meta('{"updates": []}')["build"] == 0
	res["tests_and_computers_dont_check"] = not lk.checks() and not lk.outdated()
	var keep := [ul.build_known, ul.newest_build, ul.apk, ul.state, ul.fetched_at]
	# (nothing fetched while this runs)
	ul.state = "ok"
	ul.fetched_at = now + 1e6
	lk.force = 1
	ul.build_known = true
	ul.newest_build = UpdateLock.BUILD
	_reset(Vector3(2, 1.6, 9))
	lk.check_at = 0.0
	lk.update(DT, now)
	res["newest_no_room"] = not lk.inside and not P.room_mode
	# a newer build is out: the room, the red box, UPDATE
	ul.newest_build = UpdateLock.BUILD + 1
	ul.apk = "https://evil.example/x.apk"
	lk.check_at = 0.0
	lk.update(DT, now)
	P.update_room(DT, now)
	var at := UpdateLock.ROOM + Vector3(0, 1.4, 1.2)
	res["older_goes_to_the_room"] = lk.inside and lk.room.visible and P.room_mode and P.head.distance_to(at) < 0.3
	res["red_box_says"] = lk.room.get_children().any(func(n): return n is Label3D and (n as Label3D).text == "PLEASE UPDATE YOUR GAME") \
		and lk.room.get_children().any(func(n): return n is Label3D and (n as Label3D).text == "UPDATE")
	var opened := []
	lk.opener = func(u: String) -> void: opened.append(u)
	var bt: Transform3D = lk.button.global_transform
	lk.fake_hands = [bt * Vector3(0, 0, 0.07), Vector3(0, -100, 0)]
	lk.update(DT, now + 0.1)
	lk.fake_hands = [Vector3(0, -100, 0), Vector3(0, -100, 0)]
	lk.update(DT, now + 0.2)
	res["update_opens_the_download"] = opened.size() == 1 and opened[0] == UpdateLock.APK_URL and lk.hint.text.contains("Install it over")
	ul.apk = "https://github.com/blstover9669-spec/claude-code-this/raw/refs/heads/main/releases/new.apk"
	res["file_apk_on_github_used"] = lk.url() == ul.apk
	# no way out: anything that moves you, you're put back
	P.rig_pos += Vector3(40, 0, 0)
	P.update_room(DT, now)
	lk.update(DT, now + 0.3)
	P.update_room(DT, now)
	res["no_way_out"] = P.head.distance_to(at) < 0.3 and P.room_mode
	# the file says this is the newest after all: back to the island
	ul.newest_build = UpdateLock.BUILD
	lk.check_at = 0.0
	lk.update(DT, now + 0.4)
	res["back_when_up_to_date"] = not lk.inside and not lk.room.visible and not P.room_mode
	lk.force = -1
	lk.opener = Callable()
	lk.fake_hands = []
	ul.build_known = keep[0]
	ul.newest_build = keep[1]
	ul.apk = keep[2]
	ul.state = keep[3]
	ul.fetched_at = keep[4]
	_reset(Vector3(2, 1.6, 9))
	return res


## (build 76) Object physics with Rotation, on open flat ground: a shelf
## step dropped tipped over falls flat and rests (Rotation OFF: it lands and
## stays tipped), a boulder put down settles, a boulder hit at its top rolls
## and stops, nothing sinks into the ground. (And how long it takes a frame.)
func _objphys_check() -> Dictionary:
	var res := {}
	var ob: DevObjects = m.devmenu.objects
	var ph: Phys = m.level.phys
	ob.know_all_now()
	ob.reset_all()
	var spot := _open(Vector3.ZERO)
	res["flat_spot"] = spot.y > -1000.0
	if not res["flat_spot"]:
		return res
	var shelf := -1
	var boulder := -1
	for i in range(ob.objs.size()):
		if shelf < 0 and ob.kind(i) == "shelf" and ob.has_cols(i) and int(ob.objs[i]["c"][1]) == 1:
			shelf = i
		if boulder < 0 and ob.kind(i) == "boulder" and ob.has_cols(i) and maxf(float(ob.objs[i]["i"][3]), float(ob.objs[i]["i"][4])) < 1.5:
			boulder = i
	res["found_them"] = shelf >= 0 and boulder >= 0
	if not res["found_them"]:
		return res
	var sim_for := func(secs: float) -> void:
		for k in range(int(secs / DT)):
			ob.update(DT, now)
			now += DT
	var put := func(i: int, at: Vector3, r: Vector3, turns: bool) -> void:
		var st: Dictionary = ob.state(i).duplicate()
		st["p"] = at
		st["r"] = r
		st["f"] = true
		st["ro"] = turns
		ob.change(i, st, "test")
	# (how deep its outside's deepest point is in the ground: - is inside)
	var deepest := func(i: int) -> float:
		var pt: Dictionary = ob.parts[i]
		var st: Dictionary = ob.state(i)
		var mid: Vector3 = ((ob.boxes[i] as AABB).get_center() - ob.pivots[i]) * (st["s"] as Vector3)
		var rot: Basis = pt["turn"]
		var com: Vector3 = (st["p"] as Vector3) + rot * mid
		var lo := 1e9
		for q in (pt["hull"] as PackedVector3Array):
			var wp: Vector3 = com + rot * (q - mid)
			var gl := ph.gather(wp.x, wp.y, wp.z, 0.3)
			if not gl.is_empty():
				lo = minf(lo, ph.sdf(wp.x, wp.y, wp.z, gl))
		return lo
	# a shelf step dropped tipped over (40 degrees): falls flat, rests
	put.call(shelf, spot + Vector3(0, 1.5, 0), Vector3(40, 0, 0), true)
	var t0 := Time.get_ticks_usec()
	sim_for.call(1.0)
	res["us_a_frame_falling"] = (Time.get_ticks_usec() - t0) / int(1.0 / DT)
	sim_for.call(4.0)
	var spart: Dictionary = ob.parts[shelf]
	var up: Vector3 = (spart["turn"] as Basis).y
	var sd: float = deepest.call(shelf)
	res["tipped_falls_flat"] = bool(spart["sleep"]) and absf(up.y) > 0.97 and sd > -0.02 and sd < 0.05
	res["tipped_end"] = [ob.state(shelf)["p"], ob.state(shelf)["r"], spart["sleep"], snappedf(sd, 0.001)]
	# Rotation OFF: it lands and stays tipped
	ob.reset_all()
	put.call(shelf, spot + Vector3(0, 1.5, 0), Vector3(40, 0, 0), false)
	sim_for.call(4.0)
	spart = ob.parts[shelf]
	sd = deepest.call(shelf)
	res["rotation_off_lands_tipped"] = bool(spart["sleep"]) and (ob.state(shelf)["r"] as Vector3).is_equal_approx(Vector3(40, 0, 0)) \
		and sd > -0.02 and sd < 0.05
	res["off_end"] = [ob.state(shelf)["p"], ob.state(shelf)["r"], spart["sleep"], snappedf(sd, 0.001)]
	# a boulder put down on the ground: settles (asleep), doesn't sink
	ob.reset_all()
	put.call(boulder, spot + Vector3(0, 0.05, 0), Vector3.ZERO, true)
	sim_for.call(3.0)
	var bpart: Dictionary = ob.parts[boulder]
	res["boulder_shape_points"] = (bpart["pts"] as PackedVector3Array).size()
	var bd: float = deepest.call(boulder)
	res["put_down_settles"] = bool(bpart["sleep"]) and (ob.state(boulder)["p"] as Vector3).distance_to(spot) < 1.0 \
		and bd > -0.02 and bd < 0.05
	res["settle_end"] = [ob.state(boulder)["p"], ob.state(boulder)["r"], bpart["sleep"], snappedf(bd, 0.001)]
	var t1 := Time.get_ticks_usec()
	sim_for.call(0.5)
	res["us_a_frame_asleep"] = (Time.get_ticks_usec() - t1) / int(0.5 / DT)
	# hit at its top: it rolls, then stops
	var b0: Vector3 = ob.state(boulder)["p"]
	var bb: AABB = ob.boxes[boulder]
	var bmid: Vector3 = b0 + DevObjects.basis_of(ob.state(boulder)["r"]) * (bb.get_center() - ob.pivots[boulder])
	var keep_h: Vector3 = P.hands[1].pos
	P.hands[1].pos = bmid + Vector3(0, bb.size.y * 0.35, 0)
	P.hands[1].vel = Vector3(6, 0, 0)
	ob.update(DT, now)
	now += DT
	P.hands[1].pos = keep_h
	P.hands[1].vel = Vector3.ZERO
	var t2 := Time.get_ticks_usec()
	sim_for.call(1.0)
	res["us_a_frame_rolling"] = (Time.get_ticks_usec() - t2) / int(1.0 / DT)
	sim_for.call(7.0)
	bd = deepest.call(boulder)
	res["rolls_then_stops"] = bool(bpart["sleep"]) and (ob.state(boulder)["p"] as Vector3).distance_to(b0) > 0.5 \
		and bd > -0.02 and bd < 0.05
	res["roll_end"] = [ob.state(boulder)["p"], ob.state(boulder)["r"], b0, snappedf(bd, 0.001)]
	ob.reset_all()
	return res


## (build 78) UNBAN without the Worker: the owner's ban is kept on the message
## boards (banned/<ID>), the Developer menu's Bans tab lists it with UNBAN,
## which keeps a stamped unban (unban/<ID>) their game picks up: the owner's
## and a DEVELOPER's count, nobody else's; a ban made after an unban stays.
## And spiritB's bans from before build 78 are lifted (his game does it).
func _unbans_check() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var r: Roles = m.roles
	var dm: DevMenu = m.devmenu
	var keep_path: String = m.profile_path
	m.profile_path = "user://selftest_unbans.cfg"
	var paths := ["user://selftest_ub_owner.pem", "user://selftest_ub_dev.pem", "user://selftest_ub_mod.pem"]
	var ids := []
	for p in paths:
		var i := Identity.new()
		i.setup(false, p)
		i.finish()
		ids.append(i)
	var own: Identity = ids[0]
	var dev: Identity = ids[1]
	var mod: Identity = ids[2]
	var keep_tid := Roles.test_owner_id
	Roles.test_owner_id = own.id
	var mk := func(who: Identity, owner: bool) -> Roles:
		var rr := Roles.new()
		rr.main = m
		rr.identity = who
		rr.player = P
		rr.is_owner = owner
		return rr
	var r_own: Roles = mk.call(own, true)
	var r_dev: Roles = mk.call(dev, false)
	var dev_pass := r_own.make_pass(dev.id, "CO-DEVELOPER")
	var r_mod: Roles = mk.call(mod, false)
	var mod_pass := r_own.make_pass(mod.id, "MODERATOR")
	var me: String = m.identity.id
	# the stamps: the owner's and a CO-DEVELOPER's count; a MODERATOR's, one
	# for someone else, or a changed one don't
	m.profile.set_value("roles", "pass", JSON.stringify(dev_pass))
	var u_dev := r_dev.make_unban(me)
	m.profile.set_value("roles", "pass", JSON.stringify(mod_pass))
	var u_mod := r_mod.make_unban(me)
	m.profile.set_value("roles", "pass", "")
	var u_own := r_own.make_unban(me)
	var u_other := r_own.make_unban(mod.id)
	var u_bad: Dictionary = u_own.duplicate(true)
	u_bad["u"]["at"] = int(u_bad["u"]["at"]) + 5
	res["unban_stamps"] = not Roles.check_unban(u_own, me).is_empty() and not Roles.check_unban(u_dev, me).is_empty() \
		and Roles.check_unban(u_mod, me).is_empty() and Roles.check_unban(u_other, me).is_empty() and Roles.check_unban(u_bad, me).is_empty()
	# (build 80) PICKLES (an owner again; a stand-in here): his UNBAN counts,
	# his BAN doesn't
	var keep_pk := Roles.test_pickles_id
	Roles.test_pickles_id = mod.id
	var r_pk: Roles = mk.call(mod, true)
	res["pickles_bans_and_unbans"] = not Roles.check_unban(u_mod, me).is_empty() and r_pk.can_unban() and r_pk.can("ban") \
		and not Roles.check_ban(r_pk.make_ban(me, 60), me).is_empty()
	Roles.test_pickles_id = keep_pk
	# this game banned (by the owner's stamp): an unban made before the ban
	# doesn't lift it; one after does
	var keep_ban: Dictionary = r.ban
	var keep_quit: Callable = r.quit_fn
	r.quit_fn = func() -> void: pass
	var t := float(int(m.identity.now_unix()))
	var bk := r_own.make_ban(me, 86400)
	r.receive_ban(bk)
	r.quit_at = -1.0
	var old_u := {"u": u_own["u"].duplicate(), "s": ""}
	var early: Dictionary = u_own["u"].duplicate()
	early["at"] = int(r.ban["at"]) - 10
	var early_u := {"u": early, "s": own.sign(Identity.canon(early))}
	var kept := not r.receive_unban(early_u) and not r.ban.is_empty() and not r.receive_unban(old_u)
	var later: Dictionary = u_dev["u"].duplicate()
	later["at"] = int(r.ban["at"]) + 5
	m.profile.set_value("roles", "pass", JSON.stringify(dev_pass))
	var later_u := {"u": later, "s": dev.sign(Identity.canon(later))}
	m.profile.set_value("roles", "pass", "")
	var lifted_it: bool = r.receive_unban(later_u) and r.ban.is_empty() and m.ui.toast_text == "You were unbanned!"
	res["unban_after_the_ban_lifts_it"] = kept and lifted_it
	# the boards: our own ban kept there while it lasts (with the owner's
	# stamp), taken off after
	var keep_online := net.fake_online
	net.fake_online = true
	net.board_sent.clear()
	net.bans_followed = ""
	net.ban_told = ""
	r.receive_ban(r_own.make_ban(me, 3600))
	r.quit_at = -1.0
	net._bans_update(now)
	var told: Array = net.board_sent.filter(func(e): return e[0] == Net.PREFIX + "banned/" + me and e[2] == true)
	var told_ok := told.size() == 1 and str(told[0][1]).contains('"b":') and net.bans_followed == me
	r.unban()
	net._bans_update(now + 1.0)
	var cleared: Array = net.board_sent.filter(func(e): return e[0] == Net.PREFIX + "banned/" + me and e[1] == "" and e[2] == true)
	res["own_ban_kept_on_the_boards"] = told_ok and cleared.size() == 1 and net.ban_told == ""
	# (a ban saved before build 78, without its stamp: told with its times)
	net.board_sent.clear()
	r.ban = {"until": int(t) + 3600, "at": int(t) - 60, "left": 3600.0}
	r.left_base = 3600.0
	r.left_ticks = Time.get_ticks_msec()
	net._bans_update(now + 2.0)
	var old_told: Array = net.board_sent.filter(func(e): return e[0] == Net.PREFIX + "banned/" + me and e[2] == true and str(e[1]).contains('"u":'))
	res["old_ban_told_too"] = old_told.size() == 1
	r.ban = {}
	net._bans_update(now + 3.0)
	# others' bans from the boards: the owner's stamp, for that ID: listed;
	# made up (no stamp, someone else's stamp, for another ID): not; taken
	# off: gone; run out: not shown
	net.banned_list.clear()
	var b1 := r_own.make_ban(mod.id, 7200)
	net.on_ban_message(Net.PREFIX + "banned/" + mod.id, JSON.stringify({"k": "banned", "n": "MODDY", "b": b1}).to_utf8_buffer())
	var fake_b := r_mod.make_ban(dev.id, 7200)
	net.on_ban_message(Net.PREFIX + "banned/" + dev.id, JSON.stringify({"k": "banned", "n": "FAKE", "b": fake_b}).to_utf8_buffer())
	net.on_ban_message(Net.PREFIX + "banned/" + dev.id, JSON.stringify({"k": "banned", "n": "WRONG", "b": b1}).to_utf8_buffer())
	net.on_ban_message(Net.PREFIX + "banned/" + dev.id, JSON.stringify({"k": "banned", "n": "NONE"}).to_utf8_buffer())
	var listed := net.banned_list.has(mod.id) and str(net.banned_list[mod.id]["n"]) == "MODDY" and not net.banned_list.has(dev.id)
	var gone_b := r_own.make_ban(own.id, -5)
	net.on_ban_message(Net.PREFIX + "banned/" + own.id, JSON.stringify({"k": "banned", "n": "OLDY", "b": gone_b}).to_utf8_buffer())
	var shown: Array = net.banned_now().map(func(e): return e[0])
	res["boards_list_real_bans"] = listed and shown == [mod.id]
	# (build 78) a ban from before build 78 (no stamp kept): its game tells
	# its times, and it's listed too (not with a made-up ID or a silly time)
	net.on_ban_message(Net.PREFIX + "banned/" + dev.id, JSON.stringify({"k": "banned", "n": "OLDBAN", "u": int(t) + 5000, "at": int(t) - 100}).to_utf8_buffer())
	net.on_ban_message(Net.PREFIX + "banned/notanid", JSON.stringify({"k": "banned", "n": "JUNK", "u": int(t) + 5000, "at": 1}).to_utf8_buffer())
	net.on_ban_message(Net.PREFIX + "banned/" + own.id, JSON.stringify({"k": "banned", "n": "FOREVER", "u": int(t) + 9999999999, "at": 1}).to_utf8_buffer())
	res["old_bans_listed_too"] = net.banned_list.has(dev.id) and str(net.banned_list[dev.id]["n"]) == "OLDBAN" \
		and not net.banned_list.has("notanid") and not (net.banned_list.has(own.id) and str(net.banned_list[own.id]["n"]) == "FOREVER")
	net.banned_list.erase(dev.id)
	net.banned_list.erase(own.id)
	# the Bans tab: the row, then UNBAN: a stamped unban kept for them, their
	# ban off the boards, the row gone
	dm._build()
	dm.press("tab3")
	dm._refresh_bans()
	var row_ok: bool = (dm.ban_rows[0]["node"] as Node3D).visible and (dm.ban_rows[0]["name"] as Label3D).text == "MODDY" \
		and not (dm.ban_rows[1]["node"] as Node3D).visible and str(dm.ban_ids[0]) == mod.id and not dm.ban_empty.visible
	var keep_owner := r.is_owner
	var keep_dev := r.is_developer
	r.is_owner = true
	r.is_developer = true
	# (this game is the owner now, for its stamp)
	Roles.test_owner_id = me
	net.board_sent.clear()
	dm.press("unban0")
	var sent_u: Array = net.board_sent.filter(func(e): return e[0] == Net.PREFIX + "unban/" + mod.id and e[2] == true)
	var u_ok := false
	if sent_u.size() == 1:
		var um = JSON.parse_string(str(sent_u[0][1]))
		u_ok = typeof(um) == TYPE_DICTIONARY and not Roles.check_unban(um.get("u", {}), mod.id).is_empty()
	var off: Array = net.board_sent.filter(func(e): return e[0] == Net.PREFIX + "banned/" + mod.id and e[1] == "" and e[2] == true)
	res["bans_tab_unban"] = row_ok and u_ok and off.size() == 1 and not net.banned_list.has(mod.id) \
		and dm.status_label.text.begins_with("Unbanned MODDY") and dm.ban_empty.visible
	# offline: it says so, and nothing's sent
	net.fake_online = false
	net.banned_list[mod.id] = {"n": "MODDY", "u": int(t) + 3600, "at": int(t)}
	dm._refresh_bans()
	net.board_sent.clear()
	dm.press("unban0")
	res["bans_tab_offline_says_so"] = net.board_sent.is_empty() and dm.status_label.text.begins_with("Can't reach the internet")
	net.banned_list.clear()
	dm.press("tab0")
	dm.status_label.text = ""
	r.is_owner = keep_owner
	r.is_developer = keep_dev
	Roles.test_owner_id = own.id
	# the role giver's BAN keeps it on the boards too
	net.fake_online = true
	net.board_sent.clear()
	var rgv: RoleGiver = m.rolegiver
	var keep_players: Dictionary = net.players
	var keep_r: Roles = rgv.roles
	rgv.roles = r_own
	net.players = {5: {"name": "TROLLY", "pid": mod.id, "peer": 90}}
	rgv.target = 5
	rgv.typed = "1d"
	rgv.ban_reason = Roles.BAN_REASONS[2]
	rgv._ban()
	var rg_told: Array = net.board_sent.filter(func(e): return e[0] == Net.PREFIX + "banned/" + mod.id and e[2] == true)
	res["ban_goes_on_the_boards"] = rg_told.size() == 1 and str(rg_told[0][1]).contains("TROLLY")
	rgv.roles = keep_r
	net.players = keep_players
	rgv.set_open(false)
	net.fake_online = keep_online
	# (build 81) spiritB's own game: the owner's ban holds (no UNBAN for him),
	# another owner's (PICKLES') he can lift himself; a PlayFab ban closes his
	# game again; the same for a DEVELOPER
	var v: Vents = m.vents
	var keep_sid: String = v.spirit_id
	v.spirit_id = me.sha256_text()
	var keep_pk3 := Roles.test_pickles_id
	Roles.test_pickles_id = mod.id
	r.receive_ban(r_own.make_ban(me, 3600, {}, "Hate speech (slurs or racial)"))
	r.quit_at = -1.0
	var owner_holds: bool = bool(r.ban.get("owner", false)) and not r.can_unban_self() and r.ban_reason() == "Swearing"
	var r_pickles: Roles = mk.call(mod, true)
	r.receive_ban(r_pickles.make_ban(me, 3600, {}, "Toxicity"))
	r.quit_at = -1.0
	var others_he_lifts: bool = not bool(r.ban.get("owner", true)) and r.can_unban_self()
	v.spirit_id = keep_sid
	var keep_role2: Dictionary = r.role
	r.role = {"role": "CO-DEVELOPER"}
	var dev_lifts_others: bool = r.can_unban_self()
	r.receive_ban(r_own.make_ban(me, 3600, {}, "Cheating"))
	r.quit_at = -1.0
	var dev_not_owners: bool = not r.can_unban_self()
	r.role = keep_role2
	Roles.test_pickles_id = keep_pk3
	v.spirit_id = me.sha256_text()
	r.ban = {}
	var pf: PlayFab = m.playfab
	var keep_fake: Callable = pf.fake
	var keep_state: String = pf.state
	pf.fake = func(_url: String, _body: Dictionary) -> Dictionary:
		return {"net": true, "code": 400, "json": {"code": 400, "error": "AccountBanned", "errorCode": 1002}}
	r.quit_at = -1.0
	pf.state = "off"
	pf.sign_in()
	var spirit_closes := pf.state == "banned" and r.quit_at > 0.0
	r.quit_at = -1.0
	pf.fake = keep_fake
	pf.state = keep_state
	v.spirit_id = keep_sid
	res["owner_bans_hold"] = owner_holds and others_he_lifts and dev_lifts_others and dev_not_owners and spirit_closes
	# (build 81) banned by this update: by its in-game ID or its PlayFab ID
	# (hashed), 2 days 5 minutes, swearing, the owner's (no lifting it
	# yourself); once, not again after it's lifted
	res["update_bans_spirit_and_entity"] = Roles.UPDATE_BANS.size() == 6 and Roles.UPDATE_BANS.has(keep_sid) \
		and Roles.UPDATE_BANS.has(v.spirit_pf) and Roles.UPDATE_BAN_SECS == 2 * 86400 + 5 * 60 \
		and Roles.UPDATE_BAN_WHY == "Swearing" and not Roles.UPDATE_BANS.has(me.sha256_text())
	r.ban = {}
	m.profile.set_value("roles", "update_ban", "")
	r.update_checked = ""
	r.check_update_ban()
	var not_us := r.ban.is_empty()
	Roles.test_update_bans = [me.sha256_text()]
	r.update_checked = ""
	r.check_update_ban()
	var tnow: float = m.identity.now_unix()
	var applied: bool = not r.ban.is_empty() and absf(float(r.ban["until"]) - (tnow + Roles.UPDATE_BAN_SECS)) < 5.0 \
		and r.ban_reason() == Roles.UPDATE_BAN_WHY and bool(r.ban.get("owner", false)) and not r.can_unban_self() \
		and m.ui.toast_text == "You have been banned"
	r.unban()
	r.update_checked = ""
	r.check_update_ban()
	var once: bool = r.ban.is_empty()
	# (by the PlayFab ID, once signed in)
	m.profile.set_value("roles", "update_ban", "")
	var keep_pfid: String = pf.playfab_id
	pf.playfab_id = "AB12CD34EF56A0FF"
	Roles.test_update_bans = ["AB12CD34EF56A0FF".sha256_text()]
	r.update_checked = ""
	r.check_update_ban()
	var by_pf: bool = not r.ban.is_empty()
	pf.playfab_id = keep_pfid
	Roles.test_update_bans = []
	r.ban = {}
	m.profile.set_value("roles", "update_ban", "")
	res["update_ban_works"] = not_us and applied and once and by_pf
	r.ban = keep_ban
	r.quit_fn = keep_quit
	Roles.test_owner_id = keep_tid
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	for p in paths:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	return res


## (build 78, live: three games) UNBAN without the Worker: the developer
## (BOSSY) bans PLAYY in BOSSY's room; a CO-DEVELOPER (DEVYY) who comes along
## later sees the ban (kept on the board) in the Bans tab and presses UNBAN;
## PLAYY's game gets it and can play again.
func _mp12_boss() -> Dictionary:
	var res := {}
	var net: Net = m.net
	Roles.test_owner_id = m.identity.id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	_mp2_setup("BOSSY", Vector3(0.0, 1.5, 15.0))
	m.roles.refresh()
	res["developer_bans"] = m.roles.is_developer and m.roles.can("ban")
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	var slot := {"s": -1}
	res["playy_joined"] = _mp2_run(60.0, func() -> bool:
		for s2 in net.players:
			if str(net.players[s2].get("name", "")) == "PLAYY" and str(net.players[s2].get("pid", "")) != "":
				slot["s"] = s2
				return true
		return false)
	if int(slot["s"]) < 0:
		return res
	var pid := str(net.players[slot["s"]].get("pid", ""))
	var rg: RoleGiver = m.rolegiver
	rg.target = int(slot["s"])
	rg.typed = "1d"
	rg.ban_reason = Roles.BAN_REASONS[3]
	rg._ban()
	res["ban_on_the_board"] = _mp2_run(10.0, func() -> bool: return net.banned_list.has(pid))
	# (the CO-DEVELOPER's UNBAN takes it off the board)
	res["unban_took_it_off"] = _mp2_run(170.0, func() -> bool: return not net.banned_list.has(pid))
	if net.in_room():
		net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


func _mp12_play() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var bk := CryptoKey.new()
	res["boss_key"] = _mp2_run(20.0, func() -> bool: return bk.load("user://mp12_boss.pem") == OK)
	Roles.test_owner_id = Identity.id_of(bk.save_to_string(true))
	var keep_quit: Callable = m.roles.quit_fn
	m.roles.quit_fn = func() -> void: pass
	var keep_path: String = m.profile_path
	m.profile_path = "user://mp12_play_profile.cfg"
	m.profile.set_value("roles", "ban", "")
	m.roles.ban = {}
	_mp2_setup("PLAYY", Vector3(3.0, 1.5, 12.0))
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "BOSSY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	res["got_banned"] = _mp2_run(40.0, func() -> bool: return not m.roles.ban.is_empty())
	m.roles.quit_at = -1.0
	_mp2_run(3.0)
	if net.in_room():
		net.leave("")
	_mp2_run(1.0)
	res["banned_no_rooms"] = m.roles.ban_left() > 0.0 and not net._can_go_online()
	res["unbanned"] = _mp2_run(170.0, func() -> bool: return m.roles.ban.is_empty())
	res["told_unbanned"] = m.ui.toast_text == "You were unbanned!"
	res["can_play_again"] = net._can_go_online()
	m.roles.quit_fn = keep_quit
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	Roles.test_owner_id = ""
	return res


func _mp12_dev() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var bk := CryptoKey.new()
	res["boss_key"] = _mp2_run(20.0, func() -> bool: return bk.load("user://mp12_boss.pem") == OK)
	Roles.test_owner_id = Identity.id_of(bk.save_to_string(true))
	# a CO-DEVELOPER: a pass from the developer's (BOSSY's) stamp
	var bi := Identity.new()
	bi.setup(false, "user://mp12_boss.pem")
	bi.finish()
	var rb := Roles.new()
	rb.main = m
	rb.identity = bi
	rb.player = P
	rb.is_owner = true
	var keep_path: String = m.profile_path
	m.profile_path = "user://mp12_dev_profile.cfg"
	_mp2_setup("DEVYY", Vector3(-2.0, 1.5, 12.0))
	m.profile.set_value("roles", "pass", JSON.stringify(rb.make_pass(m.identity.id, "CO-DEVELOPER")))
	m.roles.load_saved()
	res["co_developer"] = m.roles.role_name() == "CO-DEVELOPER" and m.roles.can_unban() and not m.roles.can("ban")
	# the ban came before we did: kept on the board, it shows in the Bans tab
	res["sees_the_ban"] = _mp2_run(120.0, func() -> bool:
		return net.banned_now().any(func(e): return str(e[1]["n"]) == "PLAYY"))
	var dm: DevMenu = m.devmenu
	dm._build()
	dm.press("tab3")
	dm._refresh_bans()
	var k := -1
	for i in range(dm.ban_ids.size()):
		if str(net.banned_list.get(str(dm.ban_ids[i]), {}).get("n", "")) == "PLAYY":
			k = i
	res["row_for_playy"] = k >= 0
	if k >= 0:
		dm.press("unban%d" % k)
	res["pressed_unban"] = dm.status_label.text.begins_with("Unbanned PLAYY")
	_mp2_run(10.0)
	m.profile.set_value("roles", "pass", "")
	m.roles.role = {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m.profile_path))
	m.profile_path = keep_path
	Roles.test_owner_id = ""
	return res


# ========================================== (build 116) the developer's bots

## Some seconds of the game, as main runs it (bots, the added ones, the round).
func _crowd_run(seconds: float, each := Callable(), dt := 1.0 / 72.0) -> Array:
	var ms := [0.0, 0.0, 0.0]
	var n := int(round(seconds / dt))
	for i in range(n):
		now += dt
		Bot.replans_left = 2
		var t0 := Time.get_ticks_usec()
		for b in m.bots:
			if b is CrowdBot:
				break
			b.update(dt, now)
		Bot.separate(m.bots)
		var t1 := Time.get_ticks_usec()
		m.crowd.update(dt, now)
		var t2 := Time.get_ticks_usec()
		m.game.update(dt, now)
		ms[0] += t1 - t0
		ms[1] += t2 - t1
		ms[2] += Time.get_ticks_usec() - t2
		if each.is_valid():
			each.call()
	return ms.map(func(x: float) -> float: return snappedf(x / 1000.0 / maxi(n, 1), 0.01))


func _crowd_check() -> Dictionary:
	var res := {}
	var cr: Crowd = m.crowd
	var g: Game = m.game
	var dm: DevMenu = m.devmenu
	var r: Roles = m.roles
	var ph: Phys = m.level.phys
	var was := [r.is_owner, r.is_developer, Roles.test_owner_id, m.profile_path, g.mode_idx, g.human_active, g.bot_count_idx]
	m.profile_path = "user://selftest_profile.cfg"
	m.profile.set_value("dev", "menu", true)
	seed(116)
	_reset(Vector3(2, 1.6, 9))
	cr.clock = now
	var ta := Time.get_ticks_usec()
	for i in range(60):
		m.level.nav.find_path(m.level.nav.random_good(), m.level.nav.random_good())
	res["one_way_over_move_points_ms"] = snappedf((Time.get_ticks_usec() - ta) / 60000.0, 0.01)
	# the ground GPU bots look at: still the real map
	res["ground_is_there"] = CrowdGround.ready() and CrowdGround.spots.size() > 30000
	var off := 0
	var wet := 0
	for i in range(700):
		var s := CrowdGround.any_spot()
		var lst := ph.gather(s.x, s.y + Bot.BOT_R, s.z, 1.2)
		var d := ph.sdf(s.x, s.y + Bot.BOT_R, s.z, lst)
		if d < Bot.BOT_R - 0.04 or ph.sdf(s.x, s.y + Bot.BOT_R - 0.06, s.z, lst) > Bot.BOT_R:
			off += 1
		if Pool.over(s.x, s.z, 0.1):
			wet += 1
	res["ground_dots_wrong_of_700"] = off
	res["ground_fits_the_map"] = off <= 7
	res["ground_stays_out_of_the_water"] = wet == 0
	# the tab: only the developer's own headsets (not other owners, not roles)
	dm.set_open(true)
	r.is_owner = false
	r.is_developer = false
	dm._show_page()
	var tab: Dictionary = dm.by_id["tab4"]
	res["nobody_else_sees_admin"] = not dm._shown(tab) and not dm.tab_labels[4].visible
	dm.press("tab4")
	dm.press("a_add")
	res["nobody_else_opens_it"] = dm.page != 4 and cr.want == 0
	r.is_owner = true
	Roles.test_owner_id = "SOMEONEELSE123456789"
	dm._show_page()
	res["other_owners_dont"] = not dm._shown(tab) and not dm.tab_labels[4].visible
	Roles.test_owner_id = m.identity.id
	r.is_developer = true
	dm._show_page()
	res["you_see_it"] = dm._shown(tab) and dm.tab_labels[4].visible and dm.tab_labels[4].text == "Admin"
	dm.press("tab4")
	var on_it := dm.controls.filter(func(c: Dictionary) -> bool: return int(c["page"]) == 4 and dm._shown(c)).map(func(c: Dictionary) -> String: return str(c["id"]) + ":" + str(c["kind"]))
	res["on_it"] = on_it
	res["one_box_one_button_and_gpu"] = on_it == ["bots:box", "a_add:button", "gpu:toggle"]
	res["the_button_is_green"] = (dm.by_id["a_add"]["fill"].material_override as StandardMaterial3D).albedo_color == DevMenu.ON
	var type := func(t: String) -> void:
		dm.press("bots")
		for c in t:
			dm.press("a_k" + c)
		dm.press("a_kOK")
	# 50 typed, green pressed: 50 bots
	g.set_human(true)
	g.stop_round(true)
	g.bot_count_idx = 0
	g.apply_bot_count()
	dm.press("a_add")
	res["nothing_typed_nothing_happens"] = cr.want == 0
	type.call("50")
	res["typed"] = dm.bots_text.text
	res["keys_only_while_typing"] = not dm.admin_keys.visible
	dm.press("a_add")
	_crowd_run(0.3)
	res["fifty_typed_fifty_there"] = cr.want == 50 and cr.list.size() == 50 and m.bots.size() == 59 and g.ents.size() == 51
	res["names_all_different"] = cr.list.map(func(b: CrowdBot) -> String: return b.pname).reduce(func(a: Dictionary, n: String) -> Dictionary: a[n] = true; return a, {}).size() == 50
	res["the_tab_says"] = dm.bots_note.text + " / " + dm.status_label.text
	# without GPU: they think like the others, and they get about
	var start := cr.list.map(func(b: CrowdBot) -> Vector3: return b.pos)
	var spread := [0.0]
	var jumps := [0.0, 0]
	var last := {}
	var watch := func() -> void:
		for b in cr.list:
			var p: Vector3 = b.where(now)
			if last.has(b.slot) and b.active and b.alive:
				var d: float = p.distance_to(last[b.slot])
				if d > 2.0:
					jumps[1] += 1 # (it fell off the island, and is back on it)
				else:
					jumps[0] = maxf(jumps[0], d)
			last[b.slot] = p
	res["ms_per_frame_50_thinking"] = _crowd_run(6.0, watch)
	var moved := 0
	var low := 0
	for b in cr.list:
		moved += 1 if b.pos.distance_to(start[b.slot]) > 1.0 else 0
		low += 1 if b.pos.y < -3.0 else 0
	res["they_get_about"] = [moved, low]
	res["most_of_them_moved"] = moved >= 42 and low <= 1
	res["they_glide"] = [snappedf(jumps[0], 0.01), jumps[1]]
	res["no_jerks"] = jumps[0] < 0.75 and jumps[1] <= 3
	res["some_climb"] = cr.list.filter(func(b: CrowdBot) -> bool: return b.pos.y > 1.6).size()
	# (build 117) no limit: 250 more without GPU. The ones after the first 50 go
	# from move point to move point: they get about and climb too
	type.call("250")
	dm.press("a_add")
	_crowd_run(1.2)
	res["three_hundred_without_gpu"] = cr.want == 300 and cr.list.size() == 300 and m.bots.size() == 309 and g.ents.size() == 301
	var far := {}
	for b in cr.list:
		far[b.slot] = b.where(now)
	last.clear()
	jumps[0] = 0.0
	jumps[1] = 0
	res["ms_per_frame_300_without_gpu"] = _crowd_run(4.0, watch)
	res["they_glide_300"] = [snappedf(jumps[0], 0.01), jumps[1]]
	res["no_jerks_300"] = jumps[0] < 0.75 and jumps[1] <= 3
	var on_rails := cr.list.slice(Crowd.THINKERS)
	res["rails_moved"] = on_rails.filter(func(b: CrowdBot) -> bool: return b.where(now).distance_to(far[b.slot]) > 0.8).size()
	res["most_of_the_others_moved"] = res["rails_moved"] >= 200
	res["some_of_them_climb"] = on_rails.filter(func(b: CrowdBot) -> bool: return b.where(now).y > 1.6).size()
	res["they_climb_too"] = res["some_of_them_climb"] >= 25
	var odd := 0
	for b: CrowdBot in on_rails:
		if (b.way & CrowdLook.F_RAIL) != 0 and b.lift < 0.01 and now > b.t1:
			var q := b.where(now)
			var lst := ph.gather(q.x, q.y, q.z, 1.5)
			if lst.is_empty() or ph.sdf(q.x, q.y, q.z, lst) > 0.9 or ph.sdf(q.x, q.y, q.z, lst) < 0.05:
				odd += 1
	res["standing_on_nothing"] = odd
	res["they_stand_on_things"] = odd <= 3
	type.call("0")
	dm.press("a_add")
	type.call("50")
	dm.press("a_add")
	_crowd_run(0.5)
	# the console's own BOTS button: only the nine
	g.cycle_bots()
	_crowd_run(0.05)
	res["bots_button_is_the_nine"] = m.bots.slice(0, 9).filter(func(b: Bot) -> bool: return b.active).size() == 3 and cr.list.all(func(b: CrowdBot) -> bool: return b.active) and g.ents.size() == 54
	g.bot_count_idx = 0
	g.apply_bot_count()
	# GPU on: no move points any more, down on the ground, and up to 200
	dm.press("gpu")
	res["gpu_is_on"] = cr.gpu and dm.by_id["gpu"]["label"].text == "ON"
	_crowd_run(1.6)
	res["all_on_the_ground"] = cr.list.all(func(b: CrowdBot) -> bool: return (b.way & CrowdLook.F_GROUND) != 0 and absf(b.where(now).y - Bot.BOT_R - CrowdGround.height(b.where(now).x, b.where(now).z)) < 0.6)
	type.call("150")
	dm.press("a_add")
	_crowd_run(0.5)
	res["two_hundred"] = cr.want == 200 and cr.list.size() == 200 and m.bots.size() == 209
	for b in cr.list:
		b.has_path = false
	var bad := [0, 0, 0]
	last.clear()
	jumps[0] = 0.0
	jumps[1] = 0
	var tick := [0]
	var inside := func() -> void:
		watch.call()
		tick[0] += 1
		if tick[0] % 9 != 0:
			return
		for b in cr.list:
			if b.slot % 4 != tick[0] / 9 % 4:
				continue
			var p: Vector3 = b.where(now)
			bad[2] += 1
			if Pool.over(p.x, p.z, 0.0):
				bad[1] += 1
			var lst := ph.gather(p.x, p.y + 0.1, p.z, 0.8)
			if not lst.is_empty() and ph.sdf(p.x, p.y + 0.1, p.z, lst) < 0.17:
				bad[0] += 1
	start = cr.list.map(func(b: CrowdBot) -> Vector3: return b.pos)
	_crowd_run(5.0, inside)
	res["in_a_wall_in_water_looked"] = bad.duplicate()
	res["never_in_walls"] = bad[0] <= bad[2] * 0.004 and bad[1] == 0
	res["gpu_glide"] = [snappedf(jumps[0], 0.01), jumps[1]]
	res["gpu_no_jerks"] = jumps[0] < 0.3 and jumps[1] == 0
	res["ms_per_frame_200_gpu"] = _crowd_run(4.0)
	moved = 0
	for b in cr.list:
		moved += 1 if b.pos.distance_to(start[b.slot]) > 1.0 else 0
	res["gpu_ones_moved"] = moved
	res["most_gpu_ones_moved"] = moved >= 180
	res["no_move_points"] = cr.list.all(func(b: CrowdBot) -> bool: return not b.has_path)
	res["cheaper_than_the_nine"] = float(res["ms_per_frame_200_gpu"][1]) < 2.5
	# the FLING HAMMER: off one flies, and comes down on the ground again
	var fl := cr.list[20]
	var p0 := fl.where(now)
	m.vents.clock = now
	m.vents.fling_bot(9 + 20, [300, 600, 100])
	var top := [0.0]
	_crowd_run(2.6, func() -> void: top[0] = maxf(top[0], fl.where(now).y - p0.y))
	res["flung_up_m"] = snappedf(top[0], 0.01)
	res["flung_and_down_again"] = top[0] > 1.0 and absf(fl.where(now).y - Bot.BOT_R - CrowdGround.height(fl.where(now).x, fl.where(now).z)) < 0.6 and not fl.dizzy
	# a thing the developer put in the way: they don't walk through it
	var ob: DevObjects = dm.objects
	ob.states[0] = ob.state(0).duplicate()
	var spot := CrowdGround.near_spot(-9.0, 3.0)
	var box := ph.add_box(spot + Vector3(0, 1.0, 0), Vector3(1.6, 1.0, 0.25), Basis.IDENTITY, "wood")
	ph.settle(PackedInt32Array([box]))
	var ins := [0, 0]
	for k in range(30):
		var q := CrowdGround.near_spot(spot.x + randf_range(-3, 3), spot.z + (2.5 if k % 2 == 0 else -2.5))
		cr.list[k].appear(q + Vector3(0, Bot.BOT_R, 0), now, CrowdLook.F_GROUND)
		cr.list[k].see_at = now
	_crowd_run(4.0, func() -> void:
		for k in range(30):
			var q: Vector3 = cr.list[k].where(now)
			ins[1] += 1
			if absf(q.x - spot.x) < 1.5 and absf(q.z - spot.z) < 0.2:
				ins[0] += 1)
	res["in_the_moved_thing"] = ins.duplicate()
	res["round_what_you_moved"] = ins[0] <= ins[1] * 0.002
	ph.park(box)
	ob.states.erase(0)
	# (build 117) no limit: 1000, then 4000. It costs about the same per frame,
	# the work takes turns; and everyone still moves
	var mem := OS.get_static_memory_usage()
	for more in ["800", "3000"]:
		type.call(more)
		dm.press("a_add")
		var t0 := Time.get_ticks_usec()
		var frames := 0
		while cr.list.size() < cr.want and frames < 3000:
			_crowd_run(1.0 / 72.0)
			frames += 1
		var n: int = cr.list.size()
		res["frames_until_%d_are_there" % n] = frames
		# (nobody stands around waiting for a turn to think)
		var idle := cr.list.filter(func(b: CrowdBot) -> bool: return b.from_p.distance_to(b.to_p) < 0.1).size()
		res["standing_of_%d" % n] = idle
		res["%d_are_off_right_away" % n] = idle < n / 4
		_crowd_run(1.0)
		far.clear()
		for i in range(0, n, n / 200):
			far[i] = cr.list[i].where(now)
		# (they may be back where they were after a while: looked at on the way)
		var went := {}
		var cost := []
		for k in range(3):
			cost = _crowd_run(1.0)
			for i in far:
				if cr.list[i].where(now).distance_to(far[i]) > 0.5:
					went[i] = true
		res["ms_per_frame_%d_gpu" % n] = cost
		var go := went.size()
		res["moved_of_200_out_of_%d" % n] = go
		res["%d_still_move" % n] = go >= 140
		res["%d_cost_about_the_same" % n] = float(cost[1]) < 3.5 and float(cost[2]) < 1.0
		var piles := [0, 0, 0]
		for k in range(13):
			piles[0 if k < 6 else (1 if k < 12 else 2)] += (cr.look.order[k] as Array).size()
		res["models_near_mid_tiny_%d" % n] = piles
		res["%d_all_drawn_few_of_them_big" % n] = piles[0] + piles[1] + piles[2] == n and piles[0] <= 90 and piles[1] <= 480
	res["four_thousand"] = cr.list.size() == 4000 and m.bots.size() == 4009 and g.ents.size() == 4001 and cr.alive_n == 4000
	res["kb_for_each"] = snappedf(float(OS.get_static_memory_usage() - mem) / 1024.0 / 3800.0, 0.1)
	# who's near whom (the map's squares): the same as asking everyone
	var at := CrowdGround.near_spot(-6.0, 6.0) + Vector3(0, Bot.BOT_R, 0)
	var got := cr.near(at, 3.0, 9999)
	var all := cr.list.filter(func(b: CrowdBot) -> bool: return b.where(now).distance_to(at) < 3.0)
	res["near_me"] = [got.size(), all.size()]
	res["near_is_right"] = got.size() > 0 and absi(got.size() - all.size()) <= all.size() / 4
	# (build 118) suddenly somewhere else in the crowd: a moment later the ones
	# right next to you have their real faces, and nobody close has a far-away one
	res["faces_with_gpu"] = _crowd_faces(cr)
	dm.press("gpu")
	_crowd_run(2.5)
	res["faces_without_gpu"] = _crowd_faces(cr)
	for k in ["faces_with_gpu", "faces_without_gpu"]:
		var f: Array = res[k]
		res["real_" + k] = f[0] > 20 and f[1] <= f[0] * 0.08 and f[2] > 40 and f[3] <= f[2] * 0.08
	res["ms_per_frame_4000_without_gpu"] = _crowd_run(1.0)
	dm.press("gpu")
	_crowd_run(0.2)
	# a crazy number: they come a few at a time, and 0 stops it
	type.call("999999999")
	res["a_long_number_fits"] = dm.bots_text.text == "999999999" and dm.bots_text.pixel_size < 0.0006
	dm.press("a_add")
	_crowd_run(0.4)
	res["a_crazy_number_comes_bit_by_bit"] = cr.want == 1000003999 and cr.list.size() > 4100 and cr.list.size() < 12000
	res["the_tab_then"] = dm.bots_note.text
	# 0: all gone
	type.call("0")
	dm.press("a_add")
	_crowd_run(0.05)
	res["zero_takes_them_away"] = cr.want == 0 and cr.list.is_empty() and m.bots.size() == 9 and g.ents.size() == 1
	dm.set_open(false)
	# IT taken away: someone else is IT
	cr.set_gpu(true)
	g.bot_count_idx = 1
	g.apply_bot_count()
	g.mode_idx = Game.mode_index("tag")
	cr.add(12)
	_crowd_run(0.2)
	g.start_countdown()
	_crowd_run(4.2)
	for e in g.ents:
		if e.it:
			e.it = false
			e.set_status_look("")
	g.make_it(cr.list[3])
	cr.clear()
	res["it_goes_on_without_them"] = g.state == "play" and g.ents.filter(func(e) -> bool: return e.it).size() == 1 and g.ents.size() == 4
	g.stop_round(true)
	# HORROR, and you're the monster: a blind one sees the added bots like the
	# others (only the ones near you, or that just took a step)
	g.bot_count_idx = 0
	g.apply_bot_count()
	cr.add(40)
	_crowd_run(0.4)
	g.mode_idx = Game.mode_index("horror")
	g.start_countdown()
	_crowd_run(3.6)
	for e in g.ents:
		e.infected = e == P
		e.set_status_look("monster" if e == P else "")
		e.stun_until = now + 30.0
	cr.list[5].appear(Vector3(P.body_pos.x + 1.2, 0.36, P.body_pos.z), now, CrowdLook.F_GROUND)
	_crowd_run(0.4, func() -> void: m.horror.update(1.0 / 72.0, now))
	var hz: Horror = m.horror
	res["the_monster_is_blind"] = hz.blind and g.state == "play"
	res["it_sees_the_one_next_to_it"] = hz.seen.has(cr.list[5]) and (hz.seen[cr.list[5]]["body"] as Node3D).visible and (hz.seen[cr.list[5]]["body"] as Node3D).global_position.distance_to(cr.list[5].pos) < 0.1
	# (everyone who runs shows, step by step: that's the rule for all bots)
	res["it_hears_all_forty"] = hz.seen.size() == 40
	P.infected = false
	P.set_status_look("")
	g.stop_round(true)
	hz.update(DT, now)
	hz.release()
	cr.clear()
	res["eyes_back"] = not hz.blind
	cr.set_gpu(true)
	# the same numbers for the graphics chip as for the rounds
	cr.add(1)
	_crowd_run(1.0)
	var one := cr.list[0]
	var xf: Transform3D = cr.look.piles[one.pile].get_instance_transform(one.pile_at)
	res["chip_has_its_numbers"] = xf == Transform3D(Basis(one.from_p, one.to_p, Vector3(one.t0 - cr.look.base, one.t1 - cr.look.base, one.face0)), Vector3(one.cycle0, one.flags, one.lift)) or DisplayServer.get_name() == "headless"
	cr.room_changed(false)
	res["gone_with_the_room"] = cr.list.is_empty() and not cr.gpu and m.bots.size() == 9
	g.mode_idx = was[4]
	g.bot_count_idx = was[6]
	g.set_human(was[5])
	g.apply_bot_count()
	g.stop_round(true)
	r.is_owner = was[0]
	r.is_developer = was[1]
	Roles.test_owner_id = was[2]
	m.profile.set_value("dev", "menu", false)
	m.profile_path = was[3]
	return res


func _crowdrounds_check() -> Dictionary:
	var res := {}
	var cr: Crowd = m.crowd
	var g: Game = m.game
	var was := [g.mode_idx, g.human_active, g.bot_count_idx]
	seed(117)
	_reset(Vector3(2, 1.6, 9))
	# the rounds, with GPU ones
	for pair in [["tag", 40], ["infection", 60], ["orbs", 30], ["sword", 24], ["lava", 30], ["combined", 30], ["horror", 24], ["infection", 900], ["lava", 900]]:
		res.merge(_crowd_round(pair[0], pair[1], true))
	# ...and without
	for pair in [["infection", 40], ["lava", 24], ["tag", 30], ["sword", 16], ["infection", 300], ["lava", 200]]:
		res.merge(_crowd_round(pair[0], pair[1], false))
	cr.room_changed(false)
	g.mode_idx = was[0]
	g.bot_count_idx = was[2]
	g.set_human(was[1])
	g.apply_bot_count()
	g.stop_round(true)
	return res


## Standing in a few places in the crowd, a third of a second after getting
## there: how many are right next to you and without their real face, how many
## close by and with the far-away one.
func _crowd_faces(cr: Crowd) -> Array:
	var eye: Vector3 = m.camera.global_position
	var out := [0, 0, 0, 0]
	var spots := [Vector3(-6, 1.2, 6), Vector3(8, 1.2, 4), Vector3(0, 1.2, -15), Vector3(-14, 1.2, 1), Vector3(12, 1.2, 12)]
	for i in range(6):
		# (and up where the ones without GPU climb)
		spots.append(m.level.nav.pos(m.level.nav.random_good()) + Vector3(0, 0.8, 0))
	for q: Vector3 in spots:
		m.camera.global_position = q
		_crowd_run(0.34)
		var near_to: float = minf(cr.look.near_to, 2.5) * 0.9
		for b in cr.list:
			var d := b.where(now).distance_to(q)
			if d < near_to:
				out[0] += 1
				out[1] += 1 if b.pile >= CrowdLook.KINDS else 0
			if d < 3.6:
				out[2] += 1
				out[3] += 1 if b.pile == CrowdLook.TINY else 0
	m.camera.global_position = eye
	return out


## A round with added bots only (and the nine off): does it go like a round?
func _crowd_round(mode: String, n: int, gpu: bool) -> Dictionary:
	var res := {}
	var cr: Crowd = m.crowd
	var g: Game = m.game
	var nm := "%s_%s" % [mode, "gpu" if gpu else "thinking"] + ("" if n <= 60 else "_%d" % n)
	g.stop_round(true)
	cr.clear()
	cr.set_gpu(gpu)
	g.bot_count_idx = 0
	g.apply_bot_count()
	g.human_active = false
	g.free_timer = -999.0
	g.mode_idx = Game.mode_index(mode)
	cr.add(n)
	_crowd_run(0.3 + n / 1000.0)
	g._rebuild_ents()
	g.start_countdown()
	var its := {}
	var hit := [0]
	var cost := _crowd_run(4.0)
	if g.state != "play":
		res[nm + "_starts"] = false
		return res
	var secs := 0.0
	var spored := 0
	var lava := mode in ["lava", "combined"]
	var high := 0
	if lava:
		# (straight to just before it reaches the ground)
		while Game.lava_height(g.lava_start, g._lava_rate(), g.elapsed) < -1.2:
			g.elapsed += 0.5
			g.timer -= 0.5
	while secs < (26.0 if mode in ["infection", "horror"] else 45.0 if mode == "tag" else (110.0 if lava else 15.0)) and g.state == "play":
		# (the lava takes a while to get there: bigger steps)
		cost = _crowd_run(1.0, Callable(), 1.0 / 30.0) if lava else _crowd_run(1.0)
		secs += 1.0
		if lava and g.lava_y < 0.3:
			high = g.ents.filter(func(e) -> bool: return e.alive and (e.where(now) as Vector3).y > 0.9).size()
		if lava and g.lava_y > 1.0:
			break
		for e in g.ents:
			if e.it:
				its[e] = true
			if e.health < Game.MAX_HEALTH:
				hit[0] += 1
		spored = g.ents.filter(func(e) -> bool: return e.infected).size()
		if (mode == "tag" and its.size() >= 4) or (mode in ["infection", "horror"] and spored >= n / 2) or (mode == "sword" and hit[0] > 3):
			break
	var out := g.ents.filter(func(e) -> bool: return not e.alive).size()
	var score := 0
	for e in g.ents:
		score += e.score
	match mode:
		"tag":
			res[nm] = [its.size(), secs]
			res[nm + "_goes_round"] = its.size() >= (3 if gpu else 2)
		"infection", "horror":
			res[nm] = [spored, secs, g.state]
			if not gpu:
				# (the first ones think for themselves, all through the round)
				res[nm + "_one_brain_each"] = cr.list.slice(0, Crowd.THINKERS).all(func(b: CrowdBot) -> bool: return b.ticket == 0 or b.see_at < now - 20.0)
			res[nm + "_spreads"] = spored >= (n / 5 if mode == "infection" and gpu else 3) or g.state == "results"
		"orbs":
			res[nm] = [score, out]
			res[nm + "_collected"] = score >= 3
		"sword":
			res[nm] = [hit[0], secs, out]
			res[nm + "_they_fight"] = hit[0] > 0
		"lava", "combined":
			res[nm] = [out, n, high, score, snappedf(g.lava_y, 0.01), secs, g.state]
			# (GPU ones only run up what's on the ground; the others climb)
			res[nm + "_they_go_up"] = high >= (n / 5 if gpu else n / 2)
			res[nm + "_the_lava_gets_some"] = out >= 1 if gpu else out < n / 2
	res[nm + "_ms"] = cost
	g.stop_round(true)
	g.human_active = true
	return res


## (build 116, live: three games) The developer, in someone else's room, adds
## 50 GPU bots on their Admin tab; someone without any rank tries to add some
## too, and comes in later. Everyone has the same bots in the same places (each
## game writes down where they are, once a second by the computer's clock), in a
## round too, without GPU too, and 0 takes them away everywhere.
##   rooms.sh 17
var mp17_at := {}


func _mp17_path(who: String) -> String:
	return _mp_arg("--ownerfile=").get_base_dir().path_join("where_%s.json" % who)


func _mp17_run(seconds: float, until := Callable()) -> bool:
	var cr: Crowd = m.crowd
	return _mp2_run(seconds, func() -> bool:
		var u := int(Time.get_unix_time_from_system())
		if not mp17_at.has(str(u)) and not cr.list.is_empty():
			var t: float = m.clock
			mp17_at[str(u)] = {"g": cr.gpu, "b": cr.list.map(func(b: CrowdBot) -> Array:
				var p := b.where(t)
				return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), (1 if b.it else 0) | (2 if b.infected else 0) | (4 if b.alive else 0) | (8 if b.heard_at >= 0.0 or not b.puppet else 0)])}
		return until.is_valid() and until.call())


func _mp17_save(who: String) -> void:
	var f := FileAccess.open(_mp17_path(who), FileAccess.WRITE)
	f.store_string(JSON.stringify(mp17_at))
	f.close()


## How far apart the same bots are in two games, at the same moments.
func _mp17_compare(who: String) -> Dictionary:
	var out := {"gpu": [], "gpu_600": [], "thinking": [], "same_looks": 0, "other_looks": 0, "moments": 0}
	var theirs = JSON.parse_string(FileAccess.get_file_as_string(_mp17_path(who)))
	if typeof(theirs) != TYPE_DICTIONARY:
		return out
	for u in theirs:
		if not mp17_at.has(u) or mp17_at[u]["g"] != theirs[u]["g"]:
			continue
		var a: Array = mp17_at[u]["b"]
		var b: Array = theirs[u]["b"]
		if a.size() != b.size():
			continue
		out["moments"] += 1
		for i in range(a.size()):
			# (someone who just came in hasn't heard of all of them yet)
			if (int(a[i][3]) & 8) == 0 or (int(b[i][3]) & 8) == 0:
				continue
			if int(a[i][3]) == int(b[i][3]):
				out["same_looks"] += 1
			else:
				out["other_looks"] += 1
			if (int(a[i][3]) & 4) != 0 and (int(b[i][3]) & 4) != 0:
				out[("gpu" if a.size() < 600 else "gpu_600") if mp17_at[u]["g"] else "thinking"].append(Vector3(a[i][0], a[i][1], a[i][2]).distance_to(Vector3(b[i][0], b[i][1], b[i][2])))
	for k in ["gpu", "gpu_600", "thinking"]:
		var l: Array = out[k]
		l.sort()
		out[k] = [l.size(), snappedf(l[l.size() / 2], 0.01), snappedf(l[int(l.size() * 0.95)], 0.01), snappedf(l[-1], 0.01)] if l.size() > 0 else []
	return out


func _mp17_host() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var cr: Crowd = m.crowd
	var g: Game = m.game
	# (the dev copy's stamp stands in for the developer's)
	var dk := CryptoKey.new()
	dk.load("user://mp17_dev.pem")
	Roles.test_owner_id = Identity.id_of(dk.save_to_string(true))
	_mp2_setup("HOSTY", Vector3(0.0, 1.5, 15.0))
	net.host_room(false)
	res["hosting"] = _mp2_run(10.0, func() -> bool: return net.in_room())
	res["developer_joined"] = _mp2_run(60.0, func() -> bool:
		return net.players.values().any(func(p): return str(p.get("role", "")) == "DEVELOPER"))
	res["their_bots_came"] = _mp17_run(30.0, func() -> bool: return cr.want == 50 and cr.list.size() == 50)
	res["gpu_ones"] = cr.gpu and not cr.puppets
	res["late_joined"] = _mp17_run(60.0, func() -> bool: return net.players.size() >= 3)
	_mp17_run(9.0)
	res["only_the_developer_may"] = cr.want == 50
	# a round of TAG with all of them
	g.mode_idx = Game.mode_index("tag")
	g.toggle_round()
	res["round_on"] = _mp17_run(8.0, func() -> bool: return g.state == "play")
	res["in_the_round"] = g.ents.size()
	_mp17_run(7.0)
	for e in g.ents:
		if e.it:
			e.it = false
			e.set_status_look("")
	g.make_it(cr.list[7])
	g._net({"e": "itnow", "k": g._k(cr.list[7])})
	_mp17_run(4.0)
	res["it_was"] = cr.list[7].tags
	g.stop_round(false)
	# (build 117) no limit: 550 more from the developer
	res["six_hundred"] = _mp17_run(40.0, func() -> bool: return cr.list.size() == 600)
	res["gpu_goes_off"] = _mp17_run(40.0, func() -> bool: return not cr.gpu)
	_mp17_run(8.0)
	res["still_six_hundred"] = cr.list.size() == 600
	res["all_gone_again"] = _mp17_run(30.0, func() -> bool: return cr.want == 0 and cr.list.is_empty())
	res["moves_sent"] = cr.stats.duplicate()
	_mp2_run(5.0)
	for who in ["dev", "late"]:
		var c := _mp17_compare(who)
		res["with_" + who] = c
		res["same_places_" + who] = c["gpu"].size() == 4 and c["gpu"][0] > 300 and c["gpu"][1] < 0.3 and c["gpu"][2] < 0.9
		res["same_places_600_" + who] = c["gpu_600"].size() == 4 and c["gpu_600"][0] > 1200 and c["gpu_600"][1] < 0.3 and c["gpu_600"][2] < 1.0
		res["same_places_without_gpu_" + who] = c["thinking"].size() == 4 and c["thinking"][1] < 0.9
		res["same_looks_" + who] = c["same_looks"] > 50 * c["other_looks"]
	_mp2_run(20.0, func() -> bool: return net.players.size() == 1)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


func _mp17_dev() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var cr: Crowd = m.crowd
	var dm: DevMenu = m.devmenu
	Roles.test_owner_id = m.identity.id
	if not P.owned.has("owner_badge"):
		P.owned.append("owner_badge")
	_mp2_setup("DEVY", Vector3(3.0, 1.5, 12.0))
	m.roles.refresh()
	res["developer"] = m.roles.is_developer and m.roles.main_owner()
	var box := {"id": ""}
	res["sees_room"] = _mp2_run(40.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room":
				box["id"] = e[0]
				return true
		return false)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	_mp2_run(2.0)
	m.profile.set_value("dev", "menu", true)
	dm.set_open(true)
	dm.press("tab4")
	res["on_the_tab"] = dm.page == DevMenu.ADMIN
	dm.press("gpu")
	dm.press("bots")
	dm.press("a_k5")
	dm.press("a_k0")
	dm.press("a_add")
	res["told"] = dm.status_label.text
	res["fifty_here_too"] = _mp17_run(10.0, func() -> bool: return cr.list.size() == 50 and cr.gpu)
	res["theirs_not_mine"] = cr.puppets and cr.list.all(func(b: CrowdBot) -> bool: return b.puppet)
	_mp17_run(1.5)
	dm._refresh_admin()
	res["tab_says_so"] = dm.bots_note.text == "50 now. 0 takes them away" and dm.by_id["gpu"]["label"].text == "ON"
	res["late_one_in"] = _mp17_run(60.0, func() -> bool: return net.players.size() >= 3)
	res["round_here"] = _mp17_run(40.0, func() -> bool: return m.game.state == "play")
	res["all_in_it"] = _mp17_run(3.0, func() -> bool: return m.game.ents.size() >= 52)
	res["their_it_is_it_here"] = _mp17_run(14.0, func() -> bool: return cr.list[7].it and (cr.list[7].flags & CrowdLook.F_IT) != 0)
	res["round_over_here"] = _mp17_run(20.0, func() -> bool: return m.game.state != "play")
	_mp17_run(1.0)
	dm.press("bots")
	for k in ["5", "5", "0"]:
		dm.press("a_k" + k)
	dm.press("a_add")
	res["six_hundred_here_too"] = _mp17_run(10.0, func() -> bool: return cr.list.size() == 600)
	_mp17_run(3.0)
	res["heard_of_all_of_them"] = cr.list.filter(func(b: CrowdBot) -> bool: return b.heard_at >= 0.0).size() == 600
	_mp17_run(5.0)
	dm.press("gpu")
	res["off_here_too"] = _mp17_run(6.0, func() -> bool: return not cr.gpu)
	_mp17_run(10.0)
	dm.press("bots")
	dm.press("a_k0")
	dm.press("a_add")
	res["gone_here_too"] = _mp17_run(6.0, func() -> bool: return cr.list.is_empty())
	res["moves_heard"] = cr.stats.duplicate()
	_mp17_save("dev")
	dm.set_open(false)
	_mp2_run(9.0)
	net.leave("")
	_mp2_run(1.0)
	Roles.test_owner_id = ""
	return res


func _mp17_late() -> Dictionary:
	var res := {}
	var net: Net = m.net
	var cr: Crowd = m.crowd
	_mp2_setup("LATEY", Vector3(-2.0, 1.5, 12.0))
	var box := {"id": ""}
	res["sees_room_with_two"] = _mp2_run(80.0, func() -> bool:
		for e in net.room_list():
			if e[1]["name"] == "HOSTY's room" and int(e[1]["n"]) >= 2:
				box["id"] = e[0]
				return true
		return false)
	_mp2_run(8.0)
	net.join_room(box["id"])
	res["joined"] = _mp2_run(30.0, func() -> bool: return net.mode == Net.JOINED)
	if not res["joined"]:
		return res
	res["has_them_all"] = _mp17_run(12.0, func() -> bool: return cr.list.size() == 50 and cr.gpu)
	var t0: float = m.clock
	res["knows_where_all_are"] = _mp17_run(6.0, func() -> bool: return cr.list.all(func(b: CrowdBot) -> bool: return b.heard_at >= 0.0))
	res["secs_until_then"] = snappedf(m.clock - t0, 0.01)
	res["no_tab_here"] = not m.devmenu.allowed() and (not m.devmenu.by_id.has("tab4") or not m.devmenu._shown(m.devmenu.by_id["tab4"]))
	# not the developer: nothing happens
	net.send_event_host({"t": "xb", "n": 77})
	_mp17_run(5.0)
	res["nothing_happened"] = cr.want == 50
	_mp17_run(40.0, func() -> bool: return m.game.state == "play")
	res["six_hundred_here_too"] = _mp17_run(60.0, func() -> bool: return cr.list.size() == 600)
	res["off_here_too"] = _mp17_run(45.0, func() -> bool: return not cr.gpu)
	res["gone_here_too"] = _mp17_run(30.0, func() -> bool: return cr.list.is_empty())
	_mp17_save("late")
	_mp2_run(8.0)
	net.leave("")
	_mp2_run(1.0)
	return res
