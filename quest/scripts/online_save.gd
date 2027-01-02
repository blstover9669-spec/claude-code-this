class_name OnlineSave
extends Node
## (build 104, P2) Your save is on PlayFab: at every start the loading screen
## gets it from there (Services), and a little after something changes it goes
## up again: your ID's stamp and everything in your profile (name, Shrooms,
## hats, badges, role, bans, settings). The copy in the headset is for playing
## without internet. Whoever deletes the game and installs it again on the same
## headset has it all back at the first start, with nothing to type: PlayFab
## finds the account by the headset.
## The save's locked, and only that headset can open it: the key is made from
## the headset's own number, which never leaves it (PlayFab only gets a code
## made from it). A headset's number stays the same for as long as the game's
## signed with the same key (tools/signing_cert.txt).
## (build 119) One save for two: whoever logs in on a PC with the account from
## their Quest (PcLogin) has the same ID there, and both games share what you
## have: name, Shrooms, hats, badges, role, bans, presents. That part is on
## PlayFab a second time ("both"), locked with the account's own stamp: each of
## your devices can open it, nobody else. Before something goes up, what the
## other one did meanwhile comes in first (merge: nothing gets lost). Volume,
## language and the STEAMVR settings stay on each device.
## (build 121) There's one way to lose it: whoever deletes the game while it's
## stuck in the DEATH world (DeathDream) is out of there when it's installed
## again, but the save doesn't come back. Only the ID does, and what's not the
## player's to get rid of: the role and bans.

const SALT := "shroom scramble online save 1|"
const NOTES := "user://online.cfg"
## an old save found after a start without internet: it's put back next time
const BACK := "user://save_back.dat"
## at most this often (seconds)
const EVERY := 60.0
const LOOK := 5.0
const RETRY := 60.0
## PlayFab takes 10,000 letters in one piece, so a save goes up in pieces
const PIECE := 9000
const MOST := 6
## (build 119) what both devices had the last time they met, what stays on each
## device, and how often to look what the other one did
const BOTH := "user://both.cfg"
const OWN := ["settings", "steamvr", "dev", "playfab"]
const PEEK := 300.0
## who played on this PC before somebody logged in
const KEPT := "user://before_login/"
## (build 121) what stays of a save that was deleted in the DEATH world
const NOT_THEIRS := ["pass", "beta", "gus", "gus_at", "gus_given", "customs", "ban", "update_ban", "time_offset"]

var main
var pf: PlayFab
## (two test copies on one computer have IDs of their own: not for those)
var mine := true
var notes := ConfigFile.new()
## has PlayFab said whether there's an old save for this headset?
var asked := false
## what's online now (the save's fingerprint), and when it went up
var sent := ""
var sent_at := -INF
var look_at := 0.0
## why it isn't online ("" = it's fine)
var problem := ""
## whose save came back in this start ("" = none), and (build 121) did one not
## come back, because it was deleted in the DEATH world?
var restored := ""
var wiped := false
## the old save's put back at the next start (nothing goes up until then)
var hold := false
## this headset's old account is banned
var banned_here := false
var clock := 0.0
## at the start: the answer that's asked for while the map loads (null: none
## yet), how often the save there has gone up, and why there's no answer
var got = null
var got_rev := 0
var done := true
var started := 0
var fresh := false
var why_not := ""
## how often the save has gone up from here
var rev := 0
## (build 119) does another device have this account too? guest: this one's
## logged in with another one's account (the save that comes back on that
## headset isn't this one's to touch)
var both := false
var guest := false
var was := ConfigFile.new()
var both_rev := 0
var both_sum := ""
var both_look := 0.0
var both_sec := ""
## what PlayFab said at the start, and whether an old login code's still there
var there := {}
var code_left := false
## logged in or out just now: nothing more from this start (the game opens again)
var closed := false
## for the self-test: another headset, and running in it at all
static var test_headset := ""
var test_run := false


func setup(p_main, p_mine := true) -> void:
	main = p_main
	pf = main.playfab
	mine = p_mine


func off() -> bool:
	return closed or not mine or main.nonsaver or main.web or (("--selftest" in main.args or main._is_shot()) and not test_run) or secret() == ""


# ================================================================ the lock

