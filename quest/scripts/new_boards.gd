class_name NewBoards
extends RefCounted
## (build 89) What the scoreboard with its buttons, the SERVERS board and the
## mirror look like in the mushroom house: mushroom posts,
## round wood, glowing bulbs, letters that stick out. Everything here is only
## the frames; what's on them is GameUI's, ServerBoard's and Mirror's.
## (From the spot on the wall behind them: x along the wall, y up, z into the
## room.)

const WOOD := Color("#a5673b")
const DARK := Color("#5c3820")
const LIGHT := Color("#d79a5e")
const STEM := Color("#fbefd9")
const RED := Color("#ee4f3b")
const VIOLET := Color("#9a6cf0")
const GREEN := Color("#6fbf4a")
const SPOT := Color("#fffaf2")
const BULBS := [Color("#ffd43b"), Color("#ff8787"), Color("#74c0fc"), Color("#8ce99a"), Color("#e599f7")]


static func _mat() -> Material:
	# (build 90: the house's lamps shine on them)
	return Level.lit()


static func _put(parent: Node3D, st: SurfaceTool, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)
	return mi


## A piece of something round: a cap (half a ball).
static func dome(r: float, h: float, seg := 18) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.is_hemisphere = true
	s.radial_segments = seg
	s.rings = 6
	return s


## A mushroom: stem from the floor to y, a spotted cap on it.
static func shroom(st: SurfaceTool, x: float, z: float, y: float, r: float, cap: Color, stem := 0.085, spots := 7) -> void:
	var foot := CylinderMesh.new()
	foot.top_radius = stem
	foot.bottom_radius = stem * 1.45
	foot.height = 0.35
	foot.radial_segments = 12
	GiftLooks.add(st, foot, GiftLooks.at(Vector3(x, 0.175, z)), STEM.darkened(0.08))
	GiftLooks.add(st, GiftLooks.can(stem, y - 0.33, 12, stem * 0.92), GiftLooks.at(Vector3(x, 0.33 + (y - 0.33) * 0.5, z)), STEM)
	GiftLooks.add(st, dome(r, r * 0.72), GiftLooks.at(Vector3(x, y, z)), cap)
	GiftLooks.add(st, GiftLooks.can(r * 0.985, 0.03, 18, r * 0.99), GiftLooks.at(Vector3(x, y - 0.005, z)), Color("#f0cfae"))
	for i in range(spots):
		var a := i * 2.4 + 0.5
		var k := 0.25 + 0.6 * float(i) / maxf(1.0, spots - 1.0)
		var p := Vector3(cos(a) * k, sqrt(maxf(0.0, 1.0 - k * k)) * 0.72, sin(a) * k) * r
		var n := Vector3(p.x, p.y / 0.52, p.z).normalized()
		var s := r * (0.2 if i % 2 == 0 else 0.14)
		GiftLooks.add(st, GiftLooks.ball(1.0, 8), Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis.from_scale(Vector3(s, s * 0.22, s)), Vector3(x, y, z) + p), SPOT)


## A flat plate with round corners: w by h by d, its middle at c.
static func plate(st: SurfaceTool, w: float, h: float, d: float, c: Vector3, r: float, color: Color, basis := Basis.IDENTITY) -> void:
	var pts := PackedVector2Array()
	for q in [[1, 1, 0.0], [-1, 1, 0.5], [-1, -1, 1.0], [1, -1, 1.5]]:
		for i in range(6):
			var a: float = PI * (float(q[2]) + 0.1 * i)
			pts.append(Vector2(float(q[0]) * (w * 0.5 - r) + cos(a) * r, float(q[1]) * (h * 0.5 - r) + sin(a) * r))
	extrude(st, pts, d, Transform3D(basis, c), color)


