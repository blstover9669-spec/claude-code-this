class_name PlayFab
extends Node
## PlayFab (the game's online accounts, title 191F6D: new
## in patch 2, everything started empty). When the game starts it
## signs in with your player ID (the same ID as before PlayFab, so everyone who
## played before keeps theirs and gets an account for it), and puts your name
## on your PlayFab account (PlayFab's Players page shows it). A new player gets
## no account until they've typed their name (never a nameless one).
## Your role (OWNER, CO-OWNER, MODERATOR or a custom one, from the role giver)
## goes onto your PlayFab account as a tag, through the game's Cloudflare
## Worker: it checks the role's stamp first, then tags you (only it has
## PlayFab's secret key, never the game). The Worker tells the game where it
## is (PlayFab's Title Data "worker_url").
## How it's going shows at the bottom of the SERVERS board: signed in, or that
## it can't connect or sign in (it keeps trying).

const TITLE := "191F6D"
const API := "https://191F6D.playfabapi.com/"
## try again this long after it couldn't connect (seconds)
const RETRY := 30.0
## PlayFab's names are 3 to 25 letters long
const NAME_MIN := 3
const NAME_MAX := 25
## why a call didn't get through (HTTPRequest's result codes)
const NET_WHY := {HTTPRequest.RESULT_CANT_CONNECT: "no connection", HTTPRequest.RESULT_CANT_RESOLVE: "no internet",
	HTTPRequest.RESULT_CONNECTION_ERROR: "connection lost", HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: "secure connection failed",
	HTTPRequest.RESULT_TIMEOUT: "timed out", HTTPRequest.RESULT_NO_RESPONSE: "no answer",
	HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED: "unreadable answer"}
const GREEN := Color("#69db7c")
## the leaderboard (kept by the Worker): your candy canes (your Shrooms) go up
## and the top 10 come back this often
const LB_EVERY := 1800.0
const YELLOW := Color("#ffd166")
const RED := Color("#ff6b6b")
const GRAY := Color("#adb5bd")

var main
## "off", "signing_in", "in", "no_connection", "failed", "banned" (the owner
## banned this account: the game closes); "disabled" in the NonSaver copy
## (it never signs in)
var state := "off"
## what went wrong (for the SERVERS board)
var problem := ""
var ticket := ""
var playfab_id := ""
## the name on PlayFab (as the game asked for it), the role tag sent last
## ("?" = never yet) and the Worker's address
var name_sent := ""
var role_sent := "?"
var worker := ""
## (build 104) the headset this account belongs to, as PlayFab knows it (OnlineSave)
var headset_known := ""
## (build 119) the number of a PC login code this account has now (PcLogin)
var pc_slot := ""
var busy := false
var retry_at := 0.0
## (V2.6.1) when to try the role tag again after the Worker said no (only the
## role waits: the leaderboard and the rest go on)
var role_retry_at := 0.0
## (V2.8.0) every so often, a quiet check that this account isn't banned now
## (a ban from the owner's SIGNED IN board closes a game that's already
## playing, not only at the next start)
const BAN_CHECK := 240.0
var ban_check_at := 0.0
var clock := 0.0
## the top 10 [{name, value, me}], "" (not yet) / "ok" / "failed", and why not
var leaderboard: Array = []
var lb_state := ""
var lb_problem := ""
var lb_next := 0.0
var pass_raw := "?"
var pass_key := ""
## your color as sent last (with the candy canes; the owner's SIGNED IN board shows it)
var color_sent := -1
## (build 77) your ban as last told to the Worker ("until:at", "" none, "?"
## not yet this start), and when to ask again while you're banned (has the
## owner or a DEVELOPER lifted it?)
var myban_sent := "?"
var myban_at := 0.0
const MYBAN_EVERY := 60.0
## the owner's SIGNED IN board: every player on the Worker's list [{id, name,
## color, first, banned, until, me}], "" / "loading" / "ok" / "failed", why
## not, and a number that goes up when the list changes
var players_list: Array = []
var players_state := ""
var players_problem := ""
var players_ver := 0
## for the self-test: answers instead of the internet, (url, body) -> {net, code, json};
## and every call made, [url, body]
var fake := Callable()
var calls: Array = []
## (testing from behind a proxy)
var proxy_host := ""
var proxy_port := 0
var tls: TLSOptions
## (the self-test drives update() itself)
var test_run := false


func setup(p_main) -> void:
	main = p_main
	role_sent = str(main.profile.get_value("playfab", "role_sent", "?"))
	if main.nonsaver:
		state = "disabled"


