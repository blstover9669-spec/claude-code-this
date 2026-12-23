class_name NewLounge
extends RefCounted
## (build 89) The vents room on the new map: a cozy cellar under the mushroom
## house. The same room as ever (where its walls, couches, tables, vents and
## boards are, and what's solid), only it looks different: stones and plaster,
## wooden beams and roots, toadstool couches, a log bench under the TV.

const L := Vents.HALL_LEN
const W := Vents.HALL_W
const H := Vents.HALL_H
const PLASTER := Color("#ecd6ae")
const FLOOR := Color("#9a5a33")
const ROOT := Color("#6b4527")
const RUG := Color("#c8372f")
const CREAM := Color("#fbe7c4")
const BLUE := Color("#2b5a92")
## where the beams are (between the boards and the vents)
const RIBS := [-5.9, -1.72, 1.52, 5.9]


static func _rnd(i: float, k := 0.0) -> float:
	return fposmod(sin(i * 12.9898 + k * 78.233) * 43758.5453, 1.0)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, out: Vector3) -> void:
	GiftLooks.tri(st, a, b, c, color, out)
	GiftLooks.tri(st, a, c, d, color, out)


## A straight beam from a to b, w wide and d thick.
static func beam(st: SurfaceTool, a: Vector3, b: Vector3, w: float, d: float, color: Color) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	GiftLooks.add(st, GiftLooks.box(Vector3(w, (b - a).length(), d)), Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), color)


## Something soft: a box with very round edges (a cushion).
static func soft(st: SurfaceTool, c: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY, e := 0.42) -> void:
	var U := 20
	var V := 10
	var pw := func(x: float, p: float) -> float: return signf(x) * pow(absf(x), p)
	var at := func(i: int, j: int) -> Array:
		var u := TAU * i / U
		var v := -PI * 0.5 + PI * j / V
		var q := Vector3(pw.call(cos(v), e) * pw.call(cos(u), e), pw.call(sin(v), e), pw.call(cos(v), e) * pw.call(sin(u), e))
		var n := Vector3(pw.call(cos(v), 2.0 - e) * pw.call(cos(u), 2.0 - e) / size.x, pw.call(sin(v), 2.0 - e) / size.y, pw.call(cos(v), 2.0 - e) * pw.call(sin(u), 2.0 - e) / size.z)
		if n.length() < 1e-6:
			n = q
		return [c + turn * (q * size * 0.5), (turn * n.normalized()).normalized()]
	for i in range(U):
		for j in range(V):
			var a: Array = at.call(i, j)
			var b: Array = at.call(i + 1, j)
			var d: Array = at.call(i, j + 1)
			var g: Array = at.call(i + 1, j + 1)
			for t in [[a, g, b], [a, d, g]]:
				if ((t[1][0] as Vector3) - (t[0][0] as Vector3)).cross((t[2][0] as Vector3) - (t[0][0] as Vector3)).length_squared() < 1e-12:
					continue
				var turned: bool = ((t[1][0] as Vector3) - (t[0][0] as Vector3)).cross((t[2][0] as Vector3) - (t[0][0] as Vector3)).dot(t[0][1]) > 0.0
				for k in ([0, 2, 1] if turned else [0, 1, 2]):
					st.set_uv(Vector2.ZERO)
					st.set_color(color)
					st.set_normal(t[k][1])
					st.add_vertex(t[k][0])


## A round root (or anything that gets thinner) through the points.
static func root(st: SurfaceTool, pts: Array, r0: float, r1: float, color: Color) -> void:
	var rings := []
	for i in range(pts.size()):
		var p: Vector3 = pts[i]
		var y: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		var r := lerpf(r0, r1, float(i) / (pts.size() - 1))
		var ring := []
		for k in range(6):
			ring.append(p + (x * cos(TAU * k / 6.0) + z * sin(TAU * k / 6.0)) * r)
		rings.append(ring)
	for i in range(rings.size() - 1):
		for k in range(6):
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][(k + 1) % 6]
			var mid: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
			_quad(st, a, b, rings[i + 1][(k + 1) % 6], rings[i + 1][k], color, (a + b) * 0.5 - mid)


