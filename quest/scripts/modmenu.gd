class_name ModMenu
extends Node3D
## ModeratorMenu, only in the mod build (ModShroomScramble.apk): tap X on the
## left controller to open a panel on your left hand, and poke its toggles
## with your right hand.
##  Fly       hold a trigger to fly the way that hand points
##  platforms hold grip (or A on the right, hold X on the left) to put a
##            platform under that hand to push off, even in mid-air

const PANEL := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)), Vector3(-0.12, 0.0, 0.02))
const BTN_D := 0.03
## hold X at least this long and it makes a platform instead of toggling the menu
const X_HOLD := 0.3
const PLAT_HALF := Vector3(0.17, 0.02, 0.17)
const FAR := Vector3(0.0, -1000.0, 0.0)

var player: VRPlayer
var phys: Phys
var sfx: Sfx
var ui: GameUI
var open := false
var fly := false
var platforms := false
var panel: Node3D
var buttons: Array = []
var plat_col := [-1, -1]
var plat_on := [false, false]
var plat_mesh: Array[MeshInstance3D] = []
var x_was := false
var x_down_at := 0.0
var x_platform := false
## for the self-test: read controls from here instead of the controllers
var fake := {}


func setup(p_player: VRPlayer, p_phys: Phys, p_sfx: Sfx, p_ui: GameUI, fonts: Dictionary) -> void:
	player = p_player
	phys = p_phys
	sfx = p_sfx
	ui = p_ui
	panel = Node3D.new()
	panel.transform = PANEL
	panel.visible = false
	player.hands[0].node.add_child(panel)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.25, 0.2, 0.012)
	back.mesh = bm
	back.material_override = _on_top(Level.unshaded(Color("#1d1233")), 94)
	back.position = Vector3(0, 0, -0.008)
	back.layers = Mirror.EYES_ONLY
	panel.add_child(back)
	var title := Label3D.new()
	title.text = "ModeratorMenu"
	title.font = fonts["bold"]
	title.font_size = 64
	title.pixel_size = 0.00042
	title.modulate = Color("#ffd166")
	title.position = Vector3(0, 0.072, 0.002)
	title.layers = Mirror.EYES_ONLY
	title.no_depth_test = true
	title.render_priority = 97
	panel.add_child(title)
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


func _refresh() -> void:
	for b in buttons:
		var on: bool = fly if b["id"] == "fly" else platforms
		b["label"].text = ("Fly:" if b["id"] == "fly" else "platforms:") + ("ON" if on else "OFF")
		var c := Color("#6dff7a") if on else Color("#ff6b6b")
		b["mat"].albedo_color = c
		b["mat"].emission = c * 0.35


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


func update(dt: float, now: float) -> void:
	# X: a tap opens/closes the menu; holding it is the left platform button
	var x := _pressed(0, &"ax_button")
	if x and not x_was:
		x_down_at = now
		x_platform = false
	if x and now - x_down_at >= X_HOLD:
		x_platform = true
	if not x and x_was and not x_platform:
		open = not open
		panel.visible = open
		sfx.click(player.head)
		player.haptic(player.hands[0], 0.4, 0.03)
	x_was = x
	ui.hide_watch = open
	if open:
		_poke(now)
	# platforms
	for side in range(2):
		var want := false
		if platforms and not player.room_mode:
			want = _amount(side, &"grip") > 0.6
			if side == 1:
				want = want or _pressed(1, &"ax_button")
			else:
				want = want or (x and x_platform)
		if want and not plat_on[side]:
			_place_platform(side)
		elif not want and plat_on[side]:
			_drop_platform(side)
	# fly: each held trigger pushes you the way that hand points
	var dir := Vector3.ZERO
	if fly and not player.room_mode:
		for side in range(2):
			if _amount(side, &"trigger") > 0.5:
				dir += _aim(side)
	player.fly_dir = dir


func _poke(now: float) -> void:
	var lp: Vector3 = panel.global_transform.affine_inverse() * player.hands[1].pos
	for b in buttons:
		var inside: bool = absf(lp.x) < b["w"] / 2.0 + 0.01 and absf(lp.y - b["y"]) < b["h"] / 2.0 + 0.01 \
			and lp.z < BTN_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.06
		if inside and not b["inside"] and now > b["cool"]:
			b["cool"] = now + 0.3
			if b["id"] == "fly":
				fly = not fly
			else:
				platforms = not platforms
			_refresh()
			sfx.click(b["mesh"].global_position)
			player.haptic(player.hands[1], 0.5, 0.04)
		b["inside"] = inside


func _place_platform(side: int) -> void:
	var h = player.hands[side]
	var f := player.head_basis * Vector3(0, 0, -1)
	var basis := Basis(Vector3.UP, atan2(-f.x, -f.z))
	var center: Vector3 = h.pos - Vector3(0, VRPlayer.HAND_R + PLAT_HALF.y + 0.01, 0)
	phys.set_box(plat_col[side], center, PLAT_HALF, basis)
	plat_mesh[side].global_transform = Transform3D(basis, center)
	plat_mesh[side].visible = true
	plat_on[side] = true


func _drop_platform(side: int) -> void:
	phys.set_box(plat_col[side], FAR, PLAT_HALF, Basis.IDENTITY)
	plat_mesh[side].visible = false
	plat_on[side] = false
	for h in player.hands:
		if h.contact and h.col == plat_col[side]:
			h.contact = false
