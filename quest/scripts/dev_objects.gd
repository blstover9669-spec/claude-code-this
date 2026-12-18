class_name DevObjects
extends Node3D
## (V2.8.0) The Developer menu's Objects tab (the developer, and V2.9.0
## DEVELOPERs; not CO-DEVELOPERs). Every tree, mushroom, boulder, deck and
## shelf step the map is made of can be picked: turn on PointToObject, point
## the blue line at one
## and pull the right trigger (the right mouse button on a computer). It
## turns blue and its name shows on the menu. Then:
##   Position  Y X Z  where it stands (the middle of its bottom), in meters
##   Scale     Y X Z  how big it is each way (1 is its own size; up to 20,
##                    or up to 999.9 for the developer, on their own headset)
##   Physics     it falls, lands, and hands can knock it about
##   Collisions  whether you bump into it (ON for anything solid; an object
##               with no collisions of its own gets a box around it)
##   Delete, Undo, Redo
## In a room everyone sees every change (the host checks they come from the
## developer, and keeps them for anyone who joins later); they last until the
## room closes. Offline: until you leave the game.
## How: the map is one big mesh (quick to draw), so an object that changes is
## taken out of it into a mesh of its own, and its colliders are swapped for
## copies that go wherever it goes.

const NAMES := {"mushroom": "Mushroom", "tree": "Tree", "boulder": "Boulder", "deck": "Deck", "shelf": "Shelf step"}
## an object with no collisions of its own, given some: a box of this
const MATS := {"mushroom": "cap", "tree": "wood", "boulder": "stone", "deck": "wood", "shelf": "wood"}
const G := 9.8
## how far the pointer picks
const REACH := 40.0
## the sizes it can have (the developer, on their own headset, up to
## SCALE_MAX_DEV (V2.9.2: 100, build 74: 999.9); DEVELOPERs up to
## SCALE_MAX), and how far from the middle of the map it can go
const SCALE_MIN := 0.05
const SCALE_MAX := 20.0
const SCALE_MAX_DEV := 999.9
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
## changed objects: index -> {"p": pivot position, "s": scale, "d": deleted,
## "c": collisions, "f": physics}
var states := {}
## objects taken out of the map's mesh: index -> {"node", "snaps" (its
## colliders as they were), "copies", "extra" (a box, for one with none),
## "vel", "shown" (where it's drawn), "home", "rest", "foot"}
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
	return {"p": pivots[i], "s": Vector3.ONE, "d": false, "c": has_cols(i), "f": false}


func changed(i: int) -> bool:
	return states.has(i)


static func _same(a: Dictionary, b: Dictionary) -> bool:
	return (a["p"] as Vector3).is_equal_approx(b["p"]) and (a["s"] as Vector3).is_equal_approx(b["s"]) \
		and a["d"] == b["d"] and a["c"] == b["c"] and a["f"] == b["f"]


## A state with everything in range.
func _clean(st: Dictionary) -> Dictionary:
	var p: Vector3 = st["p"]
	var s: Vector3 = st["s"]
	return {"p": Vector3(clampf(p.x, -MAX_XZ, MAX_XZ), clampf(p.y, MIN_Y, MAX_Y), clampf(p.z, -MAX_XZ, MAX_XZ)),
		"s": Vector3(clampf(s.x, SCALE_MIN, SCALE_MAX_DEV), clampf(s.y, SCALE_MIN, SCALE_MAX_DEV), clampf(s.z, SCALE_MIN, SCALE_MAX_DEV)),
		"d": bool(st["d"]), "c": bool(st["c"]), "f": bool(st["f"])}


## For the room: plain numbers.
static func pack(st: Dictionary) -> Dictionary:
	var p: Vector3 = st["p"]
	var s: Vector3 = st["s"]
	return {"p": [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)],
		"s": [snappedf(s.x, 0.001), snappedf(s.y, 0.001), snappedf(s.z, 0.001)],
		"d": st["d"], "c": st["c"], "f": st["f"]}


## From the room (anything wrong: null).
static func unpack(d) -> Variant:
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var p = d.get("p")
	var s = d.get("s")
	if typeof(p) != TYPE_ARRAY or typeof(s) != TYPE_ARRAY or p.size() != 3 or s.size() != 3:
		return null
	for a in [p, s]:
		for v in a:
			if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
				return null
			if is_nan(float(v)) or is_inf(float(v)):
				return null
	return {"p": Vector3(p[0], p[1], p[2]), "s": Vector3(s[0], s[1], s[2]),
		"d": bool(d.get("d", false)), "c": bool(d.get("c", true)), "f": bool(d.get("f", false))}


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
	if not st["f"]:
		part["vel"] = Vector3.ZERO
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
		part["vel"] = Vector3.ZERO
		part["rest"] = 0.0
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
	# (V2.9.2) bigger than SCALE_MAX: only from the developer's own headset
	var st = unpack(ev.get("st"))
	if st == null:
		return
	var most := scale_max_of(main.net.players.get(s, {}))
	var sc: Vector3 = st["s"]
	st["s"] = Vector3(minf(sc.x, most), minf(sc.y, most), minf(sc.z, most))
	var out := {"t": "ob", "i": ev.get("i", -1), "st": pack(st)}
	if _take(out, false):
		main.net.send_event_except(s, out)


