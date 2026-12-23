class_name TVWorlds
extends RefCounted
## (build 84) The two games on the vents' TV, played with the 64 CONTROLLER,
## made of simple shapes like the games from back then:
##   PICKLE CATCH  run under the falling pickles with your jar (A jumps); red
##                 peppers are bad. Two players: first to 20 wins. Alone: three
##                 hearts, and every pickle you miss costs one.
##   SHROOM HOP    you hop from mushroom to mushroom over the lava, steer with
##                 the stick; from a pink one press A for a BIG hop over the
##                 gap. Two players: first to fall loses. Alone: how far?
##
## What falls (or where the mushrooms are) comes from a number (the seed), so
## it's the same on everyone's screen. Everybody's own game moves their own
## player; the rest is told (TVGames).

const GOAL := 20
const HEARTS := 3
const COLORS := [Color("#9b5cff"), Color("#58d05a")]
const NAMES := ["PLAYER 1", "PLAYER 2"]


## A player as a game starts.
static func fresh(i: int, two: bool) -> Dictionary:
	return {"x": (-1.4 if i == 0 else 1.4) if two else 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "score": 0, "hearts": HEARTS, "alive": true,
		"stun": 0.0, "row": 0, "big": false, "want": -9.0, "got": [], "sink": 0.0, "squash": 0.0}


## (self-test and pictures) A robot that plays with just the stick and A:
## [stick, press A?].
static func robot(w: World, p: Dictionary, gt: float) -> Array:
	if w is Catch:
		# under the next pickle to land
		var c := w as Catch
		for k in range(c.first, c.first + 16):
			var it := c.item(k)
			if not c.gone.has(k) and int(it["kind"]) != 1 and c.height(k, gt) > 1.1:
				return [Vector2(clampf((float(it["x"]) - float(p["x"])) * 3.0, -1.0, 1.0), 0), false]
	elif w is Hop:
		# toward the mushroom you land on next; A before a gap
		var h := w as Hop
		var to := int(p["row"]) + (2 if bool(p["big"]) else 1)
		var rw := h.row(to)
		h.row(to + 1)
		var x := 0.0
		if not (rw["caps"] as Array).is_empty():
			x = Hop.cap_x(rw["caps"][0], float(rw["t"])) - float(p["x"])
		var left := float(rw["t"]) - gt
		return [Vector2(clampf(x * 4.0, -1.0, 1.0), 0), bool(rw["spring"]) and left < 0.15 and left > 0.0]
	return [Vector2.ZERO, false]


# ===================================================================== models

static func _mat(emit := 0.0) -> StandardMaterial3D:
	var m := Level.lambert(Color.WHITE, true)
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = Color(emit, emit, emit)
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	return m


## A little fuzz, looking along +Z, feet on the ground.
static func fuzz(color: Color) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "body"
	root.add_child(body)
	var st := GiftLooks._st()
	GiftLooks.add(st, GiftLooks.ball(0.44, 12), GiftLooks.at(Vector3(0, 0.50, 0)), color)
	for sg in [-1.0, 1.0]:
		GiftLooks.add(st, GiftLooks.ball(0.115, 8), Transform3D(Basis.from_scale(Vector3(1, 1.25, 0.6)), Vector3(0.155 * sg, 0.60, 0.385)), Color.WHITE)
		GiftLooks.add(st, GiftLooks.ball(0.062, 8), Transform3D(Basis.from_scale(Vector3(1, 1.25, 0.5)), Vector3(0.145 * sg, 0.59, 0.448)), Color("#150b20"))
		GiftLooks.add(st, GiftLooks.ball(0.13, 8), Transform3D(Basis.from_scale(Vector3(1, 0.65, 1.35)), Vector3(0.18 * sg, 0.08, 0.07)), color.darkened(0.35))
	GiftLooks.add(st, GiftLooks.ball(0.07, 8), Transform3D(Basis.from_scale(Vector3(1.3, 0.7, 0.4)), Vector3(0, 0.40, 0.425)), Color("#3a0d1c"))
	body.add_child(GiftLooks.node(st.commit(), _mat()))
	for sg in [-1.0, 1.0]:
		var h := GiftLooks._st()
		GiftLooks.add(h, GiftLooks.ball(0.125, 8), Transform3D.IDENTITY, color.lightened(0.08))
		var hn := GiftLooks.node(h.commit(), _mat(), Vector3(0.50 * sg, 0.46, 0.08))
		hn.name = "hand0" if sg < 0.0 else "hand1"
		body.add_child(hn)
	return root


