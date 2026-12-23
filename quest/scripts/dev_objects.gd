class_name DevObjects
extends Node3D
## (V2.8.0) The Developer menu's Objects tab (the developer, and V2.9.0
## DEVELOPERs; not CO-DEVELOPERs). Every tree, mushroom, boulder, deck and
## shelf step the map is made of can be picked: turn on PointToObject, point
## the blue line at one
## and pull the right trigger (the right mouse button on a computer). It
## turns blue and its name shows on the menu. Then:
##   Position  Y X Z  where it stands (the middle of its bottom), in meters
##   Scale     Y X Z  how big it is each way (1 is its own size; up to
##                    999.9 for everyone who has this tab, since build 75)
##   Rotation  Y X Z  (build 76) how far it's turned each way, in degrees,
##                    around the middle of its bottom
##   Physics     it falls, lands, and hands can knock it about
##   Collisions  whether you bump into it (ON for anything solid; an object
##               with no collisions of its own gets a box around it)
##   Rotation    (build 76) ON: physics turns it too (it tips over edges,
##               rolls, and spins when a hand hits it off its middle); OFF:
##               it keeps how it's turned while physics moves it
##   Delete, Undo, Redo
## In a room everyone sees every change (the host checks they come from the
## developer, and keeps them for anyone who joins later); they last until the
## room closes. Offline: until you leave the game.
## How: the map is one big mesh (quick to draw), so an object that changes is
## taken out of it into a mesh of its own, and its colliders are swapped for
## copies that go wherever it goes.

const NAMES := {"mushroom": "Mushroom", "tree": "Tree", "boulder": "Boulder", "deck": "Deck", "shelf": "Shelf step",
	"house": "Mushroom house", "log": "Hollow log", "ship": "Shroomship", "geode": "Geode"}
## an object with no collisions of its own, given some: a box of this
const MATS := {"mushroom": "cap", "tree": "wood", "boulder": "stone", "deck": "wood", "shelf": "wood",
	"house": "wood", "log": "wood", "ship": "wood", "geode": "stone"}
const G := 9.8
## how far the pointer picks
const REACH := 40.0
## the sizes it can have (build 75: up to 999.9 for everyone who has this
## tab; before, 20, with 100 and then 999.9 for the developer alone), and
## how far from the middle of the map it can go
const SCALE_MIN := 0.05
const SCALE_MAX := 999.9
const MAX_XZ := 400.0
const MIN_Y := -60.0
const MAX_Y := 250.0
## where its own colliders wait while copies stand in for them
const AWAY := 3000.0
## physics: how often a moving object goes to the room, how hard a hand
## knocks it, its top speed, the lowest it falls before it goes back
const SEND_EVERY := 0.1
const KNOCK := 0.9
const MAX_SPEED := 14.0
const LOST_Y := -50.0
## (build 76) physics turning: its top spin (turns a second, in radians),
## how much the ground holds it back when it slides, and the directions its
## outside is looked at in (the points it touches things with)
const MAX_SPIN := 14.0
const FRICTION := 0.6
const DIRS := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
	Vector3(1, 1, 0), Vector3(1, -1, 0), Vector3(-1, 1, 0), Vector3(-1, -1, 0), Vector3(1, 0, 1), Vector3(1, 0, -1),
	Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3(0, 1, 1), Vector3(0, 1, -1), Vector3(0, -1, 1), Vector3(0, -1, -1),
	Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, 1, 1), Vector3(-1, 1, -1),
	Vector3(-1, -1, 1), Vector3(-1, -1, -1)]
const BLUE := Color("#3d8bff")
## undo goes back this far
const HISTORY := 80

var main
var level: Level
var phys: Phys
var objs: Array = []
## per object, once worked out: its box (as the map has it) and its pivot
var boxes: Array = []
var pivots := PackedVector3Array()
var names := PackedStringArray()
## working them all out in the background (for the pointer)
var task := -1
var _bg_boxes: Array = []
## changed objects: index -> {"p": pivot position, "s": scale, "r": how it's
## turned (degrees, Y X Z; build 76), "d": deleted, "c": collisions, "f":
## physics, "ro": physics may turn it (build 76)}
var states := {}
## objects taken out of the map's mesh: index -> {"node", "snaps" (its
## colliders as they were), "copies", "extra" (a box, for one with none),
## "vel", "shown" (where it's drawn), "turn" (how it's turned as drawn),
## "spin", "home", "home_r", "rest", "sleep", "still", "check_at", and its
## outside's points: "pts" (once), "hull" (as big as it is now), "hull_s"}
var parts := {}
## spare collider copies from before a reset, to use again
var spare := {}
## the map's vertices with the taken-out objects squashed to nothing
var work := PackedVector3Array()
var merged_dirty := false
var selected := -1
var highlight: MeshInstance3D
var undo: Array = []
var redo: Array = []
## objects this game moves by physics (others' come from the room)
var sim := {}
var send_at := {}
var knock_in := {}
var hands_last := {}
var clock := 0.0
## (self-test) everything sent
var sent: Array = []


