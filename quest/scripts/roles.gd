class_name Roles
extends RefCounted
## Who's who: the OWNER, roles (CO-OWNER, MODERATOR and custom ones) and bans.
##
## The owner is whoever has the owner's ID (below, as a puzzle), so the secret
## stamp that ID is made from: nobody else can have it, and rooms check it.
## (Until build 106 the owner's name counted too, from before IDs were stamps:
## with a new name the owner lost the vents and the nametag.)
##
## Roles are passes the owner's game stamps: "this ID is a MODERATOR". Nobody
## can fake one without the owner's stamp. A pass you get is saved and counts
## from your next start ("restart your game to receive it").
##
## Someone the owner makes an OWNER (like the owner's own computer, which has
## its own ID) can give roles too: their passes carry their OWNER pass along
## as proof. That proof has to be stamped by the owner's own stamp, so an
## OWNER made that way can't hand the power on again.
##
## Bans are stamped too, by the owner or a CO-OWNER: the banned player's game
## checks the stamp, saves the ban and closes. Until it runs out (internet
## time, online or offline) the SERVERS board is a red screen: no multiplayer.
##
## (Build 77) Every role given before ROLES_RESET_AT stopped counting (the
## owner's own headsets are the owner by their IDs, so nothing changed for
## them), and PICKLES wasn't an owner for a while (build 80: he is again,
## by his ID; still no bans and no spiritB things: those are the owner's). Only
## the owner's own stamp bans now (nobody else sets how long someone can't
## play), and the time left goes by the internet's clock counted by the
## game's own clock: changing the headset's clock does nothing, online or
## offline. The owner and the DEVELOPERs and CO-DEVELOPERs can lift a ban
## (the SIGNED IN board's UNBAN reaches the player's game through the
## Worker), and the DEVELOPERs and CO-DEVELOPERs can lift their own.
##
## (Build 82) FIN is an owner too, by his ID (here in the game, not the
## Worker): with the Developer menu and the DEVELOPER cap, but the OWNER
## nametag, and only his own things to wear (see FIN_ID_SHA).

## The owner's ID as puzzle pieces: a letter and its place, mixed up. The
## game puts each letter in its place to get the ID back.
const P1 := "A18"
const P2 := "J16"
const P3 := "D12"
const P4 := "Y19"
const P5 := "U8"
const P6 := "H7"
const P7 := "H20"
const P8 := "Y4"
const P9 := "815"
const P10 := "Q1"
const P11 := "K10"
const P12 := "N6"
const P13 := "617"
const P14 := "G9"
const P15 := "214"
const P16 := "T3"
const P17 := "T2"
const P18 := "N13"
const P19 := "45"
const P20 := "911"
## (V2.5.2) The owner's ID on their headset now, as a puzzle the same way.
## The first one above still counts too (the passes and bans it stamped
## stay good).
const Q1 := "Z15"
const Q2 := "Z13"
const Q3 := "R7"
const Q4 := "Z5"
const Q5 := "R1"
const Q6 := "K19"
const Q7 := "M3"
const Q8 := "P17"
const Q9 := "B6"
const Q10 := "C14"
const Q11 := "410"
const Q12 := "28"
const Q13 := "S18"
const Q14 := "N11"
const Q15 := "G20"
const Q16 := "M2"
const Q17 := "E9"
const Q18 := "X16"
const Q19 := "612"
const Q20 := "S4"
## (V2.8.0) PICKLES is an owner too: his ID, in pieces the same way
const R1 := "K12"
const R2 := "C19"
const R3 := "615"
const R4 := "N1"
const R5 := "716"
const R6 := "L6"
const R7 := "Z13"
const R8 := "A3"
const R9 := "24"
const R10 := "910"
const R11 := "H20"
const R12 := "317"
const R13 := "N5"
const R14 := "C2"
const R15 := "M14"
const R16 := "L18"
const R17 := "X8"
const R18 := "X7"
const R19 := "P11"
const R20 := "J9"
## (build 82) FIN is an owner like PICKLES: his in-game ID, as a fingerprint
## (the ID itself isn't in here). Here in the game only (no pass to give him,
## nothing on the Worker). He has the Developer menu (its Objects tab too) and
## the DEVELOPER cap, but the OWNER nametag; and he wears only his own things:
## the SHARK FIN, that cap and that nametag (no other hats, no badges).
const FIN_ID_SHA := "eb7c39c744bb8aad11df38d3bd89994fd405b52b7914d6618abe26351ad03ea2"
## what FIN may wear: the SHARK FIN, (build 84) the GIFT BOX from his Christmas
## present, the cap, the nametag
const FIN_ITEMS := ["sharkfin", "gift_box", "role_hat", "nametag"]
## (build 106) what the owner had before Patch 2 started everyone over, and
## nobody can get any more: the owner's headset has them back
const OWNER_HAD := ["og_badge", "candycane", "xmas_badge"]
## (build 111) two friends get back what they had before Patch 2, too: PICKLES
## and spiritB, by the fingerprints of their new headsets' IDs (the IDs aren't in
## here). "badge" is the secret one ("???" until you have it).
const FRIENDS := ["dd51b0021b6f642b86f2620a326e7e65def9d40aa598e1a747a108412f7ee461",
	"8f1f0a60a8c79fbcfd0f9974405b2d510ed704fe275060df77cdfe0734f9dd96"]
const FRIENDS_HAD := ["og_badge", "candycane", "xmas_badge", "badge"]

