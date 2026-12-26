class_name Gifts
extends Node3D
## (build 84) The Christmas presents in the mod vents: there from when the
## countdown hits 0 until December 31st. FIN's has his GIFT BOX (the present
## he wears on his head), PICKLES' has his 64 CONTROLLER. Smack yours and it
## opens; anyone else's just shakes: NOT YOURS. The owner (their own headsets)
## can open both, and has to open them too. What was in it is yours for good (the SPECIAL BOARD has it
## from then on). (Build 85) Opening it is the only way to get it: yours keeps
## waiting for you after the 31st until you do.
## (Build 100) The owner's openings are only tests and don't count: nothing's
## saved, the present shuts itself again, and what was in it is there till the
## game closes. (Every game has presents of its own: nobody else sees any of it.)

const PAD := "pad64"
## [what's in it, whose it is, paper, ribbon, what it's called]
const LIST := [[GiftLooks.GIFT_BOX, "FIN", Color("#1c7ed6"), Color("#ff4d4d"), "GIFT BOX"],
	[PAD, "PICKLES", Color("#2b8a3e"), Color("#ffd43b"), "64 CONTROLLER"]]
## where they stand in the room, against the back wall between the boards
const AT := [Vector3(-2.35, 0, -1.72), Vector3(-1.45, 0, -1.72)]
const SIZE := Vector3(0.46, 0.38, 0.46)
const BOW := Vector3(0.34, 0.15, 0.14)
## gone from this moment on (your own time)
const UNTIL := {"year": 2027, "month": 1, "day": 1, "hour": 0, "minute": 0, "second": 0}
## a smack: your hand at least this fast (m/s), this close to it (m)
const SMACK := 0.9
const REACH := 0.07

var main
var player: VRPlayer
var clock := 0.0
var root: Node3D
## each one there: {"id", "node", "open" (seconds since), "shake", "cool", "tag", "col"}
var boxes: Array = []
var cols := PackedInt32Array()
var paper: MultiMeshInstance3D
var paper_t := 0.0
var hand_was := [Vector3.INF, Vector3.INF]
var told := false
var tell_after := INF
## (self-test, pictures) as if it were after the 25th
var pretend := false
## the owner's tests: a present shuts itself after this long (seconds), and what
## came out of one since the game started
const SHUTS_AFTER := 5.0
const FLIGHT := 0.95
var tried := {}
var tidied := false
## (self-test) the owner's openings count like anyone's
var count_me := false


func setup(p_main) -> void:
	main = p_main
	player = main.player
	for n in ["gift_open", "gift_no"]:
		main.sfx.streams[n] = MissingSound.of("res://data/sfx/%s.ogg" % n)


## Is that present there now? For everyone until the 31st; after that only
## yours, for as long as you haven't opened it.
func there(id: String) -> bool:
	if pretend:
		return true
	var now: float = main.identity.now_unix()
	# (build 99: the owner, on his own headsets, sees them already before)
	if not main.season_gone and now < Countdown.end_here() and not main.roles.main_owner():
		return false
	return now < until_here() or (mine(id) and not opened(id))


## Is there any?
func here() -> bool:
	for it in LIST:
		if there(it[0]):
			return true
	return false


static func until_here() -> float:
	return float(Time.get_unix_time_from_datetime_dict(UNTIL)) - OGStand.local_offset()


## Is that one yours? FIN's: FIN and the owner. PICKLES': Pickles and the owner.
func mine(id: String) -> bool:
	return main.vents.pad_ok() if id == PAD else main.vents.gift_box_ok()


func opened(id: String) -> bool:
	return not testing() and bool(main.profile.get_value("gifts", id, false))


## The owner, on their own headsets: they only try them out.
func testing() -> bool:
	return not count_me and main.roles != null and main.roles.main_owner()


## What the owner opened before build 100 didn't count either: closed again.
func _tidy() -> void:
	tidied = true
	var had: bool = main.profile.has_section("gifts")
	if had:
		main.profile.erase_section("gifts")
		main.profile.save(main.profile_path)
	if player.owned.has(GiftLooks.GIFT_BOX) and not tried.has(GiftLooks.GIFT_BOX):
		player.owned = PackedStringArray(Array(player.owned).filter(func(q: String) -> bool: return q != GiftLooks.GIFT_BOX))
		if player.hat == GiftLooks.GIFT_BOX:
			player.set_hat("")
		main.save_shop()
	if had and root != null:
		load_into(main.vents.hall)