func update(now: float) -> void:
	clock = now
	if state == "disabled":
		return
	# (never from the self-test or a screenshot: no accounts from those)
	if busy or ((main.shot_path != "" or "--selftest" in main.args) and not test_run):
		return
	if not main.identity.ready or not main.roles.loaded:
		return
	# (no account until you have a name)
	if not main.has_saved_name:
		return
	match state:
		"off":
			sign_in()
		"no_connection", "failed":
			if now >= retry_at:
				sign_in()
		"in":
			if now < retry_at:
				return
			if _want_name() != name_sent:
				send_name()
			elif worker != "" and role_key() != role_sent and now >= role_retry_at:
				send_role()
			elif worker != "" and (myban_key() != myban_sent or (myban_key() != "" and now >= myban_at)):
				send_myban()
			elif worker != "" and (now >= lb_next or main.player.color_idx != color_sent):
				update_leaderboard()
			elif now >= ban_check_at:
				_check_banned()


## Sign in with your player ID (a new account the first time).
func sign_in() -> void:
	busy = true
	state = "signing_in"
	problem = ""
	var r: Dictionary = await _call("Client/LoginWithCustomID", {"TitleId": TITLE, "CustomId": main.identity.account(),
		"CreateAccount": true, "InfoRequestParameters": {"GetPlayerProfile": true, "GetUserAccountInfo": true, "GetTitleData": true,
		"TitleDataKeys": ["worker_url"]}})
	busy = false
	if not r.get("net", false):
		state = "no_connection"
		problem = str(r.get("why", ""))
		retry_at = clock + RETRY
		return
	if int(r.get("code", 0)) != 200:
		var ej := _dict(r.get("json"))
		if str(ej.get("error", "")) == "AccountBanned" or int(ej.get("errorCode", 0)) == 1002:
			# the owner banned this account (the SIGNED IN board): the game closes
			# (build 81: spiritB's too again: the owner's bans hold)
			state = "banned"
			problem = ""
			print("PlayFab: this account is banned")
			main.roles.playfab_banned()
			return
		state = "failed"
		problem = _why(r)
		retry_at = clock + RETRY * 2.0
		print("PlayFab: sign-in failed: " + problem)
		return
	var d: Dictionary = _dict(_dict(r.get("json")).get("data"))
	ticket = str(d.get("SessionTicket", ""))
	playfab_id = str(d.get("PlayFabId", ""))
	var info := _dict(d.get("InfoResultPayload"))
	name_sent = str(_dict(info.get("PlayerProfile")).get("DisplayName", ""))
	# (already given a longer name because the plain one was taken: that's it)
	var want := _want_name()
	if name_sent.begins_with(want.substr(0, NAME_MAX - 5) + "-"):
		name_sent = want
	headset_known = str(_dict(_dict(info.get("AccountInfo")).get("AndroidDeviceInfo")).get("AndroidDeviceId", ""))
	pc_slot = str(_dict(_dict(info.get("AccountInfo")).get("IosDeviceInfo")).get("IosDeviceId", ""))
	worker = str(_dict(info.get("TitleData")).get("worker_url", "")).strip_edges()
	state = "in"
	retry_at = 0.0
	ban_check_at = clock + BAN_CHECK
	print("PlayFab: signed in" + (" (new account)" if d.get("NewlyCreated", false) else ""))


## Your name on PlayFab (taken by someone else: with a bit of your ID after it).
func send_name() -> void:
	var want := _want_name()
	busy = true
	for nm in [want, want.substr(0, NAME_MAX - 5) + "-" + main.identity.account().substr(0, 4)]:
		var r: Dictionary = await _call("Client/UpdateUserTitleDisplayName", {"DisplayName": nm}, true)
		if not _went(r):
			busy = false
			return
		if int(r.get("code", 0)) == 200:
			break
		if str(_dict(r.get("json")).get("error", "")) != "NameNotAvailable":
			problem = "name: " + _why(r)
			break
	name_sent = want
	busy = false


## The role tag you should have: OWNER, CO-OWNER, MODERATOR, CUSTOM-name, or
## "" for none (worked out again only when your saved role changes).
func role_key() -> String:
	if main.roles.is_owner:
		return "OWNER"
	var raw := str(main.profile.get_value("roles", "pass", ""))
	if raw != pass_raw:
		pass_raw = raw
		var body := Roles.check_pass(main.roles.my_pass(), main.identity.id)
		var r := str(body.get("role", ""))
		if Roles.is_secret(r):
			r = ""
		pass_key = r if r != "CUSTOM" else "CUSTOM-" + clean(str(body.get("name", "")))
	return pass_key


