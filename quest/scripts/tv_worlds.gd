class_name TVWorlds
extends RefCounted
## (build 101) The two games on the vents' TV, played with the 64 CONTROLLER,
## each with characters of its own, made of simple shapes like the games from
## back then:
##   TURBO KART     a race over three laps: a ninja (player 1), a robot (player
##                  2), a knight, an astronaut and a racer. Steer; nitro gives
##                  you turbos, bombs spin you round, arrows on the road push you.
##   SPACE BLASTER  left and right, and shoot: rocks, saucers, darts, and every
##                  now and then a boss. Three hearts.
## Both only need left, right and one button, so they work without the stick.
##
## The track and what comes at you are made from a number (the seed), so
## they're the same on everyone's screen. Everybody's own game moves their own
## player; the rest is told (TVGames).

const COLORS := [Color("#ff4b3e"), Color("#3f9bff")]
const NAMES := ["RED", "BLUE"]


## A player as a game starts.
static func fresh(i: int, two: bool) -> Dictionary:
	return {"x": (-1.7 if i == 0 else 1.7) if two else 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "score": 0, "hearts": 0, "alive": true, "stun": 0.0,
		"big": false, "got": [], "sink": 0.0, "yaw": 0.0, "turbo": 0.0, "hold": false, "cool": 0.0, "triple": 0.0, "took": {}, "lap": 0,
		"place": 1, "done": false, "bump": 0.0, "shake": 0.0}


## (self-test and pictures) A robot that plays with just left and right and the
## button: [stick, press it?]. (It keeps it held.)
static func robot(w: World, p: Dictionary, gt: float) -> Array:
	p["hold"] = true
	return w.play(p, gt)


# ===================================================================== models

static func _mat(emit := 0.0) -> StandardMaterial3D:
	var m := Level.lambert(Color.WHITE, true)
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = Color(emit, emit, emit)
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return m


static func _bright() -> StandardMaterial3D:
	var m := Level.unshaded(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	return m


static func _put(st: SurfaceTool, tr: Transform3D, prim: PrimitiveMesh, c: Vector3, color: Color, b := Basis.IDENTITY) -> void:
	GiftLooks.add(st, prim, tr * Transform3D(b, c), color)


static func _egg(st: SurfaceTool, tr: Transform3D, c: Vector3, r: Vector3, color: Color, segs := 12, b := Basis.IDENTITY) -> void:
	_put(st, tr, GiftLooks.ball(1.0, segs), c, color, b * Basis.from_scale(r))


## A round bar from a to b.
static func _rod(st: SurfaceTool, tr: Transform3D, a: Vector3, b: Vector3, r: float, color: Color) -> void:
	var d := b - a
	_put(st, tr, GiftLooks.can(r, d.length(), 8), (a + b) * 0.5, color, Basis(Quaternion(Vector3.UP, d.normalized())))


## Somebody in a suit, hands on the wheel (no head yet).
static func _suit(st: SurfaceTool, tr: Transform3D, main: Color, second: Color, gloves: Color, boxy := false) -> void:
	if boxy:
		_put(st, tr, GiftLooks.box(Vector3(0.44, 0.44, 0.32)), Vector3(0, 0.32, 0.04), main)
		_put(st, tr, GiftLooks.box(Vector3(0.36, 0.10, 0.36)), Vector3(0, 0.13, 0.04), second)
	else:
		_egg(st, tr, Vector3(0, 0.30, 0.04), Vector3(0.235, 0.31, 0.185), main, 12)
		_put(st, tr, GiftLooks.can(0.222, 0.075, 12), Vector3(0, 0.17, 0.04), second, Basis.from_scale(Vector3(1, 1, 0.82)))
	for s in [-1.0, 1.0]:
		var sh := Vector3(s * 0.25, 0.46, 0.02)
		var el := Vector3(s * 0.31, 0.30, -0.18)
		var ha := Vector3(s * 0.14, 0.36, -0.42)
		_egg(st, tr, sh, Vector3.ONE * 0.105, second, 9)
		_rod(st, tr, sh, el, 0.068, main)
		_rod(st, tr, el, ha, 0.062, main)
		_egg(st, tr, el, Vector3.ONE * 0.07, main, 8)
		_egg(st, tr, ha, Vector3.ONE * 0.082, gloves, 8)


## Who's driving: 0 a ninja, 1 a robot, 2 a knight, 3 an astronaut, 4 a racer.
## Sitting on tr, looking along -z.
static func driver(st: SurfaceTool, tr: Transform3D, who: int) -> void:
	match who:
		0:
			var black := Color("#20202b")
			var red := Color("#ff2e22")
			_suit(st, tr, black, red, red)
			_egg(st, tr, Vector3(0, 0.80, 0.0), Vector3(0.205, 0.225, 0.205), black, 14)
			_put(st, tr, GiftLooks.box(Vector3(0.27, 0.075, 0.08)), Vector3(0, 0.815, -0.165), Color("#f2c79b"))
			for s in [-1.0, 1.0]:
				_put(st, tr, GiftLooks.box(Vector3(0.085, 0.038, 0.02)), Vector3(s * 0.070, 0.815, -0.208), Color.WHITE, Basis(Vector3.BACK, s * 0.22))
				_put(st, tr, GiftLooks.box(Vector3(0.030, 0.038, 0.022)), Vector3(s * 0.062, 0.813, -0.210), Color("#0c0c12"))
			_put(st, tr, GiftLooks.can(0.212, 0.060, 14), Vector3(0, 0.895, 0), red)
			# the band's ends in the wind, and a sword on his back
			for s in [-1.0, 1.0]:
				_put(st, tr, GiftLooks.box(Vector3(0.075, 0.018, 0.46)), Vector3(s * 0.075, 0.90 + s * 0.035, 0.41), red, Basis.from_euler(Vector3(0.20 + s * 0.10, s * 0.20, 0)))
			_rod(st, tr, Vector3(-0.24, 0.12, 0.25), Vector3(0.17, 0.70, 0.25), 0.030, Color("#4a4d63"))
			_put(st, tr, GiftLooks.can(0.062, 0.025, 10), Vector3(0.17, 0.70, 0.25), Color("#ffd43b"), Basis(Vector3.BACK, -0.61))
			_rod(st, tr, Vector3(0.17, 0.70, 0.25), Vector3(0.28, 0.86, 0.25), 0.026, red)
		1:
			var blue := Color("#2f7bff")
			var steel := Color("#c3ccdc")
			_suit(st, tr, blue, steel, Color("#454d63"), true)
			_egg(st, tr, Vector3(0, 0.37, -0.125), Vector3(0.085, 0.085, 0.03), Color("#6dfcff"), 10)
			_rod(st, tr, Vector3(0, 0.52, 0.02), Vector3(0, 0.66, 0.02), 0.07, Color("#454d63"))
			_put(st, tr, GiftLooks.box(Vector3(0.42, 0.31, 0.34)), Vector3(0, 0.80, 0.0), steel)
			_put(st, tr, GiftLooks.box(Vector3(0.36, 0.05, 0.28)), Vector3(0, 0.975, 0.0), blue)
			_put(st, tr, GiftLooks.box(Vector3(0.35, 0.13, 0.03)), Vector3(0, 0.825, -0.17), Color("#11141f"))
			for s in [-1.0, 1.0]:
				_put(st, tr, GiftLooks.box(Vector3(0.095, 0.055, 0.02)), Vector3(s * 0.085, 0.830, -0.190), Color("#5dfbff"))
				_put(st, tr, GiftLooks.can(0.085, 0.055, 10), Vector3(s * 0.235, 0.80, 0.0), blue, Basis(Vector3.BACK, PI * 0.5))
			for k in range(4):
				_put(st, tr, GiftLooks.box(Vector3(0.045, 0.030, 0.02)), Vector3((k - 1.5) * 0.062, 0.700, -0.172), Color("#454d63"))
			_rod(st, tr, Vector3(0.12, 0.98, 0.05), Vector3(0.15, 1.17, 0.08), 0.013, Color("#454d63"))
			_egg(st, tr, Vector3(0.15, 1.19, 0.08), Vector3.ONE * 0.045, Color("#ffd43b"), 8)
			_put(st, tr, GiftLooks.box(Vector3(0.30, 0.30, 0.12)), Vector3(0, 0.34, 0.25), Color("#454d63"))
		2:
			var silver := Color("#cfd6e2")
			_suit(st, tr, silver, Color("#7c879e"), Color("#7c879e"))
			_put(st, tr, GiftLooks.can(0.205, 0.26, 14, 0.195), Vector3(0, 0.77, 0), silver)
			_put(st, tr, NewBoards.dome(0.197, 0.17, 14), Vector3(0, 0.90, 0), silver)
			_put(st, tr, GiftLooks.box(Vector3(0.30, 0.040, 0.06)), Vector3(0, 0.825, -0.185), Color("#10121a"))
			_put(st, tr, GiftLooks.box(Vector3(0.035, 0.22, 0.05)), Vector3(0, 0.76, -0.195), Color("#ffd43b"))
			for k in range(6):
				_egg(st, tr, Vector3(0, 1.09 - k * k * 0.012, -0.04 + k * 0.085), Vector3(0.035, 0.085, 0.065), Color("#ff3b3b"), 8)
			_put(st, tr, GiftLooks.box(Vector3(0.44, 0.52, 0.03)), Vector3(0, 0.30, 0.26), Color("#c21f2f"), Basis(Vector3.RIGHT, -0.18))
		3:
			var white := Color("#f4f6fb")
			_suit(st, tr, white, Color("#ff7a1a"), Color("#59617a"))
			_egg(st, tr, Vector3(0, 0.82, 0.0), Vector3(0.265, 0.265, 0.255), white, 16)
			_egg(st, tr, Vector3(0, 0.825, -0.100), Vector3(0.215, 0.180, 0.190), Color("#ffb21f"), 14)
			_egg(st, tr, Vector3(-0.075, 0.88, -0.245), Vector3(0.050, 0.030, 0.02), Color("#fff3c4"), 8)
			_put(st, tr, GiftLooks.can(0.20, 0.06, 14), Vector3(0, 0.59, 0.0), Color("#ff7a1a"))
			_put(st, tr, GiftLooks.box(Vector3(0.40, 0.44, 0.17)), Vector3(0, 0.36, 0.27), Color("#dfe4ee"))
			for s in [-1.0, 1.0]:
				_put(st, tr, GiftLooks.can(0.065, 0.34, 9), Vector3(s * 0.11, 0.38, 0.385), Color("#8c95ab"))
		_:
			var c := Color("#9b3df0")
			_suit(st, tr, c, Color.WHITE, Color("#17171f"))
			_egg(st, tr, Vector3(0, 0.80, 0.01), Vector3(0.225, 0.225, 0.245), c, 16)
			_egg(st, tr, Vector3(0, 0.825, -0.075), Vector3(0.195, 0.095, 0.185), Color("#12121c"), 12)
			_put(st, tr, GiftLooks.box(Vector3(0.11, 0.03, 0.01)), Vector3(-0.06, 0.855, -0.252), Color("#8fd0ff"), Basis(Vector3.BACK, 0.1))
			_put(st, tr, GiftLooks.box(Vector3(0.20, 0.07, 0.05)), Vector3(0, 0.665, -0.205), Color.WHITE)
			for k in range(6):
				var a := 0.35 + k * 0.42
				_put(st, tr, GiftLooks.box(Vector3(0.055, 0.02, 0.11)), Vector3(0, 0.80 + sin(a) * 0.226, 0.01 - cos(a) * 0.246), Color.WHITE, Basis(Vector3.RIGHT, PI * 0.5 - a))


## A kart with its driver, on the ground, looking along -z. ("front": the front
## wheels, "flame": what comes out of the back.)
static func kart(who: int) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	var c: Color = [Color("#e63329"), Color("#2b6fe0"), Color("#3d4459"), Color("#ff9f1c"), Color("#8f3be0")][who]
	var d := c.darkened(0.35)
	var st := GiftLooks._st()
	var o := Transform3D.IDENTITY
	_put(st, o, GiftLooks.box(Vector3(0.92, 0.20, 1.75)), Vector3(0, 0.30, 0), c)
	_put(st, o, GiftLooks.box(Vector3(0.62, 0.17, 0.62)), Vector3(0, 0.33, -1.05), c.lightened(0.12), Basis(Vector3.RIGHT, 0.12))
	_put(st, o, GiftLooks.box(Vector3(1.22, 0.07, 0.24)), Vector3(0, 0.20, -1.38), d)
	for s in [-1.0, 1.0]:
		_put(st, o, GiftLooks.box(Vector3(0.26, 0.24, 0.85)), Vector3(s * 0.54, 0.31, 0.02), d)
		_put(st, o, GiftLooks.can(0.30, 0.28, 14), Vector3(s * 0.64, 0.30, 0.72), Color("#1d1b26"), Basis(Vector3.BACK, PI * 0.5))
		_put(st, o, GiftLooks.can(0.15, 0.30, 10), Vector3(s * 0.64, 0.30, 0.72), Color("#d9dde6"), Basis(Vector3.BACK, PI * 0.5))
		_put(st, o, GiftLooks.can(0.085, 0.34, 10), Vector3(s * 0.24, 0.46, 0.98), Color("#8f96a8"), Basis(Vector3.RIGHT, PI * 0.5 - 0.25))
		_put(st, o, GiftLooks.box(Vector3(0.05, 0.32, 0.08)), Vector3(s * 0.40, 0.62, 0.86), d)
	_put(st, o, GiftLooks.box(Vector3(1.10, 0.05, 0.30)), Vector3(0, 0.80, 0.90), c.lightened(0.12))
	_put(st, o, GiftLooks.box(Vector3(0.56, 0.42, 0.10)), Vector3(0, 0.55, 0.40), Color("#2a2535"), Basis(Vector3.RIGHT, -0.18))
	_put(st, o, GiftLooks.can(0.17, 0.03, 12), Vector3(0, 0.62, -0.38), Color("#15151f"), Basis(Vector3.RIGHT, 1.0))
	_put(st, o, GiftLooks.can(0.17, 0.02, 14), Vector3(0, 0.44, -1.04), Color.WHITE, Basis(Vector3.RIGHT, 0.12))
	driver(st, Transform3D(Basis.IDENTITY, Vector3(0, 0.32, 0.06)), who)
	body.add_child(GiftLooks.node(st.commit(), _mat(0.22)))
	var fr := Node3D.new()
	fr.name = "front"
	body.add_child(fr)
	for s in [-1.0, 1.0]:
		var w := GiftLooks._st()
		_put(w, o, GiftLooks.can(0.25, 0.24, 14), Vector3.ZERO, Color("#1d1b26"), Basis(Vector3.BACK, PI * 0.5))
		_put(w, o, GiftLooks.can(0.12, 0.26, 10), Vector3.ZERO, Color("#d9dde6"), Basis(Vector3.BACK, PI * 0.5))
		fr.add_child(GiftLooks.node(w.commit(), _mat(0.22), Vector3(s * 0.62, 0.25, -0.86)))
	var fl := GiftLooks._st()
	for s in [-1.0, 1.0]:
		for q in [[0.13, 0.62, Color("#ff7a1a")], [0.075, 0.40, Color("#fff3a0")]]:
			_put(fl, o, GiftLooks.can(q[0], q[1], 8, 0.0), Vector3(s * 0.24, 0.52, 1.14 + float(q[1]) * 0.5), q[2], Basis(Vector3.RIGHT, PI * 0.5))
	var flame := GiftLooks.node(fl.commit(), _bright())
	flame.name = "flame"
	flame.visible = false
	body.add_child(flame)
	return root


## A star fighter, flying along -z: 0 the red one, 1 the blue one.
static func ship(who: int) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	var st := GiftLooks._st()
	var o := Transform3D.IDENTITY
	var c := Color("#ee3527") if who == 0 else Color("#2f7bff")
	var hull := Color("#eef1f7")
	var dark := Color("#3b4257")
	var gold := Color("#ffd43b")
	# a long pointed nose, the body, a dark glass cockpit
	_put(st, o, GiftLooks.can(0.235, 1.35, 10, 0.03), Vector3(0, -0.02, -1.02), hull, Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 0.72)))
	_put(st, o, GiftLooks.can(0.245, 0.16, 10, 0.215), Vector3(0, -0.02, -0.52), c, Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 0.76)))
	_egg(st, o, Vector3(0, 0.0, 0.25), Vector3(0.30, 0.22, 0.95), hull, 14)
	_egg(st, o, Vector3(0, 0.17, -0.12), Vector3(0.155, 0.165, 0.42), Color("#16304f"), 12)
	_egg(st, o, Vector3(-0.045, 0.285, -0.20), Vector3(0.035, 0.03, 0.18), Color("#9fdcff"), 7)
	_put(st, o, GiftLooks.box(Vector3(0.15, 0.05, 0.80)), Vector3(0, 0.215, 0.62), c)
	for s in [-1.0, 1.0]:
		# red: swept back; blue: swept forward
		var w := [Vector2(0.10, -0.10), Vector2(1.38, -0.86), Vector2(1.38, -0.60), Vector2(0.10, 0.62)] if who == 0 \
			else [Vector2(0.10, 0.02), Vector2(1.30, 0.42), Vector2(1.30, 0.70), Vector2(0.10, -0.72)]
		var pts := PackedVector2Array()
		for q: Vector2 in w:
			pts.append(Vector2(q.x * s, q.y))
		if (s > 0.0) != (who == 0):
			pts.reverse()
		var lay := Transform3D(Basis(Vector3.BACK, -s * 0.10) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, -0.04, 0.10))
		NewBoards.extrude(st, pts, 0.055, lay, c)
		var tip := lay * Vector3(1.38 * s, -0.73, 0) if who == 0 else lay * Vector3(1.30 * s, 0.56, 0)
		_put(st, o, GiftLooks.can(0.055, 1.15, 8), tip + Vector3(0, 0, -0.18), dark, Basis(Vector3.RIGHT, PI * 0.5))
		_put(st, o, GiftLooks.can(0.030, 0.35, 6), tip + Vector3(0, 0, -0.88), gold, Basis(Vector3.RIGHT, PI * 0.5))
		_put(st, o, GiftLooks.box(Vector3(0.05, 0.46, 0.44)), Vector3(s * 0.30, 0.30, 0.88), c, Basis(Vector3.BACK, -s * 0.38) * Basis(Vector3.RIGHT, 0.25))
		_put(st, o, GiftLooks.can(0.16, 0.62, 12, 0.13), Vector3(s * 0.26, -0.04, 0.88), dark, Basis(Vector3.RIGHT, PI * 0.5))
		_put(st, o, GiftLooks.can(0.175, 0.07, 12), Vector3(s * 0.26, -0.04, 1.17), gold, Basis(Vector3.RIGHT, PI * 0.5))
	body.add_child(GiftLooks.node(st.commit(), _mat(0.30)))
	var fl := GiftLooks._st()
	for s in [-1.0, 1.0]:
		for q in [[0.13, 0.80, Color("#3fb6ff")], [0.075, 0.5, Color("#eafcff")]]:
			_put(fl, o, GiftLooks.can(q[0], q[1], 8, 0.0), Vector3(s * 0.26, -0.04, 1.18 + float(q[1]) * 0.5), q[2], Basis(Vector3.RIGHT, PI * 0.5))
	var flame := GiftLooks.node(fl.commit(), _bright())
	flame.name = "flame"
	body.add_child(flame)
	return root


