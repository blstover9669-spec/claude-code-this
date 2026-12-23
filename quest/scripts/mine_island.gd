class_name MineIsland
extends Node3D
## The SHROOM MINE (V2.4.1): an island like all the others (grass on top, a
## dark dirt band, purple rock below, roots hanging under it), over a bridge
## from the Meadow's north-east edge. But this one is made of math: its ground
## is a VoxelTerrain, so a pickaxe really digs into it. Every swing into the
## ground takes a ball out of it, so you can dig holes, caves and tunnels, and
## even right through the island.
## Ores are hidden in the ground. Dig into one and it pays out in Shrooms
## (saved):
##   iron 1, gold 6, emerald 10, diamond 20, shroom ore 50.
## Which ore is where is chance: iron 70, gold 40, emerald 35, diamond 20,
## shroom ore 5 (weighed against each other, so iron is the most common and
## shroom ore the rarest). Dig close to one and its colour shows in the ground.
## Five more pickaxes lie at the top of the island. Pile all six (those five
## and the Meadow's) on top of each other and a bot named PickProfessor turns
## up and mines half the mine in 5 seconds: he tunnels through the ground to
## half the ores still in it and digs them out, for you; then he puts the
## pickaxes back.
## When every ore is dug out (or nobody dug for 5 minutes), and you're off the
## island, it grows back as it was, with new ores in it.
## (The island is your own: in a room, everyone digs their own.)

