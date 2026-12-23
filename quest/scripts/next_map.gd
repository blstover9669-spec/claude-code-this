class_name NextMap
extends Node3D
## (build 86) What the ending's loading bar loads: an island, and nothing on
## it. (One day that's the new map.) It isn't saved: the next time the game's
## opened you're on the normal map.
## The ground is a grid of numbers like the SHROOM MINE island's (made by
## tools/make_island.py), but you can't dig here, so what you see of it is
## ready-made from the same numbers (run the game with --bake-island after
## changing them).

## the middle of its grass: high up, and so far out that nothing of the normal
## map is in sight
const AT := Vector3(0, 620, -1700)
## (the same numbers as in tools/make_island.py)
const GROUND := "res://data/island_ground.bin"
const MESH := "res://data/island_mesh.res"
const CELL := 0.75
const HALF := 30.0
const LOW := -18.9
const HIGH := 3.6
## fall this far under the grass and you're back on it
const FALL := 34.0
## it's "on the island" anywhere around here (falling off it too)
const NEAR := 300.0
## What it's made of, by how far under the grass each spot is: grass on top, a
## green lip hanging over the edge (further down here than there), a band of
## earth, then rock, darker the further down: like every island of the map.
## (COLOR: r is 0 to 4 m under the grass, b 0 to 20 m, g how light the facet
## is. The alpha it gives back is the SteamVR copy's texture for it: grass,
## earth, stone.)
const ISLE_FN := """
vec4 isle(vec4 v, vec3 p) {
	float down = v.r < 0.99 ? v.r * 4.0 : v.b * 20.0;
	float a = atan(p.z - (%.1f), p.x - (%.1f));
	float lip = 0.62 + 0.13 * sin(a * 43.0 + 1.7 * sin(a * 17.0)) + 0.10 * sin(a * 97.0 + 2.0);
	float dirt = 1.75 + 0.20 * sin(a * 31.0 + 2.0 * sin(a * 11.0) + 1.0) + 0.08 * sin(a * 83.0);
	float w = max(fwidth(down), 0.0001);
	vec3 grass = vec3(0.23, 0.6, 0.1);
	vec3 side = vec3(0.15, 0.46, 0.08);
	vec3 earth = vec3(0.17, 0.075, 0.035);
	float t = clamp((down - 1.75) / 12.5, 0.0, 1.0);
	vec3 rock = mix(mix(vec3(0.31, 0.25, 0.39), vec3(0.16, 0.14, 0.29), smoothstep(0.12, 0.5, t)), vec3(0.1, 0.08, 0.21), smoothstep(0.5, 1.0, t));
	float k1 = clamp((down - 0.26) / w + 0.5, 0.0, 1.0);
	float k2 = clamp((down - lip) / w + 0.5, 0.0, 1.0);
	float k3 = clamp((down - dirt) / w + 0.5, 0.0, 1.0);
	vec3 c = mix(mix(mix(grass, side, k1), earth, k2), rock, k3);
	float cls = k3 > 0.5 ? 5.0 : (k2 > 0.5 ? 3.0 : (k1 > 0.5 ? 15.0 : 0.0));
	// (the rock's facets, each a bit lighter or darker)
	c *= 1.0 + (0.18 * v.g - 0.09) * max(k3, k2 * 0.5);
	return vec4(c, 0.5 + (cls + 0.5) / 64.0);
}
"""

var main
var inside := false
## what's solid, and what you see
var ground: VoxelTerrain
var shown: MeshInstance3D
var col := -1
var mat: Material
var falls := 0
var snow_was := false


func setup(p_main) -> void:
	main = p_main


## Is that spot on the island (or around it)?
static func holds(p: Vector3) -> bool:
	return absf(p.x - AT.x) < NEAR and absf(p.z - AT.z) < NEAR and absf(p.y - AT.y) < NEAR


# ================================================================== making it