## Many of the same thing in one go.
static func many(mesh: Mesh, n: int, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-400, -100, -400), Vector3(800, 200, 800))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	return mi


static func shadow_mat() -> StandardMaterial3D:
	var m := Level.unshaded(Color(0, 0, 0, 0.34))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


# ======================================================================= base

class World extends Node3D:
	var tv
	var cam: Camera3D
	var env: Environment
	var rng := RandomNumberGenerator.new()
	var two := false
	## little bits flying about: [place, speed, seconds left, color, pull down]
	var bits: Array = []
	var bit_mm: MultiMeshInstance3D
	var turn := 0.0

	func setup(p_tv, p_cam: Camera3D, p_env: Environment) -> void:
		tv = p_tv
		cam = p_cam
		env = p_env
		var bm := TVWorlds.many(GiftLooks.ball(0.09, 5), 90, null)
		bm.multimesh.instance_count = 0
		bm.multimesh.use_colors = true
		bm.multimesh.instance_count = 90
		bm.multimesh.visible_instance_count = 0
		bm.material_override = TVWorlds._bright()
		add_child(bm)
		bit_mm = bm
		build()

	func build() -> void:
		pass

	func begin(p_seed: int, p_two: bool) -> void:
		rng.seed = p_seed
		two = p_two
		bits.clear()

	func puff(p: Vector3, color: Color, n: int, speed: float, pull := 9.0) -> void:
		for k in range(n):
			if bits.size() >= 90:
				bits.pop_front()
			var d := Vector3(randf_range(-1, 1), randf_range(-0.3, 1.0), randf_range(-1, 1)).normalized()
			bits.append([p, d * speed * randf_range(0.4, 1.2), randf_range(0.35, 0.8), color.lerp(Color.WHITE, randf() * 0.4), pull])

	func _bits_step(dt: float) -> void:
		var mm := bit_mm.multimesh
		var keep := []
		for b in bits:
			b[2] = float(b[2]) - dt
			if float(b[2]) <= 0.0:
				continue
			b[1] = (b[1] as Vector3) + Vector3(0, -float(b[4]) * dt, 0)
			b[0] = (b[0] as Vector3) + (b[1] as Vector3) * dt
			keep.append(b)
		bits = keep
		mm.visible_instance_count = bits.size()
		for k in range(bits.size()):
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * minf(1.6, float(bits[k][2]) * 3.5)), bits[k][0]))
			mm.set_instance_color(k, bits[k][3])

	func _show_all(mi: MultiMeshInstance3D, list: Array) -> void:
		var mm := mi.multimesh
		mm.visible_instance_count = mini(list.size(), mm.instance_count)
		for k in range(mm.visible_instance_count):
			mm.set_instance_transform(k, list[k])

	## Moves one player (yours). p: how they are ("hold": the button's down); a:
	## it was just pressed.
	func sim(_i: int, _stick: Vector2, _a: bool, _dt: float, _gt: float, _p: Dictionary) -> void:
		pass

	func play(_p: Dictionary, _gt: float) -> Array:
		return [Vector2.ZERO, false]

	## Someone else's, between their news.
	func glide(_p: Dictionary, _dt: float, _gt: float) -> void:
		pass

	## What player i has caught or shot, as they said.
	func took(_i: int, _ids: Array) -> void:
		pass

	## Is it over? -1 no, 0 or 1 that player wins, 2 a draw, 3 the end (alone).
	func verdict(_ps: Array, _gt: float) -> int:
		return -1

	## Is that result better than the best so far (0: none yet)? And how it reads.
	func better(now: int, best: int) -> bool:
		return now > best

	func reads(s: int) -> String:
		return str(s)

	func headline(_p: Dictionary) -> String:
		return "GAME OVER"

	## Puts everything where it is now.
	func pose(_ps: Array, _gt: float, _dt: float, _me: int) -> void:
		pass

	## The numbers on the screen (320 by 180).
	func paint(_c: Control, _ps: Array, _gt: float, _me: int, _w: float, _h: float) -> void:
		pass