## The jar over your head: see-through, filling up green as you catch.
static func jar() -> Node3D:
	var root := Node3D.new()
	var gl := Level.lambert(Color(0.75, 0.93, 1.0, 0.36))
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.cull_mode = BaseMaterial3D.CULL_DISABLED
	root.add_child(GiftLooks.node(GiftLooks.can(0.40, 0.62, 12), gl, Vector3(0, 0.31, 0)))
	var st := GiftLooks._st()
	var rim := TorusMesh.new()
	rim.inner_radius = 0.37
	rim.outer_radius = 0.45
	rim.rings = 14
	rim.ring_segments = 5
	GiftLooks.add(st, rim, GiftLooks.at(Vector3(0, 0.62, 0)), Color("#dfe6ec"))
	GiftLooks.add(st, GiftLooks.can(0.41, 0.05, 12), GiftLooks.at(Vector3(0, 0.025, 0)), Color("#c3ccd4"))
	root.add_child(GiftLooks.node(st.commit(), _mat()))
	var fill := GiftLooks.node(GiftLooks.can(0.35, 1.0, 12), Level.lambert(Color("#69b52b")), Vector3(0, 0.05, 0))
	fill.name = "fill"
	root.add_child(fill)
	return root


static func pickle(gold := false) -> ArrayMesh:
	var st := GiftLooks._st()
	var c := Color("#ffd12e") if gold else Color("#5ea823")
	var d := Color("#fff0a0") if gold else Color("#8fd14a")
	for k in range(5):
		var q := (k - 2) * 0.115
		GiftLooks.add(st, GiftLooks.ball(0.155 - absf(k - 2) * 0.018, 8), GiftLooks.at(Vector3(0.05 - q * q * 0.9, q, 0)), c)
	for k in range(9):
		var a := k * 2.4
		GiftLooks.add(st, GiftLooks.ball(0.03, 5), GiftLooks.at(Vector3(cos(a) * 0.145 + 0.02, (k - 4) * 0.055, sin(a) * 0.145)), d)
	return st.commit()


static func pepper() -> ArrayMesh:
	var st := GiftLooks._st()
	for k in range(6):
		GiftLooks.add(st, GiftLooks.ball(0.15 - k * 0.022, 8), GiftLooks.at(Vector3(k * k * 0.012, 0.16 - k * 0.10, 0)), Color("#e8261c").lerp(Color("#ff6a3a"), k / 7.0))
	GiftLooks.add(st, GiftLooks.can(0.10, 0.06, 7, 0.05), GiftLooks.at(Vector3(0, 0.30, 0)), Color("#2f9e44"))
	GiftLooks.add(st, GiftLooks.can(0.025, 0.14, 5), GiftLooks.at(Vector3(0.02, 0.38, 0), Basis(Vector3.BACK, -0.3)), Color("#2f9e44"))
	return st.commit()


## A mushroom to land on: its top at 0.
static func cap(color: Color) -> ArrayMesh:
	var st := GiftLooks._st()
	var r := Hop.CAP_R
	GiftLooks.add(st, GiftLooks.ball(1.0, 14), Transform3D(Basis.from_scale(Vector3(r, 0.34, r)), Vector3(0, -0.30, 0)), color)
	GiftLooks.add(st, GiftLooks.can(r * 0.94, 0.05, 14, r * 0.80), GiftLooks.at(Vector3(0, -0.40, 0)), Color("#f3dcc0"))
	GiftLooks.add(st, GiftLooks.can(0.26, 1.5, 9, 0.20), GiftLooks.at(Vector3(0, -1.12, 0)), Color("#e6cfae"))
	for k in range(6):
		var a := k * 1.05 + 0.3
		var q := 0.52 if k % 2 == 0 else 0.30
		var y := 0.34 * sqrt(maxf(0.0, 1.0 - q * q / (r * r))) - 0.30
		GiftLooks.add(st, GiftLooks.ball(0.10 if k % 2 == 0 else 0.13, 7), Transform3D(Basis.from_scale(Vector3(1, 0.35, 1)), Vector3(cos(a) * q, y, sin(a) * q)), Color("#fff6ec"))
	return st.commit()


