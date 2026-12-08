class_name HiddenMenu
extends Node3D
## The NonSaver copy's hidden ADVANCED MODS menu (only there: the normal game
## never makes one). Click both thumbsticks in together 3 times (within 3
## seconds) and it opens on your left hand; 3 times again closes it. Poke its
## buttons with your right hand:
##   FLY           hold a trigger to fly the way that hand points
##   FAST FLY      the same, 2.5 times faster
##   SPEED BOOST   your arms throw you 1.6 times harder
##   GHOST MONKE   in a room, everyone else sees you frozen where you turned
##                 it on, while you go where you like
##   RIG SPAM      copies of you pile up where you go (only on your screen:
##                 nobody else gets them)
##   TELE POINTER  a white ball where your right hand points: pull the right
##                 trigger and you're there
##   UNBAN         lifts your ban (a button, not a toggle)
##   KICK >        everyone in a room you host: poke a name to kick them (they
##                 can't come back until the room closes; an owner who isn't
##                 KICKABLE stays)
## Nothing here changes what other games understand: a kick is the room's own
## "kick" message, and GHOST MONKE just keeps sending the same pose.

const PANEL := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)), Vector3(-0.12, 0.0, 0.02))
const BTN_D := 0.03
const BTN_W := 0.15
const BTN_H := 0.05
const COLS := [-0.08, 0.08]
const ROWS := [0.035, -0.025, -0.085, -0.145]
const BACK_Y := -0.205
## both thumbsticks clicked in together this many times, this quickly
const COMBO := 3
const COMBO_WINDOW := 3.0
const FAST := 2.5
const BOOST := 1.6
## RIG SPAM: a copy this often, this many at most (the oldest goes)
const RIG_EVERY := 0.25
const RIG_MAX := 12
const TELE_RANGE := 40.0
const TOGGLES := ["fly", "fast", "speed", "ghost", "rig", "tele"]
const NAMES := {"fly": "FLY", "fast": "FAST FLY", "speed": "SPEED BOOST", "ghost": "GHOST MONKE",
	"rig": "RIG SPAM", "tele": "TELE POINTER"}
const GREEN := Color("#39ff14")

var main
var player: VRPlayer
var phys: Phys
var sfx: Sfx
var ui: GameUI
var fonts: Dictionary
var open := false
## "mods" or "kick"
var page := "mods"
## each toggle: on or off
var on := {}
var panel: Node3D
var note: Label3D
var buttons: Array = []
## the other panels on the left hand (opening this closes them)
var others: Array = []
var presses := 0
## for the self-test (and the computer's keys): read controls from here instead of the controllers
var fake := {}
## for the self-test: point the right hand this way (zero: the controller's own aim)
var test_aim := Vector3.ZERO
var both_was := false
var clicks: Array = []
var trig_was := false
## TELE POINTER: the white ball, and where it is ({"p", "n"}, or empty: nothing there)
var ball: MeshInstance3D
var tele_hit := {}
## RIG SPAM: the copies so far
var rigs: Array = []
var rig_at := 0.0
## KICK: the room's slots on the page, checked again each second
var kick_slots: Array = []
var kick_check := 0.0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	phys = main.level.phys
	sfx = main.sfx
	ui = main.ui
	fonts = main.fonts
	for id in TOGGLES:
		on[id] = false
	panel = Node3D.new()
	panel.transform = PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.35, 0.36, 0.012)
	back.mesh = bm
	back.material_override = _on_top(Level.unshaded(Color("#07090c")), 94)
	back.position = Vector3(0, -0.06, -0.008)
	back.layers = Mirror.EYES_ONLY
	panel.add_child(back)
	var title := _label(panel, "ADVANCED MODS", 0.00042, GREEN)
	title.position = Vector3(0, 0.09, 0.002)
	note = _label(panel, "", 0.0003, Color("#d0ffd0"))
	note.position = Vector3(0, 0.035, 0.002)
	note.visible = false
	ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	ball.mesh = sm
	ball.material_override = Level.unshaded(Color.WHITE)
	ball.top_level = true
	ball.visible = false
	add_child(ball)
	_build_page()


