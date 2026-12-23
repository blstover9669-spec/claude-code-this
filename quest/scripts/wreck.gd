class_name Wreck
extends RefCounted
## The ERROR world's wreckage: every tree and big mushroom lies fallen, small
## mushrooms droop, the tree decks lie snapped in half on the ground, the Great
## Shroom's shelf steps are torn off and scattered, and boulders are split in
## two. Built once, from the level's object list (exported from the web world):
## each object's vertices in world_solid are moved, and its colliders are
## swapped for simple ones that match the wreck.

var verts: PackedVector3Array
var norms: PackedVector3Array
var ph: Phys


static func _h(x: float, z: float, k: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + k * 37.719) * 43758.5453, 1.0)


## Tip something over about its foot, by `ang`, toward horizontal direction d.
static func _tip(foot: Vector3, d: Vector3, ang: float) -> Transform3D:
	var b := Basis(Vector3.UP.cross(d).normalized(), ang)
	return Transform3D(b, foot - b * foot)


## Turn about a line (through p, along axis) by ang, then shift.
static func _turn(p: Vector3, axis: Vector3, ang: float, shift: Vector3) -> Transform3D:
	var b := Basis(axis.normalized(), ang)
	return Transform3D(b, p - b * p + shift)


func apply(level: Level) -> void:
	var objs: Array = level.data.get("objects", [])
	if objs.is_empty() or level.solid_norms.is_empty():
		return
	verts = level.solid_verts.duplicate()
	norms = level.solid_norms.duplicate()
	ph = level.phys
	for o in objs:
		var k: String = o["k"]
		var info: Array = o["i"]
		var s0 := int(o["s"][0])
		var sn := int(o["s"][1])
		var c0 := int(o["c"][0])
		var cn := int(o["c"][1])
		if not k in ["tree", "mushroom", "deck", "shelf", "boulder"] or (k == "tree" and float(info[4]) > 2.0):
			# (build 89: the house, the great tree, the ship: still standing)
			continue
		# its colliders go far away; simple ones matching the wreck replace them
		for ci in range(c0, c0 + cn):
			ph.cx[ci] += 20000.0
		match k:
			"tree":
				_tree(info, s0, sn)
			"mushroom":
				_mushroom(info, s0, sn)
			"deck":
				_deck(info, s0, sn)
			"shelf":
				_shelf(info, s0, sn)
			"boulder":
				_boulder(info, s0, sn)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = level.solid_cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	(level.get_node("world_solid") as MeshInstance3D).mesh = am


func _move(s0: int, sn: int, t: Transform3D) -> void:
	for i in range(s0, s0 + sn):
		verts[i] = t * verts[i]
		norms[i] = t.basis * norms[i]


