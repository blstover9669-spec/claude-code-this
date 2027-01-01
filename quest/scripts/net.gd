class_name Net
extends Node
## Online rooms (multiplayer, part 1). The server board at the spawn lists the
## rooms; host one (public or private with a 4-digit code) or join one.
##
## There's no server of ours: rooms are announced on free public MQTT brokers
## (message boards, no account needed). A joining player swaps addresses with
## the host through them, both headsets punch a hole through their routers
## (STUN + UDP hole punching), and then they talk directly over ENet. The
## host's headset runs the room: everyone sends it their head and hands, and it
## passes them on to the others.
##
## Dropping out: no data for 3 s and your fuzz goes ghost and sits on a chair
## (played by everyone else's headset); 30 s and it dissolves blue and you're
## removed. No word from the host for 15 s and the room closes. Not moving for
## a minute counts as AFK (ghost + chair); 1:50 and you dissolve and leave.

signal rooms_changed
signal changed

## 2: rounds, bots and the shared world online (part 2)
## 3: player IDs checked with secret stamps, roles, bans (older can't join)
## the multiplayer version: only games with the same one play together
## (1.13.0, build 76: objects can be turned, and sizes go to 999.9 for
## everyone, so older games, which cut sizes to 20, can't share a room;
## 1.14.0, build 77: the roles reset and only the owner bans, so older games,
## which still believe the old roles and bans, can't either; 1.15.0, build 80:
## PICKLES is an owner again, which older games don't know; 1.16.0, build 81:
## his bans count, and bans say why; 1.17.0, build 82: FIN is an owner, and
## the SHARK FIN, which older games don't know; 1.18.0, build 83: who plays
## through SteamVR, with its logo over their name)
## (build 106: "P2-2", the owners' new stamps have to be known to everyone)
## "P2-1": patch 2 only plays with patch 2 (older games have the old IDs, roles
## and saves)
const PROTO := "P2-2"
const OTHER_VERSION := "That room has a different version of the game"
const COLOR_NAMES := ["blue", "orange", "green", "pink", "purple", "yellow", "white", "navy"]
const MAX_PLAYERS := 8
const PREFIX := "shroomscramble/p2/"
const BROKERS := ["wss://broker.emqx.io:8084/mqtt", "wss://broker.hivemq.com:8884/mqtt", "wss://test.mosquitto.org:8081/mqtt"]
const STUN := [["stun.l.google.com", 19302], ["stun1.l.google.com", 19302]]
const ANNOUNCE_EVERY := 2.0
const ROOM_TTL := 6.5
const SEND_EVERY := 1.0 / 15.0
const AWAY_AFTER := 3.0
const GONE_AFTER := 30.0
const HOST_GONE_AFTER := 15.0
const AFK_AFTER := 60.0
const AFK_KICK := 110.0
const PUNCH_TIME := 6.0
const PUNCH_EVERY := 0.1
const STUN_WAIT := 1.5
const JOIN_TIMEOUT := 14.0
const PUNCH_MAGIC := "SSPUNCH:"
const BAD := ["shpx", "fuvg", "ovgpu", "phag", "qvpx", "chffl", "pbpx", "avttre", "avttn", "snttbg", "fyhg", "juber", "encr", "cbea", "cravf", "intvan", "obbo", "gvgf", "uvgyre", "anmv", "ergneq", "xlf", "jnax", "gjng", "onfgneq", "frk"]

enum { OFFLINE, HOSTING, JOINING, JOINED }

var main
var player: VRPlayer
## rounds and the shared world (set up by main once everything exists)
var netgame: NetGame
var avatars_root: Node3D
var mode := OFFLINE
## your last pose out in the world (shown while you're in the wardrobe)
var world_pose := {}
var my_id := ""
var brokers: Array[MqttClient] = []
var broker_urls: Array = []
var seen := {}
## (build 77) bans on the message boards (no Worker needed): the owner's
## stamped ban for someone, kept at banned/<their ID> with their name, so the
## owner and the developers see every banned player (the Developer menu's
## Bans tab); UNBAN keeps a stamped unban at unban/<their ID>, which their
## game gets whenever it's on. ID -> {"n": name, "u": until, "at": made}
var banned_list := {}
var bans_ver := 0
## whose unbans we listen for (our ID, once it's ready), and our own ban as
## told to the boards ("until:at", "" none) and when to tell it again
var bans_followed := ""
var ban_told := ""
var ban_tell_at := 0.0
## (self-test) what went to the boards lately: [topic, payload text, kept]
var board_sent: Array = []
## host id -> {name, mode, n, max, v, at}
var rooms := {}
var private_room := false
var code := ""
var room_name := ""
var status := ""
## network check: "", "checking", "ok", "strict", "blocked"
var nat := ""
var local_test := false
## why online rooms can't work here ("" = they can): the web version can't
## make the direct connections the Quest app uses
var unavailable := ""
## for screenshots: pretend the message boards answered
var fake_online := false
## for the self-test: stop sending poses (as if your Wi-Fi died)
var test_mute := false
## for the self-test: a wrong secret-stamp mark when joining (gets you kicked)
var test_bad_stamp := false
## hosting: how many joiners were turned away (their stamp didn't check out)
var kicks := 0
## hosting (the NonSaver's hidden menu): the IDs kicked from this room, kept
## out until it closes
var kicked_ids := {}
## the NonSaver's GHOST MONKE: everyone else keeps seeing this pose (empty: off)
var ghost_pose := {}
## hosting: peers to hang up on a moment from now (after their last message),
## and who's connected right now
var drop_at := {}
var live_peers := {}

# --- connection ---
var enet: ENetMultiplayerPeer
var port := 0
var pub_ep: Array = []
var stun_udp: PacketPeerUDP
var stun_ips: Array = []
var stun_q: Array = []
var stun_tx := PackedByteArray()
var stun_until := 0.0
var stun_got: Array = []
var stun_then := ""
var host_id := ""
var host_eps: Array = []
var punch_until := 0.0
var punch_at := 0.0
var join_deadline := 0.0
var join_sent_at := 0.0
var code_wait_until := 0.0
var closing_at := -1.0
var closing_msg := ""
## host: net id -> {eps, until, nh} of players we're punching toward (nh: the
## number their secret stamp has to mark)
var punching := {}
## joining: the number the host's stamp marked, and who the host really is
var join_nonce := ""
var host_nh := ""
var host_pid := ""

# --- the room ---
## slot -> {id (net id), peer (ENet id, host only), name, color, hat, badge,
## black, last_rx, afk, away, pose}
var players := {}
var my_slot := -1
var avatars := {}
## (V2.7.0) the owner, watching a room without being seen (the owner's
## SERVERS board in the mod room): you're in it, but not one of its players:
## nobody sees you, you're not on its scoreboard or its list of players, and
## nothing says you joined. You see and hear the room; you send nothing.
## (The multiplayer TOS tells everyone the owner can do this.)
var watching := false
## hosting: the owner watching our room unseen, by peer -> {"id", "pid"}
var watchers := {}
## (the owner: private rooms show up on the owner's SERVERS board too)
var private_seen := false
## fuzzes on their way out (dissolving blue): kept going until they're gone
var fading: Array = []
var send_at := 0.0
var announce_at := 0.0
var last_host_rx := 0.0
var host_away := false
var lost_since := -1.0

# --- AFK ---
var afk := false
var still_since := 0.0
var ref_head := Vector3.ZERO
var ref_l := Vector3.ZERO
var ref_r := Vector3.ZERO
var clock := 0.0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	my_id = Crypto.new().generate_random_bytes(6).hex_encode()
	avatars_root = Node3D.new()
	avatars_root.name = "RemotePlayers"
	main.level.add_child(avatars_root)
	broker_urls = BROKERS.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--brokers="):
			broker_urls = Array(a.substr(10).split(",", false))
			local_test = true
	if "--selftest" in OS.get_cmdline_user_args() and not local_test:
		broker_urls = []
	if OS.has_feature("web"):
		unavailable = "Online rooms are in the Quest app (APK) for now."
		broker_urls = []
	for u in broker_urls:
		var c := MqttClient.new(u, "ss-" + my_id + "-" + str(brokers.size()))
		c.message.connect(_on_message)
		c.subscribe(PREFIX + "rooms")
		c.subscribe(PREFIX + "p/" + my_id)
		brokers.append(c)
	if not broker_urls.is_empty():
		_check_network()


## Talks to at least one message board right now.
func online_ok() -> bool:
	if fake_online:
		return true
	for c in brokers:
		if c.connected:
			return true
	return false


func in_room() -> bool:
	return mode == HOSTING or mode == JOINED


# =============================================================== the boards

func _publish(topic: String, msg: Dictionary, retain := false) -> void:
	msg["mid"] = Crypto.new().generate_random_bytes(5).hex_encode()
	_publish_raw(topic, JSON.stringify(msg).to_utf8_buffer(), retain)


func _publish_raw(topic: String, data: PackedByteArray, retain := false) -> void:
	board_sent.append([topic, data.get_string_from_utf8(), retain])
	if board_sent.size() > 40:
		board_sent.pop_front()
	for c in brokers:
		c.publish(topic, data, retain)


func _on_message(topic: String, payload: PackedByteArray) -> void:
	# (build 77) bans and unbans: kept messages (they come again on every
	# connect, so not skipped as already seen)
	if topic.begins_with(PREFIX + "banned/") or topic.begins_with(PREFIX + "unban/"):
		on_ban_message(topic, payload)
		return
	if payload.is_empty():
		return
	var msg = JSON.parse_string(payload.get_string_from_utf8())
	if typeof(msg) != TYPE_DICTIONARY:
		return
	var mid := str(msg.get("mid", ""))
	if mid != "":
		if seen.has(mid):
			return # the same message through another board
		seen[mid] = _now()
	var k := str(msg.get("k", ""))
	if k == "room":
		_on_room(topic, msg)
	elif topic == PREFIX + "p/" + my_id:
		if k == "join" and mode == HOSTING:
			_on_join_request(msg)
		elif k == "ok" and mode == JOINING and str(msg.get("from", "")) == host_id:
			_on_join_ok(msg)
		elif k == "no" and mode == JOINING and str(msg.get("from", "")) == host_id:
			_fail(str(msg.get("why", "Couldn't join that room")))