static func kind() -> String:
	return "steamvr" if OS.has_feature("steamvr") else ("mod" if OS.has_feature("mod") else ("pc" if OS.has_feature("pc") else "quest"))


## Made from this headset's own number ("" if it hasn't got a real one).
static func secret() -> String:
	var n := test_headset
	if n == "" and not OS.has_feature("web"):
		n = OS.get_unique_id().strip_edges()
	if n.length() < 8 or n.count(n[0]) == n.length():
		return ""
	return (SALT + kind() + "|" + n).sha256_text()


## What PlayFab knows this headset by (nobody can work the secret out from it).
static func box(sec: String) -> String:
	return "shroom-" + ("box|" + sec).sha256_text().left(48)


static func lock(text: String, sec: String) -> String:
	var raw := text.to_utf8_buffer()
	var data := PackedByteArray([0, 0, 0, 0])
	data.encode_u32(0, raw.size())
	data.append_array(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	var pad := 16 - data.size() % 16
	for i in range(pad):
		data.append(pad)
	var c := Crypto.new()
	var iv := c.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, (sec + "|lock").sha256_buffer(), iv)
	var out := iv + aes.update(data)
	aes.finish()
	return Marshalls.raw_to_base64(out + c.hmac_digest(HashingContext.HASH_SHA256, (sec + "|seal").sha256_buffer(), out))