const ROLE_INFO := {
	"OWNER": {"color": Color("#ffd43b"), "perms": {"test": true, "badge": true, "tag": true, "ban": true}},
	# (V2.9.0) CO-OWNERs get a cap too (the role cap: the first staff role with
	# one). (Build 77: no bans: only the owner sets how long someone can't play.)
	"CO-OWNER": {"color": Color("#ff9f43"), "perms": {"test": true, "badge": true, "tag": true, "ban": false, "hat": true}},
	"MODERATOR": {"color": Color("#ff4d4d"), "perms": {"test": true, "badge": true, "tag": true, "ban": false}},
	# V2.3: Content Creator, two of them with the same name: green (5 likes, 100
	# views) and red (15 likes, 500 views). Badge CC, a CC cap, and the nametag.
	"CONTENT CREATOR": {"color": Color("#40c057"), "name": "Content Creator", "badge": "CC", "need": "5 likes 100 views",
		"perms": {"test": false, "badge": true, "tag": true, "ban": false, "hat": true}},
	"CONTENT CREATOR+": {"color": Color("#fa5252"), "name": "Content Creator", "badge": "CC", "need": "15 likes 500 views",
		"perms": {"test": false, "badge": true, "tag": true, "ban": false, "hat": true}},
	# V2.9.0: only the developer gives these two (nobody else even sees them).
	# Both get the Developer menu (DEV SETTINGS) and the mod vents with all the
	# owner's things in there. DEVELOPER: its Objects tab too, the nametag, the
	# badge and the cap. CO-DEVELOPER (V2.8.0 called it JUNIOR DEVELOPER): no
	# Objects tab, the nametag and the badge.
	"DEVELOPER": {"color": Color("#b197fc"), "perms": {"test": true, "badge": true, "tag": true, "ban": false, "hat": true, "dev": true}},
	"CO-DEVELOPER": {"color": Color("#74c0fc"), "perms": {"test": true, "badge": true, "tag": true, "ban": false, "dev": true}},
	# (V2.8.0's passes for it still count: the same role, shown as CO-DEVELOPER)
	"JUNIOR-DEVELOPER": {"color": Color("#74c0fc"), "name": "CO-DEVELOPER",
		"perms": {"test": true, "badge": true, "tag": true, "ban": false, "dev": true}},
	# (build 91) BETA TESTER: only the developer gives it, and nobody can see who
	# has it: no nametag, no badge, no cap, no tag on PlayFab, and no other game
	# is ever told. It comes on top of whatever role someone has, and opens the
	# test menus (Ingame console, Budget, Testing).
	"BETA TESTER": {"color": Color("#63e6be"), "perms": {"test": true, "badge": false, "tag": false, "ban": false}},
	# (build 110) GUS isn't a role: it lets someone see GUS, the owner's chatbot,
	# and talk to him (SEE GUS in the role giver, the developer only). On top of
	# whatever role they have, counts at once, and nobody else is told.
	"GUS": {"color": Color("#ffe8cc"), "perms": {"test": false, "badge": false, "tag": false, "ban": false}},
}
const SECRET_ROLES := ["BETA TESTER", "GUS"]
## (V2.9.0) the roles only the developer gives (the Developer menu's roles)
const DEV_ROLES := ["DEVELOPER", "CO-DEVELOPER", "JUNIOR-DEVELOPER"]
## what the developer (the owner's own headset) may do: all the owner's, and
## the DEVELOPER cap
const DEV_OWNER_PERMS := {"test": true, "badge": true, "tag": true, "ban": true, "hat": true, "dev": true}
## (V2.8.0) the developer: the owner's own headset (an owner too)
const DEV_COLOR := Color("#b197fc")
const CUSTOM_COLOR := Color("#4dabf7")
## who may use the VENTS (and DEATH, the scythes and the JUMPSCARE)
const VENT_ROLES := ["OWNER", "CO-OWNER", "MODERATOR"]
## how old a kick or jumpscare may be (seconds, the internet's clock)
const HIT_MAX_AGE := 300.0
## (build 77) the roles reset: passes stamped before this (internet time) don't
## count, whoever stamped them; the owner gives roles again from here
const ROLES_RESET_AT := 1797632880
## (build 81) why someone's banned: the BAN menu's reasons (one must be picked)
## (build 91: the first one was called "Hate speech" before)
const BAN_REASONS := ["Swearing", "Toxicity", "Cheating", "Harassment"]
## (build 81) banned by this update (the owner): spiritB's and EntityVR's
## accounts, by their PlayFab IDs and spiritB's in-game ID (hashed: the IDs
## themselves aren't in here), for 2 days and 5 minutes from when their game
## gets it; once a game has had it, never again (UPDATE_BAN_KEY)
const UPDATE_BANS := ["9c3ad54bf9cbd5d26a2af2ad08840afc7cfec2c40dbdbab291885a05229597d4",
	"78f59adeaa6923b9c0d47ffff94383d60a2cb46e9e8628a49c760b6866cee96a",
	"b7e026a2cdaf88afe6c2c6acc6d2d47333bf4902fbad792fe03decac27743333",
	"c84f973fcd9f42c360bc1813abc74723e11ac7f76c99ce90a44037891b75ec4c",
	"10877f8abe0f4cfddc6347e4414bc0d09052e3fd35fc02b15fa84f2b7de414f4",
	"7e9af11dd885543d8b6787264d4d8ca6cfc78eccffcd138297a8ebcf74fd39af"]
const UPDATE_BAN_SECS := 2 * 86400 + 5 * 60
const UPDATE_BAN_WHY := "Swearing"
const UPDATE_BAN_KEY := "b81"
## (build 77) while banned: the time left is saved this often (msec), and the
## internet's time asked again this often, so it's right offline too
const BAN_SAVE_EVERY := 30000
const TIME_ASK_EVERY := 300000
## y, mo (months), d, h, m, s in seconds
const UNITS := {"y": 31536000, "mo": 2592000, "d": 86400, "h": 3600, "m": 60, "s": 1}
const UNIT_ORDER := ["y", "mo", "d", "h", "m", "s"]

## for the self-test only: someone else plays the owner (and, build 77, the
## owner's first headset on its own: an owner who isn't the developer)
static var test_owner_id := ""
static var test_first_owner_id := ""
static var _owner_cache := ""
static var _first_cache := ""
static var _pickles_cache := ""
## (self-test) someone else plays PICKLES
static var test_pickles_id := ""
## (self-test, build 82) someone else plays FIN
static var test_fin_id := ""
## (self-test, build 111) others play the two friends: [PICKLES, spiritB]
static var test_friends := ["", ""]
## (self-test) more hashed IDs this update bans
static var test_update_bans: Array = []

