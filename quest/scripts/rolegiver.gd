class_name RoleGiver
extends Node3D
## The owner's role giver: press X and B together 5 times to open it (twice
## more to close it). It floats in front of you:
##   - everyone in your room: [color] [MORE] ID NAME
##   - MORE: PLAYER COSMETICS (what they own) or GIVE ROLE, and (build 110, the
##     developer only) SEE GUS: ON or OFF: may they see the owner's chatbot? On
##     top of their role, which stays as it is
##   - GIVE ROLE, "Roles": OWNER, CO-OWNER, MODERATOR, (V2.9.0, the developer
##     only) DEVELOPER, CO-DEVELOPER and (build 91) BETA TESTER (nobody sees
##     who has that one), Content Creator, CUSTOM ROLE (name
##     it, then pick what it can do; not a real role's name), your saved
##     custom roles, NONE (take it away)
## Their game gets a pass stamped with your secret stamp: "You got MODERATOR!
## Restart your game to receive it."
##
## On a computer the same screens show as a flat window instead (flat: see
## FlatRoleGiver); the owner's private .exe opens it with Shift+F1.
##
## Also here: the red BAN button at the right of other players' name tags,
## for the owners. BAN asks how long (typed like 7d or 2h 30m) and (build 81)
## why: Swearing, Toxicity, Cheating or Harassment; the BAN button is gray and
## does nothing until a reason is picked. Then their
## game closes, and they can't play multiplayer until it runs out (online or
## offline, by the internet's clock).

const W := 0.64
const H := 0.5
const BTN_D := 0.02
const COMBO_OPEN := 5
const COMBO_CLOSE := 2
const COMBO_WINDOW := 4.0
const KB_ROWS := ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
const INK := Color("#2a1640")
const BAN_RED := Color("#ff4d4d")
const NAMES := {"horns": "Horns", "cap": "Cap", "tuft": "Tuft", "leaf": "Leaf", "bow": "Bow", "antenna": "Antenna",
	"santa": "Christmas hat", "candycane": "Candy cane", "xmas_badge": "Christmas badge", "owner_badge": "OWNER badge",
	"role_badge": "Role badge", "nametag": "Nametag", "role_hat": "Role cap", "og_badge": "OG badge"}

var main
var player: VRPlayer
var net: Net
var roles: Roles
var sfx: Sfx
var font: Font
var btn_shader: Shader
var panel: Node3D
var holder: Node3D
var title: Label3D
var info: Label3D
var buttons: Array = []
var open := false
var screen := "list"
var target := -1
var typed := ""
## (build 81) the BAN screen's reason ("" none picked yet)
var ban_reason := ""
var perms := {"test": true, "badge": true, "tag": true}
var combo_times: Array = []
## on a computer: no floating panel, the flat window shows it (FlatRoleGiver)
var flat := false
## counts every change of screen (the flat window redraws when it moves)
var version := 0
var both_was := false
var clock := 0.0
var cool_all := 0.0
var presses := 0
var list_sig := ""
## BAN buttons on other players' name tags: slot -> {mesh, inside, cool}
var ban_btns := {}
## for the self-test: X/B held ({"x": true, "b": true}) and hand positions
var fake := {}
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player
	net = main.net
	roles = main.roles
	sfx = main.sfx
	font = main.fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	panel = Node3D.new()
	panel.top_level = true
	panel.visible = false
	add_child(panel)
	var bg := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W, H, 0.012)
	bg.mesh = bm
	bg.material_override = Level.unshaded(Color("#1c1034"))
	bg.position.z = -0.008
	panel.add_child(bg)
	var rim := MeshInstance3D.new()
	var rmesh := BoxMesh.new()
	rmesh.size = Vector3(W + 0.016, H + 0.016, 0.01)
	rim.mesh = rmesh
	rim.material_override = Level.unshaded(Color("#ffd43b"))
	rim.position.z = -0.012
	panel.add_child(rim)
	title = _label(panel, "", 0.0009, Vector3(0, H / 2.0 - 0.035, 0.002), Color("#ffd166"))
	info = _label(panel, "", 0.00055, Vector3(0, 0.04, 0.002), Color("#e9d9ff"))
	info.width = 1000
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holder = Node3D.new()
	panel.add_child(holder)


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


# ============================================================ open / close

