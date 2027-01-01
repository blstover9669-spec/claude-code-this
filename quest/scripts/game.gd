class_name Game
extends Node3D
## Round flow, the four game modes and the bots' decision making
## (port of the web build's game.js).

const MODES := [
	{"id": "tag", "name": "TAG", "time": 120.0, "desc": "One fuzzling is IT. Touch someone to pass it on. Least time as IT wins!"},
	{"id": "infection", "name": "SPORE TAG", "time": 150.0, "desc": "Spores spread on touch. Stay clean until the timer runs out!"},
	{"id": "orbs", "name": "ORB RUSH", "time": 90.0, "desc": "Grab the glowing orbs scattered over the islands. Most orbs wins!"},
	{"id": "lava", "name": "LAVA RISE", "time": 150.0, "desc": "The lava is rising! Climb high and be the last one standing."},
	{"id": "combined", "name": "COMBINED", "time": 150.0, "desc": "Everything at once! Rising lava, orbs, spores, and someone is IT. Survive with the most orbs!"},
	{"id": "sword", "name": "SWORD FIGHT", "time": 120.0, "desc": "Everyone gets 150 health and a sword. Swing hard for a crit! Last one standing wins!"},
	{"id": "horror", "name": "HORROR", "time": 150.0, "desc": "Pitch dark! The blind monster sees fuzzes and taps. Tagged? You're a monster!"},
]
## SWORD FIGHT
const MAX_HEALTH := 150.0
const SWORD_HIT := 15.0
const SWORD_CRIT := 21.0
## how fast your sword tip must move to hit, and to crit (m/s)
const SWING_SPEED := 1.6
const CRIT_SPEED := 4.5
const HIT_GRACE := 0.5
const BOT_REACH := 1.3
const COMBINED_LAVA_RATE := 0.65
## in COMBINED, bots drop everything and head for safety when the lava will
## reach them within this many seconds (sooner on easy, later on hard)
const LAVA_ALERT := 20.0
## height of the meadow floor (once the lava covers it, the islands are cut apart)
const FLOOR_Y := Nav.FLOOR_Y
## bots rethink where to sit out the lava once it's this many seconds from
## reaching their spot (early enough that the way up is still open)
const REFUGE_LOOKAHEAD := 25.0
## how much more a spot that stays dry to the end of the round is worth (s)
const END_SAFE_BONUS := 60.0
const SPORE_ORB_COST := 3
const DIFFICULTY := [{"name": "EASY", "skill": 0.78}, {"name": "NORMAL", "skill": 1.0}, {"name": "HARD", "skill": 1.22}]
## HARD: every round lasts longer, the lava rises faster, and the sky stairs appear
const HARD := 2
const HARD_EXTRA_TIME := 35.0
const HARD_LAVA := 1.3
## (0: no bots; joining or hosting a server starts you at 0)
const BOT_COUNTS := [0, 3, 5, 7, 9]
const ORB_COUNT := 16

var player: VRPlayer
var bots: Array = []
## (build 116) the developer's added bots; they come last in `bots` and `ents`
var crowd: Crowd
var nav: Nav
var level: Level
var sfx: Sfx
var fx: FX

var mode_idx := 0
var state := "free"
## in an online room
var online := false
## online, in someone else's room: the host's headset runs every round and
## this game just mirrors it (no dice rolls of its own), telling the host what
## your own player did (tags, orbs, falls, sword hits)
var remote := false
## replaying something the host decided (no decisions of our own follow from it)
var replay := false
## online (set by NetGame): tell the room what happened / what you did, and
## name a fuzz for the room ("p0" a player's slot, "b3" a bot)
var on_net: Callable
var on_report: Callable
var key_of: Callable
## online: everyone else in the room (their fuzz, RemoteAvatar), part of rounds
var remotes: Array = []
## online: real players in the room (you included)
var humans := 1
## online rounds need this many real players (bots don't count)
const MIN_PLAYERS := {"tag": 2, "infection": 4, "orbs": 2, "lava": 2, "combined": 7, "sword": 2, "horror": 2}
## a remote proxy melts on the host only this far under the lava (its own
## headset says so first; this is the backstop if it never does)
const REMOTE_MELT_SLACK := 0.8
var touch_cool := {}
var orb_cool := PackedFloat32Array()
var out_sent := false
var timer := 0.0
var elapsed := 0.0
var result_timer := 0.0
var free_timer := 0.0
var human_active := false
var bot_count_idx := 3
var difficulty := 1
var ents: Array = []
var results: Array = []
var feed: Array[String] = []
var lava_y := -40.0
var lava_start := -3.5
var last_beep := 4
var version := 0
var now := 0.0
var on_toast: Callable
var on_change: Callable
## Shroom rewards for the player: on_shrooms(amount, why) (0 just saves progress)
var on_shrooms: Callable

## where the player's sword tip was last frame (for swing speed)
var tip_prev := Vector3.ZERO
var orb_pos: Array[Vector3] = []
var orb_node := PackedInt32Array()
var orb_active := PackedByteArray()
var orb_respawn := PackedFloat32Array()
var orb_phase := PackedFloat32Array()
var orb_core: MultiMeshInstance3D
var orb_halo: MultiMeshInstance3D


func setup(p_player: VRPlayer, p_bots: Array, p_nav: Nav, p_level: Level, p_sfx: Sfx, p_fx: FX) -> void:
	player = p_player
	bots = p_bots
	nav = p_nav
	level = p_level
	sfx = p_sfx
	fx = p_fx
	_build_orbs()
	apply_bot_count()
	for b in bots:
		b.on_fell = on_fell


## Where a mode is in MODES (by its id).
static func mode_index(id: String) -> int:
	for i in range(MODES.size()):
		if MODES[i]["id"] == id:
			return i
	return 0


## (V2.5) Touching spreads it: SPORE TAG's spores, HORROR's monsters.
func spreads() -> bool:
	var m: String = mode()["id"]
	return m == "infection" or m == "horror"


## How someone who has it looks: green spores, or (HORROR) the monster.
func spore_look() -> String:
	return "monster" if mode()["id"] == "horror" else "infected"


func mode() -> Dictionary:
	return MODES[mode_idx]


func bot_count() -> int:
	return BOT_COUNTS[bot_count_idx]


func _changed() -> void:
	version += 1
	if on_change.is_valid():
		on_change.call()


func toast(text: String, color := Color("#fff7ec"), big := false) -> void:
	if on_toast.is_valid():
		on_toast.call(text, color, big)


func _award(n: int, why: String) -> void:
	if on_shrooms.is_valid():
		on_shrooms.call(n, why)


func log_event(text: String) -> void:
	feed.push_front(text)
	if feed.size() > 4:
		feed.resize(4)
	_changed()


## Online, hosting: tell the room what just happened (they replay it).
func _net(ev: Dictionary) -> void:
	if online and not remote and on_net.is_valid():
		on_net.call(ev)


## Online, in someone else's room: tell the host what your own player did.
func _report(r: Dictionary) -> void:
	if remote and on_report.is_valid():
		on_report.call(r)


## A fuzz's name for the room ("" for nobody).
func _k(e) -> String:
	if e == null or not key_of.is_valid():
		return ""
	return str(key_of.call(e))


## Online: how many more real players this mode needs (0 = enough).
func missing_players() -> int:
	if not online:
		return 0
	return maxi(0, int(MIN_PLAYERS.get(mode()["id"], 2)) - humans)


## Someone who's away (ghost on the chair, AFK or in the wardrobe) can't be
## tagged, spored, hit or be IT.
static func _away(e) -> bool:
	# (in the vents: not in the world, so out of rounds too)
	return e.away or e.get("in_vents") == true or e.get("ghosted") == true


# ------------------------------------------------------------ setup
func apply_bot_count() -> void:
	for i in range(bots.size()):
		var b: Bot = bots[i]
		# (build 116: the ones the developer added are always there)
		if b is CrowdBot:
			break
		var on := i < bot_count()
		if on and not b.active:
			b.place_at(nav.random_good())
		b.set_active(on)
	_rebuild_ents()


