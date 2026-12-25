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
const PILL_W := 0.125
const PILL_H := 0.04
## everything in the shop, in order (cards that aren't available are hidden)
const ITEMS := ["horns", "cap", "tuft", "leaf", "bow", "antenna", "santa", "candycane", "role_hat", "sharkfin", "gift_box", "badge", "xmas_badge",
	"owner_badge", "og_badge", "role_badge", "nametag"]
const NAMES := {"santa": "CHRISTMAS HAT", "candycane": "CANDY CANE", "xmas_badge": "CHRISTMAS BADGE", "owner_badge": "OWNER BADGE",
	"og_badge": "OG BADGE", "role_badge": "ROLE BADGE", "nametag": "NAMETAG", "sharkfin": "SHARK FIN", "gift_box": "GIFT BOX"}
const FACE_BADGES := ["xmas_badge", "owner_badge", "og_badge", "role_badge"]
## COSMETICS has three tabs
const TABS := {"HATS": ["horns", "cap", "tuft", "leaf", "bow", "antenna", "santa", "candycane", "role_hat", "sharkfin", "gift_box"],
	"BADGES": ["badge", "xmas_badge", "owner_badge", "og_badge", "role_badge"], "NAMETAGS": ["nametag"]}
## the Terms of Service, shown once (and again whenever they change: bump this)
const TOS_VERSION := 2
const TOS_WAIT := 10.0
const TOS_GAME := "-Shroom Scramble-TOS-\n\nThis game is made by AI to test if this AI called \"Claude\" can make APKs (Android Package Kits), which... turned out to become a game for the original prompter, who can be called \"he/him/person\".\n\nAny other APKs of this game from a different link can be a virus."
const TOS_MULTI := "-Shroom Scramble-Multiplayer TOS-\n\nAny mods that are used/abused in a server will result in a ban from that server. Doing it again can result in a 7-day tempBan \n\nMod checkers must be named ModChecker or TexturePack.\n\nRooms can be checked for moderation."
## the OWNER badge was free to grab in V1.0.2 only; it's out of the shop now
## (whoever got it keeps it: saves survive updates)
const OWNER_IN_SHOP := false
const PEPPERMINT_SHADER := """
shader_type spatial;
render_mode unshaded;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float a = atan(lp.z, lp.x) / 6.2831853;
	float s = step(0.5, fract(a * 6.0 + length(lp.xz) * 25.0));
	ALBEDO = mix(vec3(1.0), vec3(0.88, 0.1, 0.12), s);
}
"""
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
## Christmas season: seasonal items in the shop, and Shrooms are Candy Canes
var xmas := false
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
## your player ID (shown on the WARDROBE menu)
var player_id := ""
## the cosmetics tab you're on
var tab := "HATS"
## the Terms of Service: which tab, when it came up, what agreeing does
var tos_tab := "GAME"
var tos_t0 := -1.0
var tos_real0 := 0
var tos_label: Label3D
var on_tos_agreed: Callable
## the tutorial's arrows (what's what), while the tutorial opened the wardrobe
var guide := false
var guide_nodes := {}
var guide_arrows: Array = []
var guide_money: Node3D
## the role badge's card (remade when your role is known)
var role_badge_stand: Node3D
var role_badge_text := ""
## your role's cap card (a Content Creator's CC cap), and what it was made for
var role_cap_stand: Node3D
var role_cap_key := ""
## the hats' models on their cards: id -> [model, its plain look]
var hat_cards := {}
var nametag_label: Label3D
## (build 82) FIN: only these show (and can be worn); empty: everything
var only := PackedStringArray()
## (build 82) FIN's SHARK FIN: yours to wear (FIN, and the owner's headsets)
var fin_hat_ok := false
## (build 98) On the new map it's a room of its own (NewWardrobe); on the old
## one it stays the dark room.
var fancy := false
var level: Level
## the room's own light on you and the hats, and the map's light meanwhile
var lights: Node3D
var kept := {}
var sky_glass: MeshInstance3D
## the sign over the mirror: its words, one set for each view
var signs := {}
var shelves: Array = []


func setup(p_player: VRPlayer, p_sfx: Sfx, p_ui: GameUI, p_fonts: Dictionary, p_on_save: Callable) -> void:
	player = p_player
	sfx = p_sfx
	ui = p_ui
	fonts = p_fonts
	on_save = p_on_save
	position = ROOM_POS
	visible = false
	_build()


## (build 98) The new map's wardrobe takes the old one's place.
func revamp(p_level: Level) -> void:
	level = p_level
	if fancy:
		return
	fancy = true
	var was := view if active else ""
	for c in get_children():
		remove_child(c)
		c.queue_free()
	keys.clear()
	view_nodes.clear()
	shelves.clear()
	cards.clear()
	hat_cards.clear()
	guide_nodes.clear()
	guide_arrows.clear()
	guide_money = null
	role_badge_text = ""
	role_cap_key = ""
	_build()
	if was != "":
		_light(true)
		_show_view(was)