func load_it() -> void:
	if ground != null:
		return
	ground = _numbers()
	col = main.level.phys.add_grid(ground, "grass")
	mat = _look()
	shown = MeshInstance3D.new()
	shown.name = "Island"
	shown.top_level = true
	shown.visible = false
	shown.mesh = load(MESH)
	if main.real != null:
		# (round, not in facets)
		var arr := (shown.mesh as ArrayMesh).surface_get_arrays(0)
		arr[Mesh.ARRAY_NORMAL] = _round(arr[Mesh.ARRAY_VERTEX])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		shown.mesh = am
	shown.material_override = mat
	# (your shadow falls on it, its own doesn't: that only drew lines on the grass)
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
	shown.global_position = AT


## Which way the ground faces at every corner, from its numbers (from the
## facets around it there'd be faint lines in the light).
func _round(v: PackedVector3Array) -> PackedVector3Array:
	var known := {}
	var out := PackedVector3Array()
	out.resize(v.size())
	const E := CELL
	for i in range(v.size()):
		var k := Vector3i((v[i] * 400.0).round())
		if not known.has(k):
			var p := v[i] + AT
			known[k] = Vector3(ground.sample(p.x + E, p.y, p.z) - ground.sample(p.x - E, p.y, p.z), ground.sample(p.x, p.y + E, p.z) - ground.sample(p.x, p.y - E, p.z),
				ground.sample(p.x, p.y, p.z + E) - ground.sample(p.x, p.y, p.z - E)).normalized()
		out[i] = known[k]
	return out


func _numbers() -> VoxelTerrain:
	var vt := VoxelTerrain.new()
	vt.name = "IslandGround"
	add_child(vt)
	vt.setup(AT + Vector3(-HALF, LOW, -HALF), Vector3(HALF * 2.0, HIGH - LOW, HALF * 2.0), CELL)
	if not vt.load_ground(GROUND):
		push_error("the island's ground isn't there")
	return vt


