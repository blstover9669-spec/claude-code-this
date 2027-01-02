class_name PcLogin
extends Node3D
## (build 119) The account from your Quest on your computer: the same ID, name,
## Shrooms, hats and role. No password:
##   on the Quest: menu button, PC LOGIN, GET A CODE: 8 letters and numbers
##                 that work once, for 30 minutes
##   on the PC:    the same tab is called LOG IN there, and the first time the
##                 game opens it asks by itself. Type the code (on the keyboard
##                 or with your hands), and the game opens again as you. LOG OUT
##                 is there too, and whoever played on that PC before is back.
## How it works: the Quest locks its stamp (Identity) with the code and leaves
## it on its own PlayFab account; PlayFab finds that account by a number made
## from the code (the headset can be off by then). Nobody hears the code itself,
## and trying one is a big piece of work (stretch), so guessing gets nowhere.
## Whoever has the code has the account: the page says so in red.
## What you have is one save for both games from then on (OnlineSave).

## no vowels (so a code's never a word) and nothing that looks like another one
const LETTERS := "23456789BCDFGHJKLMNPQRSTVWXZ"
const LEN := 8
## how long a code works, and how often the Quest looks if it's been used (seconds)
const LIFE := 1800.0
const LOOK := 6.0
const SALT := "shroom scramble pc login 1|"
## how much work one try is (megabytes to chew through)
static var work := 256

const TAB_QUEST := "PC LOGIN"
const TAB_PC := "LOG IN"
const SAYS := {
	"": "",
	"making": "Making a code...",
	"used": "Your PC is logged in!",
	"over": "That code is over: get a new one.",
	"offline": "No internet. Try again.",
	"checking": "One moment...",
	"wrong": "That code doesn't work. Get a new one on your Quest.",
	"old": "That code is too old. Get a new one on your Quest.",
	"banned": "This account is banned.",
	"failed": "That didn't work. Get a new code on your Quest.",
	"in": "You're in! The game opens again...",
	"out": "Logged out! The game opens again...",
}

const PANEL := Color("#1c1034")
const RIM := Color("#7bdff2")
const KEY_COL := Color("#3a2a5c")
const TEXT := Color("#fff7ec")
const DIM := Color("#cbb8f0")
const HEAD := Color("#ffd166")
const RED := Color("#ff6b6b")
const GREEN := Color("#2f9e44")
## the PC's panel, and where its keys are
const W := 0.68
const H := 0.60
const KEY := Vector2(0.053, 0.048)
const STEP := Vector2(0.060, 0.055)
const ROWS := ["23456789", "BCDFGHJKLM", "NPQRSTVWXZ"]
const ROW_Y := -0.045
const BTN_Y := -0.235
const BTN := Vector2(0.2, 0.056)
## the page in the menu: its button
const PAGE_BTN := Vector2(0.26, 0.06)
const PAGE_BTN_Y := -0.197

var main
var player: VRPlayer
var state := ""
var working := false
## (Quest) the code that works now, and when it's over (this game's own clock)
var code := ""
var over_at := 0
var look_at := 0.0
## an old code of this account that still has to go (when: this game's clock)
var old_over_at := -1
## (PC) the panel: is it open, what's typed, and whose account it was
var open := false
var typed := ""
var panel: Node3D
var boxes: Array = []
var keys: Array = []
var says: Label3D
var who := ""
var on_key := ["", ""]
var clock := 0.0
var cool := 0.0
var wait := 0.0
## the menu's page
var page: Dictionary = {}
var page_touch_on := [false, false]
var sure_until := 0.0
## (self-test, pictures) as if it were a PC (1) or a Quest (0), ask at the start
## whatever's saved, hands to poke with, and only say that it would open again
var as_pc := -1
var force := false
var test_run := false
var fake_hands: Array = []
var dry := false
var opened_again := 0


func setup(p_main) -> void:
	main = p_main
	player = main.player


# ================================================================ the code

static func new_code() -> String:
	var out := ""
	while out.length() < LEN:
		for b in Crypto.new().generate_random_bytes(16):
			# (only as many numbers as fit: every letter's as likely)
			if b < 252 and out.length() < LEN:
				out += LETTERS[b % LETTERS.length()]
	return out