var main
var identity: Identity
var player: VRPlayer
## your role as of this start: the checked pass body ({} = none)
var role := {}
## (build 91) you're a BETA TESTER too (nobody else can see it)
var beta := false
## (build 110) you may see GUS (the owner let you; the owner does anyway)
var gus := false
var is_owner := false
## (V2.8.0) the developer: the owner, on the owner's own headset now
var is_developer := false
## (build 82) FIN, as an owner (his ID, the name FIN and the OWNER badge)
var is_fin := false
## your ban: {"until": internet time, "at": when it was made, "left": seconds
## left the last time the internet's clock said (build 77)} ({} = none)
var ban := {}
## (build 77) the ban's time left as last worked out, and this game's clock
## then (msec): offline it counts down from there, by the game's own clock
var left_base := 0.0
var left_ticks := 0
var left_saved_at := 0
## (build 81) the IDs last checked against this update's bans
var update_checked := ""
## (build 82) what keep_fin_things() last saw: FIN's game? may wear the fin?
var fin_seen := ""
## the owner's saved custom roles: [{"name", "perms"}]
var customs: Array = []
## closes the game when you get banned (the self-test swaps it out)
var quit_fn: Callable
var loaded := false
var offset_saved := false
var quit_at := -1.0


func setup(p_main) -> void:
	main = p_main
	identity = main.identity
	player = main.player
	quit_fn = func() -> void: main.get_tree().quit()


# =============================================================== the owner

## The owner's ID (on their headset now): the puzzle put back together.
static func owner_id() -> String:
	if test_owner_id != "":
		return test_owner_id
	if _owner_cache == "":
		_owner_cache = _solve([Q1, Q2, Q3, Q4, Q5, Q6, Q7, Q8, Q9, Q10, Q11, Q12, Q13, Q14, Q15, Q16, Q17, Q18, Q19, Q20])
	return _owner_cache


## The owner's first ID (its passes, bans and kicks still count).
static func first_owner_id() -> String:
	if test_first_owner_id != "":
		return test_first_owner_id
	if test_owner_id != "":
		return test_owner_id
	if _first_cache == "":
		_first_cache = _solve([P1, P2, P3, P4, P5, P6, P7, P8, P9, P10, P11, P12, P13, P14, P15, P16, P17, P18, P19, P20])
	return _first_cache


## (V2.8.0) PICKLES' ID (he's an owner: build 77 took it away, build 80 put
## it back; and his jar and his board).
static func pickles_id() -> String:
	if test_pickles_id != "":
		return test_pickles_id
	if _pickles_cache == "":
		_pickles_cache = _solve([R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11, R12, R13, R14, R15, R16, R17, R18, R19, R20])
	return _pickles_cache


## Is this one of the owners' IDs? (the owner's two headsets, PICKLES: out
## in build 77, back in build 80; and build 82, FIN)
static func is_owner_id(id: String) -> bool:
	return id != "" and (id == owner_id() or id == first_owner_id() or id == pickles_id() or is_fin_id(id))


## (build 82) Is this FIN's in-game ID?
static func is_fin_id(id: String) -> bool:
	if id == "":
		return false
	if test_fin_id != "":
		return id == test_fin_id
	return id.sha256_text() == FIN_ID_SHA


## (build 111) Is this one of the two friends' new headsets? (the ID its stamp
## makes by itself: it stays the same if it's tied to an older one later)
static func is_friend(id: String) -> bool:
	return friend(id) >= 0


## Which one: 0 is PICKLES, 1 is spiritB (-1: nobody of them).
static func friend(id: String) -> int:
	if id == "":
		return -1
	var k := test_friends.find(id)
	return k if k >= 0 else FRIENDS.find(id.sha256_text())


## (build 111) PICKLES' in-game ID, his old headset's or his new one's: for his
## own things (the jar, the 64 CONTROLLER). An owner is only who has the old one.
static func is_pickles_id(id: String) -> bool:
	return id != "" and (id == pickles_id() or friend(id) == 0)


## (V2.8.0, build 73) Is this one of the owner's own headsets (not PICKLES)?
## Bans and spiritB's things are theirs only.
static func is_main_owner_id(id: String) -> bool:
	return id != "" and (id == owner_id() or id == first_owner_id())


## (V2.8.0) Is this the developer (the owner's own headset now)?
static func is_developer_id(id: String) -> bool:
	return id != "" and id == owner_id()


static func _solve(pieces: Array) -> String:
	var spots := []
	spots.resize(20)
	for p in pieces:
		spots[int(str(p).substr(1)) - 1] = str(p)[0]
	return "".join(spots)


## Every frame: once the internet's time is known, keep it for offline days.
func poll() -> void:
	# banned: the game closes a moment after the BANNED message
	if quit_at > 0.0 and Time.get_ticks_msec() * 0.001 >= quit_at:
		quit_at = -1.0
		if quit_fn.is_valid():
			quit_fn.call()
	if identity.time_known and not offset_saved:
		offset_saved = true
		main.profile.set_value("roles", "time_offset", identity.time_offset)
		main.profile.save(main.profile_path)
	# (build 77) the internet's time, asked again now and then (this game's own
	# clock stops while the headset sleeps)
	if identity.time_known and identity.asked_ago() > TIME_ASK_EVERY and main is Node:
		identity.fetch_time(main)
	# (build 81) banned by this update? (checked again once PlayFab says who
	# this is)
	check_update_ban()
	# (build 82) the SHARK FIN, and FIN's own things only
	keep_fin_things()
	# banned: the time left saved now and then (for starting offline)
	if not ban.is_empty() and identity.net_now() > 0.0 and Time.get_ticks_msec() - left_saved_at > BAN_SAVE_EVERY:
		left_saved_at = Time.get_ticks_msec()
		ban["left"] = ban_left()
		main.profile.set_value("roles", "ban", JSON.stringify(ban))
		main.profile.save(main.profile_path)


## Who you are, checked again: by your ID alone, whatever your name is.
func refresh() -> void:
	is_owner = identity.ready and identity.key != null and is_owner_id(identity.id)
	is_developer = is_owner and is_developer_id(identity.id)
	is_fin = is_owner and is_fin_id(identity.id)


# =============================================================== your role

## At start (once your ID is ready): your saved pass, ban and custom roles.
## The OWNER badge belongs to the owner's ID only now (it was free in
## V1.0.2), and the owner's ID always has it.
## (build 119) the saved role and ban, to see if another device changed them
func load_key() -> String:
	var out := ""
	for k in ["pass", "beta", "gus", "ban", "customs"]:
		out += str(main.profile.get_value("roles", k, "")) + "|"
	return out