## An outline (counterclockwise) made thick: both faces and the side.
static func extrude(st: SurfaceTool, pts: PackedVector2Array, d: float, xf: Transform3D, color: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(pts)
	var hz := d * 0.5
	for f in [1.0, -1.0]:
		for i in range(0, idx.size(), 3):
			var t := [pts[idx[i]], pts[idx[i + 1]], pts[idx[i + 2]]]
			var ccw: bool = ((t[1] as Vector2) - (t[0] as Vector2)).cross((t[2] as Vector2) - (t[0] as Vector2)) > 0.0
			# (Godot's front faces go round clockwise)
			if ccw == (f > 0.0):
				t = [t[0], t[2], t[1]]
			for p: Vector2 in t:
				st.set_uv(Vector2.ZERO)
				st.set_color(color)
				st.set_normal((xf.basis * Vector3(0, 0, f)).normalized())
				st.add_vertex(xf * Vector3(p.x, p.y, hz * f))
	for i in range(pts.size()):
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var n := Vector2(b.y - a.y, a.x - b.x).normalized()
		for v in [Vector3(a.x, a.y, hz), Vector3(b.x, b.y, -hz), Vector3(b.x, b.y, hz), Vector3(a.x, a.y, hz), Vector3(a.x, a.y, -hz), Vector3(b.x, b.y, -hz)]:
			st.set_uv(Vector2.ZERO)
			st.set_color(color.darkened(0.12))
			st.set_normal((xf.basis * Vector3(n.x, n.y, 0)).normalized())
			st.add_vertex(xf * v)


## Letters that stick out: [[text, color], ...] beside each other, `wide` in
## all, their middle at c.
static func letters(parent: Node3D, font: Font, parts: Array, wide: float, c: Vector3, depth := 0.12) -> Node3D:
	var root := Node3D.new()
	root.position = c
	parent.add_child(root)
	signs = signs.filter(func(q: Array) -> bool: return is_instance_valid(q[0]))
	signs.append([root, font, parts, wide, depth])
	_letters(root, font, parts, wide, depth)
	return root


## (P2) every sign made of letters: they're made again in another language
static var signs: Array = []


static func new_language() -> void:
	for q in signs:
		if is_instance_valid(q[0]):
			for ch in (q[0] as Node3D).get_children():
				ch.queue_free()
			_letters(q[0], q[1], q[2], q[3], q[4])


static func _letters(root: Node3D, font: Font, parts: Array, wide: float, depth: float) -> void:
	var list := []
	var x := 0.0
	for p in parts:
		var tm := TextMesh.new()
		tm.text = Lang.t(p[0])
		tm.font = font
		tm.font_size = 64
		tm.pixel_size = 0.01
		tm.depth = depth
		tm.curve_step = 2.0
		var bb := tm.get_aabb()
		list.append([tm, bb, p[1], x])
		x += bb.size.x + 0.2
	x -= 0.2
	var k := wide / maxf(x, 0.01)
	for q in list:
		var bb: AABB = q[1]
		var mi := MeshInstance3D.new()
		mi.mesh = q[0]
		mi.scale = Vector3.ONE * k
		mi.position = Vector3((float(q[3]) - x * 0.5 - bb.position.x) * k, -(bb.position.y + bb.size.y * 0.5) * k, 0)
		var m := StartTitle._shader(StartTitle.WORDS_SHADER)
		m.set_shader_parameter("front", q[2])
		m.set_shader_parameter("side", (q[2] as Color).darkened(0.55))
		m.set_shader_parameter("high", bb.size.y)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


## Glowing bulbs on a string that hangs from a to b.
static func bulbs(parent: Node3D, a: Vector3, b: Vector3, sag: float, n: int, r := 0.034) -> void:
	var st := GiftLooks._st()
	var gl := GiftLooks._st()
	bulbs_into(st, gl, a, b, sag, n, r)
	_put(parent, st, _mat())
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	_put(parent, gl, m)


static func bulbs_into(st: SurfaceTool, gl: SurfaceTool, a: Vector3, b: Vector3, sag: float, n: int, r: float) -> void:
	var was := a
	for i in range(1, n * 2 + 1):
		var t := i / (n * 2.0)
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		var d := p - was
		GiftLooks.add(st, GiftLooks.can(0.008, d.length() + 0.004, 5), Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (p + was) * 0.5), DARK)
		if i % 2 == 1:
			GiftLooks.add(st, GiftLooks.can(0.014, 0.03, 6), GiftLooks.at(p - Vector3(0, 0.018, 0)), DARK)
			GiftLooks.add(gl, GiftLooks.ball(r, 8), GiftLooks.at(p - Vector3(0, 0.032 + r, 0)), BULBS[(i / 2) % BULBS.size()])
		was = p


