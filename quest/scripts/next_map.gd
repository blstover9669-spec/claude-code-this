class_name NextMap
extends Node3D
## (build 88) What the ending's loading bar loads: the map's main island, the
## one you spawn on (the Meadow), with everything taken off it: no trees, no
## mushrooms, no boards, no path, no pond, nothing. The very same shape: its
## triangles are the first ones of the map's, its two colliders the first two.
## (One day that's the new map.) It isn't saved: the next time the game's
## opened you're on the normal map.

## where its middle is: high up, and so far out that nothing of the normal map
## is in sight
const AT := Vector3(0, 620, -1700)
## the main island's corners in world_solid, and its colliders (the grass and
## the earth; the rock): tools/real/recipe.json's first "island"
const CORNERS := 9942
const COLS := [0, 1]
## how far down its side goes (grass, earth, layers of rock)
const SIDE := 2.4
## you come in from this high up, so you see all of it first
const DROP := 12.0
## fall this far under the grass and you're back on it
const FALL := 34.0
## it's "on the island" anywhere around here (falling off it too)
const NEAR := 300.0

var main
var inside := false
var shown: Node3D
var cols := PackedInt32Array()
var falls := 0
var snow_was := false


func setup(p_main) -> void:
	main = p_main


## Is that spot on the island (or around it)?
static func holds(p: Vector3) -> bool:
	return absf(p.x - AT.x) < NEAR and absf(p.z - AT.z) < NEAR and absf(p.y - AT.y) < NEAR


func load_it() -> void:
	if shown != null:
		return
	var lv: Level = main.level
	for i in COLS:
		cols.append(lv.phys.copy(i, AT))
	shown = Node3D.new()
	shown.name = "Island"
	shown.top_level = true
	shown.visible = false
	add_child(shown)
	shown.global_position = AT
	if main.real != null:
		# (REAL SCRAMBLE's own. Its scripts aren't in the Quest copy: nothing
		# here may name them)
		for mi in main.real.bare_island():
			shown.add_child(mi)
		return
	var own := _closed(lv.solid_verts.slice(0, CORNERS), lv.solid_norms.slice(0, CORNERS), lv.solid_cols.slice(0, CORNERS))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = own[0]
	arr[Mesh.ARRAY_NORMAL] = own[1]
	arr[Mesh.ARRAY_COLOR] = own[2]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _look()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.add_child(mi)


## From underneath you'd look in between its side and its rock (on the map
## nobody gets there; here you can climb all around it): a ring of the same
## rock from the side's bottom edge inwards.
static func _closed(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray) -> Array:
	for t in range(0, CORNERS, 3):
		var edge := []
		for k in range(3):
			var p := v[t + k]
			if absf(p.y + SIDE) < 0.05 and Vector2(p.x, p.z).length() > 23.7:
				edge.append(p)
		if edge.size() != 2:
			continue
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		# (seen from below: clockwise)
		if (b - a).cross(Vector3(-a.x, 0, -a.z)).y < 0.0:
			a = edge[1]
			b = edge[0]
		var ai := Vector3(a.x * 0.88, a.y, a.z * 0.88)
		var bi := Vector3(b.x * 0.88, b.y, b.z * 0.88)
		var col := c[t] * 0.92
		col.a = c[t].a
		for p: Vector3 in [a, b, bi, a, bi, ai]:
			v.append(p)
			n.append(Vector3.DOWN)
			c.append(col)
	return [v, n, c]


## The map's own look, never with snow (Christmas is over here), and only
## grass, no flowers in it.
func _look() -> Material:
	var lv: Level = main.level
	var m: ShaderMaterial = lv._plain_look()
	var code: String = m.shader.code
	# (SteamVR copy: both of its looks, the usual one and MORE REALISTIC)
	if lv.tex_codes.has(m):
		var both: Array = lv.tex_codes[m]
		for i in range(both.size()):
			both[i] = _no_flowers(both[i])
	m.shader.code = _no_flowers(code)
	return m


static func _no_flowers(code: String) -> String:
	return code.replace("wpos, true);", "wpos, false);")


## The same place as on the map, by the edge, all of the island in front of
## you (friends side by side).
func spawn() -> Vector3:
	var slot: int = main.net.my_slot if main.net.in_room() else -1
	var off := Vector3.ZERO if slot < 0 else Vector3(cos(TAU * slot / 8.0), 0, sin(TAU * slot / 8.0)) * 1.6
	return AT + main.level.spawn + off


func enter() -> void:
	load_it()
	shown.visible = true
	inside = true
	var lv: Level = main.level
	# (only the island: no snow and no fireflies around you)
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
	main.vents._move_to(main.player.spawn_point + Vector3(0, DROP, 0), Vector3(0, 0, -1))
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