## A field stone in a wall: flat in front, its edges sloping back.
static func stone(st: SurfaceTool, c: Vector3, w: float, h: float, out: Vector3, color: Color) -> void:
	var x := Vector3.UP.cross(out).normalized()
	var ring := []
	var top := []
	for q in [[0.32, 0.5], [0.5, 0.28], [0.5, -0.3], [0.3, -0.5], [-0.34, -0.5], [-0.5, -0.26], [-0.5, 0.3], [-0.28, 0.5]]:
		var p := x * (float(q[0]) * w) + Vector3.UP * (float(q[1]) * h)
		ring.append(c + p)
		top.append(c + p * 0.80 + out * 0.045)
	for i in range(8):
		_quad(st, ring[i], ring[(i + 1) % 8], top[(i + 1) % 8], top[i], color.darkened(0.16), out + ((ring[i] as Vector3) - c))
		GiftLooks.tri(st, c + out * 0.05, top[i], top[(i + 1) % 8], color, out)


const LAMPS := [-3.9, -0.1, 3.3]
## the mushrooms in the corners: x, z, how high, how big, their color
const SHROOMS := [[-5.55, -1.82, 0.52, 0.24, NewBoards.RED], [-5.20, -1.95, 0.30, 0.15, Color("#ffb347")], [-5.60, 1.84, 0.44, 0.21, NewBoards.VIOLET],
	[5.62, 1.84, 0.50, 0.23, NewBoards.RED], [5.25, 1.97, 0.27, 0.13, Color("#7bdff2")], [5.66, -1.93, 0.26, 0.12, Color("#ffb347")]]


## (build 90) What's solid here besides the room itself (Vents has that): the
## beams, the lamps, the mushrooms. [middle, size, no look of its own, what it
## sounds like, turned, how round]
static func solids() -> Array:
	var out := []
	var hw := W * 0.5
	var box := func(c: Vector3, size: Vector3, mat := "wood", turn := Basis.IDENTITY, round := 0.02) -> void: out.append([c, size, null, mat, turn, round])
	for x: float in RIBS:
		for s in [-1.0, 1.0]:
			box.call(Vector3(x, H * 0.5, s * (hw - 0.05)), Vector3(0.17, H, 0.10))
			box.call(Vector3(x, H - 0.35, s * (hw - 0.35)), Vector3(0.11, 0.76, 0.10), "wood", Basis(Vector3.RIGHT, s * -PI * 0.25))
		box.call(Vector3(x, H - 0.075, 0), Vector3(0.17, 0.15, W))
	for s in [-1.0, 1.0]:
		box.call(Vector3(0, H - 0.05, s * (hw - 0.05)), Vector3(L, 0.10, 0.10))
	for x: float in LAMPS:
		box.call(Vector3(x, H - 0.41, 0.1), Vector3(0.44, 0.16, 0.44), "cap", Basis.IDENTITY, 0.075)
		box.call(Vector3(x, H - 0.54, 0.1), Vector3(0.18, 0.18, 0.18), "cap", Basis.IDENTITY, 0.08)
	# (the pot on the table)
	box.call(Vector3(Vents.TV_X + 0.30, 0.55, -0.26), Vector3(0.15, 0.28, 0.15), "cap", Basis.IDENTITY, 0.05)
	for q in SHROOMS + [[Vents.TV_X - 0.80, -hw + 0.20, 0.74, 0.12]]:
		var r: float = q[3]
		box.call(Vector3(q[0], float(q[2]) * 0.5, q[1]), Vector3(r * 0.6, q[2], r * 0.6), "cap", Basis.IDENTITY, r * 0.25)
		box.call(Vector3(q[0], float(q[2]) + r * 0.30, q[1]), Vector3(r * 1.86, r * 0.74, r * 1.86), "cap", Basis.IDENTITY, r * 0.33)
	return out


