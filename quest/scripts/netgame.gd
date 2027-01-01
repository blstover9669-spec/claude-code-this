class_name NetGame
extends RefCounted
## Online rounds and the shared world (multiplayer, part 2).
##
## The host's headset runs every round exactly like when playing alone: its
## bots, its dice rolls, its clock. It tells the room what happened (someone
## got tagged, an orb was grabbed, someone melted...) and everyone else's game
## replays that, plus a full picture of the round a few times a second to fix
## anything that drifted. Their bots copy the host's bots.
##
## Everyone else's game tells the host what their own fuzz did, as their own
## headset saw it: "favor the tagger", so if a tag looked real on the tagger's
## screen it counts (the host only checks it's plausible).
##
## The pickaxe, the glowshrooms, the hole in the rock and the ropes are shared
## the same way: whoever holds something is in charge of it, and the host
## settles who got there first.

const SNAP_EVERY := 0.2
const SNAP_KEEPALIVE := 1.0
const BOTS_EVERY := 1.0 / 15.0
const BOT_BYTES := 22
## results rows that go to the room (the scoreboard shows ten)
const MOST_RESULTS := 12

var main
var net: Net
var game: Game
var player: VRPlayer
var bots: Array = []
var clock := 0.0
var sent_version := -1
var snap_at := 0.0
var keep_at := 0.0
var bots_at := 0.0
## hosting: who holds the pickaxe (a slot, -1 nobody) and each glowshroom
var pick_owner := -1
var shroom_owner := {}
var ents_sig := ""
## for the self-test: what went out and came in
var stats := {"snaps": 0, "events": 0, "reports": 0, "bot_packets": 0, "world": 0}
## (build 116) the added bots (GPU off): a third of them each time
var third := 0
var ev_log: Array = []


func _log(s: String) -> void:
	ev_log.append("%.2f %s" % [clock, s])
	if ev_log.size() > 80:
		ev_log.pop_front()


func setup(p_main) -> void:
	main = p_main
	net = main.net
	game = main.game
	player = main.player
	bots = main.bots
	game.on_net = _on_game_event
	game.on_report = _on_report
	game.key_of = key_of
	main.mining.net_hook = _mining_hook
	main.glowshrooms.net_hook = _shroom_hook


# ================================================================ naming

## A fuzz's name for the room: "p<slot>" for a player, "b<index>" for a bot.
func key_of(e) -> String:
	if e == player:
		return "p%d" % maxi(net.my_slot, 0)
	if e is CrowdBot:
		return "b%d" % (Bot.PROFILES.size() + e.slot)
	if e is Bot:
		return "b%d" % bots.find(e)
	if e is RemoteAvatar:
		return "p%d" % e.slot
	return ""


func ent(k: String):
	if k.length() < 2:
		return null
	var n := int(k.substr(1))
	if k[0] == "b":
		return bots[n] if n >= 0 and n < bots.size() else null
	if k[0] == "p":
		if n == net.my_slot:
			return player
		var a = net.avatars.get(n)
		return a if a != null and is_instance_valid(a) else null
	return null


func _avatar(s: int) -> RemoteAvatar:
	var a = net.avatars.get(s)
	return a if a != null and is_instance_valid(a) else null


func is_host() -> bool:
	return net.mode == Net.HOSTING


func is_client() -> bool:
	return net.mode == Net.JOINED


# ================================================================ on / off

## in someone else's server (not hosting)
var joined := false