static func shown(c: String) -> String:
	return c.left(4) + "-" + c.substr(4)


## Only what can be in a code.
static func clean(s: String) -> String:
	var out := ""
	for ch in s.to_upper():
		if LETTERS.contains(ch):
			out += ch
	return out.left(LEN)


## What's made from a code: slow on purpose (about a second).
static func stretch(c: String) -> String:
	var from := (SALT + c).sha256_buffer()
	var block := PackedByteArray()
	block.resize(1 << 20)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, from, from.slice(0, 16))
	block = aes.update(block)
	aes.finish()
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(from)
	for i in range(work):
		h.update(block)
	return h.finish().hex_encode()


## The number PlayFab finds the account by.
static func slot(sec: String) -> String:
	return "shroom-pc-" + ("slot|" + sec).sha256_text().left(48)


func _stretch(c: String) -> String:
	var out := [""]
	var t := WorkerThreadPool.add_task(func() -> void: out[0] = stretch(c))
	while not WorkerThreadPool.is_task_completed(t):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(t)
	return out[0]


func _say(s: String) -> void:
	state = s
	show_page()
	_show()


# ============================================================= on the Quest

func is_pc() -> bool:
	return main.steamvr if as_pc == -1 else as_pc == 1


## The menu's tab for it ("" = this copy has none).
func tab() -> String:
	if main.web or main.nonsaver or OS.has_feature("mod") or "--mod" in main.args:
		return ""
	return TAB_PC if is_pc() else TAB_QUEST


func get_code() -> void:
	if working:
		return
	working = true
	code = ""
	_say("making")
	var c := new_code()
	var sec: String = await _stretch(c)
	if await _leave(sec):
		code = c
		over_at = Time.get_ticks_msec() + int(LIFE * 1000.0)
		old_over_at = -1
		look_at = clock + LOOK
		_say("code")
	else:
		_say("offline")
	working = false


## Nothing else going on with PlayFab? (Waits a little.)
func _free() -> bool:
	var pf: PlayFab = main.playfab
	var till := Time.get_ticks_msec() + 12000
	while pf.busy and Time.get_ticks_msec() < till:
		await get_tree().process_frame
	return not pf.busy and pf.state == "in"


static func _ok(r: Dictionary) -> bool:
	return r.get("net", false) and int(r.get("code", 0)) == 200


static func _error(r: Dictionary) -> String:
	return str(PlayFab._dict(r.get("json")).get("error", ""))


## The stamp goes onto this account, locked with the code, and the account can
## be found by it. What you have goes up first, for the PC.
func _leave(sec: String) -> bool:
	var pf: PlayFab = main.playfab
	var on: OnlineSave = main.online
	if not main.identity.ready or main.identity.key == null or not main.has_saved_name or not await _free():
		return false
	pf.busy = true
	on.both = true
	on._keep_notes()
	var now := int(main.identity.now_unix())
	var me := JSON.stringify({"v": 1, "id": main.identity.id, "key": main.identity.key.save_to_string(false), "at": now})
	var good: bool = await on.share()
	if good:
		good = _ok(await pf._call("Client/UpdateUserData", {"Data": {"login": JSON.stringify({"v": 1, "at": now,
			"d": OnlineSave.lock(me, sec)})}, "Permission": "Private"}, true))
	if good and pf.pc_slot != "":
		# the last code is off now (PlayFab keeps every number an account gets
		# until it's taken off)
		good = await _unlink()
	if good:
		good = _ok(await pf._call("Client/LinkIOSDeviceID", {"DeviceId": slot(sec), "ForceLink": true}, true))
		if good:
			pf.pc_slot = slot(sec)
	pf.busy = false
	return good


func _unlink() -> bool:
	var pf: PlayFab = main.playfab
	var r: Dictionary = await pf._call("Client/UnlinkIOSDeviceID", {"DeviceId": pf.pc_slot} if pf.pc_slot != "" else {}, true)
	if _ok(r) or _error(r) in ["DeviceNotLinked", "AccountNotLinked"]:
		pf.pc_slot = ""
		return true
	return false


