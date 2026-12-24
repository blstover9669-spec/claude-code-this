class_name Phys
extends RefCounted
## Signed-distance collision world (port of the web build's physics.js).
## Colliders are spheres, oriented boxes, capsules, rounded vertical
## cylinders and (half) ellipsoids, stored in flat packed arrays, and (V2.4.1)
## grids of numbers you can dig into (VoxelTerrain).

const SPHERE := 0
const BOX := 1
const CAPSULE := 2
const CYL := 3
const ELLIPSOID := 4
const GRID := 5
const BLOCKS := 6
const EPS := 0.0015
const MIN_STEP := 0.003
## material -> [slip, bounce]
const MATS := {
	"grass": [0.0, 0.0], "wood": [0.0, 0.0], "stone": [0.0, 0.0], "cap": [0.0, 0.0],
	"shroom": [0.0, 1.0], "crystal": [0.8, 0.0], "leaf": [0.0, 0.0], "cloud": [0.0, 0.0],
	# (build 89) the new map's slide
	"slide": [0.97, 0.0],
}

var count := 0
var ctype := PackedInt32Array()
var cmat := PackedStringArray()
var cslip := PackedFloat32Array()
var cbounce := PackedFloat32Array()
var cx := PackedFloat64Array()
var cy := PackedFloat64Array()
var cz := PackedFloat64Array()
var cbr := PackedFloat64Array()
var cp := PackedFloat64Array()
## carving colliders (1): they hollow out the solids instead of adding to them
var cneg := PackedByteArray()
## (build 76) turned colliders (1): a rounded cylinder or an ellipsoid the
## Developer menu's Rotation turned; its own directions are in cp (where a
## box keeps its directions), and it's worked out in them. (Spheres, boxes and
## capsules turn by themselves.)
var crot := PackedByteArray()
## GRID colliders: their VoxelTerrain (by collider index)
var grids := {}
## (build 95) the BLOCKS collider: ShroomCraft's world
var blocks: BlockWorld = null
## (build 93: everywhere, not only in REAL SCRAMBLE) the pool's a real one
## (Pool): a ball rolled along x is taken out of these two colliders, the main
## island's top and its underside: [x from, x to, y, z, its radius]. -1: none.
var bowl_i := -1
var bowl_j := -1
var bowl := PackedFloat64Array()
## (build 94) ...and the stream's trench, out of the top: spots canal_c apart,
## canal_w in a row, the first at canal_x, canal_z, the last ones past canal_x2,
## canal_z2: how far each is from its middle line, and the ball its round shape
## there is a part of (how big, how high its middle is). None: empty.
var canal := PackedVector3Array()
var canal_x := 0.0
var canal_z := 0.0
var canal_x2 := 0.0
var canal_z2 := 0.0
var canal_c := 0.2
var canal_w := 0

var hit_col := -1
# sphere_cast results
var res_pos := Vector3.ZERO
var res_n := Vector3.UP
var res_col := -1
# resolve_sphere results
var rs_pos := Vector3.ZERO
var rs_vel := Vector3.ZERO
var rs_n := Vector3.UP
var rs_col := -1
var rs_ground := false
var rs_ground_col := -1
var rs_impact := 0.0


func load_level(level: Dictionary) -> void:
	var cols: Array = level["colliders"]
	count = cols.size()
	ctype.resize(count)
	cmat.resize(count)
	cslip.resize(count)
	cbounce.resize(count)
	cx.resize(count)
	cy.resize(count)
	cz.resize(count)
	cbr.resize(count)
	cp.resize(count * 13)
	cneg.resize(count)
	cneg.fill(0)
	crot.resize(count)
	crot.fill(0)
	for i in range(count):
		var c: Dictionary = cols[i]
		ctype[i] = int(c["t"])
		var m: String = c["m"]
		cmat[i] = m
		var props: Array = MATS.get(m, [0.0, 0.0])
		cslip[i] = props[0]
		cbounce[i] = props[1]
		var cc: Array = c["c"]
		cx[i] = cc[0]
		cy[i] = cc[1]
		cz[i] = cc[2]
		cbr[i] = c["br"]
		var p: Array = c["p"]
		for k in range(13):
			cp[i * 13 + k] = float(p[k]) if k < p.size() else 0.0
		# (build 90) an ellipsoid that's turned (a petal, a leaf)
		crot[i] = int(c.get("r", 0))
	_build_grid()


