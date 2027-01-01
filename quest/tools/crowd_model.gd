extends RefCounted
## Makes quest/data/crowd/*.res: the added bots' model (Crowd, CrowdLook). It's
## the shrmonks' own look (FuzzModel), only simpler, so 200 of them fit on a
## Quest. Every corner knows which part it belongs to (UV.x) and which side
## (UV.y); CrowdLook's shader puts the parts where they belong.
##   tools/ground_map.sh      makes them again (after FuzzModel or a hat changed)

const DIR := "res://data/crowd/"

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var u := PackedVector2Array()


static func run(main) -> void:
	var dir := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".res"):
			DirAccess.remove_absolute(dir.path_join(f))
	# (build 117) each with its hat in one piece: near you (near_), and farther
	# away (mid_); each with its round shadow and its name tag
	for id in CrowdLook.HATS:
		var hat: ArrayMesh = main.level.meshes["hatonly_" + id]
		for close in [true, false]:
			var out := ArrayMesh.new()
			var t := new()
			t.fuzz(close, main)
			var body := t.v.size()
			# (simpler and simpler, until it's simple enough; the antenna's thin
			# springs need more to stay in one piece)
			var most := (1100 if id == "antenna" else 420) if close else (420 if id == "tuft" else 240)
			var g := 0.0 if id == "cap" else 0.05
			while true:
				if id == "antenna" and not close:
					# (build 118: simpler than that, its springs are gone and the
					# balls hang in the air: so this one's made by hand)
					t.antenna(hat)
					break
				t.v.resize(body)
				t.n.resize(body)
				t.c.resize(body)
				t.u.resize(body)
				t.simple_hat(hat, g)
				if t.v.size() - body <= most * 3 or g == 0.0 and id == "cap":
					break
				g *= 1.12
			t.surface(out)
			for half in [0.42, 1.0]:
				var q := new()
				q.square(half)
				q.surface(out)
			var file: String = ("near_" if close else "mid_") + id + ".res"
			print("CROWD MODEL %s: saved %d, %s" % [file, ResourceSaver.save(out, DIR + file, ResourceSaver.FLAG_COMPRESS), size(out, 0)])
	# far away: a few dots on the screen, so only a ball with eyes
	var tiny := new()
	tiny.put(ball(Vector3.ZERO, Vector3.ONE * 0.36, 6, 4), CrowdLook.BODY, 0.0, Transform3D.IDENTITY, 1.0, 0.95)
	for sg: float in [-1.0, 1.0]:
		# (flat on the ball, each turned out to its side: they don't stick out)
		var ahead := Vector3(0.36 * sg, 0.2, 0.9).normalized()
		tiny.eye(ahead * 0.356, ahead, 0.086, 0.1, Color(1, 1, 1), 8)
		tiny.eye(ahead * 0.365 + Vector3(-0.008 * sg, -0.006, 0), ahead, 0.052, 0.064, Color("#120a1c"), 7)
	var far := ArrayMesh.new()
	tiny.surface(far)
	print("CROWD MODEL tiny.res: saved %d, %s" % [ResourceSaver.save(far, DIR + "tiny.res", ResourceSaver.FLAG_COMPRESS), size(far, 0)])


## A flat square: the shadow (on the ground), or the name tag (facing you).
func square(half: float) -> void:
	for q in [[-1, -1], [1, 1], [1, -1], [-1, -1], [-1, 1], [1, 1]]:
		v.append(Vector3(q[0] * half, 0, q[1] * half) if half < 1.0 else Vector3(q[0], -q[1], 0))
		n.append(Vector3.UP)
		c.append(Color.WHITE)
		u.append(Vector2((q[0] + 1) * 0.5, (q[1] + 1) * 0.5))


