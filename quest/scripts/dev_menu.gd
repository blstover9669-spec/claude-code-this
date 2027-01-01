class_name DevMenu
extends Node3D
## (V2.8.0) The Developer menu, for the developer (the game's developer),
## and (V2.9.0) DEVELOPERs and CO-DEVELOPERs (roles only the developer can
## give; V2.8.0 called CO-DEVELOPER "JUNIOR DEVELOPER"). Turn it on first:
## menu button (☰) -> DEV SETTINGS -> DEVELOPER MENU. Then tap B on the
## right controller (B on a computer) and it opens in front of you; tap B
## again to close it. Black, white words, ON green and OFF red. Its tabs are
## the words down its left side; poke them, and everything else, with either
## hand (click on a computer).
##   Mods
##     FLY         hold the right trigger: you fly the way that hand points
##     PLATFORMS   hold a grip (or hold X or A a moment): a platform under
##                 that hand to push off, even in mid-air
##     GHOSTFUZZ   then tap A: nobody can see you (and back)
##     LONG ARMS   your arms reach further
##     TELEPORT    hold either trigger: a line shows where you'll land; let
##                 go and you're there
##     TELEPORT TO ERROR WORLD        the Hollow One's ERROR world, the real
##                                    one (it closes the game when it gets you)
##     TELEPORT TO DREAM ERROR WORLD  the DEATH dream, as a dev trip: being
##                                    caught can't curse you
##   Objects (the developer and DEVELOPERs: CO-DEVELOPERs can't): see DevObjects.
##     PointToObject  a blue line from your right hand: pull the trigger on
##                    an object to pick it (it turns blue, its name shows)
##     Position / Scale / Rotation  Y X Z boxes: poke one, type on the
##                    keys, OK (Rotation in degrees; build 76)
##     Physics, Collisions, Rotation (build 76: physics turns it too, or
##     not), Delete, Undo, Redo
##   Ingame information
##     the multiplayer server you're in, if it's public or private, your
##     InGameID and who's playing (words only)
##   Bans (build 77)
##     every banned player (the owner's BAN, from the message boards) and the
##     time they have left, each with UNBAN: their game gets it as soon as
##     it's on, and they can play again
##   Admin (build 116; only the developer: nobody else even sees the tab)
##     a box for a number, and a green button: that many more bots, for
##     everyone in the room (0: no added bots any more). GPU: they need no
##     move points, the graphics chip moves them (see Crowd)
## The right trigger is the pointer's while PointToObject is on, then FLY's,
## then TELEPORT's; the left trigger is TELEPORT's.

const W := 0.9
const H := 0.58
## the tabs down the left (only their words)
const TABS := ["Mods", "Objects", "Ingame\ninformation", "Bans", "Admin"]
const TAB_Y := [0.16, 0.095, 0.015, -0.065, -0.5]
## (build 116) with the Admin tab there: a little closer together
const TAB_Y5 := [0.17, 0.118, 0.052, -0.016, -0.068]
const ADMIN := 4
## (build 77) the Bans page: rows a page, and where they go
const BAN_ROWS := 5
const BAN_Y := [0.075, 0.03, -0.015, -0.06, -0.105]
const TAB_X := -0.41
const COL_X := -0.19
const PAGE_X := -0.165
const RIGHT_X := 0.425
## colors
const BG := Color("#000000")
const TEXT := Color("#ffffff")
const DIM := Color("#a0a0a0")
const FAINT := Color("#5c5c5c")
const LINE := Color("#3c3c3c")
const EDGE := Color("#e8e8e8")
const FILL := Color("#121212")
const ON := Color("#2ecc40")
const OFF := Color("#ff4136")
const BLUE := Color("#3d8bff")
const TELE := Color("#c59bff")
## draw order: the menu draws over everything (nothing in the world hides it)
const P_BACK := 70
const P_CARD := 71
const P_LINE := 72
const P_BOX := 73
const P_FILL := 74
const P_TEXT := 77
## the Mods page: [id, name, how]
const MODS := [
	["fly", "Fly", "hold the right trigger"],
	["platforms", "Platforms", "hold a grip, or hold X or A"],
	["ghost", "GhostFuzz", "then tap A to hide"],
	["arms", "Long arms", "your arms reach further"],
	["teleport", "Teleport", "hold a trigger, let go to land"],
]
const MOD_Y := [0.085, 0.035, -0.015, -0.065, -0.115]
const PILL_W := 0.078
const PILL_H := 0.034
const PILL_X := 0.38
## LONG ARMS: how much further
const ARM_SCALE := 1.4
const TELE_RANGE := 40.0
## the pointer's line, as far as it shows when it meets nothing
const POINT_SHOW := 12.0
const PLAT_HALF := Vector3(0.17, 0.02, 0.17)
const FAR := Vector3(0.0, -1000.0, 0.0)
## X or A held this long: a platform (a quick tap is still a tap)
const HOLD := 0.25
## farther than this from your head: it comes back in front of you
const FOLLOW := 1.6
## the Objects page: the boxes (Y X Z, in that order) and the keys
const BOX_X := [-0.025, 0.06, 0.145]
const AXES := ["y", "x", "z"]
const BOX_W := 0.08
const BOX_H := 0.036
const ROW_POS := -0.003
const ROW_SCALE := -0.046
## (build 76) the Rotation boxes, then the switches' two rows and the buttons
const ROW_ROT := -0.089
const ROW_SW := -0.133
const ROW_SW2 := -0.175
const ROW_BTN := -0.217
const KEY_X := [0.245, 0.318, 0.391]
const KEY_Y := [0.03, -0.018, -0.066, -0.114, -0.162]
const KEYS := [["7", "8", "9"], ["4", "5", "6"], ["1", "2", "3"], ["-", "0", "."], ["BACK", "OK"]]

var main
var player: VRPlayer
var roles: Roles
var objects: DevObjects
var open := false
var panel: Node3D
## 0 Mods, 1 Objects, 2 Ingame information
var page := 0
var pages: Array = []
## everything you can poke: {"id", "page" (-1: every page), "x", "y", "w",
## "h", "kind", "fill", "border", "label", "inside": [l, r], "cool"}
var controls: Array = []
var by_id := {}
var tab_labels: Array = []
var tab_marks: Array = []
var lock_note: Label3D
var role_label: Label3D
var who_label: Label3D
var fps_label: Label3D
var status_label: Label3D
var status_until := 0.0
var page_title: Label3D
var page_sub: Label3D
## Objects: the name, its details, the boxes' words, the keys' area
var obj_name: Label3D
var obj_card: Label3D
var keypad: Node3D
var card: Node3D
var box_values := {}
## Ingame information: the values
var info_values: Array = []
var info_at := 0.0
## (build 116) Admin: the number in the box, its keys, and who it's for
var bots_text: Label3D
var bots_note: Label3D
var admin_keys: Node3D
var bots_typed := ""
var admin_was := false
## (build 77) Bans: each row's holder, name, time left; who's on each row;
## the page; what the list was when last drawn
var ban_rows: Array = []
var ban_ids: Array = []
var ban_page := 0
var ban_sig := ""
var ban_empty: Label3D
var ban_page_label: Label3D
## the mods
var fly := false
var platforms := false
var arms := false
var teleport := false
var pointer := false
var plat_col := [-1, -1]
var plat_on := [false, false]
var plat_mesh: Array[MeshInstance3D] = []
var face_t := [0.0, 0.0]
var tele_held := [false, false]
var tele_hit := [{}, {}]
var trig_was := [false, false]
var line_point: MeshInstance3D
var dot_point: MeshInstance3D
var line_tele: MeshInstance3D
var ring_tele: MeshInstance3D
## B: down, and whether it went with another button (a combo, not this)
var b_was := false
var b_combo := false
## (SteamVR copy, in VR) when B went down, and whether holding it already opened the menu
var b_down_at := 0.0
var b_fired := false
var was_allowed := false
## typing in a box: which ("py", "sx", ...), what's typed, and whether the
## next key starts it over
var editing := ""
var typed := ""
var fresh := false
var clock := 0.0
var presses := 0
## (self-test, and the computer's keys) controls from here instead of the
## controllers: "1:by_button", "0:trigger", ... ; hands to poke with; aim
var fake := {}
var fake_hands: Array = []
var test_aim := [Vector3.ZERO, Vector3.ZERO]