func load_saved() -> void:
	if not identity.ready:
		return
	loaded = true
	var prof: ConfigFile = main.profile
	role = {}
	var pk = _json(str(prof.get_value("roles", "pass", "")))
	if typeof(pk) == TYPE_DICTIONARY:
		role = check_pass(pk, identity.id)
	if is_secret(str(role.get("role", ""))):
		role = {} # (that one has its own place)
	var sk = _json(str(prof.get_value("roles", "beta", "")))
	beta = typeof(sk) == TYPE_DICTIONARY and str(check_pass(sk, identity.id).get("role", "")) == "BETA TESTER"
	gus = not gus_body(gus_pass()).is_empty()
	var bk = _json(str(prof.get_value("roles", "ban", "")))
	ban = bk if typeof(bk) == TYPE_DICTIONARY else {}
	var cs = _json(str(prof.get_value("roles", "customs", "")))
	customs = cs if typeof(cs) == TYPE_ARRAY else []
	if not identity.time_known:
		# the internet's time from last time, until we hear it again
		identity.time_offset = float(prof.get_value("roles", "time_offset", 0.0))
	# (build 77) offline, the ban counts down from what was left the last time
	# the internet's clock said (a ban from before build 77: from its end)
	if not ban.is_empty():
		left_base = float(ban.get("left", float(ban.get("until", 0)) - identity.now_unix()))
		left_ticks = Time.get_ticks_msec()
	var changed := false
	if is_owner_id(identity.id):
		if not player.owned.has("owner_badge"):
			player.owned.append("owner_badge")
			changed = true
		if is_main_owner_id(identity.id):
			for it in OWNER_HAD:
				if not player.owned.has(it):
					player.owned.append(it)
					changed = true
	elif player.owned.has("owner_badge"):
		# (every copy of it)
		while player.owned.has("owner_badge"):
			player.owned.remove_at(player.owned.find("owner_badge"))
		if player.face_badge == "owner_badge":
			player.set_face_badge("")
		changed = true
	if is_friend(identity.account()):
		for it in FRIENDS_HAD:
			if it == "badge":
				changed = changed or not player.badge
				player.badge = true
			elif not player.owned.has(it):
				player.owned.append(it)
				changed = true
	refresh()
	# what your role lets you wear (kept in step with the role each start)
	var p := perms()
	for item in ["role_badge", "nametag", "role_hat"]:
		var key: String = {"role_badge": "badge", "nametag": "tag", "role_hat": "hat"}[item]
		# (the owner wears the OWNER badge; the developer, and an owner the
		# developer made a DEVELOPER or CO-DEVELOPER, get that role's one too)
		var allowed: bool = p.get(key, false) and not (item == "role_badge" and is_owner and not is_developer and dev_pass() == "")
		if allowed and not player.owned.has(item):
			player.owned.append(item)
			changed = true
		elif not allowed and player.owned.has(item):
			player.owned.remove_at(player.owned.find(item))
			changed = true
	if not player.owned.has("nametag"):
		player.nametag_on = false
	if player.hat == "role_hat" and not player.owned.has("role_hat"):
		player.set_hat("")
	Badges.role_badge = {"text": badge_text(), "name": role_name(), "color": role_color(), "cap": cap_text(), "cap_color": cap_color()} \
		if role_name() != "" else {}
	if player.hat == "role_hat":
		# (remade, now its role is known)
		player.set_hat("role_hat")
	# (re)make the badge you wear, now its role is known
	player.set_face_badge(player.face_badge if player.owned.has(player.face_badge) else "")
	player.set_tags(role_name(), role_color(), identity.id)
	if changed:
		main.save_shop()


static func _json(s: String):
	if s == "":
		return null
	return JSON.parse_string(s)


## What you're allowed to do: test (the console, Budget and Testing menus),
## badge, tag (nametag), ban, hat (the role cap), dev (the Developer menu).
func perms() -> Dictionary:
	var p: Dictionary = perms_of(role)
	if is_owner:
		# (build 82: FIN gets the developer's too: the Developer menu and the cap)
		p = DEV_OWNER_PERMS if is_developer or is_fin or dev_pass() == "DEVELOPER" else ROLE_INFO["OWNER"]["perms"]
	# (build 77) bans (how long someone can't play): the owners only (build
	# 81: PICKLES too), whatever a pass says
	if bool(p.get("ban", false)) != is_owner:
		p = p.duplicate()
		p["ban"] = is_owner
	if beta and not bool(p.get("test", false)):
		p = p.duplicate()
		p["test"] = true
	return p


## (V2.9.1) The DEVELOPER or CO-DEVELOPER role your pass gives you ("" if
## not): an owner (like PICKLES) can have one too, from the developer.
func dev_pass() -> String:
	var r := str(role.get("role", ""))
	return r if is_dev_role(r) else ""


## (V2.9.0) A role's perms: a real role's are its role's as they are now (a
## role that gets more, like the CO-OWNER's cap, gets it for passes given
## before too); a custom role's are what its pass says.
static func perms_of(body: Dictionary) -> Dictionary:
	if body.is_empty():
		return {}
	var r := str(body.get("role", ""))
	if ROLE_INFO.has(r):
		return ROLE_INFO[r]["perms"]
	var p = body.get("perms", {})
	return p if typeof(p) == TYPE_DICTIONARY else {}


## (V2.9.0) One of the developer's roles (DEVELOPER, CO-DEVELOPER)?
static func is_dev_role(r: String) -> bool:
	return r in DEV_ROLES


## (build 91) A role nobody sees (BETA TESTER)?
static func is_secret(r: String) -> bool:
	return r in SECRET_ROLES


## The roles only the developer gives.
static func only_dev_gives(r: String) -> bool:
	return is_dev_role(r) or is_secret(r)


## (V2.9.0) Is that the name of a real role (OWNER, DEVELOPER, CO-DEVELOPER,
## Content Creator...)? Custom roles can't be called that.
static func is_real_name(n: String) -> bool:
	var k := n.strip_edges().to_upper().replace(" ", "").replace("-", "").replace("_", "")
	for r in ROLE_INFO:
		for shown in [str(r), str(ROLE_INFO[r].get("name", r))]:
			if shown.to_upper().replace(" ", "").replace("-", "").replace("_", "").replace("+", "") == k.replace("+", ""):
				return true
	return false


