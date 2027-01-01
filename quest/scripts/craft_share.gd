class_name CraftShare
extends Node3D
## (ShroomCraft V1.4, build 115) In there with others, you see all they do: the
## block or the pickaxe in their hand, the pickaxe's swings, the cracks in what
## they're breaking (and you hear it), and their flashlight (CraftLight).
## (Blocks that come and go, and the time of day: see ShroomCraft.)
## Everyone says "ch" when something of it changes, and every few seconds again,
## for whoever just came in:
##   k: what's in the right hand (0: nothing), d: the block being broken,
##   h: which hand does it, f: the flashlight's on, and where it points
## The host tells everyone else ("s": whose it is). Older games don't know it
## and say nothing.

const AGAIN := 2.5
const GONE := 8.0
const SOON := 0.07
## how far you hear someone dig
const HEAR := 16.0

var craft: ShroomCraft
var main
## slot -> {k, c, h, f, at, t0, said, swing, item, kind, over}
var who := {}
var last := ""
var next := 0.0
var soon := 0.0
var sent := 0


func setup(p_craft: ShroomCraft) -> void:
	craft = p_craft
	main = craft.main


func start() -> void:
	last = ""
	next = 0.0
	soon = 0.0


func stop() -> void:
	for s in who.keys():
		_forget(s)
	who.clear()
	last = ""


# ================================================================= what I do

func mine() -> Dictionary:
	var b := craft.build
	var id := int(craft.here["held"])
	var ev := {"t": "ch", "k": id if id > 0 and int(craft.here["bag"][id]) > 0 else 0}
	for side in [1, 0]:
		if b.breaks[side] and float(b.dig_t[side]) > 0.0 and not (b.hit[side] as Dictionary).is_empty():
			var c: Vector3i = b.dig[side]
			ev["d"] = [c.x, c.y, c.z]
			ev["h"] = side
			break
	if craft.light.on:
		var w := craft.light.way_in_hand()
		ev["f"] = [snappedf(w.x, 0.05), snappedf(w.y, 0.05), snappedf(w.z, 0.05)]
	return ev


func _say(now: float) -> void:
	if not main.net.in_room() or craft.here_key != craft.which():
		return
	var ev := mine()
	var k := JSON.stringify(ev)
	if now < soon or (k == last and now < next):
		return
	last = k
	next = now + AGAIN
	soon = now + SOON
	sent += 1
	if main.net.mode == Net.JOINED:
		main.net.send_event_host(ev)
	else:
		pass_on(ev, 0)


## The same again, for the others: only what makes sense.
static func clean(w: Dictionary) -> Dictionary:
	var ev := {"k": w["k"], "h": w["h"]}
	if w["c"] != null:
		var c: Vector3i = w["c"]
		ev["d"] = [c.x, c.y, c.z]
	if w["f"] != Vector3.ZERO:
		var f: Vector3 = w["f"]
		ev["f"] = [snappedf(f.x, 0.01), snappedf(f.y, 0.01), snappedf(f.z, 0.01)]
	return ev


## (hosting) To everyone who's in there, but not to whoever it's from.
func pass_on(ev: Dictionary, from: int) -> void:
	var e := {"t": "ch", "s": from}
	for k in ["k", "d", "h", "f"]:
		if ev.has(k):
			e[k] = ev[k]
	for s in craft.told:
		if s != from and main.net.players.has(s):
			main.net.send_event_to(s, e)


# ============================================================ what they do

static func _num(v) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


## Someone said what they do.
func heard(s: int, ev: Dictionary, now: float) -> void:
	var w: Dictionary = who.get(s, {})
	if w.is_empty():
		w = {"k": 0, "c": null, "h": 1, "f": Vector3.ZERO, "at": now, "t0": now, "said": -9.0, "swing": 0.0, "item": null, "kind": -1, "over": null}
		who[s] = w
	w["at"] = now
	var k = ev.get("k", 0)
	w["k"] = int(k) if _num(k) and int(k) > 0 and int(k) < BlockWorld.ALL_KINDS else 0
	var d = ev.get("d")
	var c = ShroomCraft._cell((d as Array) + [0]) if typeof(d) == TYPE_ARRAY and (d as Array).size() == 3 else null
	if typeof(c) != typeof(w["c"]) or c != w["c"]:
		w["c"] = c
		w["t0"] = now
	w["h"] = 0 if _num(ev.get("h", 1)) and int(ev.get("h", 1)) == 0 else 1
	var f = ev.get("f")
	w["f"] = Vector3.ZERO
	if typeof(f) == TYPE_ARRAY and (f as Array).size() == 3 and _num(f[0]) and _num(f[1]) and _num(f[2]):
		var v := Vector3(f[0], f[1], f[2])
		if v.is_finite() and v.length() > 0.5 and v.length() < 1.5:
			w["f"] = v.normalized()