func _build() -> void:
	if fancy:
		_build_room()
		return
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
	tos_label = _label("", 56, Vector3(0, 0.27, -0.82), Color("#fff7ec"), fonts["semibold"], 0.00042)
	tos_label.width = 2100
	tos_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tos_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	tos_label.visible = false
	_build_name_view()
	_build_menu_view()
	_build_color_view()
	_build_cosmetics_view()
	_build_tos_view()
	mirror = Mirror.new()
	add_child(mirror)
	mirror.position = Vector3(0, -0.05, -1.9)
	mirror.setup(Vector2(1.1, 1.3), Color("#7a4a2c"), true)
	mirror.enabled = false


## (build 98) The new map's room, and the same views in it.
func _build_room() -> void:
	NewWardrobe.build(self)
	sky_glass = NewWardrobe.window(level.night)
	add_child(sky_glass)
	title = _label("", 150, NewWardrobe.SIGN_AT, Color.WHITE, fonts["bold"], 0.0004)
	title.visible = false # (the sign's own letters say it)
	hint = _label("", 64, NewWardrobe.SIGN_AT, NewWardrobe.CREAM, fonts["semibold"], 0.0011)
	panel = Node3D.new()
	panel.position = NewWardrobe.PANEL_AT
	panel.rotation.x = -0.55
	add_child(panel)
	_build_name_view()
	_build_menu_view()
	_build_color_view()
	_build_cosmetics_view()
	_build_tos_view()
	name_label = _label("", 160, Vector3(0, 0.222, 0.012), INK, fonts["bold"], 0.00032)
	name_label.reparent(view_nodes["name"], false)
	var scroll := Node3D.new()
	add_child(scroll)
	view_nodes["tos_scroll"] = scroll
	NewWardrobe.scroll(scroll, Vector3(0, 0.085, -0.86), 1.0, 0.42)
	tos_label = _label("", 56, Vector3(0, 0.255, -0.85), INK, fonts["semibold"], 0.00042)
	tos_label.width = 2150
	tos_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tos_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	mirror = Mirror.new()
	add_child(mirror)
	mirror.position = NewWardrobe.MIRROR_AT
	mirror.new_look = true
	mirror.framed = false
	mirror.setup(NewWardrobe.GLASS, Color("#7a4a2c"), true)
	mirror.enabled = false
	for v in view_nodes:
		NewWardrobe.show_only_you(view_nodes[v])
	# you and the hats, in the light of the mirror's bulbs
	lights = Node3D.new()
	add_child(lights)
	for q in [[Vector3(0.25, -0.45, 1.0), Color("#ffe2b8"), 0.95], [Vector3(-0.8, -0.5, -0.7), Color("#ffb98a"), 0.45], [Vector3(0.3, 1.0, -0.2), Color("#c98a6a"), 0.25]]:
		var l := DirectionalLight3D.new()
		l.basis = Basis.looking_at((q[0] as Vector3).normalized())
		l.light_color = q[1]
		l.light_energy = q[2]
		l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		lights.add_child(l)
	lights.visible = false


## The sun stays outside while you're in here.
func _light(on: bool) -> void:
	if not fancy or on == not kept.is_empty():
		return
	var env: Environment = level.env
	if on:
		kept = {"color": env.ambient_light_color, "much": env.ambient_light_energy}
		env.ambient_light_color = Color("#f0d9c8")
		env.ambient_light_energy = 0.55
		(sky_glass.material_override as ShaderMaterial).set_shader_parameter("night", level.night)
	else:
		env.ambient_light_color = kept["color"]
		env.ambient_light_energy = kept["much"]
		kept = {}
	lights.visible = on
	for l in [level.sun, level.sky_fill, level.ground_fill]:
		l.visible = not on


## Has the room got its own light on right now? (Then night doesn't fall in it.)
func own_light() -> bool:
	return not kept.is_empty()


## A button's color.
func _tint(k: Dictionary, c: Color) -> void:
	if k["mat"] is ShaderMaterial:
		(k["mat"] as ShaderMaterial).set_shader_parameter("tint", c)
		return
	k["mat"].albedo_color = c
	k["mat"].emission = c * 0.45


## The sign's letters (made the first time that view is opened).
func _sign(text: String) -> void:
	text = text.trim_suffix("?") # (the font's ? doesn't work as a solid letter)
	for t in signs:
		(signs[t] as Node3D).visible = t == text
	if text == "" or signs.has(text):
		return
	var parts := []
	for word in text.split(" "):
		parts.append([word, Color("#ffd166") if parts.size() % 2 == 0 else Color("#7bdff2")])
	signs[text] = NewBoards.letters(self, fonts["bold"], parts, minf(1.42, 0.135 * text.length()), NewWardrobe.SIGN_AT + Vector3(0, 0.035, 0.0), 0.10)


