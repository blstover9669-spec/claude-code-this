class_name Bot
extends Node3D
## A fuzzling: an AI player that gallops on its hands, hops, pounces and
## leaps along the nav graph (port of the web build's bots.js).

const G := 9.8
const BOT_R := 0.36
## path replans allowed this frame (reset by the frame loop)
static var replans_left := 2
const PROFILES := [
	{"name": "Pip", "color": Color("#ff6b6b"), "hat": "cap"},
	{"name": "Moss", "color": Color("#6fcf7f"), "hat": "leaf"},
	{"name": "Biscuit", "color": Color("#f4a259"), "hat": "tuft"},
	{"name": "Zuzu", "color": Color("#a78bfa"), "hat": "antenna"},
	{"name": "Nib", "color": Color("#4cc9f0"), "hat": "horns"},
	{"name": "Tumble", "color": Color("#ffd166"), "hat": "bow"},
	{"name": "Fizz", "color": Color("#2ec4b6"), "hat": "antenna"},
	{"name": "Pebble", "color": Color("#b9b3d6"), "hat": "cap"},
	{"name": "Waffle", "color": Color("#c88a5a"), "hat": "leaf"},
]

var phys: Phys
var nav: Nav
var sfx: Sfx
var fx: FX

var is_bot := true
var pname := ""
var color := Color.WHITE
var hat := ""
var pos := Vector3.ZERO
var body_pos := Vector3.ZERO
var vel := Vector3.ZERO
var desired := Vector3.ZERO
var facing := 0.0
var ground_time := -10.0
var jumping := false
var jump_start := 0.0
var jump_to := -1
var path := PackedInt32Array()
var has_path := false
var path_idx := 0
var goal := -1
var replan_at := 0.0
var flee_node := -1
var flee_at := 0.0
var wander_node := -1
var wander_at := 0.0
var lunge_at := 0.0
var stuck_at := 0.0
var stuck_ref := Vector3.ZERO
var los_at := 0.0
var los_ok := false
var think_at := 0.0
var lava_node := -1
var lava_pick_at := 0.0
## the last route search found no way there (e.g. the lava cut it off)
var path_failed := false
## a destination the bot recently couldn't reach (skipped for a while)
var avoid_node := -1
var avoid_until := 0.0
var edge_at := 0.0
var edge_ok := true
var edge_dir := Vector2.ZERO
## how far away the spot the bot is currently steering for is
var steer_dist := 99.0
## when the bot started lining up for a jump (it gives up after a moment)
var line_up_since := -1.0
var escape_at := 0.0
## called when the bot drops into the void (the game decides what that means)
var on_fell: Callable
# intent from the game: "wander" | "chase" | "flee" | "goto" | "idle"
var intent := "wander"
var target = null
var intent_node := -1
var skill := 1.0
var speed_mult := 1.0
var personal := 1.0
var active := true
## bots are never away (see Game._away)
var away := false
## online, in someone else's room: the host's headset plays this bot, and this
## one just copies it (a tenth of a second late, gliding between updates)
var puppet := false
var net_snaps: Array = []
var net_facing := 0.0
var net_flags := 0

var it := false
var infected := false
var alive := true
var ghost := false
var score := 0
var it_time := 0.0
var tags := 0
var stun_until := 0.0
var immune_until := 0.0
var out_time := 0.0
var out_how := ""
var infected_at := 0.0
var sph_pos := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var sph_r := PackedFloat32Array([BOT_R + 0.03, 0.1, 0.1])

var near := PackedInt32Array()
var anim_phase := 0.0
var blink_at := 2.0
var blink_end := 0.0
var hand_pos := [Vector3.ZERO, Vector3.ZERO]
## SWORD FIGHT
var health := 150.0
var hurt_until := 0.0
var attack_at := 0.0
var swing_until := 0.0
var sword: Node3D
var hp_label: Label3D
var hat_node: MeshInstance3D
var hat_plain: Mesh
var hat_vc: Material


## Christmas season: a Santa hat or a candy cane instead of the usual hat
## (the mouth is its own part now, so it stays).
func wear_christmas(hat_mesh: Mesh, _mouth_mesh: Mesh) -> void:
	hat_plain = hat_node.mesh
	Level.put_hat(hat_node, hat_mesh, hat_vc)


## (build 84) Their usual hat again.
func take_off_christmas() -> void:
	if hat_plain:
		Level.put_hat(hat_node, hat_plain, hat_vc)
		hat_plain = null


## (build 91) The new map's hats are on now: theirs too.
func new_hats(meshes: Dictionary) -> void:
	var m: Mesh = meshes.get("hatonly_" + hat)
	if m == null:
		return
	if hat_plain:
		hat_plain = m
	else:
		Level.put_hat(hat_node, m, hat_vc)
var shadow_at := 0.0
var shadow_y := -100.0
var last_chirp := 0.0