## What was locked, or "" (another headset's, or something's been changed in it).
static func unlock(b64: String, sec: String) -> String:
	var re := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if b64.length() % 4 != 0 or re.search(b64) == null:
		return ""
	var all := Marshalls.base64_to_raw(b64)
	if all.size() < 64 or all.size() % 16 != 0:
		return ""
	var body := all.slice(0, -32)
	var c := Crypto.new()
	if not c.constant_time_compare(c.hmac_digest(HashingContext.HASH_SHA256, (sec + "|seal").sha256_buffer(), body), all.slice(-32)):
		return ""
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, (sec + "|lock").sha256_buffer(), body.slice(0, 16))
	var data := aes.update(body.slice(16))
	aes.finish()
	var n := data.decode_u32(0)
	data = data.slice(4, data.size() - data[-1])
	return data.decompress(n, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8() if n > 0 and n < 4000000 else ""


# ================================================================ the save

## Everything that has to come back ("" before you've got a name).
func collect() -> String:
	var prof := ConfigFile.new()
	if prof.load(main.profile_path) != OK or str(prof.get_value("player", "name", "")) == "":
		return ""
	return JSON.stringify({"v": 1, "build": UpdateLock.BUILD, "id": main.identity.id,
		"key": FileAccess.get_file_as_string(main.identity.key_path), "profile": FileAccess.get_file_as_string(main.profile_path)})


## A save out of PlayFab's answer, opened and checked ({} = there's none that
## this headset can open).
static func open_save(b64: String, sec: String) -> Dictionary:
	var text := unlock(b64, sec)
	if text == "":
		return {}
	var d = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != 1:
		return {}
	var k := CryptoKey.new()
	if k.load_from_string(str(d.get("key", "")), false) != OK:
		return {}
	# (build 106: a TIED one's save may still have the ID from before)
	var pem := k.save_to_string(true)
	if not str(d.get("id", "?")) in [Identity.id_of(pem), Identity.raw_id(pem)]:
		return {}
	d["id"] = Identity.id_of(pem)
	var cf := ConfigFile.new()
	if cf.parse(str(d.get("profile", ""))) != OK or str(cf.get_value("player", "name", "")) == "":
		return {}
	return d


static func _pieces(user_data: Dictionary, what := "save") -> String:
	var info = JSON.parse_string(str(PlayFab._dict(user_data.get(what)).get("Value", "")))
	if typeof(info) != TYPE_DICTIONARY:
		return ""
	var out := ""
	for i in range(clampi(int(info.get("n", 0)), 0, MOST)):
		out += str(PlayFab._dict(user_data.get("%s%d" % [what, i])).get("Value", ""))
	return out


static func _keys(what: String) -> Array:
	var out := [what]
	for i in range(MOST):
		out.append("%s%d" % [what, i])
	return out


## Does PlayFab know this headset? -> {net, code, json}
## (build 119: logged in here with another device's account, it's that one's)
func _ask() -> Dictionary:
	var info := {"GetUserData": true, "UserDataKeys": _keys("save") + _keys("both") + ["login"]}
	if guest:
		return await pf._call("Client/LoginWithCustomID", {"TitleId": PlayFab.TITLE, "CustomId": _account(),
			"CreateAccount": false, "InfoRequestParameters": info})
	return await pf._call("Client/LoginWithAndroidDeviceID", {"TitleId": PlayFab.TITLE, "AndroidDeviceId": box(secret()),
		"CreateAccount": false, "InfoRequestParameters": info})


## Whose stamp is here (PlayFab's name for the account; "" = nobody's yet).
func _account() -> String:
	var k := CryptoKey.new()
	if not FileAccess.file_exists(main.identity.key_path) or k.load(main.identity.key_path, false) != OK:
		return ""
	return Identity.raw_id(k.save_to_string(true))


## Its answer: the locked save, "" (there's none), or null (no answer yet).
func _answer(r: Dictionary):
	if not r.get("net", false):
		return null
	var j := PlayFab._dict(r.get("json"))
	if int(r.get("code", 0)) == 200:
		var ud := PlayFab._dict(PlayFab._dict(PlayFab._dict(j.get("data")).get("InfoResultPayload")).get("UserData"))
		var info = JSON.parse_string(str(PlayFab._dict(ud.get("save")).get("Value", "")))
		got_rev = int(info.get("rev", 0)) if typeof(info) == TYPE_DICTIONARY else 0
		there = ud
		code_left = ud.has("login")
		return _pieces(ud)
	match str(j.get("error", "")):
		"AccountNotFound":
			return ""
		"AccountBanned":
			banned_here = true
			return ""
	return null


# ============================================================== at the start

## Right at the start: PlayFab's asked for this headset's save (it answers while
## the map loads; Services waits for it).
func begin() -> void:
	got = null
	got_rev = 0
	why_not = ""
	restored = ""
	wiped = false
	started = Time.get_ticks_msec()
	there = {}
	code_left = false
	both_sec = ""
	both_look = 0.0
	if off():
		done = true
		return
	notes = ConfigFile.new()
	notes.load(NOTES)
	asked = bool(notes.get_value("save", "asked", false))
	sent = str(notes.get_value("save", "sent", ""))
	rev = int(notes.get_value("save", "rev", 0))
	both = bool(notes.get_value("both", "on", false))
	guest = bool(notes.get_value("both", "guest", false)) and _account() != ""
	both_rev = int(notes.get_value("both", "rev", 0))
	was = ConfigFile.new()
	was.load(BOTH)
	both_sum = was.encode_to_text().md5_text()
	if FileAccess.file_exists(BACK):
		_put_back(open_save(FileAccess.get_file_as_string(BACK), secret()), true, true)
		DirAccess.remove_absolute(BACK)
	fresh = not FileAccess.file_exists(main.identity.key_path)
	_fetch()


## Asks until there's an answer, or the time's up.
func _fetch() -> void:
	done = false
	while got == null:
		var r: Dictionary = await _ask()
		var a = _answer(r)
		if a != null:
			got = a
			break
		why_not = str(r.get("why", "")) if not r.get("net", false) else pf._why(r)
		if Time.get_ticks_msec() - started > (Services.LIMIT - Services.AGAIN) * 1000.0:
			break
		await get_tree().create_timer(Services.AGAIN).timeout
	done = true


## Has PlayFab answered? (Waits for it, but not longer than this.)
func wait(secs: float) -> bool:
	while not done and Time.get_ticks_msec() - started < secs * 1000.0:
		await get_tree().process_frame
	return got != null or off()


## Before the game reads your save: the one from PlayFab takes its place, if
## there's none here or that one's newer. True: it did.
func take() -> bool:
	if off() or got == null:
		return false
	_know()
	var did := false
	if not guest and got != "" and (fresh or got_rev > rev):
		var d := open_save(got, secret())
		if not d.is_empty():
			main.identity.drop()
			if not _put_back(d, false, fresh):
				return false
			rev = got_rev
			sent = ""
			_keep_notes()
			fresh = false
			did = true
	return _take_both() or did


## (build 119) At the start, before the game reads your save: what your other
## device did since this one was on.
func _take_both() -> bool:
	if not there.has("both"):
		return false
	var k := CryptoKey.new()
	if not FileAccess.file_exists(main.identity.key_path) or k.load(main.identity.key_path, false) != OK:
		return false
	var d := open_both(there, both_secret(k))
	if d.is_empty():
		return false
	both = true
	both_look = PEEK
	if wiped:
		# (build 121: it doesn't come back from the PC either, and when both
		# meet the next time, it's gone there too)
		_met(d["save"], int(d["rev"]))
		return false
	if int(d["rev"]) <= both_rev:
		_keep_notes()
		return false
	var here := ConfigFile.new()
	here.load(main.profile_path)
	if merge(was, here, d["save"]).save(main.profile_path) != OK:
		return false
	_met(d["save"], int(d["rev"]))
	print("Your other device's save came in")
	return true


## TRY AGAIN on the FATAL_ERR_SCREEN.
func retry() -> void:
	if off() or got != null:
		return
	started = Time.get_ticks_msec()
	_fetch()
	if await wait(Services.LIMIT) and take():
		main.reload_save()


## PlayFab said it: not asked again.
func _know() -> void:
	if asked:
		return
	asked = true
	_keep_notes()


func _keep_notes() -> void:
	notes.set_value("save", "asked", asked)
	notes.set_value("save", "sent", sent)
	notes.set_value("save", "rev", rev)
	if both or guest:
		notes.set_value("both", "on", both)
		notes.set_value("both", "guest", guest)
		notes.set_value("both", "rev", both_rev)
	if not closed:
		notes.save(NOTES)


## The save's files, before the game reads them. add: you played here as
## someone new meanwhile, so those Shrooms and hats are added to it. again: the
## game was deleted and installed again.
func _put_back(d: Dictionary, add := false, again := false) -> bool:
	if d.is_empty():
		return false
	var cf := ConfigFile.new()
	cf.parse(str(d["profile"]))
	var here := ConfigFile.new()
	var played: bool = add and here.load(main.profile_path) == OK and str(here.get_value("player", "name", "")) != ""
	wiped = again and DeathDream.is_cursed(cf)
	if wiped:
		cf = after_death(cf, here if played else ConfigFile.new())
	elif played:
		DirAccess.copy_absolute(main.profile_path, "user://profile_before.cfg")
		cf.set_value("shop", "shrooms", int(cf.get_value("shop", "shrooms", 0)) + int(here.get_value("shop", "shrooms", 0)))
		var owned := PackedStringArray(cf.get_value("shop", "owned", PackedStringArray()))
		for h in PackedStringArray(here.get_value("shop", "owned", PackedStringArray())):
			if not owned.has(h):
				owned.append(h)
		cf.set_value("shop", "owned", owned)
	var f := FileAccess.open(main.identity.key_path, FileAccess.WRITE)
	if f == null or cf.save(main.profile_path) != OK:
		return false
	f.store_string(str(d["key"]))
	f.close()
	restored = "" if wiped else str(cf.get_value("player", "name", ""))
	print("Deleted in the DEATH world: the save doesn't come back" if wiped else "Your save is back: " + restored)
	return true


## (build 121) Out of the DEATH world, with nothing (or only what's been earned
## since, if the game started without internet first).
static func after_death(old: ConfigFile, since: ConfigFile) -> ConfigFile:
	for k in NOT_THEIRS:
		if old.has_section_key("roles", k):
			since.set_value("roles", k, old.get_value("roles", k))
	# (the news about patch 2's reset isn't about this)
	since.set_value("p2", Announcement.KEY, true)
	return since


# ========================================================== while you play

func update(now: float) -> void:
	clock = now
	if banned_here:
		banned_here = false
		pf.state = "banned"
		main.roles.playfab_banned()
		return
	if pf == null or pf.state != "in" or pf.busy or hold or now < look_at or off():
		return
	look_at = now + LOOK
	if not asked and not guest:
		_ask_again()
		return
	if now < sent_at + EVERY:
		return
	if both and main.has_saved_name and (now >= both_look or not shared()):
		_both_then_own()
		return
	_own()


func _own() -> void:
	var text := "" if guest else collect()
	if text != "" and (text.md5_text() != sent or pf.headset_known != box(secret())):
		_send(text)


func _both_then_own() -> void:
	sent_at = clock
	pf.busy = true
	var fine: bool = await share()
	pf.busy = false
	if fine:
		problem = ""
		_own()


## The headset's coming off, or the game's closing: what's new goes up now.
func hurry() -> void:
	if problem == "":
		look_at = 0.0
		sent_at = -INF


## (build 119) Back in this game: what did the other device do meanwhile?
func peek() -> void:
	if both and clock > both_look - PEEK + 30.0:
		both_look = 0.0
		hurry()


## (build 119) The game's being closed: what isn't up yet goes up, but it
## doesn't keep you waiting for long.
func last(secs: float) -> void:
	if off() or pf == null or pf.state != "in" or problem != "":
		return
	var till := Time.get_ticks_msec() + int(secs * 1000.0)
	if both and not shared():
		while pf.busy and Time.get_ticks_msec() < till:
			await get_tree().process_frame
		if pf.busy:
			return
		_both_then_own()
	elif not guest and not pf.busy:
		_own()
	while pf.busy and Time.get_ticks_msec() < till:
		await get_tree().process_frame


## (there was no internet at the very first start)
func _ask_again() -> void:
	pf.busy = true
	var r: Dictionary = await _ask()
	pf.busy = false
	var a = _answer(r)
	if a == null:
		look_at = clock + RETRY
		return
	var d := open_save(a, secret()) if a != "" else {}
	if not d.is_empty() and str(d["id"]) != main.identity.id:
		var f := FileAccess.open(BACK, FileAccess.WRITE)
		if f:
			f.store_string(a)
			f.close()
			hold = true
			rev = got_rev
			var old := ConfigFile.new()
			old.parse(str(d["profile"]))
			if not DeathDream.is_cursed(old):
				main.ui.toast("Found your old save! Close the game and open it again to get it back.", Color("#ffd43b"), true, 8.0)
	if there.has("both") and not hold:
		both = true
	_know()
	_keep_notes()


## Up it goes (and PlayFab gets to know the headset).
func _send(text: String) -> void:
	var b := lock(text, secret())
	var n := ceili(b.length() / float(PIECE))
	sent_at = clock
	if n > MOST:
		problem = "your save is too big"
		look_at = INF
		return
	# (counted up before it goes: if it doesn't get there, this one's newer)
	rev += 1
	_keep_notes()
	var data := {"save": JSON.stringify({"v": 1, "n": n, "rev": rev, "build": UpdateLock.BUILD, "at": int(main.identity.now_unix())})}
	for i in range(n):
		data["save%d" % i] = b.substr(i * PIECE, PIECE)
	pf.busy = true
	var r: Dictionary = await pf._call("Client/UpdateUserData", {"Data": data, "Permission": "Private"}, true)
	if not _fine(r):
		pf.busy = false
		return
	if pf.headset_known != box(secret()):
		r = await pf._call("Client/LinkAndroidDeviceID", {"AndroidDeviceId": box(secret()), "ForceLink": true}, true)
		if str(PlayFab._dict(r.get("json")).get("error", "")) == "AccountAlreadyLinked":
			# (this account was another headset's: it's this one's now)
			r = await pf._call("Client/UnlinkAndroidDeviceID", {}, true)
			r = await pf._call("Client/LinkAndroidDeviceID", {"AndroidDeviceId": box(secret()), "ForceLink": true}, true)
		if not _fine(r):
			pf.busy = false
			return
		pf.headset_known = box(secret())
	pf.busy = false
	if problem != "" or sent == "":
		print("Your save is online")
	problem = ""
	sent = text.md5_text()
	_keep_notes()


func _fine(r: Dictionary) -> bool:
	if not pf._went(r):
		sent_at = -INF
		return false
	if int(r.get("code", 0)) != 200:
		problem = pf._why(r)
		look_at = clock + RETRY
		push_warning("Online save: " + problem)
		return false
	return true


# ================================================ (build 119) one save for two

## The key for what your devices share: made with the account's own stamp.
static func both_secret(k: CryptoKey) -> String:
	return Crypto.new().sign(HashingContext.HASH_SHA256, "shroom scramble both 1".sha256_buffer(), k).hex_encode().sha256_text()


static func _stays(section: String, key: String) -> bool:
	return section in OWN or (section == "roles" and key == "time_offset")


## The part of a save your devices share (always in the same order).
static func shared_of(cf: ConfigFile) -> ConfigFile:
	var out := ConfigFile.new()
	var names := Array(cf.get_sections())
	names.sort()
	for s in names:
		var keys := Array(cf.get_section_keys(s))
		keys.sort()
		for k in keys:
			if not _stays(s, k):
				out.set_value(s, k, cf.get_value(s, k))
	return out


## Is what's here the same as what both have?
func shared() -> bool:
	return shared_of(main.profile).encode_to_text().md5_text() == both_sum


## What's on PlayFab for both, opened: {"rev", "save"}, or {} (there's none, or
## somebody's been at it).
static func open_both(user_data: Dictionary, sec: String) -> Dictionary:
	var d = JSON.parse_string(unlock(_pieces(user_data, "both"), sec))
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != 1:
		return {}
	var cf := ConfigFile.new()
	if cf.parse(str(d.get("save", ""))) != OK or str(cf.get_value("player", "name", "")) == "":
		return {}
	return {"rev": int(d.get("rev", 0)), "save": cf}


static func _val(cf: ConfigFile, s: String, k: String):
	return cf.get_value(s, k) if cf.has_section_key(s, k) else null


static func _same(a, b) -> bool:
	return typeof(a) == typeof(b) and a == b


## Three saves into one: what both had the last time (old), this device's (here)
## and the other one's. What only one of them changed is taken; Shrooms both
## earned are added up, and so are the hats and badges.
static func merge(old: ConfigFile, here: ConfigFile, other: ConfigFile) -> ConfigFile:
	var out := ConfigFile.new()
	# (never met before, or this device forgot: the other one's, but nothing's lost)
	var first := old.get_sections().is_empty()
	for cf in [here, other]:
		for s in cf.get_sections():
			for k in cf.get_section_keys(s):
				if _stays(s, k):
					if cf == here:
						out.set_value(s, k, cf.get_value(s, k))
					continue
				if out.has_section_key(s, k):
					continue
				var h = _val(here, s, k)
				var o = _val(other, s, k)
				var b = _val(old, s, k)
				var v = o
				if not first and _same(h, b):
					v = o
				elif (not first and _same(o, b)) or _same(h, o):
					v = h
				elif s == "shop" and k == "shrooms":
					var n := [h, o, b].map(func(x) -> int: return 0 if x == null else int(x))
					v = maxi(n[0], n[1]) if first else maxi(0, n[1] + n[0] - n[2])
				elif h is PackedStringArray or o is PackedStringArray:
					# (build 121: what one of them doesn't have any more is gone)
					var a := [h, o, b].map(func(x) -> Array: return Array(x) if x is PackedStringArray else [])
					v = PackedStringArray()
					for x in a[1] + a[0]:
						if not v.has(x) and (first or not a[2].has(x) or (a[0].has(x) and a[1].has(x))):
							v.append(x)
				elif h == null or o == null:
					v = h if o == null else o
				elif h is bool and o is bool and (s in ["gifts", "og", "death", "p2", "tutorial"] or k == "badge"):
					v = h or o
				elif k.ends_with("_progress") or s == "tv" or k in ["tos", "version"]:
					v = maxi(int(h), int(o)) if not h is bool else h
				elif s == "roles" and k == "ban":
					v = h if str(h) != "" else o
				elif not first:
					v = h
				if v != null:
					out.set_value(s, k, v)
	return out


## Both have this now.
func _met(cf: ConfigFile, r: int) -> void:
	was = shared_of(cf)
	both_sum = was.encode_to_text().md5_text()
	both_rev = r
	if not closed:
		was.save(BOTH)
	_keep_notes()


## What the other device did comes in, and what this one did goes up. (Signed
## in, and nothing else going on with PlayFab.) True: both have the same now.
func share() -> bool:
	if main.identity.key == null or not main.has_saved_name:
		return true
	if both_sec == "":
		both_sec = both_secret(main.identity.key)
	var r: Dictionary = await pf._call("Client/GetUserData", {"Keys": _keys("both")}, true)
	if closed or not _fine(r):
		return false
	var d := open_both(PlayFab._dict(PlayFab._dict(PlayFab._dict(r.get("json")).get("data")).get("Data")), both_sec)
	if not d.is_empty() and int(d["rev"]) > both_rev:
		var all := merge(was, main.profile, d["save"])
		_met(d["save"], int(d["rev"]))
		main.take_shared(all)
		print("Your other device's save came in")
	both_look = clock + PEEK
	if shared() and not d.is_empty():
		return true
	var now := shared_of(main.profile)
	var n := maxi(both_rev, int(d.get("rev", 0))) + 1
	var b := lock(JSON.stringify({"v": 1, "rev": n, "save": now.encode_to_text()}), both_sec)
	var pieces := ceili(b.length() / float(PIECE))
	if pieces > MOST:
		problem = "your save is too big"
		look_at = INF
		return false
	var data := {"both": JSON.stringify({"v": 1, "n": pieces, "rev": n, "build": UpdateLock.BUILD, "at": int(main.identity.now_unix())})}
	for i in range(pieces):
		data["both%d" % i] = b.substr(i * PIECE, PIECE)
	r = await pf._call("Client/UpdateUserData", {"Data": data, "Permission": "Private"}, true)
	if closed or not _fine(r):
		return false
	_met(now, n)
	return true


# ----------------------------------------------- logged in on a PC (PcLogin)

func _files() -> Dictionary:
	return {"profile.cfg": main.profile_path, "id_key.pem": main.identity.key_path, "online.cfg": NOTES}


## The settings that belong to this device, without anybody's save.
func _only_settings() -> ConfigFile:
	var out := ConfigFile.new()
	for s in main.profile.get_sections():
		for k in main.profile.get_section_keys(s):
			if _stays(s, k) and s != "playfab":
				out.set_value(s, k, main.profile.get_value(s, k))
	return out


## From the next start on, this PC's game is the account with this stamp.
## Whoever played here before is kept for LOG OUT.
func become(stamp: String, d: Dictionary) -> bool:
	var set_here := _only_settings()
	set_here.set_value("steamvr", "login_asked", true)
	if not guest and main.has_saved_name:
		DirAccess.make_dir_recursive_absolute(KEPT)
		for f in _files():
			if FileAccess.file_exists(_files()[f]):
				DirAccess.copy_absolute(_files()[f], KEPT + f)
	if merge(ConfigFile.new(), set_here, d["save"]).save(main.profile_path) != OK:
		return false
	var k := FileAccess.open(main.identity.key_path, FileAccess.WRITE)
	if k == null:
		return false
	k.store_string(stamp)
	k.close()
	notes = ConfigFile.new()
	asked = true
	sent = ""
	rev = 0
	both = true
	guest = true
	_met(d["save"], int(d["rev"]))
	_close()
	return true


## LOG OUT: nobody's logged in any more, and who played here before is back.
func give_back() -> void:
	var set_here := _only_settings()
	set_here.erase_section_key("steamvr", "login_asked")
	for f in _files().values() + [BOTH, BACK]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	for f in _files():
		if FileAccess.file_exists(KEPT + f):
			DirAccess.copy_absolute(KEPT + f, _files()[f])
			DirAccess.remove_absolute(KEPT + f)
	var p := ConfigFile.new()
	p.load(main.profile_path)
	if p.has_section_key("player", "name"):
		set_here.set_value("steamvr", "login_asked", true)
	for s in set_here.get_sections():
		for k in set_here.get_section_keys(s):
			p.set_value(s, k, set_here.get_value(s, k))
	p.save(main.profile_path)
	_close()


## (the game opens again now: this one doesn't write anything any more)
func _close() -> void:
	closed = true
	main.profile_path = "user://closing.cfg"


## For the SERVERS board's bottom line.
func line() -> String:
	if off():
		return ""
	if problem != "":
		return "save not online: " + problem
	return "your save is online" if sent != "" or (guest and both_rev > 0) else ""