## Is it on your SPECIAL BOARD? Only once you've opened it as a present.
func got(id: String) -> bool:
	return mine(id) and (opened(id) or (testing() and tried.has(id)))


# ================================================================ in the vents

func load_into(hall: Node3D) -> void:
	unload()
	if not here():
		return
	root = Node3D.new()
	hall.add_child(root)
	var ph: Phys = main.level.phys
	for i in range(LIST.size()):
		var it: Array = LIST[i]
		if not there(it[0]):
			continue
		var n := GiftLooks.present(SIZE, it[2], it[3], 0)
		n.position = AT[i]
		root.add_child(n)
		var l: Label3D = main.vents._label(n, it[1], 0.0024, Vector3(0, SIZE.y + 0.40, 0), (it[2] as Color).lightened(0.55))
		var b := {"id": it[0], "node": n, "open": -1.0, "shake": 0.0, "cool": 0.0, "tag": l, "name": it[1]}
		if opened(it[0]):
			b["open"] = 99.0
			_pose(b)
		boxes.append(b)
		var c: Vector3 = Vents.HALL + (AT[i] as Vector3) + Vector3(0, SIZE.y * 0.5, 0)
		# (build 101: the bow's as solid as it looks too, while the lid's on)
		while cols.size() <= i * 2 + 1:
			cols.append(ph.add_box(Vector3(0, -5000, 0), SIZE * 0.5, Basis.IDENTITY, "wood"))
		ph.set_box(cols[i * 2], c, SIZE * 0.5, Basis.IDENTITY)
		b["bow"] = cols[i * 2 + 1]
		b["bow_at"] = c + Vector3(0, SIZE.y * 0.5 + BOW.y * 0.5, 0)
		_bow(b, float(b["open"]) < 0.0)


func unload() -> void:
	boxes.clear()
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	paper = null
	for c in cols:
		main.level.phys.park(c)
		player.let_go_of(c)


func update(dt: float, now: float) -> void:
	clock = now
	if not tidied and testing():
		_tidy()
	_bows(dt, now)
	if tell_after == INF or main.xmas_end.active:
		tell_after = now + 8.0
	_tell(now)
	# (they appear while you're in there; at the end of the 31st they stay until
	# you leave the room)
	if main.vents.inside and main.vents.hall != null and root == null and here():
		load_into(main.vents.hall)
	if root == null:
		_hands()
		return
	for b in boxes:
		b["shake"] = maxf(0.0, float(b["shake"]) - dt)
		if float(b["open"]) >= 0.0:
			b["open"] = float(b["open"]) + dt
			if b.has("test") and float(b["open"]) > SHUTS_AFTER + FLIGHT:
				# (shut again: smack it as often as you like)
				b.erase("test")
				b["open"] = -1.0
				b["cool"] = now + 0.6
		_pose(b)
	if paper != null:
		paper_t += dt
		(paper.material_override as ShaderMaterial).set_shader_parameter("t", paper_t)
		if paper_t > 2.5:
			paper.queue_free()
			paper = null
	for hi in range(2):
		var p: Vector3 = main.vents._hand(hi)
		var was: Vector3 = hand_was[hi]
		if was == Vector3.INF or dt <= 0.0:
			continue
		var fast := p.distance_to(was) / dt
		if fast < SMACK or fast > 60.0:
			continue
		for b in boxes:
			var q := (p - ((b["node"] as Node3D).global_position + Vector3(0, SIZE.y * 0.5 + 0.05, 0))).abs() - SIZE * 0.5 - Vector3(0, 0.05, 0)
			if maxf(q.x, maxf(q.y, q.z)) < REACH and now > float(b["cool"]):
				b["cool"] = now + 0.5
				smack(b)
	_hands()


## (once a game) There's one for you that you haven't opened: go and look.
func _tell(now: float) -> void:
	if told or now < tell_after or not here() or main.xmas_end.active or main.season_due >= 0.0 or main.mode == "attract" \
			or player.room_mode or main.vents.hidden():
		return
	told = true
	if testing():
		return
	for it in LIST:
		if mine(it[0]) and not opened(it[0]):
			main.ui.toast("There's a PRESENT for you in the VENTS!", Color("#ffd43b"), true, 6.0)
			return


func _hands() -> void:
	for hi in range(2):
		hand_was[hi] = main.vents._hand(hi)