## Through the Worker: your role as a tag on your PlayFab account (or none).
func send_role() -> void:
	var key := role_key()
	var pk := {}
	if key == "OWNER":
		if main.identity.key == null:
			# (no stamp on the web: the owner's tag comes from the headset)
			role_sent = key
			return
		pk = main.roles.make_pass(main.identity.id, "OWNER")
	elif key != "":
		pk = main.roles.my_pass()
	busy = true
	var r: Dictionary = await _call(worker.trim_suffix("/") + "/role", {"ticket": ticket, "pass": pk if not pk.is_empty() else null})
	busy = false
	if not _went(r):
		return
	if int(r.get("code", 0)) == 200:
		role_sent = key
		main.profile.set_value("playfab", "role_sent", key)
		main.profile.save(main.profile_path)
		if problem.begins_with("role: "):
			problem = ""
		print("PlayFab: role tag " + (key if key != "" else "none"))
	else:
		problem = "role: " + _why(r)
		# (V2.6.1: only the role waits; before, the leaderboard waited too,
		# so it said Loading... for as long as the Worker said no)
		role_retry_at = clock + RETRY * 4.0


## Every 30 minutes, through the Worker: your candy canes (your Shrooms) go
## up, and the top 10 of everyone come back for the leaderboard (post false:
## just the top 10).
func update_leaderboard(post := true) -> void:
	if worker == "":
		return
	busy = true
	lb_next = clock + LB_EVERY
	var body := {"ticket": ticket}
	if post:
		body["value"] = int(main.player.shrooms)
		# (and your color, for the owner's SIGNED IN board)
		color_sent = main.player.color_idx
		body["color"] = color_sent
	var r: Dictionary = await _call(worker.trim_suffix("/") + "/candy", body)
	busy = false
	if not _went(r):
		lb_next = clock + RETRY
		return
	var j := _dict(r.get("json"))
	if int(r.get("code", 0)) != 200:
		lb_state = "failed"
		lb_problem = _why(r)
	else:
		leaderboard.clear()
		var top = j.get("top", [])
		for e in (top if typeof(top) == TYPE_ARRAY else []):
			var d := _dict(e)
			var nm := shown_name(str(d.get("name", "")))
			leaderboard.append({"name": nm if nm != "" else "?", "value": int(d.get("value", 0)), "me": d.get("me", false) == true})
		lb_state = "ok"
		lb_problem = ""
	if main.ui:
		main.ui.dirty = true


## (build 85) Two players named BOBBY who signed in on December 23rd, 2026,
## between 3:15 and 3:40 (UTC): tests of the game, nobody real. They're left
## out of the list (their accounts are still on PlayFab).
const TEST_FROM := "2026-12-23T03:15"
const TEST_TO := "2026-12-23T03:40"


static func test_player(n: String, first: String) -> bool:
	return n == "BOBBY" and first >= TEST_FROM and first < TEST_TO


## The owner's SIGNED IN board: every player on the list, from the Worker.
func fetch_players() -> void:
	if state != "in" or worker == "":
		players_state = "failed"
		players_problem = "PlayFab isn't signed in yet" if state != "in" else "the Worker isn't set up"
		players_ver += 1
		return
	players_state = "loading"
	players_ver += 1
	var r: Dictionary = await _call(worker.trim_suffix("/") + "/players", _staff_body({"ticket": ticket}))
	var j := _dict(r.get("json"))
	if not r.get("net", false) or int(r.get("code", 0)) != 200:
		players_state = "failed"
		players_problem = str(r.get("why", "")) if not r.get("net", false) else _why(r)
	else:
		players_list.clear()
		var got = j.get("players", [])
		for e in (got if typeof(got) == TYPE_ARRAY else []):
			var d := _dict(e)
			if test_player(str(d.get("name", "")), str(d.get("first", ""))):
				continue
			players_list.append({"id": str(d.get("id", "")), "name": shown_name(str(d.get("name", "?"))), "color": int(d.get("color", -1)),
				"first": str(d.get("first", "")), "banned": d.get("banned", false) == true, "until": int(d.get("until", 0)),
				"me": d.get("me", false) == true})
		players_state = "ok"
		players_problem = ""
	players_ver += 1