## Who's playing: you, the active bots and (online) everyone else in the room.
## For a round, anyone away right now sits it out.
func _rebuild_ents(for_round := false) -> void:
	if remote:
		return # the host says who's playing
	ents = []
	if human_active and not (for_round and player.away):
		ents.append(player)
	for b in bots:
		if b.active and not b is CrowdBot:
			ents.append(b)
	for r in remotes:
		if r.ready_to_play() and not (for_round and r.away):
			ents.append(r)
	# (after the real players: they keep their rows on the scoreboard)
	for b in bots:
		if b.active and b is CrowdBot:
			ents.append(b)


## (build 116) The developer added some bots: they're in, mid-round too.
func bots_came(fresh: Array) -> void:
	var sword: bool = mode()["id"] == "sword" and (state == "play" or state == "countdown")
	for b: CrowdBot in fresh:
		ents.append(b)
		if sword:
			b.arm(true)
	_changed()


## (build 117) Everyone in the round but the added bots (there can be any number
## of those, so nothing that happens every frame looks at all of them: Crowd
## counts them, and knows who's near whom).
func firsts() -> Array:
	var n := 0
	for e in ents:
		if e is CrowdBot:
			return ents.slice(0, n)
		n += 1
	return ents


## Everyone in the round who could be within r meters of a place.
func around(p: Vector3, r: float, most := 40) -> Array:
	if crowd == null or crowd.list.size() < 60:
		return ents
	var l := firsts()
	if l == ents:
		return ents
	l.append_array(crowd.near(p, r, most))
	return l


## With hundreds of added bots, what happens among them isn't told one by one:
## the room hears it with the next snapshot, all at once.
func _too_many(a, b) -> bool:
	return crowd != null and crowd.list.size() > Crowd.OLD_MOST and a is CrowdBot and b is CrowdBot


## How many are still in, and how many of those have spores.
func tally() -> Array:
	var n := crowd.alive_n if crowd else 0
	var s := crowd.spores_n if crowd else 0
	for e in firsts():
		if e.alive:
			n += 1
			if e.infected:
				s += 1
	return [n, s]


## ...or took them away again.
func bots_left() -> void:
	var was_it = null
	var kept := []
	for e in ents:
		if e is CrowdBot and not e.active:
			if e.it and e.alive:
				was_it = e
			e.it = false
			continue
		kept.append(e)
	if kept.size() == ents.size():
		return
	ents = kept
	if state == "play" and not remote:
		if was_it != null:
			_hand_it_on(was_it)
		_check_round_over()
	_changed()


func set_human(on: bool) -> void:
	human_active = on
	if remote:
		return
	_rebuild_ents()
	stop_round(true)


## Online, hosting: someone left the room. If they were IT, someone else is.
func drop_ent(e) -> void:
	if not ents.has(e):
		return
	var was_it: bool = e.it
	e.it = false
	ents.erase(e)
	if state == "play":
		if was_it:
			_hand_it_on(e)
		_check_round_over()
	_changed()


func next_mode(dir := 1) -> void:
	mode_idx = posmod(mode_idx + dir, MODES.size())
	stop_round(true)
	toast(mode()["name"], Color("#ffd166"))


func cycle_bots() -> void:
	bot_count_idx = (bot_count_idx + 1) % BOT_COUNTS.size()
	apply_bot_count()
	stop_round(true)


func cycle_difficulty() -> void:
	difficulty = (difficulty + 1) % DIFFICULTY.size()
	level.set_hard(difficulty == HARD)
	if difficulty == HARD:
		toast("HARD: longer rounds, faster lava, sky stairs!", Color("#ff7a45"))
	_changed()


func toggle_round() -> void:
	if state == "free":
		start_countdown()
	else:
		stop_round(false)


func _reset_roles() -> void:
	for e in ents:
		var was_out: bool = not e.alive
		if e.is_bot:
			# set_alive() also makes melted bots visible again; respawn them
			# somewhere sensible rather than where they melted
			e.set_alive(true)
			if was_out:
				e.place_at(nav.random_good())
		e.it = false
		e.infected = false
		e.alive = true
		e.ghost = false
		e.score = 0
		e.it_time = 0.0
		e.tags = 0
		e.stun_until = 0.0
		e.immune_until = 0.0
		e.out_time = 0.0
		e.out_how = ""
		e.infected_at = 0.0
		e.speed_mult = 1.0
		e.health = MAX_HEALTH
		e.hurt_until = 0.0
		e.set_status_look("")
	for b in bots:
		b.attack_at = 0.0
		if b.hp_label:
			b.hp_label.visible = false
		if not b.alive:
			b.set_alive(true)
	for i in range(ORB_COUNT):
		orb_active[i] = 0


## Swords out for SWORD FIGHT (from the countdown until the round ends).
func _set_swords(on: bool) -> void:
	player.sword.visible = on and ents.has(player)
	for b in bots:
		if b is CrowdBot:
			b.arm(on)
			continue
		b.sword.visible = on and b.active
		b.hp_label.visible = on and b.active
		if on:
			_show_hp(b)
	for r in remotes:
		if is_instance_valid(r):
			r.sword.visible = on and ents.has(r)
			r.hp_label.visible = on and ents.has(r)
			if on:
				_show_hp(r)


func _show_hp(e) -> void:
	if (e is Bot and not e is CrowdBot) or e is RemoteAvatar:
		var k: float = clampf(e.health / MAX_HEALTH, 0.0, 1.0)
		e.hp_label.text = "%d HP" % ceili(e.health)
		e.hp_label.modulate = Color("#ff5a5a").lerp(Color("#7bed9f"), k)


func stop_round(silent: bool) -> void:
	state = "free"
	_set_swords(false)
	free_timer = 0.0
	if not remote:
		_rebuild_ents()
	_reset_roles()
	results = []
	if not silent:
		toast("FREE PLAY", Color("#7bdff2"))
	_net({"e": "stop", "silent": silent})
	_changed()


func start_countdown() -> void:
	_rebuild_ents(true)
	_reset_roles()
	results = []
	feed.clear() # last round's news doesn't belong on this round's board
	state = "countdown"
	timer = 3.5
	last_beep = 4
	out_sent = false
	touch_cool.clear()
	print("Round starting: %s" % mode()["name"])
	_set_swords(mode()["id"] == "sword")
	if has_lava() and not remote:
		var ground := []
		for i in range(nav.n):
			if nav.ngood[i] == 1 and nav.nkind[i] == 0 and nav.nregion[i] == 0:
				ground.append(i)
		for b in bots:
			if b.active and ground.size() > 0:
				b.place_at(ground[randi() % ground.size()])
	toast(mode()["name"], Color("#ffd166"), true)
	var keys := []
	var added := false
	for e in ents:
		if e is CrowdBot:
			added = true # (build 116: all of them, in a word)
		else:
			keys.append(_k(e))
	_net({"e": "count", "ents": keys, "xb": added})
	_changed()


func round_time() -> float:
	return float(mode()["time"]) + (HARD_EXTRA_TIME if difficulty == HARD else 0.0)


func has_lava() -> bool:
	var m: String = mode()["id"]
	return m == "lava" or m == "combined"


func has_orbs() -> bool:
	var m: String = mode()["id"]
	return m == "orbs" or m == "combined"


## Go! Who starts as IT / with the spores is a dice roll (the host's, online:
## everyone else is told and replays it with _apply_begin).
func _begin_play(t: float) -> void:
	var m: String = mode()["id"]
	var it_e = null
	var inf_e = null
	var here := []
	for e in ents:
		if not _away(e):
			here.append(e)
	if here.is_empty():
		here = ents.duplicate()
	# (V2.5.2) anyone can be picked, you as much as any shrmonk
	if m == "combined" and not here.is_empty():
		inf_e = here[randi() % here.size()]
		# ...and someone else is IT
		var it_pool := []
		for e in here:
			if e != inf_e:
				it_pool.append(e)
		if not it_pool.is_empty():
			it_e = it_pool[randi() % it_pool.size()]
	elif (m == "tag" or spreads()) and not here.is_empty():
		var first = here[randi() % here.size()]
		if m == "tag":
			it_e = first
		else:
			inf_e = first
	if has_orbs():
		for i in range(ORB_COUNT):
			_place_orb(i)
	_net({"e": "begin", "it": _k(it_e), "inf": _k(inf_e)})
	_apply_begin(t, it_e, inf_e)