## V2.0: the map has hundreds of colliders, so gather() looks them up in a grid
## of 4 m columns instead of checking every one. The level's own colliders are
## filed where they were loaded; any added later are always checked one by one
## (so those can move freely). A level collider only ever moves away from where
## it was filed (wrecked, a HARD cloud switched off) and back, and every one
## found is still checked exactly, so nothing is ever missed.
const CELL := 4.0
var grid := {}
var layers := {}
## searches up to this big go by layers
const SMALL := 3.0
var grid_n := 0
var _seen := PackedInt32Array()
var _seen_k := 0
## colliders added later that are in use (in order): moved far away (below
## -4000) they drop out of it, and come back when moved back
var tail := PackedInt32Array()


## (build 90) ...and the ones that stay where they are for good (the boards, the
## mirror): filed in the grid like the map's own, so a search somewhere else
## doesn't have to look at them.
var settled := {}


func settle(list: PackedInt32Array) -> void:
	if grid_n == 0:
		return
	if _seen.size() < count:
		_seen.resize(count)
	for i in list:
		if i < grid_n or (i >= more_a and i < more_b) or settled.has(i):
			continue
		_tail_drop(i)
		settled[i] = true
		_file(i)


func _tail_add(i: int) -> void:
	if i < grid_n or grid_n == 0 or (i >= more_a and i < more_b) or settled.has(i):
		return
	var at := tail.bsearch(i)
	if at < tail.size() and tail[at] == i:
		return
	tail.insert(at, i)


func _tail_drop(i: int) -> void:
	var at := tail.bsearch(i)
	if at < tail.size() and tail[at] == i:
		tail.remove_at(at)


## (build 89) Another map while the game runs. Every collider keeps its number
## (other parts of the game know theirs by it): the old map's go far away for
## good, but for the first `keep`, which are the same on both (the main
## island), and the new one's come after the last. Returns how much further on
## they are than in the map's own list.
var more_a := 0
var more_b := 0


func switch_level(level: Dictionary, keep: int) -> int:
	for i in range(keep, grid_n):
		park(i)
	for i in range(more_a, more_b):
		park(i)
	var cols: Array = level["colliders"]
	more_a = count
	more_b = count + cols.size() - keep
	for k in range(keep, cols.size()):
		var c: Dictionary = cols[k]
		var m: String = c["m"]
		var props: Array = MATS.get(m, [0.0, 0.0])
		ctype.append(int(c["t"]))
		cmat.append(m)
		cslip.append(props[0])
		cbounce.append(props[1])
		var cc: Array = c["c"]
		cx.append(cc[0])
		cy.append(cc[1])
		cz.append(cc[2])
		cbr.append(c["br"])
		var p: Array = c["p"]
		for j in range(13):
			cp.append(float(p[j]) if j < p.size() else 0.0)
		cneg.append(0)
		crot.append(int(c.get("r", 0)))
	count = more_b
	var was := tail
	_build_grid(keep)
	for i in was:
		_tail_add(i)
	return more_a - keep


func _build_grid(first := -1) -> void:
	grid = {}
	layers = {}
	grid_n = count if first < 0 else first
	var list := range(count)
	if first >= 0:
		list = range(first) + range(more_a, more_b)
	for i in list:
		_file(i)
	for i in settled.keys():
		# (the old map's boards are gone, the new one's are still to come)
		if cy[i] > -4000.0:
			_file(i)
		else:
			settled.erase(i)
	_seen.resize(count)
	_seen.fill(0)
	tail = PackedInt32Array()


func _file(i: int) -> void:
	var r := cbr[i]
	var y0 := floori((cy[i] - r) / CELL)
	var y1 := floori((cy[i] + r) / CELL)
	for gx in range(floori((cx[i] - r) / CELL), floori((cx[i] + r) / CELL) + 1):
		for gz in range(floori((cz[i] - r) / CELL), floori((cz[i] + r) / CELL) + 1):
			var key := Vector2i(gx, gz)
			var lst: PackedInt32Array = grid.get(key, PackedInt32Array())
			lst.append(i)
			grid[key] = lst
			# (build 89) in layers too, for small searches: the new map
			# has tall things made of many pieces
			var col := ((gx + 512) << 20) + ((gz + 512) << 10) + 512
			for gy in range(y0, y1 + 1):
				var l2: PackedInt32Array = layers.get(col + gy, PackedInt32Array())
				l2.append(i)
				layers[col + gy] = l2


