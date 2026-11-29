class_name Wardrobe
extends Node3D
## The dark room. First launch: float in a pitch-black room and punch your
## name on a keyboard, ENTER drops you on the island. Later, the console's
## WARDROBE button brings you back here to change NAME or COLOR, or to spend
## Shrooms on hats in COSMETICS (red EXIT).

const ROOM_POS := Vector3(0, 300, 0)
const MAX_LEN := 12
const KEY := 0.058
const PITCH := 0.068
const KEY_D := 0.03
const ROWS := ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
const INK := Color("#2a1640")
## hat prices in Shrooms (shown cheapest first)
const PRICES := {"horns": 5, "cap": 6, "tuft": 8, "leaf": 12, "bow": 14, "antenna": 16}
const HOLD_TO_BUY := 3.0
const PILL_BLUE := Color("#4dabf7")
const COIN := Color("#ffd43b")
const CARD_H := 0.095
const PILL_W := 0.135
const PILL_H := 0.04
## the Hollow One's badge, as it reads on its card
const BADGE_NAME := "⌋⌉⌟⌞⌢"

var player: VRPlayer
var sfx: Sfx
var ui: GameUI
var fonts: Dictionary
var on_save: Callable
var on_exit: Callable
## saves Shrooms, hats and the badge
var on_shop_save: Callable
## hat cards: id -> {spin, fill, text, coin}
var cards := {}
var hold_id := ""
var hold_t := 0.0
var next_tick := 0.0
## a hat you're trying on without owning it (until you leave the shop)
var trying := ""

var active := false
var first_time := false
var view := ""
var typed := ""
var clock := 0.0
var keys: Array = []
var view_nodes := {}
var panel: Node3D
var title: Label3D
var name_label: Label3D
var hint: Label3D
var saved_rig_pos := Vector3.ZERO
var saved_yaw := 0.0
## a mirror on the far side of the room, so you can see your new color
var mirror: Mirror


func setup(p_player: VRPlayer, p_sfx: Sfx, p_ui: GameUI, p_fonts: Dictionary, p_on_save: Callable) -> void:
	player = p_player
	sfx = p_sfx
	ui = p_ui
	fonts = p_fonts
	on_save = p_on_save
	position = ROOM_POS
	visible = false
	# pitch black all around (hides the sky and islands far below)
	var dark := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 7.0
	sm.height = 14.0
	dark.mesh = sm
	var dm := Level.unshaded(Color.BLACK)
	dm.cull_mode = BaseMaterial3D.CULL_FRONT
	dark.material_override = dm
	add_child(dark)
	title = _label("", 150, Vector3(0, 0.19, -0.85), Color("#ffd166"), fonts["bold"], 0.00045)
	name_label = _label("", 160, Vector3(0, 0.06, -0.8), Color("#fff7ec"), fonts["bold"], 0.0004)
	hint = _label("", 64, Vector3(0, -0.045, -0.78), Color("#cbb8f0"), fonts["semibold"], 0.00042)
	panel = Node3D.new()
	panel.position = Vector3(0, -0.3, -0.5)
	panel.rotation.x = -0.55
	add_child(panel)
	_build_name_view()
	_build_menu_view()
	_build_color_view()
	_build_cosmetics_view()
	mirror = Mirror.new()
	add_child(mirror)
	mirror.position = Vector3(0, -0.05, -1.9)
	mirror.setup(Vector2(1.1, 1.3), Color("#7a4a2c"), true)
	mirror.enabled = false