## Your ID is ready (the first time it's made a moment after the game starts).
func set_player_id(id: String) -> void:
	player_id = id
	if active and view == "menu":
		hint.text = "Your Id: " + id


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
	var mat: Material
	if fancy:
		mesh.mesh = NewWardrobe.key_mesh(w, h, KEY_D)
		mat = NewWardrobe.mat(color)
	else:
		var bx := BoxMesh.new()
		bx.size = Vector3(w, h, KEY_D)
		mesh.mesh = bx
		var plain := Level.lambert(color)
		plain.emission_enabled = true
		plain.emission = color * 0.45
		mat = plain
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
	if fancy:
		dark_base.free()
		key_col = NewWardrobe.PAPER
		NewWardrobe.board(root, PITCH * 10 + 0.06, PITCH * 5 + 0.08, -0.02)
		# (what you type, on its own plate over the keys)
		var plate := MeshInstance3D.new()
		plate.mesh = NewWardrobe.key_mesh(0.56, 0.075, 0.02)
		plate.material_override = NewWardrobe.mat(Color("#ffd98a"))
		plate.position = Vector3(0, 0.222, 0)
		root.add_child(plate)
	else:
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
	if fancy:
		NewWardrobe.board(root, 0.94, 0.24, 0.02)
		var x := -0.335
		for q in [["NAME", Color("#74c0fc")], ["COLOR", Color("#ff8cc6")], ["COSMETICS", Color("#ffd43b")], ["EXIT", Color("#ff6b5e")]]:
			var k := _key(root, "menu", q[0], q[0], x, 0.02, 0.205, 0.17, q[1])
			(k["label"] as Label3D).position.y = -0.052
			(k["label"] as Label3D).pixel_size = minf(0.0006, 0.17 / maxf((fonts["bold"] as Font).get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0))
			var ic := NewWardrobe.icon(q[0])
			ic.position = Vector3(0, 0.025, KEY_D * 0.5 + 0.006)
			ic.scale = Vector3.ONE * 1.35
			k["mesh"].add_child(ic)
			x += 0.2233
		return
	_key(root, "menu", "NAME", "NAME", -0.33, 0.02, 0.2, 0.12, Color("#74c0fc"))
	_key(root, "menu", "COLOR", "COLOR", -0.11, 0.02, 0.2, 0.12, Color("#ff8cc6"))
	_key(root, "menu", "COSMETICS", "COSMETICS", 0.11, 0.02, 0.2, 0.12, Color("#ffd43b"))
	_key(root, "menu", "EXIT", "EXIT", 0.33, 0.02, 0.2, 0.12, Color("#ff4d4d"))


## The Terms of Service: GAME and MULTIPLAYER tabs, and I AGREE (grey with a
## countdown for the first 10 seconds, so there's time to read).
func _build_tos_view() -> void:
	var root := _view_root("tos")
	if fancy:
		NewWardrobe.board(root, 0.52, 0.27, 0.05)
	_key(root, "tos", "TOS:GAME", "GAME", -0.12, 0.13, 0.22, 0.07, Color("#ffd166"))
	_key(root, "tos", "TOS:MULTI", "MULTIPLAYER", 0.12, 0.13, 0.22, 0.07, Color("#74c0fc"))
	_key(root, "tos", "AGREE", "I AGREE (10)", 0.0, -0.03, 0.4, 0.09, Color("#6c6680"))


func _build_color_view() -> void:
	var root := _view_root("color")
	if fancy:
		NewWardrobe.palette(root)
		for i in range(VRPlayer.COLORS.size()):
			var c := (i % 4) - 1.5
			var k := _key(root, "color", "C%d" % i, "", c * 0.125, 0.090 - absf(c) * absf(c) * 0.010 if i < 4 else -0.046 + absf(c) * absf(c) * 0.010, 0.09, 0.09, VRPlayer.COLORS[i])
			(k["mesh"] as MeshInstance3D).mesh = NewWardrobe.blob(0.041, i)
		_key(root, "color", "BACK", "BACK", 0.43, 0.02, 0.13, 0.07, Color("#b197fc"))
		return
	for i in range(VRPlayer.COLORS.size()):
		var x := -0.165 + (i % 4) * 0.11
		var y := 0.075 - (i / 4) * 0.11
		_key(root, "color", "C%d" % i, "", x, y, 0.09, 0.09, VRPlayer.COLORS[i])
	_key(root, "color", "BACK", "BACK", 0.0, -0.165, 0.2, 0.075, Color("#b197fc"))


