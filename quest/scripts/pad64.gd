class_name Pad64
extends Node3D
## (build 84) Pickles' 64 CONTROLLER: gray, three handles, a stick in the
## middle that really tilts, colored buttons that really go down. Shaped after
## photos of the real one (no logo on it). For Pickles and the owner only; it
## plays the games on the TV in the vents (TVGames).
##
## Its own space: +X right, +Y to the top edge (where the cord is), +Z out of
## its face. You hold it in both hands when they're close together, else by its
## right handle.

const ITEM := "pad64"
## how wide it is (m), and that against the photo's pixels
const WIDE := 0.27
const S := WIDE / 1224.0
const GRAY := Color("#b3b5ba")
const DARK := Color("#4d5056")
const STICK_AT := Vector2(648, 693)
const A_AT := Vector2(965, 530)
const B_AT := Vector2(878, 442)
## the hands this close together (m) hold it between them
const TWO_NEAR := 0.09
const TWO_FAR := 0.46

static var _shell: ArrayMesh
static var _bits: ArrayMesh

var stick: Node3D
var btn_a: Node3D
var btn_b: Node3D
## what it shows being pressed: the stick (-1..1 each way), A, B
var push := Vector2.ZERO
var a_down := false
var b_down := false
var two := 0.0


func _init() -> void:
	name = "Pad64"
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.5
	mat.metallic_specular = 0.35
	if _shell == null:
		_shell = _make_shell()
		_bits = _make_bits()
	for m in [_shell, _bits]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		add_child(mi)
	# what moves: the stick, A and B
	stick = Node3D.new()
	stick.position = _on(STICK_AT, -26.0)
	add_child(stick)
	var st := GiftLooks._st()
	GiftLooks.add(st, GiftLooks.can(20 * S, 74 * S, 10), GiftLooks.at(Vector3(0, 0, 37 * S), Basis(Vector3.RIGHT, PI * 0.5)), Color("#c4c6ca"))
	GiftLooks.add(st, GiftLooks.can(58 * S, 20 * S, 20, 54 * S), GiftLooks.at(Vector3(0, 0, 84 * S), Basis(Vector3.RIGHT, PI * 0.5)), Color("#d9dbdf"))
	GiftLooks.add(st, GiftLooks.can(40 * S, 6 * S, 18), GiftLooks.at(Vector3(0, 0, 95 * S), Basis(Vector3.RIGHT, PI * 0.5)), Color("#eceef1"))
	GiftLooks.add(st, GiftLooks.can(20 * S, 6 * S, 14), GiftLooks.at(Vector3(0, 0, 98 * S), Basis(Vector3.RIGHT, PI * 0.5)), Color("#cfd1d6"))
	stick.add_child(GiftLooks.node(st.commit(), mat))
	btn_a = _button(A_AT, 48.0, Color("#1f3fbf"), mat)
	btn_b = _button(B_AT, 48.0, Color("#13874b"), mat)


func _button(at: Vector2, r: float, color: Color, mat: Material) -> Node3D:
	var n := Node3D.new()
	n.position = _on(at, 0.0)
	add_child(n)
	var st := GiftLooks._st()
	_cap(st, Vector3.ZERO, r, color)
	n.add_child(GiftLooks.node(st.commit(), mat))
	return n


# ==================================================================== shape

## A tapered handle: how far outside it is (photo pixels).
static func _taper(p: Vector2, a: Vector2, b: Vector2, ra: float, rb: float) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t) - lerpf(ra, rb, t)