var body: MeshInstance3D
var eyes: MeshInstance3D
## (V2.5) its normal eyes (HORROR's monster has blank ones), and its hands
## and arms
var eye_normal: Material
var limb_mat: StandardMaterial3D
var mouth_mi: MeshInstance3D
var ring: MeshInstance3D
var stars: Node3D
var tag_label: Label3D
var body_mat: StandardMaterial3D
var ring_mat: StandardMaterial3D
var hand_nodes: Array[MeshInstance3D] = []
var arm_nodes: Array[MeshInstance3D] = []
var shadow: MeshInstance3D


func setup(profile: Dictionary, p_phys: Phys, p_nav: Nav, p_sfx: Sfx, p_fx: FX, shared: Dictionary, world: Node3D) -> void:
	phys = p_phys
	nav = p_nav
	sfx = p_sfx
	fx = p_fx
	pname = profile["name"]
	color = profile["color"]
	hat = profile["hat"]
	personal = randf_range(0.92, 1.08)
	facing = randf() * TAU
	shadow_at = randf() * 0.08
	anim_phase = randf() * 6.0
	blink_at = randf_range(1.0, 4.0)
	body_mat = Level.fur(color)
	body = MeshInstance3D.new()
	body.mesh = shared["bot_body"]
	body.material_override = body_mat
	add_child(body)
	eyes = MeshInstance3D.new()
	eyes.mesh = shared["bot_eyes"]
	eyes.material_override = shared["vc_mat"]
	eye_normal = eyes.material_override
	eyes.position = Vector3(0, 0.08, 0)
	body.add_child(eyes)
	hat_node = MeshInstance3D.new()
	# (the hat alone: the new fuzz has its own mouth)
	hat_vc = shared["vc_mat"]
	Level.put_hat(hat_node, shared["hatonly_" + hat] if shared.has("hatonly_" + hat) and shared.has("fuzz_mouth") else shared["hat_" + hat], hat_vc)
	body.add_child(hat_node)
	if shared.has("fuzz_mouth"):
		var mouth := MeshInstance3D.new()
		mouth.mesh = shared["fuzz_mouth"]
		mouth.material_override = shared["vc_mat"]
		mouth.position = FuzzModel.MOUTH_AT
		body.add_child(mouth)
		mouth_mi = mouth
	ring_mat = Level.unshaded(Color8(0xff, 0x8a, 0x2a))
	ring = MeshInstance3D.new()
	ring.mesh = shared["bot_ring"]
	ring.material_override = ring_mat
	ring.position.y = 0.62
	ring.visible = false
	add_child(ring)
	stars = Node3D.new()
	for i in range(3):
		var s := MeshInstance3D.new()
		s.mesh = shared["bot_star"]
		s.material_override = shared["star_mat"]
		var a := float(i) / 3.0 * TAU
		s.position = Vector3(cos(a) * 0.26, 0, sin(a) * 0.26)
		stars.add_child(s)
	stars.position.y = 0.5
	stars.visible = false
	add_child(stars)
	tag_label = Label3D.new()
	tag_label.text = pname
	tag_label.font = shared["font_semibold"]
	tag_label.font_size = 48
	tag_label.pixel_size = 0.0036
	tag_label.outline_size = 14
	tag_label.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	tag_label.modulate = Color(1, 0.97, 0.93)
	tag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag_label.position.y = 0.82
	add_child(tag_label)
	var hm := Level.lambert(color * 0.72)
	limb_mat = hm
	for i in range(2):
		var h := MeshInstance3D.new()
		h.mesh = shared["bot_hand"]
		h.material_override = hm
		world.add_child(h)
		hand_nodes.append(h)
		var a := MeshInstance3D.new()
		a.mesh = shared["bot_arm"]
		a.material_override = hm
		world.add_child(a)
		if shared.has("fuzz_joint"):
			FuzzModel.add_elbow(a, shared, hm)
		arm_nodes.append(a)
	sword = Level.make_sword()
	sword.rotation.y = PI # bots' hands face +Z
	sword.visible = false
	hand_nodes[1].add_child(sword)
	hp_label = Label3D.new()
	hp_label.font = shared["font_semibold"]
	hp_label.font_size = 44
	hp_label.pixel_size = 0.0034
	hp_label.outline_size = 12
	hp_label.outline_modulate = Color(0.1, 0.06, 0.18, 0.85)
	hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hp_label.position.y = 1.0
	hp_label.visible = false
	add_child(hp_label)
	shadow = MeshInstance3D.new()
	shadow.mesh = shared["shadow_mesh"]
	shadow.material_override = shared["shadow_mat"]
	world.add_child(shadow)


func set_active(on: bool) -> void:
	active = on
	_set_visible(on and alive)


func _set_visible(v: bool) -> void:
	visible = v
	shadow.visible = v
	for n in hand_nodes:
		n.visible = v
	for n in arm_nodes:
		n.visible = v


func set_alive(a: bool) -> void:
	alive = a
	_set_visible(a and active)