func _xb() -> bool:
	if fake.has("x"):
		return bool(fake["x"]) and bool(fake.get("b", false))
	var l: XRController3D = player.hands[0].controller
	var r: XRController3D = player.hands[1].controller
	return l != null and r != null and l.is_button_pressed(&"ax_button") and r.is_button_pressed(&"by_button")


func set_open(v: bool) -> void:
	open = v
	version += 1
	panel.visible = v and not flat
	if v:
		# a little in front of you, at chest height, facing you
		var f := player.head_basis * Vector3(0, 0, -1)
		f.y = 0.0
		f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
		var at := player.head + f * 0.5 + Vector3(0, -0.18, 0)
		# its front (+Z, where the buttons stick out) toward you
		panel.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), at)
		sfx.click(at)


## The owner's role giver, on the list of players.
func open_giver() -> void:
	target = -1
	_show("list")
	set_open(true)


## BAN (from a name tag): how long?
func open_ban(slot: int) -> void:
	if not roles.can("ban") or not net.players.has(slot):
		return
	target = slot
	typed = ""
	ban_reason = ""
	_show("ban")
	set_open(true)


# ================================================================= screens

func _clear() -> void:
	for b in buttons:
		(b["mesh"] as Node).queue_free()
	buttons.clear()
	for c in holder.get_children():
		c.queue_free()


func _btn(id: String, text: String, x: float, y: float, w: float, h: float, color: Color) -> Dictionary:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(w, h, BTN_D)
	mesh.mesh = bx
	var mat := ShaderMaterial.new()
	mat.shader = btn_shader
	mat.set_shader_parameter("size", Vector2(w, h))
	mat.set_shader_parameter("color", color)
	mesh.material_override = mat
	mesh.position = Vector3(x, y, BTN_D * 0.5)
	panel.add_child(mesh)
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.modulate = INK
	l.outline_size = 0
	l.text = text
	l.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	l.pixel_size = minf(h * 0.5 / 64.0, w * 0.82 / maxf(tw, 1.0))
	mesh.add_child(l)
	var b := {"id": id, "x": x, "y": y, "w": w, "h": h, "mesh": mesh, "mat": mat, "label": l, "inside": [false, false], "cool": 0.0}
	buttons.append(b)
	return b


## A line of text; with max_w it shrinks to fit that wide (meters).
func _text(text: String, x: float, y: float, pix: float, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, max_w := 0.0) -> Label3D:
	if max_w > 0.0:
		var w64 := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		if w64 * pix > max_w:
			pix = max_w / maxf(w64, 1.0)
	var l := _label(holder, text, pix, Vector3(x, y, 0.002), color)
	l.horizontal_alignment = align
	return l


func _target_name() -> String:
	return str(net.players.get(target, {}).get("name", "?"))

# pickles:Spirit be has anger issues. So if he does a defending thing like
# I will block you or something just know he has anger issues and it could
# be bad and I don't know what you could do cuz he has a manager that can
# have access to the files could be dangerous but I don't think it that bad.
# I rather not have it in the new moderation group. I rather have it here
# and this chat. So just tell me if anything happens