func sdf_one(i: int, x: float, y: float, z: float) -> float:
	if cneg[i] == 1:
		# a carved space: the solid is everything outside it
		return -_shape_sdf(i, x, y, z)
	return _shape_sdf(i, x, y, z)


func _shape_sdf(i: int, x: float, y: float, z: float) -> float:
	var o := i * 13
	var t := ctype[i]
	if t == SPHERE:
		var dx := x - cx[i]
		var dy := y - cy[i]
		var dz := z - cz[i]
		return sqrt(dx * dx + dy * dy + dz * dz) - cp[o]
	elif t == BOX:
		var dx := x - cx[i]
		var dy := y - cy[i]
		var dz := z - cz[i]
		var lx := absf(dx * cp[o + 4] + dy * cp[o + 5] + dz * cp[o + 6]) - cp[o]
		var ly := absf(dx * cp[o + 7] + dy * cp[o + 8] + dz * cp[o + 9]) - cp[o + 1]
		var lz := absf(dx * cp[o + 10] + dy * cp[o + 11] + dz * cp[o + 12]) - cp[o + 2]
		var mx := maxf(lx, 0.0)
		var my := maxf(ly, 0.0)
		var mz := maxf(lz, 0.0)
		var m := maxf(lx, maxf(ly, lz))
		return sqrt(mx * mx + my * my + mz * mz) + minf(m, 0.0) - cp[o + 3]
	elif t == CAPSULE:
		var pax := x - cp[o]
		var pay := y - cp[o + 1]
		var paz := z - cp[o + 2]
		var h := clampf((pax * cp[o + 3] + pay * cp[o + 4] + paz * cp[o + 5]) * cp[o + 6], 0.0, 1.0)
		var qx := pax - cp[o + 3] * h
		var qy := pay - cp[o + 4] * h
		var qz := paz - cp[o + 5] * h
		return sqrt(qx * qx + qy * qy + qz * qz) - cp[o + 7]
	elif t == CYL:
		var dx := x - cx[i]
		var dy := y - cy[i]
		var dz := z - cz[i]
		if crot[i] == 1:
			# (turned: in its own directions)
			var lx := dx * cp[o + 4] + dy * cp[o + 5] + dz * cp[o + 6]
			var ly := dx * cp[o + 7] + dy * cp[o + 8] + dz * cp[o + 9]
			dz = dx * cp[o + 10] + dy * cp[o + 11] + dz * cp[o + 12]
			dx = lx
			dy = ly
		var a := sqrt(dx * dx + dz * dz) - cp[o]
		var b := absf(dy) - cp[o + 1]
		var ma := maxf(a, 0.0)
		var mb := maxf(b, 0.0)
		if i == bowl_i:
			var wx := x - clampf(x, bowl[0], bowl[1])
			var wy := y - bowl[2]
			var wz := z - bowl[3]
			var top := maxf(minf(maxf(a, b), 0.0) + sqrt(ma * ma + mb * mb) - cp[o + 2], bowl[4] - sqrt(wx * wx + wy * wy + wz * wz))
			if canal_w > 0 and y < 1.5 and x > canal_x and z > canal_z and x < canal_x2 and z < canal_z2:
				var q := canal_at(x, z)
				var h := y - q.z
				return maxf(top, q.y - sqrt(q.x * q.x + h * h))
			return top
		return minf(maxf(a, b), 0.0) + sqrt(ma * ma + mb * mb) - cp[o + 2]
	elif t == GRID:
		return (grids[i] as VoxelTerrain).sample(x, y, z)
	elif t == BLOCKS:
		var bd := blocks.sample(x, y, z)
		# (it sounds like the block you touch)
		var snd: String = BlockWorld.SOUNDS[blocks.near]
		if cmat[i] != snd:
			cmat[i] = snd
		return bd
	var ex := x - cx[i]
	var ey := y - cy[i]
	var ez := z - cz[i]
	if crot[i] == 1:
		# (turned: in its own directions)
		var lx := ex * cp[o + 4] + ey * cp[o + 5] + ez * cp[o + 6]
		var ly := ex * cp[o + 7] + ey * cp[o + 8] + ez * cp[o + 9]
		ez = ex * cp[o + 10] + ey * cp[o + 11] + ez * cp[o + 12]
		ex = lx
		ey = ly
	var px := ex / cp[o]
	var py := ey / cp[o + 1]
	var pz := ez / cp[o + 2]
	var k0 := sqrt(px * px + py * py + pz * pz)
	var sx := px / cp[o]
	var sy := py / cp[o + 1]
	var sz := pz / cp[o + 2]
	var k1 := sqrt(sx * sx + sy * sy + sz * sz)
	var d := -minf(cp[o], minf(cp[o + 1], cp[o + 2]))
	if k1 > 1e-9:
		d = k0 * (k0 - 1.0) / k1
	var cut := cp[o + 3]
	if cut > 0.0:
		d = maxf(d, -ey)
	elif cut < 0.0:
		d = maxf(d, ey)
	if i == bowl_j:
		var wx := x - clampf(x, bowl[0], bowl[1])
		var wy := y - bowl[2]
		var wz := z - bowl[3]
		d = maxf(d, bowl[4] - sqrt(wx * wx + wy * wy + wz * wz))
	return d


