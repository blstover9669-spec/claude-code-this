class_name ServerBoard
extends Node3D
## The SERVERS board next to the spawn: every open room (poke one to join),
## HOST (a public room), PRIVATE (a room only friends with its 4-digit code can
## find), CODE (a keypad to type a friend's code) and LEAVE. The buttons look and
## press like the spawn buttons. VOICE (top right): VOICE ON, MIC OFF (you hear
## everyone, nobody hears you), VOICE OFF.

const W := 1.7
const H := 1.3
const FACE_Y := 1.35
const BTN_D := 0.05
const ROWS := 4
const ROW_Y := [0.24, 0.1, -0.04, -0.18]
const BOTTOM_Y := -0.45
## the two small lines at the bottom of the new look
const SMALL := 0.00072
const INK := Color("#2a1640")
const KEYS := [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["DEL", "0", "OK"]]

## (build 89) the new map's look: its own frame (NewBoards), sea-green, bigger
## buttons (set before setup())
var new_look := false
## the face's color, and with the new look
const FACE := Color("#1c1034")
const NEW_FACE := Color("#0d3b45")
var net: Net
var player: VRPlayer
var sfx: Sfx
var font: Font
var btn_shader: Shader
var face: Node3D
var title: Label3D
var face_mat: ShaderMaterial
var status_label: Label3D
var info_label: Label3D
var net_label: Label3D
## PlayFab: signed in, or why not (bottom line)
var pf_label: Label3D
var playfab: PlayFab
var buttons := {}
var view := "list"
var typed := ""
var row_rooms: Array = ["", "", "", ""]
var refresh_at := 0.0
var cool_all := 0.0
var clock := 0.0
## for the self-test: hand positions to poke with instead of the player's
var fake_hands: Array = []