func set_status_look(kind: String) -> void:
	# (V2.5) HORROR's monster: a pale white-green fuzz with blank eyes
	var monster := kind == "monster"
	body_mat.emission_enabled = kind == "it" or kind == "infected" or monster
	body_mat.emission = Color8(0xff, 0x4a, 0x10) if kind == "it" else (Horror.MONSTER_GLOW if monster else Color8(0x2f, 0xd6, 0x5a))
	body_mat.emission_energy_multiplier = 0.42 if kind == "it" else (0.22 if monster else 0.38)
	body_mat.albedo_color = color.lerp(Color8(0x7d, 0xff, 0x8a), 0.45) if kind == "infected" else (Horror.MONSTER if monster else color)
	ring.visible = kind == "it" or kind == "infected"
	ring_mat.albedo_color = Color8(0x6d, 0xff, 0x7a) if kind == "infected" else Color8(0xff, 0x8a, 0x2a)
	if limb_mat:
		limb_mat.albedo_color = Horror.MONSTER * 0.85 if monster else color * 0.72
	# (V2.5.1) the monster's own body, mouth and claws (see MonsterLook)
	MonsterLook.apply(body, [eyes, mouth_mi, hat_node], hand_nodes, true, 1.0, monster)


## (build 89) Another map: every spot it had in mind was the old one's.
func new_map() -> void:
	path = PackedInt32Array()
	path_idx = 0
	path_failed = false
	jump_to = -1
	flee_node = -1
	wander_node = -1
	lava_node = -1
	avoid_node = -1
	intent_node = -1
	approach = -1
	place_at(nav.random_good())


func place_at(node: int) -> void:
	var p := nav.pos(node)
	pos = Vector3(p.x + randf_range(-0.25, 0.25), p.y + 0.2, p.z + randf_range(-0.25, 0.25))
	body_pos = pos
	vel = Vector3.ZERO
	jumping = false
	has_path = false
	goal = -1
	hand_pos = [pos, pos]


func is_grounded(now: float) -> bool:
	return now - ground_time < 0.1


func _start_jump(now: float, to: int) -> void:
	jumping = true
	jump_start = now
	jump_to = to
	ground_time = -10.0


func _los(now: float, tp: Vector3) -> bool:
	if now < los_at:
		return los_ok
	los_at = now + 0.2
	var mid := (pos + tp) * 0.5
	var lst := phys.gather(mid.x, mid.y, mid.z, pos.distance_to(tp) * 0.5 + 1.0)
	los_ok = phys.segment_clear(lst, pos + Vector3(0, 0.1, 0), tp, 0.16, 0.4)
	return los_ok


## Before a lunge, dodge or hop: will this leap come down on something solid
## that the lava isn't about to cover, rather than out over the void?
func _safe_leap(v: Vector3) -> bool:
	var lava := nav.lava_at(1.5)
	var hv := Vector2(v.x, v.z).length()
	var mid := pos + Vector3(v.x, 0.0, v.z) * 0.9
	var lst := phys.gather(mid.x, pos.y - 3.0, mid.z, hv * 1.2 + 6.0)
	var t := 0.0
	while t < 2.6:
		t += 0.07
		var q := pos + v * t + Vector3(0.0, -0.5 * G * t * t, 0.0)
		if t > 0.12 and phys.sdf(q.x, q.y, q.z, lst) < BOT_R + 0.08:
			# only counts as a landing on ground facing up; hitting a wall or the
			# side of something means sliding off it
			var nrm := phys.normal_at(phys.hit_col, q.x, q.y, q.z)
			if nrm.y <= 0.5 or q.y - 0.12 <= lava + 0.4:
				return false
			# and not on a dead-end ledge that there's no route off
			return not nav.dead_end(nav.nearest(q.x, q.y, q.z, false))
		if q.y < pos.y - 9.0:
			return false
	return false


## Stranded somewhere with no routes out (knocked onto a dead-end ledge)? Make
## a free jump to the nearest spot that does have routes and that the lava
## isn't about to cover, if one can be reached safely.
func _escape_hop(now: float) -> bool:
	if jumping or not is_grounded(now) or now < escape_at:
		return false
	escape_at = now + 1.0
	if not nav.dead_end(nav.nearest(pos.x, pos.y, pos.z, false)):
		return false
	var cands := []
	for i in nav.good_list:
		var np := nav.pos(i)
		var d := np.distance_to(pos)
		if d < 0.8 or d > 11.0 or nav.dead_end(i) or nav.flooded(i, 3.0):
			continue
		cands.append([d - (np.y - pos.y) * (0.6 if nav.lava_on else 0.0), i])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for k in range(mini(8, cands.size())):
		var i: int = cands[k][1]
		var v := nav.launch(pos, nav.pos(i), 10.0, 12.5)
		if nav.launch_t > 0.0 and _safe_leap(v):
			vel = v
			_start_jump(now, i)
			has_path = false
			goal = -1
			return true
	return false