func _show(s: String) -> void:
	screen = s
	version += 1
	_clear()
	info.text = ""
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector3(0, H / 2.0 - 0.035, 0.002)
	var top := H / 2.0 - 0.085
	match s:
		"list":
			title.text = "ROLE GIVER"
			var rows := 0
			for slot in net.players:
				if slot == net.my_slot or rows >= 7:
					continue
				var p: Dictionary = net.players[slot]
				var y := top - rows * 0.052
				var sw := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(0.03, 0.03, 0.01)
				sw.mesh = sm
				sw.material_override = Level.unshaded(VRPlayer.COLORS[posmod(int(p.get("color", 0)), VRPlayer.COLORS.size())])
				sw.position = Vector3(-W / 2.0 + 0.04, y, 0.006)
				holder.add_child(sw)
				_btn("M:%d" % slot, "MORE", -W / 2.0 + 0.12, y, 0.1, 0.042, Color("#74c0fc"))
				var pid := str(p.get("pid", ""))
				var hidden: bool = p.get("owner", false) or str(p.get("role", "")) == "OWNER"
				# the ID, then the name (each shrinks to fit its space)
				_text(pid if pid != "" else ("(owner)" if hidden else "?"), -W / 2.0 + 0.18, y, 0.0003, Color("#cbb8f0"),
					HORIZONTAL_ALIGNMENT_LEFT, 0.1 - 0.02 - (-W / 2.0 + 0.18))
				var nm := str(p.get("name", "?"))
				var rl := str(p.get("role", ""))
				_text(nm + ("  · " + rl if rl != "" else ""), 0.1, y, 0.00042, Color("#fff7ec"), HORIZONTAL_ALIGNMENT_LEFT, W / 2.0 - 0.02 - 0.1)
				rows += 1
			if rows == 0:
				info.text = "Host or join a room to give roles." if not net.in_room() else "Nobody else is in your room yet."
			_btn("CLOSE", "CLOSE", 0, -H / 2.0 + 0.045, 0.2, 0.055, Color("#ff6b6b"))
		"more":
			title.text = _target_name()
			var dev := roles.is_developer
			_btn("COS", "PLAYER COSMETICS", 0, 0.11 if dev else 0.08, 0.36, 0.07, Color("#ffd166"))
			_btn("GIVE", "GIVE ROLE", 0, 0.015 if dev else -0.02, 0.36, 0.07, Color("#7bed9f"))
			if dev:
				var on := roles.sees_gus(str(net.players.get(target, {}).get("pid", "")))
				_btn("GUS", "SEE GUS: " + ("ON" if on else "OFF"), 0, -0.08, 0.36, 0.07, Roles.ROLE_INFO["GUS"]["color"] if on else Color("#6c6680"))
			_btn("BACK", "BACK", 0, -H / 2.0 + 0.045, 0.2, 0.055, Color("#b197fc"))
		"cos":
			title.text = _target_name() + "'S COSMETICS"
			var names := []
			for id in net.players.get(target, {}).get("owned", []):
				names.append(NAMES.get(str(id), str(id)))
			info.text = ", ".join(names) if not names.is_empty() else "Nothing yet."
			_btn("BACK", "BACK", 0, -H / 2.0 + 0.045, 0.2, 0.055, Color("#b197fc"))
		"roles":
			title.text = "Roles"
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			title.position = Vector3(-W / 2.0 + 0.03, H / 2.0 - 0.035, 0.002)
			var list := [["G:OWNER", "OWNER", Roles.ROLE_INFO["OWNER"]["color"]], ["G:CO-OWNER", "CO-OWNER", Roles.ROLE_INFO["CO-OWNER"]["color"]],
				["G:MODERATOR", "MODERATOR", Roles.ROLE_INFO["MODERATOR"]["color"]]]
			# (V2.9.0) only the developer sees (and gives) DEVELOPER and CO-DEVELOPER
			if roles.is_developer:
				list.append(["G:DEVELOPER", "DEVELOPER", Roles.ROLE_INFO["DEVELOPER"]["color"]])
				list.append(["G:CO-DEVELOPER", "CO-DEVELOPER", Roles.ROLE_INFO["CO-DEVELOPER"]["color"]])
				# (build 91) and BETA TESTER
				list.append(["G:BETA TESTER", "BETA TESTER", Roles.ROLE_INFO["BETA TESTER"]["color"]])
			# Content Creator: green (5 likes, 100 views) and red (15 likes, 500 views)
			for r in ["CONTENT CREATOR", "CONTENT CREATOR+"]:
				list.append(["G:" + r, "CC (%s)" % Roles.ROLE_INFO[r]["need"], Roles.ROLE_INFO[r]["color"]])
			list.append(["CUSTOM", "CUSTOM ROLE", Roles.CUSTOM_COLOR])
			for i in range(roles.customs.size()):
				list.append(["C:%d" % i, str(roles.customs[i].get("name", "?")), Roles.CUSTOM_COLOR])
			list.append(["G:NONE", "NONE", Color("#9e9aa8")])
			for i in range(list.size()):
				var col := i % 2
				var row := i / 2
				_btn(list[i][0], list[i][1], -0.15 + col * 0.3, top - 0.01 - row * 0.068, 0.27, 0.056, list[i][2])
			_btn("BACK", "BACK", 0, -H / 2.0 + 0.045, 0.2, 0.055, Color("#b197fc"))
		"cname":
			title.text = "Role name"
			_text(typed + "_", 0, top - 0.005, 0.0008, Color("#fff7ec"), HORIZONTAL_ALIGNMENT_CENTER)
			for r in range(KB_ROWS.size()):
				var row: String = KB_ROWS[r]
				for c in range(row.length()):
					_btn("K:" + row[c], row[c], (c - (row.length() - 1) / 2.0) * 0.056, top - 0.07 - r * 0.056, 0.05, 0.05, Color("#e9d9ff"))
			_btn("DEL", "DEL", 0.21, top - 0.07 - 3 * 0.056, 0.09, 0.05, Color("#ffa94d"))
			_btn("SUBMIT", "SUBMIT", 0.12, -H / 2.0 + 0.045, 0.2, 0.055, Color("#51cf66"))
			_btn("BACK", "BACK", -0.12, -H / 2.0 + 0.045, 0.2, 0.055, Color("#b197fc"))
		"cperms":
			title.text = typed + " CAN..."
			var opts := [["P:test", "TEST INFO OPEN"], ["P:badge", "GET BADGE"], ["P:tag", "GET NAMETAG"]]
			for i in range(opts.size()):
				var on: bool = perms.get(opts[i][0].substr(2), false)
				_btn(opts[i][0], opts[i][1] + (": ON" if on else ": OFF"), 0, top - 0.01 - i * 0.07, 0.44, 0.058,
					Color("#7bed9f") if on else Color("#6c6680"))
			_btn("P:ban", "BAN OPTIONS: COMING LATER", 0, top - 0.01 - 3 * 0.07, 0.44, 0.058, Color("#3e3a4a"))
			_btn("GIVE_CUSTOM", "GIVE ROLE", 0.12, -H / 2.0 + 0.045, 0.2, 0.055, Color("#4dabf7"))
			_btn("BACK", "BACK", -0.12, -H / 2.0 + 0.045, 0.2, 0.055, Color("#b197fc"))
		"ban":
			title.text = "BAN " + _target_name()
			_text("How long?  " + (typed if typed != "" else "_"), 0, top - 0.005, 0.0007, Color("#fff7ec"), HORIZONTAL_ALIGNMENT_CENTER)
			var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "y", "mo", "d", "h", "m", "s"]
			for i in range(keys.size()):
				var col := i % 6
				var row := i / 6
				_btn("B:" + keys[i], keys[i], -0.2 + col * 0.08, top - 0.075 - row * 0.065, 0.07, 0.055,
					Color("#ffd166") if i >= 10 else Color("#e9d9ff"))
			_btn("DEL", "DEL", 0.17, top - 0.075 - 2 * 0.065, 0.13, 0.055, Color("#ffa94d"))
			info.text = ""
			# (build 81) why: one has to be picked
			for i in range(Roles.BAN_REASONS.size()):
				var on: bool = ban_reason == Roles.BAN_REASONS[i]
				_btn("R:%d" % i, Roles.BAN_REASONS[i], -0.155 + (i % 2) * 0.31, -0.095 - (i / 2) * 0.052, 0.3, 0.044,
					Color("#ff8787") if on else Color("#6c6680"))
			# BAN: gray (and nothing happens) until a reason is picked
			_btn("SUBMIT", "BAN", 0.12, -H / 2.0 + 0.045, 0.2, 0.055, BAN_RED if ban_reason != "" else Color("#7a7585"))
			_btn("CANCEL", "CANCEL", -0.12, -H / 2.0 + 0.045, 0.2, 0.055, Color("#b197fc"))