## Into a room (hosting or joined) or back to playing alone.
func set_online(on: bool) -> void:
	game.remotes = []
	pick_owner = -1
	shroom_owner.clear()
	sent_version = -1
	ents_sig = ""
	var g: Glowshrooms = main.glowshrooms
	var mi: Mining = main.mining
	# (build 116) the added bots stay where they were added
	if main.crowd:
		main.crowd.room_changed(on and is_client())
	if on and is_client():
		# the host runs the rounds now: ours stop, our bots copy theirs (and
		# your own count is 0 now, and still 0 after you leave)
		joined = true
		game.bot_count_idx = 0
		game.remote = true
		game.stop_round(true)
		game.ents = []
		for b in bots:
			b.puppet = true
			b.net_snaps.clear()
			b.set_active(false)
		g.regrow_here = false
		return
	game.remote = false
	for b in bots:
		if b.puppet:
			b.unpuppet()
	if on:
		# hosting: no bots to start with (BOTS on the console adds some)
		game.bot_count_idx = 0
	elif joined:
		# back from someone else's server: still no bots
		game.bot_count_idx = 0
	joined = false
	if not on:
		# whatever other people held stays here, on the ground
		g.regrow_here = true
		g.others_hold.clear()
		for s in g.shrooms:
			if not s["alive"] and s["regrow"] == INF:
				s["regrow"] = clock + randf_range(3.0, 8.0)
		if mi.other_holder != null:
			mi.net_dropped(mi.pick.global_transform, Vector3.ZERO)
		main.ropes.others = []
		main.ropes.other_bodies = PackedVector3Array()
		player.away = false
		game.humans = 1
	game.apply_bot_count()
	game.stop_round(true)


# ================================================================ every frame

func update(_dt: float, now: float) -> void:
	clock = now
	if not net.in_room():
		return
	player.away = net.afk or main.wardrobe.active or (main.vents != null and (main.vents.hidden() or main.vents.ghost))
	# everyone else's fuzz, for rounds
	var rs := []
	for s in net.avatars:
		var a: RemoteAvatar = _avatar(s)
		if a != null and a.dissolving < 0.0:
			a.slot = s
			rs.append(a)
	game.remotes = rs
	if is_host():
		game.humans = net.players.size()
		_host_update(now)
	_ropes()


func _host_update(now: float) -> void:
	# free play: whoever's in the room is on the board
	if game.state == "free":
		var sig := ""
		for r in game.remotes:
			if r.ready_to_play():
				sig += "%d," % r.slot
		if sig != ents_sig:
			ents_sig = sig
			game._rebuild_ents()
			game._changed()
	if net.players.size() < 2 and net.watchers.is_empty():
		return
	if (game.version != sent_version and now >= snap_at) or now >= keep_at:
		sent_version = game.version
		snap_at = now + SNAP_EVERY
		keep_at = now + SNAP_KEEPALIVE
		net.send_event_all(snapshot())
		stats["snaps"] += 1
	if now >= bots_at:
		bots_at = now + BOTS_EVERY
		if main.crowd:
			main.crowd.send_moves(now)
		var pkt := bot_packet(now)
		if pkt.size() > 2:
			net.send_all(pkt, false)
			stats["bot_packets"] += 1


## Ropes: everyone hanging on one pins it at their hand, and their heads and
## bodies push the rest aside, the same as yours.
func _ropes() -> void:
	var others := []
	var bodies := PackedVector3Array()
	for r in game.remotes:
		if not r.visible or r.away:
			continue
		bodies.append(r.sph_pos[0])
		bodies.append(r.sph_pos[1])
		var ri: Array = r.rope
		if int(ri[0]) >= 0:
			var hn: Node3D = r.hands[clampi(int(ri[1]), 0, 1)]
			others.append([int(ri[0]), float(ri[2]), hn.global_position])
	main.ropes.others = others
	main.ropes.other_bodies = bodies


# ================================================================ the round