## Their fuzz, if they're in there and we heard from them lately.
func avatar_of(s: int, now: float) -> RemoteAvatar:
	var av = main.net.avatars.get(s)
	if av == null or not is_instance_valid(av) or not av.visible or not who.has(s) or now - float(who[s]["at"]) > GONE or not ShroomCraft.holds(av.sph_pos[0]):
		return null
	return av


func update(dt: float, now: float) -> void:
	_say(now)
	for s in who.keys():
		var av := avatar_of(s, now)
		if av == null:
			_hide(who[s])
			if not main.net.avatars.has(s) or now - float(who[s]["at"]) > GONE:
				_forget(s)
				who.erase(s)
			continue
		_show(who[s], av, dt, now)


func _hide(w: Dictionary) -> void:
	for k in ["item", "over"]:
		if w[k] != null and is_instance_valid(w[k]):
			(w[k] as Node3D).visible = false


func _forget(s: int) -> void:
	for k in ["item", "over"]:
		if who[s][k] != null and is_instance_valid(who[s][k]):
			(who[s][k] as Node).queue_free()
		who[s][k] = null


func _show(w: Dictionary, av: RemoteAvatar, dt: float, now: float) -> void:
	# what's being broken, and how far it is
	var tool := BlockWorld.PICKAXE if int(w["k"]) == BlockWorld.PICKAXE and int(w["h"]) == 1 else 0
	var busy := false
	if w["c"] != null:
		var c: Vector3i = w["c"]
		var id := craft.world.at(c.x, c.y, c.z)
		busy = id != BlockWorld.AIR
		if busy:
			if w["over"] == null or not is_instance_valid(w["over"]):
				w["over"] = craft.build.new_over()
			var o: MeshInstance3D = w["over"]
			o.global_position = craft.world.middle(c)
			var m: ShaderMaterial = o.material_override
			m.set_shader_parameter("broken", clampf((now - float(w["t0"])) / CraftBuild.time_of(id, tool), 0.0, 0.97) if c.y > BlockWorld.BOTTOM else 0.0)
			m.set_shader_parameter("rim", Vector4(0, 0, 0, 0))
			if now - float(w["said"]) > 0.17:
				w["said"] = now
				if craft.world.middle(c).distance_to(craft.player.head) < HEAR:
					craft.sfx.tap(BlockWorld.sound_of(id), 0.26, craft.world.middle(c))
	if w["over"] != null and is_instance_valid(w["over"]):
		(w["over"] as Node3D).visible = busy
	# what's in their hand
	var k := int(w["k"])
	var it = w["item"]
	if k == 0:
		if it != null and is_instance_valid(it):
			(it as Node3D).visible = false
		return
	if it == null or not is_instance_valid(it) or (it as Node3D).get_parent() != av.hands[1]:
		if it != null and is_instance_valid(it):
			(it as Node).queue_free()
		it = MeshInstance3D.new()
		(it as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		av.hands[1].add_child(it)
		w["item"] = it
		w["kind"] = -1
	var mi: MeshInstance3D = it
	mi.visible = true
	if int(w["kind"]) != k:
		w["kind"] = k
		mi.mesh = CraftTable.pickaxe() if k == BlockWorld.PICKAXE else CraftBuild.cube(k)
		mi.material_override = CraftBuild.tool_mat() if k == BlockWorld.PICKAXE else craft.mat
		mi.transform = CraftBuild.block_at()
	if k == BlockWorld.PICKAXE:
		w["swing"] = CraftBuild.swing_on(float(w["swing"]), busy and tool != 0, dt)
		mi.transform = CraftBuild.tool_at(float(w["swing"]))
		(mi.material_override as ShaderMaterial).set_shader_parameter("sky_light", craft.mat.get_shader_parameter("sky_light"))