# ============================================== (build 77) bans and unbans

## Listen for unbans of our ID and for everyone's bans; keep our own ban on
## the boards while it lasts (told again every few minutes), off after.
func _bans_update(now: float) -> void:
	var id: String = main.identity.id if main.identity != null and main.identity.ready else ""
	if id != "" and bans_followed != id:
		bans_followed = id
		for c in brokers:
			c.subscribe(PREFIX + "banned/+")
			c.subscribe(PREFIX + "unban/" + id)
	if id == "" or main.roles == null:
		return
	var r: Roles = main.roles
	var key := ""
	if r.ban_left() > 0.0:
		key = "%d:%d" % [int(r.ban.get("until", 0)), int(r.ban.get("at", 0))]
	if (key != ban_told or (key != "" and now >= ban_tell_at)) and online_ok():
		if key != "" and typeof(r.ban.get("k")) == TYPE_DICTIONARY:
			tell_ban(id, clean_name(player.pname), r.ban["k"])
		elif key != "":
			# (a ban from before build 78: its stamp wasn't kept, just its times)
			_publish(PREFIX + "banned/" + id, {"k": "banned", "n": clean_name(player.pname),
				"u": int(r.ban.get("until", 0)), "at": int(r.ban.get("at", 0)), "why": r.ban_reason()}, true)
		elif ban_told != "":
			_publish_raw(PREFIX + "banned/" + id, PackedByteArray(), true)
		ban_told = key
		ban_tell_at = now + 300.0


## Keep a ban (the owner's stamp) on the boards for the owner and the
## developers to see (the banned game does it, and the owner's when banning).
func tell_ban(id: String, pname: String, stamp: Dictionary) -> void:
	_publish(PREFIX + "banned/" + id, {"k": "banned", "n": pname, "b": stamp}, true)


## A ban or an unban from the boards.
func on_ban_message(topic: String, payload: PackedByteArray) -> void:
	if topic.begins_with(PREFIX + "unban/"):
		if payload.is_empty() or main.identity == null or topic != PREFIX + "unban/" + main.identity.id:
			return
		var um = JSON.parse_string(payload.get_string_from_utf8())
		if typeof(um) == TYPE_DICTIONARY and typeof(um.get("u")) == TYPE_DICTIONARY:
			main.roles.receive_unban(um["u"])
		return
	var id := topic.substr((PREFIX + "banned/").length())
	if payload.is_empty():
		if banned_list.erase(id):
			bans_ver += 1
		return
	var msg = JSON.parse_string(payload.get_string_from_utf8())
	if typeof(msg) != TYPE_DICTIONARY:
		return
	if typeof(msg.get("b")) != TYPE_DICTIONARY:
		# (a ban from before build 78, told by the banned game itself: no stamp
		# kept, so just its times; UNBAN still needs the owner's or a
		# developer's stamp)
		var u = msg.get("u")
		var at = msg.get("at")
		if not Identity.is_id(id) or not (typeof(u) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(at) in [TYPE_INT, TYPE_FLOAT]):
			return
		if float(u) > Time.get_unix_time_from_system() + 20.0 * 31536000.0:
			return
		banned_list[id] = {"n": clean_name(str(msg.get("n", "?"))), "u": int(u), "at": int(at), "old": true,
			"why": Roles.why_shown(str(msg.get("why", ""))).substr(0, 40)}
		bans_ver += 1
		return
	# (only the owner's real stamp, for this very ID)
	var body := Roles.check_ban(msg["b"], id)
	if body.is_empty() or str(body.get("id", "")) != id:
		return
	banned_list[id] = {"n": clean_name(str(msg.get("n", "?"))), "u": int(body.get("until", 0)), "at": int(body.get("at", 0)),
		"why": Roles.why_shown(str(body.get("why", ""))).substr(0, 40)}
	bans_ver += 1


## Banned players whose ban hasn't run out: [[ID, {n, u, at}], ...], the
## soonest to end first.
func banned_now() -> Array:
	var t: float = main.identity.net_now() if main.identity != null else -1.0
	if t <= 0.0:
		t = Time.get_unix_time_from_system()
	var out := []
	for id in banned_list:
		if float(banned_list[id]["u"]) > t:
			out.append([id, banned_list[id]])
	out.sort_custom(func(a, b): return int(a[1]["u"]) < int(b[1]["u"]))
	return out


## UNBAN (the owner, or a DEVELOPER): a stamped unban kept for their game,
## and their ban off the boards. False if no board can be reached.
func unban_player(id: String) -> bool:
	if not online_ok():
		return false
	_publish(PREFIX + "unban/" + id, {"k": "unban", "u": main.roles.make_unban(id)}, true)
	_publish_raw(PREFIX + "banned/" + id, PackedByteArray(), true)
	if banned_list.erase(id):
		bans_ver += 1
	return true


func _on_room(topic: String, msg: Dictionary) -> void:
	var id := str(msg.get("id", ""))
	if id == "" or id == my_id:
		return
	var priv := topic != PREFIX + "rooms"
	rooms[id] = {"name": str(msg.get("name", "?")).substr(0, 24), "mode": str(msg.get("mode", "")).substr(0, 14),
		"st": str(msg.get("st", "")).substr(0, 10), "n": int(msg.get("n", 1)), "max": int(msg.get("max", MAX_PLAYERS)),
		"v": str(msg.get("v", "")) if typeof(msg.get("v")) == TYPE_STRING else "old", "at": _now(), "private": priv}
	rooms_changed.emit()
	# joining by code: the room we were waiting for just showed up
	if priv and mode == JOINING and host_id == "" and _now() < code_wait_until:
		_start_join(id)


func _announce() -> void:
	var msg := {"k": "room", "id": my_id, "name": room_name, "mode": main.game.mode()["name"],
		"st": "" if main.game.state == "free" else "playing", "n": players.size(), "max": MAX_PLAYERS, "v": my_version()}
	_publish(_code_topic(code) if private_room else PREFIX + "rooms", msg)


static func _code_topic(c: String) -> String:
	return PREFIX + "priv/" + ("shroom-" + c).sha256_text().substr(0, 16)


## Rooms seen lately, newest first (yours isn't in it).
func room_list() -> Array:
	var out := []
	for id in rooms:
		var r: Dictionary = rooms[id]
		if not r["private"]:
			out.append([id, r])
	out.sort_custom(func(a, b): return a[1]["name"] < b[1]["name"])
	return out


# ============================================================ host / join

## Allowed online right now? Not while banned, and only once your secret
## stamp is ready (it proves your ID to the room).
func _can_go_online() -> bool:
	if main.roles.ban_left() > 0.0:
		_say("You're banned from multiplayer")
		return false
	if not main.identity.ready or main.identity.key == null:
		if main.identity.problem != "":
			_say("Your game " + main.identity.problem + ": restart the game")
		else:
			_say("Getting your ID ready... try again in a moment")
		return false
	return true


func host_room(priv: bool) -> void:
	if unavailable != "":
		_say(unavailable)
		return
	if mode != OFFLINE or not _can_go_online():
		return
	private_room = priv
	code = "%04d" % (randi() % 10000) if priv else ""
	room_name = clean_name(player.pname) + "'s room"
	kicked_ids = {}
	mode = HOSTING
	status = "Starting your room..."
	_stun_begin("host")
	changed.emit()


func join_room(id: String) -> void:
	if mode != OFFLINE or not rooms.has(id) or not _can_go_online():
		return
	if not same_version(rooms[id]["v"]):
		_say(OTHER_VERSION)
		return
	if int(rooms[id]["n"]) >= int(rooms[id]["max"]):
		_say("That room is full")
		return
	mode = JOINING
	room_name = str(rooms[id]["name"])
	_start_join(id)
	changed.emit()


## (V2.7.0) The owner only: into a room without being seen (public or private).
func watch_room(id: String) -> void:
	if not main.roles.owner_things() or mode != OFFLINE or not rooms.has(id) or not _can_go_online():
		return
	if not same_version(rooms[id]["v"]):
		_say(OTHER_VERSION)
		return
	watching = true
	mode = JOINING
	room_name = str(rooms[id]["name"])
	_start_join(id)
	changed.emit()


## (V2.7.0) The owner's SERVERS board: listen for private rooms too.
func see_private(on: bool) -> void:
	if on == private_seen:
		return
	private_seen = on
	for b in brokers:
		if on:
			b.subscribe(PREFIX + "priv/+")
		else:
			b.unsubscribe(PREFIX + "priv/+")


## Every room seen lately, public and private (the owner's SERVERS board):
## [[id, room], ...] by name.
func all_rooms() -> Array:
	var out := []
	for id in rooms:
		out.append([id, rooms[id]])
	out.sort_custom(func(a, b): return a[1]["name"] < b[1]["name"])
	return out


func join_code(c: String) -> void:
	if unavailable != "":
		_say(unavailable)
		return
	if mode != OFFLINE or not _can_go_online():
		return
	mode = JOINING
	host_id = ""
	code = c
	status = "Looking for room " + c + "..."
	code_wait_until = _now() + 8.0
	join_deadline = code_wait_until
	for b in brokers:
		b.subscribe(_code_topic(c))
	changed.emit()


func _start_join(id: String) -> void:
	host_id = id
	if rooms.has(id):
		room_name = str(rooms[id]["name"])
	status = "Joining " + room_name + "..."
	join_deadline = _now() + JOIN_TIMEOUT
	_stun_begin("join")


## Leave the room you're in (or stop hosting): why = "" (you pressed LEAVE),
## "afk", "lost", "closed".
func leave(why := "") -> void:
	if mode == OFFLINE:
		return
	if mode == HOSTING and enet:
		_send_event_all({"t": "close"})
	elif mode == JOINED and enet:
		_send_event(1, {"t": "bye", "why": why})
	if enet:
		enet.poll()
		closing_at = _now() + 0.25
	_go_offline_soon(why)