## A flat round eye, looking that way.
func eye(at: Vector3, ahead: Vector3, w: float, h: float, col: Color, sides: int) -> void:
	var rim := []
	var side := Vector3.UP.cross(ahead).normalized()
	var up := ahead.cross(side)
	for i in range(sides):
		var a := TAU * i / sides
		rim.append(at + side * sin(a) * w + up * cos(a) * h)
	for i in range(1, sides - 1):
		for p: Vector3 in [rim[0], rim[i], rim[i + 1]]:
			v.append(p)
			n.append((ahead + Vector3(0, 0.3, 0)).normalized())
			c.append(Color(col.r, col.g, col.b, 0.0))
			u.append(Vector2(CrowdLook.BODY, 0))


## The antenna hat with only a few triangles: its base, two springs (straight
## now) and the two balls, in the real one's colors.
func antenna(m: ArrayMesh) -> void:
	var arr := m.surface_get_arrays(0)
	var mv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var mc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var top := -1e9
	var low := 1e9
	for p in mv:
		top = maxf(top, p.y)
		low = minf(low, p.y)
	# what's a ball, a spring and the base: by how high it is
	var ball_c := Vector3.ZERO
	var sums := [[Vector3.ZERO, 0], [Vector3.ZERO, 0], [Vector3.ZERO, 0]]
	var right := [Vector3.ZERO, 0]
	for i in range(mv.size()):
		var k := 0 if mv[i].y > top - 0.11 else (2 if mv[i].y < low + 0.09 else 1)
		sums[k][0] += Vector3(pow(mc[i].r, 2.2), pow(mc[i].g, 2.2), pow(mc[i].b, 2.2))
		sums[k][1] += 1
		if k == 0 and mv[i].x > 0.0:
			right[0] += mv[i]
			right[1] += 1
	ball_c = right[0] / maxi(right[1], 1)
	var cols := sums.map(func(q: Array) -> Color:
		var w: Vector3 = q[0] / maxi(q[1], 1)
		return Color(w.x, w.y, w.z))
	put(ball(Vector3(0, low + 0.035, 0), Vector3(0.115, 0.05, 0.115), 7, 4, cols[2]), CrowdLook.HAT, 0.0, Transform3D.IDENTITY, 0.0)
	for sg: float in [-1.0, 1.0]:
		var at := Vector3(ball_c.x * sg, ball_c.y, ball_c.z)
		var from := Vector3(0.05 * sg, low + 0.06, 0)
		var d := at - from
		put(tube(4), CrowdLook.HAT, 0.0, Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(0.34, d.length(), 0.34)), from), 0.0)
		for i in range(c.size() - 8 * 3, c.size()):
			c[i] = Color(cols[1].r, cols[1].g, cols[1].b, 0.0)
		put(ball(at, Vector3.ONE * 0.062, 7, 5, cols[0]), CrowdLook.HAT, 0.0, Transform3D.IDENTITY, 0.0)


static func size(m: ArrayMesh, s: int) -> String:
	return "%d corners, %d triangles" % [m.surface_get_array_len(s), m.surface_get_array_index_len(s) / 3]


func surface(to: ArrayMesh) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = u
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.index()
	st.optimize_indices_for_cache()
	st.commit(to)


## A mesh's triangles as one part. own: it keeps its own colors (1: the bot's
## color goes over them).
func put(m: Mesh, part: int, side := 0.0, xf := Transform3D.IDENTITY, tinted := 1.0, shade := 1.0) -> void:
	for s in range(m.get_surface_count()):
		var arr := m.surface_get_arrays(s)
		var mv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var mn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var mc = arr[Mesh.ARRAY_COLOR]
		var idx = arr[Mesh.ARRAY_INDEX]
		var count: int = idx.size() if idx != null and idx.size() > 0 else mv.size()
		for k in range(count):
			var i: int = idx[k] if idx != null and idx.size() > 0 else k
			v.append(xf * mv[i])
			n.append((xf.basis.inverse().transposed() * mn[i]).normalized())
			var col: Color = mc[i] if mc != null and mc.size() > 0 else Color.WHITE
			c.append(Color(col.r * shade, col.g * shade, col.b * shade, tinted))
			u.append(Vector2(part, side))