## The stream's trench at a spot inside its grid (between its four nearest ones).
func canal_at(x: float, z: float) -> Vector3:
	var fx := (x - canal_x) / canal_c
	var fz := (z - canal_z) / canal_c
	var i := int(fx)
	var k := int(fz)
	var o := k * canal_w + i
	fx -= i
	return canal[o].lerp(canal[o + 1], fx).lerp(canal[o + canal_w].lerp(canal[o + canal_w + 1], fx), fz - k)


## Add an oriented box at runtime (e.g. props built in Godot, like the mirror).
func add_box(center: Vector3, half: Vector3, basis: Basis, mat: String, round := 0.02) -> int:
	var i := count
	count += 1
	ctype.append(BOX)
	cmat.append(mat)
	var props: Array = MATS.get(mat, [0.0, 0.0])
	cslip.append(props[0])
	cbounce.append(props[1])
	cx.append(0.0)
	cy.append(0.0)
	cz.append(0.0)
	cbr.append(0.0)
	cp.resize(cp.size() + 13)
	cneg.append(0)
	crot.append(0)
	set_box(i, center, half, basis, round)
	return i


## A (half) ellipsoid added at runtime (the tutorial's bouncy cap): cut 1 keeps
## only its top half, -1 its bottom half.
## (build 90: turned: its own directions, if it isn't upright along x and z)
func add_ellipsoid(c: Vector3, r: Vector3, mat: String, cut := 0.0, turned := Basis.IDENTITY) -> int:
	var i := count
	count += 1
	ctype.append(ELLIPSOID)
	cmat.append(mat)
	var props: Array = MATS.get(mat, [0.0, 0.0])
	cslip.append(props[0])
	cbounce.append(props[1])
	cx.append(c.x)
	cy.append(c.y)
	cz.append(c.z)
	cbr.append(maxf(r.x, maxf(r.y, r.z)))
	var b := turned.orthonormalized()
	for v in [r.x, r.y, r.z, cut, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z]:
		cp.append(v)
	cneg.append(0)
	crot.append(0 if b.is_equal_approx(Basis.IDENTITY) else 1)
	_tail_add(i)
	return i


## (build 95) ShroomCraft's blocks. Only for whoever is in there (the player's
## phys_only): no search on the map ever finds it.
func add_blocks(w: BlockWorld) -> int:
	var i := count
	count += 1
	ctype.append(BLOCKS)
	cmat.append("grass")
	cslip.append(0.0)
	cbounce.append(0.0)
	cx.append(0.0)
	cy.append(-5000.0)
	cz.append(0.0)
	cbr.append(0.0)
	cp.resize(cp.size() + 13)
	cneg.append(0)
	crot.append(0)
	blocks = w
	return i


## (V2.4.1) Ground you can dig into: the terrain's own numbers are the solid.
func add_grid(vt: VoxelTerrain, mat: String) -> int:
	var i := count
	count += 1
	ctype.append(GRID)
	cmat.append(mat)
	var props: Array = MATS.get(mat, [0.0, 0.0])
	cslip.append(props[0])
	cbounce.append(props[1])
	var c := vt.origin + vt.size * 0.5
	cx.append(c.x)
	cy.append(c.y)
	cz.append(c.z)
	cbr.append(vt.size.length() * 0.5)
	cp.resize(cp.size() + 13)
	cneg.append(0)
	crot.append(0)
	grids[i] = vt
	_tail_add(i)
	return i


