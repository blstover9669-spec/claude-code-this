class_name FuzzModel
extends RefCounted
## V2.0's fuzz (players, your mirror self, the shrmonks), built here in code
## instead of the old web models. Same size as before, so hats, badges and
## tags still fit:
##   body   a fluffy ball: bumpy fur all round, smooth where the face is,
##          a lighter belly; tinted by each fuzz's color (and soft at the edges)
##   eyes   big round eyes: whites, dark pupils, a shine in each (they blink)
##   mouth  an open smile with a tongue (it opens wider while they talk)
##   hands  round paws with three chubby fingers (no thumb; left and right)
##   arms   two parts and an elbow that bends down and out
## The body faces +Z (that's where the eyes are), and +Y is up.

const R := 0.35
## the eyes' node sits here in the body (they squash from here to blink)
const EYES_AT := Vector3(0, 0.08, 0)
## the mouth's node sits here in the body (it stretches from here to talk)
const MOUTH_AT := Vector3(0, -0.075, 0.338)
## shoulder to hand when the arm is straight (closer than this, the elbow bends)
const ARM_REACH := 0.78
## arm thickness (the old arm mesh is ~0.049 round): upper arm, forearm
const UPPER := 1.0
const FORE := 0.84
## the elbow ball, as a scale of the joint mesh (radius 0.05)
const ELBOW := 0.92


# ================================================================== meshes

## Everything at once, under the names the game already loads them by (and
## a few new ones). Level puts these over the old web models.
static func meshes() -> Dictionary:
	return {"bot_body": body(), "bot_eyes": eyes(), "fuzz_mouth": mouth(),
		"player_mitt_r": hand(false), "player_mitt_l": hand(true), "player_thumb": thumb(),
		"player_arm": limb(), "fuzz_joint": joint(), "bot_hand": bot_hand(), "bot_arm": limb()}


## The fluffy ball (build 116: rounder or simpler, for a whole crowd of them).
static func body(round := 3) -> ArrayMesh:
	var ico := _icosphere(round)
	var verts: Array = ico[0]
	var faces: Array = ico[1]
	var pos := []
	var col := []
	for d in verts:
		var dir: Vector3 = d
		var n := _noise(dir * 4.6) * 0.5 + _noise(dir * 11.0 + Vector3(3.1, 1.7, 5.3)) * 0.5
		# smooth where the face is (eyes and mouth sit on it)
		var face := _smooth(0.62, 0.9, dir.z) * _smooth(-0.55, -0.2, dir.y) * _smooth(0.65, 0.35, dir.y)
		var amp := 0.06 * (1.0 - face * 0.92)
		var r := R + (n - 0.32) * amp
		var p := dir * r
		pos.append(p)
		# fur: darker in the dips, lighter on the tufts; a lighter belly
		var shade := 0.88 + (n - 0.5) * 0.18
		var belly := _smooth(0.15, 0.75, dir.z) * _smooth(0.25, -0.55, dir.y)
		shade = lerpf(shade, 1.0, belly * 0.9)
		col.append(Color(shade, shade, shade))
	# smooth normals: each vertex gets the average of its faces
	var nrm := []
	nrm.resize(pos.size())
	for i in range(pos.size()):
		nrm[i] = Vector3.ZERO
	for f in faces:
		var a: Vector3 = pos[f[0]]
		var b: Vector3 = pos[f[1]]
		var c: Vector3 = pos[f[2]]
		var fn := (b - a).cross(c - a)
		if fn.dot(a + b + c) < 0.0:
			fn = -fn
		for k in range(3):
			nrm[f[k]] += fn
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		_tri(st, [pos[f[0]], pos[f[1]], pos[f[2]]], [nrm[f[0]].normalized(), nrm[f[1]].normalized(), nrm[f[2]].normalized()],
			[col[f[0]], col[f[1]], col[f[2]]], Vector3.ZERO)
	return st.commit()


## Big round eyes, centered on the eyes' node (EYES_AT).
static func eyes() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(1, 1, 1)
	var dark := Color("#120a1c")
	for sg: float in [-1.0, 1.0]:
		var x := 0.122 * sg
		# (each eye follows the ball's curve a little: turned out to its side)
		_ellipsoid(st, Vector3(x, 0.0, 0.302), Vector3(0.082, 0.098, 0.05), 14, 10, white)
		_ellipsoid(st, Vector3(x * 0.93, -0.008, 0.344), Vector3(0.05, 0.062, 0.022), 12, 8, dark)
		_ellipsoid(st, Vector3(x * 0.93 + 0.019, 0.024, 0.364), Vector3(0.017, 0.019, 0.008), 8, 6, white)
	return st.commit()