func _go_offline_soon(why: String) -> void:
	var msgs := {"": "You left the room", "afk": "You were away too long",
		"lost": "Connection lost", "closed": "The room closed", "hostlost": "Your room closed: connection lost"}
	closing_msg = msgs.get(why, why)
	if closing_at < 0.0:
		closing_at = _now()


func _finish_leaving() -> void:
	closing_at = -1.0
	if enet:
		enet.close()
	enet = null
	if stun_udp:
		stun_udp.close()
	stun_udp = null
	for b in brokers:
		if code != "":
			b.unsubscribe(_code_topic(code))
	for s in avatars.keys():
		avatars[s].queue_free()
	avatars.clear()
	players.clear()
	punching.clear()
	drop_at.clear()
	live_peers.clear()
	my_slot = -1
	host_id = ""
	code = ""
	mode = OFFLINE
	watching = false
	watchers.clear()
	afk = false
	status = ""
	main.set_online(false)
	if closing_msg != "":
		main.blink()
		_say(closing_msg)
	changed.emit()


func _fail(msg: String) -> void:
	if enet:
		enet.close()
	enet = null
	if stun_udp:
		stun_udp.close()
	stun_udp = null
	mode = OFFLINE
	watching = false
	host_id = ""
	status = ""
	_say(msg)
	changed.emit()


func _say(text: String) -> void:
	main.ui.toast(text, Color("#7bdff2"), true, 3.0)


# ===================================================================== STUN
# Ask a STUN server what our address looks like from the internet. Two
# servers: if they see the same port, direct connections should work.

func _check_network() -> void:
	nat = "checking"
	_stun_begin("check")


func _stun_begin(then: String) -> void:
	if stun_udp:
		stun_udp.close()
	stun_udp = PacketPeerUDP.new()
	port = 0
	for i in range(20):
		var p := 40000 + randi() % 20000
		if stun_udp.bind(p) == OK:
			port = p
			break
	if port == 0:
		stun_udp = null
		if then == "check":
			nat = "blocked"
		else:
			_fail("Couldn't open a network port")
		return
	stun_then = then
	stun_got = []
	pub_ep = []
	stun_tx = Crypto.new().generate_random_bytes(12)
	stun_until = _now() + STUN_WAIT
	if local_test:
		stun_until = _now() # no internet in tests: local addresses only
		return
	if stun_ips.is_empty():
		stun_q = []
		for s in STUN:
			stun_q.append(IP.resolve_hostname_queue_item(s[0], IP.TYPE_IPV4))
		stun_until = _now() + STUN_WAIT + 2.0
	else:
		_stun_send()


func _stun_send() -> void:
	var req := PackedByteArray([0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xA4, 0x42])
	req.append_array(stun_tx)
	for i in range(stun_ips.size()):
		stun_udp.set_dest_address(stun_ips[i], STUN[i % STUN.size()][1])
		stun_udp.put_packet(req)


func _stun_poll(now: float) -> void:
	if stun_udp == null or stun_then == "":
		return
	if not stun_q.is_empty():
		var waiting := false
		for id in stun_q:
			if IP.get_resolve_item_status(id) == IP.RESOLVER_STATUS_WAITING:
				waiting = true
		if not waiting or now > stun_until - STUN_WAIT:
			stun_ips = []
			for id in stun_q:
				if IP.get_resolve_item_status(id) == IP.RESOLVER_STATUS_DONE:
					stun_ips.append(IP.get_resolve_item_address(id))
				IP.erase_resolve_item(id)
			stun_q = []
			stun_until = now + STUN_WAIT
			_stun_send()
		return
	while stun_udp.get_available_packet_count() > 0:
		var pkt := stun_udp.get_packet()
		var ep := parse_stun(pkt, stun_tx)
		if not ep.is_empty():
			stun_got.append(ep)
	if now >= stun_until or stun_got.size() >= stun_ips.size() and stun_ips.size() > 0:
		if not stun_got.is_empty():
			pub_ep = stun_got[0]
		var then := stun_then
		stun_then = ""
		if stun_got.is_empty():
			nat = "blocked" if not local_test else "ok"
		elif stun_got.size() >= 2 and stun_got[0][1] != stun_got[1][1]:
			nat = "strict"
		else:
			nat = "ok"
		if then == "check":
			stun_udp.close()
			stun_udp = null
			changed.emit()
		elif then == "host":
			_host_ready()
		elif then == "join":
			_join_ready()


## The mapped address in a STUN binding response, as [ip, port] ([] if not one).
static func parse_stun(pkt: PackedByteArray, tx: PackedByteArray) -> Array:
	if pkt.size() < 20 or pkt[0] != 0x01 or pkt[1] != 0x01:
		return []
	if pkt.slice(8, 20) != tx:
		return []
	var i := 20
	var plain: Array = []
	while i + 4 <= pkt.size():
		var t := (pkt[i] << 8) | pkt[i + 1]
		var l := (pkt[i + 2] << 8) | pkt[i + 3]
		var v := pkt.slice(i + 4, i + 4 + l)
		if (t == 0x0020 or t == 0x0001) and v.size() >= 8 and v[1] == 0x01:
			var p := (v[2] << 8) | v[3]
			var a := [v[4], v[5], v[6], v[7]]
			if t == 0x0020:
				p ^= 0x2112
				a = [a[0] ^ 0x21, a[1] ^ 0x12, a[2] ^ 0xA4, a[3] ^ 0x42]
				return ["%d.%d.%d.%d" % a, p]
			plain = ["%d.%d.%d.%d" % a, p]
		i += 4 + ((l + 3) / 4) * 4
	return plain


## Our own addresses: the internet one (from STUN) and the Wi-Fi ones.
func _my_eps() -> Array:
	var out: Array = []
	if not pub_ep.is_empty():
		out.append(pub_ep)
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and (a.begins_with("10.") or a.begins_with("192.168.") or _is_172(a) or (local_test and a == "127.0.0.1")):
			out.append([a, port])
	return out


static func _is_172(a: String) -> bool:
	if not a.begins_with("172."):
		return false
	var b := int(a.get_slice(".", 1))
	return b >= 16 and b <= 31


# ===================================================================== host

func _host_ready() -> void:
	stun_udp.close()
	stun_udp = null
	enet = ENetMultiplayerPeer.new()
	if enet.create_server(port, MAX_PLAYERS) != OK:
		_fail("Couldn't start the room")
		return
	enet.peer_connected.connect(_on_peer_connected)
	enet.peer_disconnected.connect(_on_peer_disconnected)
	players.clear()
	my_slot = 0
	players[0] = _me_entry()
	if private_room:
		for b in brokers:
			b.subscribe(_code_topic(code))
	announce_at = 0.0
	status = ""
	_reset_afk()
	main.set_online(true)
	main.blink()
	_say("Room open! Code " + code if private_room else "Your room is open")
	changed.emit()


func _me_entry() -> Dictionary:
	var roles: Roles = main.roles
	return {"id": my_id, "peer": 0, "name": clean_name(player.pname), "color": player.color_idx,
		"hat": player.hat, "badge": player.face_badge, "black": player.badge_on, "last_rx": _now(),
		"afk": false, "away": false, "wardrobe": false, "pose": {},
		"pid": main.identity.id, "owner": roles.is_owner, "role": roles.role_name(), "rc": roles.role_color().to_html(false),
		"pass_owner": str(roles.role.get("role", "")) == "OWNER",
		"perms": roles.perms(), "tag": player.nametag_on and roles.can("tag"), "owned": Array(player.owned),
		"death": main.vents != null and main.vents.death, "item": main.vents.item if main.vents else "",
		"kickable": main.vents != null and main.vents.kickable, "pk": main.vents != null and main.vents.is_pickles(),
		"sb": main.vents != null and main.vents.is_spirit(), "mk": player.monk_on,
		"vents": main.vents != null and main.vents.hidden(), "ghost": main.vents != null and main.vents.ghost,
		"fin": roles.is_fin, "fn": main.vents != null and main.vents.is_fin(), "fin_me": main.vents != null and main.vents.is_fin(),
		"svr": main.steamvr and main.xr_on}