func setup(p_main) -> void:
	main = p_main
	player = main.player
	roles = main.roles
	objects = DevObjects.new()
	objects.name = "DevObjects"
	add_child(objects)
	objects.setup(main)
	var ph: Phys = main.level.phys
	for side in range(2):
		plat_col[side] = ph.add_box(FAR, PLAT_HALF, Basis.IDENTITY, "stone")
		var m := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = PLAT_HALF * 2.0
		m.mesh = pm
		var mat := Level.lambert(Color("#1d1d1d"))
		mat.emission_enabled = true
		mat.emission = Color("#3d8bff") * 0.3
		m.material_override = mat
		m.visible = false
		m.top_level = true
		add_child(m)
		plat_mesh.append(m)
	line_point = _line(BLUE)
	dot_point = _dot(BLUE)
	line_tele = _line(TELE)
	ring_tele = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.24
	cm.bottom_radius = 0.24
	cm.height = 0.012
	ring_tele.mesh = cm
	var rm := Level.unshaded(Color(TELE, 0.55))
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_tele.material_override = rm
	ring_tele.top_level = true
	ring_tele.visible = false
	ring_tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring_tele)


func _line(c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.007, 0.007, 1.0)
	mi.mesh = bm
	mi.material_override = Level.unshaded(c)
	mi.top_level = true
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = Mirror.EYES_ONLY | Horror.VISION
	add_child(mi)
	return mi


func _dot(c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.05
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = Level.unshaded(c)
	mi.top_level = true
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = Mirror.EYES_ONLY | Horror.VISION
	add_child(mi)
	return mi


static func _set_line(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		mi.visible = false
		return
	var f := d / l
	var up := Vector3.UP if absf(f.y) < 0.98 else Vector3.RIGHT
	var bs := Basis.looking_at(f, up)
	mi.global_transform = Transform3D(Basis(bs.x, bs.y, bs.z * l), (a + b) * 0.5)
	mi.visible = true


# ================================================================ who

## May you have it? The developer, DEVELOPERs and CO-DEVELOPERs, with the switch on.
func allowed() -> bool:
	return roles.can_dev() and bool(main.profile.get_value("dev", "menu", false))


func can_objects() -> bool:
	return roles.can_dev_objects()


## (build 116) The Admin tab: the game's developer, on their own headsets.
func can_admin() -> bool:
	return roles.main_owner()


## Typing in a box (the computer's keys go there, not to the game).
func typing() -> bool:
	return open and editing != ""


func _pressed(side: int, action: StringName) -> bool:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return bool(fake[k])
	var c: XRController3D = player.hands[side].controller
	return c != null and c.is_button_pressed(action)


func _amount(side: int, action: StringName) -> float:
	var k := "%d:%s" % [side, action]
	if fake.has(k):
		return float(fake[k])
	var c: XRController3D = player.hands[side].controller
	return c.get_float(action) if c != null else 0.0


func _desktop() -> bool:
	return main.mode == "desktop"


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


## Where a hand points from, and which way (a computer: from your eyes, the
## way you look).
func _from(side: int) -> Vector3:
	if _desktop() and test_aim[side] == Vector3.ZERO:
		return player.head
	return _hand(side)


func _aim(side: int) -> Vector3:
	if test_aim[side] != Vector3.ZERO:
		return (test_aim[side] as Vector3).normalized()
	if _desktop():
		return (player.head_basis * Vector3(0, 0, -1)).normalized()
	var tracker := XRServer.get_tracker(VRPlayer.TRACKERS[side]) as XRPositionalTracker
	if tracker:
		var pose := tracker.get_pose(&"aim")
		if pose != null and pose.has_tracking_data:
			return (player.rig_basis * pose.get_adjusted_transform().basis * Vector3(0, 0, -1)).normalized()
	return (player.hands[side].world_basis * Vector3(0, 0, -1)).normalized()


# ========================================================= every frame

func update(dt: float, now: float) -> void:
	clock = now
	objects.update(dt, now)
	if not allowed():
		if was_allowed:
			_all_off()
		was_allowed = false
		return
	if not was_allowed:
		was_allowed = true
	# B: a tap opens it or closes it (B with X, Y or A is something else).
	# (SteamVR copy, in VR: a tap of B is the menu's there, so it's B held)
	var b := _pressed(1, &"by_button")
	var hold: bool = main.steamvr and main.mode == "vr"
	if b and not b_was:
		b_combo = false
		b_down_at = now
		b_fired = false
	if b and (_pressed(0, &"ax_button") or _pressed(0, &"by_button") or _pressed(1, &"ax_button")):
		b_combo = true
	if hold:
		if b and not b_combo and not b_fired and now - b_down_at >= Settings.B_HOLD:
			b_fired = true
			set_open(not open)
	elif not b and b_was and not b_combo:
		set_open(not open)
	b_was = b
	if open:
		if panel.global_position.distance_to(player.head) > FOLLOW:
			_place()
		_poke(now)
		_refresh_live(now)
	_platforms(dt)
	_fly()
	player.arm_scale = ARM_SCALE if arms and not player.room_mode else 1.0
	_triggers()


## Everything off (not allowed any more: the switch went off, or the role went).
func _all_off() -> void:
	if open:
		set_open(false)
	fly = false
	platforms = false
	arms = false
	teleport = false
	pointer = false
	editing = ""
	for side in range(2):
		if plat_on[side]:
			_drop_platform(side)
		tele_held[side] = false
	player.arm_scale = 1.0
	var v = main.vents
	if v != null and v.ghost_on and not (v.mod_ok() and v.modmenu_on):
		v.set_ghost_on(false)
	for mi in [line_point, dot_point, line_tele, ring_tele]:
		(mi as Node3D).visible = false
	objects.select(-1)


func set_open(v: bool) -> void:
	open = v
	if v:
		_build()
		_place()
		_show_page()
		_refresh_all()
		info_at = 0.0
	else:
		editing = ""
	if panel:
		panel.visible = v
	main.sfx.click(player.head)
	player.haptic(player.hands[1], 0.4, 0.03)


## In front of you, a little below your eyes, facing you.
func _place() -> void:
	var f := player.head_basis * Vector3(0, 0, -1)
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)
	var at := player.head + f * 0.55 + Vector3(0, -0.1, 0)
	panel.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), at)