# ================================================================== TURBO KART

class Kart extends World:
	const HALF := 4.6
	const LAPS := 3
	const TOP := 24.0
	const TURBO := 37.0
	const STEPS := 240
	## how hard a bend pushes you out of it
	const PUSH := 0.16
	const OTHERS := [23.6, 25.4, 27.4]
	var pts := PackedVector3Array()
	var side := PackedVector3Array()
	var bend := PackedFloat32Array()
	var step := 1.0
	var length := 340.0
	## what's on the road: [how far, how far to the side, 0 nitro, 1 a bomb, 2 arrows]
	var things: Array = []
	var karts: Array[Node3D] = []
	var phases := [0.0, 0.0, 0.0]
	var ground: MeshInstance3D
	var props: Array[MultiMeshInstance3D] = []
	var nitro: MultiMeshInstance3D
	var bombs: MultiMeshInstance3D
	var shades: MultiMeshInstance3D
	var gate: Node3D
	var eye := Transform3D.IDENTITY
	var say := ""
	var say_t := 0.0

	func build() -> void:
		env.background_color = Color("#58b9ff")
		env.fog_light_color = Color("#b5e2ff")
		env.fog_depth_begin = 45.0
		env.fog_depth_end = 125.0
		for who in range(5):
			var k := TVWorlds.kart(who)
			add_child(k)
			karts.append(k)
		ground = MeshInstance3D.new()
		ground.material_override = TVWorlds._mat(0.25)
		add_child(ground)
		# by the road: giant mushrooms, trees, arrow boards; high up: clouds
		var o := Transform3D.IDENTITY
		var st := GiftLooks._st()
		TVWorlds._put(st, o, GiftLooks.can(0.75, 3.4, 10, 0.55), Vector3(0, 1.5, 0), Color("#fbefd9"))
		TVWorlds._put(st, o, NewBoards.dome(2.4, 1.9, 16), Vector3(0, 3.0, 0), Color("#e8301f"))
		TVWorlds._put(st, o, GiftLooks.can(2.35, 0.1, 16), Vector3(0, 2.98, 0), Color("#e6cfae"))
		for k in range(8):
			var a := k * 0.82
			var q := 1.75 if k % 2 == 0 else 1.05
			TVWorlds._egg(st, o, Vector3(cos(a) * q, 3.0 + 1.9 * sqrt(1.0 - q * q / 5.76), sin(a) * q), Vector3(0.36, 0.22, 0.36), Color.WHITE, 8)
		props.append(TVWorlds.many(st.commit(), 26, TVWorlds._mat(0.25)))
		st = GiftLooks._st()
		TVWorlds._put(st, o, GiftLooks.can(0.35, 2.2, 7), Vector3(0, 1.0, 0), Color("#8a5a33"))
		for k in range(3):
			TVWorlds._put(st, o, GiftLooks.can(2.1 - k * 0.5, 2.0, 8, 0.05), Vector3(0, 2.6 + k * 1.15, 0), Color("#2f9a44").lightened(k * 0.08))
		props.append(TVWorlds.many(st.commit(), 34, TVWorlds._mat(0.25)))
		st = GiftLooks._st()
		for x in [-1.9, 1.9]:
			TVWorlds._put(st, o, GiftLooks.can(0.13, 2.6, 8), Vector3(x, 1.2, 0), Color("#6b7288"))
		TVWorlds._put(st, o, GiftLooks.box(Vector3(5.2, 1.7, 0.18)), Vector3(0, 3.0, 0), Color("#1b1d29"))
		for f in [-1.0, 1.0]:
			for k in range(3):
				for h in [-1.0, 1.0]:
					TVWorlds._put(st, o, GiftLooks.box(Vector3(0.95, 0.36, 0.06)), Vector3((k - 1) * 1.55, 3.0 + h * 0.30, f * 0.10), Color("#ffd43b"), Basis(Vector3.BACK, -h * 0.72))
		props.append(TVWorlds.many(st.commit(), 14, TVWorlds._mat(0.45)))
		st = GiftLooks._st()
		for k in range(4):
			TVWorlds._egg(st, o, Vector3((k - 1.5) * 3.2, 0.7 if k in [1, 2] else 0.0, 0), Vector3(3.2, 1.7, 2.0), Color.WHITE, 8)
		props.append(TVWorlds.many(st.commit(), 14, TVWorlds._bright()))
		for p in props:
			add_child(p)
		st = GiftLooks._st()
		TVWorlds._put(st, o, GiftLooks.can(0.33, 0.95, 14), Vector3(0, 0.72, 0), Color("#1fa2ff"))
		TVWorlds._put(st, o, NewBoards.dome(0.33, 0.20, 14), Vector3(0, 1.19, 0), Color("#1fa2ff"))
		TVWorlds._put(st, o, GiftLooks.can(0.345, 0.13, 14), Vector3(0, 0.36, 0), Color.WHITE)
		TVWorlds._put(st, o, GiftLooks.can(0.345, 0.13, 14), Vector3(0, 1.10, 0), Color.WHITE)
		TVWorlds._put(st, o, GiftLooks.can(0.10, 0.20, 8), Vector3(0, 1.47, 0), Color("#c8cedb"))
		for f in [0.0, PI]:
			var t := Transform3D(Basis(Vector3.UP, f), Vector3.ZERO)
			NewBoards.extrude(st, PackedVector2Array([Vector2(0.10, 0.30), Vector2(-0.17, -0.04), Vector2(-0.01, -0.04), Vector2(-0.10, -0.30), Vector2(0.17, 0.06), Vector2(0.01, 0.06)]), 0.05,
				t * Transform3D(Basis.IDENTITY, Vector3(0, 0.73, 0.34)), Color("#ffe94a"))
		nitro = TVWorlds.many(st.commit(), 40, TVWorlds._mat(0.6))
		add_child(nitro)
		st = GiftLooks._st()
		TVWorlds._egg(st, o, Vector3(0, 0.55, 0), Vector3.ONE * 0.52, Color("#23232e"), 14)
		TVWorlds._egg(st, o, Vector3(-0.17, 0.80, 0.30), Vector3(0.12, 0.09, 0.08), Color("#8a8fa3"), 7)
		TVWorlds._put(st, o, GiftLooks.can(0.17, 0.16, 10), Vector3(0, 1.08, 0), Color("#5d6478"))
		TVWorlds._rod(st, o, Vector3(0, 1.14, 0), Vector3(0.14, 1.36, 0), 0.035, Color("#e9d2a0"))
		TVWorlds._egg(st, o, Vector3(0.17, 1.42, 0), Vector3.ONE * 0.13, Color("#ffb01f"), 8)
		TVWorlds._egg(st, o, Vector3(0.17, 1.42, 0), Vector3(0.07, 0.19, 0.07), Color("#fff6b0"), 7)
		TVWorlds._put(st, o, GiftLooks.can(0.527, 0.15, 14), Vector3(0, 0.55, 0), Color("#ff3b2f"))
		bombs = TVWorlds.many(st.commit(), 40, TVWorlds._mat(0.6))
		add_child(bombs)
		shades = TVWorlds.many(GiftLooks.can(1.0, 0.01, 14), 8, TVWorlds.shadow_mat())
		add_child(shades)
		# the start: two posts and a checkered banner
		gate = Node3D.new()
		st = GiftLooks._st()
		for s in [-1.0, 1.0]:
			TVWorlds._put(st, o, GiftLooks.can(0.28, 6.0, 10), Vector3(s * (HALF + 0.9), 2.6, 0), Color("#e63329"))
			TVWorlds._egg(st, o, Vector3(s * (HALF + 0.9), 5.8, 0), Vector3.ONE * 0.5, Color("#ffd43b"), 10)
		for i in range(14):
			for j in range(3):
				TVWorlds._put(st, o, GiftLooks.box(Vector3(0.80, 0.52, 0.2)), Vector3((i - 6.5) * 0.80, 4.15 + j * 0.52, 0), Color.WHITE if (i + j) % 2 == 0 else Color("#1b1826"))
		gate.add_child(GiftLooks.node(st.commit(), TVWorlds._mat(0.35)))
		add_child(gate)

	func begin(p_seed: int, p_two: bool) -> void:
		super(p_seed, p_two)
		_track()
		for k in range(3):
			phases[k] = rng.randf() * TAU
		things.clear()
		var kinds := [2, 0, 1, 0, 1, 2, 0, 1, 1, 0]
		for k in range(1, 25):
			things.append([length * (k + 0.4) / 25.0, rng.randf_range(-3.1, 3.1), kinds[k % 10]])
		_dress()
		say = ""
		eye = Transform3D.IDENTITY

	func _track() -> void:
		var a := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
		var raw := PackedVector3Array()
		var far := PackedFloat32Array([0.0])
		const N := 960
		for k in range(N + 1):
			var th := TAU * (k % N) / N
			var r := 58.0 + 14.0 * sin(2.0 * th + a[0]) + 8.5 * sin(3.0 * th + a[1]) + 3.2 * sin(5.0 * th + a[2])
			raw.append(Vector3(cos(th) * r, 3.0 + 1.9 * sin(2.0 * th + a[3]) + 1.0 * sin(3.0 * th + a[4]), sin(th) * r))
			if k > 0:
				far.append(far[k - 1] + raw[k].distance_to(raw[k - 1]))
		length = far[N]
		step = length / STEPS
		pts.resize(STEPS)
		side.resize(STEPS)
		bend.resize(STEPS)
		var j := 0
		for i in range(STEPS):
			while far[j + 1] < i * step:
				j += 1
			pts[i] = raw[j].lerp(raw[j + 1], (i * step - far[j]) / (far[j + 1] - far[j]))
		var ahead := PackedVector3Array()
		for i in range(STEPS):
			var d := pts[(i + 1) % STEPS] - pts[posmod(i - 1, STEPS)]
			d.y = 0.0
			ahead.append(d.normalized())
			side[i] = ahead[i].cross(Vector3.UP)
		for i in range(STEPS):
			bend[i] = side[i].dot(ahead[(i + 1) % STEPS] - ahead[posmod(i - 1, STEPS)]) / (step * 2.0)
		_ground()
		var g := at(0.0)
		gate.transform = g

	## The road and the grass round it, in strips.
	func _ground() -> void:
		var vv := PackedVector3Array()
		var nn := PackedVector3Array()
		var cc := PackedColorArray()
		var quad := func(p: Vector3, q: Vector3, r: Vector3, s: Vector3, c: Color) -> void:
			var n := (r - p).cross(q - p).normalized()
			if n.y < 0.0:
				n = -n
				var t := q
				q = s
				s = t
			for v in [p, q, r, p, r, s]:
				vv.append(v)
				nn.append(n)
				cc.append(c)
		var row := func(i: int) -> Array:
			var p := pts[i % STEPS]
			var w := side[i % STEPS]
			var out := Vector3(p.x, 0, p.z).normalized()
			var i1 := p + w * (HALF + 1.3) - Vector3(0, 0.06, 0)
			var o1 := p - w * (HALF + 1.3) - Vector3(0, 0.06, 0)
			var hill := 1.4 * sin(i * TAU * 7.0 / STEPS) + 0.8 * sin(i * TAU * 11.0 / STEPS + 1.0)
			return [Vector3(0, 0.5, 0), Vector3(i1.x * 0.55, i1.y * 0.4 + 0.6 + hill * 0.5, i1.z * 0.55), i1, p + w * HALF, p + w * (HALF - 0.55), p - w * (HALF - 0.55), p - w * HALF, o1,
				o1 + out * 13.0 + Vector3(0, 0.4 + hill, 0), Vector3(0, -2.0, 0) + Vector3(o1.x, 0, o1.z) + out * 95.0]
		var was: Array = row.call(0)
		for i in range(STEPS):
			var next: Array = row.call(i + 1)
			var alt := (i / 6) % 2 == 0
			var grass := Color("#58c44a") if alt else Color("#4db540")
			var curb := Color("#f03a2e") if (i / 2) % 2 == 0 else Color.WHITE
			var road := Color("#5b5870") if (i / 4) % 2 == 0 else Color("#545167")
			var cols := [grass.darkened(0.10), grass, grass.lightened(0.08), curb, road, curb, grass.lightened(0.08), grass, grass.darkened(0.12)]
			for k in range(9):
				quad.call(was[k], was[k + 1], next[k + 1], next[k], cols[k])
			if (i / 2) % 2 == 0:
				var u := Vector3(0, 0.03, 0)
				var w0 := side[i] * 0.10
				var w1 := side[(i + 1) % STEPS] * 0.10
				quad.call(pts[i] - w0 + u, pts[i] + w0 + u, pts[(i + 1) % STEPS] + w1 + u, pts[(i + 1) % STEPS] - w1 + u, Color("#ffe27a"))
			was = next
		# the checkered line
		for r in range(3):
			var p0 := at(-0.9 + r * 0.6)
			var p1 := at(-0.3 + r * 0.6)
			for k in range(12):
				var x0 := lerpf(-HALF + 0.55, HALF - 0.55, k / 12.0)
				var x1 := lerpf(-HALF + 0.55, HALF - 0.55, (k + 1) / 12.0)
				quad.call(p0 * Vector3(x0, 0.045, 0), p0 * Vector3(x1, 0.045, 0), p1 * Vector3(x1, 0.045, 0), p1 * Vector3(x0, 0.045, 0), Color.WHITE if (r + k) % 2 == 0 else Color("#17141f"))
		arrs = [vv, nn, cc]
		_commit()

	var arrs: Array = []

	func _commit() -> void:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = arrs[0]
		a[Mesh.ARRAY_NORMAL] = arrs[1]
		a[Mesh.ARRAY_COLOR] = arrs[2]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		ground.mesh = m

	## Arrows on the road, and everything beside it.
	func _dress() -> void:
		var vv: PackedVector3Array = arrs[0]
		var nn: PackedVector3Array = arrs[1]
		var cc: PackedColorArray = arrs[2]
		for th in things:
			if int(th[2]) != 2:
				continue
			for k in range(3):
				for s in [-1.0, 1.0]:
					var q := at(float(th[0]) - 1.6 + k * 1.5)
					var z := 0.0
					var pp := [q * Vector3(float(th[1]), 0.05, z - 0.95), q * Vector3(float(th[1]) + s * 1.45, 0.05, z), q * Vector3(float(th[1]) + s * 1.45, 0.05, z + 0.55), q * Vector3(float(th[1]), 0.05, z - 0.40)]
					var order := [0, 1, 2, 0, 2, 3] if s > 0.0 else [0, 2, 1, 0, 3, 2]
					for i in order:
						vv.append(pp[i])
						nn.append(Vector3.UP)
						cc.append(Color("#27e0ff") if k % 2 == 0 else Color("#fff04a"))
		arrs = [vv, nn, cc]
		_commit()
		arrs = []
		for kind in range(4):
			var list := []
			var n := props[kind].multimesh.instance_count
			for k in range(n):
				var i := rng.randi() % STEPS
				var out := rng.randf() < 0.68
				var d := HALF + (rng.randf_range(4.0, 21.0) if out else rng.randf_range(4.0, 9.0))
				var p := pts[i] + side[i] * (-d if out else d)
				var sc := rng.randf_range(0.8, 1.35)
				p.y = pts[i].y - 0.5 + (0.5 if out else 0.0)
				if kind == 3:
					var th := TAU * k / n
					p = Vector3(cos(th) * rng.randf_range(90, 125), rng.randf_range(20, 34), sin(th) * rng.randf_range(90, 125))
					list.append(Transform3D(Basis(Vector3.UP, PI * 0.5 - th) * Basis.from_scale(Vector3.ONE * sc * 1.6), p))
					continue
				list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * sc), p))
			_show_all(props[kind], list)

	## The road there: x to its right, -z the way you go.
	func at(s: float) -> Transform3D:
		var f := fposmod(s, length) / step
		var i := int(f) % STEPS
		var j := (i + 1) % STEPS
		var k := f - floorf(f)
		var w := side[i].lerp(side[j], k).normalized()
		var d := (pts[j] - pts[i]).normalized()
		d = (d - w * d.dot(w)).normalized()
		return Transform3D(Basis(w, w.cross(d), -d), pts[i].lerp(pts[j], k))

	func bend_at(s: float) -> float:
		var f := fposmod(s, length) / step
		var i := int(f) % STEPS
		return lerpf(bend[i], bend[(i + 1) % STEPS], f - floorf(f))

	func total() -> float:
		return length * LAPS

	## Where the three others are, the same for everyone: [how far, to the side].
	func racer(k: int, gt: float) -> Vector2:
		var t := maxf(gt, 0.0)
		var s := 4.0 + k * 3.4 + float(OTHERS[k]) * (t - 1.2 * (1.0 - exp(-t / 1.2))) + 2.4 * sin(t * 0.31 + float(phases[k])) - 2.4 * sin(float(phases[k]))
		return Vector2(s, lerpf([-2.6, 0.2, 2.6][k], 2.7 * sin(t * (0.42 + 0.09 * k) + float(phases[k])), clampf(t * 0.4, 0.0, 1.0)))

	func sim(i: int, stick: Vector2, a: bool, dt: float, gt: float, p: Dictionary) -> void:
		var steer := clampf(stick.x, -1.0, 1.0)
		if gt < 0.0:
			p["yaw"] = lerpf(float(p["yaw"]), steer * 0.3, 1.0 - exp(-8.0 * dt))
			p["hearts"] = 1
			return
		var s := float(p["y"])
		var x := float(p["x"])
		var v := float(p["vy"])
		if bool(p["done"]):
			steer = clampf(-x * 0.3, -1.0, 1.0) + bend_at(s) * v * PUSH * 2.0
			a = false
		p["stun"] = maxf(0.0, float(p["stun"]) - dt)
		p["turbo"] = maxf(0.0, float(p["turbo"]) - dt)
		p["bump"] = maxf(0.0, float(p["bump"]) - dt)
		var spun := float(p["stun"]) > 0.0
		var top := TURBO if float(p["turbo"]) > 0.0 else TOP
		if absf(x) > HALF + 0.3:
			top *= 0.55
		if spun:
			top = 5.0
		if bool(p["done"]):
			top = 12.0
		v = move_toward(v, top, (34.0 if v > top else (42.0 if float(p["turbo"]) > 0.0 else 15.0)) * dt)
		p["yaw"] = lerpf(float(p["yaw"]), 0.0 if spun else steer * 0.5, 1.0 - exp(-7.0 * dt))
		var b := bend_at(s)
		var vx := v * sin(float(p["yaw"])) - b * v * v * PUSH
		x += vx * dt
		if absf(x) > HALF + 3.6:
			x = signf(x) * (HALF + 3.6)
			v *= 1.0 - 1.5 * dt
			vx = 0.0
		s += v * cos(float(p["yaw"])) * dt / clampf(1.0 - x * b, 0.6, 1.5)
		if a and int(p["hearts"]) > 0 and not spun and float(p["turbo"]) < 0.2:
			p["hearts"] = int(p["hearts"]) - 1
			p["turbo"] = 1.5
			tv.sound("tv_turbo", 0.9)
		_pick_up(p, s, x, gt)
		# the others: you bump each other
		for k in range(3):
			var r := racer(k, gt)
			_bump(p, s - r.x, x - r.y)
		if two:
			var q: Dictionary = tv.ps[1 - i]
			_bump(p, s - float(q["y"]), x - float(q["x"]))
		x = float(p.get("push", x)) if p.has("push") else x
		p.erase("push")
		if p.has("slow"):
			v *= 0.86
			p.erase("slow")
		var lap := int(s / length)
		if lap > int(p["lap"]) and lap < LAPS:
			_tell("FINAL LAP!" if lap == LAPS - 1 else "LAP %d" % (lap + 1))
			tv.sound("tv_win", 0.4, 1.4)
		p["lap"] = maxi(lap, int(p["lap"]))
		p["x"] = x
		p["vx"] = vx
		p["y"] = s
		p["vy"] = v
		p["big"] = float(p["turbo"]) > 0.0
		if not bool(p["done"]):
			p["place"] = place(p, gt, i)
			if s >= total():
				p["done"] = true
				p["score"] = maxi(1, int(gt * 100.0))

	func place(p: Dictionary, gt: float, i: int) -> int:
		var n := 1
		for k in range(3):
			if racer(k, gt).x > float(p["y"]):
				n += 1
		if two and float(tv.ps[1 - i]["y"]) > float(p["y"]):
			n += 1
		return n

	func _bump(p: Dictionary, ds: float, dx: float) -> void:
		if absf(ds) < 2.1 and absf(dx) < 1.25:
			p["push"] = float(p["x"]) + (signf(dx) if dx != 0.0 else 1.0) * 0.16
			if float(p["bump"]) <= 0.0:
				p["bump"] = 0.6
				p["slow"] = true
				tv.sound("tv_blip", 0.7, 0.5)

	func _pick_up(p: Dictionary, s: float, x: float, _gt: float) -> void:
		var lap := int(s / length)
		var q := fposmod(s, length)
		for k in range(things.size()):
			var th: Array = things[k]
			var ds := absf(float(th[0]) - q)
			if ds > 1.8 or absf(float(th[1]) - x) > [1.35, 1.05, 1.75][int(th[2])] or p["took"].has(lap * 100 + k):
				continue
			p["took"][lap * 100 + k] = true
			match int(th[2]):
				0:
					p["hearts"] = mini(3, int(p["hearts"]) + 1)
					tv.sound("tv_catch", 0.8)
					puff(at(s) * Vector3(x, 1.0, -1.0), Color("#4fc3ff"), 12, 6.0)
				1:
					puff(at(s) * Vector3(x, 0.8, -1.0), Color("#ff8a1f"), 26, 9.0)
					puff(at(s) * Vector3(x, 1.2, -1.0), Color("#3a3a46"), 12, 6.0)
					# (with a turbo on you go straight through them)
					if float(p["turbo"]) <= 0.0:
						p["stun"] = 0.85
						tv.sound("tv_boom", 0.8, 1.1)
						tv.sound("tv_miss", 0.7)
					else:
						tv.sound("tv_boom", 0.4, 1.6)
				2:
					p["turbo"] = maxf(float(p["turbo"]), 0.9)
					tv.sound("tv_turbo", 0.7, 1.15)

	func _tell(t: String) -> void:
		say = t
		say_t = 1.6

	func play(p: Dictionary, gt: float) -> Array:
		var s := float(p["y"])
		var x := float(p["x"])
		var v := maxf(float(p["vy"]), 1.0)
		var q := fposmod(s, length)
		var to := clampf(bend_at(s + v * 0.5) * 70.0, -2.6, 2.6)
		var near := 99.0
		for th in things:
			var ds := fposmod(float(th[0]) - q, length)
			if ds < 1.0 or ds > v * 0.95 or ds > near:
				continue
			if int(th[2]) != 1:
				to = float(th[1])
				near = ds
			elif absf(float(th[1]) - x) < 1.8:
				to = float(th[1]) + (2.4 if (x > float(th[1])) == (float(th[1]) < 2.0) or float(th[1]) < -2.0 else -2.4)
				near = ds
		var hold := bend_at(s + v * 0.06) * v * PUSH / 0.5
		return [Vector2(clampf((to - x) * 0.42 + hold, -1.0, 1.0), 0), gt > 0.4 and int(p["hearts"]) > 0 and float(p["turbo"]) <= 0.0 and absf(bend_at(s + v * 0.7)) < 0.032]

	func glide(p: Dictionary, dt: float, _gt: float) -> void:
		p["x"] = clampf(float(p["x"]) + float(p["vx"]) * dt, -HALF - 3.6, HALF + 3.6)
		p["y"] = float(p["y"]) + float(p["vy"]) * dt
		p["yaw"] = lerpf(float(p["yaw"]), clampf(float(p["vx"]) / 20.0 + bend_at(float(p["y"])) * float(p["vy"]) * PUSH, -0.5, 0.5), minf(1.0, dt * 8.0))

	func verdict(ps: Array, gt: float) -> int:
		if two:
			var f0: bool = float(ps[0]["y"]) >= total()
			var f1: bool = float(ps[1]["y"]) >= total()
			if f0 and f1:
				return 0 if float(ps[0]["y"]) >= float(ps[1]["y"]) else 1
			return 0 if f0 else (1 if f1 else -1)
		return 3 if bool(ps[0]["done"]) and gt > float(ps[0]["score"]) / 100.0 + 1.1 else -1

	func better(now: int, best: int) -> bool:
		return best == 0 or now < best

	func reads(s: int) -> String:
		return "%d:%05.2f" % [s / 6000, (s % 6000) / 100.0] if s > 0 else "-"

	static func nth(n: int) -> String:
		return ["1ST", "2ND", "3RD", "4TH", "5TH"][clampi(n - 1, 0, 4)]

	func headline(p: Dictionary) -> String:
		return nth(int(p["place"])) + " PLACE!"

	func _set_kart(k: Node3D, s: float, x: float, yaw: float, spin: float, turbo: bool, jump := 0.0) -> Transform3D:
		var b := at(s)
		var tr := b * Transform3D(Basis(Vector3.UP, -yaw * 1.25 + spin), Vector3(x, jump, 0))
		k.transform = tr
		var body := k.get_node("body") as Node3D
		body.rotation.z = yaw * 0.16
		body.position.y = 0.02 * sin(turn * 38.0 + s)
		for w in body.get_node("front").get_children():
			(w as Node3D).rotation.y = -yaw * 0.9
		var fl := body.get_node("flame") as Node3D
		fl.visible = turbo
		fl.scale = Vector3(1, 1, randf_range(0.8, 1.5))
		return tr

	func pose(ps: Array, gt: float, dt: float, me: int) -> void:
		turn += dt
		say_t = maxf(0.0, say_t - dt)
		var who := maxi(me, 0)
		var under := []
		for i in range(2):
			karts[i].visible = i == 0 or two
			if not karts[i].visible:
				continue
			var p: Dictionary = ps[i]
			var spin := 0.0
			if float(p["stun"]) > 0.0:
				spin = TAU * 2.0 * float(p["stun"]) / 0.85 if i == me else turn * 14.0
			var tr := _set_kart(karts[i], float(p["y"]), float(p["x"]), float(p["yaw"]), spin, bool(p["big"]))
			under.append(Transform3D(tr.basis * Basis.from_scale(Vector3(0.95, 1, 1.45)), tr.origin + Vector3(0, 0.05, 0)))
			if bool(p["big"]) and dt > 0.0:
				puff(tr * Vector3(randf_range(-0.3, 0.3), 0.5, 1.5), Color("#ff9a2a"), 1, 2.0)
			elif absf(float(p["x"])) > HALF + 0.3 and float(p["vy"]) > 5.0:
				puff(tr * Vector3(randf_range(-0.6, 0.6), 0.2, 0.9), Color("#5cb84a"), 2, 4.0)
		for k in range(3):
			var r := racer(k, gt)
			var r2 := racer(k, gt + 0.05)
			var tr := _set_kart(karts[k + 2], r.x, r.y, clampf((r2.y - r.y) * 1.2, -0.4, 0.4), 0.0, false)
			under.append(Transform3D(tr.basis * Basis.from_scale(Vector3(0.95, 1, 1.45)), tr.origin + Vector3(0, 0.05, 0)))
		_show_all(shades, under)
		# what's left to take (this lap)
		var me_p: Dictionary = ps[who]
		var jl := []
		var pl := []
		for k in range(things.size()):
			var th: Array = things[k]
			var s := float(th[0])
			var lap := int(float(me_p["y"]) / length) + (1 if s < fposmod(float(me_p["y"]), length) - 4.0 else 0)
			if int(th[2]) == 2 or me_p["took"].has(lap * 100 + k):
				continue
			var tr := at(s) * Transform3D(Basis(Vector3.UP, turn * (2.2 if int(th[2]) == 0 else 0.0) + k), Vector3(float(th[1]), 0.12 * sin(turn * 3.0 + k) + 0.1 if int(th[2]) == 0 else 0.0, 0))
			(jl if int(th[2]) == 0 else pl).append(tr)
		_show_all(nitro, jl)
		_show_all(bombs, pl)
		_bits_step(dt)
		# the camera: behind you; before the start it comes round from the front
		var s0 := float(me_p["y"])
		var x0 := float(me_p["x"])
		var b0 := at(s0)
		var ahead := at(s0 + 9.0)
		var fast := clampf((float(me_p["vy"]) - TOP) / (TURBO - TOP), 0.0, 1.0)
		var from := b0 * Vector3(x0 * 0.86, 2.35, 4.5 + fast * 0.9)
		var to := ahead * Vector3(x0 * 0.45, 1.0, 0)
		if gt < -0.7:
			var k := smoothstep(-3.0, -0.7, gt)
			var a := lerpf(PI * 0.86, 0.0, k)
			from = b0 * (Vector3(x0, lerpf(1.3, 2.35, k), 0) + Basis(Vector3.UP, a) * Vector3(0, 0, lerpf(3.4, 4.5, k)))
			to = (b0 * Vector3(x0, 0.9, 0)).lerp(to, k * k)
		cam.global_position = from
		cam.look_at(to, Vector3.UP)
		cam.fov = lerpf(cam.fov, 62.0 + fast * 20.0, minf(1.0, dt * 6.0)) if cam.fov > 50.0 else 62.0

	func paint(c: Control, ps: Array, gt: float, me: int, w: float, h: float) -> void:
		var p: Dictionary = ps[maxi(me, 0)]
		tv._text(c, "LAP %d/%d" % [clampi(int(float(p["y"]) / length) + 1, 1, LAPS), LAPS], Vector2(8, 20), 15, Color.WHITE)
		tv._text(c, reads(int(p["score"]) if bool(p["done"]) else maxi(1, int(gt * 100.0))), Vector2(8, 36), 13, Color("#ffd43b"))
		var pl := int(p["place"]) if bool(p["done"]) or me >= 0 else place(p, gt, 0)
		tv._text(c, nth(pl), Vector2(8, h - 12), 34, [Color("#ffd43b"), Color("#dfe6ee"), Color("#ffb070"), Color.WHITE, Color.WHITE][clampi(pl - 1, 0, 4)], 0.0, 8)
		# turbos
		for k in range(3):
			var o := Vector2(w - 62 + k * 20, h - 24)
			var full := k < int(p["hearts"])
			c.draw_rect(Rect2(o - Vector2(1.5, 1.5), Vector2(17, 21)), Color(0.06, 0.03, 0.12))
			c.draw_rect(Rect2(o + Vector2(0.5, 4), Vector2(13, 14)), Color("#2fb0ff") if full else Color("#3b3550"))
			c.draw_rect(Rect2(o + Vector2(-0.5, 0), Vector2(15, 4)), Color.WHITE if full else Color("#5a5273"))
		tv._text(c, "NITRO", Vector2(w - 62, h - 30), 9, Color.WHITE, 0.0, 3)
		# the track from above
		var mid := Vector2(w - 36, 38)
		var line := PackedVector2Array()
		for i in range(0, STEPS + 1, 6):
			line.append(mid + Vector2(pts[i % STEPS].x, pts[i % STEPS].z) * 0.34)
		c.draw_polyline(line, Color(0.06, 0.03, 0.12, 0.9), 6.0)
		c.draw_polyline(line, Color.WHITE, 2.6)
		for k in range(3):
			var o := at(racer(k, gt).x).origin
			c.draw_circle(mid + Vector2(o.x, o.z) * 0.34, 2.6, [Color("#8f98ad"), Color("#ffa52b"), Color("#b565ff")][k])
		for i in range(2 if two else 1):
			var o := at(float(ps[i]["y"])).origin
			c.draw_circle(mid + Vector2(o.x, o.z) * 0.34, 4.6, Color(0.06, 0.03, 0.12))
			c.draw_circle(mid + Vector2(o.x, o.z) * 0.34, 3.4, COLORS[i])
		if say_t > 0.0 and gt > 1.0:
			tv._text(c, say, Vector2(0, 74), 27, Color("#ffd43b"), w, 8)