static func _rbox(p: Vector2, c: Vector2, half: Vector2, r: float) -> float:
	var q := (p - c).abs() - half + Vector2(r, r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


static func _smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## Its outline (below 0: inside), in photo pixels.
static func outline(p: Vector2) -> float:
	var q := Vector2(640.0 + absf(p.x - 640.0), p.y)
	var d := _rbox(q, Vector2(640, 372), Vector2(580, 229), 222.0)
	d = _smin(d, _rbox(q, Vector2(640, 205), Vector2(229, 150), 48.0), 26.0)
	d = _smin(d, _taper(q, Vector2(1120, 560), Vector2(1148, 925), 128.0, 64.0), 90.0)
	d = _smin(d, _taper(q, Vector2(640, 640), Vector2(640, 1168), 178.0, 72.0), 90.0)
	return d


## How high its face is there, and how low its back, in photo pixels.
static func _high(p: Vector2, d: float) -> Vector2:
	var k := clampf(-d / 78.0, 0.0, 1.0)
	var prof := sqrt(maxf(0.0, 1.0 - (1.0 - k) * (1.0 - k)))
	# the block in the middle at the top stands out
	var x := absf(p.x - 640.0)
	var lift := 34.0 * (1.0 - smoothstep(205.0, 236.0, x)) * (1.0 - smoothstep(250.0, 430.0, p.y))
	# the handles bend down, away from its face
	var t := clampf((p.y - 560.0) / 680.0, 0.0, 1.0)
	var droop := -150.0 * t * t
	return Vector2((58.0 + lift) * prof + droop, -(66.0 + 34.0 * smoothstep(560.0, 800.0, p.y)) * prof + droop)


## A spot of the photo on its face, in its own space (up: pixels above it).
static func _on(p: Vector2, up: float) -> Vector3:
	return Vector3((p.x - 640.0) * S, (560.0 - p.y) * S, (_high(p, outline(p)).x + up) * S)


## The gray shell: a grid over the photo, its edge pulled onto the outline,
## puffed out to both sides.
static func _make_shell() -> ArrayMesh:
	var step := 33.0
	var nx := 40
	var ny := 40
	var at := PackedVector2Array()
	var ds := PackedFloat32Array()
	for j in range(ny):
		for i in range(nx):
			var p := Vector2(640.0 + (i - (nx - 1) * 0.5) * step, 30.0 + j * step)
			var d := outline(p)
			# points just outside (or barely inside) come to the edge
			for q in range(3):
				if d > -step * 0.30 and d < step * 0.95:
					var g := Vector2(outline(p + Vector2(1, 0)) - outline(p - Vector2(1, 0)), outline(p + Vector2(0, 1)) - outline(p - Vector2(0, 1)))
					if g.length() > 1e-4:
						p -= g.normalized() * d
					d = outline(p)
			at.append(p)
			ds.append(d)
	var nrm := func(p: Vector2, top: bool) -> Vector3:
		var e := 5.0
		var h := func(q: Vector2) -> float:
			var v := _high(q, minf(outline(q), 0.0))
			return v.x if top else v.y
		var gx: float = (h.call(p + Vector2(e, 0)) - h.call(p - Vector2(e, 0))) / (2.0 * e)
		var gy: float = (h.call(p + Vector2(0, e)) - h.call(p - Vector2(0, e))) / (2.0 * e)
		# (photo y goes down, ours up)
		var n := Vector3(-gx, gy, 1.0) if top else Vector3(gx, -gy, -1.0)
		return n.normalized()
	var st := GiftLooks._st()
	var vert := func(k: int, top: bool) -> void:
		var p := at[k]
		var h := _high(p, minf(ds[k], 0.0))
		st.set_color(GRAY if top else GRAY.darkened(0.06))
		st.set_normal(nrm.call(p, top))
		st.add_vertex(Vector3((p.x - 640.0) * S, (560.0 - p.y) * S, (h.x if top else h.y) * S))
	for j in range(ny - 1):
		for i in range(nx - 1):
			var a := j * nx + i
			for tr in [[a, a + 1, a + nx + 1], [a, a + nx + 1, a + nx]]:
				if ds[tr[0]] < 1.0 and ds[tr[1]] < 1.0 and ds[tr[2]] < 1.0:
					var c := (at[tr[0]] + at[tr[1]] + at[tr[2]]) / 3.0
					if outline(c) > 3.0:
						continue
					for k in tr:
						vert.call(k, true)
					for k in [tr[0], tr[2], tr[1]]:
						vert.call(k, false)
	return st.commit()


## A button: a short can with a softly rounded top.
static func _cap(st: SurfaceTool, p: Vector3, r: float, color: Color, high := 20.0) -> void:
	var turn := Basis(Vector3.RIGHT, PI * 0.5)
	GiftLooks.add(st, GiftLooks.can((r + 5.0) * S, 5.0 * S, 18), GiftLooks.at(p + Vector3(0, 0, 0.5 * S), turn), GRAY.darkened(0.35))
	GiftLooks.add(st, GiftLooks.can(r * S, high * S, 18), GiftLooks.at(p + Vector3(0, 0, high * 0.5 * S), turn), color)
	GiftLooks.add(st, GiftLooks.ball(r * S, 18), Transform3D(turn * Basis.from_scale(Vector3(1.0, 0.20, 1.0)), p + Vector3(0, 0, high * S)), color.lightened(0.10))


## Everything on it that doesn't move: the plus pad, START, the four yellow
## ones, the stick's ring, L, R and Z, and its cord.
static func _make_bits() -> ArrayMesh:
	var st := GiftLooks._st()
	var turn := Basis(Vector3.RIGHT, PI * 0.5)
	# the plus pad in its round dish
	var dp := Vector2(263, 418)
	GiftLooks.add(st, GiftLooks.can(134 * S, 8 * S, 28, 128 * S), GiftLooks.at(_on(dp, 1.0), turn), GRAY.lightened(0.12))
	for b in [Vector3(206, 80, 30), Vector3(80, 206, 30)]:
		GiftLooks.add(st, GiftLooks.box(b * S), GiftLooks.at(_on(dp, 16.0)), DARK.lightened(0.10))
	GiftLooks.add(st, GiftLooks.can(24 * S, 4 * S, 14), GiftLooks.at(_on(dp, 32.0), turn), DARK)
	# START, and the yellow ones round a thin ring
	_cap(st, _on(Vector2(646, 450), 0.0), 44.0, Color("#d3321d"))
	var ring := TorusMesh.new()
	ring.inner_radius = 76 * S
	ring.outer_radius = 82 * S
	ring.rings = 28
	ring.ring_segments = 5
	GiftLooks.add(st, ring, GiftLooks.at(_on(Vector2(1056, 371), 1.0), turn), GRAY.darkened(0.25))
	for c in [Vector2(1054, 300), Vector2(983, 370), Vector2(1129, 373), Vector2(1057, 440)]:
		_cap(st, _on(c, 0.0), 35.0, Color("#ffc814"))
	# the stick's dark ring with its eight-sided hole
	var s0 := _on(STICK_AT, 0.0)
	GiftLooks.add(st, GiftLooks.can(130 * S, 14 * S, 32, 118 * S), GiftLooks.at(s0 + Vector3(0, 0, 4 * S), turn), DARK)
	GiftLooks.add(st, GiftLooks.can(78 * S, 2 * S, 8), GiftLooks.at(s0 + Vector3(0, 0, 12.5 * S), Basis(Vector3.BACK, PI / 8.0) * turn), Color("#1d1e22"))
	# a plain oval where a name would be
	GiftLooks.add(st, GiftLooks.can(32 * S, 5 * S, 20), Transform3D(Basis.from_scale(Vector3(4.1, 1.0, 1.0)) * turn, _on(Vector2(644, 189), 0.0)), GRAY.darkened(0.10))
	GiftLooks.add(st, GiftLooks.can(27 * S, 7 * S, 20), Transform3D(Basis.from_scale(Vector3(4.55, 1.0, 1.0)) * turn, _on(Vector2(644, 189), 0.0)), GRAY.lightened(0.05))
	# L and R along the top edges, Z behind the middle handle
	for sg in [-1.0, 1.0]:
		GiftLooks.add(st, GiftLooks.box(Vector3(236, 62, 46) * S), GiftLooks.at(Vector3(sg * 368.0 * S, (560.0 - 188.0) * S, 6 * S), Basis(Vector3.BACK, -sg * 0.17)), DARK)
	GiftLooks.add(st, GiftLooks.box(Vector3(96, 190, 60) * S), GiftLooks.at(Vector3(0, (560.0 - 700.0) * S, -88 * S), Basis(Vector3.RIGHT, -0.12)), DARK)
	# its cord, out of the top edge
	var p := Vector3(0, (560.0 - 66.0) * S, 6 * S)
	var dir := Vector3(0, 1, 0)
	for k in range(9):
		var n := p + dir * 0.017
		var d := n - p
		GiftLooks.add(st, GiftLooks.can(0.0048, d.length() * 1.12, 8), Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (p + n) * 0.5), Color("#1b1c1f"))
		p = n
		dir = (dir + Vector3(-0.10, -0.03, -0.24)).normalized()
	return st.commit()