## Before heading straight for something (rather than along a route): is there
## solid ground just ahead that the lava isn't about to cover? Stops bots from
## running off ledges into the void or the lava while chasing.
func _ground_ahead(dx: float, dz: float, reach := 0.9) -> bool:
	var l := sqrt(dx * dx + dz * dz)
	if l < 1e-4:
		return true
	var lava := nav.lava_at(1.0)
	var lst := phys.gather(pos.x + dx / l * 0.7, pos.y - 1.0, pos.z + dz / l * 0.7, 2.2)
	# look only as far as the bot is actually going (small perches end close by)
	for step in [minf(0.45, reach), minf(0.9, reach)]:
		var px: float = pos.x + dx / l * step
		var pz: float = pos.z + dz / l * step
		if Pool.over(px, pz) and pos.y < Pool.top + 1.6:
			# (build 93: the pool: it can swim)
			if Pool.top - 0.5 <= lava:
				return false
			continue
		var found := false
		var y := pos.y
		while y > pos.y - 1.5:
			if phys.sdf(px, y, pz, lst) < BOT_R + 0.06:
				found = y - 0.12 > lava + 0.3
				break
			y -= 0.15
		if not found:
			return false
	return true


func _steer_to(x: float, z: float, spd: float, arrive: bool) -> float:
	var dx := x - pos.x
	var dz := z - pos.z
	var dist := sqrt(dx * dx + dz * dz)
	steer_dist = dist
	if dist > 0.05:
		var s := spd * minf(1.0, 0.25 + dist * 0.5) if arrive else spd
		if not (arrive and dist < 0.35):
			desired = Vector3(dx / dist * s, 0, dz / dist * s)
	return dist


func _pick_flee(tp: Vector3) -> int:
	var best := -1
	var bs := -1e9
	var tx := tp.x - pos.x
	var tz := tp.z - pos.z
	var tl := maxf(sqrt(tx * tx + tz * tz), 0.001)
	for k in range(22):
		var i := nav.random_good()
		var np := nav.pos(i)
		var d_me := sqrt((np.x - pos.x) ** 2 + (np.z - pos.z) ** 2)
		if d_me > 20.0:
			continue
		if nav.flooded(i, d_me / 4.5 + 8.0):
			continue
		# once the floor is lava, only run somewhere that lasts the round
		if nav.floor_flooded() and nav.flooded(i, nav.lava_left / Nav.LAVA_SLACK):
			continue
		var d_t := sqrt((np.x - tp.x) ** 2 + (np.z - tp.z) ** 2) + maxf(0.0, np.y - tp.y) * 0.8
		var s := d_t - d_me * 0.3 + (1.2 if nav.nkind[i] == 1 else 0.0) + randf() * 2.5
		var dot := ((np.x - pos.x) * tx + (np.z - pos.z) * tz) / (maxf(d_me, 0.001) * tl)
		if dot > 0.4:
			s -= 8.0
		if s > bs:
			bs = s
			best = i
	return best


func _pick_wander() -> int:
	for k in range(12):
		var i := nav.random_good()
		var np := nav.pos(i)
		if sqrt((np.x - pos.x) ** 2 + (np.z - pos.z) ** 2) < 16.0:
			return i
	return nav.random_good()


func _follow(now: float, g: int, spd: float) -> void:
	if g < 0 or jumping:
		return
	var need := g != goal or not has_path or now > replan_at
	if need and replans_left > 0:
		# path finding is the expensive bit: only a couple of bots replan per frame
		replans_left -= 1
		goal = g
		replan_at = now + 0.8 + randf() * 0.5
		var start := nav.route_start(pos.x, pos.y, pos.z)
		path = nav.find_path(start, g)
		has_path = true
		path_idx = 0
		path_failed = not nav.path_ok
		if path_failed and nav.lava_on:
			# no lava-safe way there: stop rather than walk straight at it,
			# and let the game pick somewhere else
			replan_at = now + 0.3
			return
	elif need and (g != goal or not has_path):
		var gp0 := nav.pos(g)
		if _ground_ahead(gp0.x - pos.x, gp0.z - pos.z):
			_steer_to(gp0.x, gp0.z, spd, true)
		return
	if path_failed and nav.lava_on:
		return
	if path_idx >= path.size():
		var gp := nav.pos(g)
		_steer_to(gp.x, gp.z, spd, true)
		return
	var ei := path[path_idx]
	var a := nav.pos(nav.e_from[ei])
	var b := nav.pos(nav.e_to[ei])
	if nav.e_jump[ei] == 0:
		if _steer_to(b.x, b.z, spd, false) < 0.9:
			path_idx += 1
		return
	var d_a := sqrt((a.x - pos.x) ** 2 + (a.z - pos.z) ** 2)
	if d_a > 0.9 or absf(a.y - pos.y) > 0.9:
		_steer_to(a.x, a.z, spd, d_a < 2.0)
		if d_a > 6.0 or absf(a.y - pos.y) > 2.0:
			replan_at = minf(replan_at, now + 0.25)
		return
	if is_grounded(now):
		var v := nav.launch(pos, b, 10.0, 12.5)
		if nav.launch_t > 0.0 and d_a > 0.45 and not _safe_leap(v):
			# the planned jumps were checked from their spot; launching from off
			# to the side can clip something, so line up on the spot first (but
			# on a tiny ledge against a wall that may be impossible: then go anyway)
			if line_up_since < 0.0:
				line_up_since = now
			if now - line_up_since < 0.6:
				_steer_to(a.x, a.z, spd * 0.5, true)
				return
		line_up_since = -1.0
		if nav.launch_t > 0.0:
			vel = v
			_start_jump(now, nav.e_to[ei])
			path_idx += 1
			if randf() < 0.25:
				_chirp(now, 1.0)
		else:
			replan_at = now
	else:
		_steer_to(a.x, a.z, spd * 0.5, true)