## Smacked: yours opens, anyone else's shakes.
func smack(b: Dictionary) -> void:
	var id: String = b["id"]
	var at: Vector3 = (b["node"] as Node3D).global_position + Vector3(0, SIZE.y, 0)
	if float(b["open"]) >= 0.0:
		return
	if not mine(id):
		b["shake"] = 0.7
		main.sfx._play3d("gift_no", at, 0.9)
		main.ui.toast("NOT YOURS: it's %s's" % str(b["name"]), Color("#ff8787"), true)
		return
	b["open"] = 0.0
	var test := testing()
	if test:
		b["test"] = true
		tried[id] = true
	else:
		main.profile.set_value("gifts", id, true)
		main.profile.save(main.profile_path)
	main.sfx._play3d("gift_open", at, 1.0)
	paper = GiftLooks.confetti(GiftLooks.PARTY, 90)
	paper_t = 0.0
	root.add_child(paper)
	paper.global_position = at
	for h in player.hands:
		player.haptic(h, 0.7, 0.15)
	if id == PAD:
		main.ui.toast("JUST A TEST, it doesn't count! It's in its holder by the TV" if test else "YOU GOT THE 64 CONTROLLER! It's in its holder by the TV", Color("#ffd43b"), true, 6.0)
	else:
		main.roles.keep_fin_things()
		if not player.owned.has(id):
			player.owned.append(id)
		player.set_hat(id)
		if not test:
			main.save_shop()
		main.ui.toast("JUST A TEST, it doesn't count! (Smack the bow on your head)" if test else "YOU GOT THE GIFT BOX! It's on your head: smack the bow", Color("#ffd43b"), true, 6.0)
	main.vents.rebuild_special()


func _bow(b: Dictionary, on: bool) -> void:
	b["bow_on"] = on
	if on:
		main.level.phys.set_box(int(b["bow"]), b["bow_at"], BOW * 0.5, Basis.IDENTITY, 0.05)
	else:
		main.level.phys.park(int(b["bow"]))
		player.let_go_of(int(b["bow"]))


## Shaking, or the lid flying off and lying beside it.
func _pose(b: Dictionary) -> void:
	var n := b["node"] as Node3D
	var lid := n.get_node("lid") as Node3D
	var s := float(b["shake"])
	n.rotation = Vector3(0, 0, sin(s * 46.0) * 0.10 * minf(1.0, s * 3.0))
	var t := float(b["open"])
	if b.has("bow_on") and bool(b["bow_on"]) != (t < 0.0):
		_bow(b, t < 0.0)
	(n.get_node("inside") as Node3D).visible = t >= 0.0
	(b["tag"] as Node3D).visible = t < 0.0
	if t < 0.0:
		lid.transform = Transform3D(Basis.IDENTITY, Vector3(0, SIZE.y - 0.02, 0))
		return
	# up, over and down in front
	var k := minf(t / FLIGHT, 1.0)
	if b.has("test") and t > SHUTS_AFTER:
		# (a test: the same way back)
		k = 1.0 - minf((t - SHUTS_AFTER) / FLIGHT, 1.0)
	var y := lerpf(SIZE.y - 0.02, 0.012, k) + 1.15 * 4.0 * k * (1.0 - k) * 0.55
	lid.position = Vector3(0.10 * k, y, 0.52 * k)
	lid.rotation = Vector3(TAU * k, 0.55 * k, 0)


# ============================================================ the GIFT BOX's bow

## Anybody's hand smacking the bow of a GIFT BOX (yours or another player's):
## its lid pops open. Every game sees this by itself.
func _bows(dt: float, now: float) -> void:
	var hats := []
	if player.role_cap_node is GiftLooks.Hat:
		hats.append(player.role_cap_node)
	var hands := []
	for h in player.hands:
		hands.append([h.pos, h.vel])
	if main.net != null and main.net.in_room():
		for s in main.net.avatars:
			var a: RemoteAvatar = main.net.avatars[s]
			if not is_instance_valid(a) or not a.visible:
				continue
			if a.cap_node is GiftLooks.Hat:
				hats.append(a.cap_node)
			for i in range(2):
				var p: Vector3 = (a.hands[i] as Node3D).global_position
				var was: Vector3 = a.get_meta("hand%d" % i, p)
				a.set_meta("hand%d" % i, p)
				hands.append([p, (p - was) / maxf(dt, 1e-3)])
	for hat in hats:
		var g := hat as GiftLooks.Hat
		g.step(dt, now)
		if g.t >= 0.0 or not g.is_inside_tree():
			continue
		var at := g.global_transform * GiftLooks.HIT_AT
		for h in hands:
			var fast := (h[1] as Vector3).length()
			if fast > SMACK and fast < 60.0 and (h[0] as Vector3).distance_to(at) < GiftLooks.HIT_R:
				g.smack(main.sfx)
				break