## (build 89) Another map: what was moved about on the old one is gone with it.
func map_changed() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		_bg_boxes = []
	for i in parts:
		var part: Dictionary = parts[i]
		(part["node"] as Node).queue_free()
		for c in part["copies"]:
			phys.park(c)
		if int(part["extra"]) >= 0:
			phys.park(int(part["extra"]))
	for d in [parts, states, sim, send_at, knock_in, spare]:
		(d as Dictionary).clear()
	undo.clear()
	redo.clear()
	work = PackedVector3Array()
	merged_dirty = false
	selected = -1
	if highlight:
		highlight.visible = false
	boxes = []
	pivots = PackedVector3Array()
	names = PackedStringArray()
	setup(main)


func setup(p_main) -> void:
	main = p_main
	level = main.level
	phys = level.phys
	objs = level.data.get("objects", [])
	boxes.resize(objs.size())
	pivots.resize(objs.size())
	var count := {}
	for o in objs:
		var k := str(o["k"])
		count[k] = int(count.get(k, 0)) + 1
		names.append("%s %d" % [NAMES.get(k, k.capitalize()), count[k]])


func _solid() -> MeshInstance3D:
	return level.get_node("world_solid") as MeshInstance3D


# ==================================================== what each object is

## Its box and pivot (worked out the first time they're needed).
func info(i: int) -> void:
	if boxes[i] != null:
		return
	boxes[i] = _box_of(level.solid_verts, objs[i])
	_set_pivot(i)


func _set_pivot(i: int) -> void:
	var b: AABB = boxes[i]
	pivots[i] = Vector3(b.get_center().x, b.position.y, b.get_center().z)


static func _box_of(v: PackedVector3Array, o: Dictionary) -> AABB:
	var s0 := int(o["s"][0])
	var sn := int(o["s"][1])
	var b := AABB(v[s0], Vector3.ZERO)
	for k in range(s0 + 1, s0 + sn):
		b = b.expand(v[k])
	return b


## Are they all worked out (for the pointer)? Starts it in the background.
func all_known() -> bool:
	if task >= 0 and WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		for i in range(objs.size()):
			if boxes[i] == null:
				boxes[i] = _bg_boxes[i]
				_set_pivot(i)
		_bg_boxes = []
	if not boxes.has(null):
		return true
	if task < 0:
		_bg_boxes = []
		_bg_boxes.resize(objs.size())
		task = WorkerThreadPool.add_task(_index_all.bind(level.solid_verts, objs))
	return false


func _index_all(v: PackedVector3Array, list: Array) -> void:
	for i in range(list.size()):
		_bg_boxes[i] = _box_of(v, list[i])


## (self-test) all of them, right now
func know_all_now() -> void:
	for i in range(objs.size()):
		info(i)


func has_cols(i: int) -> bool:
	return int(objs[i]["c"][1]) > 0


func kind(i: int) -> String:
	return str(objs[i]["k"])


func points(i: int) -> int:
	return int(objs[i]["s"][1])


func colliders(i: int) -> int:
	return int(objs[i]["c"][1])


# ================================================================ states

## How it is now (as the map has it, unless it was changed).
func state(i: int) -> Dictionary:
	if states.has(i):
		return states[i]
	return base(i)


func base(i: int) -> Dictionary:
	info(i)
	return {"p": pivots[i], "s": Vector3.ONE, "r": Vector3.ZERO, "d": false, "c": has_cols(i), "f": false, "ro": true}


func changed(i: int) -> bool:
	return states.has(i)


static func _same(a: Dictionary, b: Dictionary) -> bool:
	return (a["p"] as Vector3).is_equal_approx(b["p"]) and (a["s"] as Vector3).is_equal_approx(b["s"]) \
		and (a["r"] as Vector3).is_equal_approx(b["r"]) and a["d"] == b["d"] and a["c"] == b["c"] and a["f"] == b["f"] \
		and a["ro"] == b["ro"]


## A state with everything in range.
func _clean(st: Dictionary) -> Dictionary:
	var p: Vector3 = st["p"]
	var s: Vector3 = st["s"]
	var r: Vector3 = st.get("r", Vector3.ZERO)
	return {"p": Vector3(clampf(p.x, -MAX_XZ, MAX_XZ), clampf(p.y, MIN_Y, MAX_Y), clampf(p.z, -MAX_XZ, MAX_XZ)),
		"s": Vector3(clampf(s.x, SCALE_MIN, SCALE_MAX), clampf(s.y, SCALE_MIN, SCALE_MAX), clampf(s.z, SCALE_MIN, SCALE_MAX)),
		"r": Vector3(wrap_deg(r.x), wrap_deg(r.y), wrap_deg(r.z)),
		"d": bool(st["d"]), "c": bool(st["c"]), "f": bool(st["f"]), "ro": bool(st.get("ro", true))}