## The scoreboard's: two tall mushrooms, a round plank behind it, the name on
## top, bulbs, and the desk its buttons are on.
static func scoreboard(parent: Node3D, phys: Phys, font: Font, at: Transform3D, cols: PackedInt32Array) -> PackedInt32Array:
	var root := Node3D.new()
	root.transform = at
	parent.add_child(root)
	var st := GiftLooks._st()
	var c := GameUI.NEW_BOARD.origin
	var bs := GameUI.BOARD_SIZE
	plate(st, bs.x + 0.34, bs.y + 0.34, 0.07, Vector3(0, c.y, 0.035), 0.16, DARK)
	plate(st, bs.x + 0.24, bs.y + 0.24, 0.05, Vector3(0, c.y, 0.055), 0.12, WOOD)
	plate(st, bs.x + 0.06, bs.y + 0.06, 0.012, Vector3(0, c.y, 0.078), 0.05, Color("#120b24"))
	for s in [-1.0, 1.0]:
		shroom(st, s * (bs.x * 0.5 + 0.24), 0.17, c.y + bs.y * 0.5 + 0.12, 0.33, RED if s < 0 else VIOLET, 0.075)
		shroom(st, s * (bs.x * 0.5 + 0.47), 0.36, 0.36, 0.15, Color("#ffb347") if s < 0 else Color("#7bdff2"), 0.035, 4)
	# the plank the name's on
	plate(st, 2.0, 0.36, 0.08, Vector3(0, c.y + bs.y * 0.5 + 0.33, 0.07), 0.12, WOOD)
	plate(st, 1.92, 0.28, 0.02, Vector3(0, c.y + bs.y * 0.5 + 0.33, 0.115), 0.09, DARK)
	# the desk: a thick round-cornered top leaning toward you on two stumps
	var pb := Basis(Vector3.RIGHT, GameUI.NEW_TILT)
	var pc := GameUI.NEW_PANEL
	plate(st, 2.62, 1.06, 0.14, pc + pb * Vector3(0, -0.02, 0.0), 0.16, WOOD, pb)
	plate(st, 2.46, 0.90, 0.02, pc + pb * Vector3(0, -0.02, 0.066), 0.12, DARK, pb)
	for s in [-1.0, 1.0]:
		var leg := CylinderMesh.new()
		leg.top_radius = 0.16
		leg.bottom_radius = 0.23
		leg.height = 0.34
		leg.radial_segments = 11
		GiftLooks.add(st, leg, GiftLooks.at(Vector3(s * 0.86, 0.17, 0.50)), STEM)
	_put(root, st, _mat())
	letters(root, font, [["SHROOM", Color("#ffb347")], ["SCRAMBLE", Color("#7bdff2")]], 1.72, Vector3(0, c.y + bs.y * 0.5 + 0.33, 0.14))
	bulbs(root, Vector3(-bs.x * 0.5 - 0.1, c.y + bs.y * 0.5 + 0.12, 0.2), Vector3(-1.0, c.y + bs.y * 0.5 + 0.36, 0.13), 0.05, 2)
	bulbs(root, Vector3(1.0, c.y + bs.y * 0.5 + 0.36, 0.13), Vector3(bs.x * 0.5 + 0.1, c.y + bs.y * 0.5 + 0.12, 0.2), 0.05, 2)
	# solid: the board, the desk and its legs, the two mushrooms
	cols.append(phys.add_box(at * Vector3(0, c.y + 0.05, 0.04), Vector3(bs.x * 0.5 + 0.16, bs.y * 0.5 + 0.2, 0.04), at.basis, "wood"))
	cols.append(phys.add_box(at * (pc + pb * Vector3(0, -0.02, 0.0)), Vector3(1.30, 0.52, 0.07), at.basis * pb, "wood"))
	for s in [-1.0, 1.0]:
		cols.append(phys.add_capsule(at * Vector3(s * 0.86, 0.1, 0.50), at * Vector3(s * 0.86, 0.22, 0.50), 0.19, "cap"))
		var top := c.y + bs.y * 0.5 + 0.12
		cols.append(phys.add_capsule(at * Vector3(s * (bs.x * 0.5 + 0.24), 0.0, 0.17), at * Vector3(s * (bs.x * 0.5 + 0.24), top, 0.17), 0.085, "cap"))
		cols.append(phys.add_ellipsoid(at * Vector3(s * (bs.x * 0.5 + 0.24), top, 0.17), Vector3(0.33, 0.24, 0.33), "cap", 1.0))
	# (build 90) and the plank with the name, and the two little mushrooms
	cols.append(phys.add_box(at * Vector3(0, c.y + bs.y * 0.5 + 0.33, 0.115), Vector3(1.0, 0.18, 0.085), at.basis, "wood"))
	for s in [-1.0, 1.0]:
		_shroom_solid(phys, cols, at, Vector3(s * (bs.x * 0.5 + 0.47), 0.36, 0.36), 0.15, 0.035)
	return cols