## Many of the same thing in one go.
static func many(mesh: Mesh, n: int, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-60, -20, -4000), Vector3(120, 60, 4100))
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
	var fuzzes: Array[Node3D] = []
	var shades: MultiMeshInstance3D
	## little bits flying about: [place, speed, seconds left]
	var bits: Array = []
	var bit_mm: MultiMeshInstance3D
	var turn := 0.0

	func setup(p_tv, p_cam: Camera3D, p_env: Environment) -> void:
		tv = p_tv
		cam = p_cam
		env = p_env
		for i in range(2):
			var f := TVWorlds.fuzz(COLORS[i])
			add_child(f)
			fuzzes.append(f)
		var disc := GiftLooks.can(0.40, 0.01, 12)
		shades = TVWorlds.many(disc, 40, TVWorlds.shadow_mat())
		add_child(shades)
		var bm := TVWorlds.many(GiftLooks.ball(0.07, 5), 60, null)
		bm.multimesh.visible_instance_count = 0
		bm.multimesh.instance_count = 0
		bm.multimesh.use_colors = true
		bm.multimesh.instance_count = 60
		var m := Level.unshaded(Color.WHITE)
		m.vertex_color_use_as_albedo = true
		bm.material_override = m
		add_child(bm)
		bit_mm = bm
		build()

	func build() -> void:
		pass

	func begin(p_seed: int, p_two: bool) -> void:
		rng.seed = p_seed
		two = p_two
		bits.clear()

	func puff(p: Vector3, color: Color, n: int, speed: float) -> void:
		for k in range(n):
			if bits.size() >= 60:
				bits.pop_front()
			var a := randf() * TAU
			bits.append([p, Vector3(cos(a) * randf(), randf_range(0.5, 1.3), sin(a) * randf()) * speed, randf_range(0.35, 0.7), color])

	func _bits_step(dt: float) -> void:
		var mm := bit_mm.multimesh
		var keep := []
		for b in bits:
			b[2] = float(b[2]) - dt
			if float(b[2]) <= 0.0:
				continue
			b[1] = (b[1] as Vector3) + Vector3(0, -9.0 * dt, 0)
			b[0] = (b[0] as Vector3) + (b[1] as Vector3) * dt
			keep.append(b)
		bits = keep
		mm.visible_instance_count = bits.size()
		for k in range(bits.size()):
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * minf(1.0, float(bits[k][2]) * 3.0)), bits[k][0]))
			mm.set_instance_color(k, bits[k][3])

	## Moves one player (yours). p: how they are; a: A was just pressed.
	func sim(_i: int, _stick: Vector2, _a: bool, _dt: float, _gt: float, _p: Dictionary) -> void:
		pass

	## Is it over? -1 no, 0 or 1 that player wins, 2 a draw, 3 the end (alone).
	func verdict(_ps: Array, _gt: float) -> int:
		return -1

	## Puts everything where it is now.
	func pose(_ps: Array, _gt: float, _dt: float, _me: int) -> void:
		pass


# =============================================================== PICKLE CATCH