## For the room: plain numbers.
static func pack(st: Dictionary) -> Dictionary:
	var p: Vector3 = st["p"]
	var s: Vector3 = st["s"]
	var r: Vector3 = st.get("r", Vector3.ZERO)
	return {"p": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)],
		"s": [snappedf(s.x, 0.001), snappedf(s.y, 0.001), snappedf(s.z, 0.001)],
		"r": [snappedf(r.x, 0.01), snappedf(r.y, 0.01), snappedf(r.z, 0.01)],
		"d": st["d"], "c": st["c"], "f": st["f"], "ro": bool(st.get("ro", true))}


## From the room (anything wrong: null).
static func unpack(d) -> Variant:
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var p = d.get("p")
	var s = d.get("s")
	var r = d.get("r", [0, 0, 0])
	if typeof(p) != TYPE_ARRAY or typeof(s) != TYPE_ARRAY or typeof(r) != TYPE_ARRAY \
			or p.size() != 3 or s.size() != 3 or r.size() != 3:
		return null
	for a in [p, s, r]:
		for v in a:
			if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
				return null
			if is_nan(float(v)) or is_inf(float(v)):
				return null
	return {"p": Vector3(p[0], p[1], p[2]), "s": Vector3(s[0], s[1], s[2]), "r": Vector3(r[0], r[1], r[2]),
		"d": bool(d.get("d", false)), "c": bool(d.get("c", true)), "f": bool(d.get("f", false)), "ro": bool(d.get("ro", true))}


## (build 76) A turn (degrees, Y X Z as the boxes have them) as a Basis,
## and back; and an angle as -180 (not included) to 180.
static func basis_of(r: Vector3) -> Basis:
	if r == Vector3.ZERO:
		return Basis.IDENTITY
	return Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))


static func degrees_of(b: Basis) -> Vector3:
	var e := b.get_euler()
	return Vector3(wrap_deg(rad_to_deg(e.x)), wrap_deg(rad_to_deg(e.y)), wrap_deg(rad_to_deg(e.z)))


static func wrap_deg(a: float) -> float:
	return 180.0 - fposmod(180.0 - a, 360.0)


## Put object i the way `st` says (in this game only). `snap`: drawn there
## straight away (not: it glides there, like someone else's moving object).
func apply(i: int, st: Dictionary, snap := true) -> void:
	if i < 0 or i >= objs.size():
		return
	st = _clean(st)
	var same := _same(st, base(i))
	if same:
		states.erase(i)
	else:
		states[i] = st
	if same and not parts.has(i):
		return
	# (one just taken out of the map starts where it's said to be)
	var fresh := not parts.has(i)
	var part := _part(i)
	if snap or fresh:
		part["shown"] = st["p"]
		part["turn"] = basis_of(st["r"])
	if not st["f"]:
		part["vel"] = Vector3.ZERO
		part["spin"] = Vector3.ZERO
	part["sleep"] = false
	_show(i)


## A change from the menu: here, in the room, and in the undo list.
## `what` says what it was ("Moved", "Deleted", ...).
func change(i: int, st: Dictionary, what: String) -> void:
	var before: Dictionary = state(i).duplicate()
	_local(i, st)
	undo.append({"i": i, "a": before, "b": state(i).duplicate(), "w": what})
	while undo.size() > HISTORY:
		undo.pop_front()
	redo.clear()
	send(i)


## A change made here (physics ON: this game moves it).
func _local(i: int, st: Dictionary) -> void:
	apply(i, st)
	if bool(state(i)["f"]):
		sim[i] = true
		var part: Dictionary = parts[i]
		part["home"] = state(i)["p"]
		part["home_r"] = state(i)["r"]
		part["vel"] = Vector3.ZERO
		part["spin"] = Vector3.ZERO
		part["rest"] = 0.0
		part["still"] = 0.0
	else:
		sim.erase(i)


## Undo: {"i", "w"} of what it put back, or {} if there's nothing.
func undo_last() -> Dictionary:
	if undo.is_empty():
		return {}
	var e: Dictionary = undo.pop_back()
	_local(int(e["i"]), e["a"])
	redo.append(e)
	send(int(e["i"]))
	return e


func redo_last() -> Dictionary:
	if redo.is_empty():
		return {}
	var e: Dictionary = redo.pop_back()
	_local(int(e["i"]), e["b"])
	undo.append(e)
	send(int(e["i"]))
	return e