## Hosting: what someone's hello or profile says, checked. Their role comes
## from their pass (stamped by the owner); the owner is the owner's ID, proven
## with its stamp. Badges and nametags they aren't allowed fall off.
func _apply_profile(p: Dictionary, ev: Dictionary) -> void:
	p["name"] = clean_name(str(ev.get("name", p.get("name", "?"))))
	p["color"] = int(ev.get("color", p.get("color", 0)))
	p["hat"] = str(ev.get("hat", p.get("hat", "")))
	p["black"] = bool(ev.get("black", p.get("black", false)))
	var owned = ev.get("owned", p.get("owned", []))
	p["owned"] = owned if typeof(owned) == TYPE_ARRAY else []
	var pid := str(p.get("pid", ""))
	p["owner"] = Roles.is_owner_id(pid)
	var dev: bool = p["owner"] and Roles.is_developer_id(pid)
	# (build 82) FIN, as an owner: the developer's perms (the Developer menu,
	# the DEVELOPER cap), shown as OWNER
	var fin: bool = p["owner"] and Roles.is_fin_id(pid)
	p["fin"] = fin
	var prt := str(p.get("pass_rtype", ""))
	# (V2.9.1) an owner the developer made a DEVELOPER or CO-DEVELOPER (like
	# PICKLES): shown as that, with all the owner's things still
	var owner_dev: bool = p["owner"] and not dev and Roles.is_dev_role(prt)
	# (V2.9.0: the developer's own perms have the DEVELOPER cap)
	var perms: Dictionary = (Roles.DEV_OWNER_PERMS if dev or fin or prt == "DEVELOPER" else Roles.ROLE_INFO["OWNER"]["perms"]) \
		if p["owner"] else p.get("pass_perms", {})
	p["perms"] = perms
	# (V2.9.0) may change the map's objects: the developer, and DEVELOPERs
	# (build 82: and FIN)
	p["devobj"] = dev or fin or prt == "DEVELOPER"
	p["role"] = ("DEVELOPER" if dev else (str(p.get("pass_role", "")) if owner_dev else "OWNER")) if p["owner"] else str(p.get("pass_role", ""))
	p["rc"] = ((Roles.DEV_COLOR if dev else Roles.ROLE_INFO["OWNER"]["color"]) as Color).to_html(false) if p["owner"] and not owner_dev \
		else str(p.get("pass_rc", "ffffff"))
	p["tag"] = bool(ev.get("tag", p.get("tag", false))) and bool(perms.get("tag", false))
	# (a role's cap: only for a role that has one, like a Content Creator)
	if p["hat"] == "role_hat" and not bool(perms.get("hat", false)):
		p["hat"] = ""
	# (the owner's own headsets: Pickles' jar, spiritB's bananas, FIN's fin)
	var mine: bool = bool(p["owner"]) and Roles.is_main_owner_id(pid)
	# (build 82) FIN (his checked ID, or his game says so, like Pickles'):
	# the SHARK FIN is his (and the owner's); and he wears only his own things
	var fin_me: bool = Roles.is_fin_id(pid) or bool(ev.get("fn", p.get("fin_me", false)))
	p["fin_me"] = fin_me
	if p["hat"] in [Vents.SHARK_FIN, GiftLooks.GIFT_BOX] and not (fin_me or mine):
		p["hat"] = ""
	if fin_me and p["hat"] != "" and not p["hat"] in Roles.FIN_ITEMS:
		p["hat"] = ""
	if fin_me:
		p["black"] = false
	var badge := str(ev.get("badge", p.get("badge", "")))
	if (badge == "owner_badge" and not p["owner"]) or (badge == "role_badge" and not bool(perms.get("badge", false))) or fin_me:
		badge = ""
	p["badge"] = badge
	var may := _may_vent(p)
	p["death"] = may and bool(ev.get("death", p.get("death", false)))
	var it := str(ev.get("item", p.get("item", "")))
	# (Pickles' jar: the owner, and Pickles' game, which says it's theirs;
	# spiritB's bananas the same: the owner, and spiritB's game)
	p["pickles"] = bool(ev.get("pk", p.get("pickles", false))) or Roles.is_pickles_id(pid)
	p["spirit"] = bool(ev.get("sb", p.get("spirit", false))) or (main.vents != null and main.vents.is_spirit_pid(pid))
	# (the owner's own headsets get both; DEVELOPERs neither)
	var jar: bool = it == Vents.PICKLES and (mine or bool(p["pickles"]))
	var banana: bool = Vents.BANANAS.has(it) and (mine or bool(p["spirit"]))
	# (build 84) the 64 CONTROLLER: only Pickles' own ID and the owner's (their
	# IDs were checked when they came in: nobody else can say it's theirs)
	var pad: bool = it == Pad64.ITEM and pid != "" and (Roles.is_pickles_id(pid) or Roles.is_main_owner_id(pid))
	p["item"] = it if (may and Vents.ITEMS.has(it)) or jar or banana or pad else ""
	# (the OWNER rank's KICKABLE switch: kicks and flings get them too)
	p["kickable"] = bool(ev.get("kickable", p.get("kickable", false)))
	# (V2.1) they're the Monk
	p["monk"] = bool(ev.get("mk", p.get("monk", false)))
	# (build 83) they play in VR through SteamVR (its logo over their name)
	p["svr"] = bool(ev.get("svr", p.get("svr", false)))


## Is that the same multiplayer version as ours? (older games sent a number)
static func my_version() -> String:
	return PROTO


static func same_version(v) -> bool:
	return typeof(v) == TYPE_STRING and v == my_version()


## Pickles or spiritB (no mod rank) in the vents for their board (or in the
## Testing place, through the vents): hidden from the world like the mods, but
## only while their head is really in that room.
static func _pickles_in_hall(p: Dictionary) -> bool:
	var pose: Dictionary = p.get("pose", {})
	if not ((bool(p.get("pickles", false)) or bool(p.get("spirit", false)) or bool(p.get("fin_me", false))) and pose.has("h")):
		return false
	var h: Vector3 = pose["h"]
	return h.distance_to(Vents.HALL) < Vents.HALL_LEN or TestPlace.holds(h) or ShroomCraft.holds(h)


## The vents (and DEATH, scythes, the JUMPSCARE): the owner, and people whose
## pass makes them OWNER, CO-OWNER or MODERATOR, or (V2.9.0) DEVELOPER or
## CO-DEVELOPER (passes only the developer's stamp makes).
static func _may_vent(p: Dictionary) -> bool:
	return bool(p.get("owner", false)) or str(p.get("pass_rtype", "")) in Roles.VENT_ROLES \
		or Roles.is_dev_role(str(p.get("pass_rtype", "")))


## (V2.8.0) GHOSTFUZZ from the Developer menu: DEVELOPERs and CO-DEVELOPERs.
static func _may_ghost(p: Dictionary) -> bool:
	return Roles.is_dev_role(str(p.get("pass_rtype", "")))


## (V2.9.0) The owner's things in the vents (the PICKLES and SPIRITB boards'
## things too): the owner, DEVELOPERs and CO-DEVELOPERs.
static func _owner_things(p: Dictionary) -> bool:
	return bool(p.get("owner", false)) or Roles.is_dev_role(str(p.get("pass_rtype", "")))


## (V2.9.0) May someone with this ID and pass watch a room unseen? The owner,
## DEVELOPERs and CO-DEVELOPERs (their pass checks out for that ID).
static func may_watch(pid: String, pk) -> bool:
	if Roles.is_owner_id(pid):
		return true
	if typeof(pk) != TYPE_DICTIONARY:
		return false
	return Roles.is_dev_role(str(Roles.check_pass(pk, pid).get("role", "")))


## (V2.8.0) Hosting: the changes to the map's objects so far, to someone who
## just came in (only if there are any).
func _send_objects(peer: int) -> void:
	if main.devmenu == null or main.devmenu.objects.states.is_empty():
		return
	_send_event(peer, main.devmenu.objects.all_events())


func _on_join_request(msg: Dictionary) -> void:
	var from := str(msg.get("from", ""))
	if from == "":
		return
	if not same_version(msg.get("v", "")):
		_publish(PREFIX + "p/" + from, {"k": "no", "from": my_id, "why": OTHER_VERSION})
		return
	var rejoin := _slot_of_id(from) >= 0
	if players.size() >= MAX_PLAYERS and not rejoin and not bool(msg.get("w", false)):
		_publish(PREFIX + "p/" + from, {"k": "no", "from": my_id, "why": "That room is full"})
		return
	var eps: Array = msg.get("eps", [])
	# their stamp will have to mark nh; ours marks their number (who we are)
	var nh := Identity.nonce()
	punching[from] = {"eps": eps, "until": _now() + PUNCH_TIME, "nh": nh}
	_publish(PREFIX + "p/" + from, {"k": "ok", "from": my_id, "eps": _my_eps(), "name": room_name, "nh": nh,
		"hpub": main.identity.pub_pem, "hsig": main.identity.sign("host:" + str(msg.get("nc", "")) + ":" + my_id)})


func _punch_from_host(now: float) -> void:
	if enet == null or now < punch_at:
		return
	punch_at = now + PUNCH_EVERY
	var magic := (PUNCH_MAGIC + my_id).to_utf8_buffer()
	for id in punching.keys():
		var p: Dictionary = punching[id]
		if now > float(p["until"]):
			punching.erase(id)
			continue
		for ep in p["eps"]:
			if typeof(ep) == TYPE_ARRAY and ep.size() == 2:
				enet.host.socket_send(str(ep[0]), int(ep[1]), magic)


func _on_peer_connected(peer: int) -> void:
	live_peers[peer] = true
	if mode == HOSTING:
		var pp := enet.get_peer(peer)
		if pp:
			pp.set_timeout(32, int(GONE_AFTER * 1000.0) - 2000, int(GONE_AFTER * 1000.0) + 5000)


func _on_peer_disconnected(peer: int) -> void:
	live_peers.erase(peer)
	drop_at.erase(peer)
	watchers.erase(peer)
	if mode == HOSTING:
		var s := _slot_of_peer(peer)
		if s > 0:
			_remove_player(s, "dissolve" if players[s].get("leaving", "") == "" else "poof")
	elif mode == JOINED and peer == 1:
		_host_gone()


func _slot_of_peer(peer: int) -> int:
	for s in players:
		if int(players[s]["peer"]) == peer and s != 0:
			return s
	return -1


func _slot_of_id(id: String) -> int:
	for s in players:
		if str(players[s]["id"]) == id:
			return s
	return -1


func _free_slot() -> int:
	for s in range(1, MAX_PLAYERS):
		if not players.has(s):
			return s
	return -1


func _remove_player(s: int, how: String) -> void:
	if not players.has(s):
		return
	if netgame:
		netgame.on_player_left(s)
	var p: Dictionary = players[s]
	print(Net.who_line("Player left", str(p.get("name", "?")), int(p.get("color", 0)), str(p.get("pid", "")), bool(p.get("owner", false))))
	players.erase(s)
	_drop_avatar(s, how)
	_send_event_all({"t": "left", "slot": s, "how": how})
	_send_roster()
	changed.emit()


## The NonSaver's hidden menu: the host kicks anyone out of its room (owners
## too, KICKABLE or not: it's the host's room) with the room's own "kick"
## message (every version understands it), and keeps them out until the room
## closes. True if they're gone.
func host_kick(s: int) -> bool:
	if mode != HOSTING or s <= 0 or not players.has(s):
		return false
	var p: Dictionary = players[s]
	kicked_ids[str(p.get("pid", ""))] = true
	var peer := int(p["peer"])
	print(Net.who_line("Player kicked", str(p.get("name", "?")), int(p.get("color", 0)), str(p.get("pid", "")), false))
	kicks += 1
	_send_event(peer, {"t": "kick", "why": "You were kicked from the room"})
	enet.poll()
	drop_at[peer] = _now() + 0.5
	p["leaving"] = "poof"
	_remove_player(s, "poof")
	return true


