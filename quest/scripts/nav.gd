class_name Nav
extends RefCounted
## Bot navigation graph (exported from the web build): ground + perch nodes,
## walk and ballistic-jump edges stored CSR-style, A* path finding.

const G := 9.8
const BOT_R := 0.36

var n := 0
var nx := PackedFloat32Array()
var ny := PackedFloat32Array()
var nz := PackedFloat32Array()
var nr := PackedFloat32Array()
var nkind := PackedInt32Array()
var nregion := PackedInt32Array()
var ngood := PackedByteArray()
var e_start := PackedInt32Array()
var e_from := PackedInt32Array()
var e_to := PackedInt32Array()
var e_jump := PackedByteArray()
var e_cost := PackedFloat32Array()
var good_list := PackedInt32Array()
var launch_t := -1.0
var path_ok := false

## Rising lava (set by the game during lava rounds). Edge costs are seconds, so
## a route knows when it reaches each spot: a spot is off-limits if the lava
## will have covered it by then.
var lava_on := false
var lava_start := 0.0
var lava_rate := 1.0
var lava_elapsed := 0.0
## seconds left in the round
var lava_left := 0.0
## the meadow floor: once the lava covers it the islands are cut apart, and
## anywhere that won't last the round is a trap
const FLOOR_Y := 0.4
## bots are a little slower than the ideal edge times
const LAVA_SLACK := 1.3
const LAVA_MARGIN := 0.45
## floods allowed this frame (reset by the frame loop; they're not cheap)
static var floods_left := 1

var _g := PackedFloat32Array()
var _came := PackedInt32Array()
var _closed := PackedByteArray()
var _hk := PackedFloat32Array()
var _hv := PackedInt32Array()


func load_level(level: Dictionary) -> void:
	# (build 89: maybe another map's than before)
	good_list = PackedInt32Array()
	e_from = PackedInt32Array()
	e_to = PackedInt32Array()
	e_jump = PackedByteArray()
	e_cost = PackedFloat32Array()
	x_out = {}
	_saved_cost = {}
	_saved_good = {}
	var nodes: Array = level["nodes"]
	var edges: Array = level["edges"]
	n = nodes.size()
	nx.resize(n)
	ny.resize(n)
	nz.resize(n)
	nr.resize(n)
	nkind.resize(n)
	nregion.resize(n)
	ngood.resize(n)
	e_start.resize(n + 1)
	var ei := 0
	for i in range(n):
		var nd: Array = nodes[i]
		nx[i] = nd[0]
		ny[i] = nd[1]
		nz[i] = nd[2]
		nr[i] = nd[3]
		nkind[i] = int(nd[4])
		nregion[i] = int(nd[5])
		ngood[i] = int(nd[6])
		if ngood[i] == 1:
			good_list.append(i)
		e_start[i] = ei
		for e in edges[i]:
			e_from.append(i)
			e_to.append(int(e[0]))
			e_jump.append(int(e[1]))
			e_cost.append(float(e[2]))
			ei += 1
	e_start[n] = ei


## (V2.5.2) Spots and ways added after loading (new places: the SHROOM
## MINE's bridge and island). A new way gets the next edge number after all
## the others (so the loaded ones keep theirs), listed under the spot it
## leaves from.
var x_out := {}


func add_spot(p: Vector3, radius: float, region: int) -> int:
	nx.append(p.x)
	ny.append(p.y)
	nz.append(p.z)
	nr.append(radius)
	nkind.append(0)
	nregion.append(region)
	ngood.append(1)
	good_list.append(n)
	# (no loaded ways out of it)
	e_start.append(e_start[n])
	n += 1
	return n - 1


func add_way(a: int, b: int, jump: bool, cost: float) -> int:
	var ei := e_from.size()
	e_from.append(a)
	e_to.append(b)
	e_jump.append(1 if jump else 0)
	e_cost.append(cost)
	var lst: PackedInt32Array = x_out.get(a, PackedInt32Array())
	lst.append(ei)
	x_out[a] = lst
	return ei


## Both ways between two spots, at running speed.
func link(a: int, b: int) -> void:
	var c := pos(a).distance_to(pos(b)) / 4.5
	add_way(a, b, false, c)
	add_way(b, a, false, c)


## Switch a set of spots on or off (HARD's sky stairs): off, they aren't
## wandered to and no route leads into or out of them.
var _saved_cost := {}
var _saved_good := {}


func set_nodes_enabled(nodes: PackedInt32Array, on: bool) -> void:
	var set_ := {}
	for i in nodes:
		set_[i] = true
		if not _saved_good.has(i):
			_saved_good[i] = ngood[i]
		ngood[i] = _saved_good[i] if on else 0
	for ei in range(e_from.size()):
		if set_.has(e_from[ei]) or set_.has(e_to[ei]):
			if not _saved_cost.has(ei):
				_saved_cost[ei] = e_cost[ei]
			e_cost[ei] = _saved_cost[ei] if on else INF
	good_list = PackedInt32Array()
	for i in range(n):
		if ngood[i] == 1:
			good_list.append(i)