## Every hat on its own card: the model, slowly spinning, and under it a blue
## pill reading "Buy 6" with a yellow Shroom coin. Hold the pill 3 s to buy.
func _build_cosmetics_view() -> void:
	var root := _view_root("cosmetics")
	var ids: Array = ITEMS
	var vc := Level.lambert(Color.WHITE, true)
	if fancy:
		# (as many shelves as it takes: one, or two)
		for n in [1, 2]:
			var sh := Node3D.new()
			root.add_child(sh)
			shelves.append(sh)
			NewWardrobe.board(sh, 1.0, 0.42 if n == 1 else 0.58, 0.13 if n == 1 else 0.055)
			for r in range(n):
				NewWardrobe.shelf(sh, 0.052 if n == 1 else 0.092 - r * 0.215)
	for i in range(ids.size()):
		var id: String = ids[i]
		var x := 0.0
		var y := 0.0
		var card := _key(root, "cosmetics", "H:" + id, "???" if id == "badge" else "", x, y, PILL_W, CARD_H, Color("#efe4ff"))
		var spin := Node3D.new()
		var stand := Node3D.new()
		stand.position = Vector3(0, -0.004, KEY_D / 2.0 + 0.04)
		var on_ball: bool = fancy and (TABS["HATS"] as Array).has(id)
		if on_ball:
			(card["mesh"] as MeshInstance3D).mesh = null
			stand.position = Vector3(0, 0.006, 0.030)
			stand.add_child(NewWardrobe.stand())
		elif fancy:
			# (badges lie flat on their card)
			stand.position = Vector3(0, 0, KEY_D / 2.0 + 0.008)
			stand.rotation.x = 0.0
		stand.rotation.x = 0.55 # undo the panel's tilt so hats stand upright
		card["mesh"].add_child(stand)
		stand.add_child(spin)
		if id == "role_badge":
			# made once your role is known (in its own holder, so the spinner stays)
			role_badge_stand = Node3D.new()
			stand.add_child(role_badge_stand)
		elif id == "role_hat":
			role_cap_stand = Node3D.new()
			spin.add_child(role_cap_stand)
		elif id == GiftLooks.GIFT_BOX:
			pass # (made the first time it's shown: only FIN and the owner have it)
		elif id == "nametag":
			nametag_label = Label3D.new()
			nametag_label.font = fonts["bold"]
			nametag_label.font_size = 64
			nametag_label.pixel_size = 0.00045
			nametag_label.outline_size = 0 if fancy else 10
			nametag_label.outline_modulate = Color(0.1, 0.06, 0.18, 0.9)
			stand.add_child(nametag_label)
		elif id in FACE_BADGES:
			var mini := Badges.make(id, fonts["bold"], false)
			var bw: float = ((mini.get_child(0) as MeshInstance3D).mesh as BoxMesh).size.x
			mini.scale = Vector3.ONE * minf(1.0, 0.11 / bw)
			stand.add_child(mini) # badges face you instead of spinning
		elif id != "badge":
			var model := MeshInstance3D.new()
			_fit_hat(model, id, vc)
			hat_cards[id] = [model, vc]
			spin.add_child(model)
		var pill := _key(root, "cosmetics", "B:" + id, "", x, y - 0.09, PILL_W, PILL_H, Color("#1b1430"))
		var rim := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(PILL_W + 0.008, PILL_H + 0.008, KEY_D)
		rim.mesh = rb
		if fancy:
			rim.mesh = NewWardrobe.key_mesh(PILL_W + 0.008, PILL_H + 0.008, KEY_D)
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
		cards[id] = {"rim": rim.material_override, "spin": spin, "fill": fill, "text": text, "coin": coin, "card": card, "pill": pill}
	if fancy:
		_key(root, "cosmetics", "BACK", "BACK", 0.395, 0.3, 0.15, 0.06, Color("#b197fc"))
		var purse := MeshInstance3D.new()
		purse.mesh = NewWardrobe.key_mesh(0.18, 0.056, 0.02)
		purse.material_override = NewWardrobe.mat(Color("#3b2a5c"))
		purse.position = Vector3(-0.395, 0.3, 0.005)
		root.add_child(purse)
	else:
		_key(root, "cosmetics", "BACK", "BACK", 0.47, -0.05, 0.1, 0.08, Color("#b197fc"))
	# the tabs along the top
	var tx := -0.2
	for t in ["HATS", "BADGES", "NAMETAGS"]:
		_key(root, "cosmetics", "T:" + t, t, tx, 0.3, 0.18, 0.06, Color("#ffd43b") if t == tab else Color("#9e8cc8"))
		tx += 0.2


func money_name() -> String:
	return "Candy Canes" if xmas else "Shrooms"


func _price(id: String) -> int:
	return PRICES.get(id, 0)


func _item_name(id: String) -> String:
	if id == "role_hat":
		# (build 82: FIN's says DEVELOPER, though his nametag says OWNER)
		return "%s CAP" % str(Badges.role_badge.get("cap", Badges.role_badge.get("text", "ROLE")))
	return NAMES.get(id, id.to_upper())


## Seasonal items only show up in season, the OWNER badge while it's in the
## shop; anything you own always stays (with EQUIP).
func _available(id: String) -> bool:
	# (build 82) FIN: only his own things (the SHARK FIN, his cap, his nametag)
	if not only.is_empty() and not only.has(id):
		return false
	# (build 82) the SHARK FIN: FIN's and the owner's only
	# (build 84: and the GIFT BOX)
	if id == Vents.SHARK_FIN or id == GiftLooks.GIFT_BOX:
		return fin_hat_ok and player.owned.has(id)
	if player.owned.has(id):
		return true
	match id:
		"santa", "candycane":
			return xmas
		"xmas_badge":
			return false
		"owner_badge":
			return OWNER_IN_SHOP
		"og_badge":
			return false # only from the OG stand behind the spawn
		"role_badge", "nametag", "role_hat":
			return false # only with a role that has them
	return true