func _chirp(now: float, pitch: float) -> void:
	if now - last_chirp < 0.8:
		return
	last_chirp = now
	sfx.chirp(pos, pitch * personal)


## (V2.5.2) Chasing: the closest it's got to its target and since when, and
## another way in to try while it's stuck.
var chase_of: Node3D = null
var chase_best := 1e9
var chase_t := 0.0
var approach := -1
var approach_until := 0.0


## Somewhere else near the target to come at it from (not where it's been
## going): a random spot 2 to 8 m from it, at about its height or above.
func _approach_node(tp: Vector3) -> int:
	var picks := []
	for i in nav.good_list:
		var p := nav.pos(i)
		var dxz := Vector2(p.x - tp.x, p.z - tp.z).length()
		if dxz > 2.0 and dxz < 8.0 and p.y > tp.y - 1.5 and i != goal:
			picks.append(i)
	if picks.is_empty():
		return -1
	return picks[randi() % picks.size()]


func think(now: float) -> void:
	desired = Vector3.ZERO
	steer_dist = 99.0
	if now < stun_until:
		return
	var spd := 4.5 * skill * speed_mult * personal
	var grounded := is_grounded(now)
	if intent == "chase" and target != null:
		var tp: Vector3 = target.body_pos
		var tv: Vector3 = target.vel
		# (V2.5.2) no closer for 4 s: come at it another way for a while
		var cd := pos.distance_to(tp)
		if target != chase_of:
			chase_of = target
			chase_best = cd
			chase_t = now
			approach = -1
		elif cd < chase_best - 0.6:
			chase_best = cd
			chase_t = now
		elif now - chase_t > 4.0 and now > approach_until:
			approach = _approach_node(tp)
			approach_until = now + 4.0
			chase_t = now
			chase_best = cd
		var lead := 0.3 * skill
		var px := tp.x + tv.x * lead
		var pz := tp.z + tv.z * lead
		var py := tp.y
		var dx := px - pos.x
		var dz := pz - pos.z
		var dy := py - pos.y
		var dxz := maxf(sqrt(dx * dx + dz * dz), 0.001)
		if dxz < 7.5 and dy < 1.4 and dy > -2.5 and _los(now, tp) and _ground_ahead(dx, dz):
			has_path = false
			goal = -1
			desired = Vector3(dx / dxz * spd, 0, dz / dxz * spd)
			if grounded and not jumping and now > lunge_at and dxz < 2.9 * skill:
				var s := 5.2 + 1.6 * skill
				var lv := Vector3(dx / dxz * s, 3.3 + maxf(0.0, dy) * 1.6, dz / dxz * s)
				lunge_at = now + 1.0 + randf() * 0.6 / skill
				if _safe_leap(lv):
					vel = lv
					_start_jump(now, -1)
					_chirp(now, 1.35)
			return
		if dy >= 1.4 and dy < 5.0 and dxz < 6.5 and grounded and not jumping and now > lunge_at:
			var v := nav.launch(pos, Vector3(px, py + 0.15, pz), 9.5, 12.5)
			if nav.launch_t > 0.0 and _safe_leap(v):
				vel = v
				_start_jump(now, -1)
				lunge_at = now + 1.4 + randf() * 0.7
				_chirp(now, 1.15)
				return
		# (V2.5.2) it's down below, past an edge: drop down onto it (if the
		# landing's safe)
		if dy < -0.6 and dxz < 7.0 and grounded and not jumping and now > lunge_at:
			var dv := nav.launch(pos, Vector3(px, py + 0.2, pz), 6.0, 11.0)
			if nav.launch_t > 0.0 and _safe_leap(dv):
				vel = dv
				_start_jump(now, -1)
				lunge_at = now + 1.2 + randf() * 0.5
				return
		if approach >= 0 and now < approach_until:
			_follow(now, approach, spd)
		else:
			_follow(now, nav.nearest(px, py, pz), spd)
	elif intent == "flee" and target != null:
		var tp: Vector3 = target.body_pos
		var dist := pos.distance_to(tp)
		if flee_node < 0 or now > flee_at or (dist < 4.0 and now > flee_at - 1.2):
			flee_node = _pick_flee(tp)
			flee_at = now + 1.8 + randf()
		if dist < 2.3 and grounded and not jumping and now > lunge_at and randf() < 0.6 * skill:
			var ax := pos.x - tp.x
			var az := pos.z - tp.z
			var al := maxf(sqrt(ax * ax + az * az), 0.001)
			var side := 1.0 if randf() < 0.5 else -1.0
			var ux := ax / al
			var uz := az / al
			lunge_at = now + 1.4
			for attempt in range(2):
				var ex := ux * 0.8 - uz * side * 0.6
				var ez := uz * 0.8 + ux * side * 0.6
				var dv := Vector3(ex * 6.0 * skill, 4.3, ez * 6.0 * skill)
				if _safe_leap(dv):
					vel = dv
					_start_jump(now, -1)
					_chirp(now, 1.7)
					return
				side = -side
		_follow(now, flee_node, spd)
	elif intent == "goto" and intent_node >= 0:
		_follow(now, intent_node, spd)
	elif intent == "idle":
		pass
	else:
		var need := wander_node < 0 or now > wander_at
		if not need:
			var wp := nav.pos(wander_node)
			need = sqrt((wp.x - pos.x) ** 2 + (wp.z - pos.z) ** 2) < 1.2
		if need:
			wander_node = _pick_wander()
			wander_at = now + 6.0 + randf() * 7.0
		_follow(now, wander_node, spd * 0.72)
	_mind_the_edge(now)
	if _escape_hop(now):
		return
	# stuck? hop and replan
	if now > stuck_at:
		if desired.length_squared() > 1.0 and pos.distance_to(stuck_ref) < 0.6 and not jumping:
			var hop := Vector3(vel.x + randf_range(-2.0, 2.0), 5.2, vel.z + randf_range(-2.0, 2.0))
			if not _safe_leap(hop):
				hop = Vector3(0.0, 5.2, 0.0)
			vel = hop
			_start_jump(now, -1)
			replan_at = now
			wander_node = -1
			flee_node = -1
		stuck_ref = pos
		stuck_at = now + 2.0