# ================================================================ mods

func _fly() -> void:
	var dir := Vector3.ZERO
	if fly and not player.room_mode and not pointer_on() and _amount(1, &"trigger") > 0.5 and not main.shroomcraft.uses(1, "trigger"):
		dir = _aim(1)
	# (the Modmenu set its own this frame: this adds to it)
	player.fly_dir += dir
	player.desk_fly = player.desk_fly or (fly and not player.room_mode)


func _platforms(dt: float) -> void:
	var ghost_a: bool = main.vents != null and main.vents.ghost_on
	for side in range(2):
		var want := false
		if platforms and not player.room_mode:
			want = _amount(side, &"grip") > 0.6 and not main.shroomcraft.uses(side, "grip")
			# X (left) or A (right) held a moment (A is GhostFuzz's while that's on)
			var face := _pressed(side, &"ax_button") and not (side == 1 and ghost_a)
			face_t[side] = (float(face_t[side]) + dt) if face else 0.0
			want = want or float(face_t[side]) >= HOLD
		else:
			face_t[side] = 0.0
		if want and not plat_on[side]:
			_place_platform(side)
		elif not want and plat_on[side]:
			_drop_platform(side)
	# (a platform on X: the Modmenu doesn't open or close when you let go)
	if float(face_t[0]) >= HOLD and main.modmenu:
		main.modmenu.x_combo = true


## X or A is a platform right now (so X + A isn't the console).
func face_busy() -> bool:
	return float(face_t[0]) >= HOLD or float(face_t[1]) >= HOLD


func _place_platform(side: int) -> void:
	var xf: Transform3D = ModMenu.platform_spot(player, side, _desktop(), PLAT_HALF)
	main.level.phys.set_box(plat_col[side], xf.origin, PLAT_HALF, xf.basis)
	plat_mesh[side].global_transform = xf
	plat_mesh[side].visible = true
	plat_on[side] = true


func _drop_platform(side: int) -> void:
	main.level.phys.set_box(plat_col[side], FAR, PLAT_HALF, Basis.IDENTITY)
	plat_mesh[side].visible = false
	plat_on[side] = false
	for h in player.hands:
		if h.contact and h.col == plat_col[side]:
			h.contact = false


func pointer_on() -> bool:
	return pointer and can_objects()


## The triggers: the pointer (right), then FLY (right), then TELEPORT (either).
func _triggers() -> void:
	for side in range(2):
		var t: bool = _amount(side, &"trigger") > 0.5 and not main.shroomcraft.uses(side, "trigger")
		var down: bool = t and not trig_was[side]
		trig_was[side] = t
		var right_busy := side == 1 and (pointer_on() or fly)
		# TELEPORT: hold to aim, let go to land
		var aim := teleport and t and not right_busy and not player.room_mode
		if aim:
			tele_hit[side] = main.level.phys.ray(_from(side), _aim(side), TELE_RANGE)
		elif tele_held[side]:
			var hit: Dictionary = tele_hit[side]
			if not hit.is_empty():
				_teleport(hit["p"], hit["n"])
			tele_hit[side] = {}
		tele_held[side] = aim
		if side == 1:
			_pointer(down)
	var showing := -1
	for side in range(2):
		if tele_held[side] and not (tele_hit[side] as Dictionary).is_empty():
			showing = side
	if showing >= 0:
		var hit: Dictionary = tele_hit[showing]
		_set_line(line_tele, _from(showing), hit["p"])
		var n: Vector3 = hit["n"]
		var up := n if n.length() > 0.1 else Vector3.UP
		var side_v := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		ring_tele.global_transform = Transform3D(Basis(side_v, up, side_v.cross(up)), (hit["p"] as Vector3) + up * 0.01)
		ring_tele.visible = true
	else:
		line_tele.visible = false
		ring_tele.visible = false


## PointToObject: the blue line, and the right trigger picks what it's on.
func _pointer(down: bool) -> void:
	if not pointer_on() or player.room_mode:
		line_point.visible = false
		dot_point.visible = false
		return
	var o := _from(1)
	var d := _aim(1)
	var end := o + d * POINT_SHOW
	var hit: Dictionary = main.level.phys.ray(o, d, POINT_SHOW)
	if not hit.is_empty():
		end = hit["p"]
	# (pointing at this menu: the line stops there, and the trigger does nothing)
	var on_menu := false
	if open:
		var t := _menu_hit(o, d)
		if t >= 0.0 and t < o.distance_to(end):
			end = o + d * t
			on_menu = true
	if down and not on_menu:
		if not objects.all_known():
			_status("Getting the objects ready... try again")
		else:
			var got: Dictionary = objects.pick(o, d)
			if got.is_empty():
				_status("Nothing to pick there")
			else:
				objects.select(int(got["i"]))
				end = got["p"]
				editing = ""
				_status("Picked " + objects.names[int(got["i"])])
				_refresh_objects()
				main.sfx.click(end)
				player.haptic(player.hands[1], 0.5, 0.05)
	_set_line(line_point, o, end)
	dot_point.global_position = end
	dot_point.visible = true


## How far along a ray it meets this menu (-1: it doesn't).
func _menu_hit(o: Vector3, d: Vector3) -> float:
	var inv := panel.global_transform.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	if absf(ld.z) < 1e-6:
		return -1.0
	var t := -lo.z / ld.z
	if t < 0.0:
		return -1.0
	var p := lo + ld * t
	if absf(p.x) > W * 0.5 or absf(p.y) > H * 0.5:
		return -1.0
	return t


## Your head just off the spot (above it, on a floor), starting from still.
func _teleport(p: Vector3, n: Vector3) -> void:
	var ph: Phys = main.level.phys
	var from: Vector3 = player.head
	var head := p + n * 0.4
	if n.y > 0.6:
		head = p + Vector3(0, 0.9, 0)
	for i in range(10):
		var lst := ph.gather(head.x, head.y, head.z, 1.0)
		if lst.is_empty() or ph.sdf(head.x, head.y, head.z, lst) > 0.3:
			break
		head += (n if n != Vector3.ZERO else Vector3.UP) * 0.2
	if _desktop():
		player.desk_body = head
	else:
		player.rig_pos = head - player.rig_basis * player.head_local
		player.reset_hands()
	player.vel = Vector3.ZERO
	player.hist_n = 0
	if main.fx:
		main.fx.burst(from, TELE, 14, 2.0, 0.4)
		main.fx.burst(head, TELE, 14, 2.0, 0.4)
	main.sfx.whoosh_up()


## Why you can't go to another world from here right now ("" if you can).
func _busy() -> String:
	if main.hollow.active:
		return "You're in the ERROR world already"
	var dd = main.death_dream
	if dd != null and (dd.active or dd.cursed):
		return "Not during the DEATH dream"
	if main.tutorial != null and main.tutorial.active:
		return "Finish the tutorial first"
	if main.wardrobe.active or player.room_mode:
		return "Leave the wardrobe first"
	if main.vents != null and main.vents.hidden():
		return "Leave the vents first"
	return ""


func _error_world() -> void:
	var why := _busy()
	if why != "":
		_status(why)
		return
	# (it's a world of its own: out of any room first)
	if main.net.in_room():
		main.net.leave()
	set_open(false)
	main.hollow.begin()