## Hosting: the whole round as it stands, for everyone else's board.
func snapshot() -> Dictionary:
	var es := []
	for e in game.ents:
		# (build 116: the added bots get one letter each, or this would be long;
		# the few who show on the scoreboard get a whole row too)
		if e is CrowdBot and es.size() >= 10:
			break
		var f := (1 if e.it else 0) | (2 if e.infected else 0) | (4 if e.alive else 0) | (8 if e.ghost else 0)
		es.append([key_of(e), f, e.score, snappedf(e.it_time, 0.1), e.tags, snappedf(e.health, 0.1), e.out_how,
			snappedf(e.out_time, 0.1), snappedf(e.infected_at, 0.1)])
	var orbs := []
	if game.has_orbs():
		for i in range(Game.ORB_COUNT):
			if game.orb_active[i] == 1:
				var p: Vector3 = game.orb_pos[i]
				orbs.append([i, snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)])
	var res := []
	for r in game.results.slice(0, MOST_RESULTS):
		res.append({"name": r["name"], "color": (r["color"] as Color).to_html(false), "stat": r["stat"], "key": r.get("key", "")})
	var out := {"t": "gs", "m": game.mode_idx, "d": game.difficulty, "bn": game.bot_count_idx, "s": game.state,
		"tm": snappedf(game.timer, 0.01), "el": snappedf(game.elapsed, 0.01), "rt": snappedf(game.result_timer, 0.01),
		"ls": game.lava_start, "e": es, "o": orbs, "r": res, "f": Array(game.feed)}
	if main.crowd and (main.crowd.want > 0 or main.crowd.gpu):
		out["xb"] = [main.crowd.want, 1 if main.crowd.gpu else 0, main.crowd.short()]
		if main.crowd.list.size() > Crowd.OLD_MOST:
			out["xc"] = [main.crowd.looks.size(), main.crowd.long()]
	return out


static func _look(e, horror := false) -> String:
	if not e.alive and not e.is_bot:
		return "ghost"
	if e.it:
		return "it"
	if e.infected:
		return "monster" if horror else "infected"
	return ""


## In someone else's room: copy the host's round onto our board.
func apply_snapshot(s: Dictionary) -> void:
	var g := game
	var mi := int(s.get("m", g.mode_idx))
	if mi != g.mode_idx:
		g.mode_idx = mi
		if str(s.get("s", "")) == "free":
			g.toast(g.mode()["name"], Color("#ffd166"))
	var d := int(s.get("d", g.difficulty))
	if d != g.difficulty:
		g.difficulty = d
		main.level.set_hard(d == Game.HARD)
	g.bot_count_idx = int(s.get("bn", g.bot_count_idx))
	# (build 116) the bots the developer added
	var xb = s.get("xb", [0, 0, ""])
	if main.crowd and typeof(xb) == TYPE_ARRAY and xb.size() >= 3:
		main.crowd.follow(int(xb[0]), int(xb[1]) == 1)
	for i in range(mini(bots.size(), Bot.PROFILES.size())):
		var on := i < g.bot_count()
		if bots[i].active != on:
			bots[i].set_active(on)
	g.state = str(s.get("s", g.state))
	g.timer = float(s.get("tm", g.timer))
	g.elapsed = float(s.get("el", g.elapsed))
	g.result_timer = float(s.get("rt", g.result_timer))
	g.lava_start = float(s.get("ls", g.lava_start))
	var list := []
	for row in s.get("e", []):
		if typeof(row) != TYPE_ARRAY or row.size() < 9:
			continue
		var e = ent(str(row[0]))
		if e == null:
			continue
		list.append(e)
		var before := _look(e, g.mode()["id"] == "horror")
		var f := int(row[1])
		e.it = (f & 1) != 0
		e.infected = (f & 2) != 0
		var alive := (f & 4) != 0
		if e is Bot and e.alive != alive:
			e.set_alive(alive)
		e.alive = alive
		e.ghost = (f & 8) != 0
		e.score = int(row[2])
		e.it_time = float(row[3])
		e.tags = int(row[4])
		e.health = float(row[5])
		e.out_how = str(row[6])
		e.out_time = float(row[7])
		e.infected_at = float(row[8])
		var after := _look(e, g.mode()["id"] == "horror")
		if after != before:
			e.set_status_look(after)
		if g.mode()["id"] == "sword" and (g.state == "play" or g.state == "countdown"):
			g._show_hp(e)
	if main.crowd and typeof(xb) == TYPE_ARRAY and xb.size() >= 3:
		var xc = s.get("xc")
		var dark: bool = g.mode()["id"] == "horror"
		if typeof(xc) == TYPE_ARRAY and xc.size() == 2:
			main.crowd.take_long(str(xc[1]), int(xc[0]), dark)
		else:
			main.crowd.take_short(str(xb[2]), dark)
		# (the first few came with a whole row)
		var had := 0
		for e in list:
			if e is CrowdBot:
				had += 1
		list.append_array(main.crowd.list.slice(had))
	g.ents = list
	if g.has_orbs() and g.state == "play":
		var on := PackedByteArray()
		on.resize(Game.ORB_COUNT)
		for o in s.get("o", []):
			var i := int(o[0])
			if i >= 0 and i < Game.ORB_COUNT:
				on[i] = 1
				g.orb_pos[i] = Vector3(float(o[1]), float(o[2]), float(o[3]))
		g.orb_active = on
	if g.state == "results":
		g.results = _rows(s.get("r", []))
	g.feed.assign(s.get("f", []))
	g._apply_speed()
	g._changed()