# =============================================================== SPACE BLASTER

class Blaster extends World:
	const WIDE := 5.4
	const FAR := -78.0
	const BULLET := 64.0
	const EVERY := 0.16
	const BOSS_AT := 34.0
	const BOSS_AGAIN := 52.0
	const BOSS_STAYS := 24.0
	const ROCK := 0
	const SAUCER := 1
	const DART := 2
	const GIFT := 3
	const SIZE_OF := [1.35, 1.45, 1.10, 1.1]
	## how much bigger they are than their models
	const GROWN := 1.32
	const HP := [2, 3, 1, 1]
	const POINTS := [10, 25, 15, 5]
	## what comes, in order: {t, kind, x, v, amp, w, ph, spin, aim: [..]}
	var foes: Array = []
	var next_t := 1.0
	var first := 0
	## shot down: number -> when; and what my shots did to each
	var gone := {}
	var hurt := {}
	var flash := {}
	var bullets: Array = []
	var theirs: Array = []
	var their_cool := 0.0
	var boss_gone := {}
	var boss_hit := 0.0
	var my_boss := 0
	var ships: Array[Node3D] = []
	var mms: Array[MultiMeshInstance3D] = []
	var stars: MultiMeshInstance3D
	var star_at := PackedVector3Array()
	var shot_mm: Array[MultiMeshInstance3D] = []
	var ball_mm: MultiMeshInstance3D
	var boss: Node3D
	var planet: Node3D
	var shake := 0.0
	var warned := -1

	func build() -> void:
		env.background_color = Color("#0d0726")
		env.fog_light_color = Color("#0d0726")
		env.fog_depth_begin = 80.0
		env.fog_depth_end = 150.0
		var o := Transform3D.IDENTITY
		for i in range(2):
			var s := TVWorlds.ship(i)
			add_child(s)
			ships.append(s)
		var st := GiftLooks._st()
		for q in [[0, 0, 0, 0.78], [0.42, 0.25, 0.2, 0.52], [-0.45, -0.1, 0.25, 0.55], [0.05, -0.42, -0.3, 0.56], [-0.1, 0.46, -0.25, 0.46], [0.3, -0.2, -0.45, 0.42]]:
			TVWorlds._egg(st, o, Vector3(q[0], q[1], q[2]), Vector3.ONE * float(q[3]), Color("#9a8f86").lerp(Color("#6f655f"), absf(float(q[0])) * 1.6), 7)
		for q in [[0.5, 0.5, 0.5], [-0.6, 0.3, 0.4], [0.2, -0.3, 0.8], [0.1, 0.8, -0.1]]:
			TVWorlds._egg(st, o, Vector3(q[0], q[1], q[2]), Vector3.ONE * 0.17, Color("#4d4542"), 6)
		mms.append(TVWorlds.many(st.commit(), 20, TVWorlds._mat(0.40)))
		st = GiftLooks._st()
		TVWorlds._egg(st, o, Vector3(0, 0, 0), Vector3(1.25, 0.26, 1.25), Color("#c9cfdc"), 18)
		TVWorlds._egg(st, o, Vector3(0, -0.12, 0), Vector3(0.75, 0.26, 0.75), Color("#7d86a0"), 14)
		TVWorlds._egg(st, o, Vector3(0, 0.36, 0), Vector3(0.50, 0.46, 0.46), Color("#7dff6a"), 12)
		for s in [-1.0, 1.0]:
			TVWorlds._egg(st, o, Vector3(s * 0.19, 0.42, 0.40), Vector3(0.13, 0.18, 0.07), Color("#0b0b12"), 8)
		for k in range(10):
			TVWorlds._egg(st, o, Vector3(cos(k * TAU / 10.0) * 1.12, 0.05, sin(k * TAU / 10.0) * 1.12), Vector3.ONE * 0.11, Color("#ff4fd8") if k % 2 == 0 else Color("#ffe14a"), 6)
		mms.append(TVWorlds.many(st.commit(), 20, TVWorlds._mat(0.55)))
		st = GiftLooks._st()
		TVWorlds._put(st, o, GiftLooks.can(0.40, 1.9, 9, 0.0), Vector3(0, 0, 0.2), Color("#ff3b4e"), Basis(Vector3.RIGHT, PI * 0.5))
		for s in [-1.0, 1.0]:
			TVWorlds._put(st, o, GiftLooks.box(Vector3(0.95, 0.06, 0.55)), Vector3(s * 0.52, 0, -0.42), Color("#8d1430"), Basis(Vector3.UP, s * 0.5))
			TVWorlds._egg(st, o, Vector3(s * 0.16, 0.20, 0.25), Vector3(0.10, 0.09, 0.14), Color("#fff04a"), 6)
		TVWorlds._put(st, o, GiftLooks.can(0.22, 0.3, 8), Vector3(0, 0, -0.85), Color("#ffb02e"), Basis(Vector3.RIGHT, PI * 0.5))
		mms.append(TVWorlds.many(st.commit(), 20, TVWorlds._mat(0.5)))
		st = GiftLooks._st()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.62
		ring.outer_radius = 0.82
		ring.rings = 18
		ring.ring_segments = 6
		TVWorlds._put(st, o, ring, Vector3.ZERO, Color("#3ff0ff"), Basis(Vector3.RIGHT, PI * 0.5))
		TVWorlds._egg(st, o, Vector3.ZERO, Vector3.ONE * 0.42, Color("#ffffff"), 10)
		for b in [Vector3(0.56, 0.17, 0.17), Vector3(0.17, 0.56, 0.17)]:
			TVWorlds._put(st, o, GiftLooks.box(b), Vector3(0, 0, 0.36), Color("#ff3b6e"))
		mms.append(TVWorlds.many(st.commit(), 4, TVWorlds._mat(0.8)))
		for m in mms:
			add_child(m)
		for i in range(2):
			st = GiftLooks._st()
			TVWorlds._put(st, o, GiftLooks.box(Vector3(0.13, 0.13, 1.5)), Vector3.ZERO, Color("#fff3a0") if i == 0 else Color("#c9fbff"))
			TVWorlds._put(st, o, GiftLooks.box(Vector3(0.24, 0.24, 0.9)), Vector3(0, 0, 0.1), Color("#ff7a1a") if i == 0 else Color("#2f8bff"))
			var q := TVWorlds.many(st.commit(), 60, TVWorlds._bright())
			add_child(q)
			shot_mm.append(q)
		st = GiftLooks._st()
		TVWorlds._egg(st, o, Vector3.ZERO, Vector3.ONE * 0.36, Color("#ff2f7d"), 9)
		TVWorlds._egg(st, o, Vector3(0, 0.12, 0.14), Vector3.ONE * 0.26, Color("#ffd0ea"), 8)
		ball_mm = TVWorlds.many(st.commit(), 60, TVWorlds._bright())
		add_child(ball_mm)
		stars = TVWorlds.many(GiftLooks.box(Vector3(0.09, 0.09, 2.2)), 110, TVWorlds._bright())
		add_child(stars)
		var r := RandomNumberGenerator.new()
		r.seed = 64
		for k in range(110):
			var a := r.randf() * TAU
			var d := r.randf_range(7.0, 34.0)
			star_at.append(Vector3(cos(a) * d, sin(a) * d * 0.75 + 2.0, r.randf() * 120.0))
		# clouds of light all round
		var sky := SphereMesh.new()
		sky.radius = 210.0
		sky.height = 420.0
		sky.radial_segments = 36
		sky.rings = 18
		var arr := sky.get_mesh_arrays()
		var cs := PackedColorArray()
		for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			var d := v.normalized()
			var u := 0.5 + 0.5 * sin(d.x * 3.1 + 2.0 * sin(d.y * 2.7 + 1.0) + d.z * 1.7)
			var w := 0.5 + 0.5 * sin(d.z * 4.3 - d.x * 2.1 + 1.6 * sin(d.y * 4.1))
			cs.append(Color("#0c0628").lerp(Color("#5a1a8f"), pow(u, 3.0) * 0.8).lerp(Color("#0f7f9e"), pow(w, 5.0) * 0.55).lerp(Color("#d0358f"), pow(u * w, 4.0) * 0.6))
		arr[Mesh.ARRAY_COLOR] = cs
		var sm := ArrayMesh.new()
		sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var smat := TVWorlds._bright()
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		smat.disable_fog = true
		add_child(GiftLooks.node(sm, smat))
		# a planet with a ring, and a little moon
		planet = Node3D.new()
		st = GiftLooks._st()
		TVWorlds._egg(st, o, Vector3.ZERO, Vector3.ONE * 17.0, Color("#7a3fd6"), 26)
		for k in range(5):
			var y: float = [-10.0, -5.0, 0.5, 6.0, 11.0][k]
			var rr := sqrt(289.0 - y * y)
			TVWorlds._put(st, o, GiftLooks.can(rr * 1.004, 1.6 + (k % 3) * 0.7, 26), Vector3(0, y, 0), Color("#a45df0") if k % 2 == 0 else Color("#ff7ab8"))
		var pr := TorusMesh.new()
		pr.inner_radius = 21.0
		pr.outer_radius = 28.0
		pr.rings = 40
		pr.ring_segments = 4
		TVWorlds._put(st, o, pr, Vector3.ZERO, Color("#ffd98a"), Basis.from_scale(Vector3(1, 0.06, 1)))
		TVWorlds._egg(st, o, Vector3(36, 12, 8), Vector3.ONE * 4.0, Color("#8fb6d8"), 14)
		var pm := TVWorlds._mat(0.25)
		pm.disable_fog = true
		planet.add_child(GiftLooks.node(st.commit(), pm))
		planet.position = Vector3(-30, 14, -88)
		planet.rotation = Vector3(0.28, 0, 0.32)
		add_child(planet)
		boss = _boss_model()
		add_child(boss)
		cam.fov = 58.0

	## The big one: an angry machine with one eye, two cannons and a spinning ring.
	func _boss_model() -> Node3D:
		var root := Node3D.new()
		var o := Transform3D.IDENTITY
		var st := GiftLooks._st()
		TVWorlds._egg(st, o, Vector3.ZERO, Vector3(2.7, 1.9, 2.0), Color("#7b1fa2"), 20)
		TVWorlds._egg(st, o, Vector3(0, 0.1, 1.45), Vector3(1.15, 1.05, 0.75), Color.WHITE, 16)
		TVWorlds._egg(st, o, Vector3(0, 0.05, 2.02), Vector3(0.55, 0.62, 0.30), Color("#ff2222"), 12)
		TVWorlds._egg(st, o, Vector3(0, 0.05, 2.25), Vector3(0.24, 0.34, 0.12), Color("#140010"), 10)
		for s in [-1.0, 1.0]:
			TVWorlds._put(st, o, GiftLooks.box(Vector3(1.5, 0.40, 0.6)), Vector3(s * 0.62, 1.12, 1.55), Color("#3b0a52"), Basis(Vector3.BACK, s * 0.42))
			TVWorlds._put(st, o, GiftLooks.can(0.42, 2.6, 12, 0.34), Vector3(s * 2.7, -0.5, 0.9), Color("#565c70"), Basis(Vector3.RIGHT, PI * 0.5))
			TVWorlds._put(st, o, GiftLooks.can(0.30, 0.2, 12), Vector3(s * 2.7, -0.5, 2.2), Color("#ff4fd8"), Basis(Vector3.RIGHT, PI * 0.5))
			TVWorlds._put(st, o, GiftLooks.can(0.30, 1.5, 7, 0.0), Vector3(s * 1.3, 1.9, -0.1), Color("#ffcf4a"), Basis(Vector3.BACK, -s * 0.45))
		for k in range(7):
			TVWorlds._put(st, o, GiftLooks.can(0.16, 0.45, 4, 0.0), Vector3((k - 3) * 0.36, -0.95 + absf(k - 3) * 0.05, 1.72), Color.WHITE, Basis(Vector3.RIGHT, PI))
		root.add_child(GiftLooks.node(st.commit(), TVWorlds._mat(0.45)))
		st = GiftLooks._st()
		for k in range(12):
			var a := TAU * k / 12.0
			TVWorlds._egg(st, o, Vector3(cos(a) * 3.7, 0, sin(a) * 3.7), Vector3(0.42, 0.30, 0.42), Color("#ffe14a") if k % 2 == 0 else Color("#ff5a2a"), 8)
		var rg := GiftLooks.node(st.commit(), TVWorlds._bright())
		rg.name = "ring"
		root.add_child(rg)
		root.visible = false
		return root

	func begin(p_seed: int, p_two: bool) -> void:
		super(p_seed, p_two)
		foes.clear()
		next_t = 1.0
		first = 0
		gone.clear()
		hurt.clear()
		flash.clear()
		bullets.clear()
		theirs.clear()
		boss_gone.clear()
		my_boss = 0
		shake = 0.0
		warned = -1

	## Number i of what comes (made when it's needed, always the same).
	func foe(i: int) -> Dictionary:
		while foes.size() <= i:
			var n := foes.size()
			var k := clampf(next_t / 150.0, 0.0, 1.0)
			var r := rng.randf()
			var kind := GIFT if n % 11 == 7 else (ROCK if r < 0.40 else (SAUCER if r < 0.72 else DART))
			var f := {"t": next_t, "kind": kind, "x": rng.randf_range(-4.6, 4.6), "v": lerpf(17.0, 26.0, k) * [0.9, 0.75, 1.5, 0.8][kind], "amp": 0.0, "w": rng.randf_range(0.8, 1.7),
				"ph": rng.randf() * TAU, "aim": [rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0)]}
			if kind == SAUCER:
				f["amp"] = rng.randf_range(0.8, 2.6)
				f["x"] = clampf(float(f["x"]), -4.8 + float(f["amp"]), 4.8 - float(f["amp"]))
			foes.append(f)
			next_t += lerpf(0.66, 0.34, k) * rng.randf_range(0.7, 1.25)
			# (a gap for the boss)
			var b := boss_no(next_t + 3.0)
			if b >= 0 and next_t < boss_time(b) + 15.0:
				next_t = boss_time(b) + 15.0
		return foes[i]

	func foe_at(i: int, gt: float) -> Vector3:
		var f := foe(i)
		var t := gt - float(f["t"])
		return Vector3(float(f["x"]) + float(f["amp"]) * sin(t * float(f["w"]) + float(f["ph"])), 0.0, FAR + float(f["v"]) * t)

	static func boss_time(n: int) -> float:
		return BOSS_AT + n * BOSS_AGAIN

	## Which boss is (or was just) there at that time? -1: none.
	static func boss_no(gt: float) -> int:
		var n := int(floorf((gt - BOSS_AT) / BOSS_AGAIN))
		return n if n >= 0 and gt - boss_time(n) < BOSS_STAYS else -1

	func boss_hp(n: int) -> int:
		return int((34 + 16 * n) * (1.7 if two else 1.0))

	func boss_at(n: int, gt: float) -> Vector3:
		var t := gt - boss_time(n)
		var z := lerpf(-90.0, -19.0, smoothstep(0.0, 2.2, t))
		if t > BOSS_STAYS - 2.0:
			z = lerpf(-19.0, -110.0, smoothstep(BOSS_STAYS - 2.0, BOSS_STAYS, t))
		return Vector3(3.3 * sin(t * (0.8 + n * 0.12)), 0.9 + 0.3 * sin(t * 2.0), z)

	func boss_there(gt: float) -> int:
		var n := boss_no(gt)
		return n if n >= 0 and not boss_gone.has(n) else -1

	## Everything they've shot that's in the air: where each ball is.
	func balls(gt: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		var i := first
		while float(foe(i)["t"]) < gt:
			var f := foe(i)
			if int(f["kind"]) == SAUCER:
				for j in range(2):
					var ts := float(f["t"]) + 1.3 + j * 1.0
					if gt <= ts or (gone.has(i) and float(gone[i]) < ts):
						continue
					var p := foe_at(i, ts)
					if p.z > -14.0:
						continue
					var a := gt - ts
					var fly := -p.z / 27.0
					var q := Vector3(lerpf(p.x, float(f["aim"][j]), a / fly), 0.0, p.z + 27.0 * a)
					if q.z < 7.0:
						out.append(q)
			i += 1
		var n := boss_no(gt)
		if n >= 0:
			var t := gt - boss_time(n)
			for k in range(int((t - 3.0) / 1.45) + 1):
				var ts := 3.0 + k * 1.45
				if t <= ts or t - ts > 2.0 or ts > BOSS_STAYS - 3.0 or (boss_gone.has(n) and float(boss_gone[n]) - boss_time(n) < ts):
					continue
				var p := boss_at(n, boss_time(n) + ts)
				var a := t - ts
				for j in range(5):
					# (always a gap to slip through)
					var way := (j - 2) * 3.5 + (1.75 if k % 2 == 0 else 0.0)
					var q := Vector3(p.x + way * a, 0.0, p.z + 2.0 + 22.0 * a)
					if q.z < 7.0:
						out.append(q)
		return out

	func sim(i: int, stick: Vector2, _a: bool, dt: float, gt: float, p: Dictionary) -> void:
		p["stun"] = maxf(0.0, float(p["stun"]) - dt)
		if not bool(p["alive"]):
			p["sink"] = float(p["sink"]) + dt
			p["big"] = false
			_bullets(p, dt, gt)
			return
		if gt < 0.0:
			p["hearts"] = 3
		var vx := lerpf(float(p["vx"]), clampf(stick.x, -1.0, 1.0) * 11.0, 1.0 - exp(-11.0 * dt))
		var x := float(p["x"]) + vx * dt
		if absf(x) > WIDE:
			x = signf(x) * WIDE
			vx = 0.0
		p["x"] = x
		p["vx"] = vx
		p["cool"] = float(p["cool"]) - dt
		p["triple"] = maxf(0.0, float(p["triple"]) - dt)
		var fire: bool = bool(p["hold"]) and gt > -0.4
		p["big"] = fire
		if fire and float(p["cool"]) <= 0.0:
			p["cool"] = EVERY
			for s in ([-9.0, 0.0, 9.0] if float(p["triple"]) > 0.0 else [0.0]):
				bullets.append([x, -1.4, s])
			tv.sound("tv_zap", 0.35, randf_range(0.94, 1.06))
		_bullets(p, dt, gt)
		if gt < 0.0:
			return
		# what's coming at you
		var k := first
		while float(foe(k)["t"]) < gt:
			if not gone.has(k):
				var q := foe_at(k, gt)
				var kind := int(foe(k)["kind"])
				if q.z > 8.0:
					if k == first:
						first += 1
				elif absf(q.z) < 1.3 and absf(q.x - x) < float(SIZE_OF[kind]) * (1.0 if kind == GIFT else 0.72) + 0.55:
					if kind == GIFT:
						_kill(k, gt, p, Color("#7df3ff"))
						tv.sound("tv_catch", 0.9)
						if int(p["hearts"]) < 3 and k % 2 == 0:
							p["hearts"] = int(p["hearts"]) + 1
						else:
							p["triple"] = 9.0
					elif float(p["stun"]) <= 0.0:
						_kill(k, gt, p, Color("#ff9a3a"), 0)
						_ouch(p)
			elif k == first:
				first += 1
			k += 1
		if float(p["stun"]) <= 0.0:
			for b in balls(gt):
				if absf(b.z) < 0.8 and absf(b.x - x) < 0.70:
					_ouch(p)
					break

	func _ouch(p: Dictionary) -> void:
		p["hearts"] = int(p["hearts"]) - 1
		p["stun"] = 1.7
		p["triple"] = 0.0
		shake = 1.0
		puff(Vector3(float(p["x"]), 0.2, 0), Color("#ffb03a"), 24, 9.0, 0.0)
		tv.sound("tv_boom", 0.9)
		if int(p["hearts"]) <= 0:
			p["alive"] = false
			p["sink"] = 0.0
			puff(Vector3(float(p["x"]), 0.2, 0), Color("#ff5a2a"), 40, 14.0, 0.0)
			tv.sound("tv_over", 0.8)

	func _kill(k: int, gt: float, p: Dictionary, color: Color, points := -1) -> void:
		gone[k] = gt
		p["got"].append(k)
		while (p["got"] as Array).size() > 24:
			p["got"].pop_front()
		p["score"] = int(p["score"]) + (int(POINTS[int(foe(k)["kind"])]) if points < 0 else points)
		puff(foe_at(k, gt), color, 20, 10.0, 0.0)

	func _bullets(p: Dictionary, dt: float, gt: float) -> void:
		var keep := []
		var n := boss_there(gt)
		var bp := boss_at(n, gt) if n >= 0 else Vector3.ZERO
		for b in bullets:
			b[0] = float(b[0]) + float(b[2]) * dt
			b[1] = float(b[1]) - BULLET * dt
			if float(b[1]) < -72.0:
				continue
			var hit := false
			var k := first
			while not hit and float(foe(k)["t"]) < gt:
				var kind := int(foe(k)["kind"])
				if not gone.has(k) and kind != GIFT:
					var q := foe_at(k, gt)
					if absf(q.x - float(b[0])) < float(SIZE_OF[kind]) + 0.25 and absf(q.z - float(b[1])) < float(SIZE_OF[kind]) + BULLET * dt * 0.6 + 0.4:
						hit = true
						hurt[k] = int(hurt.get(k, 0)) + 1
						flash[k] = gt
						if int(hurt[k]) >= int(HP[kind]):
							_kill(k, gt, p, [Color("#c9b8a8"), Color("#ff6ae0"), Color("#ff5a4a"), Color.WHITE][kind])
							tv.sound("tv_boom", 0.55, randf_range(1.0, 1.3))
				k += 1
			if not hit and n >= 0 and absf(bp.x - float(b[0])) < 4.0 and absf(bp.z + 1.0 - float(b[1])) < 2.2 + BULLET * dt * 0.6:
				hit = true
				boss_hit = gt
				p["vy"] = float(p["vy"]) + 1.0
				p["score"] = int(p["score"]) + 3
				puff(Vector3(float(b[0]), 0.4, bp.z + 2.2), Color("#ffe14a"), 3, 6.0, 0.0)
			if not hit:
				keep.append(b)
		bullets = keep
		_boss_check(gt)

	## Both players' hits on the boss together (how many each has ever landed is
	## told in "vy").
	func _boss_check(gt: float) -> void:
		var n := boss_there(gt)
		if n < 0:
			return
		var sum := float(tv.ps[0]["vy"]) + (float(tv.ps[1]["vy"]) if two else 0.0)
		if gt - boss_time(n) < 0.3:
			my_boss = int(sum)
		if sum - my_boss >= boss_hp(n):
			boss_gone[n] = gt
			var at := boss_at(n, gt)
			for k in range(5):
				puff(at + Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-1, 1)), [Color("#ff5a2a"), Color("#ffe14a"), Color("#ff6ae0")][k % 3], 18, 13.0, 0.0)
			shake = 1.6
			if tv.me >= 0 and bool(tv.ps[tv.me]["alive"]):
				tv.ps[tv.me]["score"] = int(tv.ps[tv.me]["score"]) + 200
				tv.ps[tv.me]["hearts"] = mini(3, int(tv.ps[tv.me]["hearts"]) + 1)
			tv.sound("tv_boom", 1.0, 0.6)
			tv.sound("tv_win", 0.7)

	## (It looks a second ahead, where everything's going to be, and takes the
	## way there that nothing's on; a new plan a few times a second.)
	func play(p: Dictionary, gt: float) -> Array:
		var x := float(p["x"])
		if gt < float(p.get("plan_t", -99.0)) + 0.06 and gt > float(p.get("plan_t", -99.0)) - 0.01:
			return [Vector2(clampf((float(p["plan"]) - x) * 2.4, -1.0, 1.0), 0), false]
		var want := x * 0.7
		var good := 99.0
		var soon := []
		var k := first
		while float(foe(k)["t"]) < gt:
			if not gone.has(k):
				var q := foe_at(k, gt + 0.25)
				var kind := int(foe(k)["kind"])
				var far := -q.z * (0.35 if kind == GIFT else 1.0)
				if q.z < -3.0 and far < good and q.z > -60.0:
					good = far
					want = q.x
				if kind != GIFT and q.z > -40.0:
					soon.append(k)
			k += 1
		var n := boss_there(gt)
		if n >= 0:
			want = boss_at(n, gt + 0.3).x
		# [how soon, where across, how near is too near]
		var bad := []
		for i in range(1, 13):
			var a := i * 0.08
			for b in balls(gt + a):
				if absf(b.z) < 1.9:
					bad.append([a, b.x, 1.02])
			for m in soon:
				var q := foe_at(m, gt + a)
				if absf(q.z) < 2.4:
					bad.append([a, q.x, float(SIZE_OF[int(foe(m)["kind"])]) * 0.72 + 0.80])
		var best := x
		var cost := 1e9
		for s in range(-11, 12):
			var tx := s * 0.48
			var c := absf(tx - want) * 0.5 + absf(tx - x) * 0.12
			for b in bad:
				var at := move_toward(x, tx, 9.0 * float(b[0]))
				var d := absf(at - float(b[1]))
				if d < float(b[2]):
					c += 30.0 + (float(b[2]) - d) * 25.0
			if c < cost:
				cost = c
				best = tx
		p["plan"] = best
		p["plan_t"] = gt
		return [Vector2(clampf((best - x) * 2.4, -1.0, 1.0), 0), false]

	func glide(p: Dictionary, dt: float, _gt: float) -> void:
		p["x"] = clampf(float(p["x"]) + float(p["vx"]) * dt, -WIDE, WIDE)
		if not bool(p["alive"]):
			p["sink"] = float(p["sink"]) + dt

	func took(_i: int, ids: Array) -> void:
		for k in ids:
			if not gone.has(int(k)) and int(k) < foes.size() + 40:
				gone[int(k)] = tv.gt
				puff(foe_at(int(k), tv.gt), Color("#ff9a3a"), 16, 9.0, 0.0)

	func verdict(ps: Array, gt: float) -> int:
		if not two:
			return 3 if not bool(ps[0]["alive"]) and float(ps[0]["sink"]) > 1.3 else -1
		if (not bool(ps[0]["alive"]) and not bool(ps[1]["alive"])) or gt > 180.0:
			var a := int(ps[0]["score"])
			var b := int(ps[1]["score"])
			return 2 if a == b else (0 if a > b else 1)
		return -1

	func headline(_p: Dictionary) -> String:
		return "GAME OVER"

	func pose(ps: Array, gt: float, dt: float, me: int) -> void:
		turn += dt
		shake = maxf(0.0, shake - dt * 2.2)
		for i in range(2):
			var p: Dictionary = ps[i]
			var s := ships[i]
			s.visible = (i == 0 or two) and bool(p["alive"]) and (float(p["stun"]) <= 0.0 or fmod(turn, 0.16) < 0.09)
			var come := 1.0 - smoothstep(-2.6, -0.9, gt)
			s.position = Vector3(float(p["x"]), 0.10 * sin(turn * 2.6 + i) - come * 1.5, come * 9.0)
			s.rotation = Vector3(0.0, -float(p["vx"]) * 0.018, -float(p["vx"]) * 0.062)
			(s.get_node("body/flame") as Node3D).scale = Vector3(1, 1, randf_range(0.7, 1.35))
		# somebody else's shots: only to look at
		their_cool -= dt
		var other := 1 if me != 1 else 0
		if (two or me < 0) and bool(ps[other if me >= 0 else 0]["big"]) and their_cool <= 0.0:
			their_cool = EVERY
			for i in ([other] if me >= 0 else ([0, 1] if two else [0])):
				if bool(ps[i]["big"]) and bool(ps[i]["alive"]):
					theirs.append([float(ps[i]["x"]), -1.4, i])
		var lists := [[], []]
		for b in bullets:
			lists[maxi(me, 0)].append(Transform3D(Basis(Vector3.UP, -float(b[2]) / BULLET), Vector3(float(b[0]), 0.0, float(b[1]))))
		var keep := []
		for b in theirs:
			b[1] = float(b[1]) - BULLET * dt
			if float(b[1]) > -60.0:
				keep.append(b)
				lists[int(b[2])].append(Transform3D(Basis.IDENTITY, Vector3(float(b[0]), 0.0, float(b[1]))))
		theirs = keep
		for i in range(2):
			_show_all(shot_mm[i], lists[i])
		var all := [[], [], [], []]
		var k := first
		while float(foe(k)["t"]) < gt:
			if not gone.has(k):
				var kind := int(foe(k)["kind"])
				var q := foe_at(k, gt)
				if q.z < 9.0:
					var b := Basis.IDENTITY
					match kind:
						ROCK:
							b = Basis.from_euler(Vector3(turn * 1.1 + k, turn * 0.7, k * 1.3)) * Basis.from_scale(Vector3.ONE * (0.95 + 0.25 * sin(k * 2.0)))
						SAUCER:
							b = Basis(Vector3.BACK, 0.22 * sin(turn * 3.0 + k)) * Basis(Vector3.RIGHT, 0.2)
						DART:
							b = Basis(Vector3.BACK, turn * 5.0 + k)
						GIFT:
							b = Basis(Vector3.UP, sin(turn * 2.5) * 0.7)
					if gt - float(flash.get(k, -9.0)) < 0.07:
						b = b * Basis.from_scale(Vector3.ONE * 1.25)
					all[kind].append(Transform3D(b * Basis.from_scale(Vector3.ONE * GROWN), q))
			k += 1
		for i in range(4):
			_show_all(mms[i], all[i])
		var bl := []
		for b in balls(gt):
			bl.append(Transform3D(Basis.from_scale(Vector3.ONE * (1.0 + 0.18 * sin(turn * 22.0))), b))
		_show_all(ball_mm, bl)
		if two and me != 0:
			_boss_check(gt)
		var n := boss_there(gt)
		boss.visible = n >= 0
		if n >= 0:
			boss.position = boss_at(n, gt)
			boss.rotation = Vector3(0.10, 0.16 * sin(turn * 1.3), 0.10 * sin(turn * 1.9))
			boss.scale = Vector3.ONE * (1.58 if gt - boss_hit < 0.05 else 1.5)
			(boss.get_node("ring") as Node3D).rotation.y = turn * 2.4
			if warned != n:
				warned = n
				tv.sound("tv_miss", 0.9, 0.6)
		var sl := []
		for q in star_at:
			sl.append(Transform3D(Basis.IDENTITY, Vector3(q.x, q.y, fposmod(q.z + turn * 46.0, 120.0) - 108.0)))
		_show_all(stars, sl)
		planet.rotation.y = turn * 0.05
		_bits_step(dt)
		var x := float(ps[maxi(me, 0)]["x"])
		var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.16
		cam.global_position = Vector3(x * 0.55, 3.7, 7.6) + j
		cam.look_at(Vector3(x * 0.42, 0.2, -13.0) + j, Vector3.UP)
		cam.fov = 58.0

	func paint(c: Control, ps: Array, gt: float, me: int, w: float, h: float) -> void:
		var p: Dictionary = ps[maxi(me, 0)]
		tv._text(c, str(int(ps[0]["score"])), Vector2(8, 24), 21, (COLORS[0] as Color).lightened(0.35))
		if two:
			tv._text(c, str(int(ps[1]["score"])), Vector2(8, 46), 21, (COLORS[1] as Color).lightened(0.25))
		else:
			tv._text(c, "BEST " + str(int(tv.best[1])), Vector2(8, 38), 10, Color("#ffd43b"), 0.0, 4)
		for k in range(3):
			tv._heart(c, Vector2(w - 16 - k * 20, 16), k < int(p["hearts"]))
		if float(p["triple"]) > 0.0:
			tv._text(c, "TRIPLE SHOT!", Vector2(w - 92, 38), 11, Color("#7df3ff"), 0.0, 4)
		var n := boss_there(gt)
		if n >= 0:
			var t := gt - boss_time(n)
			if t < 2.4 and fmod(t, 0.4) < 0.26:
				tv._text(c, "WARNING! BOSS!", Vector2(0, 82), 27, Color("#ff4d4d"), w, 8)
			var sum := float(ps[0]["vy"]) + (float(ps[1]["vy"]) if two else 0.0) - my_boss
			var left := clampf(1.0 - sum / boss_hp(n), 0.0, 1.0)
			c.draw_rect(Rect2(w * 0.5 - 62, 8, 124, 11), Color(0.06, 0.03, 0.12))
			c.draw_rect(Rect2(w * 0.5 - 60, 10, 120 * left, 7), Color("#ff3b6e"))
			tv._text(c, "BOSS", Vector2(w * 0.5 - 62, 30), 10, Color.WHITE, 124, 4)
		elif boss_gone.has(boss_no(gt)) and gt - float(boss_gone[boss_no(gt)]) < 2.2:
			tv._text(c, "BOSS DEFEATED! +200  +1 HEART", Vector2(0, 78), 17, Color("#8ce99a"), w, 8)