func _send_roster() -> void:
	var list := roster_list(false)
	var shown := roster_list(true)
	for s in players:
		if s != 0:
			var lst: Array = shown if reveal_to(players[s]) else list
			_send_event(int(players[s]["peer"]), {"t": "roster", "you": s, "players": lst, "room": room_name})
	for w in watchers:
		var wl: Array = shown if Roles.is_developer_id(str(watchers[w].get("pid", ""))) else list
		_send_event(int(w), {"t": "roster", "you": -1, "players": wl, "room": room_name})
	_sync_avatars()


## The room's list of everyone. The owner's ID stays out (and an OWNER's the
## owner made, like the owner's computer): everyone sees "owner" instead.
## (V2.9.1) reveal: the developer's list has them (the developer gives owners
## like PICKLES a role too, and needs their ID for its stamp).
func roster_list(reveal: bool) -> Array:
	var list := []
	for s in players:
		var p: Dictionary = players[s]
		var owner: bool = p.get("owner", false)
		var hide: bool = (owner or bool(p.get("pass_owner", false))) and not reveal
		list.append({"slot": s, "name": p["name"], "color": p["color"], "hat": p["hat"], "badge": p["badge"], "black": p["black"],
			"pid": "" if hide else str(p.get("pid", "")), "owner": owner, "role": str(p.get("role", "")),
			"rc": str(p.get("rc", "ffffff")), "tag": bool(p.get("tag", false)), "owned": p.get("owned", []),
			"death": bool(p.get("death", false)), "item": str(p.get("item", "")), "kickable": bool(p.get("kickable", false)),
			"monk": bool(p.get("monk", false)), "fin": bool(p.get("fin", false)), "svr": bool(p.get("svr", false))})
	return list


## (V2.9.1) Does this player get everyone's IDs? Only the developer.
static func reveal_to(p: Dictionary) -> bool:
	return bool(p.get("owner", false)) and Roles.is_developer_id(str(p.get("pid", "")))


# ===================================================================== join

func _join_ready() -> void:
	# keep the socket open: we punch through our router with it
	join_nonce = Identity.nonce()
	_publish(PREFIX + "p/" + host_id, {"k": "join", "from": my_id, "eps": _my_eps(), "v": my_version(), "nc": join_nonce, "w": watching})
	join_sent_at = _now()


func _on_join_ok(msg: Dictionary) -> void:
	# the host's stamp has to mark our number: then we know who they are
	var hpub := str(msg.get("hpub", ""))
	if not Identity.verify(hpub, "host:" + join_nonce + ":" + host_id, str(msg.get("hsig", ""))):
		_fail("Couldn't check who's hosting that room")
		return
	host_pid = Identity.id_of(hpub)
	host_nh = str(msg.get("nh", ""))
	host_eps = msg.get("eps", [])
	punch_until = _now() + PUNCH_TIME
	punch_at = 0.0


func _punch_from_client(now: float) -> void:
	if stun_udp == null or host_eps.is_empty():
		return
	# a punch from the host got through: that's the address to use
	while stun_udp.get_available_packet_count() > 0:
		var pkt := stun_udp.get_packet()
		var ip := stun_udp.get_packet_ip()
		var p := stun_udp.get_packet_port()
		if pkt.get_string_from_utf8() == PUNCH_MAGIC + host_id:
			_connect_enet(ip, p)
			return
	if now >= punch_until:
		# nothing came back: try the host's internet address anyway
		var ep: Array = host_eps[0]
		_connect_enet(str(ep[0]), int(ep[1]))
		return
	if now >= punch_at:
		punch_at = now + PUNCH_EVERY
		var magic := (PUNCH_MAGIC + my_id).to_utf8_buffer()
		for ep in host_eps:
			if typeof(ep) == TYPE_ARRAY and ep.size() == 2:
				stun_udp.set_dest_address(str(ep[0]), int(ep[1]))
				stun_udp.put_packet(magic)


func _connect_enet(ip: String, p: int) -> void:
	stun_udp.close()
	stun_udp = null
	host_eps = []
	enet = ENetMultiplayerPeer.new()
	if enet.create_client(ip, p, 0, 0, 0, port) != OK:
		_fail("Couldn't connect to that room")
		return
	enet.peer_connected.connect(_on_peer_connected_client)
	enet.peer_disconnected.connect(_on_peer_disconnected)


func _on_peer_connected_client(peer: int) -> void:
	if peer != 1:
		return
	var pp := enet.get_peer(1)
	if pp:
		pp.set_timeout(32, int(HOST_GONE_AFTER * 1000.0) - 1000, int(HOST_GONE_AFTER * 1000.0) + 5000)
	# who we are, proved with our secret stamp, plus our role pass (if any)
	var hello := _profile_fields()
	hello["t"] = "hello"
	hello["id"] = my_id
	hello["pid"] = main.identity.claim()
	hello["pub"] = main.identity.pub_pem
	hello["sig"] = main.identity.sign("join:" + host_nh + ":" + my_id) if not test_bad_stamp else "00ff"
	# (no rank: nothing to read, and no red line in the console about it)
	var kept := str(main.profile.get_value("roles", "pass", ""))
	var pk = JSON.parse_string(kept) if kept != "" else null
	hello["pass"] = pk if typeof(pk) == TYPE_DICTIONARY else {}
	hello["watch"] = watching
	_send_event(1, hello)


## What everyone sees of you (and the owner's role giver: what you own).
func _profile_fields() -> Dictionary:
	return {"name": player.pname, "color": player.color_idx, "hat": player.hat, "badge": player.face_badge,
		"black": player.badge_on, "tag": player.nametag_on, "owned": Array(player.owned),
		"death": main.vents != null and main.vents.death, "item": main.vents.item if main.vents else "",
		"kickable": main.vents != null and main.vents.kickable, "pk": main.vents != null and main.vents.is_pickles(),
		"sb": main.vents != null and main.vents.is_spirit(), "mk": player.monk_on,
		"fn": main.vents != null and main.vents.is_fin(), "svr": main.steamvr and main.xr_on}


## "FUZZY · color: blue · Id: K7M2..." for the log; just the color for the
## owner (their name and ID stay out of everyone's log, their own too).
static func who(n: String, color_idx: int, pid: String, owner: bool) -> String:
	var c: String = "color: " + str(COLOR_NAMES[posmod(color_idx, COLOR_NAMES.size())])
	if owner:
		return "· " + c
	return "%s · %s · Id: %s" % [n, c, pid if pid != "" else "?"]


static func who_line(what: String, n: String, color_idx: int, pid: String, owner: bool) -> String:
	return what + (" " if owner else ": ") + who(n, color_idx, pid, owner)


func _host_gone() -> void:
	if mode != JOINED or closing_at >= 0.0:
		return
	if avatars.has(0):
		avatars[0].dissolve(_now())
	_go_offline_soon("closed")
	closing_at = _now() + 1.9 # let them see it dissolve


# ================================================================= messages
# First byte: 1 pose (you -> host), 2 poses (host -> everyone), 3 event (JSON),
# 4 bots (host -> everyone), 5 voice (VoiceChat: you -> host -> everyone else),
# 9 TV games, 10 and 11 where the added bots set off to (host -> everyone,
# build 116 and 117).

func _send_event(peer: int, ev: Dictionary) -> void:
	if enet == null or enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED or test_mute:
		return
	var b := PackedByteArray([3])
	b.append_array(JSON.stringify(ev).to_utf8_buffer())
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	enet.set_target_peer(peer)
	enet.put_packet(b)


func _send_event_all(ev: Dictionary) -> void:
	for s in players:
		if s != 0:
			_send_event(int(players[s]["peer"]), ev)
	for w in watchers:
		_send_event(int(w), ev)


## (V2.7.0) Hosting: to the owner watching unseen, by their connection.
func send_event_peer(peer: int, ev: Dictionary) -> void:
	if mode == HOSTING:
		_send_event(peer, ev)


# --- for NetGame: rounds and the shared world ---
func send_event_all(ev: Dictionary) -> void:
	if mode == HOSTING:
		_send_event_all(ev)


## Hosting: to everyone but one (the one it came from).
func send_event_except(s: int, ev: Dictionary) -> void:
	if mode != HOSTING:
		return
	for o in players:
		if o != 0 and o != s:
			_send_event(int(players[o]["peer"]), ev)
	for w in watchers:
		_send_event(int(w), ev)


func send_event_to(s: int, ev: Dictionary) -> void:
	if mode == HOSTING and players.has(s) and s != 0:
		_send_event(int(players[s]["peer"]), ev)


func send_event_host(ev: Dictionary) -> void:
	if mode == JOINED:
		_send_event(1, ev)


## A voice packet (VoiceChat): to the host, who passes it on; or, hosting, to
## everyone. Never waits for a lost one.
func send_voice(b: PackedByteArray) -> void:
	if enet == null or enet.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or test_mute:
		return
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	if mode == JOINED:
		if watching:
			return
		enet.set_target_peer(1)
		enet.put_packet(b)
	elif mode == HOSTING:
		var me_vents: bool = main.vents != null and main.vents.hidden()
		for s in players:
			if s != 0 and bool(players[s].get("vents", false)) == me_vents:
				enet.set_target_peer(int(players[s]["peer"]))
				enet.put_packet(b)
		for w in watchers:
			enet.set_target_peer(int(w))
			enet.put_packet(b)


## A raw packet to everyone in your room (hosting), reliable or not.
## (build 117) ...or to one of them.
func send_packet_to(s: int, pkt: PackedByteArray) -> void:
	if enet == null or mode != HOSTING or test_mute or s == 0 or not players.has(s):
		return
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	enet.set_target_peer(int(players[s]["peer"]))
	enet.put_packet(pkt)


func send_all(pkt: PackedByteArray, reliable: bool) -> void:
	if enet == null or mode != HOSTING or test_mute:
		return
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	for s in players:
		if s != 0:
			enet.set_target_peer(int(players[s]["peer"]))
			enet.put_packet(pkt)
	for w in watchers:
		enet.set_target_peer(int(w))
		enet.put_packet(pkt)


func _read_packets(now: float) -> void:
	if enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return # the host already hung up (we're on our way out)
	enet.poll()
	while enet and enet.get_available_packet_count() > 0:
		var peer := enet.get_packet_peer()
		var pkt := enet.get_packet()
		if pkt.is_empty():
			continue
		if mode == HOSTING:
			_host_packet(peer, pkt, now)
		else:
			_client_packet(pkt, now)