class Catch extends World:
	const HALF := 4.3
	const TOP := 6.8
	const SPEED := 7.6
	const MOUTH := 1.50
	var items: Array = []
	var gone := {}
	var last_x := 0.0
	var next_t := 0.7
	## the first one that could still be in the air; the first not judged yet
	var first := 0
	var judged := 0
	var falling: Array[MultiMeshInstance3D] = []
	var jars: Array[Node3D] = []

	func build() -> void:
		env.background_color = Color("#6fc3ff")
		env.fog_light_color = Color("#a9dcff")
		env.fog_depth_begin = 14.0
		env.fog_depth_end = 46.0
		for m in [TVWorlds.pickle(), TVWorlds.pepper(), TVWorlds.pickle(true)]:
			var mi := TVWorlds.many(m, 20, TVWorlds._mat(0.25))
			add_child(mi)
			falling.append(mi)
		var st := GiftLooks._st()
		# a checkered wooden stage
		for i in range(12):
			for j in range(4):
				GiftLooks.add(st, GiftLooks.box(Vector3(1.0, 0.3, 1.0)), GiftLooks.at(Vector3(i - 5.5, -0.155, j - 2.2)), Color("#f2c078") if (i + j) % 2 == 0 else Color("#d9964a"))
		GiftLooks.add(st, GiftLooks.box(Vector3(12.3, 0.55, 0.22)), GiftLooks.at(Vector3(0, -0.32, 1.40)), Color("#8a5226"))
		# hills, trees and clouds behind
		for h in [[-11.0, -14.0, 7.5, 5.0], [2.0, -19.0, 11.0, 6.5], [13.0, -13.0, 7.0, 4.2], [-3.0, -11.0, 6.0, 2.6]]:
			GiftLooks.add(st, GiftLooks.ball(1.0, 12), Transform3D(Basis.from_scale(Vector3(h[2], h[3], 4.0)), Vector3(h[0], -1.2, h[1])), Color("#46b04a").lerp(Color("#7bd36a"), rng.randf()))
		GiftLooks.add(st, GiftLooks.box(Vector3(60, 0.2, 30)), GiftLooks.at(Vector3(0, -1.0, -14)), Color("#4fbb52"))
		for t in [Vector3(-7.4, 0, -4.5), Vector3(7.6, 0, -4.0), Vector3(-9.6, 0, -8.0), Vector3(10.0, 0, -8.5)]:
			GiftLooks.add(st, GiftLooks.can(0.22, 1.8, 7), GiftLooks.at(t + Vector3(0, 0.0, 0)), Color("#8a5a33"))
			for k in range(3):
				GiftLooks.add(st, GiftLooks.can(1.35 - k * 0.32, 1.3, 8, 0.05), GiftLooks.at(t + Vector3(0, 1.3 + k * 0.75, 0)), Color("#2f9a44").lightened(k * 0.07))
		for c in [Vector3(-6, 6.2, -12), Vector3(5.5, 7.4, -15), Vector3(0.5, 5.4, -17)]:
			for k in range(3):
				GiftLooks.add(st, GiftLooks.ball(1.0, 8), Transform3D(Basis.from_scale(Vector3(1.5, 0.7, 0.8)), c + Vector3((k - 1) * 1.2, 0.25 if k == 1 else 0.0, 0)), Color.WHITE)
		add_child(GiftLooks.node(st.commit(), TVWorlds._mat()))
		for i in range(2):
			var j := TVWorlds.jar()
			(fuzzes[i].get_node("body") as Node3D).add_child(j)
			j.position = Vector3(0, 0.92, 0)
			jars.append(j)
		cam.fov = 47.0
		cam.position = Vector3(0, 3.15, 9.7)
		cam.basis = Basis.looking_at(Vector3(0, 2.75, 0) - cam.position, Vector3.UP)

	func begin(p_seed: int, p_two: bool) -> void:
		super(p_seed, p_two)
		items.clear()
		gone.clear()
		last_x = 0.0
		next_t = 0.7
		first = 0
		judged = 0

	func item(i: int) -> Dictionary:
		while items.size() <= i:
			var n := items.size()
			var k := clampf(n / 75.0, 0.0, 1.0)
			var gap := lerpf(0.98, 0.50, k) * (0.72 if two else 1.0)
			var v := lerpf(3.2, 5.2, k)
			var kind := 0
			var r := rng.randf()
			var w := rng.randf_range(-1.0, 1.0)
			if n > 5:
				if r < 0.08:
					kind = 2
				elif r < 0.08 + lerpf(0.13, 0.23, k):
					kind = 1
			var x := 0.0
			if kind == 1:
				# (never right on top of the pickle you're after)
				x = w * (HALF - 0.3)
				if absf(x - last_x) < 1.35:
					x = last_x + (1.35 if last_x < 0.0 else -1.35) * (1.0 + absf(w) * 0.5)
			else:
				# (always near enough to the last one to get there)
				x = last_x + w * minf(SPEED * gap * 0.66, 4.6)
				if absf(x) > HALF - 0.25:
					x = signf(x) * (HALF - 0.25) * 2.0 - x
				last_x = x
			if kind == 2:
				v *= 1.25
			items.append({"t": next_t, "x": clampf(x, -HALF, HALF), "v": v, "kind": kind, "spin": w * PI})
			next_t += gap
		return items[i]

	func height(i: int, gt: float) -> float:
		var it := item(i)
		return TOP - float(it["v"]) * (gt - float(it["t"]))

	func sim(i: int, stick: Vector2, a: bool, dt: float, gt: float, p: Dictionary) -> void:
		var jump := a
		var sx := stick.x
		if float(p["stun"]) > 0.0:
			p["stun"] = float(p["stun"]) - dt
			sx = 0.0
			jump = false
		p["vx"] = move_toward(float(p["vx"]), sx * SPEED, dt * 70.0)
		p["x"] = clampf(float(p["x"]) + float(p["vx"]) * dt, -HALF, HALF)
		if jump and float(p["y"]) <= 0.0:
			p["vy"] = 7.4
			tv.sound("tv_jump", 0.5)
		p["vy"] = float(p["vy"]) - 20.0 * dt
		p["y"] = maxf(0.0, float(p["y"]) + float(p["vy"]) * dt)
		if float(p["y"]) <= 0.0:
			p["vy"] = maxf(0.0, float(p["vy"]))
		if gt < 0.0:
			return
		var k := first
		while float(item(k)["t"]) <= gt:
			if not gone.has(k):
				var it := item(k)
				var y := height(k, gt)
				var m := float(p["y"]) + MOUTH
				if absf(float(it["x"]) - float(p["x"])) < 0.60 and y < m + 0.16 and y > m - 0.60:
					_caught(i, k, int(it["kind"]), p, Vector3(float(it["x"]), y, 0))
			k += 1

	func _caught(i: int, k: int, kind: int, p: Dictionary, at: Vector3) -> void:
		gone[k] = i
		var got: Array = p["got"]
		got.append(k)
		while got.size() > 10:
			got.pop_front()
		if kind == 1:
			p["stun"] = 0.75
			if two:
				p["score"] = maxi(0, int(p["score"]) - 2)
			else:
				p["hearts"] = int(p["hearts"]) - 1
			tv.sound("tv_miss", 0.8)
			puff(at, Color("#ff5a2a"), 12, 2.6)
		else:
			p["score"] = int(p["score"]) + (3 if kind == 2 else 1)
			p["squash"] = 1.0
			tv.sound("tv_catch", 0.7, 1.25 if kind == 2 else 1.0)
			puff(at, Color("#ffe066") if kind == 2 else Color("#a9e34b"), 7, 2.0)

	## (from the others) what someone caught
	func took(i: int, ids: Array) -> void:
		for k in ids:
			if not gone.has(k) and k < items.size() + 40:
				gone[k] = i
				var it := item(k)
				var bad: bool = int(it["kind"]) == 1
				tv.sound("tv_miss" if bad else "tv_catch", 0.5)
				puff(Vector3(float(it["x"]), MOUTH, 0), Color("#ff5a2a") if bad else Color("#a9e34b"), 7, 2.0)

	## What hit the ground (alone, a missed pickle costs a heart).
	func land(ps: Array, gt: float, mine: bool) -> void:
		while float(item(judged)["t"]) <= gt and height(judged, gt) < 0.16:
			if not gone.has(judged):
				var it := item(judged)
				var kind := int(it["kind"])
				puff(Vector3(float(it["x"]), 0.1, 0), [Color("#74b816"), Color("#ff5a2a"), Color("#ffd43b")][kind], 8, 2.2)
				if kind == 0 and not two:
					tv.sound("tv_miss", 0.5, 0.8)
					if mine:
						ps[0]["hearts"] = int(ps[0]["hearts"]) - 1
			judged += 1

	func verdict(ps: Array, gt: float) -> int:
		if gt < 0.0:
			return -1
		if not two:
			return 3 if int(ps[0]["hearts"]) <= 0 else -1
		var a := int(ps[0]["score"])
		var b := int(ps[1]["score"])
		if maxi(a, b) < GOAL:
			return -1
		return 2 if a == b else (0 if a > b else 1)

	func pose(ps: Array, gt: float, dt: float, _me: int) -> void:
		turn += dt
		_bits_step(dt)
		var n := [0, 0, 0]
		var sh := 0
		while gt >= 0.0 and float(item(first)["t"]) + (TOP + 1.0) / float(item(first)["v"]) < gt:
			first += 1
		var k := first
		while gt >= 0.0 and float(item(k)["t"]) <= gt:
			if not gone.has(k):
				var it := item(k)
				var y := height(k, gt)
				var kind := int(it["kind"])
				if y > 0.1 and n[kind] < 20:
					var b := Basis(Vector3(0.3, 0.2, 1.0).normalized(), float(it["spin"]) + turn * 3.0) * Basis.from_scale(Vector3.ONE * 1.25)
					falling[kind].multimesh.set_instance_transform(n[kind], Transform3D(b, Vector3(float(it["x"]), y, 0)))
					n[kind] += 1
					if sh < 38:
						shades.multimesh.set_instance_transform(sh, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(1.0, 0.35, clampf(y / TOP, 0.0, 1.0))), Vector3(float(it["x"]), 0.02, 0)))
						sh += 1
			k += 1
		for q in range(3):
			falling[q].multimesh.visible_instance_count = n[q]
		for i in range(2):
			var f := fuzzes[i]
			f.visible = i == 0 or two
			if not f.visible:
				continue
			var p: Dictionary = ps[i]
			var run := clampf(absf(float(p["vx"])) / SPEED, 0.0, 1.0)
			var bob := absf(sin(turn * 13.0 + i)) * 0.09 * run if float(p["y"]) <= 0.0 else 0.0
			f.position = Vector3(float(p["x"]), float(p["y"]) + bob, 0.12 * i)
			f.rotation.y = lerp_angle(f.rotation.y, clampf(float(p["vx"]) / SPEED, -1.0, 1.0) * 0.85, minf(1.0, dt * 14.0))
			f.rotation.z = sin(turn * 40.0) * 0.12 if float(p["stun"]) > 0.0 else -float(p["vx"]) / SPEED * 0.10
			p["squash"] = maxf(0.0, float(p["squash"]) - dt * 5.0)
			var s := float(p["squash"]) * 0.16
			var body := f.get_node("body") as Node3D
			body.scale = Vector3(1.0 + s * 0.6, 1.0 - s, 1.0 + s * 0.6)
			(body.get_node("hand0") as Node3D).position = Vector3(-0.44, 1.02, 0.06)
			(body.get_node("hand1") as Node3D).position = Vector3(0.44, 1.02, 0.06)
			var full := clampf(float(p["score"]) / GOAL, 0.0, 1.0)
			var fill := jars[i].get_node("fill") as Node3D
			fill.visible = full > 0.0
			fill.scale.y = maxf(0.02, 0.54 * full)
			fill.position.y = 0.05 + 0.27 * full
			shades.multimesh.set_instance_transform(sh, Transform3D(Basis.from_scale(Vector3(1.15, 1, 0.9)), Vector3(float(p["x"]), 0.021, 0)))
			sh += 1
		shades.multimesh.visible_instance_count = sh