func can(what: String) -> bool:
	return bool(perms().get(what, false))


## The owner menus (console, Budget, Testing): the owner and roles allowed
## to, nobody else.
func can_test() -> bool:
	return can("test")


## Can you give roles (the role giver)? The owner, and anyone the owner's own
## stamp made an OWNER.
func can_give() -> bool:
	return is_owner or (str(role.get("role", "")) == "OWNER" and not role.has("proof"))


## (build 77) Can you lift your own ban (the SERVERS board's UNBAN)? The
## owner, an OWNER the owner made, the DEVELOPERs and CO-DEVELOPERs, and
## (build 81) spiritB. Not a ban from the owner's own headsets: those hold.
func can_unban_self() -> bool:
	if bool(ban.get("owner", false)):
		return false
	return can_give() or is_dev_role(str(role.get("role", ""))) or (main.vents != null and main.vents.is_spirit())


## (build 81) Why you're banned ("" if the ban didn't say).
func ban_reason() -> String:
	return why_shown(str(ban.get("why", "")))


## (build 91) A reason as it's called now (bans from before still say the old
## name).
static func why_shown(why: String) -> String:
	return BAN_REASONS[0] if why.begins_with("Hate speech") else why


## (build 77) Can you lift other players' bans (the SIGNED IN board's UNBAN)?
## The owner, and the DEVELOPERs and CO-DEVELOPERs.
func can_unban() -> bool:
	return owner_things()


## The VENTS: the owner, OWNERs, CO-OWNERs and MODERATORs, and (V2.9.0) the
## DEVELOPERs and CO-DEVELOPERs (not custom roles).
func can_vent() -> bool:
	return is_owner or str(role.get("role", "")) in VENT_ROLES or is_dev_role(str(role.get("role", "")))


## (V2.9.0) The owner's things in the mod vents (the SIGNED IN and SERVERS
## boards, KICKABLE, the PICKLES and SPIRITB boards): the owner, and the
## DEVELOPERs and CO-DEVELOPERs the developer made.
func owner_things() -> bool:
	return is_owner or is_dev_role(str(role.get("role", "")))


## (V2.8.0, build 73) The owner on their own headsets (not PICKLES): both
## friends' boards (PICKLES and SPIRITB) are theirs too.
func main_owner() -> bool:
	return is_owner and identity != null and is_main_owner_id(identity.id)


## Your own saved pass (what you send as proof), or {}.
func my_pass() -> Dictionary:
	var pk = _json(str(main.profile.get_value("roles", "pass", "")))
	return pk if typeof(pk) == TYPE_DICTIONARY else {}


func role_name() -> String:
	if is_owner:
		if is_developer:
			return "DEVELOPER"
		# (V2.9.1) an owner the developer made a DEVELOPER or CO-DEVELOPER
		return display(role) if dev_pass() != "" else "OWNER"
	return display(role)


func role_color() -> Color:
	if is_owner:
		if is_developer:
			return DEV_COLOR
		return color_of(role) if dev_pass() != "" else ROLE_INFO["OWNER"]["color"]
	return color_of(role)


## (V2.8.0) The Developer menu (DEV SETTINGS): the developer, and (V2.9.0)
## DEVELOPERs and CO-DEVELOPERs; its Objects tab: the developer and DEVELOPERs.
## (Build 82: and FIN, both.)
func can_dev() -> bool:
	return is_developer or is_fin or is_dev_role(str(role.get("role", "")))


func can_dev_objects() -> bool:
	return is_developer or is_fin or str(role.get("role", "")) == "DEVELOPER"


## What your role's badge (and cap) says: CC for a Content Creator, else its name.
func badge_text() -> String:
	return badge_of(role_name())


## (build 82) What your cap says, and its color: your badge's words in your
## role's color, but FIN's is the DEVELOPER cap (his nametag says OWNER).
func cap_text() -> String:
	return "DEVELOPER" if is_fin else badge_text()


func cap_color() -> Color:
	return DEV_COLOR if is_fin else role_color()


static func display(body: Dictionary) -> String:
	if body.is_empty():
		return ""
	var r := str(body.get("role", ""))
	if r == "CUSTOM":
		return str(body.get("name", "ROLE"))
	return str(ROLE_INFO[r].get("name", r)) if ROLE_INFO.has(r) else r


## A role's badge words, from the name it shows (Content Creator: CC).
static func badge_of(role_name_shown: String) -> String:
	for r in ROLE_INFO:
		if str(ROLE_INFO[r].get("name", "")) == role_name_shown and ROLE_INFO[r].has("badge"):
			return str(ROLE_INFO[r]["badge"])
	return role_name_shown


static func color_of(body: Dictionary) -> Color:
	var r := str(body.get("role", ""))
	return ROLE_INFO[r]["color"] if ROLE_INFO.has(r) else CUSTOM_COLOR


# ================================================================== passes

## The owner stamps a pass: this ID gets this role (perms for a custom one).
func make_pass(target_id: String, r: String, custom_name := "", custom_perms := {}) -> Dictionary:
	var p: Dictionary = ROLE_INFO[r]["perms"] if ROLE_INFO.has(r) else {"test": bool(custom_perms.get("test", false)),
		"badge": bool(custom_perms.get("badge", false)), "tag": bool(custom_perms.get("tag", false)), "ban": false}
	var body := {"v": 1, "id": target_id, "role": r, "name": custom_name.substr(0, 14), "perms": p,
		"at": int(identity.now_unix()), "by": identity.pub_pem}
	if not is_owner:
		body["proof"] = my_pass()
	return {"p": body, "s": identity.sign(Identity.canon(body))}


