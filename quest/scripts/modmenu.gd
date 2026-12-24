class_name ModMenu
extends Node3D
## The Modmenu, for the owner, OWNERs, CO-OWNERs and MODERATORs (nobody else
## gets it), once they've equipped it: MODS -> MODMENU on the MOD BOARD in
## the mod vents (poke it again there to take it off). Then tap X on the left
## controller (the X key on a computer) to open a panel on your left hand,
## and tap X again to close it. Poke its toggles with your right hand (click
## them on a computer). X with A or B is still the console / the role giver.
##  PLATFORMS hold a grip: a platform under that hand to push off, even in
##            mid-air (on a computer: hold the right mouse button, one under you)
##  FLY       hold a trigger to fly the way that hand points (on a computer:
##            no falling, WASD the way you look, Space up, C down)
##  GHOSTFUZZ then A (G on a computer) hides you from everyone, and back
##  NOCLIP    through everything and no falling: hold a trigger to glide the
##            way that hand points (on a computer, like FLY)
## The mod build (ModShroomScramble.apk) has the older ModeratorMenu instead,
## for everyone: just Fly and platforms, and holding X is the left platform.

const PANEL := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)), Vector3(-0.12, 0.0, 0.02))
const BTN_D := 0.03
## (mod build) hold X at least this long and it makes a platform instead of toggling the menu
const X_HOLD := 0.3
const PLAT_HALF := Vector3(0.17, 0.02, 0.17)
const FAR := Vector3(0.0, -1000.0, 0.0)
## the Modmenu's toggles, top to bottom
const TOGGLES := ["platforms", "fly", "ghost", "noclip"]
const NAMES := {"platforms": "PLATFORMS", "fly": "FLY", "ghost": "GHOSTFUZZ", "noclip": "NOCLIP"}

var player: VRPlayer
var phys: Phys
var sfx: Sfx
var ui: GameUI
## the game (the Modmenu); null in the mod build
var main
## the Modmenu (four toggles, mods only) or the mod build's ModeratorMenu
var full := false
var open := false
var fly := false
var platforms := false
var noclip := false
var panel: Node3D
var buttons: Array = []
var plat_col := [-1, -1]
var plat_on := [false, false]
var plat_mesh: Array[MeshInstance3D] = []
var x_was := false
var x_down_at := 0.0
var x_platform := false
## X went down together with A or B (a menu combo, not the Modmenu)
var x_combo := false
## the other panels on the left hand (opening this closes them)
var others: Array = []
var presses := 0
## for the self-test (and the computer's keys): read controls from here instead of the controllers
var fake := {}


func setup(p_player: VRPlayer, p_phys: Phys, p_sfx: Sfx, p_ui: GameUI, fonts: Dictionary, p_main = null) -> void:
	player = p_player
	phys = p_phys
	sfx = p_sfx
	ui = p_ui
	main = p_main
	full = p_main != null
	panel = Node3D.new()
	panel.transform = PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.25, 0.34 if full else 0.2, 0.012)
	back.mesh = bm
	back.material_override = _on_top(Level.unshaded(Color("#1d1233")), 94)
	back.position = Vector3(0, -0.05 if full else 0.0, -0.008)
	back.layers = Mirror.EYES_ONLY
	panel.add_child(back)
	var title := Label3D.new()
	title.text = "MODMENU" if full else "ModeratorMenu"
	title.font = fonts["bold"]
	title.font_size = 64
	title.pixel_size = 0.00042
	title.modulate = Color("#ffd166")
	title.position = Vector3(0, 0.09 if full else 0.072, 0.002)
	title.layers = Mirror.EYES_ONLY
	title.no_depth_test = true
	title.render_priority = 97
	panel.add_child(title)
	if full:
		for i in range(TOGGLES.size()):
			_button(TOGGLES[i], 0.035 - i * 0.064, fonts)
	else:
		_button("fly", 0.012, fonts)
		_button("platforms", -0.058, fonts)
	_refresh()
	for side in range(2):
		plat_col[side] = phys.add_box(FAR, PLAT_HALF, Basis.IDENTITY, "stone")
		var m := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = PLAT_HALF * 2.0
		m.mesh = pm
		var mat := Level.lambert(Color("#3a2a66"))
		mat.emission_enabled = true
		mat.emission = Color("#7b5cff") * 0.35
		m.material_override = mat
		m.visible = false
		m.top_level = true
		add_child(m)
		plat_mesh.append(m)