## (V2.9.2) The biggest size you may give an object: 999.9 for the developer
## (the owner's own headset; 100 before build 74), 20 for DEVELOPERs.
func my_scale_max() -> float:
	return SCALE_MAX_DEV if main.roles.is_developer else SCALE_MAX


## The same for someone in the room (the host checks their ID).
static func scale_max_of(p: Dictionary) -> float:
	return SCALE_MAX_DEV if bool(p.get("owner", false)) and Roles.is_developer_id(str(p.get("pid", ""))) else SCALE_MAX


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
		"vel": Vector3.ZERO, "shown": pv, "home": pv, "rest": 0.0,
		"foot": clampf(minf(b.size.x, b.size.z) * 0.25, 0.08, 0.6)}
	parts[i] = part
	return part


## Draw it and put its collisions where it is now.
func _show(i: int) -> void:
	var st := state(i)
	var part: Dictionary = parts[i]
	var at: Vector3 = part["shown"]
	var s: Vector3 = st["s"]
	var node: MeshInstance3D = part["node"]
	node.transform = Transform3D(Basis.from_scale(s), at)
	node.visible = not st["d"]
	var on: bool = st["c"] and not st["d"]
	var copies: PackedInt32Array = part["copies"]
	var snaps: Array = part["snaps"]
	var pv: Vector3 = pivots[i]
	for k in range(snaps.size()):
		if on:
			phys.place_copy(copies[k], snaps[k], pv, at, s)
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
			phys.set_box(ex, at + (b.get_center() - pv) * s, (b.size * 0.5 * s).max(Vector3.ONE * 0.03), Basis.IDENTITY)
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
		# the ray, in the map's own place for it
		var o2: Vector3 = pivots[i] + (o - at) / s
		var d2: Vector3 = d / s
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
	highlight.global_transform = Transform3D(Basis.from_scale(st["s"]), at)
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
	# others' moving objects glide to where the room says they are
	for i in parts:
		if sim.has(i) or not states.has(i):
			continue
		var part: Dictionary = parts[i]
		var to: Vector3 = states[i]["p"]
		var at: Vector3 = part["shown"]
		if not at.is_equal_approx(to):
			part["shown"] = to if at.distance_to(to) > 6.0 else at.lerp(to, 1.0 - exp(-12.0 * dt))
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


## Physics: it falls and lands on whatever is under it (a ball at its foot),
## slides to a stop, and a hand that hits it knocks it the way it moved.
func _simulate(i: int, dt: float, now: float) -> void:
	var st: Dictionary = states[i]
	var part: Dictionary = parts[i]
	var v: Vector3 = part["vel"]
	var s: Vector3 = st["s"]
	var at: Vector3 = st["p"]
	v.y -= G * dt
	# hands
	var b: AABB = boxes[i]
	var wb := AABB(at + (b.position - pivots[i]) * s, b.size * s).grow(0.06)
	for h in _hand_list:
		var key := "%d/%s" % [i, h[0]]
		var inside := wb.has_point(h[1])
		if inside and not bool(knock_in.get(key, false)) and (h[2] as Vector3).length() > 0.8:
			v += (h[2] as Vector3) * KNOCK
		knock_in[key] = inside
	if v.length() > MAX_SPEED:
		v = v.normalized() * MAX_SPEED
	at += v * dt
	var r: float = float(part["foot"]) * minf(s.x, s.z)
	r = clampf(r, 0.05, 1.5)
	var c := at + Vector3(0, r, 0)
	var lst := _others(i, phys.gather(c.x, c.y, c.z, r + 0.6))
	if not lst.is_empty() and phys.resolve_sphere(lst, c, r, v, true):
		at = phys.rs_pos - Vector3(0, r, 0)
		v = phys.rs_vel
		if phys.rs_ground:
			var f := exp(-4.0 * dt)
			v.x *= f
			v.z *= f
	if at.y < LOST_Y:
		at = part["home"]
		v = Vector3.ZERO
	part["vel"] = v
	var moving := v.length() > 0.05 or at.distance_to(st["p"]) > 0.001
	st["p"] = at
	part["shown"] = at
	_show(i)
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