## All of it but the boards, the vents and the TV's picture.
static func build(hall: Node3D) -> void:
	var st := GiftLooks._st()
	var gl := GiftLooks._st()
	var hl := L * 0.5
	var hw := W * 0.5
	# the floor: planks across the room
	_quad(st, Vector3(-hl, 0.0, -hw), Vector3(hl, 0.0, -hw), Vector3(hl, 0.0, hw), Vector3(-hl, 0.0, hw), Color("#3a2113"), Vector3.UP)
	var n := 40
	for i in range(n):
		var x0 := -hl + L * i / n + 0.006
		var x1 := -hl + L * (i + 1) / n - 0.006
		var cut := lerpf(-hw * 0.7, hw * 0.7, _rnd(i, 1.0))
		for q in [[-hw, cut - 0.005], [cut + 0.005, hw]]:
			_quad(st, Vector3(x0, 0.004, q[0]), Vector3(x1, 0.004, q[0]), Vector3(x1, 0.004, q[1]), Vector3(x0, 0.004, q[1]),
				FLOOR.lerp(Color("#7c4425"), _rnd(i, float(q[0]))).lightened(0.06 * _rnd(i, 3.0)), Vector3.UP)
	# the ceiling: boards along it
	_quad(st, Vector3(-hl, H, -hw), Vector3(hl, H, -hw), Vector3(hl, H, hw), Vector3(-hl, H, hw), Color("#2c190e"), Vector3.DOWN)
	for i in range(13):
		var z0 := -hw + W * i / 13.0
		var z1 := -hw + W * (i + 1) / 13.0 - 0.008
		var cx := lerpf(-2.0, 2.0, _rnd(i, 7.0))
		for q in [[-hl, cx], [cx + 0.01, hl]]:
			_quad(st, Vector3(q[0], H - 0.004, z0), Vector3(q[1], H - 0.004, z0), Vector3(q[1], H - 0.004, z1), Vector3(q[0], H - 0.004, z1),
				Color("#8a5633").lerp(Color("#6d4126"), _rnd(i, float(q[1]))), Vector3.DOWN)
	# the walls: plaster, with a row or two of field stones at the bottom
	var stones := [Color("#8f86a8"), Color("#7d7496"), Color("#a39ab8"), Color("#6f6787")]
	for wall in [[Vector3(-hl, 0, -hw), Vector3(hl, 0, -hw), Vector3.BACK], [Vector3(hl, 0, hw), Vector3(-hl, 0, hw), Vector3.FORWARD],
			[Vector3(-hl, 0, hw), Vector3(-hl, 0, -hw), Vector3.RIGHT], [Vector3(hl, 0, -hw), Vector3(hl, 0, hw), Vector3.LEFT]]:
		var a: Vector3 = wall[0]
		var b: Vector3 = wall[1]
		var out: Vector3 = wall[2]
		var d := (b - a).normalized()
		var length := a.distance_to(b)
		var nx := maxi(4, roundi(length / 0.6))
		var ys := [0.0, 0.55, 1.1, 1.65, 2.2, H]
		var p := func(i: int, j: int) -> Vector3:
			return a + d * (length * i / nx) + Vector3.UP * float(ys[j]) + out * (-0.02 * _rnd(i * 7.0 + a.x, j * 3.0 + a.z) if i > 0 and i < nx else 0.0)
		for i in range(nx):
			for j in range(ys.size() - 1):
				var col := PLASTER.lerp(Color("#d9bb8a"), 0.30 * _rnd(i + a.z, j)).darkened(0.10 * absf(float(ys[j]) - 1.2))
				_quad(st, p.call(i, j), p.call(i + 1, j), p.call(i + 1, j + 1), p.call(i, j + 1), col, out)
		for row in range(2):
			var x := 0.0 if row == 0 else -0.16
			var k := 0
			while x < length:
				var w := 0.34 + 0.24 * _rnd(k + a.z * 3.0, row + 5.0)
				var x1 := minf(x + w, length)
				if x1 - maxf(x, 0.0) > 0.12:
					var h := 0.24 + 0.04 * _rnd(k, row + 2.0) - 0.05 * row
					stone(st, a + d * ((maxf(x, 0.0) + x1) * 0.5) + Vector3.UP * (0.125 + 0.245 * row), x1 - maxf(x, 0.0) - 0.02, h, out, stones[int(_rnd(k + a.x, row) * 3.99)])
				x += w
				k += 1
	# beams: posts on both walls, one across the ceiling, braces in the corners
	for i in range(RIBS.size()):
		var x: float = RIBS[i]
		var c := NewBoards.DARK.lightened(0.05 * _rnd(i, 4.0))
		for s in [-1.0, 1.0]:
			beam(st, Vector3(x, 0, s * (hw - 0.05)), Vector3(x, H, s * (hw - 0.05)), 0.17, 0.10, c)
			beam(st, Vector3(x, H - 0.62, s * (hw - 0.08)), Vector3(x, H - 0.08, s * (hw - 0.62)), 0.11, 0.10, c.lightened(0.05))
			NewBoards.plate(st, 0.24, 0.12, 0.12, Vector3(x, 0.06, s * (hw - 0.06)), 0.03, c.darkened(0.2))
		beam(st, Vector3(x, H - 0.075, -hw), Vector3(x, H - 0.075, hw), 0.17, 0.15, c)
	for s in [-1.0, 1.0]:
		beam(st, Vector3(-hl, H - 0.05, s * (hw - 0.05)), Vector3(hl, H - 0.05, s * (hw - 0.05)), 0.10, 0.10, NewBoards.DARK)
	# roots that came through from above
	for q in [[-5.1, -1.0, 0.9, 0.5], [-3.4, 1.0, -1.1, 0.34], [-0.7, -1.0, 0.8, 0.24], [0.5, 1.0, 1.0, 0.36], [2.9, 1.0, -0.7, 0.30], [4.9, 1.0, 0.7, 0.5], [5.3, -1.0, -0.6, 0.42]]:
		var x: float = q[0]
		var s: float = q[1]
		var go: float = q[2]
		var down: float = q[3]
		root(st, [Vector3(x, H + 0.02, s * (hw - 0.75)), Vector3(x + go * 0.12, H - 0.07, s * (hw - 0.45)), Vector3(x + go * 0.35, H - 0.10, s * (hw - 0.16)), Vector3(x + go * 0.55, H - 0.10 - down * 0.5, s * (hw - 0.05)), Vector3(x + go * 0.62, H - 0.14 - down, s * (hw - 0.03))], 0.055, 0.012, ROOT)
		root(st, [Vector3(x + go * 0.12, H - 0.05, s * (hw - 0.5)), Vector3(x - go * 0.05, H - 0.16, s * (hw - 0.62)), Vector3(x - go * 0.02, H - 0.34, s * (hw - 0.66))], 0.026, 0.006, ROOT.lightened(0.08))
	# lamps
	for x: float in LAMPS:
		GiftLooks.add(st, GiftLooks.can(0.008, 0.36, 5), GiftLooks.at(Vector3(x, H - 0.18, 0.1)), NewBoards.DARK)
		GiftLooks.add(st, NewBoards.dome(0.24, 0.20, 18), GiftLooks.at(Vector3(x, H - 0.46, 0.1)), NewBoards.RED if absf(x) < 1.0 else NewBoards.VIOLET)
		GiftLooks.add(st, GiftLooks.can(0.236, 0.02, 18), GiftLooks.at(Vector3(x, H - 0.465, 0.1)), Color("#f0cfae"))
		for k in range(5):
			var a := k * 2.4
			GiftLooks.add(st, GiftLooks.ball(0.034, 7), GiftLooks.at(Vector3(x + cos(a) * 0.15, H - 0.33 - 0.03 * (k % 2), 0.1 + sin(a) * 0.15)), NewBoards.SPOT)
		GiftLooks.add(gl, GiftLooks.ball(0.10, 14), GiftLooks.at(Vector3(x, H - 0.53, 0.1)), Color("#ffdf9e"))
	# little lights along the walls, from beam to beam
	for i in range(RIBS.size() - 1):
		for s in [-1.0, 1.0]:
			NewBoards.bulbs_into(st, gl, Vector3(RIBS[i] + 0.1, H - 0.16, s * (hw - 0.12)), Vector3(RIBS[i + 1] - 0.1, H - 0.16, s * (hw - 0.12)), 0.11, 5 if i != 1 else 4, 0.026)
	# the rug
	for q in [[1.95, 1.45, RUG, 0.007], [1.62, 1.18, CREAM, 0.010], [1.48, 1.06, RUG, 0.013], [0.98, 0.68, BLUE, 0.016], [0.82, 0.55, CREAM, 0.019]]:
		_ellipse(st, Vector3(Vents.TV_X - 0.35, q[3], 0.15), q[0], q[1], q[2])
	_couch(st, Vector3(Vents.TV_X, 0, 1.25), Vector3(0, 0, -1), 2.2)
	_couch(st, Vector3(Vents.TV_X - 1.75, 0, 0.0), Vector3(1, 0, 0), 1.8)
	# the table: a thick round-cornered board on two stumps, a mushroom on it
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	NewBoards.plate(st, 1.02, 0.57, 0.08, Vector3(Vents.TV_X, 0.38, -0.2), 0.16, NewBoards.WOOD, flat)
	for s in [-1.0, 1.0]:
		GiftLooks.add(st, GiftLooks.can(0.17, 0.34, 11, 0.14), GiftLooks.at(Vector3(Vents.TV_X + s * 0.27, 0.17, -0.2)), NewBoards.DARK.lightened(0.10))
	_pot(st, gl, Vector3(Vents.TV_X + 0.30, 0.42, -0.26))
	# the bench under the TV, with drawers
	NewBoards.plate(st, 1.92, 0.46, 0.08, Vector3(Vents.TV_X, 0.46, -hw + 0.23), 0.10, NewBoards.WOOD, flat)
	GiftLooks.add(st, GiftLooks.box(Vector3(1.74, 0.36, 0.36)), GiftLooks.at(Vector3(Vents.TV_X, 0.24, -hw + 0.21)), NewBoards.DARK)
	for k in range(3):
		var dc := Vector3(Vents.TV_X + (k - 1) * 0.57, 0.24, -hw + 0.40)
		NewBoards.plate(st, 0.52, 0.28, 0.03, dc, 0.05, NewBoards.LIGHT.darkened(0.12))
		GiftLooks.add(st, GiftLooks.ball(0.028, 8), GiftLooks.at(dc + Vector3(0, 0, 0.03)), NewBoards.RED)
	NewBoards.shroom(st, Vents.TV_X - 0.80, -hw + 0.20, 0.74, 0.12, Color("#ffb347"), 0.035, 5)
	# round the TV: wood, a pair of ears on top
	NewBoards.plate(st, Vents.TV_SIZE.x + 0.34, Vents.TV_SIZE.y + 0.34, 0.06, Vector3(Vents.TV_X, Vents.TV_Y, -hw + 0.03), 0.14, NewBoards.WOOD)
	NewBoards.plate(st, Vents.TV_SIZE.x + 0.22, Vents.TV_SIZE.y + 0.22, 0.02, Vector3(Vents.TV_X, Vents.TV_Y, -hw + 0.065), 0.09, NewBoards.DARK)
	# mushrooms in the corners, some of them glowing
	for q in SHROOMS:
		NewBoards.shroom(st, q[0], q[1], q[2], q[3], q[4], float(q[3]) * 0.26, 6)
	for q in [[-5.72, -1.45, 0.16], [-5.05, 1.98, 0.13], [-4.90, 1.90, 0.10], [5.70, 1.42, 0.14], [1.32, -2.02, 0.12], [-1.48, 2.02, 0.13]]:
		var p := Vector3(q[0], q[2], q[1])
		GiftLooks.add(st, GiftLooks.can(0.012, q[2], 6), GiftLooks.at(Vector3(p.x, p.y * 0.5, p.z)), NewBoards.STEM)
		GiftLooks.add(gl, NewBoards.dome(0.055, 0.06, 10), GiftLooks.at(p), Color("#7df9ff"))
	NewBoards._put(hall, st, NewBoards._mat())
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	NewBoards._put(hall, gl, m)