func _button(id: String, y: float, fonts: Dictionary) -> void:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.21, 0.055, BTN_D)
	mesh.mesh = bx
	var mat := _on_top(Level.lambert(Color.WHITE), 95)
	mat.emission_enabled = true
	mesh.material_override = mat
	mesh.position = Vector3(0, y, BTN_D / 2.0)
	mesh.layers = Mirror.EYES_ONLY
	panel.add_child(mesh)
	var label := Label3D.new()
	label.font = fonts["bold"]
	label.font_size = 64
	label.pixel_size = 0.00036
	label.modulate = Color("#1d1233")
	label.position = Vector3(0, 0, BTN_D / 2.0 + 0.002)
	label.layers = Mirror.EYES_ONLY
	label.no_depth_test = true
	label.render_priority = 97
	mesh.add_child(label)
	buttons.append({"id": id, "y": y, "w": 0.21, "h": 0.055, "mesh": mesh, "mat": mat, "label": label,
		"inside": false, "cool": 0.0})


## The menu draws over your own arms (which cross in front of it when you
## raise your wrist), like a HUD: it's only there while you've opened it.
func _on_top(m: StandardMaterial3D, priority: int) -> StandardMaterial3D:
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	return m


## Is this toggle on?
func is_on(id: String) -> bool:
	match id:
		"fly":
			return fly
		"platforms":
			return platforms
		"noclip":
			return noclip
		"ghost":
			return main != null and main.vents != null and main.vents.ghost_on
	return false


func _refresh() -> void:
	for b in buttons:
		var id: String = b["id"]
		var on := is_on(id)
		if full:
			b["label"].text = NAMES[id] + (": ON" if on else ": OFF")
		else:
			b["label"].text = ("Fly:" if id == "fly" else "platforms:") + ("ON" if on else "OFF")
		var c := Color("#6dff7a") if on else Color("#ff6b6b")
		b["mat"].albedo_color = c
		b["mat"].emission = c * 0.35


## Flip a toggle (a poke on the panel).
func toggle(id: String) -> void:
	presses += 1
	match id:
		"fly":
			fly = not fly
		"platforms":
			platforms = not platforms
		"noclip":
			set_noclip(not noclip)
		"ghost":
			if main != null and main.vents != null:
				main.vents.set_ghost_on(not main.vents.ghost_on)
	_refresh()


func set_noclip(on: bool) -> void:
	noclip = on
	player.noclip = on
	if on:
		for h in player.hands:
			h.contact = false


func set_open(v: bool) -> void:
	if v:
		for o in others:
			if o.open:
				o.set_open(false)
	open = v
	panel.visible = v
	ui.hide_watch = v
	if v:
		face_you(panel, player)
		_refresh()
	sfx.click(player.head)
	player.haptic(player.hands[0], 0.4, 0.03)


## May you use it? (The Modmenu: only those allowed in the vents, and only
## once it's equipped there.)
func allowed() -> bool:
	return not full or (main.vents != null and main.vents.mod_ok() and main.vents.modmenu_on)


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
	var tracker := XRServer.get_tracker(VRPlayer.TRACKERS[side]) as XRPositionalTracker
	if tracker:
		var pose := tracker.get_pose(&"aim")
		if pose != null and pose.has_tracking_data:
			return (player.rig_basis * pose.get_adjusted_transform().basis * Vector3(0, 0, -1)).normalized()
	return (player.hands[side].world_basis * Vector3(0, 0, -1)).normalized()


## (build 96) In ShroomCraft that hand is breaking or placing blocks with it.
func _craft(side: int, what: String) -> bool:
	return main != null and main.shroomcraft != null and main.shroomcraft.uses(side, what)


func _desktop() -> bool:
	return main != null and main.mode == "desktop"


## Everything off (someone who isn't allowed, e.g. their role was taken away).
func _all_off() -> void:
	if open:
		set_open(false)
	if fly or platforms or noclip:
		fly = false
		platforms = false
		set_noclip(false)
		_refresh()
	for side in range(2):
		if plat_on[side]:
			_drop_platform(side)
	player.fly_dir = Vector3.ZERO
	player.desk_fly = false
	x_was = false


