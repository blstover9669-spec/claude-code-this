class_name MineIsland
extends Node3D
## The SHROOM MINE (V2.4): an island of its own, over a bridge from the
## Meadow's north-east edge, where a pickaxe is finally useful. Swing one at the
## ore blocks in its quarry: three hits break a block and it pays out in
## Shrooms (saved):
##   iron 1, gold 6, emerald 10, diamond 20, shroom ore 50.
## Which ore a block has is chance: iron 70, gold 40, emerald 35, diamond 20,
## shroom ore 5 (out of all those together, so iron is the most common and
## shroom ore the rarest). A broken block grows back after a while, with a new
## ore.
## Five more pickaxes lie at the top of the island's rock. Pile all six (those
## five and the Meadow's) on top of each other and a bot named PickProfessor
## turns up and mines half the quarry in 5 seconds, for you; then he puts the
## pickaxes back.
## (The quarry and the five pickaxes are your own: in a room, everyone mines
## their own.)

const AT := Vector3(24, 0.5, -27.5)
## the island's top, to its corners (an octagon), and its look
const R := 9.0
const TOP := Color("#8d7a64")
const ROCK := Color("#5b4f47")
const STONE := Color("#77706a")
const ORES := {
	"iron": {"name": "Iron", "value": 1, "chance": 70, "color": Color("#e2cdb0"), "shine": 0.0},
	"gold": {"name": "Gold", "value": 6, "chance": 40, "color": Color("#ffd43b"), "shine": 0.2},
	"emerald": {"name": "Emerald", "value": 10, "chance": 35, "color": Color("#2fd36b"), "shine": 0.35},
	"diamond": {"name": "Diamond", "value": 20, "chance": 20, "color": Color("#5ce1ff"), "shine": 0.55},
	"shroom": {"name": "Shroom ore", "value": 50, "chance": 5, "color": Color("#c43bff"), "shine": 0.9},
}
const ORDER := ["iron", "gold", "emerald", "diamond", "shroom"]
## the quarry: blocks this big, hits to break one, how long until it's back
const BLOCK := 0.6
const HITS := 3
const REGROW := 45.0
const COLS := 6
const ROWS := 5
const GAP := 0.9
const QUARRY := Vector3(-2.2, 0, 2.0)
## the rock at the top of the island, its steps, and where the pickaxes lie
const PEAK := Vector3(3.6, 0, -3.0)
const STEPS := [[2.8, 1.0], [2.2, 1.0], [1.7, 1.0]]
const PICKS := 5
## a pick point this fast (m/s) into a block is a hit; then a little wait
const SWING := 1.8
const COOL := 0.3
## PickProfessor: how long he mines, and how close the pile has to be
const PROF_TIME := 5.0
const PILE_R := 0.7
const PROF_FUR := Color("#b08968")
## ore specks in stone (and a glint for the rare ones)
const ORE_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec4 ore : source_color = vec4(1.0);
uniform float shine = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 cell = floor(lp * 9.0);
	float n = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float m = fract(sin(dot(cell, vec3(39.346, 11.135, 83.155))) * 24634.6345);
	vec3 stone = vec3(0.42, 0.4, 0.41) * (0.8 + 0.25 * m);
	float speck = step(0.7, n);
	ALBEDO = mix(stone, ore.rgb, speck);
	EMISSION = ore.rgb * speck * shine * (0.6 + 0.4 * sin(TIME * 3.0 + n * 20.0));
	ROUGHNESS = 0.85;
}
"""

var main
var player: VRPlayer
var mining: Mining
var sfx: Sfx
var fx: FX
var font: Font
var island: Node3D
var cols := PackedInt32Array()
var ore_mats := {}
## the quarry's blocks: {node, col, type, hits, alive, regrow, pos}
var blocks: Array = []
## the five pickaxes: {node, held, resting, vel, home, dropped}
var picks: Array = []
## per pickaxe (main or one of the five): its pick points last frame, its wait
var tips_prev := {}
var cools := {}
var popups: Array = []
var clock := 0.0
## (self-test) grips per hand instead of the controllers; ore rolls
var fake := {}
var rng := RandomNumberGenerator.new()
var broken := 0
var earned := 0
## PickProfessor
var prof: Node3D
var prof_on := false
var prof_t := 0.0
var prof_targets: Array = []
var prof_next := 0
var prof_from := Vector3.ZERO
var prof_earned := 0
var prof_visits := 0
var main_was_resting := true


func setup(p_main) -> void:
	main = p_main
	player = main.player
	mining = main.mining
	sfx = main.sfx
	fx = main.fx
	font = main.fonts["bold"]
	rng.randomize()
	for id in ORDER:
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = ORE_SHADER
		m.shader = sh
		m.set_shader_parameter("ore", ORES[id]["color"])
		m.set_shader_parameter("shine", ORES[id]["shine"])
		ore_mats[id] = m
	_build_island()
	_build_bridge()
	_build_sign()
	_build_quarry()
	_build_picks()


# ==================================================================== ores

## A new block's ore: by chance (the chances weigh against each other).
func roll_ore(r := -1.0) -> String:
	var total := 0.0
	for id in ORDER:
		total += float(ORES[id]["chance"])
	var x := (rng.randf() if r < 0.0 else r) * total
	for id in ORDER:
		x -= float(ORES[id]["chance"])
		if x < 0.0:
			return id
	return ORDER[0]


static func money_name(xmas: bool) -> String:
	return "Candy Canes" if xmas else "Shrooms"


# =================================================================== build

func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(basis, pos)
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, basis := Basis.IDENTITY) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, pos, mat, basis)


func _solid(center: Vector3, half: Vector3, basis: Basis, mat: String) -> void:
	cols.append(main.level.phys.add_box(center, half, basis, mat))


## The island: an eight-sided slab of dirt over a rocky point, and the rock
## with steps up to its top (where the five pickaxes lie).
func _build_island() -> void:
	island = Node3D.new()
	island.name = "ShroomMine"
	island.top_level = true
	add_child(island)
	island.global_position = AT
	var top := CylinderMesh.new()
	top.top_radius = R
	top.bottom_radius = R * 0.92
	top.height = 1.0
	top.radial_segments = 8
	top.rings = 1
	_mesh(island, top, Vector3(0, -0.5, 0), Level.lambert(TOP))
	var under := CylinderMesh.new()
	under.top_radius = R * 0.92
	under.bottom_radius = 1.4
	under.height = 6.0
	under.radial_segments = 8
	under.rings = 2
	_mesh(island, under, Vector3(0, -4.0, 0), Level.lambert(ROCK))
	# (two squares turned an eighth apart make the eight sides solid)
	var apo := R * cos(PI / 8.0)
	for turn in [PI / 8.0, 3.0 * PI / 8.0]:
		_solid(AT + Vector3(0, -0.5, 0), Vector3(apo, 0.5, apo), Basis(Vector3.UP, turn), "stone")
	var stone := Level.lambert(STONE)
	var y := 0.0
	for st in STEPS:
		var w: float = st[0]
		var h: float = st[1]
		_box(island, Vector3(w, h, w), PEAK + Vector3(0, y + h * 0.5, 0), stone)
		_solid(AT + PEAK + Vector3(0, y + h * 0.5, 0), Vector3(w, h, w) * 0.5, Basis.IDENTITY, "stone")
		y += h
	# a low stone kerb around the quarry
	var kerb := Level.lambert(STONE.darkened(0.2))
	var qw := COLS * GAP + 0.6
	var qd := ROWS * GAP + 0.6
	for side in [[Vector3(0, 0.1, -qd * 0.5), Vector3(qw, 0.2, 0.2)], [Vector3(0, 0.1, qd * 0.5), Vector3(qw, 0.2, 0.2)],
			[Vector3(-qw * 0.5, 0.1, 0), Vector3(0.2, 0.2, qd)], [Vector3(qw * 0.5, 0.1, 0), Vector3(0.2, 0.2, qd)]]:
		_box(island, side[1], QUARRY + (side[0] as Vector3), kerb)


func _meadow_dir() -> Vector3:
	return Vector3(AT.x, 0, AT.z).normalized()


## A wooden bridge from the Meadow's edge, with rope rails.
func _build_bridge() -> void:
	var d := _meadow_dir()
	var a := d * 22.5
	a.y = _ground_y(a)
	var b := AT - d * (R * cos(PI / 8.0) - 0.6)
	b.y = AT.y
	var mid := (a + b) * 0.5
	var run := b - a
	var length := run.length() + 0.4
	var basis := Basis.looking_at(run.normalized(), Vector3.UP)
	_solid(mid - Vector3(0, 0.08, 0), Vector3(0.8, 0.08, length * 0.5), basis, "wood")
	var deck := Node3D.new()
	add_child(deck)
	deck.top_level = true
	deck.global_transform = Transform3D(basis, mid)
	var wood := Level.lambert(Color("#8a5a33"))
	var dark := Level.lambert(Color("#5e3a22"))
	var n := int(length / 0.32)
	for i in range(n):
		var z := -length * 0.5 + (i + 0.5) * length / n
		_box(deck, Vector3(1.6, 0.06, 0.26), Vector3(0, -0.03, z), wood if i % 2 == 0 else wood.duplicate())
	var rope := Level.lambert(Color("#c8a26a"))
	for sx in [-1.0, 1.0]:
		for z in [-length * 0.5, length * 0.5]:
			_box(deck, Vector3(0.1, 0.9, 0.1), Vector3(sx * 0.8, 0.45, z), dark)
		var rail := CylinderMesh.new()
		rail.top_radius = 0.025
		rail.bottom_radius = 0.025
		rail.height = length
		rail.radial_segments = 6
		_mesh(deck, rail, Vector3(sx * 0.8, 0.8, 0), rope, Basis(Vector3.RIGHT, PI * 0.5))


## The ground's top at a spot (from a bit above it).
func _ground_y(p: Vector3) -> float:
	var ph: Phys = main.level.phys
	var lst := ph.gather(p.x, 0.0, p.z, 4.0)
	var y := 6.0
	while y > -6.0 and ph.sdf(p.x, y, p.z, lst) > 0.02:
		y -= 0.02
	return y


## SHROOM MINE, by the end of the bridge: what each ore is worth.
func _build_sign() -> void:
	var d := _meadow_dir()
	var at := AT - d * (R * cos(PI / 8.0) - 1.6) + d.cross(Vector3.UP) * 1.6
	var sign := Node3D.new()
	add_child(sign)
	sign.top_level = true
	sign.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), at)
	var wood := Level.lambert(Color("#8a5a33"))
	_box(sign, Vector3(0.1, 1.2, 0.1), Vector3(0, 0.6, 0), wood)
	_box(sign, Vector3(1.5, 0.9, 0.06), Vector3(0, 1.55, 0), Level.lambert(Color("#2a1d16")))
	var lines := [["SHROOM MINE", 0.0024, Color("#ffd166"), 0.3], ["Iron 1   Gold 6   Emerald 10", 0.0011, Color("#fff7ec"), 0.12],
		["Diamond 20   Shroom ore 50", 0.0011, Color("#fff7ec"), 0.0], ["3 hits with a pickaxe breaks a block", 0.0009, Color("#cbb8f0"), -0.14],
		["Pile all 6 pickaxes: PickProfessor!", 0.0009, Color("#7bdff2"), -0.28]]
	for ln in lines:
		var l := Label3D.new()
		l.font = font
		l.font_size = 64
		l.text = ln[0]
		l.pixel_size = ln[1]
		l.modulate = ln[2]
		l.outline_size = 8
		l.outline_modulate = Color(0, 0, 0, 0.8)
		# (facing the bridge, where you come from)
		l.position = Vector3(0, 1.55 + float(ln[3]), 0.035)
		sign.add_child(l)


## The quarry's blocks, each with a chance ore.
func _build_quarry() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * BLOCK
	for j in range(ROWS):
		for i in range(COLS):
			var local := QUARRY + Vector3((i - (COLS - 1) * 0.5) * GAP, BLOCK * 0.5, (j - (ROWS - 1) * 0.5) * GAP)
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			island.add_child(mi)
			mi.position = local
			var b := {"node": mi, "col": main.level.phys.add_box(AT + local, Vector3.ONE * BLOCK * 0.5, Basis.IDENTITY, "stone"),
				"type": "", "hits": 0, "alive": true, "regrow": 0.0, "pos": AT + local}
			blocks.append(b)
			_set_ore(b, roll_ore())


func _set_ore(b: Dictionary, id: String) -> void:
	b["type"] = id
	b["hits"] = 0
	b["alive"] = true
	var mi: MeshInstance3D = b["node"]
	mi.material_override = ore_mats[id]
	mi.scale = Vector3.ONE
	mi.visible = true
	main.level.phys.set_box(b["col"], b["pos"], Vector3.ONE * BLOCK * 0.5, Basis.IDENTITY)


## The five pickaxes, in a fan on top of the rock.
func _build_picks() -> void:
	var top := 0.0
	for st in STEPS:
		top += float(st[1])
	for k in range(PICKS):
		var node: Node3D = mining._build_pick()
		add_child(node)
		var a := (k - (PICKS - 1) * 0.5) * 0.55
		var spot := AT + PEAK + Vector3(sin(a) * 0.35, top + 0.035, cos(a) * 0.35)
		var home := Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, PI / 2.0), spot)
		node.global_transform = home
		picks.append({"node": node, "held": -1, "resting": true, "vel": Vector3.ZERO, "home": home})


# ============================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	if broken > 0:
		return
	_regrow(now)
	_hold_picks(dt)
	_hits(dt, now)
	_main_rested()
	if prof_on:
		_prof_step(dt)
	elif _pile():
		summon()
	_popups(dt)


func _grip(side: int) -> float:
	var k := "%d:grip" % side
	if fake.has(k):
		return fake[k]
	if not mining.fake.is_empty():
		return float(mining.fake.get(k, 0.0))
	var c: XRController3D = player.hands[side].controller
	return c.get_float(&"grip") if c != null else 0.0


## A hand already holding a pickaxe (the Meadow's or one of these).
func _busy(side: int) -> bool:
	if mining.held == side:
		return true
	for p in picks:
		if int(p["held"]) == side:
			return true
	return false


## Pick one up (grip near its handle), carry it, let go and it falls and lands
## (on another pickaxe: on top of it, a pile).
func _hold_picks(dt: float) -> void:
	for p in picks:
		var node: Node3D = p["node"]
		if int(p["held"]) < 0:
			for side in range(2):
				var h = player.hands[side]
				if not _busy(side) and _grip(side) > 0.6 and h.pos.distance_to(node.global_transform * Vector3(0, 0, -0.15)) < 0.22:
					p["held"] = side
					p["resting"] = false
					mining.busy_hands[side] = true
					player.haptic(h, 0.4, 0.04)
					sfx.click(h.pos)
					break
		elif _grip(int(p["held"])) < 0.4:
			var side: int = p["held"]
			p["vel"] = player.hands[side].vel
			p["held"] = -1
			mining.busy_hands[side] = false
		if int(p["held"]) >= 0:
			var h = player.hands[int(p["held"])]
			node.global_transform = Transform3D(h.world_basis.orthonormalized(), h.pos)
		elif not bool(p["resting"]):
			_fall(p, dt)


func _fall(p: Dictionary, dt: float) -> void:
	var node: Node3D = p["node"]
	var v: Vector3 = p["vel"]
	v.y -= 9.8 * dt
	var pos := node.global_position + v * dt
	var ph: Phys = main.level.phys
	var lst := ph.gather(pos.x, pos.y, pos.z, 0.6)
	if ph.resolve_sphere(lst, pos, 0.05, v, true):
		pos = ph.rs_pos
		v = ph.rs_vel * 0.5
		if ph.rs_ground and v.length() < 0.4:
			p["resting"] = true
			p["vel"] = Vector3.ZERO
			node.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.BACK, PI / 2.0), pos - ph.rs_n * 0.02)
			_onto_pile(node)
			return
	if pos.y < -30.0:
		p["resting"] = true
		node.global_transform = p["home"]
		return
	p["vel"] = v
	node.global_position = pos


## All six pickaxes (the Meadow's first) and whether each is lying still.
func _all_picks() -> Array:
	var out := [[mining.pick, mining.resting and mining.held < 0 and mining.other_holder == null]]
	for p in picks:
		out.append([p["node"], bool(p["resting"]) and int(p["held"]) < 0])
	return out


## Landed on (or next to) other pickaxes lying there: on top of them.
func _onto_pile(node: Node3D) -> void:
	var y := node.global_position.y
	for e in _all_picks():
		var other: Node3D = e[0]
		if other == node or not e[1]:
			continue
		var o := other.global_position
		if Vector2(o.x - node.global_position.x, o.z - node.global_position.z).length() < 0.45:
			y = maxf(y, o.y + 0.05)
	node.global_position.y = y


## The Meadow's pickaxe landed: onto the pile too, if it's by one.
func _main_rested() -> void:
	var now_resting := mining.resting and mining.held < 0 and mining.other_holder == null
	if now_resting and not main_was_resting:
		_onto_pile(mining.pick)
	main_was_resting = now_resting


## Are all six piled together (lying still, close)?
func _pile() -> bool:
	var all := _all_picks()
	var c := Vector3.ZERO
	for e in all:
		if not e[1]:
			return false
		c += (e[0] as Node3D).global_position
	c /= all.size()
	for e in all:
		var p := (e[0] as Node3D).global_position
		if Vector2(p.x - c.x, p.z - c.z).length() > PILE_R:
			return false
	return true


# ================================================================ mining

static func _tips(t: Transform3D) -> Array:
	return [t * Vector3(0, 0.17, -0.4), t * Vector3(0, -0.17, -0.4)]


## Which block a pick point moving from a to b this frame (fast enough) hits.
func tip_hit(a: Vector3, b: Vector3, dt: float) -> int:
	if (b - a).length() / maxf(dt, 1e-4) < SWING:
		return -1
	var half := BLOCK * 0.5 + 0.04
	for i in range(blocks.size()):
		var bl: Dictionary = blocks[i]
		if not bl["alive"]:
			continue
		var l: Vector3 = b - bl["pos"]
		if absf(l.x) < half and absf(l.y) < half and absf(l.z) < half:
			return i
	return -1


## Every pickaxe in your hands: a pick point into a block is a hit.
func _hits(dt: float, now: float) -> void:
	var held := []
	if mining.held >= 0:
		held.append(["main", mining.pick, mining.held])
	for k in range(picks.size()):
		if int(picks[k]["held"]) >= 0:
			held.append(["p%d" % k, picks[k]["node"], picks[k]["held"]])
	for e in held:
		var key: String = e[0]
		var tips := _tips((e[1] as Node3D).global_transform)
		var prev: Array = tips_prev.get(key, tips)
		if now >= float(cools.get(key, 0.0)):
			for k in range(2):
				var i := tip_hit(prev[k], tips[k], dt)
				if i >= 0:
					cools[key] = now + COOL
					player.haptic(player.hands[int(e[2])], 0.9, 0.06)
					hit_block(i)
					break
		tips_prev[key] = tips
	for key in tips_prev.keys():
		if not held.any(func(e): return e[0] == key):
			tips_prev.erase(key)


## One blow at a block: it cracks (smaller), and the third breaks it and pays.
func hit_block(i: int, by_prof := false) -> int:
	var b: Dictionary = blocks[i]
	if not b["alive"]:
		return 0
	b["hits"] = int(b["hits"]) + 1
	var pos: Vector3 = b["pos"]
	var col: Color = ORES[b["type"]]["color"]
	sfx._play3d("clink", pos, 0.95, randf_range(0.9, 1.1))
	fx.burst(pos, col, 6, 1.6, 0.4)
	if int(b["hits"]) < HITS and not by_prof:
		(b["node"] as Node3D).scale = Vector3.ONE * (1.0 - 0.1 * int(b["hits"]))
		return 0
	return _break(b, by_prof)


func _break(b: Dictionary, by_prof: bool) -> int:
	b["alive"] = false
	b["regrow"] = clock + REGROW
	(b["node"] as Node3D).visible = false
	main.level.phys.park(b["col"])
	var ore: Dictionary = ORES[b["type"]]
	var value: int = ore["value"]
	var pos: Vector3 = b["pos"]
	fx.burst(pos, ore["color"], 22, 3.0, 0.7)
	fx.dust(pos, "stone", 1.0)
	sfx.tap("stone", 1.0, pos)
	sfx.orb(pos, true)
	player.shrooms += value
	earned += value
	_popup(pos, "+%d %s" % [value, ore["name"]], ore["color"])
	if not by_prof:
		main.save_shop()
		main.ui.toast("+%d %s (%s)" % [value, money_name(main.xmas), ore["name"]], ore["color"])
	return value


## Broken blocks grow back after a while, with a new ore.
func _regrow(now: float) -> void:
	for b in blocks:
		if not b["alive"] and now >= float(b["regrow"]):
			_set_ore(b, roll_ore())
			fx.burst(b["pos"], Color("#d8d2c8"), 8, 1.0, 0.4)


func _popup(at: Vector3, text: String, col: Color) -> void:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = 0.0018
	l.text = text
	l.modulate = col
	l.outline_size = 12
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	l.global_position = at + Vector3(0, 0.45, 0)
	popups.append([l, 0.0])


func _popups(dt: float) -> void:
	for e in popups.duplicate():
		e[1] = float(e[1]) + dt
		var l: Label3D = e[0]
		l.global_position.y += dt * 0.5
		l.modulate.a = clampf(1.4 - float(e[1]), 0.0, 1.0)
		if float(e[1]) > 1.4:
			l.queue_free()
			popups.erase(e)


# =========================================================== PickProfessor

func _make_prof() -> Node3D:
	var root := Node3D.new()
	root.name = "PickProfessor"
	var meshes: Dictionary = main.level.meshes
	var body := MeshInstance3D.new()
	body.mesh = meshes["bot_body"]
	body.material_override = Level.fur(PROF_FUR)
	root.add_child(body)
	var eyes := MeshInstance3D.new()
	eyes.mesh = meshes["bot_eyes"]
	eyes.material_override = Level.lambert(Color.WHITE, true)
	eyes.position = Vector3(0, 0.08, 0)
	root.add_child(eyes)
	var black := Level.lambert(Color("#141418"))
	# round glasses, and the square professor's cap with a gold tassel
	for sx in [-1.0, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.05
		ring.outer_radius = 0.065
		_mesh(root, ring, Vector3(sx * 0.115, 0.09, 0.39), black, Basis(Vector3.RIGHT, PI * 0.5))
	_box(root, Vector3(0.12, 0.012, 0.012), Vector3(0, 0.1, 0.39), black)
	var band := CylinderMesh.new()
	band.top_radius = 0.17
	band.bottom_radius = 0.19
	band.height = 0.1
	_mesh(root, band, Vector3(0, 0.36, 0), black)
	_box(root, Vector3(0.5, 0.03, 0.5), Vector3(0, 0.42, 0), black, Basis(Vector3.UP, PI / 4.0))
	var tassel := SphereMesh.new()
	tassel.radius = 0.03
	tassel.height = 0.06
	_mesh(root, tassel, Vector3(0.3, 0.33, 0.0), Level.lambert(Color("#ffd43b")))
	var pick: Node3D = mining._build_pick()
	pick.name = "Pick"
	pick.position = Vector3(0.42, 0.0, 0.1)
	root.add_child(pick)
	var tag := Label3D.new()
	tag.font = font
	tag.font_size = 64
	tag.pixel_size = 0.0028
	tag.text = "PickProfessor"
	tag.modulate = Color("#ffd166")
	tag.outline_size = 12
	tag.outline_modulate = Color(0, 0, 0, 0.85)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0, 0.72, 0)
	root.add_child(tag)
	return root


## All six pickaxes in a pile: PickProfessor comes and mines half the quarry
## (5 seconds), for you.
func summon() -> void:
	if prof_on:
		return
	prof_on = true
	prof_t = 0.0
	prof_next = 0
	prof_earned = 0
	prof_visits += 1
	var pile := Vector3.ZERO
	for e in _all_picks():
		pile += (e[0] as Node3D).global_position
	pile /= 6.0
	prof = _make_prof()
	add_child(prof)
	prof_from = pile + Vector3(0, 0.4, 0)
	prof.global_position = prof_from
	fx.burst(prof_from, Color("#ffd166"), 30, 3.0, 0.8)
	sfx._play2d("whoosh", 0.7, 1.2)
	# half the blocks there are now, nearest first from one to the next
	var left := []
	for i in range(blocks.size()):
		if blocks[i]["alive"]:
			left.append(i)
	var want := int(ceil(left.size() / 2.0))
	prof_targets = []
	var at := pile
	while prof_targets.size() < want and not left.is_empty():
		var best := 0
		for k in range(left.size()):
			if (blocks[left[k]]["pos"] as Vector3).distance_to(at) < (blocks[left[best]]["pos"] as Vector3).distance_to(at):
				best = k
		var bi: int = left[best]
		prof_targets.append(bi)
		at = blocks[bi]["pos"]
		left.remove_at(best)
	main.ui.toast("PickProfessor is here!", Color("#ffd166"), true)
	print("PickProfessor mines %d blocks" % prof_targets.size())


## When each of his blows lands (spread over his 5 seconds).
func _strike_at(k: int) -> float:
	return 0.4 + (PROF_TIME - 0.8) * (k + 1) / float(maxi(prof_targets.size(), 1))


func _prof_step(dt: float) -> void:
	prof_t += dt
	while prof_next < prof_targets.size() and prof_t >= _strike_at(prof_next):
		prof_earned += hit_block(prof_targets[prof_next], true)
		prof_next += 1
	# hop from block to block, swinging
	var from := prof_from if prof_next == 0 else (blocks[prof_targets[prof_next - 1]]["pos"] as Vector3) + Vector3(0, 0.75, 0)
	var to := from
	var k := 1.0
	if prof_next < prof_targets.size():
		to = (blocks[prof_targets[prof_next]]["pos"] as Vector3) + Vector3(0, 0.75, 0)
		var t0 := 0.0 if prof_next == 0 else _strike_at(prof_next - 1)
		k = clampf((prof_t - t0) / maxf(_strike_at(prof_next) - t0, 0.01), 0.0, 1.0)
	var p := from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.6, 0)
	prof.global_position = p
	var look := Vector3(to.x - p.x, 0, to.z - p.z)
	if look.length() > 0.01:
		prof.rotation.y = atan2(look.x, look.z)
	var pk := prof.get_node("Pick") as Node3D
	pk.rotation.x = -1.4 + sin(prof_t * 18.0) * 0.9
	if prof_t >= PROF_TIME:
		_prof_done()


## Done: he goes, the Shrooms are saved, and he puts the pickaxes back.
func _prof_done() -> void:
	prof_on = false
	if prof:
		fx.burst(prof.global_position, Color("#ffd166"), 30, 3.0, 0.8)
		prof.queue_free()
		prof = null
	main.save_shop()
	main.ui.toast("PickProfessor mined %d blocks: +%d %s!" % [prof_targets.size(), prof_earned, money_name(main.xmas)], Color("#ffd166"), true)
	for p in picks:
		p["held"] = -1
		p["resting"] = true
		(p["node"] as Node3D).global_transform = p["home"]
	if mining.held < 0 and mining.other_holder == null:
		mining._lay_down(Mining.PICK_SPOT, 0.3)
		mining.resting = true
		mining.dropped_by_me = true
		mining._rested()
	main_was_resting = true


## DEATH (the broken map): no pickaxes, no mining.
func set_broken() -> void:
	broken = 1
	for p in picks:
		(p["node"] as Node3D).visible = false
	if prof:
		prof.queue_free()
		prof = null
	prof_on = false