## A pass, checked: stamped by the owner (or by an OWNER the owner made, with
## their OWNER pass as proof), for this ID. Its body, or {}.
static func check_pass(pk: Dictionary, holder_id: String) -> Dictionary:
	if typeof(pk.get("p")) != TYPE_DICTIONARY:
		return {}
	var body: Dictionary = pk["p"]
	if str(body.get("id", "")) != holder_id or holder_id == "":
		return {}
	# (build 77) the roles reset: stamped before it, it doesn't count
	if float(body.get("at", 0)) < ROLES_RESET_AT:
		return {}
	var by := str(body.get("by", ""))
	if not is_owner_id(Identity.id_of(by)) and not giver_ok(body.get("proof"), by):
		return {}
	if not Identity.verify(by, Identity.canon(body), str(pk.get("s", ""))):
		return {}
	var r := str(body.get("role", ""))
	if not ROLE_INFO.has(r) and r != "CUSTOM":
		return {}
	# (V2.9.0) DEVELOPER and CO-DEVELOPER: only from the developer's own stamp
	# (build 91: and BETA TESTER)
	if only_dev_gives(r) and not is_developer_id(Identity.id_of(by)):
		return {}
	return body


## Is this the OWNER pass of whoever stamped with "by", stamped by the owner's
## own stamp (not passed on again)?
static func giver_ok(proof, by: String) -> bool:
	if typeof(proof) != TYPE_DICTIONARY or typeof(proof.get("p")) != TYPE_DICTIONARY:
		return false
	var pb: Dictionary = proof["p"]
	if pb.has("proof") or str(pb.get("role", "")) != "OWNER":
		return false
	return not check_pass(proof, Identity.id_of(by)).is_empty()


## The owner takes a role away again.
func make_revoke(target_id: String) -> Dictionary:
	var body := {"v": 1, "id": target_id, "revoke": true, "at": int(identity.now_unix()), "by": identity.pub_pem}
	if not is_owner:
		body["proof"] = my_pass()
	return {"r": body, "s": identity.sign(Identity.canon(body))}


# --- (build 110) seeing GUS

## The developer lets someone see GUS (or not any more). It looks like a pass,
## but older games don't know it, so they never lose their role over it.
func make_gus(target_id: String, on: bool) -> Dictionary:
	var body := {"v": 1, "id": target_id, "role": "GUS", "at": int(identity.now_unix()), "by": identity.pub_pem}
	if not on:
		body["off"] = true
	return {"p": body, "s": identity.sign(Identity.canon(body))}


## A GUS pass, checked: it's yours (also when your ID is tied to an older one
## since), and the developer stamped it. Its body, or {}.
func gus_body(pk: Dictionary) -> Dictionary:
	for id in [identity.id, identity.account()]:
		var body := check_pass(pk, id)
		if str(body.get("role", "")) == "GUS":
			return body
	return {}


## Your saved GUS pass (our Worker wants to see it), or {}.
func gus_pass() -> Dictionary:
	var pk = _json(str(main.profile.get_value("roles", "gus", "")))
	return pk if typeof(pk) == TYPE_DICTIONARY else {}


## You may see GUS now, or not any more: at once, and your role stays.
func _receive_gus(msg: Dictionary) -> String:
	var body := gus_body(msg)
	# (an older one again: no)
	if body.is_empty() or float(body.get("at", 0)) < float(main.profile.get_value("roles", "gus_at", 0)):
		return ""
	gus = not bool(body.get("off", false))
	main.profile.set_value("roles", "gus", JSON.stringify(msg) if gus else "")
	main.profile.set_value("roles", "gus_at", int(body.get("at", 0)))
	main.profile.save(main.profile_path)
	print("GUS: you can see him" if gus else "GUS: not any more")
	main.ui.toast("You can see GUS now! Go into the VENTS, to the Testing place" if gus else "GUS is gone for you", ROLE_INFO["GUS"]["color"], true, 7.0)
	if main.get("chatbot") != null:
		main.chatbot.allowed_changed()
	return "GUS" if gus else "NO GUS"


## Who the developer let see GUS (this headset's list, for the switch).
func sees_gus(pid: String) -> bool:
	# (an ID that was tied to an older one since counts, too)
	return pid != "" and _gus_list().any(func(id: String) -> bool: return id == pid or Identity.tied(id) == pid)


func _gus_list() -> Array:
	var l = _json(str(main.profile.get_value("roles", "gus_given", "")))
	return l if typeof(l) == TYPE_ARRAY else []


func set_sees_gus(pid: String, on: bool) -> void:
	var l := _gus_list().filter(func(id: String) -> bool: return id != pid and Identity.tied(id) != pid)
	if on:
		l.append(pid)
	main.profile.set_value("roles", "gus_given", JSON.stringify(l))
	main.profile.save(main.profile_path)


## Someone gave you a role (or took yours away): saved, counts next start.
func receive_role(msg: Dictionary) -> String:
	if typeof(msg.get("p")) == TYPE_DICTIONARY and str(msg["p"].get("role", "")) == "GUS":
		return _receive_gus(msg)
	if msg.has("p"):
		var body := check_pass(msg, identity.id)
		if body.is_empty():
			return ""
		# (build 91: BETA TESTER goes on top of the role they have)
		main.profile.set_value("roles", "beta" if is_secret(str(body.get("role", ""))) else "pass", JSON.stringify(msg))
		main.profile.save(main.profile_path)
		var what := display(body)
		print("You were given a role: " + what)
		main.ui.toast("You got %s! Restart your game to receive it." % what, color_of(body), true, 5.0)
		return what
	if msg.has("r"):
		var rb: Dictionary = msg["r"]
		var by := str(rb.get("by", ""))
		if str(rb.get("id", "")) != identity.id or (not is_owner_id(Identity.id_of(by)) and not giver_ok(rb.get("proof"), by)) \
				or not Identity.verify(by, Identity.canon(rb), str(msg.get("s", ""))):
			return ""
		main.profile.set_value("roles", "pass", "")
		main.profile.set_value("roles", "beta", "")
		main.profile.save(main.profile_path)
		print("Your role was removed")
		main.ui.toast("Your role was removed. Restart your game.", Color("#cbb8f0"), true, 5.0)
		return "NONE"
	return ""


## The owner's custom roles, kept to give again.
func save_custom(n: String, p: Dictionary) -> void:
	for c in customs:
		if str(c.get("name", "")) == n:
			c["perms"] = p
			_save_customs()
			return
	customs.push_front({"name": n, "perms": p})
	if customs.size() > 4:
		customs.resize(4)
	_save_customs()