## A mushroom (shroom()) that's solid: its stem and its cap. (cap: where its cap starts.)
static func _shroom_solid(phys: Phys, cols: PackedInt32Array, at: Transform3D, cap: Vector3, r: float, stem: float) -> void:
	cols.append(phys.add_capsule(at * Vector3(cap.x, 0.0, cap.z), at * cap, stem * 1.15, "cap"))
	cols.append(phys.add_ellipsoid(at * cap, Vector3(r, r * 0.72, r), "cap", 1.0))


## (build 90) What of the SERVERS board is solid: the board, its legs, the
## violet cap on top with the aerial, the little mushrooms. (at: the board's.)
static func servers_solid(phys: Phys, at: Transform3D) -> PackedInt32Array:
	var cols := PackedInt32Array()
	var w := ServerBoard.W
	var h := ServerBoard.H
	var y := ServerBoard.FACE_Y
	cols.append(phys.add_box(at * Vector3(0, y, -0.06), Vector3(w * 0.5 + 0.15, h * 0.5 + 0.15, 0.05), at.basis, "wood"))
	for s in [-1.0, 1.0]:
		var foot := y - h * 0.5
		cols.append(phys.add_capsule(at * Vector3(s * w * 0.36, 0.06, -0.06), at * Vector3(s * w * 0.36, foot, -0.06), 0.105, "cap"))
		_shroom_solid(phys, cols, at, Vector3(s * (w * 0.5 + 0.28), 0.42 if s > 0 else 0.3, 0.12), 0.17 if s > 0 else 0.13, 0.04)
	var top := y + h * 0.5 + 0.13
	cols.append(phys.add_ellipsoid(at * Vector3(0, top - 0.02, -0.02), Vector3(w * 0.5 + 0.265, 0.445, 0.345), "cap", 1.0, at.basis))
	cols.append(phys.add_capsule(at * Vector3(0.62, top + 0.2, -0.02), at * Vector3(0.62, top + 0.62, -0.02), 0.03, "stone"))
	cols.append(phys.add_sphere(at * Vector3(0.62, top + 0.62, -0.02), 0.05, "stone"))
	return cols


## (build 90) What of the mirror's arch is solid: slices as wide as the arch is
## there, and the mushrooms on top. (at: the glass's middle.) The first one has
## the glass on its front.
static func mirror_solid(phys: Phys, at: Transform3D, half: Vector2, drop: float) -> PackedInt32Array:
	var cols := PackedInt32Array()
	var arch := minf(half.x, half.y * 0.6)
	var b := 0.15
	var side := half.y - arch
	var ys := [-half.y - drop, side + 0.05]
	for a in [0.42, 0.72, 0.98, 1.24, PI * 0.5]:
		ys.append(side + sin(a) * (arch + b))
	for i in range(ys.size() - 1):
		var y0: float = ys[i]
		var y1: float = ys[i + 1]
		var wide := half.x + b
		if i > 0:
			wide *= sqrt(maxf(0.0, 1.0 - pow(((y0 + y1) * 0.5 - side) / (arch + b), 2.0)))
		cols.append(phys.add_box(at * Vector3(0, (y0 + y1) * 0.5, -0.04), Vector3(wide, (y1 - y0) * 0.5, 0.05), at.basis, "wood", 0.01))
	# (the frame stands out a little from the glass)
	for s in [-1.0, 1.0]:
		cols.append(phys.add_box(at * Vector3(s * (half.x + 0.065), (side - half.y - b) * 0.5, 0.025), Vector3(0.085, (side + half.y + b) * 0.5, 0.035), at.basis, "wood", 0.01))
	for q in [[-0.16, 0.10], [0.02, 0.14], [0.19, 0.085]]:
		var r: float = q[1]
		var y := half.y + b - 0.02
		cols.append(phys.add_capsule(at * Vector3(q[0], y - 0.05, 0), at * Vector3(q[0], y + r, 0), r * 0.27, "cap"))
		cols.append(phys.add_ellipsoid(at * Vector3(q[0], y + r, 0), Vector3(r, r * 0.8, r), "cap", 1.0))
	return cols