## Two transforms, by which side of a plane each triangle sits on.
func _move_split(s0: int, sn: int, center: Vector3, n: Vector3, t_plus: Transform3D, t_minus: Transform3D) -> void:
	var i := s0
	while i + 2 < s0 + sn:
		var c := (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
		var t := t_plus if (c - center).dot(n) >= 0.0 else t_minus
		for j in range(3):
			verts[i + j] = t * verts[i + j]
			norms[i + j] = t.basis * norms[i + j]
		i += 3


func _dir(x: float, z: float) -> Vector3:
	var a := _h(x, z, 1.0) * TAU
	return Vector3(cos(a), 0.0, sin(a))


## Fallen: tipped over until its crown rests on the ground (roots torn up).
func _tree(info: Array, s0: int, sn: int) -> void:
	var x: float = info[0]
	var z: float = info[1]
	var gy: float = info[2]
	var h: float = info[3]
	var trunk_r: float = info[4]
	var r: float = info[5]
	var hc := h + r * 0.22
	var ang := 1.45
	var a := 0.3
	while a < 1.56:
		if hc * cos(a) - r * sqrt(sin(a) * sin(a) + 0.3844 * cos(a) * cos(a)) <= 0.15:
			ang = a
			break
		a += 0.01
	var foot := Vector3(x, gy, z)
	var t := _tip(foot, _dir(x, z), ang)
	_move(s0, sn, t)
	ph.add_capsule(t * foot, t * Vector3(x, gy + h, z), trunk_r, "wood")
	ph.add_sphere(t * Vector3(x, gy + hc, z), r * 0.7, "leaf")


## Big ones fall over (cap rim on the ground); small ones droop, dead.
func _mushroom(info: Array, s0: int, sn: int) -> void:
	var x: float = info[0]
	var z: float = info[1]
	var gy: float = info[2]
	var stem_h: float = info[3]
	var cap_r: float = info[4]
	var cap_h: float = info[5]
	var tx: float = info[6]
	var tz: float = info[7]
	var stem_r: float = info[8]
	var ang := atan2(stem_h, cap_r) * 0.98 if stem_h >= 3.0 else 0.45 + 0.25 * _h(x, z, 2.0)
	var foot := Vector3(x, gy, z)
	var t := _tip(foot, _dir(x, z), ang)
	_move(s0, sn, t)
	ph.add_capsule(t * foot, t * Vector3(tx, gy + stem_h, tz), stem_r, "cap")
	var bi := ph.add_box(t * Vector3(tx, gy + stem_h + cap_h * 0.4, tz), Vector3(cap_r * 0.85, cap_h * 0.45, cap_r * 0.85), t.basis, "cap", 0.1)
	ph.cslip[bi] = 0.0


## Snapped in half across the middle; both halves lie on the ground, broken
## edges up, pushed apart (clear of a fallen tree's roots).
func _deck(info: Array, s0: int, sn: int) -> void:
	var center := Vector3(info[0], info[1], info[2])
	var hx: float = info[3]
	var hz: float = info[4]
	var rot: float = info[5]
	var floor_y: float = info[6]
	var ax := Vector3(cos(rot), 0.0, -sin(rot))
	var az := Vector3(sin(rot), 0.0, cos(rot))
	var phi := 0.25
	var ts := []
	for side in [1.0, -1.0]:
		var sf: float = side
		var shift: Vector3 = ax * sf * 1.4 + az * (0.4 * sf * (_h(center.x, center.z, 3.0) - 0.5))
		# outer end down, broken middle edge up
		var t := _turn(center, az, sf * phi, shift)
		# then drop it so the planks rest on the ground (any posts sink into it)
		var lo := INF
		var i := s0
		while i + 2 < s0 + sn:
			var c := (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
			if (c - center).dot(ax) * sf >= 0.0 and c.y > center.y - 0.6:
				for j in range(3):
					lo = minf(lo, (t * verts[i + j]).y)
			i += 3
		if lo < INF:
			t.origin.y += floor_y + 0.02 - lo
		ts.append(t)
		var basis := t.basis * Basis(ax, Vector3.UP, az)
		ph.add_box(t * (center + ax * sf * hx * 0.5 + Vector3(0, -0.13, 0)), Vector3(hx * 0.5, 0.13, hz), basis, "wood", 0.03)
	_move_split(s0, sn, center, ax, ts[0], ts[1])


## Torn off its stem (the Great Shroom's, or since V2.0 any: info says where
## it is) and dropped on the ground below, tilted.
func _shelf(info: Array, s0: int, sn: int) -> void:
	var c := Vector3(info[0], info[1], info[2])
	var gy: float = info[3]
	var stem := Vector2(info[4], info[5]) if info.size() >= 6 else Vector2(0.0, -3.0)
	var out := Vector3(c.x - stem.x, 0.0, c.z - stem.y)
	out = out.normalized() if out.length() > 0.01 else Vector3.RIGHT
	var dest := Vector3(c.x, gy + 0.15, c.z) + out * (1.2 + 1.5 * _h(c.x, c.z, 4.0))
	var tilt := Basis(Vector3.UP.cross(out).normalized(), 0.3 + 0.4 * _h(c.x, c.z, 5.0))
	_move(s0, sn, Transform3D(tilt, dest - tilt * c))


## Split in two, the halves leaning apart.
func _boulder(info: Array, s0: int, sn: int) -> void:
	var c := Vector3(info[0], info[1], info[2])
	var rx: float = info[3]
	var ry: float = info[4]
	var rz: float = info[5]
	var n := _dir(c.x, c.z)
	var line := Vector3.UP.cross(n)
	var foot := c - Vector3(0, ry * 0.8, 0)
	var tp := _turn(foot, line, -0.35, n * 0.35)
	var tm := _turn(foot, line, 0.35, -n * 0.35)
	_move_split(s0, sn, c, n, tp, tm)
	var hr := minf(rx, minf(ry, rz)) * 0.7
	ph.add_sphere(tp * (c + n * rx * 0.45), hr, "stone")
	ph.add_sphere(tm * (c - n * rx * 0.45), hr, "stone")