func _save_customs() -> void:
	main.profile.set_value("roles", "customs", JSON.stringify(customs))
	main.profile.save(main.profile_path)


# =================================================== kicks and jumpscares

## DEATH or a scythe got someone ("kick": their game closes), the JUMPSCARE
## did ("scare"), or the FLING HAMMER ("fling", with "f": how fast they fly,
## in cm/s). Stamped, with your pass, so only people who may use the vents
## can do it.
func make_hit(target_id: String, kind: String, extra := {}) -> Dictionary:
	var body := {"v": 1, "id": target_id, "kind": kind, "at": int(identity.now_unix()), "by": identity.pub_pem}
	body.merge(extra)
	if not is_owner:
		body["pass"] = my_pass()
	return {"h": body, "s": identity.sign(Identity.canon(body))}


## A kick or jumpscare, checked: for this ID ("" when they couldn't see it),
## recent, stamped by the owner or by someone whose pass lets them use the
## vents. Its body, or {}.
static func check_hit(hk: Dictionary, my_id: String, now_unix: float) -> Dictionary:
	if typeof(hk.get("h")) != TYPE_DICTIONARY:
		return {}
	var body: Dictionary = hk["h"]
	var target := str(body.get("id", ""))
	if target != "" and target != my_id:
		return {}
	if absf(float(body.get("at", 0)) - now_unix) > HIT_MAX_AGE:
		return {}
	if not str(body.get("kind", "")) in ["kick", "scare", "fling"]:
		return {}
	var by := str(body.get("by", ""))
	if not Identity.verify(by, Identity.canon(body), str(hk.get("s", ""))):
		return {}
	var who := Identity.id_of(by)
	if is_owner_id(who):
		return body
	var pk = body.get("pass", {})
	if typeof(pk) != TYPE_DICTIONARY:
		return {}
	if not str(check_pass(pk, who).get("role", "")) in VENT_ROLES:
		return {}
	return body


# ==================================================================== bans

## The owner or a CO-OWNER bans someone for this many seconds (stamped, with
## the CO-OWNER's pass so the other game can check they're allowed).
## Who stamped a hit (already checked): "OWNER" for the owner, otherwise the
## role on the pass that rode along ("MODERATOR", "CO-OWNER"...), or "".
static func hit_role(body: Dictionary) -> String:
	var who := Identity.id_of(str(body.get("by", "")))
	if is_owner_id(who):
		return "OWNER"
	var pk = body.get("pass", {})
	return str(check_pass(pk, who).get("role", "")) if typeof(pk) == TYPE_DICTIONARY else ""


func make_ban(target_id: String, seconds: int, p_pass := {}, why := "") -> Dictionary:
	var t := identity.net_now()
	if t <= 0.0:
		t = identity.now_unix()
	var body := {"v": 1, "id": target_id, "until": int(t) + seconds, "at": int(t), "by": identity.pub_pem}
	# (build 81) why (one of BAN_REASONS)
	if why != "":
		body["why"] = why.substr(0, 40)
	if not is_owner:
		body["pass"] = p_pass if not p_pass.is_empty() else my_pass()
	return {"b": body, "s": identity.sign(Identity.canon(body))}


## A ban, checked: stamped by an owner (build 77: only the owner's own
## headsets' stamp; build 81: PICKLES' too), for this ID ("" when they
## couldn't see it, like an owner's). Its body, or {}.
static func check_ban(bk: Dictionary, my_id: String) -> Dictionary:
	if typeof(bk.get("b")) != TYPE_DICTIONARY:
		return {}
	var body: Dictionary = bk["b"]
	var target := str(body.get("id", ""))
	if target != "" and target != my_id:
		return {}
	var by := str(body.get("by", ""))
	if not Identity.verify(by, Identity.canon(body), str(bk.get("s", ""))):
		return {}
	# (build 77) only an owner's stamp: nobody else sets how long someone
	# can't play
	if is_owner_id(Identity.id_of(by)):
		return body
	return {}


## You got banned: saved, and the game closes.
func receive_ban(bk: Dictionary) -> bool:
	var body := check_ban(bk, identity.id)
	if body.is_empty():
		return false
	ban = {"until": int(body.get("until", 0)), "at": int(body.get("at", 0)), "k": bk,
		# (build 81) why, and whether it's from the owner's own headsets (those hold)
		"why": why_shown(str(body.get("why", ""))).substr(0, 40), "owner": is_main_owner_id(Identity.id_of(str(body.get("by", ""))))}
	var t := identity.net_now()
	ban["left"] = float(ban["until"]) - (t if t > 0.0 else identity.now_unix())
	left_base = float(ban["left"])
	left_ticks = Time.get_ticks_msec()
	main.profile.set_value("roles", "ban", JSON.stringify(ban))
	main.profile.set_value("roles", "time_offset", identity.time_offset)
	main.profile.save(main.profile_path)
	print("You were banned from multiplayer for " + fmt_left(ban_left()))
	main.ui.toast("BANNED", Color("#ff4d4d"), true, 3.0)
	quit_at = Time.get_ticks_msec() * 0.001 + 1.2
	return true


## (build 81) Banned by this update (UPDATE_BANS: its in-game ID or, once
## signed in, its PlayFab ID, hashed): 2 days and 5 minutes from now, for
## swearing, from the owner (no lifting it yourself). Once a game has had it,
## never again (even if it's lifted early).
func check_update_ban() -> void:
	if identity == null or not identity.ready or main.profile.get_value("roles", "update_ban", "") == UPDATE_BAN_KEY:
		return
	var pf: String = main.playfab.playfab_id if main.playfab != null else ""
	var key := identity.id + "/" + pf
	if key == update_checked:
		return
	update_checked = key
	var list: Array = UPDATE_BANS + test_update_bans
	if not (identity.id.sha256_text() in list or (pf != "" and pf.sha256_text() in list)):
		return
	var t := identity.net_now()
	if t <= 0.0:
		t = identity.now_unix()
	main.profile.set_value("roles", "update_ban", UPDATE_BAN_KEY)
	if ban.is_empty() or float(ban.get("until", 0)) < t + UPDATE_BAN_SECS:
		ban = {"until": int(t) + UPDATE_BAN_SECS, "at": int(t), "left": float(UPDATE_BAN_SECS), "why": UPDATE_BAN_WHY, "owner": true}
		left_base = float(UPDATE_BAN_SECS)
		left_ticks = Time.get_ticks_msec()
		main.profile.set_value("roles", "ban", JSON.stringify(ban))
		print("You were banned: " + UPDATE_BAN_WHY)
		main.ui.toast("You have been banned", Color("#ff4d4d"), true, 4.0)
		if main.net != null and main.net.in_room():
			main.net.leave("")
	main.profile.save(main.profile_path)