func _host_packet(peer: int, pkt: PackedByteArray, now: float) -> void:
	var s := _slot_of_peer(peer)
	if watchers.has(peer):
		_watcher_packet(peer, pkt)
		return
	if pkt[0] == 3:
		var ev = JSON.parse_string(pkt.slice(1).get_string_from_utf8())
		if typeof(ev) != TYPE_DICTIONARY:
			return
		match str(ev.get("t", "")):
			"hello":
				var id := str(ev.get("id", ""))
				# their secret stamp must mark the number we gave them: otherwise
				# they're out. Their ID is the one that stamp makes, whatever they
				# say (build 111: who has a newer list of tied IDs than we do says
				# another one, and was kicked for it)
				var nh := str(punching.get(id, {}).get("nh", ""))
				var pub := str(ev.get("pub", ""))
				var pid := Identity.id_of(pub) if pub != "" else ""
				if nh == "" or pid == "" or not Identity.verify(pub, "join:" + nh + ":" + id, str(ev.get("sig", ""))):
					print("Player kicked: couldn't check their ID")
					kicks += 1
					_send_event(peer, {"t": "kick", "why": "Couldn't check your ID"})
					enet.poll()
					drop_at[peer] = now + 0.5
					return
				if bool(ev.get("watch", false)):
					# (V2.7.0) the owner, watching unseen: only the owner's
					# stamp gets in this way (V2.9.0: and the developer's
					# DEVELOPERs and CO-DEVELOPERs, by their pass)
					if not may_watch(pid, ev.get("pass", {})):
						kicks += 1
						_send_event(peer, {"t": "kick", "why": "Couldn't join that room"})
						enet.poll()
						drop_at[peer] = now + 0.5
						return
					watchers[peer] = {"id": id, "pid": pid}
					punching.erase(id)
					_send_roster()
					if netgame:
						netgame.on_watcher(peer)
					_send_objects(peer)
					return
				if kicked_ids.has(pid):
					# kicked from this room (the NonSaver's hidden menu): not back in
					print("Player kicked: kicked from this room before")
					kicks += 1
					_send_event(peer, {"t": "kick", "why": "You were kicked from this room"})
					enet.poll()
					drop_at[peer] = now + 0.5
					return
				var old := _slot_of_id(id)
				if old > 0:
					s = old # back after a drop-out
				elif s < 0:
					s = _free_slot()
				if s < 0:
					enet.disconnect_peer(peer)
					return
				var was: bool = players.has(s)
				var pk = ev.get("pass", {})
				var role_body := Roles.check_pass(pk, pid) if typeof(pk) == TYPE_DICTIONARY else {}
				if Roles.is_secret(str(role_body.get("role", ""))):
					role_body = {}
				var p := {"id": id, "peer": peer, "pid": pid, "last_rx": now, "afk": false, "away": false, "wardrobe": false, "pose": {},
					"pass_role": Roles.display(role_body), "pass_rc": Roles.color_of(role_body).to_html(false),
					"pass_perms": Roles.perms_of(role_body), "pass_owner": str(role_body.get("role", "")) == "OWNER",
					"pass_rtype": str(role_body.get("role", ""))}
				_apply_profile(p, ev)
				players[s] = p
				punching.erase(id)
				_send_roster()
				if netgame:
					netgame.on_player_joined(s)
				_send_objects(peer)
				if not was:
					print(Net.who_line("Player joined", p["name"], p["color"], pid, p["owner"] or p["pass_owner"]))
					main.ui.toast(p["name"] + " joined", Color("#7bed9f"))
				changed.emit()
			"profile":
				if s > 0:
					_apply_profile(players[s], ev)
					_send_roster()
			"relay":
				# a role or a ban for someone in the room (from the owner or a CO-OWNER)
				if s > 0:
					_relay(s, int(ev.get("to", -1)), ev.get("m", {}))
			"bye":
				if s > 0:
					var how := "dissolve" if str(ev.get("why", "")) == "afk" else "poof"
					players[s]["leaving"] = how
					_remove_player(s, how)
			"rp", "wd":
				if s > 0 and players.has(s) and netgame:
					netgame.host_event(s, ev)
			"cb", "cbq", "ch":
				# (build 96) ShroomCraft: someone broke or placed a block, or
				# asks for all of them; (build 115) or says what they hold and do
				if s > 0 and players.has(s) and main.shroomcraft:
					main.shroomcraft.host_event(s, ev)
			"fb":
				# a mod's FLING HAMMER hit one of our bots (we run the bots here)
				if s > 0 and players.has(s) and _may_vent(players[s]) and str(players[s].get("item", "")) == "hammer" and main.vents:
					main.vents.fling_bot(int(ev.get("b", -1)), ev.get("f", []))
			"xb":
				# (build 116) the Admin tab's bots: only for the developer (their
				# ID was checked when they came in)
				if s > 0 and players.has(s) and ev.has("q") and main.crowd:
					main.crowd.asked(s) # (build 117: anyone may ask where they all are)
				elif s > 0 and players.has(s) and bool(players[s].get("owner", false)) and Roles.is_main_owner_id(str(players[s].get("pid", ""))) and main.crowd:
					main.crowd.host_event(ev)
			"ob":
				# (V2.8.0) the developer (V2.9.0: or a DEVELOPER) changed one of
				# the map's objects: here too, and on to everyone else (nobody
				# else may)
				if s > 0 and players.has(s) and bool(players[s].get("devobj", false)) and main.devmenu:
					main.devmenu.objects.host_event(s, ev)
		return
	if s < 0 or not players.has(s):
		return
	if (pkt[0] == VoiceChat.PKT2 or pkt[0] == VoiceChat.PKT) and pkt.size() > 3:
		# someone talking: on to everyone else, and out of their fuzz here
		pkt[1] = s
		if not test_mute:
			enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
			var sv: bool = players[s].get("vents", false)
			for o in players:
				if o != 0 and o != s and bool(players[o].get("vents", false)) == sv:
					enet.set_target_peer(int(players[o]["peer"]))
					enet.put_packet(pkt)
			for w in watchers:
				enet.set_target_peer(int(w))
				enet.put_packet(pkt)
		if main.voice:
			main.voice.hear(s, pkt)
		return
	if pkt[0] == TVGames.PKT:
		# (build 84) someone playing on the vents' TV: on to everyone in there
		if str(players[s].get("item", "")) == Pad64.ITEM and pkt.size() >= TVGames.HEAD and pkt.size() < 100:
			pkt[1] = s
			_tv_out(pkt, s)
			main.tv_games.hear(s, pkt)
		return
	if pkt[0] == 1 and pkt.size() >= 2 + POSE_BYTES:
		var p: Dictionary = players[s]
		p["last_rx"] = now
		p["afk"] = (pkt[1] & 1) != 0
		p["wardrobe"] = (pkt[1] & 4) != 0
		p["pose"] = unpack_pose(pkt, 2)
		p["vents"] = (pkt[1] & 8) != 0 and (_may_vent(p) or _pickles_in_hall(p))
		p["ghost"] = (pkt[1] & 16) != 0 and (_may_vent(p) or _may_ghost(p))
		if avatars.has(s):
			avatars[s].push_pose(now, p["pose"])


func _client_packet(pkt: PackedByteArray, now: float) -> void:
	last_host_rx = now
	if pkt[0] == 3:
		var ev = JSON.parse_string(pkt.slice(1).get_string_from_utf8())
		if typeof(ev) != TYPE_DICTIONARY:
			return
		match str(ev.get("t", "")):
			"roster":
				var first := mode == JOINING
				my_slot = int(ev.get("you", -1))
				room_name = str(ev.get("room", room_name))
				var keep := {}
				for e in ev.get("players", []):
					var s := int(e.get("slot", -1))
					if s < 0:
						continue
					var seen_before := players.has(s)
					var p: Dictionary = players.get(s, {"last_rx": now, "afk": false, "away": false, "pose": {}})
					p["name"] = str(e.get("name", "?"))
					p["color"] = int(e.get("color", 0))
					p["hat"] = str(e.get("hat", ""))
					p["badge"] = str(e.get("badge", ""))
					p["black"] = bool(e.get("black", false))
					p["pid"] = str(e.get("pid", ""))
					# the host's own claims: only as good as its stamp (checked when we joined)
					p["owner"] = bool(e.get("owner", false)) and (s != 0 or Roles.is_owner_id(host_pid))
					if s == 0 and not p["owner"] and str(e.get("role", "")) != "OWNER":
						p["pid"] = host_pid
					p["role"] = str(e.get("role", ""))
					p["rc"] = str(e.get("rc", "ffffff"))
					p["tag"] = bool(e.get("tag", false))
					p["death"] = bool(e.get("death", false))
					p["item"] = str(e.get("item", ""))
					p["kickable"] = bool(e.get("kickable", false))
					p["monk"] = bool(e.get("monk", false))
					# (build 82) FIN (the host checked his ID; the host itself: by
					# the ID it joined with)
					p["fin"] = bool(e.get("fin", false)) and p["owner"] and (s != 0 or Roles.is_fin_id(host_pid))
					# (build 83) they play through SteamVR
					p["svr"] = bool(e.get("svr", false))
					var owned = e.get("owned", [])
					p["owned"] = owned if typeof(owned) == TYPE_ARRAY else []
					keep[s] = p
					if not seen_before and s != int(ev.get("you", -1)):
						print(Net.who_line("Player joined", p["name"], p["color"], p["pid"], p["owner"]))
				players = keep
				_sync_avatars()
				if first:
					mode = JOINED
					status = ""
					lost_since = -1.0
					_reset_afk()
					main.set_online(true)
					main.blink()
					_say(("Watching " + room_name + ": nobody can see you") if watching else ("You joined " + room_name))
				changed.emit()
			"left":
				var s := int(ev.get("slot", -1))
				if players.has(s):
					var p: Dictionary = players[s]
					print(Net.who_line("Player left", str(p.get("name", "?")), int(p.get("color", 0)), str(p.get("pid", "")), bool(p.get("owner", false))))
					players.erase(s)
					_drop_avatar(s, str(ev.get("how", "poof")))
					changed.emit()
			"kick":
				var why := str(ev.get("why", "You were removed from the room"))
				if mode == JOINING:
					_fail(why)
				else:
					_go_offline_soon(why)
					closing_at = now + 0.2
			"role", "ban", "hit":
				_direct(ev)
			"close":
				if avatars.has(0):
					avatars[0].poof()
				_go_offline_soon("closed")
				closing_at = now + 0.6
			"gs", "ge", "wv":
				if mode == JOINED and netgame:
					netgame.client_event(ev)
			"cb", "cba", "cbn", "ch":
				# (build 96) ShroomCraft's blocks, (build 115) and what others do
				if mode == JOINED and main.shroomcraft:
					main.shroomcraft.client_event(ev)
			"ob", "obs":
				# (V2.8.0) the map's objects, as the developer changed them
				if mode == JOINED and main.devmenu:
					main.devmenu.objects.client_event(ev)
		return
	if pkt[0] == 4:
		if mode == JOINED and netgame:
			netgame.on_bots(pkt, now)
		return
	if (pkt[0] == Crowd.PKT or pkt[0] == Crowd.PKT2) and pkt.size() >= 2:
		if mode == JOINED and main.crowd:
			main.crowd.take_moves(pkt, now)
		return
	if (pkt[0] == VoiceChat.PKT2 or pkt[0] == VoiceChat.PKT) and pkt.size() > 3:
		if main.voice:
			main.voice.hear(pkt[1], pkt)
		return
	if pkt[0] == TVGames.PKT and pkt.size() >= TVGames.HEAD:
		main.tv_games.hear(pkt[1], pkt)
		return
	if pkt[0] == 2 and pkt.size() >= 2:
		var count := pkt[1]
		var off := 2
		for i in range(count):
			if off + 2 + POSE_BYTES > pkt.size():
				break
			var s := pkt[off]
			var flags := pkt[off + 1]
			var pose := unpack_pose(pkt, off + 2)
			off += 2 + POSE_BYTES
			if s == my_slot or not players.has(s):
				continue
			var p: Dictionary = players[s]
			p["afk"] = (flags & 1) != 0
			p["away"] = (flags & 2) != 0
			p["wardrobe"] = (flags & 4) != 0
			p["vents"] = (flags & 8) != 0
			p["ghost"] = (flags & 16) != 0
			p["pose"] = pose
			if avatars.has(s) and not p["away"]:
				avatars[s].push_pose(now, pose)