func _owns(id: String) -> bool:
	return player.badge if id == "badge" else player.owned.has(id)


func _refresh_cosmetics() -> void:
	_refresh_role_cards()
	for k in keys:
		if str(k["id"]).begins_with("T:"):
			var on: bool = str(k["id"]).substr(2) == tab
			_tint(k, Color("#ffd43b") if on else Color("#9e8cc8"))
	var slot := 0
	var in_tab: Array = TABS[tab]
	var many := in_tab.filter(func(q: String) -> bool: return _available(q)).size() > 6
	for i in range(shelves.size()):
		(shelves[i] as Node3D).visible = (i == 1) == many
	for id in ITEMS:
		var c: Dictionary = cards[id]
		var show: bool = _available(id) and in_tab.has(id)
		for k in [c["card"], c["pill"]]:
			k["mesh"].visible = show
			k["hidden"] = not show
		if not show:
			continue
		if id == GiftLooks.GIFT_BOX and (c["spin"] as Node3D).get_child_count() == 0:
			var gb := GiftLooks.hat()
			gb.scale = Vector3.ONE * (NewWardrobe.HAT_K if fancy else 0.10)
			gb.position = Vector3(0, 0.0 if fancy else -0.022, 0)
			(c["spin"] as Node3D).add_child(gb)
			if fancy:
				NewWardrobe.show_only_you(gb)
		# five to a row
		var x := -0.30 + (slot % 5) * 0.15
		var y := 0.16 - (slot / 5) * 0.21
		if fancy:
			# (six, on their shelf)
			x = -0.385 + (slot % 6) * 0.154
			y = 0.150 - (slot / 6) * 0.215 if many else 0.110
		slot += 1
		for pair in [[c["card"], y], [c["pill"], y - (0.106 if fancy else 0.09)]]:
			var k: Dictionary = pair[0]
			k["x"] = x
			k["y"] = pair[1]
			k["mesh"].position = Vector3(x, pair[1], k["mesh"].position.z)
		var coin: MeshInstance3D = c["coin"]
		var text: Label3D = c["text"]
		var label: Label3D = c["card"]["label"]
		coin.material_override = _coin_mat()
		if id == "badge":
			coin.visible = false
			label.text = BADGE_NAME if player.badge else "???"
			label.modulate = Color("#0b0b0f") if player.badge else INK
			text.text = ("EQUIPPED" if player.badge_on else "EQUIP") if player.badge else "LOCKED"
		elif id == "nametag":
			coin.visible = false
			text.text = "EQUIPPED" if player.nametag_on else "EQUIP"
		elif _owns(id):
			coin.visible = false
			var on: bool = (player.face_badge == id) if id in FACE_BADGES else (player.hat == id)
			text.text = "EQUIPPED" if on else "EQUIP"
		elif _price(id) == 0:
			coin.visible = false
			text.text = "FREE"
		else:
			coin.visible = true
			text.text = "Buy %d" % _price(id)
		if fancy:
			# (gold: you have it on, green: it's yours, blue: to buy)
			(c["rim"] as StandardMaterial3D).albedo_color = {"EQUIPPED": Color("#ffd43b"), "EQUIP": Color("#51cf66"), "LOCKED": Color("#8d86a3")}.get(text.text, PILL_BLUE)
	if view == "cosmetics":
		hint.text = "Nothing here yet" if slot == 0 else "You have %d %s" % [player.shrooms, money_name()]
		_place_money_arrow()


## A hat's model on its card (the new map's hats: a bit bigger on it).
func _fit_hat(model: MeshInstance3D, id: String, vc: Material) -> void:
	Level.put_hat(model, player.hat_models["hatonly_" + id], vc)
	if fancy:
		# (on the ball just like on your head)
		model.scale = Vector3.ONE * NewWardrobe.HAT_K
		model.position = Vector3.ZERO
		return
	var bb: AABB = model.mesh.get_aabb()
	var sc := (0.085 if Badges.new_cap == null else 0.102) / maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	model.scale = Vector3.ONE * sc
	model.position = -(bb.position + bb.size * 0.5) * sc


## (build 91) The new map's hats are on now: on the cards too.
func new_hats() -> void:
	for id in hat_cards:
		_fit_hat(hat_cards[id][0], id, hat_cards[id][1])
	if role_cap_key != "":
		role_cap_key = "-"
		_refresh_role_cards()