func _apply_begin(t: float, it_e, inf_e) -> void:
	state = "play"
	timer = round_time()
	elapsed = 0.0
	var m: String = mode()["id"]
	if m == "combined":
		if inf_e != null:
			inf_e.infected = true
			inf_e.set_status_look("infected")
			inf_e.stun_until = t + 3.0
		if it_e != null:
			it_e.it = true
			it_e.set_status_look("it")
			it_e.stun_until = t + 3.0
		lava_y = lava_start
		if inf_e == player:
			toast("YOU HAVE SPORES!", Color("#6dff7a"), true)
		elif it_e == player:
			toast("YOU'RE IT!", Color("#ff7a45"), true)
		else:
			toast("EVERYTHING AT ONCE!", Color("#ffd166"), true)
		if inf_e != null:
			log_event("%s carries the spores" % inf_e.pname)
		if it_e != null:
			log_event("%s is IT" % it_e.pname)
	elif m == "horror":
		# the dark falls; one of you is the monster
		if inf_e != null:
			inf_e.infected = true
			inf_e.set_status_look("monster")
			inf_e.stun_until = t + 3.0
			if inf_e == player:
				toast("YOU'RE THE MONSTER!", Color("#d9ffe0"), true)
			else:
				toast("%s is the MONSTER — HIDE!" % inf_e.pname, Color("#d9ffe0"), true)
			log_event("%s is the monster" % inf_e.pname)
	elif m == "tag" or m == "infection":
		var first = it_e if m == "tag" else inf_e
		if first != null:
			if m == "tag":
				first.it = true
				first.set_status_look("it")
			else:
				first.infected = true
				first.set_status_look("infected")
			first.stun_until = t + 2.0
			if first == player:
				toast("YOU'RE IT!" if m == "tag" else "YOU HAVE SPORES!", Color("#ff7a45") if m == "tag" else Color("#6dff7a"), true)
			else:
				toast(("%s is IT — RUN!" if m == "tag" else "%s has spores — RUN!") % first.pname, Color("#ffd166"), true)
			log_event(("%s starts as IT" if m == "tag" else "%s starts spored") % first.pname)
	elif m == "orbs":
		toast("GRAB THE ORBS!", Color("#ffd166"), true)
	elif m == "lava":
		lava_y = lava_start
		toast("THE LAVA IS RISING!", Color("#ff7a45"), true)
	elif m == "sword":
		tip_prev = player.sword_ends()[1]
		toast("SWORDS OUT! Last one standing wins!", Color("#ffd166"), true)
	_apply_speed()
	sfx.horn()
	_changed()


func _end_round(reason: String) -> void:
	var res := _compute_results()
	var rows := []
	for r in res.slice(0, NetGame.MOST_RESULTS):
		rows.append({"name": r["name"], "color": (r["color"] as Color).to_html(false), "stat": r["stat"], "key": r["key"]})
	_net({"e": "end", "why": reason, "res": rows})
	_apply_end(reason, res)


## The round's over: the results board, the winner's fanfare and your rewards.
func _apply_end(reason: String, res: Array) -> void:
	state = "results"
	result_timer = 9.0
	results = res
	var me_won: bool = results.size() > 0 and results[0]["me"]
	print("Round over" + (": " + reason if reason != "" else ""))
	if reason != "":
		log_event(reason)
	if me_won:
		toast("YOU WIN!", Color("#ffd166"), true)
	elif results.size() > 0:
		toast("%s WINS!" % results[0]["name"], Color("#fff7ec"), true)
	sfx.fanfare(me_won)
	_set_swords(false)
	if ents.has(player) and player.alive:
		var m: String = mode()["id"]
		if m == "lava":
			_award(6, "you survived the lava!")
		elif m == "combined":
			_award(26, "you survived COMBINED!")
		elif m == "sword" and me_won:
			_award(4, "you won the sword fight!")
	for e in ents:
		e.it = false
		e.infected = false
		e.set_status_look("")
		e.speed_mult = 1.0
	_changed()


func _compute_results() -> Array:
	var m: String = mode()["id"]
	var rows := ents.duplicate()
	if crowd and crowd.list.size() > 60:
		rows = firsts()
		rows.append_array(_best_added(m, 14))
	# in every mode, anyone still in the round ranks above anyone who dropped out
	if m == "tag":
		rows.sort_custom(func(a, b): return a.alive if a.alive != b.alive else a.it_time < b.it_time)
	elif m == "infection" or m == "horror":
		rows.sort_custom(func(a, b):
			if a.alive != b.alive:
				return a.alive
			return (b.infected_at < a.infected_at) if a.infected == b.infected else (not a.infected))
	elif m == "orbs":
		rows.sort_custom(func(a, b): return a.alive if a.alive != b.alive else a.score > b.score)
	elif m == "combined":
		rows.sort_custom(func(a, b):
			if a.alive != b.alive:
				return a.alive
			if a.score != b.score:
				return a.score > b.score
			return a.out_time > b.out_time if not a.alive else a.body_pos.y > b.body_pos.y)
	elif m == "sword":
		rows.sort_custom(func(a, b):
			if a.alive != b.alive:
				return a.alive
			return a.health > b.health if a.alive else a.out_time > b.out_time)
	else:
		# survivors: the highest one is king of the hill
		rows.sort_custom(func(a, b):
			if a.alive != b.alive:
				return a.alive
			return a.body_pos.y > b.body_pos.y if a.alive else a.out_time > b.out_time)
	var out := []
	for e in rows:
		var stat := ""
		var out_tag: String = "" if e.alive else " · " + (e.out_how if e.out_how != "" else "out")
		if m == "tag":
			stat = "%.1fs IT" % e.it_time + out_tag
		elif m == "infection":
			stat = (("spored " + fmt_time(e.infected_at)) if e.infected else "CLEAN!") + out_tag
		elif m == "horror":
			stat = (("caught " + fmt_time(e.infected_at)) if e.infected else "SURVIVED!") + out_tag
		elif m == "orbs":
			stat = "%d orbs" % e.score + out_tag
		elif m == "combined":
			stat = "%d orbs" % e.score + out_tag
		elif m == "sword":
			stat = ("%d HP" % ceili(e.health)) if e.alive else "poofed " + fmt_time(e.out_time)
		else:
			stat = "SURVIVED" if e.alive else (e.out_how if e.out_how != "" else "melted") + " " + fmt_time(e.out_time)
		out.append({"name": e.pname, "color": e.color, "stat": stat, "me": e == player, "key": _k(e)})
	return out


## (build 117) The best few of the added bots this round (sorting thousands of
## them would take a while).
func _best_added(m: String, most: int) -> Array:
	var out := []
	var marks := []
	for b: CrowdBot in crowd.list:
		var k: float = 1e6 if b.alive else b.out_time
		match m:
			"tag":
				k -= b.it_time
			"infection", "horror":
				k += b.infected_at - (3e5 if b.infected else 0.0)
			"orbs", "combined":
				k += b.score * 100.0
			"sword":
				k += b.health
			_:
				k += b.pos.y
		if out.size() < most or k > float(marks[-1]):
			var i := marks.size()
			while i > 0 and float(marks[i - 1]) < k:
				i -= 1
			marks.insert(i, k)
			out.insert(i, b)
			if out.size() > most:
				marks.pop_back()
				out.pop_back()
	return out


static func fmt_time(t: float) -> String:
	var s := maxi(0, ceili(t))
	return "%d:%02d" % [s / 60, s % 60]


func _apply_speed() -> void:
	for e in firsts(): # (an added bot knows by itself)
		e.speed_mult = 1.12 if (e.it or e.infected) else 1.0