## The SERVERS board's: a wooden house front with a violet cap as its roof and
## a glowing aerial. (From the board's own spot.)
static func servers(board: Node3D) -> void:
	var st := GiftLooks._st()
	var w := ServerBoard.W
	var h := ServerBoard.H
	var y := ServerBoard.FACE_Y
	plate(st, w + 0.30, h + 0.30, 0.07, Vector3(0, y, -0.075), 0.15, DARK)
	plate(st, w + 0.20, h + 0.20, 0.05, Vector3(0, y, -0.055), 0.11, WOOD)
	for s in [-1.0, 1.0]:
		var leg := CylinderMesh.new()
		leg.top_radius = 0.085
		leg.bottom_radius = 0.13
		leg.height = y - h * 0.5
		leg.radial_segments = 11
		GiftLooks.add(st, leg, GiftLooks.at(Vector3(s * w * 0.36, leg.height * 0.5, -0.06)), STEM)
		shroom(st, s * (w * 0.5 + 0.28), 0.12, 0.42 if s > 0 else 0.3, 0.17 if s > 0 else 0.13, Color("#74c0fc") if s > 0 else Color("#ffd43b"), 0.04, 4)
	# the roof: a wide flat cap
	var top := y + h * 0.5 + 0.13
	GiftLooks.add(st, dome(1.0, 1.0, 28), Transform3D(Basis.from_scale(Vector3(w * 0.5 + 0.26, 0.42, 0.34)), Vector3(0, top, -0.02)), VIOLET)
	GiftLooks.add(st, GiftLooks.can(1.0, 0.03, 28, 1.0), Transform3D(Basis.from_scale(Vector3(w * 0.5 + 0.255, 1.0, 0.335)), Vector3(0, top - 0.01, -0.02)), Color("#f0cfae"))
	for q in [[-0.72, 0.20, 0.11], [-0.33, 0.33, 0.15], [0.12, 0.27, 0.11], [0.5, 0.31, 0.14], [0.84, 0.14, 0.10]]:
		var px: float = q[0]
		var hw := w * 0.5 + 0.26
		var yy: float = q[1]
		var zz := 0.34 * sqrt(maxf(0.0, 1.0 - pow(px / hw, 2.0) - pow(yy / 0.42, 2.0)))
		var n := Vector3(px / (hw * hw), yy / (0.42 * 0.42), zz / (0.34 * 0.34)).normalized()
		GiftLooks.add(st, GiftLooks.ball(1.0, 9), Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis.from_scale(Vector3(q[2], 0.022, q[2])), Vector3(px, top + yy, zz - 0.02)), SPOT)
	# the aerial, and rings going out from it
	GiftLooks.add(st, GiftLooks.can(0.014, 0.34, 6), GiftLooks.at(Vector3(0.62, top + 0.42, -0.02)), DARK)
	_put(board, st, _mat())
	var gl := GiftLooks._st()
	GiftLooks.add(gl, GiftLooks.ball(0.05, 10), GiftLooks.at(Vector3(0.62, top + 0.62, -0.02)), Color("#7bdff2"))
	for i in range(3):
		for s in [-1.0, 1.0]:
			var r := 0.11 + i * 0.065
			for k in range(6):
				var a0: float = s * (0.95 - 0.12 * i) * (k / 5.0 - 0.5) + (0.0 if s > 0 else PI)
				GiftLooks.add(gl, GiftLooks.ball(0.011, 5), GiftLooks.at(Vector3(0.62 + cos(a0) * r, top + 0.62 + sin(a0) * r, -0.02)), Color("#7bdff2"))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	_put(board, gl, m)


# ------------------------------------------------------------- the rules