func _dream_world() -> void:
	var why := _busy()
	if why != "":
		_status(why)
		return
	if main.death_dream.dev_start():
		set_open(false)
	else:
		_status("The dream can't start here")


# ================================================================ poking

func _poke(now: float) -> void:
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var lp: Vector3 = inv * _hand(hi)
		var near_it := lp.z < 0.05 and lp.z > -0.05
		for c in controls:
			var inside := near_it and _shown(c) and _over(c, lp)
			var was: Array = c["inside"]
			if inside and not was[hi] and now >= float(c["cool"]):
				c["cool"] = now + 0.25
				was[hi] = true
				presses += 1
				main.sfx.click(panel.global_position)
				player.haptic(player.hands[hi], 0.45, 0.03)
				press(str(c["id"]))
				# (what's under the hand now doesn't go off until it leaves)
				for c2 in controls:
					(c2["inside"] as Array)[hi] = near_it and _shown(c2) and _over(c2, lp)
				return
			was[hi] = inside


static func _over(c: Dictionary, lp: Vector3) -> bool:
	return absf(lp.x - float(c["x"])) < float(c["w"]) * 0.5 + 0.006 and absf(lp.y - float(c["y"])) < float(c["h"]) * 0.5 + 0.006


func _shown(c: Dictionary) -> bool:
	var pg := int(c["page"])
	if (pg == ADMIN or str(c["id"]) == "tab%d" % ADMIN) and not can_admin():
		return false
	if pg >= 0 and pg != page:
		return false
	var holder: Node3D = c.get("holder")
	return holder == null or holder.visible


## Poke one (by its id): the self-test calls this too.
func press(id: String) -> void:
	if id.begins_with("tab"):
		var i := int(id.substr(3))
		if i == 1 and not can_objects():
			_show_page()
			_status("Objects: only DEVELOPERs can use them")
			return
		if i == ADMIN and not can_admin():
			return
		page = i
		editing = ""
		_show_page()
		_refresh_all()
		return
	if id.begins_with("k_"):
		_key(id.substr(2))
		return
	if id.begins_with("a_") or id == "gpu" or id == "bots":
		_admin(id)
		return
	if id.begins_with("unban") and id.length() == 6:
		_unban_row(int(id.substr(5)))
		return
	if id == "bans_prev" or id == "bans_next":
		ban_page += -1 if id == "bans_prev" else 1
		ban_sig = ""
		_refresh_bans()
		return
	if id.length() == 2 and id[0] in ["p", "s", "r"] and id[1] in ["x", "y", "z"]:
		_box(id)
		return
	match id:
		"fly":
			fly = not fly
		"platforms":
			platforms = not platforms
		"ghost":
			if main.vents != null:
				main.vents.set_ghost_on(not main.vents.ghost_on)
		"arms":
			arms = not arms
		"teleport":
			teleport = not teleport
		"error":
			_error_world()
		"dream":
			_dream_world()
		"pointer":
			if not can_objects():
				_status("Objects: only DEVELOPERs can use them")
				return
			pointer = not pointer
			if pointer:
				objects.all_known()
		"physics", "collisions", "turns", "delete":
			_object_switch(id)
		"undo":
			var e: Dictionary = objects.undo_last()
			_status(("Undid: %s %s" % [e["w"], objects.names[int(e["i"])]]) if not e.is_empty() else "Nothing to undo")
		"redo":
			var e: Dictionary = objects.redo_last()
			_status(("Redid: %s %s" % [e["w"], objects.names[int(e["i"])]]) if not e.is_empty() else "Nothing to redo")
	_refresh_all()


func _can_edit() -> bool:
	if not can_objects():
		return false
	if main.level.wreck != null:
		_status("Objects can't change in the ERROR world")
		return false
	if objects.selected < 0:
		_status("Pick an object first (PointToObject)")
		return false
	return true


func _object_switch(id: String) -> void:
	if not _can_edit():
		return
	var i: int = objects.selected
	var st: Dictionary = objects.state(i).duplicate()
	var name: String = objects.names[i]
	match id:
		"physics":
			st["f"] = not st["f"]
			objects.change(i, st, "Physics on:" if st["f"] else "Physics off:")
			_status(("Physics on: " if st["f"] else "Physics off: ") + name)
		"collisions":
			st["c"] = not st["c"]
			objects.change(i, st, "Collisions on:" if st["c"] else "Collisions off:")
			_status(("Collisions on: " if st["c"] else "Collisions off: ") + name)
		"turns":
			# (build 76) physics turns it too (tips, rolls, spins), or not
			st["ro"] = not st["ro"]
			objects.change(i, st, "Rotation on:" if st["ro"] else "Rotation off:")
			_status(("Rotation on: physics turns " if st["ro"] else "Rotation off: physics won't turn ") + name)
		"delete":
			if st["d"]:
				_status(name + " is deleted already (Undo brings it back)")
				return
			st["d"] = true
			objects.change(i, st, "Deleted")
			_status("Deleted " + name)


## A Y X Z box: poke it, then type.
func _box(id: String) -> void:
	if not _can_edit():
		return
	editing = id
	typed = _value_text(id)
	fresh = true


func _value_text(id: String) -> String:
	if objects.selected < 0:
		return ""
	var st: Dictionary = objects.state(objects.selected)
	if id[0] == "r":
		# (build 76) degrees
		return String.num(snappedf((st["r"] as Vector3)[_axis(id[1])], 0.1), 1)
	var v: Vector3 = st["p"] if id[0] == "p" else st["s"]
	return String.num(snappedf(v[_axis(id[1])], 0.01), 2)


static func _axis(a: String) -> int:
	return 0 if a == "x" else (1 if a == "y" else 2)


## (build 116) The Admin tab: its box, its green button, and GPU.
func _admin(id: String) -> void:
	if not can_admin() or main.crowd == null:
		return
	if id.begins_with("a_k"):
		_key(id.substr(3))
		return
	match id:
		"bots":
			editing = "bots"
			fresh = true
		"a_add":
			if bots_typed == "":
				_status("Type a number first")
			else:
				editing = ""
				_status(main.crowd.ask(int(bots_typed)))
		"gpu":
			_status(main.crowd.ask_gpu(not main.crowd.gpu))
	_refresh_admin()


func _refresh_admin() -> void:
	if bots_text == null:
		return
	var on := editing == "bots"
	bots_text.text = (bots_typed + "|") if on and not fresh else (bots_typed if bots_typed != "" else ("|" if on else "0"))
	bots_text.modulate = TEXT if bots_typed != "" or on else FAINT
	(by_id["bots"]["border"].material_override as StandardMaterial3D).albedo_color = BLUE if on else EDGE
	admin_keys.visible = on
	_pill("gpu", main.crowd != null and main.crowd.gpu)
	var n: int = main.crowd.want if main.crowd else 0
	var here: int = main.crowd.list.size() if main.crowd else 0
	bots_note.text = "0 takes them away again" if n == 0 else (("%d here, %d more coming. 0: stop" % [here, n - here]) if here < n else "%d now. 0 takes them away" % n)
	# (a long number gets smaller, so it fits in the box)
	bots_text.pixel_size = 0.0008 * minf(1.0, 6.0 / maxi(bots_text.text.length(), 1))