## An open smile with a tongue, centered on the mouth's node (MOUTH_AT).
static func mouth() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("#2a0b16")
	var tongue := Color("#ff6f91")
	_half_disc(st, 0.062, 0.046, 0.003, dark, 14)
	_half_disc(st, 0.034, 0.02, 0.006, tongue, 10, -0.024)
	return st.commit()


## A round paw: the palm and three chubby fingers (no thumb: three in all).
## Right hand: the palm faces -X, the fingers run from the back (+Z) to the
## front (-Z); the left is a mirror.
static func hand(left: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1)
	var sx := -1.0 if left else 1.0
	_ellipsoid(st, Vector3(0.006 * sx, 0.01, 0.0), Vector3(0.052, 0.048, 0.062), 14, 10, w)
	# three fingers, clear and chubby (the middle one longest), out of the
	# bottom of the paw, fanned a little and curling toward the palm
	for i in range(3):
		var z := -0.042 + i * 0.042
		var tip := 0.078 - absf(i - 1) * 0.012
		_capsule(st, Vector3(0.004 * sx, -0.016, z), Vector3(-0.03 * sx, -0.016 - tip, z * 1.25), 0.022, w)
	return st.commit()


static func thumb() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ellipsoid(st, Vector3(0, 0, -0.006), Vector3(0.021, 0.021, 0.032), 10, 8, Color(1, 1, 1))
	return st.commit()


## A shrmonk's paw (bigger, and its fingers point the way it faces: +Z). Three
## fingers like yours (build 90: no thumb, that made it four).
static func bot_hand() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1)
	_ellipsoid(st, Vector3(0, 0.004, -0.008), Vector3(0.088, 0.074, 0.084), 14, 10, w)
	for i in range(3):
		var x := -0.052 + i * 0.052
		_capsule(st, Vector3(x, -0.02, 0.04), Vector3(x * 1.08, -0.05, 0.094), 0.026, w)
	return st.commit()


## One arm part: a round tube from y=0 to y=1 (stretched to length), ~0.049 round.
static func limb() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(1, 1, 1)
	var seg := 10
	for i in range(seg):
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var n0 := Vector3(cos(a0), 0, sin(a0))
		var n1 := Vector3(cos(a1), 0, sin(a1))
		var p00 := n0 * 0.049
		var p01 := n1 * 0.049
		var p10 := n0 * 0.049 + Vector3(0, 1, 0)
		var p11 := n1 * 0.049 + Vector3(0, 1, 0)
		_tri(st, [p00, p10, p11], [n0, n0, n1], [w, w, w], Vector3(0, 0.5, 0), n0 + n1)
		_tri(st, [p00, p11, p01], [n0, n1, n1], [w, w, w], Vector3(0, 0.5, 0), n0 + n1)
	return st.commit()


## The elbow: a ball (radius 0.05).
static func joint() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ellipsoid(st, Vector3.ZERO, Vector3(0.05, 0.05, 0.05), 10, 8, Color(1, 1, 1))
	return st.commit()


# =================================================================== arms

## Where the elbow goes: halfway along, pushed out toward hint (down and out)
## as far as the arm needs to bend (straight once the hand is ARM_REACH away).
static func elbow(s: Vector3, h: Vector3, hint: Vector3, reach := ARM_REACH) -> Vector3:
	var d := h - s
	var l := d.length()
	var mid := s + d * 0.5
	if l < 1e-4:
		return mid
	var half := reach * 0.5
	var lift := sqrt(maxf(0.0, half * half - l * l * 0.25))
	var n := d / l
	var b := hint - n * hint.dot(n)
	if b.length() < 1e-4:
		b = Vector3.DOWN - n * Vector3.DOWN.dot(n)
		if b.length() < 1e-4:
			return mid
	return mid + b.normalized() * lift