static func ball(at: Vector3, r: Vector3, segs: int, rings: int, col := Color.WHITE) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	FuzzModel._ellipsoid(st, at, r, segs, rings, col)
	return st.commit()


## A finger: a tube with a round end.
static func finger(a: Vector3, b: Vector3, r: float, segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := (b - a).normalized()
	var bas := Basis(Quaternion(Vector3.UP, d))
	var rows := [[a, 1.0, 0.0], [b, 1.0, 0.0], [b + d * r * 0.7, 0.7, 0.7], [b + d * r, 0.001, 1.0]]
	for j in range(rows.size() - 1):
		for i in range(segs):
			var pts := []
			var nrm := []
			for q in [[j, i], [j, i + 1], [j + 1, i], [j + 1, i + 1]]:
				var ang: float = TAU * float(q[1]) / segs
				var side := bas * Vector3(cos(ang), 0, sin(ang))
				pts.append(rows[q[0]][0] + side * r * rows[q[0]][1])
				nrm.append((side * (1.0 - rows[q[0]][2]) + d * rows[q[0]][2]).normalized())
			var w := [Color.WHITE, Color.WHITE, Color.WHITE]
			FuzzModel._tri(st, [pts[0], pts[2], pts[3]], [nrm[0], nrm[2], nrm[3]], w, (a + b) * 0.5)
			if j < rows.size() - 1:
				FuzzModel._tri(st, [pts[0], pts[3], pts[1]], [nrm[0], nrm[3], nrm[1]], w, (a + b) * 0.5)
	return st.commit()


static func tube(segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := [Color.WHITE, Color.WHITE, Color.WHITE]
	for i in range(segs):
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var n0 := Vector3(cos(a0), 0, sin(a0))
		var n1 := Vector3(cos(a1), 0, sin(a1))
		var up := Vector3.UP
		FuzzModel._tri(st, [n0 * 0.049, n0 * 0.049 + up, n1 * 0.049 + up], [n0, n0, n1], w, Vector3.ZERO, n0 + n1)
		FuzzModel._tri(st, [n0 * 0.049, n1 * 0.049 + up, n1 * 0.049], [n0, n1, n1], w, Vector3.ZERO, n0 + n1)
	return st.commit()


func fuzz(close: bool, main) -> void:
	var white := Color(1, 1, 1)
	var dark := Color("#120a1c")
	put(FuzzModel.body(2 if close else 1), CrowdLook.BODY)
	for sg: float in [-1.0, 1.0]:
		var x := 0.122 * sg
		put(ball(Vector3(x, 0.08, 0.302), Vector3(0.082, 0.098, 0.05), 11 if close else 6, 7 if close else 4, white), CrowdLook.EYES, 0.0, Transform3D.IDENTITY, 0.0)
		put(ball(Vector3(x * 0.93, 0.072, 0.344), Vector3(0.05, 0.062, 0.022), 9 if close else 5, 6 if close else 3, dark), CrowdLook.EYES, 0.0, Transform3D.IDENTITY, 0.0)
		if close:
			put(ball(Vector3(x * 0.93 + 0.019, 0.104, 0.364), Vector3(0.017, 0.019, 0.008), 6, 4, white), CrowdLook.EYES, 0.0, Transform3D.IDENTITY, 0.0)
	var mouth := SurfaceTool.new()
	mouth.begin(Mesh.PRIMITIVE_TRIANGLES)
	FuzzModel._half_disc(mouth, 0.062, 0.046, 0.003, Color("#2a0b16"), 8 if close else 4)
	if close:
		FuzzModel._half_disc(mouth, 0.034, 0.02, 0.006, Color("#ff6f91"), 6, -0.024)
	put(mouth.commit(), CrowdLook.BODY, 0.0, Transform3D(Basis.IDENTITY, FuzzModel.MOUTH_AT), 0.0)
	for side in range(2):
		var limb := tube(7 if close else 3)
		put(limb, CrowdLook.UPPER, side, Transform3D.IDENTITY, 1.0, 0.72)
		put(limb, CrowdLook.FORE, side, Transform3D.IDENTITY, 1.0, 0.72)
		if close:
			put(ball(Vector3.ZERO, Vector3.ONE * 0.05 * FuzzModel.ELBOW, 7, 5), CrowdLook.ELBOW, side, Transform3D.IDENTITY, 1.0, 0.72)
		put(ball(Vector3(0, 0.004, -0.008), Vector3(0.088, 0.074, 0.084), 10 if close else 5, 6 if close else 3), CrowdLook.HAND, side, Transform3D.IDENTITY, 1.0, 0.72)
		if close:
			for i in range(3):
				var x := -0.052 + i * 0.052
				put(finger(Vector3(x, -0.02, 0.04), Vector3(x * 1.08, -0.05, 0.094), 0.026, 6), CrowdLook.HAND, side, Transform3D.IDENTITY, 1.0, 0.72)
	# the ring over IT's head and the stars of a dizzy one
	var ring := TorusMesh.new()
	var ab: AABB = (main.level.meshes["bot_ring"] as Mesh).get_aabb()
	ring.outer_radius = ab.size.x * 0.5
	ring.inner_radius = ab.size.x * 0.5 - ab.size.y
	ring.rings = 18 if close else 9
	ring.ring_segments = 6 if close else 3
	put(ring, CrowdLook.RING)
	if close:
		for i in range(3):
			put(main.level.meshes["bot_star"], CrowdLook.STARS, i)
	var sword := Level.make_sword()
	for part: MeshInstance3D in sword.get_children():
		var col := (part.material_override as StandardMaterial3D).albedo_color.srgb_to_linear()
		var box := ArrayMesh.new()
		var arr := part.mesh.surface_get_arrays(0)
		var cols := PackedColorArray()
		cols.resize(arr[Mesh.ARRAY_VERTEX].size())
		cols.fill(col)
		arr[Mesh.ARRAY_COLOR] = cols
		box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		put(box, CrowdLook.SWORD, 1, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * part.transform, 0.0)
	sword.free()


## A hat with far fewer triangles: corners that are close together become one.
func simple_hat(m: ArrayMesh, g: float) -> void:
	if g <= 0.0:
		put(m, CrowdLook.HAT, 0.0, Transform3D.IDENTITY, 0.0)
		return
	var arr := m.surface_get_arrays(0)
	var mv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var mn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var mc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx == null or idx.size() == 0:
		idx = range(mv.size())
	var cells := {}
	var of := PackedInt32Array()
	of.resize(mv.size())
	var sums := []
	for i in range(mv.size()):
		# (the outside of a thin thing and its inside stay apart)
		var key := [Vector3i((mv[i] / g).floor()), int(mn[i].x > 0.0), int(mn[i].z > 0.0)]
		if not cells.has(key):
			cells[key] = sums.size()
			sums.append([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0])
		var s: Array = sums[cells[key]]
		s[0] += mv[i]
		s[1] += mn[i]
		s[2] += Vector3(pow(mc[i].r, 2.2), pow(mc[i].g, 2.2), pow(mc[i].b, 2.2))
		s[3] += 1
		of[i] = cells[key]
	var had := {}
	for t in range(idx.size() / 3):
		var q := [of[idx[t * 3]], of[idx[t * 3 + 1]], of[idx[t * 3 + 2]]]
		if q[0] == q[1] or q[1] == q[2] or q[0] == q[2]:
			continue
		var k := q.duplicate()
		k.sort()
		if had.has(k):
			continue
		had[k] = true
		for e in q:
			var s: Array = sums[e]
			v.append(s[0] / s[3])
			n.append((s[1] as Vector3).normalized() if (s[1] as Vector3).length() > 1e-4 else Vector3.UP)
			var w: Vector3 = s[2] / s[3]
			c.append(Color(w.x, w.y, w.z, 0.0))
			u.append(Vector2(CrowdLook.HAT, 0))