# ============================================================== the room

## This object's state to the room (the host passes it on).
func send(i: int) -> void:
	var ev := {"t": "ob", "i": i, "st": pack(state(i))}
	sent.append(ev)
	if sent.size() > 200:
		sent.pop_front()
	var net = main.net
	if net == null:
		return
	if net.mode == Net.HOSTING:
		net.send_event_all(ev)
	elif net.mode == Net.JOINED:
		net.send_event_host(ev)


## Hosting: a change from the developer (net checked who it's from). It
## happens here too, and goes on to everyone else.
func host_event(s: int, ev: Dictionary) -> void:
	# (everything in range, sizes up to SCALE_MAX, before it goes on)
	var st = unpack(ev.get("st"))
	if st == null:
		return
	var out := {"t": "ob", "i": ev.get("i", -1), "st": pack(_clean(st))}
	if _take(out, false):
		main.net.send_event_except(s, out)


## The biggest size you may give an object: 999.9 for everyone who has the
## Objects tab (build 75; before, 20, and more for the developer alone).
func my_scale_max() -> float:
	return SCALE_MAX


## In someone's room: a change, or (just after joining) all of them.
func client_event(ev: Dictionary) -> void:
	if str(ev.get("t", "")) == "obs":
		reset_all()
		var all = ev.get("all", [])
		if typeof(all) != TYPE_ARRAY:
			return
		for e in all:
			if typeof(e) == TYPE_DICTIONARY:
				_take(e, true)
	else:
		_take(ev, false)


## A change from the room (a moving one glides there).
func _take(ev: Dictionary, snap: bool) -> bool:
	if level.wreck != null:
		return false
	var i := int(ev.get("i", -1))
	var st = unpack(ev.get("st"))
	if i < 0 or i >= objs.size() or st == null:
		return false
	sim.erase(i)
	apply(i, st, snap or not bool(st["f"]))
	return true


## Every change so far, for someone joining (hosting).
func all_events() -> Dictionary:
	var all := []
	for i in states:
		all.append({"i": i, "st": pack(states[i])})
	return {"t": "obs", "all": all}


## In a room or out: joining someone's room starts from their world (their
## changes come next); leaving one puts the map back. Hosting keeps yours.
func set_online(on: bool, hosting: bool) -> void:
	if on and hosting:
		return
	reset_all()


# ================================================== taking one out of the map

func _part(i: int) -> Dictionary:
	if parts.has(i):
		return parts[i]
	info(i)
	var o: Dictionary = objs[i]
	var s0 := int(o["s"][0])
	var sn := int(o["s"][1])
	var pv: Vector3 = pivots[i]
	var verts := level.solid_verts.slice(s0, s0 + sn)
	for k in range(sn):
		verts[k] -= pv
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = level.solid_norms.slice(s0, s0 + sn)
	arrays[Mesh.ARRAY_COLOR] = level.solid_cols.slice(s0, s0 + sn)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var solid := _solid()
	var mi := MeshInstance3D.new()
	mi.name = "dev_object_%d" % i
	mi.mesh = am
	mi.material_override = solid.material_override
	mi.cast_shadow = solid.cast_shadow
	mi.layers = solid.layers
	# (a child of the map's mesh: hidden with it, and it keeps the map's look)
	solid.add_child(mi)
	mi.transform = Transform3D(Basis.IDENTITY, pv)
	# out of the big mesh: its triangles squashed to a point
	if work.is_empty():
		work = level.solid_verts.duplicate()
	var first := level.solid_verts[s0]
	for k in range(s0, s0 + sn):
		work[k] = first
	merged_dirty = true
	# its colliders go far away; copies that follow it stand in for them
	var c0 := int(o["c"][0])
	var cn := int(o["c"][1])
	var snaps := []
	var reuse: Dictionary = spare.get(i, {})
	spare.erase(i)
	var copies: PackedInt32Array = reuse.get("copies", PackedInt32Array())
	for k in range(cn):
		var snap := phys.snapshot(c0 + k)
		snaps.append(snap)
		if k >= copies.size():
			copies.append(phys.add_copy(snap))
		phys.cx[c0 + k] += AWAY
	var b: AABB = boxes[i]
	var part := {"node": mi, "snaps": snaps, "copies": copies, "extra": int(reuse.get("extra", -1)),
		"vel": Vector3.ZERO, "shown": pv, "turn": Basis.IDENTITY, "spin": Vector3.ZERO, "home": pv,
		"home_r": Vector3.ZERO, "rest": 0.0, "sleep": false, "still": 0.0, "check_at": 0.0}
	parts[i] = part
	return part