## Results rows from the host, with "me" marking your own row.
func _rows(list: Array) -> Array:
	var mine := key_of(player)
	var out := []
	for r in list:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		out.append({"name": str(r.get("name", "?")), "color": Color(str(r.get("color", "ffffff"))),
			"stat": str(r.get("stat", "")), "key": str(r.get("key", "")), "me": str(r.get("key", "")) == mine})
	return out


## Hosting: something happened in the round; everyone else replays it.
func _on_game_event(ev: Dictionary) -> void:
	if not is_host() or (net.players.size() < 2 and net.watchers.is_empty()):
		return
	var out := ev.duplicate()
	out["t"] = "ge"
	net.send_event_all(out)
	stats["events"] += 1
	_log("tx " + JSON.stringify(ev))


## In someone else's room: replay what the host's round just did.
func replay(ev: Dictionary) -> void:
	var g := game
	var t := clock
	stats["events"] += 1
	_log("rx %s me_it=%s alive=%s" % [JSON.stringify(ev), player.it, player.alive])
	g.replay = true
	match str(ev.get("e", "")):
		"count":
			var list := []
			for k in ev.get("ents", []):
				var e = ent(str(k))
				if e != null:
					list.append(e)
			if bool(ev.get("xb", false)) and main.crowd:
				list.append_array(main.crowd.list)
			g.ents = list
			g.start_countdown()
		"begin":
			main.sfx.beep(true)
			g._apply_begin(t, ent(str(ev.get("it", ""))), ent(str(ev.get("inf", ""))))
		"stop":
			g.stop_round(bool(ev.get("silent", true)))
		"tag", "spore":
			var a = ent(str(ev.get("a", "")))
			var b = ent(str(ev.get("b", "")))
			if a != null and b != null:
				if str(ev["e"]) == "tag":
					g._pass_tag(a, b, t)
				else:
					g._infect(a, b, t)
		"itsp":
			var it_e = ent(str(ev.get("it", "")))
			var sp_e = ent(str(ev.get("sp", "")))
			if it_e != null and sp_e != null:
				g._it_meets_spores(it_e, sp_e, t, int(ev.get("first", 0)))
		"itnow":
			var e = ent(str(ev.get("k", "")))
			if e != null:
				g.make_it(e)
		"orbp":
			var i := int(ev.get("i", -1))
			var p: Array = ev.get("p", [])
			if i >= 0 and i < Game.ORB_COUNT and p.size() == 3:
				g.put_orb(i, int(ev.get("n", 0)), Vector3(float(p[0]), float(p[1]), float(p[2])))
		"orb":
			var i := int(ev.get("i", -1))
			var e = ent(str(ev.get("k", "")))
			if e != null and i >= 0 and i < Game.ORB_COUNT:
				g._collect(i, e, t)
		"out":
			var e = ent(str(ev.get("k", "")))
			if e != null and e.alive:
				var how := str(ev.get("how", "fell"))
				if how == "melted" or how == "frozen":
					g._melt(e)
				else:
					if how == "poofed":
						for col in [Color("#ff8cc6"), Color("#7bdff2"), Color("#ffd166")]:
							main.fx.burst(e.body_pos, col, 14, 4.0, 0.8)
					g._knock_out(e, how)
		"hit":
			var a = ent(str(ev.get("a", "")))
			var b = ent(str(ev.get("b", "")))
			if a != null and b != null:
				g._sword_hit(a, b, bool(ev.get("crit", false)), t)
		"end":
			g._apply_end(str(ev.get("why", "")), _rows(ev.get("res", [])))
	g.replay = false