# ================================================================= presses

func press(id: String) -> void:
	presses += 1
	sfx.click(panel.global_position)
	if id.begins_with("M:"):
		target = int(id.substr(2))
		_show("more")
		return
	if id.begins_with("K:"):
		if typed.length() < 14:
			typed += id.substr(2)
		_show("cname")
		return
	if id.begins_with("B:"):
		var k := id.substr(2)
		# a unit after a number: a space after it, ready for the next one
		typed = (typed + k + (" " if k.length() > 1 or not k.is_valid_int() else "")).substr(0, 24)
		_show("ban")
		return
	if id.begins_with("R:"):
		var ri := int(id.substr(2))
		if ri >= 0 and ri < Roles.BAN_REASONS.size():
			ban_reason = Roles.BAN_REASONS[ri]
		_show("ban")
		return
	if id.begins_with("P:"):
		var k := id.substr(2)
		if k != "ban":
			perms[k] = not bool(perms.get(k, false))
		_show("cperms")
		return
	if id.begins_with("G:"):
		_give(id.substr(2), "", {})
		return
	if id.begins_with("C:"):
		var c: Dictionary = roles.customs[int(id.substr(2))]
		_give("CUSTOM", str(c.get("name", "ROLE")), c.get("perms", {}))
		return
	match id:
		"CLOSE":
			set_open(false)
		"BACK":
			_show({"more": "list", "cos": "more", "roles": "more", "cname": "roles", "cperms": "cname"}.get(screen, "list"))
		"CANCEL":
			set_open(false)
		"COS":
			_show("cos")
		"GIVE":
			_show("roles")
		"GUS":
			_switch_gus()
		"CUSTOM":
			typed = ""
			perms = {"test": true, "badge": true, "tag": true}
			_show("cname")
		"DEL":
			typed = typed.strip_edges().left(-1) if screen == "cname" else _del_ban(typed)
			_show(screen)
		"SUBMIT":
			if screen == "cname":
				if typed.strip_edges() == "":
					main.ui.toast("Type the role's name first", Color("#ffa94d"))
					return
				# (V2.9.0) not a real role's name (a custom role can't pass as one)
				if Roles.is_real_name(typed):
					main.ui.toast("That's a real role's name: pick another", Color("#ffa94d"))
					return
				_show("cperms")
			elif screen == "ban":
				_ban()
		"GIVE_CUSTOM":
			_give("CUSTOM", typed.strip_edges(), perms.duplicate())