## Draw it and put its collisions where it is now.
func _show(i: int) -> void:
	var st := state(i)
	var part: Dictionary = parts[i]
	var at: Vector3 = part["shown"]
	var rot: Basis = part["turn"]
	var s: Vector3 = st["s"]
	var node: MeshInstance3D = part["node"]
	node.transform = Transform3D(rot * Basis.from_scale(s), at)
	node.visible = not st["d"]
	var on: bool = st["c"] and not st["d"]
	var copies: PackedInt32Array = part["copies"]
	var snaps: Array = part["snaps"]
	var pv: Vector3 = pivots[i]
	for k in range(snaps.size()):
		if on:
			phys.place_copy(copies[k], snaps[k], pv, at, s, rot)
		else:
			phys.park(copies[k])
	if snaps.is_empty():
		# no collisions of its own: a box around it when they're turned on
		var ex := int(part["extra"])
		if on:
			if ex < 0:
				ex = phys.add_box(Vector3(0, -5000, 0), Vector3.ONE * 0.1, Basis.IDENTITY, MATS.get(kind(i), "wood"))
				part["extra"] = ex
			var b: AABB = boxes[i]
			phys.set_box(ex, at + rot * ((b.get_center() - pv) * s), (b.size * 0.5 * s).max(Vector3.ONE * 0.03), rot)
		elif ex >= 0:
			phys.park(ex)
	if i == selected:
		_place_highlight()


## Everything back the way the map has it (all changes gone).
func reset_all() -> void:
	for i in parts:
		var part: Dictionary = parts[i]
		(part["node"] as Node).queue_free()
		var c0 := int(objs[i]["c"][0])
		var snaps: Array = part["snaps"]
		var copies: PackedInt32Array = part["copies"]
		for k in range(snaps.size()):
			phys.restore(c0 + k, snaps[k])
			phys.park(copies[k])
		if int(part["extra"]) >= 0:
			phys.park(int(part["extra"]))
		spare[i] = {"copies": copies, "extra": part["extra"]}
	var had := not parts.is_empty()
	parts.clear()
	states.clear()
	sim.clear()
	undo.clear()
	redo.clear()
	send_at.clear()
	work = PackedVector3Array()
	merged_dirty = false
	if had:
		_solid().mesh = level.meshes["world_solid"]
	if selected >= 0:
		_place_highlight()


func _rebuild() -> void:
	merged_dirty = false
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = work
	arrays[Mesh.ARRAY_NORMAL] = level.solid_norms
	arrays[Mesh.ARRAY_COLOR] = level.solid_cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_solid().mesh = am


# ============================================================== picking

## The object a ray meets first: {"i", "t" (how far), "p" (the point)}, or {}.
## (Its exact triangles, wherever it's been moved and however big it is.)
func pick(o: Vector3, d: Vector3) -> Dictionary:
	if not all_known() or d == Vector3.ZERO:
		return {}
	d = d.normalized()
	var cands := []
	for i in range(objs.size()):
		var st := state(i)
		if st["d"]:
			continue
		var s: Vector3 = st["s"]
		var at: Vector3 = parts[i]["shown"] if parts.has(i) else st["p"]
		var back: Basis = ((parts[i]["turn"] as Basis) if parts.has(i) else basis_of(st["r"])).transposed()
		# the ray, in the map's own place for it (turned back, then sized back)
		var o2: Vector3 = pivots[i] + (back * (o - at)) / s
		var d2: Vector3 = (back * d) / s
		var t0 := _ray_box(o2, d2, boxes[i])
		if t0 >= 0.0 and t0 <= REACH:
			cands.append([t0, i, o2, d2])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var best := -1
	var best_t := REACH
	for c in cands:
		if c[0] > best_t:
			break
		var t := _ray_tris(c[1], c[2], c[3], best_t)
		if t < best_t:
			best_t = t
			best = c[1]
	if best < 0:
		return {}
	return {"i": best, "t": best_t, "p": o + d * best_t}


## How far along a ray it enters a box (0 inside, -1 never).
static func _ray_box(o: Vector3, d: Vector3, b: AABB) -> float:
	var t0 := 0.0
	var t1 := INF
	for a in range(3):
		var lo := b.position[a]
		var hi := b.end[a]
		if absf(d[a]) < 1e-9:
			if o[a] < lo or o[a] > hi:
				return -1.0
			continue
		var ta := (lo - o[a]) / d[a]
		var tb := (hi - o[a]) / d[a]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return -1.0
	return t0