## Last check on any walking: if there's no safe ground just ahead (a drop into
## the void, or lava), stop at the edge and find another way. Cached briefly.
func _mind_the_edge(now: float) -> void:
	if jumping or not is_grounded(now):
		return
	var d := Vector2(desired.x, desired.z)
	if d.length_squared() < 0.25:
		return
	var dir := d.normalized()
	if now > edge_at or dir.dot(edge_dir) < 0.85:
		edge_at = now + 0.12
		edge_dir = dir
		edge_ok = _ground_ahead(dir.x, dir.y, steer_dist + 0.15)
	if not edge_ok:
		desired = Vector3.ZERO
		replan_at = minf(replan_at, now + 0.3)


func update(dt: float, now: float) -> void:
	if not active or not alive:
		return
	if puppet:
		_puppet_step(now)
		_animate(dt, now)
		return
	think(now)
	_integrate(dt, now)
	_animate(dt, now)


## Online, hosting: how this bot looks right now, for everyone else's headset
## (grounded, mid-jump, reaching out, swinging its sword, dizzy).
func net_flags_now(now: float) -> int:
	var f := 0
	if now - ground_time < 0.3 and not jumping:
		f |= 1
	if jumping:
		f |= 2
	if target != null and intent == "chase" and pos.distance_to(target.body_pos) < 2.2:
		f |= 4
	if now < swing_until:
		f |= 8
	if now < stun_until:
		f |= 16
	return f


func puppet_push(t: float, p: Vector3, f: float, v: Vector3, flags: int) -> void:
	net_snaps.append([t, p, f, v, flags])
	while net_snaps.size() > 10:
		net_snaps.pop_front()


func _puppet_step(now: float) -> void:
	if net_snaps.is_empty():
		return
	var rt := now - 0.1
	var a: Array = net_snaps[0]
	var b: Array = net_snaps[net_snaps.size() - 1]
	for i in range(net_snaps.size() - 1):
		if float(net_snaps[i][0]) <= rt and float(net_snaps[i + 1][0]) >= rt:
			a = net_snaps[i]
			b = net_snaps[i + 1]
			break
	var span := float(b[0]) - float(a[0])
	var k := clampf((rt - float(a[0])) / span, 0.0, 1.0) if span > 1e-4 else 1.0
	if rt >= float(b[0]):
		k = 1.0
	pos = (a[1] as Vector3).lerp(b[1], k)
	body_pos = pos
	vel = (a[3] as Vector3).lerp(b[3], k)
	net_facing = lerp_angle(float(a[2]), float(b[2]), k)
	net_flags = int(b[4])
	jumping = (net_flags & 2) != 0
	if (net_flags & 1) != 0:
		ground_time = now
	if (net_flags & 8) != 0 and now >= swing_until:
		swing_until = now + 0.3
	if (net_flags & 16) != 0:
		stun_until = maxf(stun_until, now + 0.15)


## Back to being our own bot (left the room): forget the host's copy.
func unpuppet() -> void:
	puppet = false
	net_snaps.clear()
	jumping = false
	has_path = false
	goal = -1


## (build 93) In the pool: it floats and paddles where it wants to go, slower
## than it runs; after you it dives too; at the edge it hops out.
const PADDLE := 0.45
var swims := false