## The owner bans a player's PlayFab account (hours; 0: until UNBAN), or
## lifts it; then the list again. (V2.8.0: it says what happened once the
## Worker answers, and why not when it can't.)
func ban_player(target: String, hours: int, unban := false, who := "") -> void:
	var verb := "unban" if unban else "ban"
	# (build 77) banning: the owner only; lifting: the owner and the DEVELOPERs
	if main.roles != null and not (main.roles.can_unban() if unban else main.roles.can("ban")):
		main.ui.toast("Couldn't %s: that's only for the owner" % verb if not unban else "Couldn't unban: only the owner and the DEVELOPERs can", Color("#ffa94d"), true)
		return
	if state != "in" or worker == "":
		main.ui.toast("Couldn't %s: %s" % [verb, "PlayFab isn't signed in yet" if state != "in" else "the Worker isn't set up"],
			Color("#ffa94d"), true)
		return
	var body := _staff_body({"ticket": ticket, "target": target})
	if unban:
		body["unban"] = true
	else:
		body["hours"] = hours
	main.ui.toast(("Unbanning " if unban else "Banning ") + (who if who != "" else "them") + "...", Color("#cbb8f0"))
	var r: Dictionary = await _call(worker.trim_suffix("/") + "/ban", body)
	if r.get("net", false) and int(r.get("code", 0)) == 200:
		if unban:
			main.ui.toast("UNBANNED", Color("#7bed9f"), true)
		else:
			main.ui.toast("Banned %s for %s" % [who if who != "" else "them", "good" if hours <= 0 else Roles.fmt_left(hours * 3600)],
				Color("#ff6b6b"), true)
	else:
		main.ui.toast("Couldn't " + verb + ": " + (_why(r) if r.get("net", false) else str(r.get("why", ""))), Color("#ffa94d"), true)
	fetch_players()


## (build 77) Your ban (the owner's BAN from a name tag, saved in this game),
## as the Worker gets it: "until:at", or "" for none.
func myban_key() -> String:
	var b: Dictionary = main.roles.ban
	if b.is_empty() or main.roles.ban_left() <= 0.0:
		return ""
	return "%d:%d" % [int(b.get("until", 0)), int(b.get("at", 0))]


## (build 77) Tell the Worker your ban (so the SIGNED IN board shows it, with
## UNBAN for the owner and the DEVELOPERs), and hear back whether one of them
## has lifted it since it was made: then it's gone here too.
func send_myban() -> void:
	var key := myban_key()
	myban_at = clock + MYBAN_EVERY
	var b: Dictionary = main.roles.ban
	var body := {"ticket": ticket, "until": int(b.get("until", 0)) if key != "" else 0, "at": int(b.get("at", 0)) if key != "" else 0}
	busy = true
	var r: Dictionary = await _call(worker.trim_suffix("/") + "/myban", body)
	busy = false
	if not _went(r):
		return
	# (an older Worker doesn't know this: not again until the ban changes)
	myban_sent = key
	if int(r.get("code", 0)) != 200:
		return
	var lifted := float(_dict(r.get("json")).get("unbanned", 0))
	if key != "" and lifted > 0.0 and main.roles.lifted(lifted):
		# (and the list hears it's gone)
		myban_sent = "?"


## (V2.8.0) Banned since this game signed in? A quiet sign-in tells (no new
## account): BANNED, and the game closes.
func _check_banned() -> void:
	ban_check_at = clock + BAN_CHECK
	busy = true
	var r: Dictionary = await _call("Client/LoginWithCustomID", {"TitleId": TITLE, "CustomId": main.identity.account(), "CreateAccount": false})
	busy = false
	if not r.get("net", false):
		return
	var ej := _dict(r.get("json"))
	if int(r.get("code", 0)) != 200 and (str(ej.get("error", "")) == "AccountBanned" or int(ej.get("errorCode", 0)) == 1002):
		state = "banned"
		problem = ""
		print("PlayFab: this account was banned")
		main.roles.playfab_banned()
		return
	if int(r.get("code", 0)) == 200:
		# (a fresh ticket, while we're at it)
		var t := str(_dict(_dict(r.get("json")).get("data")).get("SessionTicket", ""))
		if t != "":
			ticket = t


## A PlayFab name the way the game shows it: without the "-NGEW" the game
## added to make it unique on PlayFab (names in the game can't have a "-",
## so a dash and 4 letters at the end are always ours): "YOU-NGEW" -> "YOU".
static func shown_name(n: String) -> String:
	var i := n.rfind("-")
	if i > 0 and n.length() - i == 5:
		return n.left(i)
	return n