func _label(text: String, size: int, pos: Vector3, color: Color, font: Font, px: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = size
	l.pixel_size = px
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.double_sided = false # not seen from behind in the mirror
	add_child(l)
	return l


func _view_root(vname: String) -> Node3D:
	var n := Node3D.new()
	n.visible = false
	panel.add_child(n)
	view_nodes[vname] = n
	return n


func _key(root: Node3D, view_name: String, id: String, text: String, x: float, y: float, w: float, h: float, color: Color, text_px := 0.0) -> Dictionary:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(w, h, KEY_D)
	mesh.mesh = bx
	var mat := Level.lambert(color)
	mat.emission_enabled = true
	mat.emission = color * 0.45
	mesh.material_override = mat
	mesh.position = Vector3(x, y, KEY_D / 2.0)
	root.add_child(mesh)
	var label := Label3D.new()
	label.text = text
	label.font = fonts["bold"]
	label.font_size = 64
	label.modulate = INK
	label.position = Vector3(0, 0, KEY_D / 2.0 + 0.002)
	var tw := (fonts["bold"] as Font).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	label.pixel_size = text_px if text_px > 0.0 else minf(h * 0.5 / 64.0, w * 0.8 / maxf(tw, 1.0))
	mesh.add_child(label)
	var k := {"id": id, "view": view_name, "x": x, "y": y, "w": w, "h": h, "mesh": mesh, "mat": mat, "label": label,
		"inside": [false, false], "cool": 0.0, "down_until": 0.0}
	keys.append(k)
	return k


func _build_name_view() -> void:
	var root := _view_root("name")
	var key_col := Color("#e9d9ff")
	var dark_base := MeshInstance3D.new()
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(PITCH * 10 + 0.05, PITCH * 5 + 0.07, 0.02)
	dark_base.mesh = base_mesh
	dark_base.material_override = Level.lambert(Color("#2a1a47"))
	dark_base.position = Vector3(0, -0.02, -0.012)
	root.add_child(dark_base)
	for r in range(ROWS.size()):
		var row: String = ROWS[r]
		var y := 0.115 - r * PITCH
		var x0 := -(row.length() - 1) * PITCH / 2.0
		for c in range(row.length()):
			var ch := row[c]
			_key(root, "name", ch, ch, x0 + c * PITCH, y, KEY, KEY, key_col)
	var y4 := 0.115 - 3 * PITCH
	_key(root, "name", "DEL", "DEL", (ROWS[3].length() - 1) * PITCH / 2.0 + PITCH * 1.25, y4, KEY * 1.9, KEY, Color("#ffa94d"))
	_key(root, "name", "ENTER", "ENTER", 0.0, 0.115 - 4 * PITCH - 0.008, PITCH * 5, KEY, Color("#51cf66"))


func _build_menu_view() -> void:
	var root := _view_root("menu")
	_key(root, "menu", "NAME", "NAME", -0.33, 0.02, 0.2, 0.12, Color("#74c0fc"))
	_key(root, "menu", "COLOR", "COLOR", -0.11, 0.02, 0.2, 0.12, Color("#ff8cc6"))
	_key(root, "menu", "COSMETICS", "COSMETICS", 0.11, 0.02, 0.2, 0.12, Color("#ffd43b"))
	_key(root, "menu", "EXIT", "EXIT", 0.33, 0.02, 0.2, 0.12, Color("#ff4d4d"))


func _build_color_view() -> void:
	var root := _view_root("color")
	for i in range(VRPlayer.COLORS.size()):
		var x := -0.165 + (i % 4) * 0.11
		var y := 0.075 - (i / 4) * 0.11
		_key(root, "color", "C%d" % i, "", x, y, 0.09, 0.09, VRPlayer.COLORS[i])
	_key(root, "color", "BACK", "BACK", 0.0, -0.165, 0.2, 0.075, Color("#b197fc"))


## Every hat on its own card: the model, slowly spinning, and under it a blue
## pill reading "Buy 6" with a yellow Shroom coin. Hold the pill 3 s to buy.
func _build_cosmetics_view() -> void:
	var root := _view_root("cosmetics")
	var ids: Array = VRPlayer.HAT_IDS + ["badge"]
	var vc := Level.lambert(Color.WHITE, true)
	for i in range(ids.size()):
		var id: String = ids[i]
		var row := i / 4
		var col := i % 4
		var x := (-0.24 + col * 0.16) if row == 0 else (-0.16 + col * 0.16)
		var y := 0.13 - row * 0.21
		var card := _key(root, "cosmetics", "H:" + id, "???" if id == "badge" else "", x, y, PILL_W, CARD_H, Color("#efe4ff"))
		var spin := Node3D.new()
		var stand := Node3D.new()
		stand.position = Vector3(0, -0.004, KEY_D / 2.0 + 0.04)
		stand.rotation.x = 0.55 # undo the panel's tilt so hats stand upright
		card["mesh"].add_child(stand)
		stand.add_child(spin)
		if id != "badge":
			var model := MeshInstance3D.new()
			model.mesh = player.hat_models["hatonly_" + id]
			model.material_override = vc
			var bb: AABB = model.mesh.get_aabb()
			var sc := 0.085 / maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
			model.scale = Vector3.ONE * sc
			model.position = -(bb.position + bb.size * 0.5) * sc
			spin.add_child(model)
		var pill := _key(root, "cosmetics", "B:" + id, "", x, y - 0.09, PILL_W, PILL_H, Color("#1b1430"))
		var rim := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(PILL_W + 0.008, PILL_H + 0.008, KEY_D)
		rim.mesh = rb
		rim.material_override = Level.unshaded(PILL_BLUE)
		rim.position.z = -0.002
		pill["mesh"].add_child(rim)
		var fill := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(PILL_W - 0.012, PILL_H - 0.012, 0.002)
		fill.mesh = fb
		fill.material_override = Level.unshaded(PILL_BLUE.darkened(0.15))
		fill.position.z = KEY_D / 2.0 + 0.001
		fill.visible = false
		pill["mesh"].add_child(fill)
		var text := Label3D.new()
		text.font = fonts["bold"]
		text.font_size = 64
		text.pixel_size = 0.00034
		text.modulate = Color("#fff7ec")
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		text.position = Vector3(-PILL_W / 2.0 + 0.012, 0, KEY_D / 2.0 + 0.003)
		pill["mesh"].add_child(text)
		var coin := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.011
		cm.bottom_radius = 0.011
		cm.height = 0.004
		cm.radial_segments = 16
		coin.mesh = cm
		coin.material_override = Level.unshaded(COIN)
		coin.rotation.x = PI / 2.0
		coin.position = Vector3(PILL_W / 2.0 - 0.02, 0, KEY_D / 2.0 + 0.003)
		pill["mesh"].add_child(coin)
		cards[id] = {"spin": spin, "fill": fill, "text": text, "coin": coin, "card": card}
	_key(root, "cosmetics", "BACK", "BACK", 0.0, -0.27, 0.2, 0.06, Color("#b197fc"))


func _refresh_cosmetics() -> void:
	for id in cards:
		var c: Dictionary = cards[id]
		var coin: MeshInstance3D = c["coin"]
		var text: Label3D = c["text"]
		var label: Label3D = c["card"]["label"]
		if id == "badge":
			coin.visible = false
			label.text = BADGE_NAME if player.badge else "???"
			label.modulate = Color("#0b0b0f") if player.badge else INK
			text.text = ("EQUIPPED" if player.badge_on else "EQUIP") if player.badge else "LOCKED"
		elif player.owned.has(id):
			coin.visible = false
			text.text = "WEARING" if player.hat == id else "WEAR"
		else:
			coin.visible = true
			text.text = "Buy %d" % PRICES[id]
	if view == "cosmetics":
		hint.text = "You have %d Shrooms" % player.shrooms


func _save_shop() -> void:
	if on_shop_save.is_valid():
		on_shop_save.call()


func _tap_item(id: String) -> void:
	if id == "badge":
		if player.badge:
			player.set_badge_on(not player.badge_on)
			_save_shop()
			ui.toast("You're pitch black now..." if player.badge_on else "Your color is back", Color("#cbb8f0"))
		else:
			ui.toast("???", Color("#cbb8f0"))
	elif player.owned.has(id):
		trying = ""
		player.set_hat("" if player.hat == id else id)
		_save_shop()
	else:
		trying = id
		player.show_hat(id)
		ui.toast("Trying on the %s" % id.to_upper(), Color("#fff7ec"))
	_refresh_cosmetics()


func _start_hold(id: String, hand) -> void:
	if id == "badge" or player.owned.has(id):
		_tap_item(id)
		return
	var price: int = PRICES[id]
	if player.shrooms < price:
		ui.toast("You need %d more Shrooms" % (price - player.shrooms), Color("#ffa94d"))
		return
	hold_id = id
	hold_t = 0.0
	next_tick = 0.0
	trying = id
	player.show_hat(id)


func _buy(id: String) -> void:
	var price: int = PRICES[id]
	if player.shrooms < price or player.owned.has(id):
		return
	player.shrooms -= price
	player.owned.append(id)
	trying = ""
	player.set_hat(id)
	_save_shop()
	var at: Vector3 = (cards[id]["fill"] as Node3D).global_position
	sfx.orb(at, true)
	ui.toast("You got the %s!" % id.to_upper(), Color("#ffd43b"), true)
	_refresh_cosmetics()


func find_key(id: String):
	for k in keys:
		if k["id"] == id and k["view"] == view:
			return k
	return null


func _show_view(v: String) -> void:
	view = v
	for vname in view_nodes:
		view_nodes[vname].visible = vname == v
	for k in keys:
		k["inside"] = [false, false]
	if v == "name":
		title.text = "WHAT'S YOUR NAME?" if first_time else "CHANGE YOUR NAME"
		hint.text = "Punch the keys · ENTER when done"
	elif v == "menu":
		title.text = "WARDROBE"
		hint.text = ""
	elif v == "cosmetics":
		title.text = "COSMETICS"
	else:
		title.text = "PICK A COLOR"
		hint.text = "Take off the badge to change color" if player.badge_on else ""
	if v != "cosmetics":
		_stop_trying()
	hint.position.y = 0.28 if v == "cosmetics" else -0.045
	hold_id = ""
	name_label.visible = v == "name"
	# the name screen stays pitch black; the menu and colors show you in the mirror,
	# with the title lifted above where your reflection's name tag floats
	mirror.visible = v != "name"
	mirror.enabled = v != "name"
	title.position.y = 0.19 if v == "name" else 0.36
	_refresh_swatches()
	_refresh_cosmetics()


func _stop_trying() -> void:
	if trying != "":
		trying = ""
		player.show_hat(player.hat)


func _refresh_swatches() -> void:
	for k in keys:
		if k["view"] == "color" and String(k["id"]).begins_with("C"):
			var idx := int(String(k["id"]).substr(1))
			var s := 1.18 if idx == player.color_idx and not player.badge_on else 1.0
			k["mesh"].scale = Vector3(s, s, 1.0)
			# grayed out while the badge keeps you black
			k["mat"].albedo_color = Color("#3a3a40") if player.badge_on else VRPlayer.COLORS[idx]
			k["mat"].emission = k["mat"].albedo_color * 0.45


## Teleport into the dark room. first = the one-time name entry at launch.
func enter(first: bool) -> void:
	first_time = first
	active = true
	saved_rig_pos = player.rig_pos
	saved_yaw = player.yaw
	player.room_mode = true
	var f := player.head_basis_local * Vector3(0, 0, -1)
	player.yaw = -atan2(-f.x, -f.z)
	player.rig_basis = Basis(Vector3.UP, player.yaw)
	player.rig_pos = ROOM_POS - player.rig_basis * player.head_local
	player.vel = Vector3.ZERO
	player.reset_hands()
	typed = "" if first or player.pname == "YOU" else player.pname
	visible = true
	_show_view("name" if first else "menu")


func exit_room() -> void:
	_stop_trying()
	hold_id = ""
	active = false
	visible = false
	mirror.enabled = false
	player.room_mode = false
	player.vel = Vector3.ZERO
	player.hist_n = 0
	for h in player.hands:
		h.contact = false
	if first_time:
		player.needs_spawn = true
	else:
		player.yaw = saved_yaw
		player.rig_basis = Basis(Vector3.UP, saved_yaw)
		player.rig_pos = saved_rig_pos
		player.reset_hands()
	if on_exit.is_valid():
		on_exit.call(first_time)


func _press(k: Dictionary, t: float, hand) -> void:
	if t < k["cool"]:
		return
	k["cool"] = t + 0.22
	k["down_until"] = t + 0.12
	sfx.click(k["mesh"].global_position)
	if hand != null:
		player.haptic(hand, 0.45, 0.03)
	var id: String = k["id"]
	match id:
		"DEL":
			typed = typed.left(-1)
		"ENTER":
			var nm := typed.strip_edges()
			if nm == "":
				ui.toast("Type a name first!", Color("#ffa94d"))
				return
			player.pname = nm
			on_save.call()
			if first_time:
				exit_room()
			else:
				ui.toast("NAME SAVED", Color("#7bed9f"))
				_show_view("menu")
		"NAME":
			typed = "" if player.pname == "YOU" else player.pname
			_show_view("name")
		"COLOR":
			_show_view("color")
		"COSMETICS":
			_show_view("cosmetics")
		"BACK":
			_show_view("menu")
		"EXIT":
			exit_room()
		_:
			if id.begins_with("H:"):
				_tap_item(id.substr(2))
			elif id.begins_with("B:"):
				_start_hold(id.substr(2), hand)
			elif id.begins_with("C") and id.length() == 2 and k["view"] == "color":
				if player.badge_on:
					ui.toast("Take off the badge first", Color("#cbb8f0"))
					return
				player.set_color(int(id.substr(1)))
				on_save.call()
				_refresh_swatches()
			elif id.length() == 1 and typed.length() < MAX_LEN:
				typed += id


func update(dt: float, t: float) -> void:
	if not active:
		return
	clock = t
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var h = player.hands[hi]
		var lp: Vector3 = inv * h.pos
		for k in keys:
			if k["view"] != view:
				continue
			var inside: bool = absf(lp.x - k["x"]) < k["w"] / 2.0 + 0.01 and absf(lp.y - k["y"]) < k["h"] / 2.0 + 0.01 \
				and lp.z < KEY_D + VRPlayer.HAND_R + 0.01 and lp.z > -0.08
			if inside and not k["inside"][hi]:
				_press(k, t, h)
				if not active or k["view"] != view:
					break
			k["inside"][hi] = inside
	for k in keys:
		var mesh: MeshInstance3D = k["mesh"]
		var target := KEY_D / 2.0 - (0.012 if t < k["down_until"] else 0.0)
		mesh.position.z += (target - mesh.position.z) * (1.0 - exp(-30.0 * dt))
	if view == "name":
		var cursor := "_" if fmod(t, 1.0) < 0.55 else " "
		name_label.text = typed + cursor
	elif view == "cosmetics":
		for id in cards:
			(cards[id]["spin"] as Node3D).rotation.y = t * 0.9
		_update_hold(dt)


## Buying: keep a hand on the pill while it fills up; let go and it empties.
func _update_hold(dt: float) -> void:
	for id in cards:
		var f: MeshInstance3D = cards[id]["fill"]
		f.visible = id == hold_id
	if hold_id == "":
		return
	var found: Variant = find_key("B:" + hold_id)
	if found == null:
		hold_id = ""
		return
	var pk: Dictionary = found
	var who := -1
	for hi in range(2):
		if pk["inside"][hi]:
			who = hi
	if who < 0:
		hold_id = ""
		return
	hold_t += dt
	var k := clampf(hold_t / HOLD_TO_BUY, 0.0, 1.0)
	var fill: MeshInstance3D = cards[hold_id]["fill"]
	fill.scale.x = maxf(k, 0.001)
	fill.position.x = -(PILL_W - 0.012) * (1.0 - k) / 2.0
	if hold_t >= next_tick:
		next_tick += 0.5
		player.haptic(player.hands[who], 0.25 + 0.4 * k, 0.02)
	if hold_t >= HOLD_TO_BUY:
		var id := hold_id
		hold_id = ""
		_buy(id)