## A tube from a to b (the arm mesh is y=0..1), this thick.
static func tube(a: Vector3, b: Vector3, thick: float, trim := 0.0) -> Transform3D:
	var d := b - a
	var l := d.length()
	if l < 1e-4:
		return Transform3D(Basis.from_scale(Vector3(thick, 0.01, thick)), a)
	return Transform3D(Basis(Quaternion(Vector3.UP, d / l)) * Basis.from_scale(Vector3(thick, maxf(0.01, l - trim), thick)), a)


## The forearm and the elbow ball, riding along with an arm (top level: they
## place themselves, but hide and show with it).
static func add_elbow(arm: MeshInstance3D, meshes: Dictionary, mat: Material, layers := 1) -> void:
	var fore := MeshInstance3D.new()
	fore.name = "Forearm"
	fore.mesh = meshes["player_arm"]
	fore.material_override = mat
	fore.top_level = true
	fore.layers = layers
	arm.add_child(fore)
	var ball := MeshInstance3D.new()
	ball.name = "Elbow"
	ball.mesh = meshes.get("fuzz_joint", meshes["player_thumb"])
	ball.material_override = mat
	ball.top_level = true
	ball.layers = layers
	arm.add_child(ball)


## Puts a whole arm (upper part, elbow, forearm) between the shoulder and the
## hand. Old-style arms (no elbow children) just stretch straight.
static func place_arm(arm: MeshInstance3D, s: Vector3, h: Vector3, hint: Vector3, scale := 1.0, trim := 0.04) -> void:
	var fore := arm.get_node_or_null("Forearm") as MeshInstance3D
	if fore == null:
		arm.global_transform = tube(s, h, scale, trim)
		return
	var e := elbow(s, h, hint, ARM_REACH * scale)
	arm.global_transform = tube(s, e, UPPER * scale)
	fore.global_transform = tube(e, h, FORE * scale, trim)
	var ball := arm.get_node("Elbow") as MeshInstance3D
	ball.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * ELBOW * scale), e)


# ================================================================= helpers

## One triangle, its front facing away from center (or along out, if given).
static func _tri(st: SurfaceTool, p: Array, n: Array, c: Array, center: Vector3, out := Vector3.ZERO) -> void:
	var a: Vector3 = p[0]
	var b: Vector3 = p[1]
	var cc: Vector3 = p[2]
	var want := out if out != Vector3.ZERO else (a + b + cc) / 3.0 - center
	# (Godot's front: the side where the corners go clockwise)
	var order := [0, 1, 2]
	if (b - a).cross(cc - a).dot(want) > 0.0:
		order = [0, 2, 1]
	for k in order:
		st.set_color(c[k])
		st.set_normal(n[k])
		st.add_vertex(p[k])


static func _ellipsoid(st: SurfaceTool, c: Vector3, r: Vector3, segs: int, rings: int, col: Color) -> void:
	var pts := []
	for j in range(rings + 1):
		var v := PI * j / rings
		var row := []
		for i in range(segs + 1):
			var u := TAU * i / segs
			var unit := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			row.append([c + unit * r, (unit / r).normalized()])
		pts.append(row)
	for j in range(rings):
		for i in range(segs):
			var q00: Array = pts[j][i]
			var q01: Array = pts[j][i + 1]
			var q10: Array = pts[j + 1][i]
			var q11: Array = pts[j + 1][i + 1]
			# (at the very bottom and the very top one of the two is only a line.
			# Build 90: they were the wrong way round, so both ends had a hole)
			if j < rings - 1:
				_tri(st, [q00[0], q10[0], q11[0]], [q00[1], q10[1], q11[1]], [col, col, col], c)
			if j > 0:
				_tri(st, [q00[0], q11[0], q01[0]], [q00[1], q11[1], q01[1]], [col, col, col], c)