## (build 91) The RULES board, on the wall between the scoreboard and the door.
const RULES := ["No racism", "No swearing", "No toxicity", "No cheating", "No harassment"]
const RULES_END := "Break a rule and you can get banned"
const RULES_W := 1.06
## (build 113: longer at the bottom, for the Discord button)
const RULES_H := 1.4
const RULES_Y := 1.17
const RULES_BUTTON := Vector3(0, 0.6, -0.013)
const PAPER := Color("#fff4d8")
const INK := Color("#4a2a17")
const RULES_CAP := Color("#4dabf7")


static func rules(parent: Node3D, fonts: Dictionary) -> void:
	var st := GiftLooks._st()
	var w := RULES_W
	var h := RULES_H
	var y := RULES_Y
	plate(st, w + 0.26, h + 0.26, 0.07, Vector3(0, y, -0.075), 0.13, DARK)
	plate(st, w + 0.17, h + 0.17, 0.05, Vector3(0, y, -0.055), 0.1, WOOD)
	# the paper, with a turned-up corner, and four little mushrooms holding it
	plate(st, w + 0.012, h + 0.012, 0.012, Vector3(0, y, -0.026), 0.035, PAPER.darkened(0.18))
	plate(st, w, h, 0.014, Vector3(0, y, -0.02), 0.03, PAPER)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := Vector3(sx * (w * 0.5 - 0.05), y + sy * (h * 0.5 - 0.05), -0.012)
			GiftLooks.add(st, GiftLooks.can(0.012, 0.03, 8), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(0, 0, 0.012)), STEM)
			GiftLooks.add(st, dome(0.036, 0.03, 12), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(0, 0, 0.022)), RED)
			GiftLooks.add(st, GiftLooks.ball(0.009, 6), GiftLooks.at(p + Vector3(0.01, 0.008, 0.049)), SPOT)
	# its feet, and mushrooms beside them
	for s in [-1.0, 1.0]:
		var leg := CylinderMesh.new()
		leg.top_radius = 0.075
		leg.bottom_radius = 0.115
		leg.height = y - h * 0.5
		leg.radial_segments = 11
		GiftLooks.add(st, leg, GiftLooks.at(Vector3(s * w * 0.34, leg.height * 0.5, -0.06)), STEM)
	shroom(st, w * 0.5 + 0.2, 0.1, 0.3, 0.13, Color("#8ce99a"), 0.036, 4)
	# the roof: a blue cap with spots
	var top := y + h * 0.5 + 0.11
	var hw := w * 0.5 + 0.21
	GiftLooks.add(st, dome(1.0, 1.0, 26), Transform3D(Basis.from_scale(Vector3(hw, 0.34, 0.3)), Vector3(0, top, -0.02)), RULES_CAP)
	GiftLooks.add(st, GiftLooks.can(1.0, 0.03, 26, 1.0), Transform3D(Basis.from_scale(Vector3(hw - 0.005, 1.0, 0.295)), Vector3(0, top - 0.01, -0.02)), Color("#f0cfae"))
	for q in [[-0.52, 0.15, 0.085], [-0.2, 0.25, 0.11], [0.13, 0.2, 0.08], [0.42, 0.22, 0.1]]:
		var px: float = q[0]
		var yy: float = q[1]
		var zz := 0.3 * sqrt(maxf(0.0, 1.0 - pow(px / hw, 2.0) - pow(yy / 0.34, 2.0)))
		var n := Vector3(px / (hw * hw), yy / (0.34 * 0.34), zz / (0.3 * 0.3)).normalized()
		GiftLooks.add(st, GiftLooks.ball(1.0, 9), Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis.from_scale(Vector3(q[2], 0.02, q[2])), Vector3(px, top + yy, zz - 0.02)), SPOT)
	# a round red number in front of every rule
	var y0 := y + h * 0.5 - 0.37
	var step := 0.142
	for i in range(RULES.size()):
		GiftLooks.add(st, GiftLooks.can(0.05, 0.012, 20), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-w * 0.5 + 0.13, y0 - i * step, -0.009)), RED)
	GiftLooks.add(st, _bar(w * 0.8, 0.007), Transform3D(Basis(), Vector3(0, y - h * 0.5 + 0.365, -0.012)), Color("#d9b98a"))
	_put(parent, st, _mat())
	letters(parent, fonts["bold"], [["RULES", Color("#ff6b4a")]], 0.56, Vector3(0, y + h * 0.5 - 0.155, 0.005))
	for i in range(RULES.size()):
		_ink(parent, fonts["bold"], str(i + 1), 0.00095, Vector3(-w * 0.5 + 0.13, y0 - i * step, 0.0), Color.WHITE)
		var l := _ink(parent, fonts["bold"], RULES[i], 0.00132, Vector3(-w * 0.5 + 0.22, y0 - i * step, -0.008), INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ink(parent, fonts["semibold"], RULES_END, 0.00084, Vector3(0, y - h * 0.5 + 0.295, -0.008), INK.lightened(0.12))


static func _bar(w: float, h: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(w, h, 0.004)
	return b


static func _ink(parent: Node3D, font: Font, text: String, px: float, at: Vector3, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 64
	l.pixel_size = px
	l.modulate = c
	l.outline_size = 0
	l.double_sided = false
	l.position = at
	parent.add_child(l)
	return l


## What of it is solid.
static func rules_solid(phys: Phys, at: Transform3D) -> PackedInt32Array:
	var cols := PackedInt32Array()
	cols.append(phys.add_box(at * Vector3(0, RULES_Y, -0.06), Vector3(RULES_W * 0.5 + 0.13, RULES_H * 0.5 + 0.13, 0.05), at.basis, "wood"))
	var foot := RULES_Y - RULES_H * 0.5
	for s in [-1.0, 1.0]:
		cols.append(phys.add_capsule(at * Vector3(s * RULES_W * 0.34, 0.06, -0.06), at * Vector3(s * RULES_W * 0.34, foot, -0.06), 0.093, "cap"))
	_shroom_solid(phys, cols, at, Vector3(RULES_W * 0.5 + 0.2, 0.3, 0.1), 0.13, 0.036)
	var top := RULES_Y + RULES_H * 0.5 + 0.11
	cols.append(phys.add_ellipsoid(at * Vector3(0, top - 0.02, -0.02), Vector3(RULES_W * 0.5 + 0.215, 0.36, 0.305), "cap", 1.0, at.basis))
	return cols


## The mirror's glass: the shape of the arch.
static func arch_glass(half: Vector2) -> ArrayMesh:
	var arch := minf(half.x, half.y * 0.6)
	var pts := PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y)])
	for i in range(25):
		var a := PI * i / 24.0
		pts.append(Vector2(cos(a) * half.x, half.y - arch + sin(a) * arch))
	var idx := Geometry2D.triangulate_polygon(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, idx.size(), 3):
		var t := [pts[idx[i]], pts[idx[i + 1]], pts[idx[i + 2]]]
		if ((t[1] as Vector2) - (t[0] as Vector2)).cross((t[2] as Vector2) - (t[0] as Vector2)) > 0.0:
			t = [t[0], t[2], t[1]]
		for p: Vector2 in t:
			st.set_uv(Vector2(p.x / (half.x * 2.0) + 0.5, 0.5 - p.y / (half.y * 2.0)))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(p.x, p.y, 0.0))
	return st.commit()