# ==================================================================== poses

## head + hands (60 bytes), then how purple a glowshroom made you (1) and the
## rope you hang on: its number + 1 (0 none), which hand, how far down (3)
const POSE_BYTES := 64


func my_pose() -> Dictionary:
	# GHOST MONKE (NonSaver): everyone else sees you frozen where you turned it on
	if not ghost_pose.is_empty():
		return ghost_pose
	# in the wardrobe: everyone else sees you where you left (sat on a chair)
	if main.wardrobe.active and not world_pose.is_empty():
		return world_pose
	var head := player.head
	var hb := player.head_basis
	var l: Vector3 = player.hands[0].pos
	var lb: Basis = player.hands[0].world_basis.orthonormalized()
	var r: Vector3 = player.hands[1].pos
	var rb: Basis = player.hands[1].world_basis.orthonormalized()
	var g: Glowshrooms = main.glowshrooms
	var dd: DeathDream = main.death_dream
	if g.away or (dd != null and dd.away):
		# a glowshroom trip (or the DEATH dream) took you off somewhere weird:
		# everyone else sees your fuzz still standing where you left, moving its
		# head and hands like you
		var home := g.home_xform() if g.away else dd.home_xform()
		head = home * head
		hb = home.basis * hb
		l = home * l
		lb = home.basis * lb
		r = home * r
		rb = home.basis * rb
	var ropes: Ropes = main.ropes
	var pose := {"h": head, "hq": hb.orthonormalized().get_rotation_quaternion(),
		"l": l, "lq": lb.get_rotation_quaternion(), "r": r, "rq": rb.get_rotation_quaternion(),
		"tint": g.tint, "rope": [ropes.swing_rope, maxi(ropes.swing_hand, 0), ropes.swing_s]}
	if not main.wardrobe.active and not player.room_mode:
		world_pose = pose
	return pose


static func pack_pose(b: PackedByteArray, off: int, pose: Dictionary) -> void:
	var o := off
	for k in ["h", "l", "r"]:
		var v: Vector3 = pose[k]
		b.encode_float(o, v.x)
		b.encode_float(o + 4, v.y)
		b.encode_float(o + 8, v.z)
		o += 12
	for k in ["hq", "lq", "rq"]:
		var q: Quaternion = (pose[k] as Quaternion).normalized()
		b.encode_s16(o, int(round(q.x * 32767.0)))
		b.encode_s16(o + 2, int(round(q.y * 32767.0)))
		b.encode_s16(o + 4, int(round(q.z * 32767.0)))
		b.encode_s16(o + 6, int(round(q.w * 32767.0)))
		o += 8
	b[o] = clampi(int(round(float(pose.get("tint", 0.0)) * 255.0)), 0, 255)
	var rope: Array = pose.get("rope", [-1, 0, 0.0])
	var ri := int(rope[0])
	b[o + 1] = ri + 1 if ri >= 0 and ri < 255 else 0
	b[o + 2] = clampi(int(rope[1]), 0, 1)
	b[o + 3] = clampi(int(round(float(rope[2]) * 40.0)), 0, 255)


static func unpack_pose(b: PackedByteArray, off: int) -> Dictionary:
	var pose := {}
	var o := off
	for k in ["h", "l", "r"]:
		pose[k] = Vector3(b.decode_float(o), b.decode_float(o + 4), b.decode_float(o + 8))
		o += 12
	for k in ["hq", "lq", "rq"]:
		var q := Quaternion(b.decode_s16(o) / 32767.0, b.decode_s16(o + 2) / 32767.0, b.decode_s16(o + 4) / 32767.0, b.decode_s16(o + 6) / 32767.0)
		pose[k] = q.normalized() if q.length_squared() > 1e-6 else Quaternion.IDENTITY
		o += 8
	if o + 4 <= b.size():
		pose["tint"] = b[o] / 255.0
		pose["rope"] = [b[o + 1] - 1, b[o + 2], b[o + 3] / 40.0]
	return pose


func _send_poses(now: float) -> void:
	if now < send_at or enet == null or enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	send_at = now + SEND_EVERY
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	# 1: AFK, 4: in the wardrobe (2, "quiet", is the host's to say)
	# 8: in the vents (or under the ground), 16: GHOSTFUZZ, 32: always (builds
	# up to 102 would hide you without it)
	var flags := (1 if afk else 0) | (4 if main.wardrobe.active else 0) | (8 if main.vents and main.vents.hidden() else 0) \
		| (16 if main.vents and main.vents.ghost else 0) | 32
	if mode == JOINED:
		if test_mute or watching:
			return
		var b := PackedByteArray()
		b.resize(2 + POSE_BYTES)
		b[0] = 1
		b[1] = flags
		pack_pose(b, 2, my_pose())
		enet.set_target_peer(1)
		enet.put_packet(b)
	elif mode == HOSTING:
		if test_mute:
			return
		players[0]["pose"] = my_pose()
		players[0]["afk"] = flags & 1 != 0
		players[0]["wardrobe"] = flags & 4 != 0
		players[0]["vents"] = flags & 8 != 0
		players[0]["ghost"] = flags & 16 != 0
		var list := []
		for s in players:
			if not players[s]["pose"].is_empty():
				list.append(s)
		var b := PackedByteArray()
		b.resize(2 + list.size() * (2 + POSE_BYTES))
		b[0] = 2
		b[1] = list.size()
		var off := 2
		for s in list:
			var p: Dictionary = players[s]
			b[off] = s
			b[off + 1] = (1 if p["afk"] else 0) | (2 if (p["away"] or p["afk"]) else 0) | (4 if p.get("wardrobe", false) else 0) \
				| (8 if p.get("vents", false) else 0) | (16 if p.get("ghost", false) else 0) | 32
			pack_pose(b, off + 2, p["pose"])
			off += 2 + POSE_BYTES
		for s in players:
			if s != 0:
				enet.set_target_peer(int(players[s]["peer"]))
				enet.put_packet(b)
		for w in watchers:
			enet.set_target_peer(int(w))
			enet.put_packet(b)


## (build 84) What you're doing on the vents' TV, to everyone in there.
func tv_send(pkt: PackedByteArray) -> void:
	if test_mute or enet == null or enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	if mode == JOINED:
		if watching:
			return
		enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		enet.set_target_peer(1)
		enet.put_packet(pkt)
	elif mode == HOSTING:
		_tv_out(pkt, 0)


## Hosting: to everyone in the vents but whoever it's from.
func _tv_out(pkt: PackedByteArray, from: int) -> void:
	if test_mute:
		return
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	for o in players:
		if o != 0 and o != from and bool(players[o].get("vents", false)):
			enet.set_target_peer(int(players[o]["peer"]))
			enet.put_packet(pkt)


# ================================================================== avatars

func _sync_avatars() -> void:
	for s in players:
		if s == my_slot:
			continue
		var p: Dictionary = players[s]
		var a: RemoteAvatar = avatars.get(s)
		if a == null:
			a = RemoteAvatar.new()
			avatars_root.add_child(a)
			a.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
			avatars[s] = a
		a.slot = s
		a.set_role(str(p.get("pid", "")), bool(p.get("owner", false)), str(p.get("role", "")), Color(str(p.get("rc", "ffffff"))), bool(p.get("tag", false)),
			bool(p.get("fin", false)))
		a.set_profile(str(p["name"]), int(p["color"]), str(p["hat"]), str(p["badge"]), bool(p["black"]))
		a.set_vent_look(bool(p.get("death", false)), str(p.get("item", "")))
		a.set_monk(bool(p.get("monk", false)))
		a.set_steamvr(bool(p.get("svr", false)))
	for s in avatars.keys():
		if not players.has(s):
			_drop_avatar(s, "poof")