## A sausage from a to b, this round.
static func _capsule(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := b - a
	var l := d.length()
	var basis := Basis(Quaternion(Vector3.UP, d / l))
	var segs := 8
	var rings := 8
	var pts := []
	for j in range(rings + 1):
		var v := PI * j / rings
		var row := []
		for i in range(segs + 1):
			var u := TAU * i / segs
			var unit := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			var lp := unit * r + Vector3(0, l if unit.y > 0.0 or (unit.y == 0.0 and j < rings / 2) else 0.0, 0)
			row.append([a + basis * lp, basis * unit])
		pts.append(row)
	var mid := (a + b) * 0.5
	for j in range(rings):
		for i in range(segs):
			var q00: Array = pts[j][i]
			var q01: Array = pts[j][i + 1]
			var q10: Array = pts[j + 1][i]
			var q11: Array = pts[j + 1][i + 1]
			_tri(st, [q00[0], q10[0], q11[0]], [q00[1], q10[1], q11[1]], [col, col, col], mid)
			_tri(st, [q00[0], q11[0], q01[0]], [q00[1], q11[1], q01[1]], [col, col, col], mid)


## A "D": flat on top, round below, lying on the ball (in the mouth's node
## space), facing +Z.
static func _half_disc(st: SurfaceTool, w: float, h: float, lift: float, col: Color, segs: int, top := 0.0) -> void:
	var base := MOUTH_AT.normalized()
	var at := func(x: float, y: float) -> Vector3:
		var p := (MOUTH_AT + Vector3(x, y, 0)).normalized() * (R + lift)
		return p - MOUTH_AT
	var c: Vector3 = at.call(0.0, top - h * 0.35)
	for i in range(segs):
		var a0 := PI + PI * i / segs
		var a1 := PI + PI * (i + 1) / segs
		var p0: Vector3 = at.call(cos(a0) * w, top + sin(a0) * h)
		var p1: Vector3 = at.call(cos(a1) * w, top + sin(a1) * h)
		_tri(st, [c, p0, p1], [base, base, base], [col, col, col], Vector3.ZERO, base)
	# the flat top edge, a little rounded
	var l: Vector3 = at.call(-w, top)
	var rr: Vector3 = at.call(w, top)
	var up: Vector3 = at.call(0.0, top + h * 0.12)
	_tri(st, [l, up, rr], [base, base, base], [col, col, col], Vector3.ZERO, base)
	_tri(st, [l, rr, c], [base, base, base], [col, col, col], Vector3.ZERO, base)


static func _icosphere(sub: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in range(verts.size()):
		verts[i] = (verts[i] as Vector3).normalized()
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2],
		[10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11],
		[6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for _s in range(sub):
		var cache := {}
		var nf := []
		var mid := func(a: int, b: int) -> int:
			var key := Vector2i(mini(a, b), maxi(a, b))
			if cache.has(key):
				return cache[key]
			verts.append(((verts[a] as Vector3) + (verts[b] as Vector3)).normalized())
			cache[key] = verts.size() - 1
			return verts.size() - 1
		for f in faces:
			var ab: int = mid.call(f[0], f[1])
			var bc: int = mid.call(f[1], f[2])
			var ca: int = mid.call(f[2], f[0])
			nf.append([f[0], ab, ca])
			nf.append([f[1], bc, ab])
			nf.append([f[2], ca, bc])
			nf.append([ab, bc, ca])
		faces = nf
	return [verts, faces]


static func _smooth(e0: float, e1: float, x: float) -> float:
	return smoothstep(e0, e1, x) if e0 < e1 else 1.0 - smoothstep(e1, e0, x)


## Smooth noise in 0..1 (the same every time: the fur looks the same on everyone).
static func _noise(p: Vector3) -> float:
	var i := Vector3i(floori(p.x), floori(p.y), floori(p.z))
	var f := p - Vector3(i)
	var u := f * f * (Vector3(3, 3, 3) - f * 2.0)
	var n000 := _hash(i)
	var n100 := _hash(i + Vector3i(1, 0, 0))
	var n010 := _hash(i + Vector3i(0, 1, 0))
	var n110 := _hash(i + Vector3i(1, 1, 0))
	var n001 := _hash(i + Vector3i(0, 0, 1))
	var n101 := _hash(i + Vector3i(1, 0, 1))
	var n011 := _hash(i + Vector3i(0, 1, 1))
	var n111 := _hash(i + Vector3i(1, 1, 1))
	var x00 := lerpf(n000, n100, u.x)
	var x10 := lerpf(n010, n110, u.x)
	var x01 := lerpf(n001, n101, u.x)
	var x11 := lerpf(n011, n111, u.x)
	return lerpf(lerpf(x00, x10, u.y), lerpf(x01, x11, u.y), u.z)


static func _hash(i: Vector3i) -> float:
	var h := (i.x * 73856093) ^ (i.y * 19349663) ^ (i.z * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0