# ================================================================= SHROOM HOP

const LAVA := """
shader_type spatial;
render_mode unshaded;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = floor(w.xz * 3.0) / 3.0;
	float a = sin(p.x * 1.3 + TIME * 0.7 + sin(p.y * 0.9)) + sin(p.y * 1.1 - TIME * 0.5 + sin(p.x * 1.7 + TIME * 0.3));
	float b = sin(p.x * 2.9 - TIME * 0.9 + p.y) * 0.5;
	float k = clamp((a + b) * 0.25 + 0.5, 0.0, 1.0);
	vec3 c = mix(vec3(0.55, 0.04, 0.0), vec3(1.0, 0.30, 0.02), smoothstep(0.2, 0.65, k));
	ALBEDO = mix(c, vec3(1.0, 0.86, 0.25), smoothstep(0.78, 0.95, k));
}
"""


class Hop extends World:
	const D := 2.8
	const LANE := 1.8
	const CAP_R := 0.86
	const SIDE := 2.75
	const LAVA_Y := -1.55
	var rows: Array = []
	var lane := 0
	var last_gap := false
	var next_t := 0.0
	var reds: MultiMeshInstance3D
	var pinks: MultiMeshInstance3D
	var signs: Array[Label3D] = []
	var lava: MeshInstance3D
	var rocks: MultiMeshInstance3D
	var hill: Node3D
	var over_at := -1.0
	var cam_x := 0.0

	func build() -> void:
		env.background_color = Color("#3a1030")
		env.fog_light_color = Color("#5a1430")
		env.fog_depth_begin = 16.0
		env.fog_depth_end = 44.0
		reds = TVWorlds.many(TVWorlds.cap(Color("#e03131")), 40, TVWorlds._mat(0.22))
		pinks = TVWorlds.many(TVWorlds.cap(Color("#ff6bd0")), 16, TVWorlds._mat(0.45))
		add_child(reds)
		add_child(pinks)
		for i in range(4):
			var l := Label3D.new()
			l.text = "A"
			l.font = tv.font
			l.font_size = 64
			l.pixel_size = 0.012
			l.modulate = Color.WHITE
			l.outline_modulate = Color("#1f3fbf")
			l.outline_size = 34
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.visible = false
			add_child(l)
			signs.append(l)
		lava = MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(70, 80)
		lava.mesh = pm
		var lm := ShaderMaterial.new()
		lm.shader = Shader.new()
		lm.shader.code = LAVA
		lava.material_override = lm
		add_child(lava)
		var st := GiftLooks._st()
		GiftLooks.add(st, GiftLooks.can(1.0, 5.0, 6, 0.35), GiftLooks.at(Vector3(0, 1.0, 0)), Color("#4a2230"))
		GiftLooks.add(st, GiftLooks.can(0.7, 3.0, 6, 0.2), GiftLooks.at(Vector3(0.9, 0.2, 0.5)), Color("#3a1a28"))
		rocks = TVWorlds.many(st.commit(), 16, TVWorlds._mat(0.15))
		add_child(rocks)
		# a volcano far away
		hill = Node3D.new()
		add_child(hill)
		var v := GiftLooks._st()
		GiftLooks.add(v, GiftLooks.can(13.0, 11.0, 12, 2.6), GiftLooks.at(Vector3(0, 3.0, 0)), Color("#50202e"))
		GiftLooks.add(v, GiftLooks.can(2.7, 0.7, 12, 2.5), GiftLooks.at(Vector3(0, 8.6, 0)), Color("#ff7b1c"))
		var vm := Level.unshaded(Color.WHITE)
		vm.vertex_color_use_as_albedo = true
		vm.disable_fog = true
		hill.add_child(GiftLooks.node(v.commit(), vm))
		for f in fuzzes:
			f.rotation.y = PI
		cam.fov = 60.0

	func begin(p_seed: int, p_two: bool) -> void:
		super(p_seed, p_two)
		rows.clear()
		lane = 0
		last_gap = false
		next_t = 0.0
		over_at = -1.0
		cam_x = 0.0

	func row(k: int) -> Dictionary:
		while rows.size() <= k:
			var n := rows.size()
			var q := clampf(n / 80.0, 0.0, 1.0)
			var tt := lerpf(0.86, 0.50, q)
			var gap := n > 7 and not last_gap and rng.randf() < lerpf(0.12, 0.25, clampf(n / 60.0, 0.0, 1.0))
			var step := rng.randi_range(-1, 1)
			var more := rng.randf()
			var other := rng.randi_range(0, 1)
			var sway := rng.randf()
			var caps := []
			if n == 0:
				caps = [[-LANE, 0.0, 0.0], [0.0, 0.0, 0.0], [LANE, 0.0, 0.0]]
			elif not gap:
				lane = clampi(lane + step, -1, 1)
				# (some drift from side to side later on)
				caps.append([lane * LANE, 0.55 if n > 24 and sway < 0.30 else 0.0, sway * 40.0])
				if more < lerpf(0.85, 0.22, clampf(n / 45.0, 0.0, 1.0)):
					var o := [-1, 0, 1]
					o.erase(lane)
					caps.append([o[other] * LANE, 0.0, 0.0])
			if gap:
				rows[n - 1]["spring"] = true
			last_gap = gap
			rows.append({"t": next_t, "T": tt, "gap": gap, "caps": caps, "spring": false})
			next_t += tt
		return rows[k]

	static func cap_x(c: Array, t: float) -> float:
		return float(c[0]) + float(c[1]) * sin(t * 1.9 + float(c[2]))

	## How many rows along everyone is by then.
	func along(gt: float) -> float:
		if gt <= 0.0:
			return 0.0
		var k := 0
		row(1)
		while float(row(k + 1)["t"]) <= gt:
			k += 1
		return k + (gt - float(rows[k]["t"])) / float(rows[k]["T"])

	func on_cap(k: int, x: float, t: float) -> bool:
		for c in row(k)["caps"]:
			if absf(cap_x(c, t) - x) < CAP_R * 0.92:
				return true
		return false

	func sim(i: int, stick: Vector2, a: bool, dt: float, gt: float, p: Dictionary) -> void:
		if not bool(p["alive"]):
			p["sink"] = float(p["sink"]) + dt
			p["y"] = 0.0
			return
		if gt < 0.0:
			return
		var r := int(p["row"])
		var here := row(r)
		p["vx"] = move_toward(float(p["vx"]), stick.x * LANE * 1.55 / float(here["T"]), dt * 60.0)
		p["x"] = clampf(float(p["x"]) + float(p["vx"]) * dt, -SIDE, SIDE)
		if a:
			p["want"] = gt
			# (a bit late still counts)
			if not bool(p["big"]) and r > 0 and gt - float(here["t"]) < 0.17:
				_big(p)
		var to := r + (2 if bool(p["big"]) else 1)
		while bool(p["alive"]) and gt >= float(row(to)["t"]):
			var t1 := float(row(to)["t"])
			if not on_cap(to, float(p["x"]), t1):
				p["alive"] = false
				p["sink"] = 0.0
				tv.sound("tv_over", 0.9)
				puff(Vector3(float(p["x"]), LAVA_Y + 0.2, -D * to), Color("#ffb02e"), 22, 4.2)
				return
			r = to
			p["row"] = r
			p["score"] = r
			p["squash"] = 1.0
			p["big"] = false
			if gt - float(p["want"]) < 0.36:
				_big(p)
			else:
				tv.sound("tv_blip", 0.45, 0.85 + 0.05 * (r % 5))
			puff(Vector3(float(p["x"]), 0.05, -D * r), Color("#fff3d6"), 4, 1.3)
			to = r + (2 if bool(p["big"]) else 1)
		var t0 := float(row(int(p["row"]))["t"])
		var f := clampf((gt - t0) / maxf(0.01, float(row(to)["t"]) - t0), 0.0, 1.0)
		p["y"] = 4.0 * (2.3 if bool(p["big"]) else 0.95) * f * (1.0 - f)

	func _big(p: Dictionary) -> void:
		p["big"] = true
		p["want"] = -9.0
		tv.sound("tv_jump", 0.8)

	func verdict(ps: Array, gt: float) -> int:
		if gt < 0.0:
			return -1
		var down: bool = not bool(ps[0]["alive"]) or (two and not bool(ps[1]["alive"]))
		if not down:
			over_at = -1.0
			return -1
		if over_at < 0.0:
			over_at = gt
		# (a moment for the other one's news to get here)
		if gt - over_at < (0.75 if two else 1.0):
			return -1
		if not two:
			return 3
		var a: bool = ps[0]["alive"]
		var b: bool = ps[1]["alive"]
		if a != b:
			return 0 if a else 1
		var sa := int(ps[0]["score"])
		var sb := int(ps[1]["score"])
		return 2 if sa == sb else (0 if sa > sb else 1)

	func pose(ps: Array, gt: float, dt: float, me: int) -> void:
		turn += dt
		_bits_step(dt)
		var s := along(gt)
		var z := -D * s
		var k0 := maxi(0, int(s) - 2)
		var nr := 0
		var np := 0
		var ns := 0
		var sh := 0
		for l in signs:
			l.visible = false
		for k in range(k0, k0 + 15):
			var rw := row(k)
			row(k + 1)
			for c in rw["caps"]:
				var x := cap_x(c, gt)
				var pop := 0.0
				var xf := Transform3D(Basis.IDENTITY, Vector3(x, pop, -D * k))
				if bool(rw["spring"]):
					if np < 16:
						pinks.multimesh.set_instance_transform(np, xf)
						np += 1
					if ns < signs.size() and k >= int(s):
						signs[ns].visible = true
						signs[ns].position = Vector3(x, 1.0 + 0.10 * sin(turn * 5.0), -D * k)
						ns += 1
				elif nr < 40:
					reds.multimesh.set_instance_transform(nr, xf)
					nr += 1
		reds.multimesh.visible_instance_count = nr
		pinks.multimesh.visible_instance_count = np
		var look := 0.0
		var many := 0
		for i in range(2):
			var f := fuzzes[i]
			f.visible = i == 0 or two
			if not f.visible:
				continue
			var p: Dictionary = ps[i]
			var body := f.get_node("body") as Node3D
			p["squash"] = maxf(0.0, float(p["squash"]) - dt * 6.0)
			var sq := float(p["squash"]) * 0.25
			body.scale = Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
			var up := clampf(float(p["y"]), 0.0, 1.0)
			(body.get_node("hand0") as Node3D).position = Vector3(-0.52, 0.42 + 0.45 * up, 0.06)
			(body.get_node("hand1") as Node3D).position = Vector3(0.52, 0.42 + 0.45 * up, 0.06)
			if bool(p["alive"]):
				f.position = Vector3(float(p["x"]), float(p["y"]), z)
				f.rotation = Vector3(0, PI - float(p["vx"]) * 0.07, 0)
				p["zfall"] = z
				if float(p["y"]) < 2.4:
					var under := int(roundf(s))
					if on_cap(under, float(p["x"]), gt) and sh < 38:
						shades.multimesh.set_instance_transform(sh, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(1.0, 0.5, clampf(float(p["y"]) / 2.4, 0.0, 1.0))), Vector3(float(p["x"]), 0.06, z)))
						sh += 1
			else:
				# into the lava, arms up
				var g := float(p["sink"])
				f.position = Vector3(float(p["x"]), maxf(LAVA_Y - 0.9, -5.0 * g * g), float(p.get("zfall", z)))
				f.rotation.y = PI + g * 5.0
				(body.get_node("hand0") as Node3D).position.y = 1.0
				(body.get_node("hand1") as Node3D).position.y = 1.0
			if me < 0 or me == i or not two:
				look += float(p["x"])
				many += 1
		shades.multimesh.visible_instance_count = sh
		cam_x = lerpf(cam_x, look / maxi(1, many) * 0.65, minf(1.0, dt * 6.0))
		cam.position = Vector3(cam_x, 3.45, z + 4.9)
		cam.basis = Basis.looking_at(Vector3(cam_x * 1.05, 0.35, z - 3.2) - cam.position, Vector3.UP)
		lava.position = Vector3(cam_x, LAVA_Y, z - 26.0)
		hill.position = Vector3(cam_x * 0.8 - 4.0, LAVA_Y - 1.0, z - 60.0)
		var rk := int(floorf(-z / 6.0)) - 1
		for q in range(16):
			var j := rk + q / 2
			var side := -1.0 if q % 2 == 0 else 1.0
			var h := fposmod(sin(j * 12.9898 + side * 4.1) * 43758.5453, 1.0)
			rocks.multimesh.set_instance_transform(q, Transform3D(Basis(Vector3.UP, h * TAU) * Basis.from_scale(Vector3(1.0 + h, 0.7 + h * 0.8, 1.0 + h)), Vector3(side * (6.0 + h * 4.5), LAVA_Y, -j * 6.0 - h * 2.0)))
		rocks.multimesh.visible_instance_count = 16