static func _ellipse(st: SurfaceTool, c: Vector3, rx: float, rz: float, color: Color) -> void:
	var n := 36
	for i in range(n):
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		GiftLooks.tri(st, c, c + Vector3(cos(a) * rx, 0, sin(a) * rz), c + Vector3(cos(b) * rx, 0, sin(b) * rz), color, Vector3.UP)


## A toadstool couch: red and spotted outside, soft inside.
static func _couch(st: SurfaceTool, at: Vector3, face: Vector3, w: float) -> void:
	var rot := Basis(Vector3.UP, atan2(-face.x, -face.z))
	var add := func(c: Vector3, sz: Vector3, col: Color, e: float) -> void: soft(st, at + rot * c, sz, col, rot, e)
	add.call(Vector3(0, 0.19, -0.02), Vector3(w - 0.06, 0.36, 0.84), NewBoards.STEM.darkened(0.05), 0.30)
	add.call(Vector3(0, 0.50, 0.33), Vector3(w + 0.02, 0.98, 0.30), NewBoards.RED, 0.45)
	for s in [-1.0, 1.0]:
		add.call(Vector3(s * (w * 0.5 - 0.10), 0.34, -0.03), Vector3(0.27, 0.68, 0.92), NewBoards.RED, 0.45)
		var half := (w - 0.44) * 0.5
		add.call(Vector3(s * half * 0.5, 0.43, -0.11), Vector3(half - 0.01, 0.20, 0.66), CREAM, 0.42)
		add.call(Vector3(s * half * 0.5, 0.65, 0.17), Vector3(half - 0.02, 0.36, 0.17), CREAM.darkened(0.05), 0.5)
		# spots on the arms
		for q in [[0.60, -0.28, 0.07], [0.655, 0.06, 0.055]]:
			GiftLooks.add(st, GiftLooks.ball(1.0, 9), Transform3D(rot * Basis.from_scale(Vector3(q[2], 0.018, q[2])), at + rot * Vector3(s * (w * 0.5 - 0.10), q[0] + 0.07 * (0.65 - float(q[0])) / 0.05 * 0.0 + 0.02, q[1])), NewBoards.SPOT)
	# and on the back, seen from behind and from above
	for i in range(5):
		var x := lerpf(-w * 0.40, w * 0.40, i / 4.0)
		var r := 0.09 if i % 2 == 0 else 0.065
		GiftLooks.add(st, GiftLooks.ball(1.0, 9), Transform3D(rot * Basis.from_scale(Vector3(r, r, 0.016)), at + rot * Vector3(x, 0.66 if i % 2 == 0 else 0.36, 0.478)), NewBoards.SPOT)
		GiftLooks.add(st, GiftLooks.ball(1.0, 9), Transform3D(rot * Basis.from_scale(Vector3(r * 0.8, 0.014, r * 0.55)), at + rot * Vector3(x + 0.11, 0.985, 0.33)), NewBoards.SPOT)