## The mirror's: an arch of round wood with leaves and little mushrooms.
## (From the glass's middle; half: half its size.)
static func mirror(parent: Node3D, half: Vector2) -> void:
	var st := GiftLooks._st()
	# the front: a plate with an arch cut out, in strips from the arch to its edge
	var inner := []
	var outer := []
	var arch := minf(half.x, half.y * 0.6)
	var b := 0.15
	inner.append(Vector2(half.x - 0.02, -half.y + 0.02))
	outer.append(Vector2(half.x + b, -half.y - b))
	for i in range(17):
		var a := PI * i / 16.0
		inner.append(Vector2(cos(a) * (half.x - 0.02), half.y - arch - 0.0 + sin(a) * (arch - 0.02)))
		outer.append(Vector2(cos(a) * (half.x + b), half.y - arch + sin(a) * (arch + b)))
	inner.append(Vector2(-half.x + 0.02, -half.y + 0.02))
	outer.append(Vector2(-half.x - b, -half.y - b))
	var n := inner.size()
	for i in range(n):
		var j := (i + 1) % n
		var col := WOOD if i % 2 == 0 else WOOD.lightened(0.05)
		_strip(st, inner[i], outer[i], outer[j], inner[j], 0.055, col)
	# a round rail along the arch
	for i in range(n - 1):
		var p: Vector2 = (inner[i] as Vector2).lerp(outer[i], 0.12)
		var q: Vector2 = (inner[i + 1] as Vector2).lerp(outer[i + 1], 0.12)
		var d := Vector3(q.x - p.x, q.y - p.y, 0)
		GiftLooks.add(st, GiftLooks.can(0.028, d.length() + 0.02, 7), Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), Vector3((p.x + q.x) * 0.5, (p.y + q.y) * 0.5, 0.06)), LIGHT)
	# leaves climbing up both sides, mushrooms at the foot and on top
	for s in [-1.0, 1.0]:
		for i in range(9):
			var t := i / 8.0
			var p := Vector3(s * (half.x + 0.085 + 0.03 * sin(i * 2.1)), lerpf(-half.y, half.y - arch * 0.6, t), 0.075)
			var bs: Basis = Basis.from_euler(Vector3(0.25, 0.0, s * (0.9 if i % 2 == 0 else -0.7))) * Basis.from_scale(Vector3(0.038, 0.085, 0.016))
			GiftLooks.add(st, GiftLooks.ball(1.0, 7), Transform3D(bs, p), GREEN if i % 2 == 0 else GREEN.darkened(0.2))
	for q in [[-0.16, 0.10, RED], [0.02, 0.14, VIOLET], [0.19, 0.085, Color("#ffb347")]]:
		var r: float = q[1]
		var y := half.y + b - 0.02
		GiftLooks.add(st, GiftLooks.can(r * 0.28, r * 1.1, 8, r * 0.24), GiftLooks.at(Vector3(q[0], y + r * 0.5, 0.0)), STEM)
		GiftLooks.add(st, dome(r, r * 0.8, 14), GiftLooks.at(Vector3(q[0], y + r, 0.0)), q[2])
		for k in range(4):
			var a := k * 1.7 + 0.6
			GiftLooks.add(st, GiftLooks.ball(r * 0.17, 6), GiftLooks.at(Vector3(float(q[0]) + cos(a) * r * 0.62, y + r + r * 0.55, sin(a) * r * 0.62)), SPOT)
	_put(parent, st, _mat())