## A custom role's name as a tag (capital letters, numbers and _).
static func clean(n: String) -> String:
	var out := ""
	for ch in n.to_upper().substr(0, 14):
		out += ch if "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".contains(ch) else "_"
	return out


func _want_name() -> String:
	var n := str(main.player.pname).strip_edges()
	if n == "":
		return name_sent
	if n.length() < NAME_MIN:
		n += "-" + main.identity.account().substr(0, 4)
	return n.substr(0, NAME_MAX)


## Did a call (after signing in) go through? No internet: try again in a bit;
## signed out (PlayFab forgot us after a day): sign in again.
func _went(r: Dictionary) -> bool:
	if not r.get("net", false):
		retry_at = clock + RETRY
		return false
	var err := str(_dict(r.get("json")).get("error", ""))
	if int(r.get("code", 0)) == 401 or err == "NotAuthenticated":
		state = "off"
		return false
	return true


func _why(r: Dictionary) -> String:
	var j := _dict(r.get("json"))
	var why := str(j.get("errorMessage", j.get("problem", j.get("error", ""))))
	why = why if why != "" else "error %d" % int(r.get("code", 0))
	return why + worker_hint(why)


## (V2.7.0) The Worker says the owner isn't the owner (or their stamp doesn't
## check out): it still has old code, from before the owner's new headset.
func worker_hint(why: String) -> String:
	if main == null or main.roles == null or not main.roles.owner_things():
		return ""
	if why == "only the owner" or why.contains("stamp doesn't check out"):
		if main.roles.is_owner:
			return " (your Cloudflare Worker still has old code: put the new code on it and Deploy)"
		return " (the game's Cloudflare Worker still has old code: ask the developer to update it)"
	return ""


## (V2.9.0) The owner's SIGNED IN board calls, from a DEVELOPER or a
## CO-DEVELOPER: their pass goes along (the Worker checks it's the developer's).
func _staff_body(body: Dictionary) -> Dictionary:
	if main != null and main.roles != null and not main.roles.is_owner:
		var pk: Dictionary = main.roles.my_pass()
		if not pk.is_empty():
			body["pass"] = pk
	return body


static func _dict(v) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


## One call to PlayFab (or the Worker): {net: reached it?, code, json}.
## (build 119) as_ticket: signed in as somebody else than this game is (PcLogin)
func _call(url: String, body: Dictionary, signed_in := false, as_ticket := "") -> Dictionary:
	if not url.begins_with("https://"):
		url = API + url
	calls.append([url, body, (as_ticket if as_ticket != "" else ticket) if signed_in else ""])
	if calls.size() > 40:
		calls.pop_front()
	if fake.is_valid():
		return fake.call(url, body)
	var http := HTTPRequest.new()
	http.timeout = 15.0
	# (plain answers: Godot can't unzip PlayFab's zipped ones)
	http.accept_gzip = false
	if proxy_host != "":
		http.set_https_proxy(proxy_host, proxy_port)
	if tls:
		http.set_tls_options(tls)
	add_child(http)
	var hs := PackedStringArray(["Content-Type: application/json"])
	if signed_in:
		hs.append("X-Authorization: " + (as_ticket if as_ticket != "" else ticket))
	var err := http.request(url, hs, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"net": false, "why": "request error %d" % err}
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"net": false, "why": NET_WHY.get(int(res[0]), "error %d" % int(res[0]))}
	var j = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return {"net": true, "code": int(res[1]), "json": j if typeof(j) == TYPE_DICTIONARY else {}}


## The line at the bottom of the SERVERS board.
func board_text() -> String:
	match state:
		"in":
			var t := "PlayFab: signed in" + (" as " + name_sent if name_sent != "" else "")
			var save: String = main.online.line() if main.online else ""
			return t + ("  ·  " + save if save != "" else "") + ("  ·  " + problem if problem != "" else "")
		"no_connection":
			return "PlayFab: can't connect" + (" (" + problem + ")" if problem != "" else "") + ", trying again"
		"failed":
			return "PlayFab: couldn't sign in: " + problem
		"disabled":
			return "PlayFab: off in this copy"
		"banned":
			return "PlayFab: this account is banned"
	if not main.has_saved_name:
		return "PlayFab: signs in once you have a name"
	return "PlayFab: signing in..."


func board_color() -> Color:
	match state:
		"in":
			return GREEN if problem == "" and (main.online == null or main.online.problem == "") else YELLOW
		"no_connection", "failed", "banned":
			return RED
		"disabled":
			return GRAY
	return YELLOW