## (build 82) The SHARK FIN is FIN's (his in-game ID or PlayFab ID) and the
## owner's (their own headsets): once this game knows it's one of theirs, it's
## theirs to wear (from the HATS tab or the SPECIAL BOARD). And FIN wears only
## his own things (FIN_ITEMS): any other hat, a badge, or the Hollow One's
## black comes off, whatever put it on (what he owns stays saved; the
## wardrobe just doesn't show it to him).
func keep_fin_things() -> void:
	var v = main.vents
	if v == null or player == null:
		return
	var fin: bool = v.is_fin()
	var may: bool = v.fin_ok()
	var key := "%d%d" % [int(fin), int(may)]
	var changed := false
	if key != fin_seen:
		fin_seen = key
		if may and not player.owned.has(Vents.SHARK_FIN):
			player.owned.append(Vents.SHARK_FIN)
			changed = true
		if main.wardrobe != null:
			main.wardrobe.only = PackedStringArray(FIN_ITEMS) if fin else PackedStringArray()
			main.wardrobe.fin_hat_ok = may
	if fin:
		if player.hat != "" and not player.hat in FIN_ITEMS:
			player.set_hat("")
			changed = true
		if player.face_badge != "":
			player.set_face_badge("")
			changed = true
		if player.badge_on:
			player.set_badge_on(false)
			changed = true
	# (build 84) the GIFT BOX is FIN's and the owner's
	if not may and player.hat == GiftLooks.GIFT_BOX:
		player.set_hat("")
		changed = true
	if changed:
		main.save_shop()


## The owner banned this PlayFab account (the SIGNED IN board): BANNED, and
## the game closes (every time, until the ban ends or the owner lifts it).
func playfab_banned() -> void:
	print("You're banned")
	main.ui.toast("BANNED", Color("#ff4d4d"), true, 3.0)
	quit_at = Time.get_ticks_msec() * 0.001 + 1.2


## Seconds of ban left (0: none), by the internet's clock. (Build 77: online,
## the internet's time counted on by this game's own clock, so changing the
## headset's clock does nothing; offline, what was left the last time the
## internet said, counting down while the game runs.)
func ban_left() -> float:
	if ban.is_empty():
		return 0.0
	var t := identity.net_now()
	if t > 0.0:
		left_base = float(ban.get("until", 0)) - t
		left_ticks = Time.get_ticks_msec()
		return maxf(0.0, left_base)
	return maxf(0.0, left_base - (Time.get_ticks_msec() - left_ticks) * 0.001)


## The owner (and an OWNER the owner made, and build 77: the DEVELOPERs and
## CO-DEVELOPERs) can always unban themselves.
func unban() -> void:
	ban = {}
	main.profile.set_value("roles", "ban", "")
	main.profile.save(main.profile_path)
	print("Unbanned")


## (build 77) UNBAN (the Developer menu's Bans tab): stamped, with your pass
## if you're a DEVELOPER, for that player's game to check.
func make_unban(target_id: String) -> Dictionary:
	var t := identity.net_now()
	if t <= 0.0:
		t = identity.now_unix()
	var body := {"v": 1, "id": target_id, "unban": true, "at": int(t), "by": identity.pub_pem}
	if not is_owner:
		body["pass"] = my_pass()
	return {"u": body, "s": identity.sign(Identity.canon(body))}


## (build 77) An UNBAN, checked: for this ID, stamped by an owner (build 80:
## PICKLES too) or by a DEVELOPER or CO-DEVELOPER (their pass, the
## developer's). Its body, or {}.
static func check_unban(uk: Dictionary, my_id: String) -> Dictionary:
	if typeof(uk.get("u")) != TYPE_DICTIONARY:
		return {}
	var body: Dictionary = uk["u"]
	if my_id == "" or str(body.get("id", "")) != my_id or not bool(body.get("unban", false)):
		return {}
	var by := str(body.get("by", ""))
	if not Identity.verify(by, Identity.canon(body), str(uk.get("s", ""))):
		return {}
	var who := Identity.id_of(by)
	if is_owner_id(who):
		return body
	var pk = body.get("pass", {})
	if typeof(pk) == TYPE_DICTIONARY and is_dev_role(str(check_pass(pk, who).get("role", ""))):
		return body
	return {}


## (build 77) An UNBAN for you came (from the boards): your ban's gone, if
## the unban came after it.
func receive_unban(uk: Dictionary) -> bool:
	var body := check_unban(uk, identity.id)
	if body.is_empty():
		return false
	return lifted(float(body.get("at", 0)))


## (build 77) The owner or a DEVELOPER lifted your ban (the SIGNED IN board's
## UNBAN; the Worker says when): gone, if it's the one they lifted.
func lifted(at_unix: float) -> bool:
	if ban.is_empty() or at_unix < float(ban.get("at", 0)):
		return false
	unban()
	main.ui.toast("You were unbanned!", Color("#7bed9f"), true, 4.0)
	return true


## "7d", "2h 30m", "1y 2mo"... -> seconds (0 if there's nothing in it).
static func parse_duration(text: String) -> int:
	var re := RegEx.new()
	re.compile("(\\d+)\\s*(mo|y|d|h|m|s)")
	var total := 0
	for m in re.search_all(text.to_lower()):
		total += int(m.get_string(1)) * int(UNITS[m.get_string(2)])
	return total


## Seconds -> "6d 23h 59m 12s": only what's above 0.
static func fmt_left(sec: float) -> String:
	var s := int(ceil(sec))
	var parts := []
	for u in UNIT_ORDER:
		var n: int = s / int(UNITS[u])
		if n > 0:
			parts.append("%d%s" % [n, u])
			s -= n * int(UNITS[u])
	return " ".join(parts) if not parts.is_empty() else "0s"