## A code that's over doesn't open anything any more.
func drop_code() -> void:
	if working or not await _free():
		return
	working = true
	var pf: PlayFab = main.playfab
	pf.busy = true
	if await _unlink() and _ok(await pf._call("Client/UpdateUserData", {"KeysToRemove": ["login"]}, true)):
		old_over_at = -1
		main.online.code_left = false
	else:
		old_over_at = Time.get_ticks_msec() + 60000
	pf.busy = false
	working = false


## Has the PC used it?
func _used() -> void:
	if working or main.playfab.busy or main.playfab.state != "in":
		return
	working = true
	var pf: PlayFab = main.playfab
	pf.busy = true
	var r: Dictionary = await pf._call("Client/GetUserData", {"Keys": ["login"]}, true)
	pf.busy = false
	working = false
	if code != "" and _ok(r) and not PlayFab._dict(PlayFab._dict(PlayFab._dict(r.get("json")).get("data")).get("Data")).has("login"):
		code = ""
		pf.pc_slot = ""
		_say("used")


func minutes_left() -> int:
	return maxi(0, ceili((over_at - Time.get_ticks_msec()) / 60000.0))


func _quest(now: float) -> void:
	if code != "":
		if Time.get_ticks_msec() >= over_at:
			code = ""
			old_over_at = Time.get_ticks_msec()
			_say("over")
		elif now >= look_at:
			look_at = now + LOOK
			show_page()
			_used()
		return
	# a code from before this start: it goes when its time's up
	if main.online.code_left and old_over_at < 0 and not working:
		var info = JSON.parse_string(str(PlayFab._dict(main.online.there.get("login")).get("Value", "")))
		var at := float(info.get("at", 0)) if typeof(info) == TYPE_DICTIONARY else 0.0
		old_over_at = Time.get_ticks_msec() + int(clampf(at + LIFE - main.identity.now_unix(), 0.0, LIFE) * 1000.0)
	if old_over_at >= 0 and Time.get_ticks_msec() >= old_over_at and main.playfab.state == "in" and not main.playfab.busy and not working:
		drop_code()


# ================================================================ on the PC

func use_code(c: String) -> void:
	if working:
		return
	working = true
	_say("checking")
	var sec: String = await _stretch(c)
	var s: String = await _log_in(sec)
	working = false
	typed = ""
	_say(s)
	if s == "in":
		print("Logged in with the Quest's account")
		_again()


## "in", or why not.
func _log_in(sec: String) -> String:
	var pf: PlayFab = main.playfab
	var on: OnlineSave = main.online
	var r: Dictionary = await pf._call("Client/LoginWithIOSDeviceID", {"TitleId": PlayFab.TITLE, "DeviceId": slot(sec),
		"CreateAccount": false, "InfoRequestParameters": {"GetUserData": true, "UserDataKeys": ["login"] + OnlineSave._keys("both")}})
	if not r.get("net", false):
		return "offline"
	if not _ok(r):
		return {"AccountNotFound": "wrong", "AccountBanned": "banned"}.get(_error(r), "offline")
	var data := PlayFab._dict(PlayFab._dict(r.get("json")).get("data"))
	var t := str(data.get("SessionTicket", ""))
	var ud := PlayFab._dict(PlayFab._dict(data.get("InfoResultPayload")).get("UserData"))
	var info = JSON.parse_string(str(PlayFab._dict(ud.get("login")).get("Value", "")))
	var inside := OnlineSave.unlock(str(info.get("d", "")), sec) if typeof(info) == TYPE_DICTIONARY else ""
	var d = JSON.parse_string(inside) if inside != "" else null
	if typeof(d) != TYPE_DICTIONARY:
		# (an older code of this account: the newest one still works)
		return "wrong"
	# it's used up now: it doesn't open anything a second time
	if not _ok(await pf._call("Client/UnlinkIOSDeviceID", {"DeviceId": slot(sec)}, true, t)):
		return "offline"
	await pf._call("Client/UpdateUserData", {"KeysToRemove": ["login"]}, true, t)
	if main.identity.time_known and main.identity.now_unix() - float(d.get("at", 0)) > LIFE + 120.0:
		return "old"
	var k := CryptoKey.new()
	if k.load_from_string(str(d.get("key", "")), false) != OK:
		return "wrong"
	if Identity.id_of(k.save_to_string(true)) != str(d.get("id", "?")):
		return "wrong"
	var all := OnlineSave.open_both(ud, OnlineSave.both_secret(k))
	if all.is_empty() or not on.become(str(d["key"]), all):
		return "failed"
	who = str((all["save"] as ConfigFile).get_value("player", "name", ""))
	return "in"