## Lava height `ahead` seconds from now (-1e9 when there is no lava).
func lava_at(ahead: float) -> float:
	if not lava_on:
		return -1e9
	return Game.lava_height(lava_start, lava_rate, lava_elapsed + ahead)


## Will the floor be under the lava within `within` seconds? From then on,
## anywhere that won't last the round is a trap (there's no way back down).
func floor_flooded(within := 30.0) -> bool:
	return lava_on and lava_at(within) > FLOOR_Y - 0.12


## Will the lava have covered this spot by the time a bot gets there?
func flooded(node: int, arrive: float) -> bool:
	return lava_on and ny[node] - 0.12 < lava_at(arrive * LAVA_SLACK) + LAVA_MARGIN


## (build 93) No way over the ground goes through the pool, and nobody's sent to
## a spot in the middle of it (the old map: the new one's list was made so).
func round_the_pool() -> void:
	var wet := {}
	for i in range(n):
		if ny[i] < 1.0 and ny[i] > -1.0 and Pool.over(nx[i], nz[i], 0.3):
			wet[i] = true
			ngood[i] = 0
	for ei in range(e_from.size()):
		var a := e_from[ei]
		var b := e_to[ei]
		if wet.has(a) or wet.has(b):
			e_cost[ei] = INF
		elif e_jump[ei] == 0 and ny[a] < 1.0 and ny[b] < 1.0:
			for k in range(1, 12):
				var f := k / 12.0
				if Pool.over(lerpf(nx[a], nx[b], f), lerpf(nz[a], nz[b], f), 0.36):
					e_cost[ei] = INF
					break
	good_list = PackedInt32Array()
	for i in range(n):
		if ngood[i] == 1:
			good_list.append(i)


## Close every edge whose walk line or jump arc passes through one of the
## given colliders (props added at runtime, like the mirror).
func block_colliders(phys: Phys, cols: PackedInt32Array) -> int:
	var blocked := 0
	for ei in range(e_from.size()):
		if e_cost[ei] == INF:
			continue
		var a := pos(e_from[ei])
		var b := pos(e_to[ei])
		# (nowhere near any of them, seen from above: nothing to try)
		var near := PackedInt32Array()
		for c in cols:
			var q := Vector2(phys.cx[c], phys.cz[c])
			if Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(q) < phys.cbr[c] + BOT_R + 0.05:
				near.append(c)
		if near.is_empty():
			continue
		var steps := maxi(4, ceili(a.distance_to(b) / 0.2))
		var v := Vector3.ZERO
		var t_total := 0.0
		if e_jump[ei] == 1:
			v = launch(a, b, 1e9, 1e9)
			t_total = launch_t
		for k in range(steps + 1):
			var f := float(k) / steps
			var p := a.lerp(b, f)
			if e_jump[ei] == 1 and t_total > 0.0:
				var t := f * t_total
				p = a + v * t + Vector3(0, -0.5 * G * t * t, 0)
			var hit := false
			for c in near:
				if phys.sdf_one(c, p.x, p.y, p.z) < BOT_R:
					hit = true
					break
			if hit:
				e_cost[ei] = INF
				blocked += 1
				break
	return blocked


func pos(i: int) -> Vector3:
	return Vector3(nx[i], ny[i], nz[i])


## Ballistic launch from s to e peaking a little above the higher point.
## Sets launch_t (flight time, -1 if too demanding) and returns velocity.
func launch(s: Vector3, e: Vector3, max_h := 9.5, max_v := 11.8) -> Vector3:
	var dx := e.x - s.x
	var dz := e.z - s.z
	var dxz := sqrt(dx * dx + dz * dz)
	var apex := maxf(s.y, e.y) + 0.6 + dxz * 0.09
	var vy := sqrt(2.0 * G * (apex - s.y))
	var t := vy / G + sqrt(2.0 * (apex - e.y) / G)
	var vh := dxz / t
	if vh > max_h or vy > max_v:
		launch_t = -1.0
		return Vector3.ZERO
	launch_t = t
	if dxz > 1e-6:
		return Vector3(dx / dxz * vh, vy, dz / dxz * vh)
	return Vector3(0.0, vy, 0.0)


func nearest(x: float, y: float, z: float, good_only := true) -> int:
	var best := -1
	var bs := 1e18
	for i in range(n):
		if good_only and ngood[i] == 0:
			continue
		var dx := nx[i] - x
		var dz := nz[i] - z
		var dy := ny[i] - y
		if dy > 0.0:
			dy *= 2.2
		else:
			dy *= 1.2
		var s := dx * dx + dz * dz + dy * dy
		if s < bs:
			bs = s
			best = i
	return best