func _label(parent: Node, text: String, px: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = fonts["bold"]
	l.font_size = 64
	l.pixel_size = px
	l.modulate = color
	l.layers = Mirror.EYES_ONLY
	l.no_depth_test = true
	l.render_priority = 97
	parent.add_child(l)
	return l


## The menu draws over your own arms, like a HUD (only while it's open).
func _on_top(m: StandardMaterial3D, priority: int) -> StandardMaterial3D:
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	return m


func _button(id: String, x: float, y: float, slot := -1) -> void:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(BTN_W, BTN_H, BTN_D)
	mesh.mesh = bx
	var mat := _on_top(Level.lambert(Color.WHITE), 95)
	mat.emission_enabled = true
	mesh.material_override = mat
	mesh.position = Vector3(x, y, BTN_D / 2.0)
	mesh.layers = Mirror.EYES_ONLY
	panel.add_child(mesh)
	var label := _label(mesh, "", 0.00027, Color("#0b0f0b"))
	label.position = Vector3(0, 0, BTN_D / 2.0 + 0.002)
	buttons.append({"id": id, "x": x, "y": y, "w": BTN_W, "h": BTN_H, "mesh": mesh, "mat": mat, "label": label,
		"inside": false, "cool": 0.0, "slot": slot})


## This page's buttons: the six mods, UNBAN and KICK >; or the people in
## your room to kick, and < BACK.
func _build_page() -> void:
	for b in buttons:
		(b["mesh"] as Node).queue_free()
	buttons.clear()
	note.visible = false
	if page == "mods":
		for i in range(TOGGLES.size()):
			_button(TOGGLES[i], COLS[i % 2], ROWS[i / 2])
		_button("unban", COLS[0], ROWS[3])
		_button("kick", COLS[1], ROWS[3])
	else:
		kick_slots = _kick_slots()
		var net = main.net
		if net == null or net.mode != Net.HOSTING:
			note.text = "Host a room\nto kick people"
			note.visible = true
		elif kick_slots.is_empty():
			note.text = "Nobody else\nis here"
			note.visible = true
		for i in range(mini(kick_slots.size(), 8)):
			_button("kickp", COLS[i % 2], ROWS[i / 2], int(kick_slots[i]))
		_button("back", 0.0, BACK_Y)
	_refresh()


## Everyone else in the room you host, by slot.
func _kick_slots() -> Array:
	var out := []
	var net = main.net
	if net == null or net.mode != Net.HOSTING:
		return out
	for s in net.players:
		if int(s) != 0:
			out.append(int(s))
	out.sort()
	return out


func _refresh() -> void:
	for b in buttons:
		var id: String = b["id"]
		var text := ""
		var c := Color.WHITE
		if TOGGLES.has(id):
			text = NAMES[id] + "\n" + ("ON" if on[id] else "OFF")
			c = Color("#6dff7a") if on[id] else Color("#ff6b6b")
		elif id == "unban":
			text = "UNBAN"
			c = Color("#ffd166")
		elif id == "kick":
			text = "KICK >"
			c = Color("#ff9f43")
		elif id == "back":
			text = "< BACK"
			c = Color("#cbb8f0")
		elif id == "kickp":
			var p: Dictionary = main.net.players.get(int(b["slot"]), {}) if main.net else {}
			text = "KICK\n" + str(p.get("name", "?"))
			c = Color("#ff6b6b")
		b["label"].text = text
		b["mat"].albedo_color = c
		b["mat"].emission = c * 0.35


## A poke on one of the buttons.
func press(b: Dictionary) -> void:
	presses += 1
	var id: String = b["id"]
	if TOGGLES.has(id):
		set_mod(id, not on[id])
	elif id == "unban":
		unban()
	elif id == "kick":
		page = "kick"
		_build_page()
	elif id == "back":
		page = "mods"
		_build_page()
	elif id == "kickp":
		kick(int(b["slot"]))


## Turn one of the six mods on or off.
func set_mod(id: String, v: bool) -> void:
	on[id] = v
	match id:
		"fly", "fast":
			if not on["fly"] and not on["fast"]:
				player.fly_dir = Vector3.ZERO
				player.desk_fly = false
		"ghost":
			if main.net:
				main.net.ghost_pose = {}
				if v:
					main.net.ghost_pose = main.net.my_pose()
		"rig":
			rig_at = 0.0
			if not v:
				clear_rigs()
		"tele":
			if not v:
				ball.visible = false
				tele_hit = {}
	_refresh()


## UNBAN: your ban is gone (if you had one).
func unban() -> void:
	var r = main.roles
	if r.ban.is_empty():
		ui.toast("You're not banned", Color("#cbb8f0"))
		return
	r.unban()
	ui.toast("UNBANNED!", Color("#7bed9f"))


## KICK: someone out of the room you host.
func kick(s: int) -> void:
	var net = main.net
	if net == null or net.mode != Net.HOSTING:
		ui.toast("Host a room to kick people", Color("#ff6b6b"))
		_build_page()
		return
	var nm := str(net.players.get(s, {}).get("name", "?"))
	if net.host_kick(s):
		ui.toast(nm + " was kicked", Color("#ff9f43"))
	elif net.players.has(s):
		ui.toast(nm + " can't be kicked", Color("#cbb8f0"))
	_build_page()


func set_open(v: bool) -> void:
	if v:
		for o in others:
			if o.open:
				o.set_open(false)
		page = "mods"
		_build_page()
	open = v
	panel.visible = v
	ui.hide_watch = v
	sfx.click(player.head)
	player.haptic(player.hands[0], 0.4, 0.03)


func _pressed(side: int, action: StringName) -> bool:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(action)


func _amount(side: int, action: StringName) -> float:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return fake[k]
	var c: XRController3D = player.hands[side].controller
	return c.get_float(action) if c != null else 0.0


## Where a hand points: the controller's aim ray (falls back to the grip).
func _aim(side: int) -> Vector3:
	if side == 1 and test_aim != Vector3.ZERO:
		return test_aim.normalized()
	var tracker := XRServer.get_tracker(VRPlayer.TRACKERS[side]) as XRPositionalTracker
	if tracker:
		var pose := tracker.get_pose(&"aim")
		if pose != null and pose.has_tracking_data:
			return (player.rig_basis * pose.get_adjusted_transform().basis * Vector3(0, 0, -1)).normalized()
	return (player.hands[side].world_basis * Vector3(0, 0, -1)).normalized()


func update(_dt: float, now: float) -> void:
	# the secret: both thumbsticks clicked in together, 3 times
	var both := _pressed(0, &"primary_click") and _pressed(1, &"primary_click")
	if both and not both_was:
		clicks.append(now)
		while not clicks.is_empty() and now - float(clicks[0]) > COMBO_WINDOW:
			clicks.pop_front()
		if clicks.size() >= COMBO:
			clicks.clear()
			set_open(not open)
	both_was = both
	if open:
		_poke(now)
		if page == "kick" and now >= kick_check:
			kick_check = now + 1.0
			if _kick_slots() != kick_slots:
				_build_page()
	var free := not player.room_mode
	player.fly_mult = FAST if on["fast"] else 1.0
	player.mod_boost = BOOST if on["speed"] else 1.0
	# FLY / FAST FLY: each held trigger pushes you the way that hand points
	# (the right one is the TELE POINTER's while that's on)
	if on["fly"] or on["fast"]:
		var dir := Vector3.ZERO
		if free:
			for side in range(2):
				if side == 1 and on["tele"]:
					continue
				if _amount(side, &"trigger") > 0.5:
					dir += _aim(side)
		player.fly_dir = dir
		player.desk_fly = free
	# TELE POINTER
	if on["tele"] and free:
		tele_hit = ray(player.hands[1].pos, _aim(1), TELE_RANGE)
		ball.visible = not tele_hit.is_empty()
		if ball.visible:
			ball.global_position = tele_hit["p"]
		var t := _amount(1, &"trigger") > 0.5
		if t and not trig_was and not tele_hit.is_empty():
			teleport(tele_hit["p"], tele_hit["n"])
		trig_was = t
	else:
		ball.visible = false
		trig_was = false
	# RIG SPAM
	if on["rig"] and free and now >= rig_at:
		rig_at = now + RIG_EVERY
		_spawn_rig(now)


func _poke(now: float) -> void:
	var lp: Vector3 = panel.global_transform.affine_inverse() * player.hands[1].pos
	for b in buttons.duplicate():
		var inside: bool = absf(lp.x - float(b["x"])) < b["w"] / 2.0 + 0.01 and absf(lp.y - float(b["y"])) < b["h"] / 2.0 + 0.01 \
			and lp.z < BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.06
		if inside and not b["inside"] and now > b["cool"]:
			b["cool"] = now + 0.3
			b["inside"] = true
			sfx.click(b["mesh"].global_position)
			player.haptic(player.hands[1], 0.5, 0.04)
			press(b)
			# (a page change makes new buttons: the hand starts out inside them)
			for nb in buttons:
				nb["inside"] = absf(lp.x - float(nb["x"])) < nb["w"] / 2.0 + 0.01 and absf(lp.y - float(nb["y"])) < nb["h"] / 2.0 + 0.01 \
					and lp.z < BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.06
			return
		b["inside"] = inside


## Where a ray first meets the world (stepping by the distance to the nearest
## shape): {"p": the point, "n": the way the surface faces}, or {} if nothing.
func ray(o: Vector3, d: Vector3, far: float) -> Dictionary:
	if d == Vector3.ZERO:
		return {}
	d = d.normalized()
	var t := 0.05
	# (a hand resting on the ground: start past what it's touching)
	while t < 0.6:
		var q := o + d * t
		var ql := phys.gather(q.x, q.y, q.z, 0.5)
		if ql.is_empty() or phys.sdf(q.x, q.y, q.z, ql) > 0.02:
			break
		t += 0.05
	var steps := 0
	while t < far and steps < 240:
		steps += 1
		var p := o + d * t
		var lst := phys.gather(p.x, p.y, p.z, 2.0)
		var dist := 2.0
		if not lst.is_empty():
			dist = minf(phys.sdf(p.x, p.y, p.z, lst), 2.0)
		if dist < 0.02:
			return {"p": p, "n": _normal(p)}
		t += maxf(dist * 0.9, 0.02)
	return {}


func _normal(p: Vector3) -> Vector3:
	var lst := phys.gather(p.x, p.y, p.z, 0.6)
	if lst.is_empty():
		return Vector3.UP
	var e := 0.02
	var n := Vector3(
		phys.sdf(p.x + e, p.y, p.z, lst) - phys.sdf(p.x - e, p.y, p.z, lst),
		phys.sdf(p.x, p.y + e, p.z, lst) - phys.sdf(p.x, p.y - e, p.z, lst),
		phys.sdf(p.x, p.y, p.z + e, lst) - phys.sdf(p.x, p.y, p.z - e, lst))
	return n.normalized() if n.length() > 1e-6 else Vector3.UP


## TELE POINTER: your head goes just off the spot (above it, on a floor) and
## you start from still.
func teleport(p: Vector3, n: Vector3) -> void:
	var from: Vector3 = player.head
	var head := p + n * 0.4
	if n.y > 0.6:
		head = p + Vector3(0, 0.9, 0)
	for i in range(10):
		var lst := phys.gather(head.x, head.y, head.z, 1.0)
		if lst.is_empty() or phys.sdf(head.x, head.y, head.z, lst) > 0.3:
			break
		head += (n if n != Vector3.ZERO else Vector3.UP) * 0.2
	if main.mode == "desktop":
		player.desk_body = head
	else:
		player.rig_pos = head - player.rig_basis * player.head_local
		player.reset_hands()
	player.vel = Vector3.ZERO
	player.hist_n = 0
	if main.fx:
		main.fx.burst(from, Color.WHITE, 14, 2.0, 0.4)
		main.fx.burst(head, Color.WHITE, 14, 2.0, 0.4)
	sfx.whoosh_up()


## RIG SPAM: one more copy of you, standing where you are now (yours only).
func _spawn_rig(now: float) -> void:
	var a := RemoteAvatar.new()
	add_child(a)
	a.setup(main.level.meshes, fonts, phys, main.fx)
	a.set_profile(player.pname, player.color_idx, player.hat, player.face_badge, false)
	a.push_pose(now, live_pose())
	a.update(0.0, now + 1.0)
	rigs.append(a)
	while rigs.size() > RIG_MAX:
		var old: RemoteAvatar = rigs.pop_front()
		old.poof(true)


func clear_rigs() -> void:
	for a in rigs:
		if is_instance_valid(a):
			a.poof(true)
	rigs.clear()


## Your real pose right now (not GHOST MONKE's frozen one).
func live_pose() -> Dictionary:
	var net = main.net
	if net == null:
		return {}
	var g: Dictionary = net.ghost_pose
	net.ghost_pose = {}
	var pose: Dictionary = net.my_pose()
	net.ghost_pose = g
	return pose