## (build 88) The same upright cylinder or (half) ellipsoid once more, moved by
## that much (an island's top and its rock).
func copy(i: int, by: Vector3) -> int:
	assert(ctype[i] == CYL or ctype[i] == ELLIPSOID)
	var k := count
	count += 1
	ctype.append(ctype[i])
	cmat.append(cmat[i])
	cslip.append(cslip[i])
	cbounce.append(cbounce[i])
	cx.append(cx[i] + by.x)
	cy.append(cy[i] + by.y)
	cz.append(cz[i] + by.z)
	cbr.append(cbr[i])
	for j in range(13):
		cp.append(cp[i * 13 + j])
	cneg.append(cneg[i])
	crot.append(crot[i])
	_tail_add(k)
	return k


## Put any collider far out of the way (gone, for good or until moved back).
func park(i: int) -> void:
	cx[i] = 0.0
	cy[i] = -5000.0
	cz[i] = 0.0
	cbr[i] = 0.01
	_tail_drop(i)


## A solid capsule or ball added at runtime (the ERROR world's wreckage).
func add_capsule(a: Vector3, b: Vector3, r: float, mat: String) -> int:
	var i := carve(a, b, r)
	cneg[i] = 0
	cmat[i] = mat
	var props: Array = MATS.get(mat, [0.0, 0.0])
	cslip[i] = props[0]
	cbounce[i] = props[1]
	return i


func add_sphere(c: Vector3, r: float, mat: String) -> int:
	return add_capsule(c, c, r, mat)


## Carve a capsule-shaped space (a tunnel, or a ball when a == b) out of
## whatever solid it overlaps, like a cave inside an island's rock.
func carve(a: Vector3, b: Vector3, r: float) -> int:
	var i := count
	count += 1
	ctype.append(CAPSULE)
	cmat.append("stone")
	cslip.append(0.0)
	cbounce.append(0.0)
	var c := (a + b) * 0.5
	cx.append(c.x)
	cy.append(c.y)
	cz.append(c.z)
	cbr.append(a.distance_to(b) * 0.5 + r)
	var d := b - a
	var l2 := maxf(d.length_squared(), 1e-9)
	for v in [a.x, a.y, a.z, d.x, d.y, d.z, 1.0 / l2, r, 0.0, 0.0, 0.0, 0.0, 0.0]:
		cp.append(v)
	cneg.append(1)
	crot.append(0)
	_tail_add(i)
	return i


## Move/resize a box added with add_box (e.g. the mod build's platforms).
func set_box(i: int, center: Vector3, half: Vector3, basis: Basis, round := 0.02) -> void:
	cx[i] = center.x
	cy[i] = center.y
	cz[i] = center.z
	cbr[i] = half.length()
	if center.y < -4000.0:
		_tail_drop(i)
	else:
		_tail_add(i)
	var rr := minf(round, minf(half.x, minf(half.y, half.z)) * 0.9)
	var b := basis.orthonormalized()
	var vals := [half.x - rr, half.y - rr, half.z - rr, rr, b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z]
	for k in range(13):
		cp[i * 13 + k] = vals[k]