func random_good() -> int:
	return good_list[randi() % good_list.size()]


func _heur(i: int, gx: float, gy: float, gz: float) -> float:
	var dx := nx[i] - gx
	var dy := ny[i] - gy
	var dz := nz[i] - gz
	return sqrt(dx * dx + dy * dy + dz * dz) / 9.0


func _hpush(k: float, v: int) -> void:
	_hk.append(k)
	_hv.append(v)
	var i := _hk.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if _hk[p] <= k:
			break
		_hk[i] = _hk[p]
		_hv[i] = _hv[p]
		i = p
	_hk[i] = k
	_hv[i] = v


func _hpop() -> int:
	var top := _hv[0]
	var last := _hk.size() - 1
	var lk := _hk[last]
	var lv := _hv[last]
	_hk.resize(last)
	_hv.resize(last)
	var size := last
	if size > 0:
		var i := 0
		while true:
			var l := 2 * i + 1
			var r := l + 1
			var m := i
			var mk := lk
			if l < size and _hk[l] < mk:
				m = l
				mk = _hk[l]
			if r < size and _hk[r] < mk:
				m = r
			if m == i:
				break
			_hk[i] = _hk[m]
			_hv[i] = _hv[m]
			i = m
		_hk[i] = lk
		_hv[i] = lv
	return top


## A*: returns the edge indices from start to goal (path_ok tells success).
func find_path(start: int, goal: int) -> PackedInt32Array:
	path_ok = false
	var out := PackedInt32Array()
	if start < 0 or goal < 0:
		return out
	if start == goal:
		path_ok = true
		return out
	if _g.size() != n:
		_g.resize(n)
		_came.resize(n)
		_closed.resize(n)
	_g.fill(INF)
	_came.fill(-1)
	_closed.fill(0)
	_hk.clear()
	_hv.clear()
	var gx := nx[goal]
	var gy := ny[goal]
	var gz := nz[goal]
	_g[start] = 0.0
	_hpush(_heur(start, gx, gy, gz), start)
	while _hk.size() > 0:
		var c := _hpop()
		if _closed[c] == 1:
			continue
		if c == goal:
			break
		_closed[c] = 1
		var gc := _g[c]
		for ei in range(e_start[c], e_start[c + 1]):
			var to := e_to[ei]
			var ng := gc + e_cost[ei]
			if ng < _g[to] and not flooded(to, ng):
				_g[to] = ng
				_came[to] = ei
				_hpush(ng + _heur(to, gx, gy, gz), to)
		if x_out.has(c):
			for ei in x_out[c]:
				var to := e_to[ei]
				var ng := gc + e_cost[ei]
				if ng < _g[to] and not flooded(to, ng):
					_g[to] = ng
					_came[to] = ei
					_hpush(ng + _heur(to, gx, gy, gz), to)
	if _g[goal] == INF:
		return out
	var cur := goal
	while cur != start:
		var ei := _came[cur]
		if ei < 0:
			return PackedInt32Array()
		out.append(ei)
		cur = e_from[ei]
	out.reverse()
	path_ok = true
	return out


## Travel time (s) from `start` to every spot, avoiding spots the lava gets to
## first. Read the result with flood_time(); unreachable spots are INF.
func flood(start: int) -> void:
	if _g.size() != n:
		_g.resize(n)
		_came.resize(n)
		_closed.resize(n)
	_g.fill(INF)
	_came.fill(-1)
	_closed.fill(0)
	_hk.clear()
	_hv.clear()
	if start < 0:
		return
	_g[start] = 0.0
	_hpush(0.0, start)
	while _hk.size() > 0:
		var c := _hpop()
		if _closed[c] == 1:
			continue
		_closed[c] = 1
		var gc := _g[c]
		for ei in range(e_start[c], e_start[c + 1]):
			var to := e_to[ei]
			var ng := gc + e_cost[ei]
			if ng < _g[to] and not flooded(to, ng):
				_g[to] = ng
				_came[to] = ei
				_hpush(ng, to)
		if x_out.has(c):
			for ei in x_out[c]:
				var to := e_to[ei]
				var ng := gc + e_cost[ei]
				if ng < _g[to] and not flooded(to, ng):
					_g[to] = ng
					_came[to] = ei
					_hpush(ng, to)


func flood_time(node: int) -> float:
	return _g[node]


## A spot with no routes out of it (a ledge you can only leave by luck).
func dead_end(node: int) -> bool:
	return node < 0 or (e_start[node + 1] == e_start[node] and not x_out.has(node))


## Where to start a route from someone at (x, y, z): the nearest spot, unless
## that's a dead end, in which case the nearest one with routes out.
func route_start(x: float, y: float, z: float) -> int:
	var s := nearest(x, y, z, false)
	return nearest(x, y, z, true) if dead_end(s) else s