# -------------------------------------------------------------- loop
func update(dt: float, t: float) -> void:
	now = t
	Nav.floods_left = 1
	if remote:
		_remote_update(dt, t)
		return
	var skill: float = DIFFICULTY[difficulty]["skill"]
	for b in bots:
		if b is CrowdBot:
			break # (Crowd runs the added ones)
		if not b.active:
			continue
		b.skill = skill * (1.0 if state == "play" else 0.85)
		if t >= b.think_at:
			b.think_at = t + 0.22 + randf() * 0.1
			_brain(b, t)
	match state:
		"free":
			if not human_active:
				free_timer += dt
				if free_timer > 3.0:
					start_countdown()
		"countdown":
			timer -= dt
			var sec := ceili(timer)
			if sec < last_beep and sec >= 1 and sec <= 3:
				last_beep = sec
				sfx.beep(false)
				toast(str(sec), Color("#fff7ec"), true)
			if timer <= 0.0:
				sfx.beep(true)
				_begin_play(t)
		"play":
			timer -= dt
			elapsed += dt
			_mode_update(dt, t)
			if state == "play" and timer <= 0.0:
				var m: String = mode()["id"]
				_end_round("Time! The clean ones win." if m == "infection" else ("Time! Survivors win." if m == "lava" or m == "horror" else "Time!"))
		"results":
			result_timer -= dt
			if result_timer <= 0.0:
				var need := missing_players()
				if need > 0:
					# not enough real players left in the room for another round
					stop_round(true)
					toast("NEED %d MORE PLAYER%s" % [need, "S" if need > 1 else ""], Color("#ffd166"), true)
				else:
					start_countdown()
	if state == "play":
		_away_check()
	if not (state == "play" and has_lava()) and lava_y > -40.0:
		lava_y = maxf(-40.0, lava_y - dt * 3.0)
	level.set_lava(lava_y, lava_y > -39.5)
	# routes plan around where the lava will be
	nav.lava_on = state == "play" and has_lava()
	nav.lava_start = lava_start
	nav.lava_rate = _lava_rate()
	nav.lava_elapsed = elapsed
	nav.lava_left = maxf(timer, 0.0)
	_animate_orbs(t)


## Online, hosting: whoever goes away mid-round (ghost on the chair, AFK, the
## wardrobe) can't stay IT: it passes on.
func _away_check() -> void:
	for e in firsts():
		if e.it and e.alive and _away(e):
			e.it = false
			e.set_status_look(spore_look() if e.infected else "")
			_hand_it_on(e)
			_apply_speed()


## Online, in someone else's room: the host runs the round; here the clocks
## just tick along (the host corrects them), the lava rises with them, and
## your own player is checked for what only your headset sees exactly.
func _remote_update(dt: float, t: float) -> void:
	match state:
		"countdown":
			timer -= dt
			var sec := ceili(timer)
			if sec < last_beep and sec >= 1 and sec <= 3:
				last_beep = sec
				sfx.beep(false)
				toast(str(sec), Color("#fff7ec"), true)
		"play":
			timer = maxf(0.0, timer - dt)
			elapsed += dt
			for e in firsts():
				if e.it and e.alive:
					e.it_time += dt
			if has_lava():
				lava_y = lava_height(lava_start, _lava_rate(), elapsed)
			_local_checks(dt, t)
		"results":
			result_timer = maxf(0.0, result_timer - dt)
	if not (state == "play" and has_lava()) and lava_y > -40.0:
		lava_y = maxf(-40.0, lava_y - dt * 3.0)
	level.set_lava(lava_y, lava_y > -39.5)
	_animate_orbs(t)


## In someone else's room: what your own fuzz just did, as your headset sees
## it (favor the tagger: if it looked like a tag to you, it counts), sent to
## the host. Nothing changes here until the host says so.
func _local_checks(dt: float, t: float) -> void:
	if not ents.has(player) or not player.alive or _away(player):
		return
	var m: String = mode()["id"]
	if (m == "tag" or m == "infection" or m == "combined" or m == "horror") and (player.it or player.infected) and t >= player.stun_until:
		for b in around(player.body_pos, 3.0):
			if b == player or not b.alive or _away(b) or t < b.immune_until:
				continue
			if t < float(touch_cool.get(b, 0.0)) or not _touching(player, b):
				continue
			touch_cool[b] = t + 0.3
			_report({"r": "touch", "b": _k(b)})
	if has_orbs():
		if orb_cool.size() != ORB_COUNT:
			orb_cool.resize(ORB_COUNT)
		for i in range(ORB_COUNT):
			if orb_active[i] == 1 and t >= orb_cool[i] and _near_point(player, orb_pos[i], 0.3):
				orb_cool[i] = t + 0.6
				_report({"r": "orb", "i": i})
	if has_lava() and not out_sent and player.body_pos.y - 0.05 < lava_y:
		out_sent = true
		_report({"r": "out", "how": "frozen" if level.xmas else "melted"})
	if m == "sword":
		var ends: Array = player.sword_ends()
		var tip: Vector3 = ends[1]
		var speed := tip.distance_to(tip_prev) / maxf(dt, 1e-4)
		tip_prev = tip
		if speed > SWING_SPEED:
			for b in around(player.body_pos, 3.5):
				if b == player or not b.alive or _away(b) or t < b.hurt_until or t < float(touch_cool.get(b, 0.0)):
					continue
				var c: Vector3 = Geometry3D.get_closest_point_to_segment(b.pos, ends[0], tip)
				if c.distance_to(b.pos) < _hit_r(b):
					touch_cool[b] = t + HIT_GRACE
					_report({"r": "hit", "b": _k(b), "crit": speed > CRIT_SPEED})


## How close a sword has to pass to someone's middle to hit them.
static func _hit_r(e) -> float:
	return Bot.BOT_R + 0.06 if e.is_bot else 0.36


## Hosting: what someone in the room says their fuzz did. Their view counts
## (favor the tagger), as long as it's plausible from here too.
func remote_report(a, r: Dictionary, t: float) -> void:
	if state != "play" or not ents.has(a) or not a.alive:
		return
	match str(r.get("r", "")):
		"touch":
			var b = _ent_named(str(r.get("b", "")))
			if b != null and a.body_pos.distance_to(b.body_pos) < 3.0:
				_touch_pair(a, b, t)
		"orb":
			var i := int(r.get("i", -1))
			if has_orbs() and i >= 0 and i < ORB_COUNT and orb_active[i] == 1 and a.body_pos.distance_to(orb_pos[i]) < 2.5:
				_collect(i, a, t)
		"out":
			var how := str(r.get("how", "fell"))
			if how == "melted" or how == "frozen":
				if has_lava() and a.body_pos.y < lava_y + 1.5:
					_melt(a)
			else:
				_knock_out(a, "fell")
		"hit":
			var b = _ent_named(str(r.get("b", "")))
			if mode()["id"] == "sword" and b != null and b.alive and t >= b.hurt_until and a.body_pos.distance_to(b.body_pos) < 3.0:
				_sword_hit(a, b, bool(r.get("crit", false)), t)


func _ent_named(k: String):
	# (an added bot: by its number)
	if k.begins_with("b") and int(k.substr(1)) >= Bot.PROFILES.size():
		var i := int(k.substr(1))
		return bots[i] if i < bots.size() and bots[i].active else null
	for e in firsts():
		if _k(e) == k:
			return e
	return null


## One touch between a (who's chasing) and b, by the current mode's rules.
func _touch_pair(a, b, t: float) -> void:
	if a == b or not b.alive or _away(b) or _away(a) or t < a.stun_until or t < b.immune_until:
		return
	var m: String = mode()["id"]
	if m == "tag":
		if a.it and not b.it:
			_pass_tag(a, b, t)
	elif spreads():
		if a.infected and not b.infected:
			_infect(a, b, t)
	elif m == "combined":
		if a.it and not b.it and not b.infected:
			_pass_tag(a, b, t)
		elif a.infected and not b.infected and not b.it:
			_infect(a, b, t)
		elif a.it and b.infected:
			_it_meets_spores(a, b, t, 0)
		elif a.infected and b.it:
			_it_meets_spores(b, a, t, 1)