## In someone else's room: what your own fuzz just did, for the host.
func _on_report(r: Dictionary) -> void:
	if not is_client():
		return
	var out := r.duplicate()
	out["t"] = "rp"
	net.send_event_host(out)
	stats["reports"] += 1
	_log("report " + JSON.stringify(r))


# ================================================================ bots

## Hosting: where every bot is (15 times a second, may get lost on the way).
func bot_packet(now: float) -> PackedByteArray:
	var list := []
	third = (third + 1) % 3
	for i in range(mini(bots.size(), Bot.PROFILES.size() + Crowd.THINKERS)):
		var b: Bot = bots[i]
		if b is CrowdBot and (b.gpu or i % 3 != third):
			continue # (build 116: GPU ones go with send_moves, and so do all after these)
		if b.active and b.alive:
			list.append(i)
	var pkt := PackedByteArray()
	pkt.resize(2 + list.size() * BOT_BYTES)
	pkt[0] = 4
	pkt[1] = list.size()
	var o := 2
	for i in list:
		var b: Bot = bots[i]
		pkt[o] = i
		pkt.encode_float(o + 1, b.pos.x)
		pkt.encode_float(o + 5, b.pos.y)
		pkt.encode_float(o + 9, b.pos.z)
		pkt.encode_s16(o + 13, int(round(wrapf(b.facing, -PI, PI) * 10000.0)))
		pkt.encode_s16(o + 15, clampi(int(round(b.vel.x * 100.0)), -32767, 32767))
		pkt.encode_s16(o + 17, clampi(int(round(b.vel.y * 100.0)), -32767, 32767))
		pkt.encode_s16(o + 19, clampi(int(round(b.vel.z * 100.0)), -32767, 32767))
		pkt[o + 21] = b.net_flags_now(now)
		o += BOT_BYTES
	return pkt


func on_bots(pkt: PackedByteArray, now: float) -> void:
	if pkt.size() < 2:
		return
	stats["bot_packets"] += 1
	var n := pkt[1]
	var o := 2
	for k in range(n):
		if o + BOT_BYTES > pkt.size():
			break
		var i := pkt[o]
		if i < bots.size():
			var p := Vector3(pkt.decode_float(o + 1), pkt.decode_float(o + 5), pkt.decode_float(o + 9))
			var f := pkt.decode_s16(o + 13) / 10000.0
			var v := Vector3(pkt.decode_s16(o + 15), pkt.decode_s16(o + 17), pkt.decode_s16(o + 19)) / 100.0
			(bots[i] as Bot).puppet_push(now, p, f, v, pkt[o + 21])
		o += BOT_BYTES


# ================================================================ the world

## Something you did with the pickaxe (from Mining).
func _mining_hook(what: String, a = null, b = null) -> void:
	if not net.in_room():
		return
	match what:
		"grab":
			_world_ask({"w": "pkg", "side": int(a)})
		"drop":
			_world_ask({"w": "pkd", "t": Mining._xf_arr(a), "v": Mining._v_arr(b)})
		"rest":
			_world_ask({"w": "pkr", "t": Mining._xf_arr(a)})
		"hit":
			_world_ask({"w": "mh", "p": Mining._v_arr(a), "n": Mining._v_arr(b)})


## Something you did with a glowshroom (from Glowshrooms).
func _shroom_hook(what: String, k = 0, side = 0) -> void:
	if not net.in_room():
		return
	match what:
		"grab":
			_world_ask({"w": "shg", "k": int(k), "side": int(side)})
		"eat":
			_world_ask({"w": "she", "k": int(k)})
		"plant":
			if is_host():
				var p: Vector3 = main.glowshrooms.shrooms[int(k)]["pos"]
				_world_tell({"w": "shp", "k": int(k), "p": Mining._v_arr(p)}, 0)