## LOG OUT: what you did here goes up first, then whoever played on this PC
## before is back (or nobody, like the first time).
func log_out() -> void:
	if working or not main.online.guest:
		return
	working = true
	_say("checking")
	var on: OnlineSave = main.online
	if not on.shared():
		var good: bool = await _free()
		if good:
			main.playfab.busy = true
			good = await on.share()
			main.playfab.busy = false
		if not good:
			working = false
			_say("offline")
			return
	on.give_back()
	working = false
	_say("out")
	print("Logged out")
	_again()


## The game opens again, as somebody else.
func _again() -> void:
	opened_again += 1
	if dry:
		return
	await get_tree().create_timer(1.6).timeout
	if not load("res://scripts/real/real_gate.gd").open_again(main, "--real" in main.args):
		# (it couldn't open: closing is enough, it's the new one next time)
		get_tree().quit()


## Still to ask, the first time the game opens on this PC?
func waiting() -> bool:
	if force:
		return true
	if not is_pc() or main.web or main.nonsaver or (("--selftest" in main.args or main._is_shot()) and not test_run):
		return false
	return not main.online.guest and not bool(main.profile.get_value("steamvr", "login_asked", false))


func open_panel() -> void:
	if open:
		return
	open = true
	typed = ""
	_build()
	panel.visible = true
	_put()
	cool = clock + 0.4
	on_key = ["?", "?"]
	_say("")
	main.sfx.click(panel.global_position)


func close() -> void:
	open = false
	force = false
	if panel:
		panel.visible = false
	if not main.online.closed and not bool(main.profile.get_value("steamvr", "login_asked", false)):
		main.profile.set_value("steamvr", "login_asked", true)
		main.profile.save(main.profile_path)


func press(id: String) -> void:
	if working or state in ["in", "out"]:
		return
	match id:
		"DEL":
			typed = typed.left(-1)
		"NO":
			main.sfx.click(panel.global_position)
			close()
			return
		_:
			if typed.length() >= LEN:
				return
			typed += id
	if state != "checking":
		state = ""
	main.sfx.click(panel.global_position)
	_show()
	if typed.length() == LEN:
		use_code(typed)


## Typed on the computer's keyboard.
func key(ke: InputEventKey) -> void:
	match ke.keycode:
		KEY_BACKSPACE, KEY_DELETE:
			press("DEL")
			return
		KEY_ESCAPE:
			press("NO")
			return
	for n in [ke.unicode, ke.keycode, ke.physical_keycode]:
		var c := clean(char(n)) if n > 32 and n < 127 else ""
		if c != "":
			press(c)
			return


func update(_dt: float, now: float) -> void:
	clock = now
	if not is_pc():
		_quest(now)
		return
	if not open:
		if not waiting() or main.fatal.inside or main.announcement.open or main.announcement.waiting() \
				or (main.update_lock and main.update_lock.inside) or player.needs_spawn or player.room_mode:
			wait = 0.0
			return
		wait += _dt
		if wait > 0.7:
			open_panel()
		return
	if panel.global_position.distance_to(player.head) > 2.0:
		_put()
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var p: Vector3 = fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos
		var lp: Vector3 = inv * p
		var on := ""
		if lp.z < 0.055 and lp.z > -0.06:
			for k in keys:
				if absf(lp.x - k["at"].x) < k["size"].x * 0.5 + 0.002 and absf(lp.y - k["at"].y) < k["size"].y * 0.5 + 0.002:
					on = k["id"]
		if on != "" and on != on_key[hi] and now >= cool:
			cool = now + 0.12
			on_key[hi] = on
			player.haptic(player.hands[hi], 0.4, 0.03)
			press(on)
			return
		on_key[hi] = on