func _mode_update(dt: float, t: float) -> void:
	var m: String = mode()["id"]
	# (build 117: the added bots look after themselves: Crowd)
	var few := firsts()
	if m == "tag":
		for a in few:
			if not a.it or not a.alive:
				continue
			a.it_time += dt
			# someone else's headset says who they tag (their view counts)
			if t < a.stun_until or a is RemoteAvatar:
				continue
			for b in around(a.body_pos, 3.0):
				if b == a or b.it or not b.alive or t < b.immune_until or _away(b):
					continue
				if _touching(a, b):
					_pass_tag(a, b, t)
					break
	elif spreads():
		for a in few:
			if not a.infected or not a.alive or t < a.stun_until or a is RemoteAvatar:
				continue
			for b in around(a.body_pos, 3.0):
				if b != a and b.alive and not b.infected and not _away(b) and _touching(a, b):
					_infect(a, b, t)
		var left := tally()
		if ents.size() > 1 and left[0] == left[1]:
			_end_round("Everyone's a monster!" if m == "horror" else "Everyone got spored!")
	elif m == "orbs":
		_orbs_step(t)
	elif m == "lava":
		_lava_step(_lava_rate())
	elif m == "combined":
		for a in few:
			if a.it and a.alive:
				a.it_time += dt
		for a in few:
			if not a.alive or not (a.it or a.infected) or t < a.stun_until or a is RemoteAvatar:
				continue
			for b in around(a.body_pos, 3.0):
				if b == a or not b.alive or t < b.immune_until or _away(b) or not _touching(a, b):
					continue
				if a.it and not b.it and not b.infected:
					_pass_tag(a, b, t)
					break
				elif a.infected and not b.infected and not b.it:
					_infect(a, b, t)
				elif (a.it and b.infected) or (a.infected and b.it):
					_it_meets_spores(a if a.it else b, b if a.it else a, t)
					break
		_orbs_step(t)
		if state == "play":
			_lava_step(_lava_rate())
	elif m == "sword":
		_sword_step(dt, t)


func _orbs_step(t: float) -> void:
	var few := firsts()
	for i in range(ORB_COUNT):
		if orb_active[i] == 0:
			if orb_respawn[i] > 0.0 and t > orb_respawn[i]:
				_place_orb(i)
			continue
		for e in few:
			# other players' headsets say which orbs they grab
			if e.alive and not e is RemoteAvatar and _near_point(e, orb_pos[i], 0.3):
				_collect(i, e, t)
				break


## Lava height `e` seconds into a round (it speeds up as the round goes on).
static func lava_height(start: float, rate: float, e: float) -> float:
	return start + rate * (e * 0.055 + e * e * 0.00045)


func _lava_rate() -> float:
	return (COMBINED_LAVA_RATE if mode()["id"] == "combined" else 1.0) * (HARD_LAVA if difficulty == HARD else 1.0)


## Seconds from now until the lava reaches someone standing at height y
## (INF when there's no lava). Bots use this to "see" the lava coming.
func dry_time(y: float) -> float:
	if not (state == "play" and has_lava()):
		return INF
	var k := (y - 0.12 - lava_start) / _lava_rate()
	if k <= 0.0:
		return -elapsed
	var e := (-0.055 + sqrt(0.055 * 0.055 + 4.0 * 0.00045 * k)) / (2.0 * 0.00045)
	return e - elapsed


## Raise the lava, melt anyone under it, end when one (or nobody) is left.
func _lava_step(rate: float) -> void:
	lava_y = lava_height(lava_start, rate, elapsed)
	var alive_n := crowd.alive_n if crowd else 0
	for e in firsts():
		if not e.alive:
			continue
		var y: float = e.pos.y - 0.12 if e.is_bot else e.body_pos.y - 0.05
		# (other players' own headsets tell us first; this is the backstop)
		if y < lava_y - (REMOTE_MELT_SLACK if e is RemoteAvatar else 0.0):
			_melt(e)
		else:
			alive_n += 1
	if (ents.size() > 1 and alive_n <= 1) or alive_n == 0:
		var last = null
		for e in ents:
			if e.alive:
				last = e
				break
		_end_round(("%s is the last one standing!" % last.pname) if last != null else "Everyone melted!")


func _touching(a, b) -> bool:
	var pa: PackedVector3Array = a.sph_pos
	var pb: PackedVector3Array = b.sph_pos
	# (far apart: nothing to look at)
	if pa[0].distance_squared_to(pb[0]) > 16.0:
		return false
	var ra: PackedFloat32Array = a.sph_r
	var rb: PackedFloat32Array = b.sph_r
	for i in range(pa.size()):
		if ra[i] <= 0.0:
			continue
		for j in range(pb.size()):
			if rb[j] <= 0.0:
				continue
			var rr := ra[i] + rb[j]
			if pa[i].distance_squared_to(pb[j]) < rr * rr:
				return true
	return false


func _near_point(e, p: Vector3, r: float) -> bool:
	var pa: PackedVector3Array = e.sph_pos
	var ra: PackedFloat32Array = e.sph_r
	for i in range(pa.size()):
		if ra[i] <= 0.0:
			continue
		var rr := ra[i] + r
		if pa[i].distance_squared_to(p) < rr * rr:
			return true
	return false


func _haptic_player(amp: float, seconds: float) -> void:
	for h in player.hands:
		player.haptic(h, amp, seconds)


func _pass_tag(a, b, t: float) -> void:
	a.it = false
	a.set_status_look("")
	a.immune_until = t + 2.5
	a.tags += 1
	b.it = true
	b.set_status_look("it")
	b.stun_until = t + (1.6 if b.is_bot else 0.6)
	_apply_speed()
	fx.burst(b.body_pos, Color("#ff7a2f"), 22, 4.0, 0.7)
	if b == player:
		sfx.tag("got")
		toast("YOU'RE IT!", Color("#ff7a45"), true)
		_haptic_player(1.0, 0.12)
	elif a == player:
		sfx.tag("made")
		toast("Tagged %s!" % b.pname, Color("#7bed9f"))
		_haptic_player(0.7, 0.06)
		if mode()["id"] == "tag":
			player.tag_progress += 1
			if player.tag_progress >= 3:
				player.tag_progress -= 3
				_award(2, "3 tags!")
			else:
				_award(0, "")
	else:
		sfx.tag("other", b.body_pos)
	log_event("%s tagged %s" % [a.pname, b.pname])
	_net({"e": "tag", "a": _k(a), "b": _k(b)})


func _infect(a, b, t: float) -> void:
	if mode()["id"] == "horror":
		_catch(a, b, t)
		return
	b.infected = true
	b.infected_at = elapsed
	b.set_status_look("infected")
	b.stun_until = t + (1.2 if b.is_bot else 0.5)
	a.tags += 1
	var combined: bool = mode()["id"] == "combined"
	if combined:
		b.score = maxi(0, b.score - SPORE_ORB_COST)
	_apply_speed()
	fx.burst(b.body_pos, Color("#6dff7a"), 22, 3.5, 0.8)
	if b == player:
		sfx.tag("got")
		toast("SPORED! -%d orbs" % SPORE_ORB_COST if combined else "SPORED! Go get them!", Color("#6dff7a"), true)
		_haptic_player(1.0, 0.12)
	elif a == player:
		sfx.tag("made")
		toast("Spored %s!" % b.pname, Color("#6dff7a"))
		_haptic_player(0.7, 0.06)
		if mode()["id"] == "infection":
			player.spore_progress += 1
			if player.spore_progress >= 3:
				player.spore_progress -= 3
				_award(3, "3 spores!")
			else:
				_award(0, "")
	else:
		sfx.tag("other", b.body_pos)
	var still := tally()
	var left: int = still[0] - still[1]
	log_event("%s spored %s (%d left)" % [a.pname, b.pname, left])
	if not _too_many(a, b):
		_net({"e": "spore", "a": _k(a), "b": _k(b)})


## HORROR: the monster tagged someone: they're a monster now (their dark
## lifts and they go blind; see Horror).
func _catch(a, b, t: float) -> void:
	b.infected = true
	b.infected_at = elapsed
	b.set_status_look("monster")
	b.stun_until = t + (1.2 if b.is_bot else 0.5)
	a.tags += 1
	_apply_speed()
	fx.burst(b.body_pos, Color("#d9ffe0"), 22, 3.5, 0.8)
	if b == player:
		sfx.tag("got")
		toast("CAUGHT! You're a monster now!", Color("#d9ffe0"), true)
		_haptic_player(1.0, 0.12)
	elif a == player:
		sfx.tag("made")
		toast("Caught %s!" % b.pname, Color("#d9ffe0"))
		_haptic_player(0.7, 0.06)
		player.spore_progress += 1
		if player.spore_progress >= 3:
			player.spore_progress -= 3
			_award(3, "3 caught!")
		else:
			_award(0, "")
	else:
		sfx.tag("other", b.body_pos)
	var still := tally()
	var left: int = still[0] - still[1]
	log_event("%s caught %s (%d left)" % [a.pname, b.pname, left])
	if not _too_many(a, b):
		_net({"e": "spore", "a": _k(a), "b": _k(b)})