func _key(k: String) -> void:
	if editing == "bots":
		match k:
			"BACK":
				bots_typed = "" if fresh else bots_typed.left(-1)
				fresh = false
			"OK":
				editing = ""
			_:
				if k.is_valid_int() and k != "-":
					bots_typed = (k if fresh else bots_typed + k).left(12)
					if bots_typed.length() > 1:
						bots_typed = str(int(bots_typed))
					fresh = false
		_refresh_admin()
		return
	if editing == "":
		_status("Poke a Y, X or Z box first")
		return
	match k:
		"BACK":
			typed = "" if fresh else typed.left(-1)
			fresh = false
		"OK":
			_commit()
		_:
			if fresh:
				typed = ""
				fresh = false
			if k == "-" and typed != "":
				typed = typed.substr(1) if typed.begins_with("-") else "-" + typed
			elif k == "." and typed.contains("."):
				pass
			elif typed.length() < 9:
				typed += k
	_refresh_objects()


## OK: the number goes in (Undo takes it back).
func _commit() -> void:
	if not typed.is_valid_float():
		_status("\"%s\" isn't a number" % typed)
		return
	if not _can_edit():
		editing = ""
		return
	var i: int = objects.selected
	var st: Dictionary = objects.state(i).duplicate()
	var a := _axis(editing[1])
	var v := float(typed)
	if editing[0] == "p":
		var p: Vector3 = st["p"]
		p[a] = v
		st["p"] = p
		objects.change(i, st, "Moved")
		_status("Moved %s: %s %s" % [objects.names[i], editing[1].to_upper(), String.num(v, 2)])
	elif editing[0] == "r":
		# (build 76) turned, in degrees (-180 to 180)
		var r: Vector3 = st["r"]
		r[a] = DevObjects.wrap_deg(v)
		st["r"] = r
		objects.change(i, st, "Turned")
		_status("Turned %s: %s %s degrees" % [objects.names[i], editing[1].to_upper(), String.num(snappedf(r[a], 0.1), 1)])
	else:
		var s: Vector3 = st["s"]
		var most := objects.my_scale_max()
		s[a] = clampf(v, DevObjects.SCALE_MIN, most)
		st["s"] = s
		objects.change(i, st, "Resized")
		_status("Resized %s: %s %s%s" % [objects.names[i], editing[1].to_upper(), String.num(s[a], 2),
			(" (%s is the most for you)" % (str(int(most)) if is_equal_approx(most, roundf(most)) else String.num(most, 1))) if v > most else ""])
	editing = ""


## A computer: the keys type in the box too.
func _unhandled_key_input(event: InputEvent) -> void:
	if not typing():
		return
	var ke := event as InputEventKey
	if ke == null or not ke.pressed or ke.echo:
		return
	var k := ke.keycode
	if k >= KEY_0 and k <= KEY_9:
		_key(str(k - KEY_0))
	elif k >= KEY_KP_0 and k <= KEY_KP_9:
		_key(str(k - KEY_KP_0))
	elif k == KEY_PERIOD or k == KEY_KP_PERIOD:
		_key(".")
	elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
		_key("-")
	elif k == KEY_BACKSPACE:
		_key("BACK")
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		_key("OK")
	elif k == KEY_ESCAPE:
		editing = ""
		_refresh_objects()
		_refresh_admin()
	else:
		return
	get_viewport().set_input_as_handled()


func _status(t: String) -> void:
	if status_label:
		status_label.text = t
	status_until = clock + 4.0


# ============================================================ showing it

func _show_page() -> void:
	# (not the DEVELOPER any more: not on Objects)
	if page == 1 and not can_objects():
		page = 0
	# (build 116) Admin: there for the developer, and nobody else
	admin_was = can_admin()
	if page == ADMIN and not admin_was:
		page = 0
	for i in range(tab_labels.size()):
		var y: float = (TAB_Y5 if admin_was else TAB_Y)[i]
		(tab_labels[i] as Node3D).position.y = y
		(tab_marks[i] as Node3D).position.y = y
		by_id["tab%d" % i]["y"] = y
	(tab_labels[ADMIN] as Node3D).visible = admin_was
	for i in range(pages.size()):
		(pages[i] as Node3D).visible = i == page
	for i in range(tab_labels.size()):
		var lab: Label3D = tab_labels[i]
		var locked := i == 1 and not can_objects()
		lab.modulate = TEXT if i == page else (FAINT if locked else DIM)
		(tab_marks[i] as Node3D).visible = i == page
	lock_note.visible = not can_objects()
	page_title.text = ["Mods", "Objects", "Ingame information", "Bans", "Admin"][page]
	page_sub.text = ["Things to do while you play", "Pick, move, size and change the map's objects",
		"About this game, right now", "Banned players: UNBAN lets them play again", "Bots, for everyone in the room"][page]


func _refresh_all() -> void:
	if panel == null:
		return
	for m in MODS:
		_pill(m[0], is_on(m[0]))
	_pill("pointer", pointer)
	role_label.text = roles.role_name()
	role_label.modulate = roles.role_color()
	who_label.text = Net.clean_name(player.pname)
	_refresh_objects()
	_refresh_info()
	_refresh_bans()
	_refresh_admin()


func is_on(id: String) -> bool:
	match id:
		"fly":
			return fly
		"platforms":
			return platforms
		"ghost":
			return main.vents != null and main.vents.ghost_on
		"arms":
			return arms
		"teleport":
			return teleport
		"pointer":
			return pointer
	return false


func _pill(id: String, on: bool, off_word := "OFF", grey := false) -> void:
	if not by_id.has(id):
		return
	var c: Dictionary = by_id[id]
	(c["fill"].material_override as StandardMaterial3D).albedo_color = FAINT if grey else (ON if on else OFF)
	(c["border"].material_override as StandardMaterial3D).albedo_color = (FAINT if grey else (ON if on else OFF)).lightened(0.35)
	(c["label"] as Label3D).text = "--" if grey else ("ON" if on else off_word)


func _refresh_objects() -> void:
	if obj_name == null:
		return
	var i: int = objects.selected
	var has := i >= 0
	if has:
		var st: Dictionary = objects.state(i)
		obj_name.text = objects.names[i] + ("  (deleted)" if st["d"] else "")
		_pill("physics", st["f"])
		_pill("collisions", st["c"])
		_pill("turns", st["ro"])
		obj_card.text = "Kind: %s\nNumber: %d of %d\nPoints: %d\nColliders: %d%s\nChanged: %s" % [
			DevObjects.NAMES.get(objects.kind(i), objects.kind(i)), i + 1, objects.objs.size(), objects.points(i),
			objects.colliders(i), "" if objects.has_cols(i) else " (a box if on)", "yes" if objects.changed(i) else "no"]
	else:
		obj_name.text = "No object selected"
		_pill("physics", false, "OFF", true)
		_pill("collisions", false, "OFF", true)
		_pill("turns", false, "OFF", true)
		obj_card.text = "Turn on PointToObject,\npoint the blue line at\nsomething, and pull the\nright trigger to pick it."
	for id in box_values:
		var lab: Label3D = box_values[id]
		var c: Dictionary = by_id[id]
		var active: bool = id == editing
		if active:
			lab.text = typed + ("|" if int(clock * 2.0) % 2 == 0 else " ")
		else:
			lab.text = _value_text(id) if has else "-"
		(c["border"].material_override as StandardMaterial3D).albedo_color = EDGE if active else (FAINT if has else LINE)
	keypad.visible = editing != ""
	card.visible = editing == ""