# ============================================================ how it looks

func _put() -> void:
	var f := -player.head_basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.05 else Vector3(0, 0, -1)
	panel.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP) * Basis(Vector3.RIGHT, -0.12), player.head + f * 0.52 + Vector3(0, -0.08, 0))


func _box(to: Node3D, size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	return main.settings._box(to, size, pos, col)


func _label(to: Node3D, text: String, px: float, pos: Vector3, col: Color, wide := 0.0) -> Label3D:
	var l: Label3D = main.settings._label(to, text, px, pos, col)
	if wide > 0.0:
		l.set_meta("wide", wide)
		l.set_meta("px", px)
		_fit(l)
	return l


## A text that's longer in another language gets smaller, so it fits.
func _fit(l: Label3D) -> void:
	var w := 0.0
	for line in tr(l.text).split("\n"):
		w = maxf(w, l.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x)
	l.pixel_size = minf(float(l.get_meta("px")), float(l.get_meta("wide")) / maxf(w, 1.0))


func _write(l: Label3D, text: String) -> void:
	if l.text != text:
		l.text = text
		_fit(l)


func _build() -> void:
	if panel:
		return
	panel = Node3D.new()
	panel.name = "PcLogin"
	panel.top_level = true
	add_child(panel)
	_box(panel, Vector3(W, H, 0.012), Vector3(0, 0, -0.008), PANEL)
	_box(panel, Vector3(W + 0.016, H + 0.016, 0.008), Vector3(0, 0, -0.014), RIM)
	_label(panel, "DO YOU PLAY ON A QUEST?", 0.00074, Vector3(0, 0.255, 0.002), HEAD, W - 0.06)
	_label(panel, "Then play here with the same account!", 0.00048, Vector3(0, 0.213, 0.002), TEXT, W - 0.06)
	_label(panel, "On your Quest, open the game and press the menu button:", 0.00042, Vector3(0, 0.176, 0.002), DIM, W - 0.05)
	_label(panel, "PC LOGIN, then GET A CODE. Type it in here.", 0.00042, Vector3(0, 0.148, 0.002), DIM, W - 0.05)
	boxes = []
	for i in range(LEN):
		var x := (i - (LEN - 1) * 0.5) * 0.06 + (-0.012 if i < 4 else 0.012)
		_box(panel, Vector3(0.052, 0.066, 0.008), Vector3(x, 0.083, 0.0), KEY_COL)
		var l := _label(panel, "", 0.00085, Vector3(x, 0.083, 0.006), Color.WHITE)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		boxes.append(l)
	_box(panel, Vector3(0.014, 0.005, 0.006), Vector3(0, 0.083, 0.0), DIM)
	says = _label(panel, "", 0.00046, Vector3(0, 0.018, 0.002), RED, W - 0.05)
	keys = []
	for r in range(ROWS.size()):
		var row: String = ROWS[r]
		for i in range(row.length()):
			_key(row[i], row[i], Vector2((i - (row.length() - 1) * 0.5) * STEP.x, ROW_Y - r * STEP.y), KEY, KEY_COL, 0.00056)
	_key("DEL", "DELETE", Vector2(-0.12, BTN_Y), BTN, KEY_COL, 0.00046)
	_key("NO", "NOT NOW", Vector2(0.12, BTN_Y), BTN, Color("#c2255c"), 0.00046)


func _key(id: String, text: String, at: Vector2, size: Vector2, col: Color, px: float) -> void:
	_box(panel, Vector3(size.x, size.y, 0.012), Vector3(at.x, at.y, 0.0), col)
	var l := _label(panel, text, px, Vector3(at.x, at.y, 0.008), Color.WHITE, size.x - 0.012)
	if text.length() == 1:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	keys.append({"id": id, "at": at, "size": size})


func _show() -> void:
	if panel == null:
		return
	for i in range(LEN):
		(boxes[i] as Label3D).text = typed[i] if i < typed.length() else ""
	var good := state in ["in", "checking", "out"]
	says.modulate = Color("#7bed9f") if good else RED
	_write(says, SAYS.get(state, ""))


## The menu's page: GET A CODE on the Quest; LOG IN and LOG OUT on the PC.
func build_page(to: Node3D) -> void:
	var w := 0.55
	page = {"node": to}
	page["head"] = _label(to, "PLAY ON YOUR PC TOO", 0.00064, Vector3(0, 0.124, 0.002), HEAD, w)
	page["a"] = _label(to, "", 0.00042, Vector3(0, 0.084, 0.002), TEXT, w)
	page["b"] = _label(to, "", 0.00042, Vector3(0, 0.057, 0.002), TEXT, w)
	page["big"] = _label(to, "", 0.00125, Vector3(0, -0.004, 0.002), Color.WHITE, w)
	page["says"] = _label(to, "", 0.00042, Vector3(0, -0.06, 0.002), DIM, w)
	page["w1"] = _label(to, "", 0.00046, Vector3(0, -0.097, 0.002), RED, w)
	page["w2"] = _label(to, "", 0.00042, Vector3(0, -0.125, 0.002), RED, w)
	page["box"] = _box(to, Vector3(PAGE_BTN.x, PAGE_BTN.y, 0.012), Vector3(0, PAGE_BTN_Y, 0.0), GREEN)
	page["btn"] = _label(to, "", 0.00054, Vector3(0, PAGE_BTN_Y, 0.008), Color.WHITE, PAGE_BTN.x - 0.02)
	(page["big"] as Label3D).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	show_page()


func show_page() -> void:
	if page.is_empty() or not is_instance_valid(page["node"]):
		return
	var t := {"head": "PLAY ON YOUR PC TOO", "a": "The same name, Shrooms, hats and role there.", "b": "", "big": "",
		"says": SAYS.get(state, ""), "w1": "", "w2": "", "btn": "GET A CODE"}
	if is_pc():
		t["head"] = "YOUR QUEST ACCOUNT"
		if main.online.guest:
			t["a"] = "You're logged in on this PC."
			t["big"] = player.pname
			t["btn"] = "SURE?" if clock < sure_until else "LOG OUT"
		else:
			t["a"] = "You play on a Quest? Log in, and you have"
			t["b"] = "the same name, Shrooms, hats and role here."
			t["btn"] = "LOG IN"
	elif code != "":
		t["a"] = "Type this in the PC game:"
		t["big"] = shown(code)
		t["says"] = "It works once. Minutes left: %d" % minutes_left()
		t["w1"] = "NEVER give this code to anyone!"
		t["w2"] = "Whoever has it has your account."
		t["btn"] = "NEW CODE"
	for k in t:
		_write(page[k], t[k])
	(page["says"] as Label3D).modulate = Color("#7bed9f") if state in ["used", "in", "out", "making", "checking"] else (DIM if code != "" else RED)
	((page["box"] as MeshInstance3D).material_override as StandardMaterial3D).albedo_color = KEY_COL if working else (Color("#c2255c") if is_pc() and main.online.guest else GREEN)


## A hand on the page's button.
func page_touch(hi: int, lp: Vector3, near_it: bool, now: float) -> void:
	var on := near_it and absf(lp.x) < PAGE_BTN.x * 0.5 + 0.01 and absf(lp.y - PAGE_BTN_Y) < PAGE_BTN.y * 0.5 + 0.01
	if on and not page_touch_on[hi] and now >= cool and not working and not state in ["in", "out"]:
		cool = now + 0.6
		player.haptic(player.hands[hi], 0.5, 0.04)
		press_page()
	page_touch_on[hi] = on
	if sure_until > 0.0 and now > sure_until:
		sure_until = 0.0
		show_page()


func press_page() -> void:
	main.sfx.click(player.head)
	if not is_pc():
		get_code()
	elif not main.online.guest:
		main.settings.toggle()
		open_panel()
	elif clock < sure_until:
		sure_until = 0.0
		log_out()
	else:
		sure_until = clock + 4.0
		show_page()