func _paddle(dt: float, now: float) -> void:
	jumping = false
	near = phys.gather(pos.x, pos.y, pos.z, BOT_R + 0.6 + vel.length() * dt)
	var want := desired * PADDLE
	var y := Pool.top - 0.04
	if intent == "chase" and target != null and now >= stun_until and Pool.has(target.body_pos):
		var d: Vector3 = target.body_pos - pos
		want = d.normalized() * 4.5 * skill * speed_mult * personal * PADDLE
		y = target.body_pos.y
	elif want.length_squared() > 0.6:
		# at the edge: out it hops
		var dir := Vector2(want.x, want.z).normalized()
		if pos.y > Pool.top - 0.35 and not Pool.over(pos.x + dir.x * 0.75, pos.z + dir.y * 0.75):
			vel = Vector3(dir.x * 3.0, 4.6, dir.y * 3.0)
			_start_jump(now, -1)
			pos += vel * dt
			body_pos = pos
			return
	# (build 94: the stream takes it along)
	want += Pool.flow(pos) * 0.8
	var acc := 8.0 * dt
	var a := Vector2(want.x - vel.x, want.z - vel.z).limit_length(acc)
	vel.x += a.x
	vel.z += a.y
	vel.y = move_toward(vel.y, clampf((y - pos.y) * 3.5, -1.7, 1.5) + sin(now * 2.1 + personal * 9.0) * 0.07, (11.0 if vel.y > -2.5 else 30.0) * dt)
	pos += vel * dt
	if phys.resolve_sphere(near, pos, BOT_R, vel, true):
		pos = phys.rs_pos
		vel = phys.rs_vel
	body_pos = pos


func _integrate(dt: float, now: float) -> void:
	swims = Pool.has(pos) and not (jumping and now - jump_start < 0.45)
	if swims:
		_paddle(dt, now)
		return
	var grounded := is_grounded(now)
	if jumping:
		if jump_to >= 0:
			var b := nav.pos(jump_to)
			var disc := vel.y * vel.y + 2.0 * G * (pos.y - b.y)
			if disc > 0.0:
				var tl := maxf(0.12, (vel.y + sqrt(disc)) / G)
				var wx := (b.x - pos.x) / tl
				var wz := (b.z - pos.z) / tl
				var acc := 6.0 * dt
				var ax := wx - vel.x
				var az := wz - vel.z
				var al := sqrt(ax * ax + az * az)
				if al > acc:
					ax *= acc / al
					az *= acc / al
				vel.x += ax
				vel.z += az
		if now - jump_start > 3.0:
			jumping = false
	else:
		var hopping := now - ground_time < 0.75
		var acc := (26.0 if grounded or hopping else 4.0) * dt
		var ax := desired.x - vel.x
		var az := desired.z - vel.z
		var al := sqrt(ax * ax + az * az)
		if al > acc:
			ax *= acc / al
			az *= acc / al
		vel.x += ax
		vel.z += az
		if grounded and desired.x * desired.x + desired.z * desired.z > 1.0:
			vel.y = 2.2 + randf() * 0.5
	vel.y -= G * dt
	pos += vel * dt
	near = phys.gather(pos.x, pos.y, pos.z, BOT_R + 0.6 + vel.length() * dt)
	if phys.resolve_sphere(near, pos, BOT_R, vel, true):
		pos = phys.rs_pos
		vel = phys.rs_vel
		var bounced := false
		if phys.cbounce[phys.rs_col] > 0.0 and phys.rs_impact > 1.8 and phys.rs_n.y > 0.3:
			# bounce only if the flight lands somewhere safe (not off the island)
			var bv := Vector3(vel.x, maxf(vel.y, 8.2 + randf() * 2.5), vel.z)
			if not _safe_leap(bv):
				bv = Vector3(vel.x * 0.25, bv.y * 0.7, vel.z * 0.25)
			if _safe_leap(bv):
				vel = bv
				bounced = true
				_start_jump(now, -1)
				sfx.boing(pos, 0.55)
				fx.burst(pos - Vector3(0, BOT_R, 0), Color8(0xff, 0x7a, 0xb8), 8, 2.5, 0.5)
		if bounced:
			pass
		elif phys.rs_ground:
			if jumping and now - jump_start > 0.12:
				jumping = false
				if jump_to >= 0:
					var b := nav.pos(jump_to)
					if sqrt((b.x - pos.x) ** 2 + (b.z - pos.z) ** 2) > 1.6 or absf(b.y - pos.y) > 1.0:
						replan_at = now
				if phys.rs_impact > 3.0:
					sfx.tap(phys.cmat[phys.rs_col], minf(0.7, phys.rs_impact / 10.0), pos)
			if not jumping:
				ground_time = now
	if grounded and not jumping and desired.x * desired.x + desired.z * desired.z < 0.01:
		var f := maxf(0.0, 1.0 - 10.0 * dt)
		vel.x *= f
		vel.z *= f
	body_pos = pos
	if pos.y < -24.0:
		# the game may knock it out (during a round); otherwise pop back in
		if on_fell.is_valid() and on_fell.call(self):
			place_at(nav.random_good())
			return
		place_at(nav.random_good())
		fx.burst(pos, Color.WHITE, 12, 2.0, 0.6)