func setup(p_net: Net, p_player: VRPlayer, p_sfx: Sfx, fonts: Dictionary) -> void:
	net = p_net
	player = p_player
	sfx = p_sfx
	font = fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	var wood := Level.lambert(Color("#8a5a33"))
	face = Node3D.new()
	face.position = Vector3(0, FACE_Y, 0)
	add_child(face)
	if new_look:
		NewBoards.servers(self)
	else:
		for sx in [-1.0, 1.0]:
			_box(self, Vector3(0.12, FACE_Y + H * 0.5 + 0.15, 0.12), Vector3(sx * (W * 0.5 + 0.08), (FACE_Y + H * 0.5 + 0.15) * 0.5, -0.05), wood)
		_box(face, Vector3(W + 0.1, H + 0.1, 0.05), Vector3(0, 0, -0.06), wood)
	# V2.0: the board's face glows a little lighter at the top, with a rim
	face_mat = ShaderMaterial.new()
	var fsh := Shader.new()
	fsh.code = GameUI.PANEL_SHADER
	face_mat.shader = fsh
	face_mat.set_shader_parameter("color", NEW_FACE if new_look else FACE)
	if new_look:
		face_mat.set_shader_parameter("rim", Vector3(0.38, 0.92, 0.85))
	face_mat.set_shader_parameter("size", Vector2(W, H))
	_box(face, Vector3(W, H, 0.04), Vector3(0, 0, -0.02), face_mat)
	title = _label(face, "SERVERS", 0.0042, Vector3(0, H * 0.5 - 0.1, 0.005), Color("#ffd166"))
	status_label = _label(face, "", 0.00105, Vector3(0, H * 0.5 - 0.19, 0.005), Color("#d8fff8") if new_look else Color("#e9d9ff"))
	status_label.width = 1400
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# (build 90: on the new board the two small lines at the bottom lay on top of
	# each other and on its rim: a bit smaller, further apart, the buttons higher)
	var low := BOTTOM_Y + (0.05 if new_look else 0.0)
	net_label = _label(face, "", SMALL if new_look else 0.00085, Vector3(0, -0.512 if new_look else -H * 0.5 + 0.08, 0.005), Color("#b9a8e0") if new_look else Color("#9f8cc9"))
	pf_label = _label(face, "", SMALL if new_look else 0.00085, Vector3(0, -0.572 if new_look else -H * 0.5 + 0.03, 0.005), PlayFab.YELLOW)
	info_label = _label(face, "", 0.0021, Vector3(0, 0.03, 0.005), Color("#cbb8f0"))
	info_label.width = 700
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for i in range(ROWS):
		_button("r%d" % i, "", Vector3(0, ROW_Y[i], 0), Vector2(1.5, 0.12), Color("#74c0fc"))
	for r in range(KEYS.size()):
		for c in range(3):
			var k: String = KEYS[r][c]
			var col := Color("#51cf66") if k == "OK" else (Color("#ff9f43") if k == "DEL" else Color("#f1e8ff"))
			_button("k" + k, k, Vector3((c - 1) * 0.36, 0.27 - r * 0.14, 0), Vector2(0.32, 0.12), col)
	_button("host", "HOST", Vector3(-0.6, low, 0), Vector2(0.36, 0.14), Color("#51cf66"))
	_button("private", "PRIVATE", Vector3(-0.2, low, 0), Vector2(0.36, 0.14), Color("#c59bff"))
	_button("code", "CODE", Vector3(0.2, low, 0), Vector2(0.36, 0.14), Color("#ffd166"))
	_button("back", "BACK", Vector3(0.2, low, 0), Vector2(0.36, 0.14), Color("#ffd166"))
	_button("leave", "LEAVE", Vector3(0.6, low, 0), Vector2(0.36, 0.14), Color("#ff6b6b"))
	# the owner can always unban themselves
	_button("unban", "UNBAN", Vector3(0, low, 0), Vector2(0.36, 0.14), Color("#ffd43b"))
	_button("voice", "VOICE ON", Vector3(0.72, H * 0.5 - 0.075, 0), Vector2(0.24, 0.09), Color("#51cf66"))
	net.changed.connect(refresh)
	net.rooms_changed.connect(refresh)
	refresh()


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _label(parent: Node3D, text: String, pix: float, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	parent.add_child(l)
	return l


func _button(id: String, text: String, pos: Vector3, size: Vector2, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(size.x, size.y, BTN_D)
	mesh.mesh = bx
	var mat := ShaderMaterial.new()
	mat.shader = btn_shader
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("color", color)
	mesh.material_override = mat
	mesh.position = pos + Vector3(0, 0, BTN_D * 0.5)
	face.add_child(mesh)
	var label := Label3D.new()
	label.font = font
	label.font_size = 64
	label.modulate = INK
	label.outline_size = 0
	label.position = Vector3(0, 0, BTN_D * 0.5 + 0.003)
	label.pixel_size = minf(size.y * 0.42 / 64.0, 0.0028)
	label.text = text
	mesh.add_child(label)
	buttons[id] = {"mesh": mesh, "mat": mat, "label": label, "x": pos.x, "y": pos.y, "w": size.x, "h": size.y,
		"z": mesh.position.z, "inside": [false, false], "cool": 0.0, "down_until": 0.0}


func _show(id: String, on: bool) -> void:
	buttons[id]["mesh"].visible = on


## Redraw everything from the room state.
func refresh() -> void:
	# banned: a red screen with the time left (counting down), and nothing else
	var roles: Roles = net.main.roles
	var left := roles.ban_left()
	info_label.pixel_size = 0.0021
	info_label.position.y = 0.03
	face_mat.set_shader_parameter("color", Color("#4a0b10") if left > 0.0 else (NEW_FACE if new_look else FACE))
	if left > 0.0:
		for id in buttons:
			_show(id, false)
		# (build 77: the DEVELOPERs and CO-DEVELOPERs can lift their own too)
		_show("unban", roles.can_unban_self())
		# (build 81) the reason and the time left
		title.text = "You have been banned"
		title.pixel_size = 0.0021
		title.modulate = Color("#ff6b6b")
		status_label.text = ""
		net_label.text = ""
		var why := roles.ban_reason()
		# (a bit smaller and lower than usual, under the title)
		info_label.pixel_size = 0.0018
		info_label.position.y = -0.01
		info_label.text = "You can not play until the ban expires\n\nReason: %s\nTime: %s" % [why if why != "" else "not given", Roles.fmt_left(left)]
		return
	if broken:
		for id in buttons:
			_show(id, false)
		face_mat.set_shader_parameter("color", Color("#1a0404"))
		title.text = "ERROR"
		title.pixel_size = 0.0042
		title.modulate = Color("#ff2a2a")
		status_label.text = ""
		net_label.text = ""
		info_label.text = ""
		if pf_label:
			pf_label.text = ""
		return
	title.text = "SERVERS"
	title.pixel_size = 0.0034 if new_look else 0.0042
	title.position.y = H * 0.5 - (0.115 if new_look else 0.1)
	status_label.position.y = H * 0.5 - (0.225 if new_look else 0.19)
	title.modulate = Color("#ffd166")
	var online := net.in_room()
	var busy := net.mode == Net.JOINING or (net.mode == Net.HOSTING and not online)
	var coding := view == "code" and not online and not busy
	for id in buttons:
		_show(id, false)
	for k in ["host", "private", "code"]:
		_show(k, not online and not busy and not coding)
	var vc = net.main.voice
	if vc:
		_show("voice", true)
		# (V2.5) VOICE ON, MIC OFF (you hear everyone, nobody hears you), VOICE OFF
		buttons["voice"]["label"].text = ("VOICE ON" if vc.mic_on else "MIC OFF") if vc.on else "VOICE OFF"
		buttons["voice"]["mat"].set_shader_parameter("color", (Color("#51cf66") if vc.mic_on else Color("#ffd43b")) if vc.on else Color("#9e9aa8"))
	_show("back", coding)
	_show("leave", online)
	info_label.text = ""
	net_label.text = ""
	if net.unavailable != "":
		for id in buttons:
			_show(id, false)
		status_label.text = ""
		info_label.text = net.unavailable
		return
	if coding:
		for r in KEYS:
			for k in r:
				_show("k" + k, true)
		var shown := typed
		while shown.length() < 4:
			shown += "_"
		status_label.text = "Type your friend's room code:   " + " ".join(shown.split(""))
		return
	if online:
		var names := []
		for s in net.players:
			var p: Dictionary = net.players[s]
			var tag := " (host)" if s == 0 else ""
			if p.get("away", false) or p.get("afk", false):
				tag += " (away)"
			elif p.get("wardrobe", false):
				tag += " (In wardrobe)"
			names.append(str(p.get("name", "?")) + tag + (" (you)" if s == net.my_slot else ""))
		info_label.text = "\n".join(names)
		var line := ("Hosting " if net.mode == Net.HOSTING else ("Watching " if net.watching else "In ")) + net.room_name + "  ·  %d/%d" % [net.players.size(), Net.MAX_PLAYERS]
		if net.mode == Net.HOSTING and net.private_room:
			line += "  ·  CODE " + net.code
		var ping := net.ping_ms()
		if ping >= 0:
			line += "  ·  ping %d ms" % ping
		status_label.text = line
		return
	if busy:
		status_label.text = net.status
		return
	var list := net.room_list()
	for i in range(ROWS):
		row_rooms[i] = ""
		if i < list.size():
			var id: String = list[i][0]
			var r: Dictionary = list[i][1]
			row_rooms[i] = id
			var full := int(r["n"]) >= int(r["max"])
			var mode_txt: String = r["mode"] + (" (playing)" if str(r.get("st", "")) != "" else "")
			var lab := "%s  ·  %s  ·  %d/%d" % [r["name"], mode_txt, r["n"], r["max"]]
			if not Net.same_version(r["v"]):
				lab += "  ·  other map" if Net.other_map(r["v"]) else "  ·  other version"
			elif full:
				lab += "  ·  FULL"
			buttons["r%d" % i]["label"].text = lab
			buttons["r%d" % i]["label"].pixel_size = minf(0.12 * 0.42 / 64.0, 1.4 / maxf(font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0))
			_show("r%d" % i, true)
	if list.is_empty():
		info_label.text = "No rooms open right now.\nPress HOST to open yours!" if net.online_ok() else "Connecting..."
	status_label.text = "Poke a room to join it, or HOST your own." if net.online_ok() else "Connecting to the message boards..."
	net_label.text = {"checking": "Checking your network...", "ok": "Network: direct connections should work",
		"strict": "Network: might block direct connections", "blocked": "Network: can't reach the internet"}.get(net.nat, "")
	# (which multiplayer version this game is: only the same one plays together)
	net_label.text += ("  ·  " if net_label.text != "" else "") + "Multiplayer v" + Net.PROTO


## The PlayFab line (a long one gets smaller to fit the board).
func show_playfab() -> void:
	pf_label.text = playfab.board_text()
	pf_label.modulate = playfab.board_color()
	var tw := font.get_string_size(pf_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pf_label.font_size).x
	pf_label.pixel_size = minf(SMALL if new_look else 0.00085, (W - (0.2 if new_look else 0.12)) / maxf(tw, 1.0))


func update(dt: float, now: float) -> void:
	clock = now
	if now >= refresh_at:
		refresh_at = now + 0.5
		refresh()
		if playfab:
			show_playfab()
	var inv := face.global_transform.affine_inverse()
	for hi in range(2):
		var hp: Vector3 = fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos
		var lp: Vector3 = inv * hp
		for id in buttons:
			var b: Dictionary = buttons[id]
			var mesh: MeshInstance3D = b["mesh"]
			var inside: bool = mesh.visible and absf(lp.x - b["x"]) < b["w"] * 0.5 + 0.02 and absf(lp.y - b["y"]) < b["h"] * 0.5 + 0.02 \
				and lp.z < BTN_D + VRPlayer.HAND_R + 0.015 and lp.z > -0.1
			# a press swaps buttons around (CODE -> BACK in the same spot, OK ->
			# room rows): ones that appear under your hand wait until it leaves
			if inside and not b["inside"][hi] and now > b["cool"] and now > cool_all:
				b["cool"] = now + 0.35
				b["down_until"] = now + 0.15
				cool_all = now + 0.4
				press(id, hi)
			b["inside"][hi] = inside
	for id in buttons:
		var b: Dictionary = buttons[id]
		var mesh: MeshInstance3D = b["mesh"]
		GameUI.light(b, now < b["down_until"])
		var target: float = b["z"] - 0.025 if now < b["down_until"] else b["z"]
		mesh.position.z += (target - mesh.position.z) * (1.0 - exp(-30.0 * dt))


## how many buttons have been pressed (a computer click stops reaching at one)
var presses := 0
## broken (the DEATH dream, and DEATH for good): ERROR, no buttons, no going online
var broken := false


func press(id: String, hand := 1) -> void:
	presses += 1
	sfx.click(face.global_position)
	if fake_hands.is_empty():
		player.haptic(player.hands[hand], 0.5, 0.04)
	match id:
		"host":
			net.host_room(false)
		"private":
			net.host_room(true)
		"code":
			view = "code"
			typed = ""
		"back":
			view = "list"
		"leave":
			net.leave("")
		"voice":
			net.main.cycle_voice()
		"unban":
			if net.main.roles.can_unban_self():
				net.main.roles.unban()
				net.main.ui.toast("Unbanned", Color("#ffd43b"), true)
		"kDEL":
			typed = typed.substr(0, maxi(0, typed.length() - 1))
		"kOK":
			if typed.length() == 4:
				view = "list"
				net.join_code(typed)
		_:
			if id.begins_with("k"):
				if typed.length() < 4:
					typed += id.substr(1)
			elif id.begins_with("r"):
				var room: String = row_rooms[int(id.substr(1))]
				if room != "":
					net.join_room(room)
	refresh()