## Hosting: settle it here. Joined: ask the host.
func _world_ask(m: Dictionary) -> void:
	if is_host():
		host_world(0, m)
	else:
		m["t"] = "wd"
		net.send_event_host(m)
	stats["world"] += 1


## Hosting: tell everyone but `skip` (who already did it on their own screen).
func _world_tell(m: Dictionary, skip: int) -> void:
	var out := m.duplicate()
	out["t"] = "wv"
	for s in net.players:
		if s != 0 and s != skip:
			net.send_event_to(s, out)
	for w in net.watchers:
		net.send_event_peer(int(w), out)


## Hosting: someone (slot s; 0 is you) did something with a shared thing.
## First come, first served; a grab that came too late is told no.
func host_world(s: int, m: Dictionary) -> void:
	var mi: Mining = main.mining
	var g: Glowshrooms = main.glowshrooms
	match str(m.get("w", "")):
		"pkg":
			if pick_owner >= 0 and pick_owner != s:
				_world_no(s, {"w": "pkno"})
				return
			pick_owner = s
			_world_tell({"w": "pkg", "s": s, "side": int(m.get("side", 1))}, s)
			if s != 0:
				mi.net_grabbed(_avatar(s), int(m.get("side", 1)))
		"pkd":
			if pick_owner != s:
				return
			pick_owner = -1
			_world_tell({"w": "pkd", "t": m.get("t", []), "v": m.get("v", [])}, s)
			if s != 0:
				mi.net_dropped(Mining._arr_xf(m.get("t", [])), Mining._arr_v(m.get("v", [])))
		"pkr":
			if pick_owner >= 0:
				return # someone picked it up again before it landed
			_world_tell({"w": "pkr", "t": m.get("t", [])}, s)
			if s != 0:
				mi.net_rest(Mining._arr_xf(m.get("t", [])))
		"mh":
			if pick_owner != s:
				return
			_world_tell({"w": "mh", "p": m.get("p", []), "n": m.get("n", [])}, s)
			if s != 0:
				mi.net_hit(Mining._arr_v(m.get("p", [])), Mining._arr_v(m.get("n", [])))
		"shg":
			var k := int(m.get("k", -1))
			if k < 0 or k >= g.shrooms.size():
				return
			if (shroom_owner.has(k) and shroom_owner[k] != s) or not g.shrooms[k]["alive"]:
				_world_no(s, {"w": "shno", "k": k})
				return
			shroom_owner[k] = s
			_world_tell({"w": "shg", "k": k, "s": s, "side": int(m.get("side", 0))}, s)
			if s != 0:
				g.net_grab(k, _avatar(s), int(m.get("side", 0)))
		"she":
			var k := int(m.get("k", -1))
			if shroom_owner.get(k, -1) != s:
				return
			shroom_owner.erase(k)
			_world_tell({"w": "she", "k": k}, s)
			if s != 0:
				g.net_eat(k)
		"shp":
			_world_tell(m, s)


func _world_no(s: int, m: Dictionary) -> void:
	if s == 0:
		# your own grab lost the race (can't really happen: you'd see theirs)
		if m["w"] == "pkno":
			main.mining.held = -1
		else:
			main.glowshrooms.net_reject(int(m.get("k", -1)))
		return
	var out := m.duplicate()
	out["t"] = "wv"
	net.send_event_to(s, out)