## Your role's badge and nametag cards: its name, in its color.
func _refresh_role_cards() -> void:
	var rb: Dictionary = Badges.role_badge
	var want := str(rb.get("text", ""))
	if role_badge_stand and want != role_badge_text:
		role_badge_text = want
		for ch in role_badge_stand.get_children():
			ch.queue_free()
		if want != "":
			var mini := Badges.make("role_badge", fonts["bold"], false)
			var bw: float = ((mini.get_child(0) as MeshInstance3D).mesh as BoxMesh).size.x
			mini.scale = Vector3.ONE * minf(1.0, 0.11 / bw)
			role_badge_stand.add_child(mini)
			if fancy:
				NewWardrobe.show_only_you(mini)
	# the cap: its words on the front, in the role's color (build 82: FIN's
	# is the DEVELOPER cap)
	var cap_words := str(rb.get("cap", want))
	var cap_col: Color = rb.get("cap_color", rb.get("color", Color.WHITE))
	var ck := "%s|%s" % [cap_words, cap_col.to_html(false)] if want != "" else ""
	if role_cap_stand and ck != role_cap_key:
		role_cap_key = ck
		for ch in role_cap_stand.get_children():
			ch.queue_free()
		if want != "":
			var cap := Badges.role_cap(cap_words, cap_col, fonts["bold"], false)
			cap.scale = Vector3.ONE * (NewWardrobe.HAT_K if fancy else 0.2)
			cap.position = Vector3(0, 0.0 if fancy else -0.36 * 0.2, 0)
			role_cap_stand.add_child(cap)
			if fancy:
				NewWardrobe.show_only_you(cap)
	if nametag_label:
		want = str(rb.get("name", want))
		nametag_label.text = want
		nametag_label.modulate = rb.get("color", Color.WHITE)
		var tw := (fonts["bold"] as Font).get_string_size(want, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		nametag_label.pixel_size = minf(0.00045, 0.11 / maxf(tw, 1.0))


var _coin_std: Material
var _coin_xmas: Material


## The Shroom coin, or a peppermint candy in the Christmas season.
func _coin_mat() -> Material:
	if not xmas:
		if _coin_std == null:
			_coin_std = Level.unshaded(COIN)
		return _coin_std
	if _coin_xmas == null:
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = PEPPERMINT_SHADER
		m.shader = sh
		_coin_xmas = m
	return _coin_xmas


func _save_shop() -> void:
	if on_shop_save.is_valid():
		on_shop_save.call()


func _tap_item(id: String) -> void:
	# (build 82) nothing that isn't shown to you (FIN: only his own things)
	if not _available(id):
		return
	if id == "nametag":
		if player.owned.has("nametag"):
			player.nametag_on = not player.nametag_on
			_save_shop()
			ui.toast("NAMETAG ON" if player.nametag_on else "NAMETAG OFF", Color("#ffd43b"))
		_refresh_cosmetics()
		return
	if id == "badge":
		if player.badge:
			player.set_badge_on(not player.badge_on)
			_save_shop()
			ui.toast("You're pitch black now..." if player.badge_on else "Your color is back", Color("#cbb8f0"))
		else:
			ui.toast("???", Color("#cbb8f0"))
	elif id in FACE_BADGES:
		if player.owned.has(id):
			player.set_face_badge("" if player.face_badge == id else id)
			_save_shop()
		else:
			ui.toast("Hold the pill to get it", Color("#fff7ec"))
	elif player.owned.has(id):
		trying = ""
		player.set_hat("" if player.hat == id else id)
		_save_shop()
	else:
		trying = id
		player.show_hat(id)
		ui.toast("Trying on the %s" % _item_name(id), Color("#fff7ec"))
	_refresh_cosmetics()


func _start_hold(id: String, hand) -> void:
	if not _available(id):
		return
	if id == "badge" or player.owned.has(id):
		_tap_item(id)
		return
	var price := _price(id)
	if player.shrooms < price:
		ui.toast("You need %d more %s" % [price - player.shrooms, money_name()], Color("#ffa94d"))
		return
	hold_id = id
	hold_t = 0.0
	next_tick = 0.0
	if not id in FACE_BADGES:
		trying = id
		player.show_hat(id)


func _buy(id: String) -> void:
	var price := _price(id)
	if player.shrooms < price or player.owned.has(id):
		return
	player.shrooms -= price
	player.owned.append(id)
	trying = ""
	if id in FACE_BADGES:
		player.set_face_badge(id)
	else:
		player.set_hat(id)
	_save_shop()
	var at: Vector3 = (cards[id]["fill"] as Node3D).global_position
	sfx.orb(at, true)
	ui.toast("You got the %s!" % _item_name(id), Color("#ffd43b"), true)
	_refresh_cosmetics()


func find_key(id: String):
	for k in keys:
		if k["id"] == id and k["view"] == view:
			return k
	return null


func _show_view(v: String) -> void:
	view = v
	for vname in view_nodes:
		view_nodes[vname].visible = vname == v or str(vname) == v + "_scroll"
	# (a button that comes up right under your hand isn't pressed by that)
	for k in keys:
		k["inside"] = [true, true]
	if v == "name":
		title.text = "WHAT'S YOUR NAME?" if first_time else "CHANGE YOUR NAME"
		hint.text = "Punch the keys · ENTER when done"
	elif v == "menu":
		title.text = "WARDROBE"
		hint.text = ("Your Id: " + player_id) if player_id != "" else ""
	elif v == "cosmetics":
		title.text = "COSMETICS"
	elif v == "tos":
		title.text = "TERMS OF SERVICE"
		hint.text = ""
		tos_t0 = -1.0
		tos_label.text = TOS_GAME if tos_tab == "GAME" else TOS_MULTI
	else:
		title.text = "PICK A COLOR"
		hint.text = "Take off the badge to change color" if player.badge_on else ""
	tos_label.visible = v == "tos"
	if v != "cosmetics":
		_stop_trying()
	hint.position.y = 0.28 if v == "cosmetics" else -0.045
	hold_id = ""
	name_label.visible = v == "name"
	# the name screen (and the TOS) stay pitch black; the menu and colors show
	# you in the mirror, with the title lifted above where your reflection's
	# name tag floats
	mirror.visible = v != "name" and v != "tos"
	mirror.enabled = v != "name" and v != "tos"
	title.position.y = 0.19 if v == "name" else 0.36
	if fancy:
		# (you're in the mirror all the time)
		mirror.visible = true
		mirror.enabled = true
		_sign(title.text)
		if v == "cosmetics":
			hint.transform = panel.transform * Transform3D(Basis.IDENTITY, Vector3(-0.395, 0.3, 0.018))
			hint.pixel_size = 0.00026
		else:
			hint.transform = Transform3D(Basis.IDENTITY, NewWardrobe.SIGN_AT + Vector3(0, -0.105, 0.0))
			hint.pixel_size = 0.00085
	_refresh_swatches()
	_refresh_cosmetics()
	if guide and guide_nodes.is_empty():
		_build_guide()
	for g in guide_nodes:
		guide_nodes[g].visible = guide and str(g).begins_with(v)
	_place_money_arrow()


## The money arrow points at the start of the money line (its length changes).
func _place_money_arrow() -> void:
	if guide_money == null or view != "cosmetics":
		return
	var tw := (hint.font as Font).get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.font_size).x * hint.pixel_size
	guide_money.position = Vector3(hint.position.x - tw * 0.5 - 0.012, hint.position.y, hint.position.z + 0.005)