## Whose hands are on whom: true when one of a's hands touches any part of b.
func _hand_touching(a, b) -> bool:
	var pa: PackedVector3Array = a.sph_pos
	var ra: PackedFloat32Array = a.sph_r
	var pb: PackedVector3Array = b.sph_pos
	var rb: PackedFloat32Array = b.sph_r
	for i in [pa.size() - 2, pa.size() - 1]:
		for j in range(pb.size()):
			if rb[j] <= 0.0:
				continue
			var rr: float = ra[i] + rb[j]
			if pa[i].distance_squared_to(pb[j]) < rr * rr:
				return true
	return false


## COMBINED: IT and a spore carrier bump into each other. Whoever touched
## first decides: if the spores got IT first, they swap (IT gets the spores and
## the carrier becomes IT); if IT got there first (or both at once), the
## carrier is tagged and becomes IT, and the old IT stays clean. Nobody is ever
## IT and spored at once, so the new IT drops their spores.
func _it_meets_spores(it_e, sp_e, t: float, forced := -1) -> void:
	# online the one who reported the touch got there first (forced 0: IT did,
	# 1: the spores did), and replays are told who
	var spore_first: bool = (forced == 1) if forced >= 0 else (_hand_touching(sp_e, it_e) and not _hand_touching(it_e, sp_e))
	_net({"e": "itsp", "it": _k(it_e), "sp": _k(sp_e), "first": 1 if spore_first else 0})
	sp_e.infected = false
	sp_e.it = true
	sp_e.set_status_look("it")
	sp_e.stun_until = t + (1.6 if sp_e.is_bot else 0.6)
	it_e.it = false
	it_e.immune_until = t + 2.5
	it_e.tags += 1
	if spore_first:
		it_e.infected = true
		it_e.infected_at = elapsed
		it_e.score = maxi(0, it_e.score - SPORE_ORB_COST)
		it_e.set_status_look("infected")
		it_e.stun_until = t + (1.2 if it_e.is_bot else 0.5)
	else:
		it_e.set_status_look("")
	_apply_speed()
	fx.burst(sp_e.body_pos, Color("#ff7a2f"), 22, 4.0, 0.7)
	if spore_first:
		fx.burst(it_e.body_pos, Color("#6dff7a"), 22, 3.5, 0.8)
	if sp_e == player:
		sfx.tag("got")
		toast("YOU'RE IT!", Color("#ff7a45"), true)
		_haptic_player(1.0, 0.12)
	elif it_e == player:
		sfx.tag("got" if spore_first else "made")
		if spore_first:
			toast("SPORED! -%d orbs" % SPORE_ORB_COST, Color("#6dff7a"), true)
		else:
			toast("Tagged %s!" % sp_e.pname, Color("#7bed9f"))
		_haptic_player(0.8, 0.08)
	else:
		sfx.tag("other", sp_e.body_pos)
	if spore_first:
		log_event("%s spored IT, %s is IT now" % [sp_e.pname, sp_e.pname])
	else:
		log_event("%s tagged %s" % [it_e.pname, sp_e.pname])


## SWORD FIGHT: your swings (the sword in your right hand hits whatever bot
## it sweeps through fast enough), and the bots' slashes at whoever they chase.
func _sword_step(dt: float, t: float) -> void:
	if ents.has(player) and player.alive:
		var ends: Array = player.sword_ends()
		var tip: Vector3 = ends[1]
		var speed := tip.distance_to(tip_prev) / maxf(dt, 1e-4)
		tip_prev = tip
		if speed > SWING_SPEED:
			for b in around(player.body_pos, 3.5):
				if b == player or not b.alive or t < b.hurt_until or _away(b):
					continue
				var c: Vector3 = Geometry3D.get_closest_point_to_segment(b.pos, ends[0], tip)
				if c.distance_to(b.pos) < _hit_r(b):
					_sword_hit(player, b, speed > CRIT_SPEED, t)
	for b in firsts():
		if b.is_bot:
			bot_swings(b, t)


## A bot in a SWORD FIGHT: does it swing at who it's after? (True: it did.)
func bot_swings(b: Bot, t: float) -> bool:
	if not b.alive or b.target == null or t < b.stun_until or t < b.attack_at:
		return false
	var foe = b.target
	if not foe.alive or _away(foe) or foe.body_pos.distance_to(b.pos) > BOT_REACH or not ents.has(foe):
		return false
	b.swing_until = t + 0.3
	b.attack_at = t + randf_range(0.8, 1.3) / b.skill
	sfx._play3d("whoosh", b.pos, 0.5, randf_range(1.2, 1.5))
	if t >= foe.hurt_until:
		_sword_hit(b, foe, randf() < 0.2, t)
	return true


func _sword_hit(a, b, crit: bool, t: float) -> void:
	_net({"e": "hit", "a": _k(a), "b": _k(b), "crit": crit})
	var dmg := SWORD_CRIT if crit else SWORD_HIT
	b.health = maxf(0.0, b.health - dmg)
	b.hurt_until = t + HIT_GRACE
	var push: Vector3 = b.body_pos - a.body_pos
	push.y = 0.0
	push = push.normalized() if push.length() > 0.01 else Vector3.FORWARD
	if b.is_bot:
		b.vel = b.vel + push * 3.0 + Vector3(0, 2.5, 0)
		b._start_jump(t, -1)
	else:
		b.vel += push * 2.0 + Vector3(0, 1.2, 0)
	sfx._play3d("sword", b.body_pos, 0.9, 1.35 if crit else 1.0)
	fx.burst(b.body_pos, Color("#ffd43b") if crit else Color("#fff7ec"), 18 if crit else 10, 3.0, 0.5)
	_show_hp(b)
	if b == player:
		toast(("CRIT! -%d" if crit else "OUCH! -%d") % int(dmg), Color("#ff5a5a"), crit)
		_haptic_player(1.0 if crit else 0.7, 0.1)
	elif a == player:
		toast(("CRIT! %s -%d" if crit else "Hit %s -%d") % [b.pname, int(dmg)], Color("#ffd43b") if crit else Color("#7bed9f"))
		player.haptic(player.hands[1], 1.0 if crit else 0.6, 0.06)
	if b.health <= 0.0:
		# no blood here: they just go poof in a burst of sparkles
		for col in [Color("#ff8cc6"), Color("#7bdff2"), Color("#ffd166")]:
			fx.burst(b.body_pos, col, 14, 4.0, 0.8)
		sfx.boing(b.body_pos, 0.6)
		_knock_out(b, "poofed")


func _melt(e) -> void:
	# at Christmas the lava is ice: you freeze instead of melting
	var ice: bool = level.xmas
	fx.burst(Vector3(e.body_pos.x, lava_y + 0.2, e.body_pos.z), Color("#bfe6ff") if ice else Color("#ff5a1f"), 26, 4.0, 0.9)
	if ice:
		sfx.tap("crystal", 1.0, e.body_pos)
	else:
		sfx.sizzle(e.body_pos)
	_knock_out(e, "frozen" if ice else "melted")


## Out for the rest of the round ("melted" in the lava or "fell" into the void).
func _knock_out(e, how: String) -> void:
	if not e.alive:
		return
	if not _too_many(e, e):
		_net({"e": "out", "k": _k(e), "how": how})
	e.alive = false
	e.out_time = elapsed
	e.out_how = how
	var was_it: bool = e.it
	e.it = false
	if e.is_bot:
		e.set_alive(false)
	else:
		e.ghost = true
		e.set_status_look("ghost")
		if e == player:
			toast({"melted": "YOU MELTED!", "frozen": "YOU FROZE!", "poofed": "YOU GOT POOFED!"}.get(how, "YOU FELL!") + " Spectating…", Color("#ff7a45"), true)
			_haptic_player(1.0, 0.2)
	log_event("%s %s!" % [e.pname, {"melted": "melted", "frozen": "froze", "poofed": "got poofed"}.get(how, "fell off")])
	if e is CrowdBot:
		e.arm(false)
	elif e is Bot or e is RemoteAvatar:
		e.hp_label.visible = false
		e.sword.visible = false
	# what happens next is the host's call (it tells everyone)
	if remote:
		return
	if was_it:
		_hand_it_on(e)
	_check_round_over()