# =================================================================== holding

## Between your hands, or by its right handle in your right hand. l, r: the
## hands (their -Z is where they point, +Y up); up: the way it faces.
func hold(l: Transform3D, r: Transform3D, dt := 0.016) -> void:
	top_level = true
	var gap := r.origin - l.origin
	var far := gap.length()
	var want := 1.0 if far > TWO_NEAR and far < TWO_FAR else 0.0
	two = move_toward(two, want, dt * 6.0)
	# in one hand: its right handle in your palm
	var rb := r.basis.orthonormalized()
	var one_b := rb * Basis(Vector3.RIGHT, -PI * 0.5 + 0.35)
	var one := Transform3D(one_b, r.origin - one_b * Vector3(0.100, -0.055, 0.012))
	var out := one
	if two > 0.0 and far > 0.02:
		var x := gap / far
		var f := (-(l.basis.orthonormalized().z) - rb.z).normalized()
		# (it leans up at you a little)
		var y := (f - x * f.dot(x)).normalized()
		var z := x.cross(y).normalized()
		var b := Basis(x, y, z) * Basis(Vector3.RIGHT, 0.30)
		var both := Transform3D(b, (l.origin + r.origin) * 0.5 + b * Vector3(0, 0.042, 0.012))
		out = one.interpolate_with(both, smoothstep(0.0, 1.0, two)) if two < 1.0 else both
	global_transform = out


## The stick leans, A and B go down.
func show_input() -> void:
	stick.rotation = Vector3(-push.y * 0.40, push.x * 0.40, 0.0)
	btn_a.get_child(0).position.z = -0.0026 if a_down else 0.0
	btn_b.get_child(0).position.z = -0.0026 if b_down else 0.0