## Take the last number or unit back off "2h 30m".
static func _del_ban(t: String) -> String:
	var s := t.strip_edges()
	if s.ends_with("mo"):
		return s.left(-2)
	return s.left(-1)


func _give(r: String, custom_name: String, custom_perms: Dictionary) -> void:
	if not roles.can_give() or not net.players.has(target):
		return
	# (V2.9.0) only the developer gives DEVELOPER and CO-DEVELOPER
	if Roles.only_dev_gives(r) and not roles.is_developer:
		return
	var p: Dictionary = net.players[target]
	var pid := str(p.get("pid", ""))
	if pid == "":
		main.ui.toast("They're the owner already", Color("#ffd166"))
		return
	# (V2.9.1) an owner (like PICKLES) has every other role's things already:
	# only DEVELOPER and CO-DEVELOPER (or none) change anything for them
	if bool(p.get("owner", false)) and r != "NONE" and not Roles.is_dev_role(r):
		main.ui.toast("They're an owner: only DEVELOPER or CO-DEVELOPER changes anything", Color("#ffd166"))
		return
	var msg := {"t": "role"}
	if r == "NONE":
		msg["k"] = roles.make_revoke(pid)
	else:
		msg["k"] = roles.make_pass(pid, r, custom_name, custom_perms)
		if r == "CUSTOM":
			roles.save_custom(custom_name, custom_perms)
	net.send_direct(target, msg)
	var what := "no role" if r == "NONE" else (custom_name if r == "CUSTOM" else Roles.display({"role": r}))
	print("Role given: " + what)
	main.ui.toast("Gave %s to %s" % [what, str(p.get("name", "?"))], Color("#7bed9f"), true)
	_show("list")


## (build 110) SEE GUS on or off for them. Their role isn't touched.
func _switch_gus() -> void:
	if not roles.is_developer or not net.players.has(target):
		return
	var p: Dictionary = net.players[target]
	var pid := str(p.get("pid", ""))
	if pid == "":
		main.ui.toast("Their ID isn't here yet: try again in a moment", Color("#ffa94d"))
		return
	if Roles.is_main_owner_id(pid):
		main.ui.toast("That's you: you see GUS anyway", Color("#ffd166"))
		return
	var on := not roles.sees_gus(pid)
	net.send_direct(target, {"t": "role", "k": roles.make_gus(pid, on)})
	roles.set_sees_gus(pid, on)
	print("GUS: %s for %s" % ["on" if on else "off", str(p.get("name", "?"))])
	main.ui.toast("%s can see GUS now" % str(p.get("name", "?")) if on else "%s can't see GUS any more" % str(p.get("name", "?")), Color("#7bed9f"), true)
	_show("more")


func _ban() -> void:
	# (build 81) no reason picked: BAN is gray and does nothing
	if ban_reason == "":
		return
	var secs := Roles.parse_duration(typed)
	if secs <= 0:
		main.ui.toast("Type how long, like 7d or 2h 30m", Color("#ffa94d"))
		return
	if not net.players.has(target) or not roles.can("ban"):
		return
	var p: Dictionary = net.players[target]
	var stamp := roles.make_ban(str(p.get("pid", "")), secs, {}, ban_reason)
	net.send_direct(target, {"t": "ban", "k": stamp})
	# (build 77) and on the message boards: the Developer menu's Bans tab
	# lists them, with UNBAN
	net.tell_ban(str(p.get("pid", "")), Net.clean_name(str(p.get("name", "?"))), stamp)
	main.ui.toast("Banned %s for %s (%s)" % [str(p.get("name", "?")), Roles.fmt_left(secs), ban_reason], BAN_RED, true)
	set_open(false)