## Fell into the void. During a round that knocks you out (true); otherwise
## you just pop back in (false).
func on_fell(e) -> bool:
	if state != "play" or not e.alive or not ents.has(e):
		return false
	if remote:
		# in someone else's room: the host knocks you out (and tells everyone)
		if e == player and not out_sent:
			out_sent = true
			_report({"r": "out", "how": "fell"})
		return e == player
	_knock_out(e, "fell")
	return true


## The IT player dropped out: someone still in the round becomes IT.
func _hand_it_on(from) -> void:
	if state != "play":
		return
	var pool := []
	for e in ents:
		if e != from and e.alive and not _away(e):
			pool.append(e)
	if pool.is_empty():
		return
	var clean := []
	for e in pool:
		if not e.infected:
			clean.append(e)
	if not clean.is_empty():
		pool = clean
	var nxt = pool[randi() % pool.size()]
	_net({"e": "itnow", "k": _k(nxt)})
	make_it(nxt)


## Someone's IT now (the host picked them).
func make_it(nxt) -> void:
	nxt.infected = false # nobody is IT and spored at once
	nxt.it = true
	nxt.set_status_look("it")
	nxt.stun_until = now + (1.6 if nxt.is_bot else 0.6)
	_apply_speed()
	if nxt == player:
		sfx.tag("got")
		toast("YOU'RE IT!", Color("#ff7a45"), true)
		_haptic_player(1.0, 0.12)
	log_event("%s is IT now" % nxt.pname)


## After someone drops out: is there still a game to play? (The lava modes
## check for the last one standing every frame themselves.)
func _check_round_over() -> void:
	if state != "play" or has_lava():
		return
	var left := tally()
	var alive_n: int = left[0]
	var spores: int = left[1]
	var last = null
	if alive_n == 1:
		for e in ents:
			if e.alive:
				last = e
	var m: String = mode()["id"]
	if alive_n == 0:
		_end_round("Everyone fell!")
	elif (m == "tag" or m == "sword") and ents.size() > 1 and alive_n <= 1:
		_end_round("%s is the last one standing!" % last.pname)
	elif m == "infection" and spores == 0:
		_end_round("The spores are gone! The clean ones win.")
	elif m == "horror" and spores == 0:
		_end_round("The monsters are gone! Survivors win.")


# -------------------------------------------------------------- orbs
func _build_orbs() -> void:
	orb_pos.resize(ORB_COUNT)
	orb_node.resize(ORB_COUNT)
	orb_active.resize(ORB_COUNT)
	orb_respawn.resize(ORB_COUNT)
	orb_phase.resize(ORB_COUNT)
	for i in range(ORB_COUNT):
		orb_pos[i] = Vector3.ZERO
		orb_phase[i] = randf() * 6.0
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.15
	core_mesh.height = 0.3
	core_mesh.radial_segments = 10
	core_mesh.rings = 5
	core_mesh.material = Level.unshaded(Color("#ffe27a"))
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.3
	halo_mesh.height = 0.6
	halo_mesh.radial_segments = 12
	halo_mesh.rings = 6
	var hm := Level.unshaded(Color(1.0, 0.7, 0.28, 0.28))
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mesh.material = hm
	orb_core = MultiMeshInstance3D.new()
	orb_halo = MultiMeshInstance3D.new()
	for pair in [[orb_core, core_mesh], [orb_halo, halo_mesh]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.instance_count = ORB_COUNT
		mm.mesh = pair[1]
		pair[0].multimesh = mm
		pair[0].extra_cull_margin = 16384.0
		add_child(pair[0])


func _place_orb(i: int) -> void:
	var best := -1
	for tries in range(40):
		var c := randi() % nav.n
		if nav.nkind[c] == 0 and randf() < 0.55:
			continue
		var p := nav.pos(c)
		var ok := true
		for j in range(ORB_COUNT):
			if j != i and orb_active[j] == 1 and orb_pos[j].distance_squared_to(p) < 16.0:
				ok = false
				break
		if ok:
			best = c
			break
	if best < 0:
		best = randi() % nav.n
	put_orb(i, best, nav.pos(best) + Vector3(0, 0.15, 0))
	_net({"e": "orbp", "i": i, "n": best, "p": [snappedf(orb_pos[i].x, 0.01), snappedf(orb_pos[i].y, 0.01), snappedf(orb_pos[i].z, 0.01)]})


func put_orb(i: int, node: int, p: Vector3) -> void:
	orb_node[i] = node
	orb_pos[i] = p
	orb_active[i] = 1
	orb_respawn[i] = 0.0


func _collect(i: int, e, t: float) -> void:
	_net({"e": "orb", "i": i, "k": _k(e)})
	orb_active[i] = 0
	orb_respawn[i] = t + 4.0
	e.score += 1
	fx.burst(orb_pos[i], Color("#ffd34d"), 18, 3.0, 0.6)
	sfx.orb(orb_pos[i], e == player)
	if e == player:
		toast("+1 ORB  (%d)" % e.score, Color("#ffd166"))
		_haptic_player(0.6, 0.05)
	_changed()


func _animate_orbs(t: float) -> void:
	var show: bool = state == "play" and has_orbs()
	for i in range(ORB_COUNT):
		var s := 0.0
		if show and orb_active[i] == 1:
			s = 1.0 + sin(t * 5.0 + orb_phase[i]) * 0.12
		var b := Basis.from_euler(Vector3(t * 1.3 + orb_phase[i], t * 1.7, 0)).scaled(Vector3(s, s, s)) if s > 0.0 else Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001))
		var xf := Transform3D(b, orb_pos[i] + Vector3(0, sin(t * 2.0 + orb_phase[i]) * 0.08, 0))
		orb_core.multimesh.set_instance_transform(i, xf)
		orb_halo.multimesh.set_instance_transform(i, xf)