func _ray_tris(i: int, o: Vector3, d: Vector3, limit: float) -> float:
	var s0 := int(objs[i]["s"][0])
	var sn := int(objs[i]["s"][1])
	var v := level.solid_verts
	var best := limit
	var dd := d.length_squared()
	var k := s0
	while k + 2 < s0 + sn:
		var hit = Geometry3D.ray_intersects_triangle(o, d, v[k], v[k + 1], v[k + 2])
		if hit != null:
			var t: float = ((hit as Vector3) - o).dot(d) / dd
			if t >= 0.0 and t < best:
				best = t
		k += 3
	return best


func select(i: int) -> void:
	selected = i
	if highlight:
		highlight.queue_free()
		highlight = null
	if i < 0:
		return
	info(i)
	var o: Dictionary = objs[i]
	var s0 := int(o["s"][0])
	var sn := int(o["s"][1])
	var pv: Vector3 = pivots[i]
	var verts := level.solid_verts.slice(s0, s0 + sn)
	for k in range(sn):
		verts[k] -= pv
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = level.solid_norms.slice(s0, s0 + sn)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	highlight = MeshInstance3D.new()
	highlight.name = "DevSelected"
	highlight.mesh = am
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(BLUE, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.grow = true
	m.grow_amount = 0.012
	m.render_priority = 2
	highlight.material_override = m
	highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	highlight.top_level = true
	add_child(highlight)
	_place_highlight()


func _place_highlight() -> void:
	if highlight == null or selected < 0:
		return
	var st := state(selected)
	var at: Vector3 = parts[selected]["shown"] if parts.has(selected) else st["p"]
	var rot: Basis = (parts[selected]["turn"] as Basis) if parts.has(selected) else basis_of(st["r"])
	highlight.global_transform = Transform3D(rot * Basis.from_scale(st["s"]), at)
	highlight.visible = not st["d"]


# ======================================================= every frame

func update(dt: float, now: float) -> void:
	clock = now
	if task >= 0 and WorkerThreadPool.is_task_completed(task):
		all_known()
	if parts.is_empty():
		return
	var solid := _solid()
	for i in parts:
		var node: MeshInstance3D = parts[i]["node"]
		if node.material_override != solid.material_override:
			node.material_override = solid.material_override
	_hands(dt)
	for i in sim.keys():
		if states.has(i) and parts.has(i):
			_simulate(i, dt, now)
		else:
			sim.erase(i)
	# others' moving objects glide to where the room says they are (and turn
	# to how it says they're turned)
	for i in parts:
		if sim.has(i) or not states.has(i):
			continue
		var part: Dictionary = parts[i]
		var to: Vector3 = states[i]["p"]
		var at: Vector3 = part["shown"]
		var moved := false
		if not at.is_equal_approx(to):
			part["shown"] = to if at.distance_to(to) > 6.0 else at.lerp(to, 1.0 - exp(-12.0 * dt))
			moved = true
		var want := basis_of(states[i]["r"])
		var turn: Basis = part["turn"]
		if not turn.is_equal_approx(want):
			var qa := turn.get_rotation_quaternion()
			var qb := want.get_rotation_quaternion()
			var gap := qa.angle_to(qb)
			part["turn"] = want if gap < 0.002 or gap > 2.5 else Basis(qa.slerp(qb, 1.0 - exp(-12.0 * dt)))
			moved = true
		if moved:
			_show(i)
	if merged_dirty:
		_rebuild()


## Everyone's hands (yours and the room's): where and how fast.
var _hand_list: Array = []


func _hands(dt: float) -> void:
	_hand_list.clear()
	if sim.is_empty():
		return
	var pl: VRPlayer = main.player
	for h in pl.hands:
		_hand_list.append(["me%d" % h.side, h.pos, h.vel])
	var net = main.net
	if net == null:
		return
	var seen := {}
	for s in net.avatars:
		var a = net.avatars[s]
		if not is_instance_valid(a):
			continue
		for k in range(a.hands.size()):
			var key := "%d:%d" % [s, k]
			var p: Vector3 = (a.hands[k] as Node3D).global_position
			var last: Vector3 = hands_last.get(key, p)
			_hand_list.append([key, p, (p - last) / maxf(dt, 1e-4)])
			hands_last[key] = p
			seen[key] = true
	for key in hands_last.keys():
		if not seen.has(key):
			hands_last.erase(key)


## Physics (build 76): it falls and lands on the points of its outside (its
## hull: wherever it really sticks out), slides to a stop, and a hand that
## hits it knocks it the way it moved. With Rotation ON it turns like a real
## thing too: it tips over edges, rolls, and spins when it's hit off its
## middle. Still for a moment on the ground: it sleeps (no work) until a hand
## hits it or what holds it up goes.
func _simulate(i: int, dt: float, now: float) -> void:
	var st: Dictionary = states[i]
	var part: Dictionary = parts[i]
	var s: Vector3 = st["s"]
	var turns: bool = st["ro"]
	var rot: Basis = part["turn"]
	var b: AABB = boxes[i]
	var pv: Vector3 = pivots[i]
	var at: Vector3 = st["p"]
	# its middle (from its pivot, as big as it is) and how hard it is to turn
	# (a box's, for each unit of weight)
	var mid := (b.get_center() - pv) * s
	var half := (b.size * s * 0.5).max(Vector3.ONE * 0.02)
	var inv_i := Vector3.ZERO
	if turns:
		inv_i = Vector3(3.0 / (half.y * half.y + half.z * half.z), 3.0 / (half.x * half.x + half.z * half.z),
			3.0 / (half.x * half.x + half.y * half.y))
	var com := at + rot * mid
	var v: Vector3 = part["vel"]
	var w: Vector3 = part["spin"] if turns else Vector3.ZERO
	# hands (yours and the room's) knock it (off its middle: it spins)
	var back := rot.transposed()
	var box := AABB((b.position - pv) * s, b.size * s).grow(0.06)
	var hit := false
	for h in _hand_list:
		var key := "%d/%s" % [i, h[0]]
		var hp: Vector3 = h[1]
		var inside := box.has_point(back * (hp - at))
		if inside and not bool(knock_in.get(key, false)) and (h[2] as Vector3).length() > 0.8:
			var push: Vector3 = (h[2] as Vector3) * KNOCK
			v += push
			w += _turn_by(rot, inv_i, (hp - com).cross(push))
			hit = true
		knock_in[key] = inside
	if bool(part["sleep"]):
		if not hit:
			# (asleep: now and then, is it still held up?)
			if now >= float(part["check_at"]):
				part["check_at"] = now + 0.5
				if not _touching(i, com, rot, mid, s):
					part["sleep"] = false
			if bool(part["sleep"]):
				return
		part["sleep"] = false
	v.y -= G * dt
	# what its outside touches (or is about to, this frame). (Not too big:
	# what's near it is looked up once, not for each point.)
	var contacts := []
	var reach := half.length()
	var shared := reach < 4.0
	var near := PackedInt32Array()
	var pts := _hull(i, s)
	if shared:
		near = _others(i, phys.gather(com.x, com.y, com.z, reach + 0.1 + (v.length() + w.length() * reach) * dt))
		if near.is_empty():
			# (nothing near it at all)
			pts = PackedVector3Array()
	for q in pts:
		var r: Vector3 = rot * (q - mid)
		var p := com + r
		var vp := v + w.cross(r)
		var margin := 0.02 + vp.length() * dt
		var lst := near if shared else _others(i, phys.gather(p.x, p.y, p.z, margin + 0.05))
		if lst.is_empty():
			continue
		var d := phys.sdf(p.x, p.y, p.z, lst)
		if d < margin:
			# [where from its middle, the way out, how far (- inside), pushed, rubbed]
			contacts.append([r, phys.normal_at(phys.hit_col, p.x, p.y, p.z), d, 0.0, Vector3.ZERO])
	# push back on it (it may come as close as the gap, not into things),
	# and rub (no harder than FRICTION times how hard it's pressed)
	for _it in range(6):
		for c in contacts:
			var r: Vector3 = c[0]
			var n: Vector3 = c[1]
			var vn := (v + w.cross(r)).dot(n)
			var want := -maxf(float(c[2]), 0.0) / dt
			var k := 1.0 + n.dot(_turn_by(rot, inv_i, r.cross(n)).cross(r))
			var acc := maxf(float(c[3]) + (want - vn) / k, 0.0)
			var dj := acc - float(c[3])
			c[3] = acc
			if dj != 0.0:
				v += n * dj
				w += _turn_by(rot, inv_i, r.cross(n * dj))
			var vp := v + w.cross(r)
			var vt := vp - n * vp.dot(n)
			var vl := vt.length()
			if vl > 1e-5:
				var t := vt / vl
				var kt := 1.0 + t.dot(_turn_by(rot, inv_i, r.cross(t)).cross(r))
				var jt: Vector3 = (c[4] as Vector3) - t * (vl / kt)
				var most := FRICTION * acc
				if jt.length() > most:
					jt = jt * (most / jt.length())
				var djt: Vector3 = jt - (c[4] as Vector3)
				c[4] = jt
				v += djt
				w += _turn_by(rot, inv_i, r.cross(djt))
	var ground := false
	for c in contacts:
		if (c[1] as Vector3).y > 0.55 and float(c[3]) > 0.0:
			ground = true
	if ground:
		# (on the ground: rolling and spinning die down)
		w *= exp(-2.5 * dt)
	if v.length() > MAX_SPEED:
		v = v.normalized() * MAX_SPEED
	if w.length() > MAX_SPIN:
		w = w.normalized() * MAX_SPIN
	# it moves and turns
	com += v * dt
	if turns and w.length() > 1e-6:
		rot = (Basis(w.normalized(), w.length() * dt) * rot).orthonormalized()
	# out of anything it's still inside (its deepest point first)
	var out := Vector3.ZERO
	for _it in range(3):
		var worst := -0.003
		var wn := Vector3.ZERO
		for c in contacts:
			var n: Vector3 = c[1]
			var dn := float(c[2]) + (v + w.cross(c[0])).dot(n) * dt + out.dot(n)
			if dn < worst:
				worst = dn
				wn = n
		if wn == Vector3.ZERO:
			break
		out += wn * (-worst - 0.002)
	# (one that starts buried, like the map's boulders, comes up over a few
	# frames, not all at once)
	if out.length() > 0.15:
		out = out.normalized() * 0.15
	com += out
	at = com - rot * mid
	if at.y < LOST_Y:
		at = part["home"]
		rot = basis_of(part["home_r"])
		v = Vector3.ZERO
		w = Vector3.ZERO
	part["vel"] = v
	part["spin"] = w
	part["turn"] = rot
	var moving := v.length() > 0.05 or w.length() > 0.05 or at.distance_to(st["p"]) > 0.001
	st["p"] = at
	if turns:
		st["r"] = degrees_of(rot)
	part["shown"] = at
	_show(i)
	# still on the ground for a moment: asleep
	if ground and v.length() < 0.08 and w.length() < 0.12:
		part["still"] = float(part["still"]) + dt
		if float(part["still"]) > 0.4:
			part["sleep"] = true
			part["check_at"] = now + 0.5
			part["vel"] = Vector3.ZERO
			part["spin"] = Vector3.ZERO
			moving = false
	else:
		part["still"] = 0.0
	# to the room while it moves, and once more when it's still
	if moving:
		part["rest"] = 0.0
		if now >= float(send_at.get(i, 0.0)):
			send_at[i] = now + SEND_EVERY
			send(i)
	elif float(part["rest"]) >= 0.0:
		part["rest"] = float(part["rest"]) + dt
		if float(part["rest"]) > 0.3:
			part["rest"] = -1.0
			send(i)


## (build 76) A twist (a hit's push times how far off its middle) as a
## change in spin: harder to turn the way it's long. (Rotation OFF: none.)
static func _turn_by(rot: Basis, inv_i: Vector3, t: Vector3) -> Vector3:
	if inv_i == Vector3.ZERO:
		return Vector3.ZERO
	return rot * ((rot.transposed() * t) * inv_i)


## (build 76) Is any point of its outside touching something (or nearly)?
func _touching(i: int, com: Vector3, rot: Basis, mid: Vector3, s: Vector3) -> bool:
	for q in _hull(i, s):
		var p: Vector3 = com + rot * (q - mid)
		var lst := _others(i, phys.gather(p.x, p.y, p.z, 0.1))
		if not lst.is_empty() and phys.sdf(p.x, p.y, p.z, lst) < 0.05:
			return true
	return false


## (build 76) The points of its outside it touches things with: the furthest
## point each of 26 ways, from its pivot, as big as it is now. (The corners of
## the shape that wraps it are worked out once; the rest when its size changes.)
func _hull(i: int, s: Vector3) -> PackedVector3Array:
	var part: Dictionary = parts[i]
	if part.has("hull") and (part["hull_s"] as Vector3).is_equal_approx(s):
		return part["hull"]
	if not part.has("pts"):
		var pts := PackedVector3Array()
		var am := (part["node"] as MeshInstance3D).mesh as ArrayMesh
		var shape: ConvexPolygonShape3D = am.create_convex_shape(true, false) if am else null
		if shape != null:
			pts = shape.points
		if pts.size() < 4:
			# (no shape to wrap: its box's corners)
			var bb: AABB = boxes[i]
			for k in range(8):
				pts.append(bb.get_endpoint(k) - pivots[i])
		part["pts"] = pts
	var all: PackedVector3Array = part["pts"]
	var out := PackedVector3Array()
	for d in DIRS:
		var best := -INF
		var got := Vector3.ZERO
		for q in all:
			var sq: Vector3 = q * s
			var dd: float = sq.dot(d)
			if dd > best:
				best = dd
				got = sq
		if not out.has(got):
			out.append(got)
	part["hull"] = out
	part["hull_s"] = s
	return out


## A list of colliders without this object's own.
func _others(i: int, lst: PackedInt32Array) -> PackedInt32Array:
	var part: Dictionary = parts[i]
	var mine: PackedInt32Array = part["copies"]
	var ex := int(part["extra"])
	var out := PackedInt32Array()
	for c in lst:
		if c != ex and not mine.has(c):
			out.append(c)
	return out