## (--bake-island) What you see of it, from its numbers: one mesh around its
## middle, in facets, every corner right on the surface, smaller facets where
## it bends more, with how far under the grass every corner is (ISLE_FN).
func bake() -> void:
	var vt := _numbers()
	vt.queue_all()
	vt.build_all()
	var v := PackedVector3Array()
	for mi in vt.chunk_mi:
		if mi != null:
			v.append_array(((mi as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	for i in range(v.size()):
		v[i] = _onto(vt, v[i])
	for i in range(2):
		v = _finer(vt, v, 0.03)
	var tops := _tops(vt)
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for t in range(0, v.size(), 3):
		var mid := (v[t] + v[t + 1] + v[t + 2]) / 3.0
		var g := MineIsland._hash(floori(mid.x * 1.4), floori(mid.y * 1.4), floori(mid.z * 1.4), 11)
		var fn := (v[t + 2] - v[t]).cross(v[t + 1] - v[t]).normalized()
		for k in range(3):
			var p := v[t + k]
			var fx := (p.x - vt.origin.x) / CELL
			var fz := (p.z - vt.origin.z) / CELL
			var i := int(fx) + int(fz) * vt.nx
			var top := lerpf(lerpf(tops[i], tops[i + 1], fx - int(fx)), lerpf(tops[i + vt.nx], tops[i + vt.nx + 1], fx - int(fx)), fz - int(fz))
			var down := maxf(0.0, top - p.y)
			n.append(fn)
			c.append(Color(minf(down / 4.0, 1.0), g, minf(down / 20.0, 1.0), 1.0))
	for i in range(v.size()):
		v[i] -= AT
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = v
	all[Mesh.ARRAY_NORMAL] = n
	all[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	var err := ResourceSaver.save(am, MESH, ResourceSaver.FLAG_COMPRESS)
	print("baked %s: %d facets (%s)" % [MESH, v.size() / 3, error_string(err)])


## How high the grass is over each column of the grid (past the edge: as high
## as the edge beside it).
static func _tops(vt: VoxelTerrain) -> PackedFloat32Array:
	var tops := PackedFloat32Array()
	for z in range(vt.nz):
		for x in range(vt.nx):
			var p := vt.point(x, 0, z)
			tops.append(_top(vt, p.x, p.z))
	for k in range(5):
		var was := tops.duplicate()
		for z in range(1, vt.nz - 1):
			for x in range(1, vt.nx - 1):
				var j := x + z * vt.nx
				if was[j] == -INF:
					tops[j] = maxf(maxf(was[j - 1], was[j + 1]), maxf(was[j - vt.nx], was[j + vt.nx]))
	return tops


## The spot on the surface nearest to one close to it.
static func _onto(vt: VoxelTerrain, p: Vector3) -> Vector3:
	for k in range(4):
		var e := CELL * 0.25
		var g := Vector3(vt.sample(p.x + e, p.y, p.z) - vt.sample(p.x - e, p.y, p.z), vt.sample(p.x, p.y + e, p.z) - vt.sample(p.x, p.y - e, p.z),
			vt.sample(p.x, p.y, p.z + e) - vt.sample(p.x, p.y, p.z - e)) / (2.0 * e)
		var l2 := g.length_squared()
		if l2 < 0.01:
			break
		p -= g * clampf(vt.sample(p.x, p.y, p.z) / l2, -CELL * 0.3, CELL * 0.3)
	return p


## Every edge whose middle is further than that from the surface is split
## there (the same for both facets on it, so no gaps).
static func _finer(vt: VoxelTerrain, v: PackedVector3Array, off: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for t in range(0, v.size(), 3):
		var q := [v[t], v[t + 1], v[t + 2]]
		var m := []
		var cut := 0
		for k in range(3):
			var h: Vector3 = ((q[k] as Vector3) + (q[(k + 1) % 3] as Vector3)) * 0.5
			var far := absf(vt.sample(h.x, h.y, h.z)) > off
			m.append(_onto(vt, h) if far else null)
			cut += 1 if far else 0
		if cut == 0:
			out.append_array(PackedVector3Array(q))
		elif cut == 3:
			out.append_array(PackedVector3Array([q[0], m[0], m[2], m[0], q[1], m[1], m[2], m[1], q[2], m[0], m[1], m[2]]))
		elif cut == 1:
			var k := 0 if m[0] != null else (1 if m[1] != null else 2)
			out.append_array(PackedVector3Array([q[k], m[k], q[(k + 2) % 3], m[k], q[(k + 1) % 3], q[(k + 2) % 3]]))
		else:
			# (k: the edge that isn't split)
			var k := 0 if m[0] == null else (1 if m[1] == null else 2)
			var a: Vector3 = q[k]
			var b: Vector3 = q[(k + 1) % 3]
			var c: Vector3 = q[(k + 2) % 3]
			var bc: Vector3 = m[(k + 1) % 3]
			var ca: Vector3 = m[(k + 2) % 3]
			out.append_array(PackedVector3Array([ca, bc, c]))
			if a.distance_squared_to(bc) < b.distance_squared_to(ca):
				out.append_array(PackedVector3Array([a, b, bc, a, bc, ca]))
			else:
				out.append_array(PackedVector3Array([a, b, ca, b, bc, ca]))
	return out


## The map's own look with the island's colors: never with snow (Christmas is
## over here), and only grass, no flowers in it. In REAL SCRAMBLE real grass,
## earth and rock.
func _look() -> Material:
	var lv: Level = main.level
	if main.real != null:
		return RealLib.mat(real_code(), {"rock": "cliff", "grass": "grass", "soil": "soil", "green": "green"})
	var m: ShaderMaterial = lv._plain_look()
	var code: String = m.shader.code
	# (SteamVR copy: both of its looks, the usual one and MORE REALISTIC)
	if lv.tex_codes.has(m):
		var both: Array = lv.tex_codes[m]
		for i in range(both.size()):
			both[i] = _isle_code(both[i])
	m.shader.code = _isle_code(code)
	return m


static func fn() -> String:
	return ISLE_FN % [AT.z, AT.x]


## The map's shader, but what color the ground is comes from isle().
static func _isle_code(code: String) -> String:
	return code.replace("void fragment() {", fn() + "void fragment() {\n\tvec4 made = isle(COLOR, wpos);").replace("wpos, true);", "wpos, false);") \
		.replace("(COLOR.rgb, COLOR.a,", "(made.rgb, made.a,").replace("detailed(COLOR.rgb,", "detailed(made.rgb,")


## (REAL SCRAMBLE) The SHROOM MINE's real rock, earth and grass, the same way;
## in two sizes (like the Meadow's grass), so on something this big it never
## lines up with itself.
const TWO_SIZES := """
vec4 tri2(sampler2D t, vec3 p, vec3 q, vec3 w, float k) {
	return mix(tri(t, p, w), tri(t, q, w), k);
}
vec4 tri2_n(sampler2D t, vec3 p, vec3 q, vec3 w, inout vec3 n, float k) {
	vec3 n2 = n;
	vec4 a = tri_n(t, p, w, n, 1.0);
	vec4 b = tri_n(t, q, w, n2, 1.0);
	n = normalize(mix(n, n2, k));
	return mix(a, b, k);
}
"""


static func real_code() -> String:
	var c: String = RealLib.MINE.replace("//VARY", "//VARY" + fn() + TWO_SIZES)
	for r in [["vec3 c0 = COLOR.rgb;", "vec3 c0 = isle(COLOR, wp).rgb;"], ["float dug = 1.0 - step(0.5, COLOR.a);", "float dug = 0.0;"],
			["	float mid = n3(op * 0.37);", "	float mid = n3(op * 0.37);\n	vec3 q2 = vec3(op.x * 0.79 - op.z * 0.61, op.y, op.x * 0.61 + op.z * 0.79);\n	float alt = smoothstep(0.42, 0.58, n3(op * 0.17));"],
			["tri_n(grass_n, op * 0.52, w, nn, 1.0)", "tri2_n(grass_n, op * 0.52, q2 * 0.31, w, nn, alt)"], ["tri(grass_a, op * 0.52, w)", "tri2(grass_a, op * 0.52, q2 * 0.31, w, alt)"],
			["tri_n(rock_n, op * 0.40, w, nn, 1.0)", "tri2_n(rock_n, op * 0.40, q2 * 0.23, w, nn, alt)"], ["tri(rock_a, op * 0.40, w)", "tri2(rock_a, op * 0.40, q2 * 0.23, w, alt)"]]:
		assert(c.contains(r[0]))
		c = c.replace(r[0], r[1])
	return c


## How high the grass is there (-INF: nothing there).
func top_at(x: float, z: float) -> float:
	return _top(ground, x, z)


static func _top(vt: VoxelTerrain, x: float, z: float) -> float:
	var y := AT.y + HIGH
	var was := vt.sample(x, y, z)
	while y > AT.y + LOW:
		var now := vt.sample(x, y - 0.2, z)
		if now < 0.0:
			return y - 0.2 * was / (was - now)
		was = now
		y -= 0.2
	return -INF


# =================================================================== being there

## Where you come in: the middle of the grass (friends side by side).
func spawn() -> Vector3:
	var slot: int = main.net.my_slot if main.net.in_room() else -1
	var off := Vector3.ZERO if slot < 0 else Vector3(cos(TAU * slot / 8.0), 0, sin(TAU * slot / 8.0)) * 1.6
	return Vector3(AT.x + off.x, top_at(AT.x + off.x, AT.z + off.z) + 1.5, AT.z + off.z)


func enter(turn := Vector3(0, 0, -1)) -> void:
	load_it()
	shown.visible = true
	inside = true
	var lv: Level = main.level
	# (only an island: no snow and no fireflies around you)
	lv.bare = true
	lv.fireflies.visible = false
	snow_was = lv.snowfall != null and lv.snowfall.visible
	if lv.snowfall:
		lv.snowfall.visible = false
	# (you come in in the morning)
	main.day_clock = 0.0
	if main.real:
		main.real.on_island(true)
		main.real.sky.clock = 105.0
	main.player.spawn_point = spawn()
	main.player.needs_spawn = false
	main.vents._move_to(main.player.spawn_point, turn)
	print("Loaded: the island")


## Somewhere else again (the owner's try-out starts over, say).
func leave() -> void:
	if not inside:
		return
	inside = false
	shown.visible = false
	var lv: Level = main.level
	lv.bare = false
	if lv.snowfall:
		lv.snowfall.visible = snow_was
	if main.real:
		main.real.on_island(false)
	lv.set_night(lv.night)
	main.player.spawn_point = lv.spawn


func update(_dt: float, _now: float) -> void:
	if not inside:
		return
	var p: VRPlayer = main.player
	if not holds(p.head) and not p.needs_spawn:
		leave()
	elif p.head.y < AT.y - FALL and not p.needs_spawn:
		falls += 1
		p.respawn()