# ------------------------------------------------------------ brains
func _brain(bot: Bot, t: float) -> void:
	if not bot.alive:
		bot.intent = "idle"
		bot.target = null
		return
	var m: String = mode()["id"] if state == "play" else "free"
	if m == "tag" or m == "infection" or m == "horror":
		var hunter: bool = bot.it if m == "tag" else bot.infected
		if hunter:
			var cur = bot.target if bot.intent == "chase" else null
			var tgt = _pick_target(bot, m, t, cur)
			bot.intent = "chase" if tgt != null else "wander"
			bot.target = tgt
		else:
			var threat = null
			var td := 1e9
			for e in around(bot.pos, 11.0, 24):
				if e == bot or not e.alive:
					continue
				var hunting: bool = e.it if m == "tag" else e.infected
				if not hunting:
					continue
				var d: float = e.body_pos.distance_to(bot.pos)
				if d < td:
					td = d
					threat = e
			if threat != null and td < 11.0 * (0.75 + 0.25 * bot.skill):
				bot.intent = "flee"
				bot.target = threat
			else:
				bot.intent = "wander"
				bot.target = null
	elif m == "orbs":
		var best := _best_orb(bot)
		if best >= 0:
			bot.intent = "goto"
			bot.intent_node = orb_node[best]
		else:
			bot.intent = "wander"
		bot.target = null
	elif m == "lava":
		bot.intent = "goto"
		bot.intent_node = _safe_node(bot, t)
		bot.target = null
	elif m == "sword":
		# hunt the nearest fighter; back off for a bit when nearly poofed
		var cur = bot.target if bot.intent == "chase" else null
		var tgt = _pick_target(bot, "sword", t, cur)
		if bot.health <= 45.0 and tgt != null and tgt.body_pos.distance_to(bot.pos) < 6.0 and fmod(t + bot.personal * 10.0, 8.0) < 5.0:
			bot.intent = "flee"
			bot.target = tgt
		else:
			bot.intent = "chase" if tgt != null else "wander"
			bot.target = tgt
	elif m == "combined":
		var cur = bot.target if bot.intent == "chase" else null
		bot.target = null
		# 1. the lava will reach me soon (it speeds up, and it's coming for
		# where I'm standing)? get somewhere it won't, before anything else.
		# And just before the floor floods (which cuts the islands apart), make
		# sure to be somewhere that lasts the whole round.
		var my_dry := dry_time(bot.pos.y)
		var floor_soon := dry_time(FLOOR_Y) < 30.0 and my_dry < timer
		if my_dry < LAVA_ALERT * (1.6 - 0.5 * bot.skill) or floor_soon:
			bot.intent = "goto"
			bot.intent_node = _safe_node(bot, t)
			return
		# 2. IT hunts anyone it can tag; spore carriers hunt clean players
		if bot.it or bot.infected:
			var tgt = _pick_target(bot, "tag" if bot.it else "infection", t, cur)
			if tgt != null:
				bot.intent = "chase"
				bot.target = tgt
				return
		else:
			# 3. clean ones run from nearby spores and from IT
			var threat = null
			var td := 9.0 * (0.75 + 0.25 * bot.skill)
			for e in around(bot.pos, 9.0, 24):
				if e != bot and e.alive and (e.infected or e.it):
					var d: float = e.body_pos.distance_to(bot.pos)
					if d < td:
						td = d
						threat = e
			if threat != null:
				bot.intent = "flee"
				bot.target = threat
				return
		# 4. otherwise grab orbs (not ones the lava is about to swallow, or
		# that it has cut off)
		if bot.path_failed and bot.intent == "goto":
			bot.avoid_node = bot.intent_node
			bot.avoid_until = t + 6.0
			bot.path_failed = false
		var best := _best_orb(bot)
		if best >= 0:
			bot.intent = "goto"
			bot.intent_node = orb_node[best]
		elif nav.floor_flooded():
			# nothing worth the risk: stay somewhere that lasts the round
			bot.intent = "goto"
			bot.intent_node = _safe_node(bot, t)
		else:
			bot.intent = "wander"
	else:
		bot.intent = "wander"
		bot.target = null


## Best active orb for a bot: close, not much climbing, not already claimed
## by a closer bot, and safely above any lava.
func _best_orb(bot: Bot) -> int:
	var best := -1
	var bs := 1e9
	var lava_on := state == "play" and has_lava()
	for i in range(ORB_COUNT):
		if orb_active[i] == 0 or nav.ngood[orb_node[i]] == 0:
			continue
		if orb_node[i] == bot.avoid_node and now < bot.avoid_until:
			continue
		if lava_on and dry_time(orb_pos[i].y) < orb_pos[i].distance_to(bot.pos) / 4.5 * Nav.LAVA_SLACK + 10.0:
			continue
		# once the floor is lava, a spot that won't last the round is a trap
		if lava_on and nav.floor_flooded() and dry_time(orb_pos[i].y) < timer:
			continue
		var s := orb_pos[i].distance_to(bot.pos) + maxf(0.0, orb_pos[i].y - bot.pos.y) * 0.8
		for b in bots:
			if b is CrowdBot and (b.gpu or b.slot >= Crowd.THINKERS):
				break
			if b != bot and b.active and b.intent == "goto" and b.intent_node == orb_node[i] and b.pos.distance_to(orb_pos[i]) < orb_pos[i].distance_to(bot.pos):
				s += 8.0
		if s < bs:
			bs = s
			best = i
	return best


## Where to sit out the lava. Checked every few seconds, and straight away if
## the lava is getting close to it or the way there got cut off.
func _safe_node(bot: Bot, t: float) -> int:
	var need := bot.lava_node < 0 or t > bot.lava_pick_at or bot.path_failed
	if not need:
		# look again well before the lava gets there, while the way up is still open
		var trip := bot.pos.distance_to(nav.pos(bot.lava_node)) / 4.5
		need = dry_time(nav.ny[bot.lava_node]) < trip * Nav.LAVA_SLACK + REFUGE_LOOKAHEAD
	if need and Nav.floods_left > 0:
		Nav.floods_left -= 1
		bot.path_failed = false
		bot.lava_node = _pick_refuge(bot)
		bot.lava_pick_at = t + 3.5 + randf() * 2.0
	return bot.lava_node


## Score every spot the bot can reach before the lava does (timed along its
## real route): how long it stays dry after the bot gets there, capped at the
## end of the round so that among spots that last the whole round the nearest
## wins. Spots other bots already hold count against (perches fit one), and the
## current refuge is kept unless something is clearly better. Easy bots judge
## it more sloppily.
func _pick_refuge(bot: Bot) -> int:
	var start := nav.route_start(bot.pos.x, bot.pos.y, bot.pos.z)
	nav.flood(start)
	var cap := maxf(timer, 0.0) + 8.0
	var sloppy := 16.0 * clampf(1.3 - bot.skill, 0.1, 0.6)
	var best := -1
	var bs := -1e9
	var keep_score := -1e9
	# (build 116) the spots the added bots are going to or sitting on
	var held_by := {}
	for b in bots:
		if b is CrowdBot and (b.gpu or b.slot >= Crowd.THINKERS):
			break
		if b is CrowdBot and b != bot and b.active and b.alive and b.intent == "goto":
			held_by[b.intent_node] = int(held_by.get(b.intent_node, 0)) + 1
	for i in nav.good_list:
		var arrive := nav.flood_time(i)
		if arrive == INF:
			continue
		arrive *= Nav.LAVA_SLACK
		var dry := dry_time(nav.ny[i])
		var spare := minf(dry, cap) - arrive
		if spare < 3.0 and i != start:
			continue
		# lasting the whole round beats any spot the lava gets to first
		if dry >= cap:
			spare += END_SAFE_BONUS
		var crowd: float = held_by.get(i, 0) * (80.0 if nav.nr[i] < 1.0 else 22.0)
		for b in bots:
			if b is CrowdBot:
				break
			if b == bot or not b.active or not b.alive:
				continue
			var held: bool = b.intent_node == i and b.intent == "goto"
			var near_it: bool = absf(b.pos.y - nav.ny[i]) < 1.0 and Vector2(b.pos.x - nav.nx[i], b.pos.z - nav.nz[i]).length() < nav.nr[i] + 0.5
			if held or near_it:
				# sharing a ledge gets you shoved off it (and falling is deadly)
				crowd += 80.0 if nav.nr[i] < 1.0 else 22.0
		# a fixed per-bot "taste" for each spot, so it doesn't flip-flop
		var taste := fposmod(sin(float(i) * 12.9898 + bot.personal * 78.233) * 43758.5453, 1.0) * sloppy
		var s := spare - arrive * 0.35 - crowd + taste
		if i == bot.lava_node:
			keep_score = s
		if s > bs:
			bs = s
			best = i
	var keep_spare := dry_time(nav.ny[bot.lava_node]) if bot.lava_node >= 0 else 0.0
	if keep_score > -1e8 and keep_score > bs - 6.0 and keep_spare > REFUGE_LOOKAHEAD:
		return bot.lava_node
	if best < 0:
		# nowhere reachable stays dry: just get as high as possible nearby
		for i in nav.good_list:
			if nav.flood_time(i) < INF and not nav.dead_end(i) and (best < 0 or nav.ny[i] > nav.ny[best]):
				best = i
	return best if best >= 0 else bot.lava_node


func _pick_target(bot: Bot, m: String, t: float, current):
	var best = null
	var bd := 1e9
	for e in around(bot.pos, 12.0, 24):
		if e == bot or not e.alive or _away(e):
			continue
		if m == "tag":
			if e.it or t < e.immune_until:
				continue
		elif m == "sword":
			pass
		elif e.infected:
			continue
		var their_dry := dry_time(e.body_pos.y)
		if their_dry < 5.0 or (nav.floor_flooded() and their_dry < timer):
			continue
		var d: float = e.body_pos.distance_to(bot.pos)
		if not e.is_bot and m != "sword":
			d *= 0.75
		d += maxf(0.0, e.body_pos.y - bot.pos.y - 1.5) * 1.5
		if e == current:
			d *= 0.8
		if d < bd:
			bd = d
			best = e
	return best