## In someone else's room: the host says something happened to a shared thing.
func client_world(m: Dictionary) -> void:
	var mi: Mining = main.mining
	var g: Glowshrooms = main.glowshrooms
	stats["world"] += 1
	match str(m.get("w", "")):
		"pkg":
			var a := _avatar(int(m.get("s", -1)))
			if a != null:
				mi.net_grabbed(a, int(m.get("side", 1)))
		"pkd":
			mi.net_dropped(Mining._arr_xf(m.get("t", [])), Mining._arr_v(m.get("v", [])))
		"pkr":
			mi.net_rest(Mining._arr_xf(m.get("t", [])))
		"pkno":
			mi.held = -1
		"mh":
			mi.net_hit(Mining._arr_v(m.get("p", [])), Mining._arr_v(m.get("n", [])))
		"shg":
			var a := _avatar(int(m.get("s", -1)))
			if a != null:
				g.net_grab(int(m.get("k", -1)), a, int(m.get("side", 0)))
		"shno":
			g.net_reject(int(m.get("k", -1)))
		"she":
			g.net_eat(int(m.get("k", -1)))
		"shp":
			g.net_plant(int(m.get("k", -1)), Mining._arr_v(m.get("p", [])))
		"world":
			g.net_apply(m.get("shrooms", []))
			mi.net_apply(m.get("mine", {}))
			var po := int(m.get("pick", -1))
			if po >= 0 and po != net.my_slot and _avatar(po) != null:
				mi.net_grabbed(_avatar(po), int(m.get("pick_side", 1)))
			var holds: Dictionary = m.get("holds", {})
			for ks in holds:
				var hs: Array = holds[ks]
				var a := _avatar(int(hs[0]))
				if a != null:
					g.net_grab(int(ks), a, int(hs[1]))


## Hosting: someone new is in: the world as it stands, then the round.
func on_player_joined(s: int) -> void:
	_welcome(func(ev: Dictionary) -> void: net.send_event_to(s, ev))


## (V2.7.0) Hosting: the owner is watching unseen: the same world and round.
func on_watcher(peer: int) -> void:
	_welcome(func(ev: Dictionary) -> void: net.send_event_peer(peer, ev))


func _welcome(send: Callable) -> void:
	var mi: Mining = main.mining
	var holds := {}
	for k in shroom_owner:
		var side := 0
		if shroom_owner[k] == 0:
			side = maxi(main.glowshrooms.held.find(k), 0)
		elif _avatar(shroom_owner[k]) != null:
			side = int(main.glowshrooms.others_hold.get(k, [null, 0])[1])
		holds[str(k)] = [shroom_owner[k], side]
	var pick_side := mi.held if pick_owner == 0 else mi.other_side
	send.call({"t": "wv", "w": "world", "shrooms": main.glowshrooms.net_state(), "mine": mi.net_state(),
		"pick": pick_owner, "pick_side": pick_side, "holds": holds})
	send.call(snapshot())
	sent_version = -1


## Hosting: someone left. Whatever they held drops where they were, and if
## they were IT someone else is.
func on_player_left(s: int) -> void:
	var a := _avatar(s)
	if pick_owner == s:
		pick_owner = -1
		var xf: Transform3D = a.hands[main.mining.other_side].global_transform.orthonormalized() if a != null else main.mining.pick.global_transform
		main.mining.net_dropped(xf, Vector3.ZERO)
		_world_tell({"w": "pkd", "t": Mining._xf_arr(xf), "v": [0, 0, 0]}, s)
	for k in shroom_owner.keys():
		if shroom_owner[k] == s:
			shroom_owner.erase(k)
			var p: Vector3 = main.glowshrooms.shrooms[k]["pos"]
			main.glowshrooms.net_plant(k, p)
			_world_tell({"w": "shp", "k": k, "p": Mining._v_arr(p)}, s)
	if a != null:
		game.drop_ent(a)
		game.remotes.erase(a)


# ================================================================ messages in

## Hosting: a message from someone in the room.
func host_event(s: int, ev: Dictionary) -> void:
	match str(ev.get("t", "")):
		"rp":
			var a := _avatar(s)
			if a != null:
				stats["reports"] += 1
				game.remote_report(a, ev, clock)
		"wd":
			host_world(s, ev)


## Joined: a message from the host.
func client_event(ev: Dictionary) -> void:
	match str(ev.get("t", "")):
		"gs":
			stats["snaps"] += 1
			apply_snapshot(ev)
		"ge":
			replay(ev)
		"wv":
			client_world(ev)