## Indices of colliders whose bounds come within `radius` of a point.
func gather(x: float, y: float, z: float, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var x0 := floori((x - radius) / CELL)
	var x1 := floori((x + radius) / CELL)
	var z0 := floori((z - radius) / CELL)
	var z1 := floori((z + radius) / CELL)
	if grid_n == 0 or (x1 - x0 + 1) * (z1 - z0 + 1) > 49:
		# (no grid yet, or a huge search: check them all)
		for i in range(count):
			if _near(i, x, y, z, radius):
				out.append(i)
		return out
	_seen_k += 1
	if radius <= SMALL and absf(x) < 1600.0 and absf(y) < 1600.0 and absf(z) < 1600.0:
		var y0 := floori((y - radius) / CELL)
		var y1 := floori((y + radius) / CELL)
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var col := ((gx + 512) << 20) + ((gz + 512) << 10) + 512
				for key in range(col + y0, col + y1 + 1):
					var lst = layers.get(key)
					if lst == null:
						continue
					for i in lst:
						if _seen[i] == _seen_k:
							continue
						_seen[i] = _seen_k
						if _near(i, x, y, z, radius):
							out.append(i)
	else:
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var lst = grid.get(Vector2i(gx, gz))
				if lst == null:
					continue
				for i in lst:
					if _seen[i] == _seen_k:
						continue
					_seen[i] = _seen_k
					if _near(i, x, y, z, radius):
						out.append(i)
	out.sort()
	for i in tail:
		if _near(i, x, y, z, radius):
			out.append(i)
	return out


func _near(i: int, x: float, y: float, z: float, radius: float) -> bool:
	var dx := x - cx[i]
	var dy := y - cy[i]
	var dz := z - cz[i]
	var rr := radius + cbr[i]
	return dx * dx + dy * dy + dz * dz < rr * rr


func sdf(x: float, y: float, z: float, lst: PackedInt32Array) -> float:
	var best := 1e9
	var bc := -1
	var cut := -1e9
	var cc := -1
	for i in lst:
		var d := _shape_sdf(i, x, y, z)
		if cneg[i] == 1:
			d = -d
			if d > cut:
				cut = d
				cc = i
		elif d < best:
			best = d
			bc = i
	# carved spaces hollow out the solids: max(solid, -inside_of_cave)
	if cc >= 0 and cut > best:
		hit_col = cc
		return cut
	hit_col = bc
	return best


func normal_at(i: int, x: float, y: float, z: float) -> Vector3:
	var e := 0.001
	var nx := _shape_sdf(i, x + e, y, z) - _shape_sdf(i, x - e, y, z)
	var ny := _shape_sdf(i, x, y + e, z) - _shape_sdf(i, x, y - e, z)
	var nz := _shape_sdf(i, x, y, z + e) - _shape_sdf(i, x, y, z - e)
	var l := sqrt(nx * nx + ny * ny + nz * nz)
	if l < 1e-9:
		return Vector3.UP
	if cneg[i] == 1:
		l = -l # a carved space's surface faces into the space
	return Vector3(nx / l, ny / l, nz / l)


## (build 90) Out of these, only the ones a ball this big can touch on its way
## from o along d (the map has many small solid pieces now: most of what's
## near you isn't in your hand's way, and doesn't need to be looked at at every
## step of the way).
func in_the_way(lst: PackedInt32Array, o: Vector3, d: Vector3, r: float) -> PackedInt32Array:
	var ox := o.x
	var oy := o.y
	var oz := o.z
	var dx := d.x
	var dy := d.y
	var dz := d.z
	var inv := 1.0 / maxf(dx * dx + dy * dy + dz * dz, 1e-12)
	var out := PackedInt32Array()
	for i in lst:
		var ex := cx[i] - ox
		var ey := cy[i] - oy
		var ez := cz[i] - oz
		var s := clampf((ex * dx + ey * dy + ez * dz) * inv, 0.0, 1.0)
		ex -= dx * s
		ey -= dy * s
		ez -= dz * s
		var rr := cbr[i] + r
		if ex * ex + ey * ey + ez * ez < rr * rr or cneg[i] == 1:
			out.append(i)
	return out


## Sweep a sphere from o to t. Touching only counts when moving into a
## surface, so a resting sphere can lift off. On hit: res_pos/res_n/res_col.
func sphere_cast(lst: PackedInt32Array, o: Vector3, t: Vector3, r: float) -> bool:
	if lst.size() > 7:
		lst = in_the_way(lst, o, t - o, r + 0.02)
		if lst.is_empty():
			return false
	var dx := t.x - o.x
	var dy := t.y - o.y
	var dz := t.z - o.z
	var length := sqrt(dx * dx + dy * dy + dz * dz)
	if length < 1e-6:
		return _contact_at(lst, t.x, t.y, t.z, r, 0.0, 0.0, 0.0)
	var ix := dx / length
	var iy := dy / length
	var iz := dz / length
	var s := 0.0
	for _it in range(96):
		var px := o.x + ix * s
		var py := o.y + iy * s
		var pz := o.z + iz * s
		var d := sdf(px, py, pz, lst) - r
		if d < EPS:
			var n := normal_at(hit_col, px, py, pz)
			if d < -0.01 or ix * n.x + iy * n.y + iz * n.z < -0.02:
				return _finish(px, py, pz, d, n)
			if s >= length:
				return false
			s = minf(length, s + MIN_STEP)
			continue
		if s >= length:
			return false
		s += maxf(d, MIN_STEP)
		if s > length:
			s = length
	return _contact_at(lst, t.x, t.y, t.z, r, ix, iy, iz)


func _contact_at(lst: PackedInt32Array, x: float, y: float, z: float, r: float, ix: float, iy: float, iz: float) -> bool:
	var d := sdf(x, y, z, lst) - r
	if d >= EPS:
		return false
	var n := normal_at(hit_col, x, y, z)
	if d < -0.01 or ix * n.x + iy * n.y + iz * n.z < -0.02:
		return _finish(x, y, z, d, n)
	return false


func _finish(px: float, py: float, pz: float, d: float, n: Vector3) -> bool:
	if d < 0.0:
		px -= n.x * d
		py -= n.y * d
		pz -= n.z * d
	res_pos = Vector3(px, py, pz)
	res_n = n
	res_col = hit_col
	return true


## Push a sphere out of the world. With use_vel, removes the velocity going
## into surfaces and records the biggest impact. Results in rs_*.
func resolve_sphere(lst: PackedInt32Array, p: Vector3, r: float, vel: Vector3, use_vel: bool) -> bool:
	if lst.size() > 7:
		# (it's never pushed further than this)
		lst = in_the_way(lst, p, Vector3.ZERO, r + 0.6)
	var hit := false
	rs_ground = false
	rs_impact = 0.0
	rs_col = -1
	rs_ground_col = -1
	rs_n = Vector3.UP
	var px := p.x
	var py := p.y
	var pz := p.z
	var v := vel
	for _it in range(4):
		var d := sdf(px, py, pz, lst) - r
		if d >= 0.0:
			break
		var c := hit_col
		var n := normal_at(c, px, py, pz)
		px -= n.x * d
		py -= n.y * d
		pz -= n.z * d
		hit = true
		rs_col = c
		rs_n = n
		if n.y > 0.55:
			rs_ground = true
			rs_ground_col = c
		if use_vel:
			var vn := v.dot(n)
			if vn < 0.0:
				rs_impact = maxf(rs_impact, -vn)
				v -= n * vn
	rs_pos = Vector3(px, py, pz)
	rs_vel = v
	return hit


func segment_clear(lst: PackedInt32Array, a: Vector3, b: Vector3, r: float, step := 0.35) -> bool:
	var length := a.distance_to(b)
	var n := maxi(1, ceili(length / step))
	for i in range(n + 1):
		var p := a.lerp(b, float(i) / n)
		if sdf(p.x, p.y, p.z, lst) < r:
			return false
	return true


## Where a ray first meets the world (stepping by the distance to the nearest
## shape): {"p": the point, "n": the way the surface faces}, or {} if nothing
## within `far`. (The NonSaver's TELE POINTER and, V2.8.0, the Developer
## menu's teleport and pointer.)
func ray(o: Vector3, d: Vector3, far: float) -> Dictionary:
	if d == Vector3.ZERO:
		return {}
	d = d.normalized()
	var t := 0.05
	# (a hand resting on the ground: start past what it's touching)
	while t < 0.6:
		var q := o + d * t
		var ql := gather(q.x, q.y, q.z, 0.5)
		if ql.is_empty() or sdf(q.x, q.y, q.z, ql) > 0.02:
			break
		t += 0.05
	var steps := 0
	while t < far and steps < 240:
		steps += 1
		var p := o + d * t
		var lst := gather(p.x, p.y, p.z, 2.0)
		var dist := 2.0
		if not lst.is_empty():
			dist = minf(sdf(p.x, p.y, p.z, lst), 2.0)
		if dist < 0.02:
			return {"p": p, "n": surface_normal(p)}
		t += maxf(dist * 0.9, 0.02)
	return {}


## The way the world's surface faces near a point (up if there's nothing).
func surface_normal(p: Vector3) -> Vector3:
	var lst := gather(p.x, p.y, p.z, 0.6)
	if lst.is_empty():
		return Vector3.UP
	var e := 0.02
	var n := Vector3(
		sdf(p.x + e, p.y, p.z, lst) - sdf(p.x - e, p.y, p.z, lst),
		sdf(p.x, p.y + e, p.z, lst) - sdf(p.x, p.y - e, p.z, lst),
		sdf(p.x, p.y, p.z + e, lst) - sdf(p.x, p.y, p.z - e, lst))
	return n.normalized() if n.length() > 1e-6 else Vector3.UP


# ============================================== V2.8.0: copies that can move

## Everything about collider i as it is now (to copy it, or put it back).
func snapshot(i: int) -> Dictionary:
	return {"t": ctype[i], "m": cmat[i], "sl": cslip[i], "bo": cbounce[i], "neg": cneg[i],
		"c": Vector3(cx[i], cy[i], cz[i]), "br": cbr[i], "p": cp.slice(i * 13, i * 13 + 13), "rot": crot[i]}


## A new collider like a snapshot, parked until place_copy puts it somewhere
## (it's checked one by one, so it can go anywhere and keep moving).
func add_copy(snap: Dictionary) -> int:
	var i := count
	count += 1
	ctype.append(int(snap["t"]))
	cmat.append(str(snap["m"]))
	cslip.append(float(snap["sl"]))
	cbounce.append(float(snap["bo"]))
	cx.append(0.0)
	cy.append(-5000.0)
	cz.append(0.0)
	cbr.append(0.01)
	cp.resize(cp.size() + 13)
	cneg.append(int(snap["neg"]))
	crot.append(0)
	return i


## Collider i shaped like `snap`, sized by `s` (each way) around `pivot`,
## (build 76) turned by `rot` around it, then moved so that pivot lands on
## `to`. Exact for moving, turning and even sizes; sizing a tilted box or a
## capsule unevenly is near enough.
func place_copy(i: int, snap: Dictionary, pivot: Vector3, to: Vector3, s: Vector3, rot := Basis.IDENTITY) -> void:
	var p: PackedFloat64Array = snap["p"]
	var o := i * 13
	for k in range(13):
		cp[o + k] = p[k]
	crot[i] = 0
	var turned := not rot.is_equal_approx(Basis.IDENTITY)
	var big := maxf(s.x, maxf(s.y, s.z))
	var small := minf(s.x, minf(s.y, s.z))
	var even := (s.x + s.y + s.z) / 3.0
	match int(snap["t"]):
		SPHERE:
			cp[o] = p[0] * even
		BOX:
			# each side as long as its own axis is after sizing
			for k in range(3):
				var ax := Vector3(p[4 + k * 3], p[5 + k * 3], p[6 + k * 3]) * s
				var l := ax.length()
				if l > 1e-6:
					cp[o + k] = p[k] * l
					ax = rot * (ax / l)
					cp[o + 4 + k * 3] = ax.x
					cp[o + 5 + k * 3] = ax.y
					cp[o + 6 + k * 3] = ax.z
			cp[o + 3] = p[3] * small
		CAPSULE:
			var a := to + rot * ((Vector3(p[0], p[1], p[2]) - pivot) * s)
			var d := rot * (Vector3(p[3], p[4], p[5]) * s)
			cp[o] = a.x
			cp[o + 1] = a.y
			cp[o + 2] = a.z
			cp[o + 3] = d.x
			cp[o + 4] = d.y
			cp[o + 5] = d.z
			cp[o + 6] = 1.0 / maxf(d.length_squared(), 1e-9)
			cp[o + 7] = p[7] * even
		CYL:
			cp[o] = p[0] * (s.x + s.z) * 0.5
			cp[o + 1] = p[1] * s.y
			cp[o + 2] = p[2] * small
			if turned:
				_turn(i, rot)
		ELLIPSOID:
			cp[o] = p[0] * s.x
			cp[o + 1] = p[1] * s.y
			cp[o + 2] = p[2] * s.z
			if turned:
				_turn(i, rot)
	var c: Vector3 = to + rot * (((snap["c"] as Vector3) - pivot) * s)
	cx[i] = c.x
	cy[i] = c.y
	cz[i] = c.z
	cbr[i] = float(snap["br"]) * big
	_tail_add(i)


## (build 76) A cylinder's or ellipsoid's own directions, turned by `b`.
func _turn(i: int, b: Basis) -> void:
	var o := i * 13
	crot[i] = 1
	var vals := [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z]
	for k in range(9):
		cp[o + 4 + k] = vals[k]


## Put collider i back exactly as a snapshot of it was.
func restore(i: int, snap: Dictionary) -> void:
	var p: PackedFloat64Array = snap["p"]
	crot[i] = int(snap.get("rot", 0))
	for k in range(13):
		cp[i * 13 + k] = p[k]
	var c: Vector3 = snap["c"]
	cx[i] = c.x
	cy[i] = c.y
	cz[i] = c.z
	cbr[i] = float(snap["br"])