## the middle of the island's top, its size (like the other islands), and how
## fine its ground is
const AT := Vector3(24, 0.5, -27.5)
const R := 9.0
const DEPTH := 8.0
const CELL := 0.4
## the starting ground's numbers (made with --bake-mine)
const GROUND := "res://data/mine_ground.bin"
const ORES := {
	"iron": {"name": "Iron", "value": 1, "chance": 70, "color": Color("#e2cdb0"), "shine": 0.0},
	"gold": {"name": "Gold", "value": 6, "chance": 40, "color": Color("#ffd43b"), "shine": 0.25},
	"emerald": {"name": "Emerald", "value": 10, "chance": 35, "color": Color("#2fd36b"), "shine": 0.4},
	"diamond": {"name": "Diamond", "value": 20, "chance": 20, "color": Color("#5ce1ff"), "shine": 0.6},
	"shroom": {"name": "Shroom ore", "value": 50, "chance": 5, "color": Color("#c43bff"), "shine": 0.9},
}
const ORDER := ["iron", "gold", "emerald", "diamond", "shroom"]
## ores in the ground: how many, how big, how far apart at least
const POCKETS := 46
const POCKET_R := 0.22
const POCKET_GAP := 1.1
## a pick point this fast (m/s) into the ground digs a ball this big; then a
## little wait
const DIG_R := 0.5
## (V2.7.0) the hole it leaves is this much wider than what it reaches, so a
## hole you can get into, your head can get back out of
const HOLE_ROOM := 0.12
## ...and if you're ever down in the ground with no way out that your head
## fits through (it has 0.2 m all round), the ground opens up above you
const HEAD_ROOM := 0.2
## (a grid corner with this much room: a head might get past it)
const CORNER_ROOM := 0.17
const FREE_EVERY := 1.0
const FREE_LOOK := 2500
const FREE_R := 0.7
const SWING := 1.8
const COOL := 0.3
const PICKS := 5
## PickProfessor: how long he mines, his tunnel, how close the pile has to be
const PROF_TIME := 5.0
const PROF_R := 0.7
const PROF_CAVE := 0.95
const PILE_R := 0.7
const PROF_FUR := Color("#b08968")
## no digging for this long (and nobody on the island): it grows back
const REFILL := 300.0
## the map's own island colours (the same numbers as its islands' faces)
const GRASS := Color(0.23, 0.6, 0.1)
const GRASS_SIDE := Color(0.15, 0.46, 0.08)
const DIRT := Color(0.14, 0.05, 0.02)
const DUG_DIRT := Color(0.24, 0.12, 0.05)
const ROCK_HI := Color(0.31, 0.25, 0.39)
const ROCK_MID := Color(0.16, 0.14, 0.29)
const ROCK_LO := Color(0.1, 0.08, 0.21)
const ROOT := Color(0.2, 0.08, 0.03)
const BLADE := Color(0.09, 0.35, 0.06)
const BLADES := 150
const ROOTS := 7
## an ore lump in the ground (and a glint for the rare ones)
const NUGGET_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec4 ore : source_color = vec4(1.0);
uniform float shine = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float n = fract(sin(dot(floor(lp * 30.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	ALBEDO = ore.rgb * (0.82 + 0.25 * n);
	ROUGHNESS = 0.55;
	EMISSION = ore.rgb * (0.14 + shine * (0.55 + 0.45 * sin(TIME * 3.0 + n * 6.0)));
}
"""

var main
var player: VRPlayer
var mining: Mining
var sfx: Sfx
var fx: FX
var font: Font
var terrain: VoxelTerrain
## the terrain's collider, and the bridge's
var col := -1
var cols := PackedInt32Array()
var mat: Material
## the ores in the ground: {pos, type, alive, lin, rot, slot}
var pockets: Array = []
var nuggets := {}
var _near: Array = []
## the five pickaxes: {node, held, resting, vel, home}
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
var digs := 0
var mined := 0
var last_dig := -1e9
var refills := 0
## (V2.7.0) when to look again for a way out, and how many times the ground
## opened up for someone with none (self-test)
var free_at := 0.0
var freed := 0
var fill_ms := 0.0
var ground_from_file := false
## grass blades on top (gone with the ground under them) and hanging roots
var blades: MultiMeshInstance3D
var blade_pos := PackedVector3Array()
var blade_on := PackedByteArray()
var roots: Array = []
## PickProfessor
var prof: Node3D
var prof_on := false
var prof_t := 0.0
var prof_path: Array = []
var prof_times := PackedFloat32Array()
var prof_targets: Array = []
var prof_next := 0
var prof_last := Vector3.ZERO
var prof_earned := 0
var prof_mined := 0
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
	_build_terrain()
	_build_nuggets()
	_roll_pockets()
	_build_blades()
	_build_roots()
	_build_bridge()
	_build_sign()
	_build_picks()
	_add_nav()
	terrain.queue_all()


## (--bake-mine) work the starting ground out and keep it in GROUND
func bake() -> void:
	terrain.fill(shape)
	terrain.save_ground(GROUND)
	print("baked %s: %d x %d x %d" % [GROUND, terrain.nx, terrain.ny, terrain.nz])


# ==================================================================== ores

## An ore's type: by chance (the chances weigh against each other).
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


## Ores all through the ground (more of them nearer the top), each well inside
## it and not too close to another.
func _roll_pockets() -> void:
	pockets = []
	var tries := 0
	while pockets.size() < POCKETS and tries < 6000:
		tries += 1
		var u := rng.randf()
		var depth := lerpf(0.95, DEPTH + 1.0, u * u)
		var rad := sqrt(rng.randf()) * (R - 0.9)
		var ang := rng.randf() * TAU
		var p := AT + Vector3(sin(ang) * rad, -depth, cos(ang) * rad)
		if terrain.sample0(p.x, p.y, p.z) > -0.5:
			continue
		var ok := true
		for pk in pockets:
			if (pk["pos"] as Vector3).distance_to(p) < POCKET_GAP:
				ok = false
				break
		if ok:
			add_pocket(p, roll_ore())
	_place_nuggets()


func add_pocket(p: Vector3, id: String) -> int:
	var c: Color = ORES[id]["color"]
	pockets.append({"pos": p, "type": id, "alive": true, "lin": c.srgb_to_linear(), "rot": rng.randf() * TAU, "slot": -1})
	return pockets.size() - 1


func alive_count() -> int:
	var n := 0
	for pk in pockets:
		if pk["alive"]:
			n += 1
	return n


# =================================================================== build

func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material, basis := Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = Transform3D(basis, pos)
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, basis := Basis.IDENTITY) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, pos, m, basis)


## The ground: an island shape (the grass disc on top and the rock under it,
## like every island's), lumpy rock, made into numbers.
func _build_terrain() -> void:
	terrain = VoxelTerrain.new()
	terrain.name = "ShroomMine"
	add_child(terrain)
	var lo := AT + Vector3(-R - 0.8, -1.9 - DEPTH - 1.2, -R - 0.8)
	var hi := AT + Vector3(R + 0.8, 0.8, R + 0.8)
	terrain.setup(lo, hi - lo, CELL)
	var t0 := Time.get_ticks_usec()
	# (the starting ground is worked out ahead of time and kept in a file:
	# much faster than doing all that maths at every start)
	ground_from_file = not ("--bake-mine" in main.args) and terrain.load_ground(GROUND)
	if not ground_from_file:
		terrain.fill(shape)
	fill_ms = (Time.get_ticks_usec() - t0) / 1000.0
	mat = _terrain_mat()
	terrain.mat = mat
	terrain.colorer = _facet_color
	terrain.chunk_begin = _chunk_begin
	col = main.level.phys.add_grid(terrain, "grass")


## The island's shape: how far a point is from its surface (below 0: inside).
func shape(p: Vector3) -> float:
	var q := p - AT
	# the grass disc on top (a rounded slab)
	var a := sqrt(q.x * q.x + q.z * q.z) - (R - 0.18)
	var b := absf(q.y + 1.2) - 1.02
	var ma := maxf(a, 0.0)
	var mb := maxf(b, 0.0)
	var slab := minf(maxf(a, b), 0.0) + sqrt(ma * ma + mb * mb) - 0.18
	# the rock under it: the bottom half of an egg
	var er := R * 0.96
	var ey := q.y + 1.9
	var px := q.x / er
	var py := ey / DEPTH
	var pz := q.z / er
	var k0 := sqrt(px * px + py * py + pz * pz)
	var k1 := sqrt(px * px / (er * er) + py * py / (DEPTH * DEPTH) + pz * pz / (er * er))
	var rock := k0 * (k0 - 1.0) / maxf(k1, 1e-6)
	rock = maxf(rock, ey)
	var dd := minf(slab, rock)
	# lumpy rock underneath (the top stays flat)
	if absf(dd) < 1.6:
		var w := clampf((-q.y - 1.0) / 1.5, 0.0, 1.0)
		if w > 0.0:
			dd += ((_noise(q * 0.38, 1) - 0.5) * 0.9 + (_noise(q * 0.95, 7) - 0.5) * 0.24) * w
	return dd


static func _hash(x: int, y: int, z: int, s: int) -> float:
	var n := (x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (s * 2654435761)
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xffff) / 65535.0


## Smooth bumps (0..1), the same every time.
static func _noise(p: Vector3, s: int) -> float:
	var ix := floori(p.x)
	var iy := floori(p.y)
	var iz := floori(p.z)
	var fx := p.x - ix
	var fy := p.y - iy
	var fz := p.z - iz
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := lerpf(_hash(ix, iy, iz, s), _hash(ix + 1, iy, iz, s), ux)
	var b := lerpf(_hash(ix, iy + 1, iz, s), _hash(ix + 1, iy + 1, iz, s), ux)
	var c := lerpf(_hash(ix, iy, iz + 1, s), _hash(ix + 1, iy, iz + 1, s), ux)
	var e := lerpf(_hash(ix, iy + 1, iz + 1, s), _hash(ix + 1, iy + 1, iz + 1, s), ux)
	return lerpf(lerpf(a, b, uy), lerpf(c, e, uy), uz)


## (build 84) The Christmas season just ended: no more snow here either. (REAL
## SCRAMBLE's island has its own look, which knows by itself.)
func end_christmas() -> void:
	if main.real != null or terrain == null or broken > 0:
		return
	mat = main.level.world_mat
	terrain.mat = mat
	for mi in terrain.chunk_mi:
		if mi != null:
			(mi as MeshInstance3D).material_override = mat
	blades.material_override = mat
	for rt in roots:
		(rt["node"] as MeshInstance3D).material_override = mat


## The map's own look (its detail, flowers and, at Christmas, snow). At
## Christmas the snow stays on the island's outside, not down the holes you
## dig (a dug face has 0 in its colour's alpha).
func _terrain_mat() -> Material:
	var lv: Level = main.level
	if not main.xmas:
		return lv.world_mat
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = (Level.SNOW_WORLD_SHADER % [Level.SNOW_FN, Level.DETAIL_FN]).replace(
		"vec3 c = snowy(base, n, wpos);", "vec3 c = mix(base, snowy(base, n, wpos), COLOR.a);")
	# (SteamVR copy) the map's textures here too
	if lv.textured:
		sh.code = Level.with_textures(sh.code, Level.SNOW_BASE, Level.SNOW_BASE_TEX)
	sm.shader = sh
	sm.set_shader_parameter("detail", lv.detail_tex)
	if lv.textured:
		lv.add_tex_mat(sm)
	return sm


## The colour of one facet of the ground. The island's outside like every
## island's: grass on top, a green lip, a dark dirt band, then purple rock
## getting darker further down. Dug faces: brown dirt near the top, then rock,
## darker the deeper you go. Ore close by shows its colour.
func _facet_color(p: Vector3, n: Vector3) -> Color:
	var depth := AT.y - p.y
	var j := _hash(floori(p.x * 2.7), floori(p.y * 2.7), floori(p.z * 2.7), 11)
	var dug := terrain.sample0(p.x, p.y, p.z) < -0.12
	var c: Color
	if not dug:
		if depth < 0.25 and n.y > 0.55:
			c = GRASS
		elif depth < 0.5:
			c = GRASS_SIDE
		elif depth < 1.05:
			c = DIRT
		else:
			c = _rock(depth)
	else:
		c = DUG_DIRT if depth < 0.9 else _rock(depth).lightened(0.06)
		c = c.darkened(clampf((depth - 0.6) / 8.0, 0.0, 0.4))
	c = c * (0.9 + 0.2 * j)
	for k in _near:
		var pk: Dictionary = pockets[k]
		if not pk["alive"]:
			continue
		var dist := p.distance_to(pk["pos"])
		if dist < 0.8:
			c = c.lerp(pk["lin"], clampf((0.8 - dist) / 0.5, 0.0, 1.0) * 0.85)
	c.a = 0.0 if dug else 1.0
	return c


## (like the other islands: a lighter purple band under the dirt, then
## darker and bluer further down)
func _rock(depth: float) -> Color:
	var t := clampf((depth - 1.05) / 7.5, 0.0, 1.0)
	if t < 0.22:
		return ROCK_HI
	if t < 0.5:
		return ROCK_HI.lerp(ROCK_MID, (t - 0.22) / 0.28)
	return ROCK_MID.lerp(ROCK_LO, (t - 0.5) / 0.5)


## (before each chunk is built) the ores close enough to colour it
func _chunk_begin(lo: Vector3, hi: Vector3) -> void:
	_near = []
	for k in range(pockets.size()):
		var pk: Dictionary = pockets[k]
		if not pk["alive"]:
			continue
		var p: Vector3 = pk["pos"]
		if p.x > lo.x - 0.9 and p.x < hi.x + 0.9 and p.y > lo.y - 0.9 and p.y < hi.y + 0.9 and p.z > lo.z - 0.9 and p.z < hi.z + 0.9:
			_near.append(k)


## Ore lumps (one set per ore), sitting in the ground where the ores are: you
## only see one once you dig close.
func _build_nuggets() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r2 := RandomNumberGenerator.new()
	r2.seed = 77
	for k in range(5):
		var bm := BoxMesh.new()
		var s := r2.randf_range(0.11, 0.19)
		bm.size = Vector3(s, s * r2.randf_range(0.7, 1.3), s)
		var at := Vector3(r2.randf_range(-0.09, 0.09), r2.randf_range(-0.09, 0.09), r2.randf_range(-0.09, 0.09))
		st.append_from(bm, 0, Transform3D(Basis.from_euler(Vector3(r2.randf() * TAU, r2.randf() * TAU, r2.randf() * TAU)), at))
	var lump := st.commit()
	for id in ORDER:
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = NUGGET_SHADER
		m.shader = sh
		m.set_shader_parameter("ore", ORES[id]["color"])
		m.set_shader_parameter("shine", ORES[id]["shine"])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = lump
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ore_" + id
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		nuggets[id] = mmi


func _place_nuggets() -> void:
	for id in ORDER:
		var mm: MultiMesh = (nuggets[id] as MultiMeshInstance3D).multimesh
		var list := []
		for k in range(pockets.size()):
			if pockets[k]["type"] == id:
				list.append(k)
		mm.instance_count = 0
		mm.instance_count = list.size()
		for j in range(list.size()):
			var pk: Dictionary = pockets[list[j]]
			pk["slot"] = j
			mm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, float(pk["rot"])), pk["pos"]))


func _hide_nugget(pk: Dictionary) -> void:
	var mm: MultiMesh = (nuggets[pk["type"]] as MultiMeshInstance3D).multimesh
	var slot: int = pk["slot"]
	if slot >= 0 and slot < mm.instance_count:
		mm.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), pk["pos"]))


## Grass blades on top, like the other islands have.
func _build_blades() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(3):
		var a := k * TAU / 3.0 + 0.4
		var side := Vector3(cos(a), 0, sin(a)) * 0.035
		var tip := Vector3(cos(a + 1.2), 0, sin(a + 1.2)) * 0.05 + Vector3(0, 0.16 + 0.05 * k, 0)
		var n := side.cross(tip - side).normalized()
		for v in [-side, side, tip, side, -side, tip]:
			st.set_color(BLADE)
			st.set_normal(n)
			st.add_vertex(v)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	blades = MultiMeshInstance3D.new()
	blades.name = "blades"
	blades.multimesh = mm
	blades.material_override = mat
	blades.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blades)
	var r2 := RandomNumberGenerator.new()
	r2.seed = 31
	var land := AT - _meadow_dir() * (R - 0.6)
	blade_pos = PackedVector3Array()
	while blade_pos.size() < BLADES:
		var rad := sqrt(r2.randf()) * (R - 0.5)
		var ang := r2.randf() * TAU
		var p := AT + Vector3(sin(ang) * rad, 0.0, cos(ang) * rad)
		if Vector2(p.x - AT.x, p.z - AT.z).length() < 1.3 or Vector2(p.x - land.x, p.z - land.z).length() < 1.4:
			continue
		blade_pos.append(p)
	mm.instance_count = blade_pos.size()
	blade_on.resize(blade_pos.size())
	_reset_blades()


func _reset_blades() -> void:
	var mm := blades.multimesh
	var r2 := RandomNumberGenerator.new()
	r2.seed = 32
	for i in range(blade_pos.size()):
		blade_on[i] = 1
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r2.randf() * TAU).scaled(Vector3.ONE * r2.randf_range(0.8, 1.4)), blade_pos[i]))


## Roots hanging from the rock underneath (they drop off if you dig away
## where they hang from).
func _build_roots() -> void:
	var r2 := RandomNumberGenerator.new()
	r2.seed = 19
	var tries := 0
	while roots.size() < ROOTS and tries < 200:
		tries += 1
		var rad := sqrt(r2.randf()) * R * 0.62
		var ang := r2.randf() * TAU
		var x := AT.x + sin(ang) * rad
		var z := AT.z + cos(ang) * rad
		# where the rock's underside is, there
		var y := AT.y - 1.9 - DEPTH - 1.0
		while y < AT.y and terrain.sample0(x, y, z) > 0.0:
			y += 0.05
		if y >= AT.y - 2.5:
			continue
		var top := Vector3(x, y + 0.12, z)
		var node := MeshInstance3D.new()
		node.mesh = _root_mesh(r2, r2.randf_range(1.2, 2.6))
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		node.global_position = top
		roots.append({"node": node, "at": top, "falling": false, "vel": Vector3.ZERO, "gone": false})


## A thin crooked root, getting thinner as it hangs down.
func _root_mesh(r2: RandomNumberGenerator, length: float) -> ArrayMesh:
	var pts := [Vector3.ZERO]
	var dir := Vector3(r2.randf_range(-0.3, 0.3), -1.0, r2.randf_range(-0.3, 0.3)).normalized()
	var segs := 5
	for k in range(segs):
		dir = (dir + Vector3(r2.randf_range(-0.35, 0.35), -0.4, r2.randf_range(-0.35, 0.35))).normalized()
		pts.append((pts[k] as Vector3) + dir * length / segs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 5
	for k in range(segs):
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1]
		var ra := 0.09 * (1.0 - float(k) / segs) + 0.012
		var rb := 0.09 * (1.0 - float(k + 1) / segs) + 0.012
		var ax := (b - a).normalized()
		var u := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.9 else Vector3.FORWARD).normalized()
		var w := ax.cross(u)
		for s in range(sides):
			var t0 := s * TAU / sides
			var t1 := (s + 1) * TAU / sides
			var p0 := a + (u * cos(t0) + w * sin(t0)) * ra
			var p1 := a + (u * cos(t1) + w * sin(t1)) * ra
			var p2 := b + (u * cos(t1) + w * sin(t1)) * rb
			var p3 := b + (u * cos(t0) + w * sin(t0)) * rb
			var nn := (u * cos((t0 + t1) * 0.5) + w * sin((t0 + t1) * 0.5)).normalized()
			var shade := ROOT * (0.9 + 0.2 * r2.randf())
			for v in [p0, p2, p1, p0, p3, p2]:
				st.set_color(shade)
				st.set_normal(nn)
				st.add_vertex(v)
	return st.commit()


func _meadow_dir() -> Vector3:
	return Vector3(AT.x, 0, AT.z).normalized()


## A wooden bridge from the Meadow's edge, with rope rails.
func _build_bridge() -> void:
	var d := _meadow_dir()
	var a := d * 22.5
	a.y = _ground_y(a)
	var b := AT - d * (R - 0.6)
	b.y = AT.y
	var mid := (a + b) * 0.5
	var run := b - a
	var length := run.length() + 0.4
	var basis := Basis.looking_at(run.normalized(), Vector3.UP)
	cols.append(main.level.phys.add_box(mid - Vector3(0, 0.08, 0), Vector3(0.8, 0.08, length * 0.5), basis, "wood"))
	var deck := Node3D.new()
	add_child(deck)
	deck.top_level = true
	deck.global_transform = Transform3D(basis, mid)
	var wood := Level.lambert(Color("#8a5a33"))
	var wood2 := Level.lambert(Color("#7d5130"))
	var dark := Level.lambert(Color("#5e3a22"))
	var n := int(length / 0.32)
	for i in range(n):
		var z := -length * 0.5 + (i + 0.5) * length / n
		_box(deck, Vector3(1.6, 0.06, 0.26), Vector3(0, -0.03, z), wood if i % 2 == 0 else wood2)
	var rope := Level.lambert(Color("#c8a26a"))
	for sx in [-1.0, 1.0]:
		for z in [-length * 0.5, length * 0.5]:
			_box(deck, Vector3(0.1, 0.9, 0.1), Vector3(sx * 0.8, 0.45, z), dark)
			# (build 90: the posts and the ropes are solid too, like the sign)
			cols.append(main.level.phys.add_box(deck.global_transform * Vector3(sx * 0.8, 0.45, z), Vector3(0.05, 0.45, 0.05), basis, "wood"))
		var rail := CylinderMesh.new()
		rail.top_radius = 0.025
		rail.bottom_radius = 0.025
		rail.height = length
		rail.radial_segments = 6
		_mesh(deck, rail, Vector3(sx * 0.8, 0.8, 0), rope, Basis(Vector3.RIGHT, PI * 0.5))
		cols.append(main.level.phys.add_capsule(deck.global_transform * Vector3(sx * 0.8, 0.8, -length * 0.5), deck.global_transform * Vector3(sx * 0.8, 0.8, length * 0.5), 0.03, "wood"))


## (V2.5.2) The bridge and the island's top on the shrmonks' map, so they can
## come over here too (and chase you here).
var nav_spots: Array = []


func _add_nav() -> void:
	var nav: Nav = main.level.nav
	var old_n := nav.n
	var d := _meadow_dir()
	var a := d * 22.5
	a.y = _ground_y(a)
	var b := AT - d * (R - 0.6)
	b.y = AT.y
	var steps := maxi(2, int(Vector2(b.x - a.x, b.z - a.z).length() / 2.0))
	var chain := []
	for k in range(steps + 1):
		chain.append(nav.add_spot(a.lerp(b, float(k) / steps) + Vector3(0, 0.39, 0), 0.6, 7))
	for k in range(chain.size() - 1):
		nav.link(chain[k], chain[k + 1])
	# its meadow end: to the two nearest spots on the meadow
	var fp := nav.pos(chain[0])
	var near := []
	for i in range(old_n):
		if nav.ngood[i] == 1 and nav.nregion[i] == 0:
			var dd := nav.pos(i).distance_to(fp)
			if dd < 6.0:
				near.append([dd, i])
	near.sort_custom(func(x, y): return x[0] < y[0])
	for k in range(mini(2, near.size())):
		nav.link(chain[0], near[k][1])
	# the island's top: spots 3 m apart
	var grid := {}
	for i in range(-2, 3):
		for j in range(-2, 3):
			var q := Vector2(i, j) * 3.0
			if q.length() <= R - 1.4:
				grid[Vector2i(i, j)] = nav.add_spot(AT + Vector3(q.x, 0.39, q.y), 1.0, 7)
	for key in grid:
		for dk in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if grid.has(key + dk):
				nav.link(grid[key], grid[key + dk])
	var last: int = chain[chain.size() - 1]
	for key in grid:
		if nav.pos(grid[key]).distance_to(nav.pos(last)) < 4.5:
			nav.link(last, grid[key])
	nav_spots = chain + grid.values()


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
	var at := AT - d * (R - 1.7) + d.cross(Vector3.UP) * 1.6
	var sign := Node3D.new()
	add_child(sign)
	sign.top_level = true
	sign.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP), at)
	var wood := Level.lambert(Color("#8a5a33"))
	_box(sign, Vector3(0.1, 1.2, 0.1), Vector3(0, 0.6, 0), wood)
	_box(sign, Vector3(1.5, 0.9, 0.06), Vector3(0, 1.55, 0), Level.lambert(Color("#2a1d16")))
	cols.append(main.level.phys.add_box(sign.global_transform * Vector3(0, 0.6, 0), Vector3(0.05, 0.6, 0.05), sign.global_basis, "wood"))
	cols.append(main.level.phys.add_box(sign.global_transform * Vector3(0, 1.55, 0), Vector3(0.75, 0.45, 0.035), sign.global_basis, "wood"))
	main.level.phys.settle(cols)
	var lines := [["SHROOM MINE", 0.0024, Color("#ffd166"), 0.3], ["Iron 1   Gold 6   Emerald 10", 0.0011, Color("#fff7ec"), 0.12],
		["Diamond 20   Shroom ore 50", 0.0011, Color("#fff7ec"), 0.0], ["Swing a pickaxe at the ground to dig!", 0.0009, Color("#cbb8f0"), -0.14],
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


## The five pickaxes, in a ring at the top of the island.
func _build_picks() -> void:
	for k in range(PICKS):
		var node: Node3D = mining._build_pick()
		add_child(node)
		var a := k * TAU / PICKS
		var home := Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, PI / 2.0), AT + Vector3(sin(a) * 0.5, 0.035, cos(a) * 0.5))
		node.global_transform = home
		picks.append({"node": node, "held": -1, "resting": true, "vel": Vector3.ZERO, "home": home})


## Where a pickaxe goes back to: its spot on top (or, if that's been dug away,
## the end of the bridge).
func _home_of(p: Dictionary) -> Transform3D:
	var home: Transform3D = p["home"]
	var o := home.origin
	if terrain.sample(o.x, o.y - 0.1, o.z) < 0.0:
		return home
	var d := _meadow_dir()
	var k := picks.find(p)
	var land := AT - d * (R + 0.4) + d.cross(Vector3.UP) * (0.4 * (k - 2))
	return Transform3D(home.basis, Vector3(land.x, AT.y + 0.035, land.z))


# ============================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	if terrain.busy():
		terrain.pump(2500)
	if broken > 0:
		_match_world()
		return
	# the ground sounds like grass on top and stone down a hole
	main.level.phys.cmat[col] = "stone" if player.head.y < AT.y - 0.6 else "grass"
	_hold_picks(dt)
	_hits(dt, now)
	_main_rested()
	if prof_on:
		_prof_step(dt)
	elif _pile():
		summon()
	_roots_fall(dt)
	_popups(dt)
	_refill_check()
	_keep_free()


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
		p["vel"] = Vector3.ZERO
		node.global_transform = _home_of(p)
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


# ================================================================ digging

static func _tips(t: Transform3D) -> Array:
	return [t * Vector3(0, 0.17, -0.4), t * Vector3(0, -0.17, -0.4)]


## A pick point moving from a to b this frame: fast enough and into the ground
## (or into an ore lump sticking out), where it digs. null: no dig.
func tip_dig(a: Vector3, b: Vector3, dt: float) -> Variant:
	if (b - a).length() / maxf(dt, 1e-4) < SWING:
		return null
	if terrain.sample(b.x, b.y, b.z) < 0.03:
		return b + (b - a).normalized() * 0.12
	for pk in pockets:
		if pk["alive"] and b.distance_to(pk["pos"]) < POCKET_R + 0.08:
			return b
	return null


## Every pickaxe in your hands: a pick point swung into the ground digs.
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
				var at = tip_dig(prev[k], tips[k], dt)
				if at != null:
					cools[key] = now + COOL
					player.haptic(player.hands[int(e[2])], 0.9, 0.06)
					dig(at, DIG_R)
					break
		tips_prev[key] = tips
	for key in tips_prev.keys():
		if not held.any(func(e): return e[0] == key):
			tips_prev.erase(key)


## Dig a ball out of the ground: any ore it reaches is dug out and pays.
## (PickProfessor: only his own target ore, `only`; -2 none.) Returns what it
## paid.
func dig(c: Vector3, r: float, by_prof := false, only := -1) -> int:
	if broken > 0:
		return 0
	var changed := terrain.carve(c, r + HOLE_ROOM)
	if not by_prof:
		sfx.dig(c, 0.85, randf_range(0.85, 1.05), c.y > AT.y - 0.6)
		sfx.tap("stone", 0.8, c)
		fx.dust(c, "stone", 0.9)
		fx.burst(c, Color("#6b5a7a"), 7, 1.6, 0.45)
	last_dig = clock
	digs += 1
	var value := 0
	for k in range(pockets.size()):
		var pk: Dictionary = pockets[k]
		if not pk["alive"] or (only >= 0 and k != only) or only == -2:
			continue
		if c.distance_to(pk["pos"]) < r + POCKET_R:
			value += _dig_out(k, by_prof)
	if changed > 0:
		_after_dig(c, r)
	return value


## An ore dug out: it pays (saved), its lump and its colour in the ground go.
func _dig_out(k: int, by_prof: bool) -> int:
	var pk: Dictionary = pockets[k]
	pk["alive"] = false
	_hide_nugget(pk)
	var ore: Dictionary = ORES[pk["type"]]
	var value: int = ore["value"]
	var pos: Vector3 = pk["pos"]
	fx.burst(pos, ore["color"], 22, 3.0, 0.7)
	sfx.orb(pos, true)
	player.shrooms += value
	earned += value
	mined += 1
	_popup(pos, "+%d %s" % [value, ore["name"]], ore["color"])
	if not by_prof:
		main.save_shop()
		main.ui.toast("+%d %s (%s)" % [value, money_name(main.xmas), ore["name"]], ore["color"])
	terrain.refresh(pos, 0.9)
	return value


## The ground changed: grass with nothing under it, roots with nothing to hang
## from and pickaxes lying on nothing all drop.
func _after_dig(c: Vector3, r: float) -> void:
	var mm := blades.multimesh
	for i in range(blade_pos.size()):
		if blade_on[i] == 1:
			var b := blade_pos[i]
			if b.distance_to(c) < r + 0.3 and terrain.sample(b.x, b.y - 0.06, b.z) > 0.0:
				blade_on[i] = 0
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), b))
	for rt in roots:
		if not rt["falling"] and not rt["gone"] and (rt["at"] as Vector3).distance_to(c) < r + 0.8:
			var a: Vector3 = rt["at"]
			if terrain.sample(a.x, a.y + 0.08, a.z) > 0.0:
				rt["falling"] = true
				rt["vel"] = Vector3.ZERO
	for p in picks:
		if bool(p["resting"]) and int(p["held"]) < 0:
			var o := (p["node"] as Node3D).global_position
			if o.distance_to(c) < r + 0.6 and terrain.sample(o.x, o.y - 0.09, o.z) > 0.04 and not _on_other(o):
				p["resting"] = false
				p["vel"] = Vector3.ZERO
	if mining.resting and mining.held < 0 and mining.other_holder == null:
		var o := mining.pick.global_position
		if o.distance_to(c) < r + 0.6 and terrain.sample(o.x, o.y - 0.09, o.z) > 0.04 and not _on_other(o):
			mining.resting = false
			mining.pick_vel = Vector3.ZERO
			mining.dropped_by_me = true


## (a pickaxe lying on the bridge or something else that isn't the ground)
func _on_other(o: Vector3) -> bool:
	var ph: Phys = main.level.phys
	var lst := ph.gather(o.x, o.y - 0.09, o.z, 0.2)
	for i in lst:
		if i != col and ph.sdf_one(i, o.x, o.y - 0.09, o.z) < 0.04:
			return true
	return false


func _roots_fall(dt: float) -> void:
	for rt in roots:
		if not rt["falling"]:
			continue
		var node: MeshInstance3D = rt["node"]
		var v: Vector3 = rt["vel"]
		v.y -= 9.8 * dt
		rt["vel"] = v
		node.global_position += v * dt
		if node.global_position.y < AT.y - 40.0:
			rt["falling"] = false
			rt["gone"] = true
			node.visible = false


func _popup(at: Vector3, text: String, c: Color) -> void:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = 0.0018
	l.text = text
	l.modulate = c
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


# =========================================================== never trapped

## Down in the ground (below where it used to be), stuck in it, or with no
## way out your head fits through: the ground opens up above you.
func _keep_free() -> void:
	if clock < free_at:
		return
	free_at = clock + FREE_EVERY
	var h: Vector3 = player.head
	if Vector2(h.x - AT.x, h.z - AT.z).length() > R + 2.0 or terrain.sample0(h.x, h.y, h.z) > -HEAD_ROOM:
		return
	if terrain.sample(h.x, h.y, h.z) > HEAD_ROOM * 0.5 and way_out(h):
		return
	open_up(h)


## Is there a way out from here, up into the open air, that a head fits
## through all the way? Goes from grid cell to grid cell: a head can only
## get through where one of the corners has room for it, so when this says
## no, there really isn't one. (A very big cave counts as open.)
func way_out(h: Vector3) -> bool:
	var t := terrain
	var nx := t.nx
	var ny := t.ny
	var nz := t.nz
	var g := (h - t.origin) * t.inv_h
	var cx := clampi(floori(g.x), 0, nx - 2)
	var cy := clampi(floori(g.y), 0, ny - 2)
	var cz := clampi(floori(g.z), 0, nz - 2)
	var cell_n := (nx - 1) * (ny - 1)
	var start := cx + cy * (nx - 1) + cz * cell_n
	if not _roomy_cell(cx, cy, cz):
		return false
	var seen := {start: true}
	var q := PackedInt32Array([start])
	var k := 0
	while k < q.size():
		if q.size() > FREE_LOOK:
			return true
		var c := q[k]
		k += 1
		var x := c % (nx - 1)
		var y := (c / (nx - 1)) % (ny - 1)
		var z := c / cell_n
		# out in the open: a corner that was never ground, with room
		var i0 := x + y * t.sy + z * t.sz
		for o in [0, 1, t.sy, t.sy + 1, t.sz, t.sz + 1, t.sz + t.sy, t.sz + t.sy + 1]:
			if t.d0[i0 + o] > CORNER_ROOM and t.d[i0 + o] > CORNER_ROOM:
				return true
		for dir in range(6):
			var ax := dir / 2
			var sgn := 1 if dir % 2 == 0 else -1
			var x2 := x + (sgn if ax == 0 else 0)
			var y2 := y + (sgn if ax == 1 else 0)
			var z2 := z + (sgn if ax == 2 else 0)
			if x2 < 0 or y2 < 0 or z2 < 0 or x2 > nx - 2 or y2 > ny - 2 or z2 > nz - 2:
				# (off the edge of the ground's grid: the open air)
				if _face_roomy(x, y, z, ax, sgn):
					return true
				continue
			var c2 := x2 + y2 * (nx - 1) + z2 * cell_n
			if seen.has(c2) or not _face_roomy(x, y, z, ax, sgn):
				continue
			seen[c2] = true
			q.append(c2)
	return false


## Has one of this cell's 8 corners room for a head?
func _roomy_cell(x: int, y: int, z: int) -> bool:
	var t := terrain
	var i := x + y * t.sy + z * t.sz
	for o in [0, 1, t.sy, t.sy + 1, t.sz, t.sz + 1, t.sz + t.sy, t.sz + t.sy + 1]:
		if t.d[i + o] > CORNER_ROOM:
			return true
	return false


## Has the cell's side (towards ax: 0 x, 1 y, 2 z; sgn +1 or -1) a corner
## with room for a head?
func _face_roomy(x: int, y: int, z: int, ax: int, sgn: int) -> bool:
	var t := terrain
	var i := x + y * t.sy + z * t.sz
	var step := [1, t.sy, t.sz]
	if sgn > 0:
		i += step[ax]
	var a: int = step[(ax + 1) % 3]
	var b: int = step[(ax + 2) % 3]
	for o in [0, a, b, a + b]:
		if t.d[i + o] > CORNER_ROOM:
			return true
	return false


## The ground opens up from where you are, straight up into the open air
## (no ores dug out by it).
func open_up(h: Vector3) -> void:
	var top := h.y
	while top < h.y + DEPTH + 2.0 and terrain.sample0(h.x, top, h.z) < HEAD_ROOM + 0.3:
		top += 0.2
	var y := h.y
	while y <= top + 0.01:
		terrain.carve(Vector3(h.x, y, h.z), FREE_R)
		y += 0.35
	_after_dig(Vector3(h.x, top, h.z), FREE_R)
	freed += 1
	sfx.dig(h, 0.6, 0.7)
	fx.dust(h + Vector3(0, 0.6, 0), "stone", 1.0)
	main.ui.toast("The ground opens up above you!", Color("#ffd166"))


## Every ore dug out (or no digging for a while), and you're off the island:
## it grows back as it was, with new ores in it.
func _refill_check() -> void:
	if prof_on or digs == 0:
		return
	if alive_count() > 0 and clock - last_dig < REFILL:
		return
	if Vector2(player.head.x - AT.x, player.head.z - AT.z).length() < R + 6.0:
		return
	refill()


func refill() -> void:
	terrain.reset()
	_roll_pockets()
	# (the ore colours on the outside change too)
	terrain.queue_all()
	_reset_blades()
	for rt in roots:
		rt["falling"] = false
		rt["gone"] = false
		(rt["node"] as Node3D).global_position = rt["at"]
		(rt["node"] as Node3D).visible = true
	for p in picks:
		if int(p["held"]) < 0:
			p["resting"] = true
			(p["node"] as Node3D).global_transform = p["home"]
	digs = 0
	refills += 1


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
	tag.no_depth_test = true
	tag.position = Vector3(0, 0.72, 0)
	root.add_child(tag)
	return root


## All six pickaxes in a pile: PickProfessor comes and mines half the mine in
## 5 seconds: he tunnels from the pile to half the ores still in the ground
## (nearest first, one to the next) and digs each out, for you.
func summon() -> void:
	if prof_on:
		return
	prof_on = true
	prof_t = 0.0
	prof_next = 0
	prof_earned = 0
	prof_mined = 0
	prof_visits += 1
	var pile := Vector3.ZERO
	for e in _all_picks():
		pile += (e[0] as Node3D).global_position
	pile /= 6.0
	prof = _make_prof()
	add_child(prof)
	var start := pile + Vector3(0, 0.45, 0)
	prof.global_position = start
	prof_last = start
	fx.burst(start, Color("#ffd166"), 30, 3.0, 0.8)
	sfx._play2d("whoosh", 0.7, 1.2)
	var left := []
	for k in range(pockets.size()):
		if pockets[k]["alive"]:
			left.append(k)
	var want := int(ceil(left.size() / 2.0))
	prof_targets = []
	prof_path = [start]
	var at := pile
	while prof_targets.size() < want and not left.is_empty():
		var best := 0
		for k in range(left.size()):
			if (pockets[left[k]]["pos"] as Vector3).distance_to(at) < (pockets[left[best]]["pos"] as Vector3).distance_to(at):
				best = k
		var bi: int = left[best]
		prof_targets.append(bi)
		at = pockets[bi]["pos"]
		prof_path.append(at)
		left.remove_at(best)
	# the same speed all the way, so he's done in time
	var total := 0.0
	for k in range(1, prof_path.size()):
		total += (prof_path[k - 1] as Vector3).distance_to(prof_path[k])
	prof_times = PackedFloat32Array([0.35])
	var acc := 0.0
	for k in range(1, prof_path.size()):
		acc += (prof_path[k - 1] as Vector3).distance_to(prof_path[k])
		prof_times.append(0.35 + (PROF_TIME - 0.9) * acc / maxf(total, 0.001))
	main.ui.toast("PickProfessor is here!", Color("#ffd166"), true)
	print("PickProfessor mines %d ores" % prof_targets.size())


## Where he is at time t: along his tunnel.
func _prof_pos(t: float) -> Vector3:
	if t <= prof_times[0] or prof_path.size() < 2:
		return prof_path[0]
	for k in range(1, prof_path.size()):
		if t < prof_times[k]:
			var u := (t - prof_times[k - 1]) / maxf(prof_times[k] - prof_times[k - 1], 1e-4)
			return (prof_path[k - 1] as Vector3).lerp(prof_path[k], u)
	return prof_path[prof_path.size() - 1]


func _prof_step(dt: float) -> void:
	prof_t += dt
	var p := _prof_pos(prof_t)
	# he digs his tunnel as he goes (a ball every 30 cm)
	if prof_t > prof_times[0]:
		var gap := prof_last.distance_to(p)
		var n := maxi(1, ceili(gap / 0.3))
		for k in range(1, n + 1):
			dig(prof_last.lerp(p, float(k) / n), PROF_R, true, -2)
		prof_last = p
	# and reaching each ore: a cave around it, and it's dug out
	while prof_next < prof_targets.size() and prof_t >= prof_times[prof_next + 1]:
		var tk: int = prof_targets[prof_next]
		var tp: Vector3 = pockets[tk]["pos"]
		var got := dig(tp, PROF_CAVE, true, tk)
		if got > 0:
			prof_mined += 1
			prof_earned += got
			sfx.dig(tp, 0.9, randf_range(1.0, 1.25))
		prof_next += 1
	prof.global_position = p
	var to: Vector3 = prof_path[mini(prof_next + 1, prof_path.size() - 1)]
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
	main.ui.toast("PickProfessor mined %d ores: +%d %s!" % [prof_mined, prof_earned, money_name(main.xmas)], Color("#ffd166"), true)
	for p in picks:
		p["held"] = -1
		p["resting"] = true
		p["vel"] = Vector3.ZERO
		(p["node"] as Node3D).global_transform = _home_of(p)
	if mining.held < 0 and mining.other_holder == null:
		mining._lay_down(Mining.PICK_SPOT, 0.3)
		mining.resting = true
		mining.dropped_by_me = true
		mining._rested()
	main_was_resting = true


## DEATH and the ERROR world (the broken map): no pickaxes, no digging, and
## the island goes grey with the rest of the map.
func set_broken() -> void:
	broken = 1
	for p in picks:
		(p["node"] as Node3D).visible = false
	if prof:
		prof.queue_free()
		prof = null
	prof_on = false
	_match_world()


## (the same material as the map's ground: grey once the ERROR world is on)
func _match_world() -> void:
	var lv: Level = main.level
	if not lv.has_node("world_solid"):
		return
	var gm: Material = (lv.get_node("world_solid") as MeshInstance3D).material_override
	if gm == null or gm == mat or gm == lv.world_mat:
		return
	mat = gm
	terrain.mat = gm
	for mi in terrain.chunk_mi:
		if mi != null:
			(mi as MeshInstance3D).material_override = gm
	blades.material_override = gm
	for rt in roots:
		(rt["node"] as MeshInstance3D).material_override = gm