static func _strip(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2, z: float, col: Color) -> void:
	for q in [[a, b, c, d, z, 1.0]]:
		for t in [[a, c, b], [a, d, c]]:
			var ccw: bool = ((t[1] as Vector2) - (t[0] as Vector2)).cross((t[2] as Vector2) - (t[0] as Vector2)) > 0.0
			var tt: Array = [t[0], t[2], t[1]] if ccw else t
			for p: Vector2 in tt:
				st.set_uv(Vector2.ZERO)
				st.set_color(col)
				st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3(p.x, p.y, z))
	# the outer side, and the inner one down to the glass
	for e in [[b, c, 1.0], [a, d, -1.0]]:
		var p: Vector2 = e[0]
		var r: Vector2 = e[1]
		var nn := Vector2(r.y - p.y, p.x - r.x).normalized()
		var mid := (p + r) * 0.5
		var outw := mid - (a + b + c + d) * 0.25
		if nn.dot(outw) < 0.0:
			nn = -nn
		var v := [Vector3(p.x, p.y, z), Vector3(r.x, r.y, z), Vector3(r.x, r.y, -0.05 if float(e[2]) > 0.0 else 0.0), Vector3(p.x, p.y, -0.05 if float(e[2]) > 0.0 else 0.0)]
		var fn := ((v[1] as Vector3) - (v[0] as Vector3)).cross((v[2] as Vector3) - (v[0] as Vector3))
		var order := [0, 1, 2, 0, 2, 3] if fn.dot(Vector3(nn.x, nn.y, 0)) < 0.0 else [0, 2, 1, 0, 3, 2]
		for k in order:
			st.set_uv(Vector2.ZERO)
			st.set_color(col.darkened(0.25))
			st.set_normal(Vector3(nn.x, nn.y, 0))
			st.add_vertex(v[k])
