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
## whose save came back in this start ("" = none)
var restored := ""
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
## for the self-test: another headset, and running in it at all
static var test_headset := ""
var test_run := false


func setup(p_main, p_mine := true) -> void:
	main = p_main
	pf = main.playfab
	mine = p_mine


func off() -> bool:
	return not mine or main.nonsaver or main.web or (("--selftest" in main.args or main._is_shot()) and not test_run) or secret() == ""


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


static func _pieces(user_data: Dictionary) -> String:
	var info = JSON.parse_string(str(PlayFab._dict(user_data.get("save")).get("Value", "")))
	if typeof(info) != TYPE_DICTIONARY:
		return ""
	var out := ""
	for i in range(clampi(int(info.get("n", 0)), 0, MOST)):
		out += str(PlayFab._dict(user_data.get("save%d" % i)).get("Value", ""))
	return out


## Does PlayFab know this headset? -> {net, code, json}
func _ask() -> Dictionary:
	var keys := ["save"]
	for i in range(MOST):
		keys.append("save%d" % i)
	return await pf._call("Client/LoginWithAndroidDeviceID", {"TitleId": PlayFab.TITLE, "AndroidDeviceId": box(secret()),
		"CreateAccount": false, "InfoRequestParameters": {"GetUserData": true, "UserDataKeys": keys}})


## Its answer: the locked save, "" (there's none), or null (no answer yet).
func _answer(r: Dictionary):
	if not r.get("net", false):
		return null
	var j := PlayFab._dict(r.get("json"))
	if int(r.get("code", 0)) == 200:
		var ud := PlayFab._dict(PlayFab._dict(PlayFab._dict(j.get("data")).get("InfoResultPayload")).get("UserData"))
		var info = JSON.parse_string(str(PlayFab._dict(ud.get("save")).get("Value", "")))
		got_rev = int(info.get("rev", 0)) if typeof(info) == TYPE_DICTIONARY else 0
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
	started = Time.get_ticks_msec()
	if off():
		done = true
		return
	notes = ConfigFile.new()
	notes.load(NOTES)
	asked = bool(notes.get_value("save", "asked", false))
	sent = str(notes.get_value("save", "sent", ""))
	rev = int(notes.get_value("save", "rev", 0))
	if FileAccess.file_exists(BACK):
		_put_back(open_save(FileAccess.get_file_as_string(BACK), secret()), true)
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
	if got == "" or not (fresh or got_rev > rev):
		return false
	var d := open_save(got, secret())
	if d.is_empty():
		return false
	main.identity.drop()
	if not _put_back(d):
		return false
	rev = got_rev
	sent = ""
	_keep_notes()
	fresh = false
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
	notes.save(NOTES)


## The save's files, before the game reads them. add: you played here as
## someone new meanwhile, so those Shrooms and hats are added to it.
func _put_back(d: Dictionary, add := false) -> bool:
	if d.is_empty():
		return false
	var cf := ConfigFile.new()
	cf.parse(str(d["profile"]))
	var here := ConfigFile.new()
	if add and here.load(main.profile_path) == OK and str(here.get_value("player", "name", "")) != "":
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
	restored = str(cf.get_value("player", "name", ""))
	print("Your save is back: " + restored)
	return true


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
	if not asked:
		_ask_again()
		return
	if now < sent_at + EVERY:
		return
	var text := collect()
	if text != "" and (text.md5_text() != sent or pf.headset_known != box(secret())):
		_send(text)


## The headset's coming off, or the game's closing: what's new goes up now.
func hurry() -> void:
	if problem == "":
		look_at = 0.0
		sent_at = -INF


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
			main.ui.toast("Found your old save! Close the game and open it again to get it back.", Color("#ffd43b"), true, 8.0)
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


## For the SERVERS board's bottom line.
func line() -> String:
	if off():
		return ""
	if problem != "":
		return "save not online: " + problem
	return "your save is online" if sent != "" else ""