func _refresh_info() -> void:
	if info_values.is_empty():
		return
	var net = main.net
	var in_room: bool = net.in_room()
	var room := ""
	var avail := ""
	if in_room:
		room = (str(net.my_id) if net.mode == Net.HOSTING else str(net.host_id)).to_upper()
		avail = ("Private (code %s)" % net.code) if net.private_room and net.code != "" else ("Private" if net.private_room else "Public")
		if net.watching:
			avail += ", watching"
	else:
		room = "Not in a server"
		avail = "Offline"
	var who := []
	if in_room:
		var slots: Array = net.players.keys()
		slots.sort()
		for s in slots:
			who.append(str(net.players[s].get("name", "?")))
	else:
		who.append(Net.clean_name(player.pname) + " (just you)")
	var gid: String = main.identity.id if main.identity.id != "" else "(getting it...)"
	(info_values[0] as Label3D).text = room
	(info_values[1] as Label3D).text = avail
	(info_values[2] as Label3D).text = gid
	(info_values[3] as Label3D).text = ", ".join(who)


## The parts that change on their own (a few times a second).
func _refresh_live(now: float) -> void:
	if now >= info_at:
		info_at = now + 0.5
		fps_label.text = "FPS %d" % roundi(Engine.get_frames_per_second())
		# (a role given or taken while it's open)
		if lock_note.visible == can_objects() or admin_was != can_admin():
			_show_page()
			_refresh_all()
		if page == 2:
			_refresh_info()
		if page == 1:
			_refresh_objects()
		if page == 3:
			_refresh_bans()
		if page == ADMIN:
			_refresh_admin()
		_pill("ghost", is_on("ghost"))
	elif page == 1 and editing != "":
		_refresh_objects()
	if status_until > 0.0 and now >= status_until:
		status_until = 0.0
		status_label.text = _hint()


func _hint() -> String:
	if page == 1:
		return "Pull the right trigger on an object to pick it" if pointer_on() else "Turn on PointToObject to pick objects"
	return ""


# ============================================================== building