func _animate(dt: float, now: float) -> void:
	if MonsterLook.is_on(body):
		MonsterLook.animate(body, now + personal * 10.0, 0.0)
	var hs := sqrt(vel.x * vel.x + vel.z * vel.z)
	var yaw_t := facing
	var stunned := now < stun_until
	var chasing_close := not puppet and target != null and intent == "chase" and pos.distance_to(target.body_pos) < 6.0
	if puppet:
		yaw_t = net_facing
	elif chasing_close:
		var tp: Vector3 = target.body_pos
		yaw_t = atan2(tp.x - pos.x, tp.z - pos.z)
	elif hs > 0.6:
		yaw_t = atan2(vel.x, vel.z)
	if stunned:
		facing += dt * 9.0
	else:
		facing = lerp_angle(facing, yaw_t, 1.0 - exp(-10.0 * dt))
	position = pos
	rotation = Vector3(0, facing, 0)
	var sy := clampf(1.0 + vel.y * 0.035, 0.84, 1.2)
	var sxz := 1.0 / sqrt(sy)
	body.scale = Vector3(sxz, sy, sxz)
	body.rotation.x = minf(0.35, hs * 0.05)
	if now > blink_at:
		blink_end = now + 0.12
		blink_at = now + randf_range(2.0, 6.0)
	eyes.scale.y = 0.12 if now < blink_end else 1.0
	stars.visible = stunned
	if stunned:
		stars.rotation.y = now * 6.0
	if ring.visible:
		ring.rotation.y = now * 2.5
		ring.position.y = 0.62 + sin(now * 4.0) * 0.03

	if sword.visible:
		# a quick downward slash while swinging, otherwise held up and forward
		var k := clampf(1.0 - (swing_until - now) / 0.3, 0.0, 1.0)
		sword.rotation.x = 0.5 if now >= swing_until else lerpf(1.4, -0.5, k)
	var fx_ := sin(facing)
	var fz := cos(facing)
	var sx := cos(facing)
	var sz := -sin(facing)
	var grounded := now - ground_time < 0.3 and not jumping
	if grounded and hs > 0.5:
		anim_phase += dt * hs / 0.3
	var reach := ((net_flags & 4) != 0) if puppet else (target != null and intent == "chase" and pos.distance_to(target.body_pos) < 2.2)
	var k := 1.0 - exp(-26.0 * dt)
	for i in range(2):
		var sg := 1.0 if i == 1 else -1.0
		var ph := anim_phase + i * PI
		var fo := 0.14
		var up := -BOT_R + 0.09
		var so := 0.3
		if stunned:
			fo = 0.05
			up = 0.32 + sin(now * 12.0 + i * 3.0) * 0.08
			so = 0.24
		elif reach:
			fo = 0.5
			up = 0.05 + sin(now * 20.0 + i * 2.0) * 0.05
			so = 0.2
		elif not grounded:
			fo = 0.12
			up = 0.32
			so = 0.42
		elif hs > 0.5:
			fo = 0.08 - cos(ph) * 0.32
			up = -BOT_R + 0.1 + maxf(0.0, sin(ph)) * 0.22
		var t := Vector3(pos.x + fx_ * fo + sx * sg * so, pos.y + up, pos.z + fz * fo + sz * sg * so)
		var hp: Vector3 = hand_pos[i]
		hp = hp.lerp(t, k)
		hand_pos[i] = hp
		hand_nodes[i].global_transform = Transform3D(Basis(Vector3.UP, facing), hp)
		var sh := Vector3(pos.x + sx * sg * 0.25, pos.y + 0.02, pos.z + sz * sg * 0.25)
		# (the elbow bends down, out to the side, and a little back)
		FuzzModel.place_arm(arm_nodes[i], sh, hp, Vector3(sx * sg * 0.6, -1.0, sz * sg * 0.6) - Vector3(fx_, 0, fz) * 0.3, 1.0, 0.05)
	sph_pos[0] = pos
	sph_pos[1] = hand_pos[0]
	sph_pos[2] = hand_pos[1]

	# blob shadow on whatever is below
	if now > shadow_at:
		shadow_at = now + 0.08
		var lst := phys.gather(pos.x, pos.y - 3.0, pos.z, 3.5)
		if phys.sphere_cast(lst, pos, pos - Vector3(0, 7, 0), 0.05):
			shadow_y = phys.res_pos.y - 0.04
		else:
			shadow_y = -100.0
	shadow.global_position = Vector3(pos.x, shadow_y, pos.z)
	var sc := clampf(1.2 - (pos.y - shadow_y) * 0.12, 0.3, 1.0)
	shadow.scale = Vector3(sc, 1, sc)
	# (build 94: none on the bottom of the water)
	shadow.visible = visible and shadow_y > -50.0 and not (shadow_y < -0.05 and Pool.over(pos.x, pos.z))


## Keep bots from stacking on top of each other.
static func separate(bots: Array) -> void:
	var min_d := BOT_R * 2.0
	for i in range(bots.size()):
		var a: Bot = bots[i]
		if not a.active or not a.alive or a.puppet:
			continue
		for j in range(i + 1, bots.size()):
			var b: Bot = bots[j]
			if not b.active or not b.alive or b.puppet:
				continue
			var d := b.pos - a.pos
			var d2 := d.length_squared()
			if d2 < min_d * min_d and d2 > 1e-6:
				var dl := sqrt(d2)
				var push := (min_d - dl) * 0.5
				var nx := d.x / dl
				var nz := d.z / dl
				a.pos.x -= nx * push
				a.pos.z -= nz * push
				b.pos.x += nx * push
				b.pos.z += nz * push