# ======================================================================== menu

class Menu extends World:
	var stands: Array[Node3D] = []

	func build() -> void:
		env.background_color = Color("#241056")
		env.fog_light_color = Color("#241056")
		env.fog_depth_begin = 12.0
		env.fog_depth_end = 40.0
		for i in range(2):
			var s := Node3D.new()
			s.position = Vector3(-1.75 if i == 0 else 1.75, 0, 0)
			add_child(s)
			stands.append(s)
			var st := GiftLooks._st()
			GiftLooks.add(st, GiftLooks.can(1.02, 0.14, 24), GiftLooks.at(Vector3(0, -0.10, 0)), Color("#5b35c9"))
			GiftLooks.add(st, GiftLooks.can(1.10, 0.05, 24), GiftLooks.at(Vector3(0, -0.16, 0)), Color("#ffd43b"))
			s.add_child(GiftLooks.node(st.commit(), TVWorlds._mat(0.4)))
		var k := TVWorlds.kart(0)
		k.scale = Vector3.ONE * 0.80
		stands[0].add_child(k)
		var sh := TVWorlds.ship(0)
		sh.scale = Vector3.ONE * 0.74
		sh.position.y = 0.52
		stands[1].add_child(sh)
		cam.fov = 42.0
		cam.position = Vector3(0, 1.75, 7.0)
		cam.basis = Basis.looking_at(Vector3(0, 0.42, 0) - cam.position, Vector3.UP)

	func pose(_ps: Array, _gt: float, dt: float, _me: int) -> void:
		turn += dt
		_bits_step(dt)
		for i in range(2):
			var on: bool = tv.game == i
			stands[i].scale = Vector3.ONE * lerpf(stands[i].scale.x, 1.16 if on else 0.80, minf(1.0, dt * 10.0))
			stands[i].rotation.y += dt * (1.5 if on else 0.35)
			stands[i].position.y = 0.05 + absf(sin(turn * 3.0)) * 0.08 if on else 0.0