func _drop_avatar(s: int, how: String) -> void:
	if not avatars.has(s):
		return
	var a: RemoteAvatar = avatars[s]
	avatars.erase(s)
	if how == "dissolve":
		a.dissolve(_now(), true)
		fading.append(a)
	else:
		a.poof(true)


## Someone who left dissolving keeps dissolving until they're gone (they're
## not in avatars any more, so nothing else moves them along).
func _fade_step(dt: float, now: float) -> void:
	for a in fading.duplicate():
		if not is_instance_valid(a) or a.is_queued_for_deletion():
			fading.erase(a)
		else:
			a.update(dt, now)


# ==================================================================== update

## Just the message boards (while the loading screen's up, too).
func pump(now: float) -> void:
	for c in brokers:
		c.poll(now)


func update(dt: float, now: float) -> void:
	clock = now
	pump(now)
	_bans_update(now)
	for mid in seen.keys():
		if now - float(seen[mid]) > 30.0:
			seen.erase(mid)
	var pruned := false
	for id in rooms.keys():
		if now - float(rooms[id]["at"]) > ROOM_TTL:
			rooms.erase(id)
			pruned = true
	if pruned:
		rooms_changed.emit()
	_stun_poll(now)
	if closing_at >= 0.0 and now >= closing_at:
		_finish_leaving()
		return
	match mode:
		JOINING:
			_punch_from_client(now)
			if enet:
				_read_packets(now)
			if mode == JOINING and now > join_deadline:
				_fail("Couldn't connect to that room" if host_id != "" else "No room with that code")
		HOSTING:
			if enet:
				for peer in drop_at.keys():
					if now >= float(drop_at[peer]):
						drop_at.erase(peer)
						if live_peers.has(peer):
							enet.disconnect_peer(peer)
				_punch_from_host(now)
				_read_packets(now)
				if now >= announce_at:
					announce_at = now + ANNOUNCE_EVERY
					_announce()
				_host_presence(now)
		JOINED:
			if enet:
				_read_packets(now)
			_client_presence(now)
	if in_room():
		_afk_step(now)
		_send_poses(now)
	var me_vents: bool = main.vents != null and (main.vents.inside or main.vents.in_test())
	for s in avatars:
		var a: RemoteAvatar = avatars[s]
		var p: Dictionary = players.get(s, {})
		var gone: bool = p.get("away", false) or (s == 0 and host_away)
		var wardrobe: bool = p.get("wardrobe", false) and not gone
		var vents: bool = p.get("vents", false)
		if vents != a.in_vents:
			# in or out of the vents: no gliding across the sky in between
			a.in_vents = vents
			a.snaps.clear()
		a.ghosted = p.get("ghost", false)
		a.set_away(gone or p.get("afk", false) or wardrobe, now, wardrobe)
		a.update(dt, now)
		# in the vents: only those in there see them. (Those outside stay where
		# they are for the vent people too: walled off, but the TV shows them.)
		# GHOSTFUZZ: nobody sees them.
		if (vents and not me_vents) or a.ghosted:
			a.visible = false
	_fade_step(dt, now)
	if netgame and in_room():
		netgame.update(dt, now)


func _host_presence(now: float) -> void:
	var anyone := false
	for s in players.keys():
		if s == 0:
			continue
		var p: Dictionary = players[s]
		var quiet := now - float(p["last_rx"])
		p["away"] = quiet > AWAY_AFTER
		if p["away"]:
			p["wardrobe"] = false # gone quiet: just "away"
		if quiet < HOST_GONE_AFTER:
			anyone = true
		if quiet > GONE_AFTER:
			_remove_player(s, "dissolve")
	# can't reach a message board or any player for 15 s: close the room
	var boards_down := not online_ok() and not local_test
	if boards_down and not anyone:
		if lost_since < 0.0:
			lost_since = now
		elif now - lost_since > HOST_GONE_AFTER:
			leave("hostlost")
	else:
		lost_since = -1.0


func _client_presence(now: float) -> void:
	var quiet := now - last_host_rx
	var was := host_away
	host_away = quiet > AWAY_AFTER
	if host_away and not was:
		_say("Reconnecting...")
	elif was and not host_away:
		_say("Back online")
	if quiet > HOST_GONE_AFTER:
		_host_gone()


func _afk_step(now: float) -> void:
	var moved := player.head.distance_to(ref_head) > 0.05 or player.hands[0].pos.distance_to(ref_l) > 0.06 \
		or player.hands[1].pos.distance_to(ref_r) > 0.06
	if moved:
		ref_head = player.head
		ref_l = player.hands[0].pos
		ref_r = player.hands[1].pos
		still_since = now
		if afk:
			afk = false
			main.blink()
			_say("Welcome back!")
		return
	var still := now - still_since
	if not afk and still > AFK_AFTER:
		afk = true
		main.blink()
		main.ui.toast("You're away, move to come back", Color("#c59bff"), true, 6.0)
	if afk and still > AFK_KICK:
		leave("afk")


func _reset_afk() -> void:
	afk = false
	still_since = clock
	ref_head = player.head
	ref_l = player.hands[0].pos
	ref_r = player.hands[1].pos


## Your name/color/hat changed: tell the room.
func profile_changed() -> void:
	if mode == JOINED and not watching:
		var ev := _profile_fields()
		ev["t"] = "profile"
		_send_event(1, ev)
	elif mode == HOSTING and players.has(0):
		# (build 84: not while the room's still opening: it takes you as you
		# are when it's open)
		players[0] = _me_entry().merged({"pose": players[0].get("pose", {})}, true)
		_send_roster()


# ============================================================= roles + bans

## Joined: a message for the host (a FLING HAMMER hit on one of its bots).
func send_host(ev: Dictionary) -> void:
	if mode == JOINED:
		_send_event(1, ev)


## Send a role pass or a ban (stamped) to whoever's in slot `to`: straight
## there when hosting, through the host when joined.
func send_direct(to: int, msg: Dictionary) -> void:
	if mode == HOSTING:
		if to == 0:
			_direct(msg)
		elif players.has(to):
			_send_event(int(players[to]["peer"]), msg)
			_after_ban(to, msg)
	elif mode == JOINED:
		if to == my_slot:
			_direct(msg)
		else:
			_send_event(1, {"t": "relay", "to": to, "m": msg})


## (V2.7.0) Hosting: from the owner watching unseen. Only leaving, and a
## role or a ban for someone (stamped by the owner: their game checks it).
func _watcher_packet(peer: int, pkt: PackedByteArray) -> void:
	if pkt[0] != 3:
		return
	var ev = JSON.parse_string(pkt.slice(1).get_string_from_utf8())
	if typeof(ev) != TYPE_DICTIONARY:
		return
	match str(ev.get("t", "")):
		"bye":
			watchers.erase(peer)
			drop_at[peer] = clock + 0.5
		"relay":
			_relay(-1, int(ev.get("to", -1)), ev.get("m", {}))


## Hosting: pass it on (or it's for us).
func _relay(from: int, to: int, msg) -> void:
	if typeof(msg) != TYPE_DICTIONARY or not players.has(to):
		return
	if to == 0:
		_direct(msg)
	else:
		_send_event(int(players[to]["peer"]), msg)
		_after_ban(to, msg)


## Hosting: a real ban (stamped by someone allowed to) also takes them out
## of the room, in case their game doesn't close by itself. So does a kick
## (not of the OWNER rank unless they're KICKABLE, nor of a CO-OWNER by a
## MODERATOR).
func _after_ban(to: int, msg: Dictionary) -> void:
	if str(msg.get("t", "")) == "hit" and players.has(to):
		var hk = msg.get("k", {})
		var pp: Dictionary = players[to]
		var hb := Roles.check_hit(hk, str(pp.get("pid", "")), main.identity.now_unix()) if typeof(hk) == TYPE_DICTIONARY else {}
		if str(hb.get("kind", "")) == "kick" \
				and (not (bool(pp.get("owner", false)) or bool(pp.get("pass_owner", false))) or bool(pp.get("kickable", false))) \
				and not (str(pp.get("pass_rtype", "")) == "CO-OWNER" and Roles.hit_role(hb) == "MODERATOR"):
			drop_at[int(pp["peer"])] = clock + 2.0
		return
	if str(msg.get("t", "")) != "ban" or not players.has(to):
		return
	var p: Dictionary = players[to]
	var bk = msg.get("k", {})
	if typeof(bk) != TYPE_DICTIONARY or Roles.check_ban(bk, str(p.get("pid", ""))).is_empty():
		return
	print(Net.who_line("Player banned", str(p.get("name", "?")), int(p.get("color", 0)), str(p.get("pid", "")), bool(p.get("owner", false))))
	drop_at[int(p["peer"])] = clock + 2.0


## A role or a ban for you: your game checks the stamp itself.
func _direct(msg: Dictionary) -> void:
	var k = msg.get("k", {})
	if typeof(k) != TYPE_DICTIONARY:
		return
	match str(msg.get("t", "")):
		"role":
			main.roles.receive_role(k)
		"ban":
			main.roles.receive_ban(k)
		"hit":
			if main.vents:
				main.vents.receive_hit(k)


func ping_ms() -> int:
	if mode != JOINED or enet == null:
		return -1
	var pp := enet.get_peer(1)
	return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if pp else -1


func _now() -> float:
	return clock


## Names that show to everyone: no bad words.
static func clean_name(n: String) -> String:
	var s := n.to_lower()
	for pair in [["0", "o"], ["1", "i"], ["3", "e"], ["4", "a"], ["5", "s"], ["7", "t"], ["@", "a"], ["$", "s"], ["!", "i"]]:
		s = s.replace(pair[0], pair[1])
	var letters := ""
	for ch in s:
		if ch >= "a" and ch <= "z":
			letters += ch
	for w in BAD:
		var word: String = w
		var plain := ""
		for i in range(word.length()):
			plain += char((word.unicode_at(i) - 97 + 13) % 26 + 97)
		if letters.contains(plain):
			return "SHRMONK"
	return n if n.strip_edges() != "" else "SHRMONK"