## A clay pot with three glowing mushrooms.
static func _pot(st: SurfaceTool, gl: SurfaceTool, at: Vector3) -> void:
	GiftLooks.add(st, GiftLooks.can(0.055, 0.10, 12, 0.075), GiftLooks.at(at + Vector3(0, 0.05, 0)), Color("#c96f43"))
	GiftLooks.add(st, GiftLooks.can(0.082, 0.022, 12), GiftLooks.at(at + Vector3(0, 0.105, 0)), Color("#d98455"))
	for q in [[0.0, 0.0, 0.13, 0.05], [0.035, 0.02, 0.09, 0.034], [-0.036, 0.012, 0.075, 0.03]]:
		var p := at + Vector3(q[0], 0.11, q[1])
		GiftLooks.add(st, GiftLooks.can(0.009, q[2], 6), GiftLooks.at(p + Vector3(0, float(q[2]) * 0.5, 0)), NewBoards.STEM)
		GiftLooks.add(gl, NewBoards.dome(q[3], float(q[3]) * 1.0, 10), GiftLooks.at(p + Vector3(0, q[2], 0)), Color("#8ff0c0"))


## A board's frame: round-cornered wood, with a cap at each upper corner.
static func frame(board: Node3D, size: Vector2) -> void:
	var st := GiftLooks._st()
	NewBoards.plate(st, size.x + 0.19, size.y + 0.19, 0.05, Vector3(0, 0, -0.012), 0.09, NewBoards.DARK)
	NewBoards.plate(st, size.x + 0.13, size.y + 0.13, 0.03, Vector3(0, 0, -0.004), 0.06, NewBoards.WOOD)
	for s in [-1.0, 1.0]:
		var p := Vector3(s * (size.x * 0.5 + 0.05), size.y * 0.5 + 0.05, 0.0)
		GiftLooks.add(st, NewBoards.dome(0.085, 0.075, 14), GiftLooks.at(p), NewBoards.RED if s < 0.0 else NewBoards.VIOLET)
		for k in range(3):
			var a := k * 2.1 + 0.8
			GiftLooks.add(st, GiftLooks.ball(0.014, 6), GiftLooks.at(p + Vector3(cos(a) * 0.05, 0.055, sin(a) * 0.05)), NewBoards.SPOT)
	NewBoards._put(board, st, NewBoards._mat())