## The tutorial's arrows: on the menu NAME, COLOR, COSMETICS; in COSMETICS the
## money, the cosmetics and the three tabs.
func _build_guide() -> void:
	var m := Node3D.new()
	panel.add_child(m)
	guide_nodes["menu"] = m
	var up := 0.148 if fancy else 0.085
	_arrow(m, Vector3(-0.33, up, KEY_D + 0.005), Vector3.DOWN, "Where to change name")
	_arrow(m, Vector3(-0.11, up, KEY_D + 0.005), Vector3.DOWN, "Where to change color")
	_arrow(m, Vector3(0.11, up, KEY_D + 0.005), Vector3.DOWN, "Where to put stuff on")
	var c := Node3D.new()
	panel.add_child(c)
	guide_nodes["cosmetics"] = c
	_arrow(c, Vector3(-0.2, 0.335, KEY_D + 0.005), Vector3.DOWN, "To wear hats")
	_arrow(c, Vector3(0.0, 0.335, KEY_D + 0.005), Vector3.DOWN, "Badges has role badges")
	_arrow(c, Vector3(0.2, 0.335, KEY_D + 0.005), Vector3.DOWN, "Nametags has role nametags")
	_arrow(c, Vector3(0.51 if fancy else 0.375, 0.16, KEY_D + 0.005), Vector3.LEFT, "Cosmetics")
	if fancy:
		_arrow(c, Vector3(-0.395, 0.335, KEY_D + 0.005), Vector3.DOWN, "The currency to buy stuff")
		return
	# the money line floats above the panel
	var money := Node3D.new()
	add_child(money)
	guide_nodes["cosmetics_money"] = money
	guide_money = _arrow(money, Vector3.ZERO, Vector3.RIGHT, "The currency to buy stuff")