func _mat(c: Color, prio: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = prio
	return m


func _rect(parent: Node3D, size: Vector2, x: float, y: float, c: Color, prio: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = _mat(c, prio)
	mi.position = Vector3(x, y, 0.0)
	mi.layers = Mirror.EYES_ONLY | Horror.VISION
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _text(parent: Node3D, t: String, px: float, x: float, y: float, c: Color, font := "semibold",
		align := HORIZONTAL_ALIGNMENT_CENTER) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts.get(font, main.fonts["bold"])
	l.font_size = 64
	l.pixel_size = px
	l.text = t
	l.modulate = c
	l.outline_size = 0
	l.horizontal_alignment = align
	l.position = Vector3(x, y, 0.001)
	l.no_depth_test = true
	l.render_priority = P_TEXT
	l.double_sided = false
	l.layers = Mirror.EYES_ONLY | Horror.VISION
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)
	return l


func _control(id: String, pg: int, x: float, y: float, w: float, h: float, kind: String, holder: Node3D = null) -> Dictionary:
	var c := {"id": id, "page": pg, "x": x, "y": y, "w": w, "h": h, "kind": kind, "inside": [false, false], "cool": 0.0}
	if holder != null:
		c["holder"] = holder
	controls.append(c)
	by_id[id] = c
	return c


## An ON/OFF switch.
func _toggle(parent: Node3D, pg: int, id: String, x: float, y: float) -> void:
	var c := _control(id, pg, x, y, PILL_W, PILL_H, "toggle")
	c["border"] = _rect(parent, Vector2(PILL_W + 0.006, PILL_H + 0.006), x, y, OFF.lightened(0.35), P_BOX)
	c["fill"] = _rect(parent, Vector2(PILL_W, PILL_H), x, y, OFF, P_FILL)
	c["label"] = _text(parent, "OFF", 0.00036, x, y, TEXT, "bold")


## A button: white edge, dark inside, white words.
func _button(parent: Node3D, pg: int, id: String, t: String, x: float, y: float, w: float, h: float,
		edge := EDGE, px := 0.00038, holder: Node3D = null) -> Dictionary:
	var c := _control(id, pg, x, y, w, h, "button", holder)
	c["border"] = _rect(parent, Vector2(w + 0.005, h + 0.005), x, y, edge, P_BOX)
	c["fill"] = _rect(parent, Vector2(w, h), x, y, FILL, P_FILL)
	c["label"] = _text(parent, t, px, x, y, TEXT, "semibold")
	return c


func _build() -> void:
	if panel:
		return
	panel = Node3D.new()
	panel.name = "DeveloperMenu"
	panel.top_level = true
	panel.visible = false
	add_child(panel)
	# the frame: a white edge, black inside, a fine inner line
	_rect(panel, Vector2(W + 0.008, H + 0.008), 0, 0, EDGE, P_BACK - 2)
	_rect(panel, Vector2(W, H), 0, 0, BG, P_BACK - 1)
	_frame(panel, W - 0.024, H - 0.024, Color("#1c1c1c"))
	# the top: its name, your role, the version
	_text(panel, "Developer menu", 0.00062, 0, 0.245, TEXT, "bold")
	_text(panel, "SHROOM SCRAMBLE", 0.0003, -W * 0.5 + 0.025, 0.247, DIM, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	role_label = _text(panel, "", 0.0003, W * 0.5 - 0.025, 0.247, Roles.DEV_COLOR, "bold", HORIZONTAL_ALIGNMENT_RIGHT)
	_rect(panel, Vector2(W - 0.04, 0.0025), 0, 0.212, EDGE, P_LINE)
	# down the left: the tabs (just their words), then who you are
	for i in range(TABS.size()):
		var y: float = TAB_Y[i]
		var lab := _text(panel, TABS[i], 0.00046, TAB_X, y, DIM, "bold", HORIZONTAL_ALIGNMENT_LEFT)
		tab_labels.append(lab)
		var tall: bool = TABS[i].contains("\n")
		tab_marks.append(_rect(panel, Vector2(0.005, 0.06 if tall else 0.034), TAB_X - 0.014, y, TEXT, P_LINE))
		_control("tab%d" % i, -1, (TAB_X + COL_X) * 0.5 - 0.005, y, COL_X - TAB_X + 0.01, 0.075 if tall else 0.05, "tab")
	lock_note = _text(panel, "developers only", 0.00026, TAB_X, TAB_Y[1] - 0.027, FAINT, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_rect(panel, Vector2(COL_X - TAB_X + 0.01, 0.0015), (TAB_X + COL_X) * 0.5 - 0.01, -0.12, LINE, P_LINE)
	_text(panel, "Signed in as", 0.00026, TAB_X, -0.145, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	who_label = _text(panel, "", 0.00036, TAB_X, -0.172, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	fps_label = _text(panel, "FPS", 0.00026, TAB_X, -0.205, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_rect(panel, Vector2(0.002, 0.44), COL_X, -0.02, LINE, P_LINE)
	# each page's name, and a line under it
	page_title = _text(panel, "", 0.00048, PAGE_X, 0.178, TEXT, "bold", HORIZONTAL_ALIGNMENT_LEFT)
	page_sub = _text(panel, "", 0.00028, PAGE_X + 0.002, 0.148, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_rect(panel, Vector2(RIGHT_X - PAGE_X + 0.01, 0.0015), (PAGE_X + RIGHT_X) * 0.5, 0.127, LINE, P_LINE)
	# the bottom
	_rect(panel, Vector2(W - 0.04, 0.0015), 0, -0.245, LINE, P_LINE)
	_text(panel, "Click to use" if _desktop() else "Poke with either hand", 0.00027, -W * 0.5 + 0.025, -0.265, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_text(panel, "B closes this menu", 0.00027, W * 0.5 - 0.025, -0.265, DIM, "regular", HORIZONTAL_ALIGNMENT_RIGHT)
	status_label = _text(panel, "", 0.0003, 0.13, -0.265, TEXT, "semibold")
	for i in range(TABS.size()):
		var pg := Node3D.new()
		pg.name = ["Mods", "Objects", "Info", "Bans", "Admin"][i]
		panel.add_child(pg)
		pages.append(pg)
	_build_mods(pages[0])
	_build_objects(pages[1])
	_build_info(pages[2])
	_build_bans(pages[3])
	_build_admin(pages[ADMIN])


## A fine line all around (the "detailed" look).
func _frame(parent: Node3D, w: float, h: float, c: Color) -> void:
	_rect(parent, Vector2(w, 0.0015), 0, h * 0.5, c, P_LINE)
	_rect(parent, Vector2(w, 0.0015), 0, -h * 0.5, c, P_LINE)
	_rect(parent, Vector2(0.0015, h), -w * 0.5, 0, c, P_LINE)
	_rect(parent, Vector2(0.0015, h), w * 0.5, 0, c, P_LINE)
	# little corner marks
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			_rect(parent, Vector2(0.022, 0.003), sx * (w * 0.5 - 0.011), sy * h * 0.5, EDGE, P_BOX)
			_rect(parent, Vector2(0.003, 0.022), sx * w * 0.5, sy * (h * 0.5 - 0.011), EDGE, P_BOX)


func _build_mods(pg: Node3D) -> void:
	for k in range(MODS.size()):
		var y: float = MOD_Y[k]
		_text(pg, MODS[k][1], 0.00042, PAGE_X, y, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
		_text(pg, MODS[k][2], 0.0003, -0.02, y, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
		_toggle(pg, 0, MODS[k][0], PILL_X, y)
		if k < MODS.size() - 1:
			_rect(pg, Vector2(RIGHT_X - PAGE_X, 0.0012), (PAGE_X + RIGHT_X) * 0.5, y - 0.025, Color("#1e1e1e"), P_LINE)
	var bw := RIGHT_X - PAGE_X
	var bx := (PAGE_X + RIGHT_X) * 0.5
	var b1 := _button(pg, 0, "error", "", bx, -0.165, bw, 0.038)
	var b2 := _button(pg, 0, "dream", "", bx, -0.212, bw, 0.038)
	for pair in [[b1, "Teleport to ERROR world", "the real ending"],
			[b2, "Teleport to DREAM ERROR WORLD", "no curse"]]:
		var c: Dictionary = pair[0]
		(c["label"] as Label3D).text = ""
		_text(pg, pair[1], 0.00038, PAGE_X + 0.012, c["y"], TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
		_text(pg, pair[2], 0.00026, RIGHT_X - 0.012, c["y"], DIM, "regular", HORIZONTAL_ALIGNMENT_RIGHT)


## (build 116) One box for a number, one green button, and GPU on or off. (The
## keys are only there while you type.)
func _build_admin(pg: Node3D) -> void:
	_text(pg, "Bots to add", 0.00042, PAGE_X, 0.085, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	var c := _control("bots", ADMIN, -0.07, 0.022, 0.19, 0.07, "box")
	c["border"] = _rect(pg, Vector2(0.196, 0.076), c["x"], c["y"], EDGE, P_BOX)
	c["fill"] = _rect(pg, Vector2(0.19, 0.07), c["x"], c["y"], Color("#0b0b0b"), P_FILL)
	bots_text = _text(pg, "0", 0.0008, c["x"], c["y"], TEXT, "bold")
	var b := _button(pg, ADMIN, "a_add", "ADD BOTS", -0.07, -0.07, 0.19, 0.06, ON.lightened(0.35), 0.0005)
	(b["fill"].material_override as StandardMaterial3D).albedo_color = ON
	bots_note = _text(pg, "", 0.0003, PAGE_X, -0.12, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_rect(pg, Vector2(0.19, 0.0012), -0.07, -0.145, Color("#1e1e1e"), P_LINE)
	_text(pg, "GPU", 0.00042, PAGE_X, -0.172, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	_toggle(pg, ADMIN, "gpu", -0.014, -0.172)
	_text(pg, "no move points, and much lighter", 0.00027, PAGE_X, -0.207, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	admin_keys = Node3D.new()
	admin_keys.name = "AdminKeys"
	pg.add_child(admin_keys)
	var rows := [["7", "8", "9"], ["4", "5", "6"], ["1", "2", "3"], ["BACK", "0", "OK"]]
	for r in range(rows.size()):
		for k in range(3):
			var t: String = rows[r][k]
			_button(admin_keys, ADMIN, "a_k" + t, t, 0.15 + k * 0.094, 0.06 - r * 0.068, 0.084, 0.058, ON if t == "OK" else EDGE, 0.00042, admin_keys)
	admin_keys.visible = false


func _build_objects(pg: Node3D) -> void:
	# PointToObject
	_text(pg, "PointToObject", 0.00042, PAGE_X, 0.09, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	_text(pg, "a blue line, right hand", 0.0003, 0.03, 0.09, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_toggle(pg, 1, "pointer", PILL_X, 0.09)
	_rect(pg, Vector2(RIGHT_X - PAGE_X, 0.0012), (PAGE_X + RIGHT_X) * 0.5, 0.065, Color("#1e1e1e"), P_LINE)
	# what's picked
	_text(pg, "Object", 0.0003, PAGE_X, 0.045, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	obj_name = _text(pg, "No object selected", 0.00042, -0.095, 0.045, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	# Position, Scale and (build 76) Rotation: Y X Z
	for row in [["p", "Position", ROW_POS], ["s", "Scale", ROW_SCALE], ["r", "Rotation", ROW_ROT]]:
		var y: float = row[2]
		_text(pg, row[1], 0.00036, PAGE_X, y, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
		for k in range(3):
			var id: String = row[0] + AXES[k]
			var x: float = BOX_X[k]
			var c := _control(id, 1, x, y, BOX_W, BOX_H, "box")
			c["border"] = _rect(pg, Vector2(BOX_W + 0.005, BOX_H + 0.005), x, y, LINE, P_BOX)
			c["fill"] = _rect(pg, Vector2(BOX_W, BOX_H), x, y, Color("#0b0b0b"), P_FILL)
			_text(pg, AXES[k].to_upper(), 0.00026, x - BOX_W * 0.5 + 0.008, y, DIM, "bold", HORIZONTAL_ALIGNMENT_LEFT)
			box_values[id] = _text(pg, "-", 0.00032, x + BOX_W * 0.5 - 0.006, y, TEXT, "semibold", HORIZONTAL_ALIGNMENT_RIGHT)
	# Physics and Collisions, (build 76) Rotation (physics turns it, or not),
	# then Delete, Undo, Redo
	_text(pg, "Physics", 0.00038, PAGE_X, ROW_SW, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	_toggle(pg, 1, "physics", -0.04, ROW_SW)
	_text(pg, "Collisions", 0.00036, 0.008, ROW_SW, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	_toggle(pg, 1, "collisions", 0.163, ROW_SW)
	_text(pg, "Rotation", 0.00034, PAGE_X, ROW_SW2, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	_toggle(pg, 1, "turns", -0.03, ROW_SW2)
	_text(pg, "physics turns it", 0.0003, 0.018, ROW_SW2, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	_button(pg, 1, "delete", "Delete", -0.115, ROW_BTN, 0.095, 0.036, OFF)
	_button(pg, 1, "undo", "Undo", -0.008, ROW_BTN, 0.095, 0.036)
	_button(pg, 1, "redo", "Redo", 0.099, ROW_BTN, 0.095, 0.036)
	# the right side: the keys while you type in a box, the object's card otherwise
	keypad = Node3D.new()
	keypad.name = "Keys"
	pg.add_child(keypad)
	var left: float = KEY_X[0] - 0.033
	var right: float = KEY_X[2] + 0.033
	var half := (right - left - 0.007) * 0.5
	for r in range(KEYS.size()):
		var row: Array = KEYS[r]
		for k in range(row.size()):
			var w := 0.066
			var x: float = KEY_X[k]
			if row.size() == 2:
				# (BACK and OK: two wide keys)
				w = half
				x = left + half * 0.5 if k == 0 else right - half * 0.5
			_button(keypad, 1, "k_" + str(row[k]), str(row[k]), x, KEY_Y[r], w, 0.04, ON if row[k] == "OK" else EDGE, 0.00036, keypad)
	keypad.visible = false
	# the object's card (where the keys go while you type)
	card = Node3D.new()
	card.name = "Card"
	card.position = Vector3((left + right) * 0.5, -0.068, 0)
	pg.add_child(card)
	_rect(card, Vector2(right - left, 0.215), 0, 0, Color("#0d0d0d"), P_CARD)
	_frame(card, right - left, 0.215, Color("#2a2a2a"))
	obj_card = _text(card, "", 0.00027, -(right - left) * 0.5 + 0.012, 0, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	obj_card.line_spacing = 4.0


func _build_info(pg: Node3D) -> void:
	var rows := ["Multiplayer server ID:", "Availability state:", "InGameID:", "Players:"]
	var ys := [0.09, 0.04, -0.01, -0.06]
	for k in range(rows.size()):
		_text(pg, rows[k], 0.00036, PAGE_X, ys[k], DIM, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
		var v := _text(pg, "", 0.00036, 0.125, ys[k], TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
		info_values.append(v)
		if k < rows.size() - 1:
			_rect(pg, Vector2(RIGHT_X - PAGE_X, 0.0012), (PAGE_X + RIGHT_X) * 0.5, ys[k] - 0.025, Color("#1e1e1e"), P_LINE)
	# (the players: as many lines as it takes)
	var pl: Label3D = info_values[3]
	pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pl.width = (RIGHT_X - 0.125) / 0.00036
	pl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	pl.position.y = ys[3] + 0.012
	_text(pg, "Updates by itself while this page is open", 0.00026, PAGE_X, -0.215, FAINT, "regular", HORIZONTAL_ALIGNMENT_LEFT)


## (build 77) Bans: each banned player's name, the time they have left, and
## UNBAN (a few a page).
func _build_bans(pg: Node3D) -> void:
	_text(pg, "Player", 0.0003, PAGE_X, 0.11, DIM, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	_text(pg, "Time left  ·  why", 0.0003, 0.06, 0.11, DIM, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
	for k in range(BAN_ROWS):
		var y: float = BAN_Y[k]
		var row := Node3D.new()
		row.name = "BanRow%d" % k
		pg.add_child(row)
		var nm := _text(row, "", 0.0004, PAGE_X, y, TEXT, "semibold", HORIZONTAL_ALIGNMENT_LEFT)
		var left := _text(row, "", 0.00032, 0.06, y, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
		_button(row, 3, "unban%d" % k, "UNBAN", 0.355, y, 0.12, 0.036, ON, 0.00036, row)
		if k < BAN_ROWS - 1:
			_rect(row, Vector2(RIGHT_X - PAGE_X, 0.0012), (PAGE_X + RIGHT_X) * 0.5, y - 0.0225, Color("#1e1e1e"), P_LINE)
		row.visible = false
		ban_rows.append({"node": row, "name": nm, "left": left})
	ban_empty = _text(pg, "Nobody is banned right now", 0.00036, PAGE_X, 0.03, DIM, "regular", HORIZONTAL_ALIGNMENT_LEFT)
	var nav := Node3D.new()
	nav.name = "BanPages"
	pg.add_child(nav)
	_button(nav, 3, "bans_prev", "<", -0.13, -0.165, 0.05, 0.034, EDGE, 0.00036, nav)
	_button(nav, 3, "bans_next", ">", 0.04, -0.165, 0.05, 0.034, EDGE, 0.00036, nav)
	ban_page_label = _text(nav, "", 0.0003, -0.045, -0.165, DIM, "regular")
	nav.visible = false
	_text(pg, "Their game gets UNBAN as soon as it's on", 0.00026, PAGE_X, -0.215, FAINT, "regular", HORIZONTAL_ALIGNMENT_LEFT)


func _refresh_bans() -> void:
	if ban_rows.is_empty() or main.net == null:
		return
	var list: Array = main.net.banned_now()
	var pages := maxi(1, ceili(list.size() / float(BAN_ROWS)))
	ban_page = clampi(ban_page, 0, pages - 1)
	ban_ids.clear()
	for k in range(BAN_ROWS):
		var i := ban_page * BAN_ROWS + k
		var r: Dictionary = ban_rows[k]
		var on := i < list.size()
		(r["node"] as Node3D).visible = on
		if on:
			var e: Array = list[i]
			ban_ids.append(str(e[0]))
			(r["name"] as Label3D).text = str(e[1]["n"])
			var t: float = main.identity.net_now()
			if t <= 0.0:
				t = Time.get_unix_time_from_system()
			# (build 81) the time left, and why (short)
			var why := str(e[1].get("why", ""))
			var short := why.get_slice(" (", 0) if why != "" else ""
			(r["left"] as Label3D).text = Roles.fmt_left(maxf(0.0, float(e[1]["u"]) - t)) + ("  ·  " + short if short != "" else "")
		else:
			ban_ids.append("")
	ban_empty.visible = list.is_empty()
	var nav: Node3D = ban_page_label.get_parent()
	nav.visible = pages > 1
	ban_page_label.text = "%d / %d" % [ban_page + 1, pages]


## UNBAN on a row: their game gets it (through the message boards).
func _unban_row(k: int) -> void:
	if k < 0 or k >= ban_ids.size() or str(ban_ids[k]) == "":
		return
	var id: String = ban_ids[k]
	var who: String = str(main.net.banned_list.get(id, {}).get("n", "them"))
	if not roles.can_unban():
		_status("Only the owner and the developers can UNBAN")
		return
	if main.net.unban_player(id):
		_status("Unbanned %s: their game gets it as soon as it's on" % who)
	else:
		_status("Can't reach the internet right now: try again")
	_refresh_bans()