# ============================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	# X + B five times: the owner's role giver (twice more: close)
	var both := _xb()
	if both and not both_was:
		combo_times.append(now)
	both_was = both
	while not combo_times.is_empty() and now - float(combo_times[0]) > COMBO_WINDOW:
		combo_times.pop_front()
	if not open and combo_times.size() >= COMBO_OPEN and roles.can_give():
		combo_times.clear()
		open_giver()
	elif open and combo_times.size() >= COMBO_CLOSE:
		combo_times.clear()
		set_open(false)
	if open:
		if screen == "list":
			# people come and go (redrawn only when that changes, never under your hand)
			var sig := ""
			for slot in net.players:
				var p: Dictionary = net.players[slot]
				sig += "%d:%s:%s:%s," % [slot, p.get("name", ""), p.get("role", ""), p.get("pid", "")]
			if sig != list_sig:
				list_sig = sig
				_show("list")
		if not flat:
			_pokes(now)
	_ban_buttons(now)


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


func _pokes(now: float) -> void:
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var lp: Vector3 = inv * _hand(hi)
		for b in buttons.duplicate():
			var inside: bool = absf(lp.x - b["x"]) < b["w"] * 0.5 + 0.01 and absf(lp.y - b["y"]) < b["h"] * 0.5 + 0.01 \
				and lp.z < BTN_D + VRPlayer.HAND_R + 0.012 and lp.z > -0.08
			if inside and not b["inside"][hi] and now > cool_all:
				cool_all = now + 0.35
				b["inside"][hi] = true
				press(str(b["id"]))
				return
			b["inside"][hi] = inside


## The red BAN buttons: on other players' rows on the scoreboard (the right
## end), for the owner and CO-OWNERs only.
func _ban_buttons(now: float) -> void:
	var show_them := net.in_room() and roles.can("ban")
	for s in ban_btns.keys():
		if not show_them or not net.avatars.has(s):
			(ban_btns[s]["mesh"] as Node).queue_free()
			ban_btns.erase(s)
	if not show_them:
		return
	var ui: GameUI = main.ui
	for s in net.avatars:
		var a: RemoteAvatar = net.avatars[s]
		if not is_instance_valid(a) or a.dissolving >= 0.0:
			continue
		if not ban_btns.has(s):
			ban_btns[s] = _make_ban_btn()
		var bb: Dictionary = ban_btns[s]
		var mesh: MeshInstance3D = bb["mesh"]
		mesh.visible = ui.on_board(a)
		if not mesh.visible:
			continue
		mesh.global_transform = ui.row_button(a, 0)
		var at := mesh.global_position
		# poke it
		var inv := mesh.global_transform.affine_inverse()
		for hi in range(2):
			var lp: Vector3 = inv * _hand(hi)
			var inside := absf(lp.x) < GameUI.ROW_BTN.x * 0.5 and absf(lp.y) < GameUI.ROW_BTN.y * 0.5 \
				and lp.z < 0.01 + VRPlayer.HAND_R + 0.01 and lp.z > -0.08
			if inside and not bb["inside"][hi] and now > float(bb["cool"]) and not open:
				bb["cool"] = now + 0.6
				sfx.click(at)
				open_ban(s)
			bb["inside"][hi] = inside


func _make_ban_btn() -> Dictionary:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(GameUI.ROW_BTN.x, GameUI.ROW_BTN.y, 0.02)
	mesh.mesh = bx
	var mat := ShaderMaterial.new()
	mat.shader = btn_shader
	mat.set_shader_parameter("size", GameUI.ROW_BTN)
	mat.set_shader_parameter("color", BAN_RED)
	mesh.material_override = mat
	mesh.top_level = true
	add_child(mesh)
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.modulate = Color.WHITE
	l.outline_size = 6
	l.outline_modulate = Color(0.3, 0, 0)
	l.text = "BAN"
	# (build 84) as big as the button takes: small, it read like "GAN"
	l.pixel_size = GameUI.ROW_BTN.x * 0.86 / maxf(1.0, font.get_string_size("BAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
	l.position = Vector3(0, 0, 0.012)
	mesh.add_child(l)
	return {"mesh": mesh, "inside": [false, false], "cool": 0.0}