# ================================================================== the menu

class Menu extends World:
	var stands: Array[Node3D] = []

	func build() -> void:
		env.background_color = Color("#241056")
		env.fog_light_color = Color("#241056")
		env.fog_depth_begin = 12.0
		env.fog_depth_end = 40.0
		for i in range(2):
			var s := Node3D.new()
			s.position = Vector3(-1.72 if i == 0 else 1.72, 0, 0)
			add_child(s)
			stands.append(s)
		var j := TVWorlds.jar()
		stands[0].add_child(j)
		(j.get_node("fill") as Node3D).scale.y = 0.34
		(j.get_node("fill") as Node3D).position.y = 0.22
		var pk := GiftLooks.node(TVWorlds.pickle(), TVWorlds._mat(0.25), Vector3(0.05, 1.02, 0))
		pk.rotation.z = -0.4
		pk.scale = Vector3.ONE * 1.4
		stands[0].add_child(pk)
		stands[1].add_child(GiftLooks.node(TVWorlds.cap(Color("#e03131")), TVWorlds._mat(0.22), Vector3(0, 0.62, 0)))
		for i in range(2):
			fuzzes[i].scale = Vector3.ONE * 0.62
		cam.fov = 42.0
		cam.position = Vector3(0, 1.25, 7.2)
		cam.basis = Basis.looking_at(Vector3(0, 0.80, 0) - cam.position, Vector3.UP)

	func pose(_ps: Array, _gt: float, dt: float, _me: int) -> void:
		turn += dt
		_bits_step(dt)
		for i in range(2):
			var on: bool = tv.game == i
			var want := 1.18 if on else 0.82
			stands[i].scale = Vector3.ONE * lerpf(stands[i].scale.x, want, minf(1.0, dt * 10.0))
			stands[i].rotation.y += dt * (1.8 if on else 0.4)
			stands[i].position.y = absf(sin(turn * 4.0)) * 0.10 if on else 0.0
			# the players, standing at the front
			var f := fuzzes[i]
			f.visible = i == 0 or tv.slots[1] >= 0
			f.position = Vector3(-0.42 if i == 0 else 0.42, 0.0 + absf(sin(turn * 5.0 + i * 1.4)) * 0.12, 1.5)