## One arrow (its point at tip, pointing along dir: down, left or right) and
## its words just past its tail (only your eyes see them, not the mirror).
func _arrow(parent: Node3D, tip: Vector3, dir: Vector3, text: String) -> Node3D:
	var a := Node3D.new()
	parent.add_child(a)
	a.position = tip
	var pivot := Node3D.new()
	a.add_child(pivot)
	pivot.rotation.z = 0.0 if dir == Vector3.DOWN else (-PI * 0.5 if dir == Vector3.LEFT else PI * 0.5)
	var yellow := Level.unshaded(Color("#ffd43b"))
	var head := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.036, 0.034, 0.008)
	head.mesh = pm
	head.material_override = yellow
	head.rotation.z = PI
	head.position = Vector3(0, 0.017, 0)
	head.layers = Mirror.EYES_ONLY
	pivot.add_child(head)
	var shaft := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.012, 0.05, 0.006)
	shaft.mesh = sb
	shaft.material_override = yellow
	shaft.position = Vector3(0, 0.058, 0)
	shaft.layers = Mirror.EYES_ONLY
	pivot.add_child(shaft)
	var l := Label3D.new()
	l.font = fonts["bold"]
	l.font_size = 64
	l.pixel_size = 0.00038
	l.text = text
	l.modulate = Color("#fff7ec")
	l.outline_size = 12
	l.outline_modulate = Color(0.1, 0.06, 0.18, 0.95)
	l.width = 500
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.double_sided = false
	l.layers = Mirror.EYES_ONLY
	l.render_priority = 1
	# (its edge at the arrow's tail, so they never cover each other)
	l.position = -dir * 0.1
	if dir == Vector3.DOWN:
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	else:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if dir == Vector3.LEFT else HORIZONTAL_ALIGNMENT_RIGHT
		l.width = 420
	a.add_child(l)
	# a dark card behind the words (easy to read over the mirror)
	var sz := (l.font as Font).get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, l.width, l.font_size) * l.pixel_size
	var card := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz + Vector2(0.024, 0.016)
	card.mesh = q
	var cm := Level.unshaded(Color(0.1, 0.06, 0.18, 0.7))
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	card.material_override = cm
	card.layers = Mirror.EYES_ONLY
	var off := Vector2(0, sz.y * 0.5) if dir == Vector3.DOWN else Vector2(sz.x * 0.5 * (1.0 if dir == Vector3.LEFT else -1.0), 0)
	card.position = l.position + Vector3(off.x, off.y, -0.002)
	a.add_child(card)
	guide_arrows.append({"pivot": pivot, "dir": dir})
	return a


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
			_tint(k, Color("#3a3a40") if player.badge_on else VRPlayer.COLORS[idx])


## Teleport into the dark room. first = the one-time name entry at launch;
## tos = the Terms of Service first (once, or after they change).
func enter(first: bool, tos := false) -> void:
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
	_light(true)
	tos_tab = "GAME"
	_show_view("tos" if tos else ("name" if first else "menu"))


func exit_room() -> void:
	_stop_trying()
	hold_id = ""
	active = false
	visible = false
	mirror.enabled = false
	_light(false)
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


## how many keys have been pressed (a computer click stops reaching at one)
var presses := 0


func _press(k: Dictionary, t: float, hand) -> void:
	presses += 1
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
		"TOS:GAME", "TOS:MULTI":
			tos_tab = "GAME" if id == "TOS:GAME" else "MULTIPLAYER"
			tos_label.text = TOS_GAME if tos_tab == "GAME" else TOS_MULTI
		"AGREE":
			var wait := TOS_WAIT - _tos_waited()
			if wait > 0.0:
				ui.toast("Read it first! (%d)" % ceili(wait), Color("#ffa94d"))
				return
			if on_tos_agreed.is_valid():
				on_tos_agreed.call()
			if first_time:
				_show_view("name")
			else:
				exit_room()
		_:
			if id.begins_with("T:"):
				tab = id.substr(2)
				_stop_trying()
				_refresh_cosmetics()
			elif id.begins_with("H:"):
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


## Seconds the rules have been up: game time, or real time when the game runs
## slow (a slow computer), so the 10 seconds are never longer than 10 seconds.
func _tos_waited() -> float:
	if tos_t0 < 0.0:
		return 0.0
	return maxf(clock - tos_t0, (Time.get_ticks_msec() - tos_real0) / 1000.0)


func update(dt: float, t: float) -> void:
	if not active:
		return
	clock = t
	if own_light() and level.sun.visible:
		level.sun.visible = false # (REAL SCRAMBLE just put it back)
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var h = player.hands[hi]
		var lp: Vector3 = inv * h.pos
		for k in keys:
			if k["view"] != view or k.get("hidden", false):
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
		GameUI.light(k, t < k["down_until"])
		var target := KEY_D / 2.0 - (0.012 if t < k["down_until"] else 0.0)
		mesh.position.z += (target - mesh.position.z) * (1.0 - exp(-30.0 * dt))
	if view == "tos":
		# I AGREE: grey with a countdown for 10 s, then green
		if tos_t0 < 0.0:
			tos_t0 = t
			tos_real0 = Time.get_ticks_msec()
		var left := TOS_WAIT - _tos_waited()
		var k: Variant = find_key("AGREE")
		if k != null:
			var ready := left <= 0.0
			var txt := "I AGREE" if ready else "I AGREE (%d)" % ceili(left)
			if k["label"].text != txt:
				k["label"].text = txt
				_tint(k, Color("#51cf66") if ready else Color("#6c6680"))
	if guide:
		# the arrows bob, pointing
		for ga in guide_arrows:
			(ga["pivot"] as Node3D).position = -(ga["dir"] as Vector3) * (0.008 + sin(t * 5.0) * 0.008)
	if view == "name":
		var cursor := "_" if fmod(t, 1.0) < 0.55 else " "
		name_label.text = typed + cursor
	elif view == "cosmetics":
		for id in cards:
			# (build 98: on the stands they only turn a bit from side to side)
			(cards[id]["spin"] as Node3D).rotation.y = 0.45 * sin(t * 0.8 + ITEMS.find(id)) if fancy else t * 0.9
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