func update(_dt: float, now: float) -> void:
	if not allowed():
		_all_off()
		return
	# X: a tap opens/closes the menu (not X with A or B: those are other menus);
	# in the mod build, holding it is the left platform button
	var x := _pressed(0, &"ax_button")
	if x and not x_was:
		x_down_at = now
		x_platform = false
		x_combo = false
	if x and (_pressed(1, &"ax_button") or _pressed(1, &"by_button")):
		x_combo = true
	if x and not full and now - x_down_at >= X_HOLD:
		x_platform = true
	if not x and x_was and not x_platform and not x_combo:
		set_open(not open)
	x_was = x
	if not full:
		ui.hide_watch = open
	if open:
		face_you(panel, player)
		_poke(now)
	# platforms
	for side in range(2):
		var want := false
		if platforms and not player.room_mode:
			want = _amount(side, &"grip") > 0.6 and not _craft(side, "grip")
			if not full:
				if side == 1:
					want = want or _pressed(1, &"ax_button")
				else:
					want = want or (x and x_platform)
		if want and not plat_on[side]:
			_place_platform(side)
		elif not want and plat_on[side]:
			_drop_platform(side)
	# fly (and noclip): each held trigger pushes you the way that hand points
	var dir := Vector3.ZERO
	if (fly or noclip) and not player.room_mode:
		for side in range(2):
			if _amount(side, &"trigger") > 0.5 and not _craft(side, "trigger"):
				dir += _aim(side)
	player.fly_dir = dir
	player.desk_fly = fly and not player.room_mode


func _poke(now: float) -> void:
	var lp: Vector3 = panel.global_transform.affine_inverse() * player.hands[1].pos
	for b in buttons:
		var inside: bool = absf(lp.x) < b["w"] / 2.0 + 0.01 and absf(lp.y - b["y"]) < b["h"] / 2.0 + 0.01 \
			and lp.z < BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.06
		if inside and not b["inside"] and now > b["cool"]:
			b["cool"] = now + 0.3
			toggle(b["id"])
			sfx.click(b["mesh"].global_position)
			player.haptic(player.hands[1], 0.5, 0.04)
		b["inside"] = inside


func _place_platform(side: int) -> void:
	var xf := platform_spot(player, side, _desktop(), PLAT_HALF)
	phys.set_box(plat_col[side], xf.origin, PLAT_HALF, xf.basis)
	plat_mesh[side].global_transform = xf
	plat_mesh[side].visible = true
	plat_on[side] = true


## (V2.8.0) A panel on your hand turns to face your eyes, upright for you,
## wherever the hand is turned: its words are never backwards. It stays where
## it is on the hand. (The Modmenu, the console, Budget, Testing.)
static func face_you(panel: Node3D, pl: VRPlayer) -> void:
	var d := panel.global_position - pl.head
	if d.length() < 0.05:
		return
	d = d.normalized()
	var up := pl.head_basis.y
	if absf(d.dot(up)) > 0.97:
		up = -pl.head_basis.z
	panel.global_basis = Basis.looking_at(d, up)


## Where a platform goes: under that hand, turned the way you face (on a
## computer: right under you). The Developer menu's PLATFORMS too.
static func platform_spot(pl: VRPlayer, side: int, desktop: bool, half: Vector3) -> Transform3D:
	var f := pl.head_basis * Vector3(0, 0, -1)
	var basis := Basis(Vector3.UP, atan2(-f.x, -f.z))
	var center: Vector3 = pl.hands[side].pos - Vector3(0, VRPlayer.HAND_R + half.y + 0.01, 0)
	if desktop:
		center = pl.desk_body - Vector3(0, VRPlayer.DESK_R + half.y + 0.01, 0)
	return Transform3D(basis, center)


func _drop_platform(side: int) -> void:
	phys.set_box(plat_col[side], FAR, PLAT_HALF, Basis.IDENTITY)
	plat_mesh[side].visible = false
	plat_on[side] = false
	for h in player.hands:
		if h.contact and h.col == plat_col[side]:
			h.contact = false
