class_name TVGames
extends Node
## (build 84) Games on the TV in the vents, for whoever has the 64 CONTROLLER
## (Pickles and the owner, nobody else). With it in your hands near the TV,
## press A: the TV switches from LIVE: SPAWN to the games, you stay where you
## are, and the thumbstick and buttons play. Someone else with one presses A
## to be PLAYER 2. B goes back; put it away and LIVE: SPAWN is back.
##
## Everyone in the vents sees the same game: player 1's game runs it and tells
## the rest (through the host) which game, how far along and where they are;
## player 2 tells where they are. Everyone draws it on their own TV.
##
## No stick drift: the stick has to go past DEAD before it counts.

const PKT := 9
const SIZE := Vector2i(320, 180)
## this close to the TV to play (m)
const NEAR := 5.5
const DEAD := 0.24
const FULL := 0.92
const SEND_EVERY := 1.0 / 15.0
const DRAW_EVERY := 1.0 / 31.0
## someone we haven't heard from for this long is gone
const GONE := 3.0
const NAMES := ["PICKLE CATCH", "SHROOM HOP"]
const HOW := [["stick: run   A: jump", "Catch the pickles, not the peppers!"], ["stick: steer   A on PINK: BIG hop", "Don't fall in the lava!"]]
const MENU := 0
const COUNT := 1
const PLAY := 2
const OVER := 3
const COUNT_TIME := 3.0
const SOUNDS := ["tv_on", "tv_blip", "tv_jump", "tv_catch", "tv_miss", "tv_over", "tv_win", "tv_music"]
const HEAD := 36

var main
var player: VRPlayer
var sfx: Sfx
var font: Font
## who you are: 0 player 1 (your game runs it), 1 player 2, -1 not playing
var me := -1
## is there a game on the TV (yours, or someone's you're watching)?
var on := false
var screen := MENU
var game := 0
var seed_now := 1
## seconds since GO (below 0: counting down)
var gt := 0.0
var two := false
## who's playing, by their place in the room (0 when you're alone)
var slots := [-1, -1]
var heard := [0.0, 0.0]
var ps: Array = []
## how the last one ended: -1, 0 or 1 (who won), 2 a draw, 3 alone
var winner := -1
var best := [0, 0]
var new_best := false
var joined_at := -9.0
var over_since := 0.0
var clock := 0.0
var world: TVWorlds.World
var world_kind := ""
var vp: SubViewport
var cam: Camera3D
var env: Environment
var hud: GameUI.Canvas
var music: AudioStreamPlayer
var next_draw := 0.0
var draw_dt := 0.0
var send_at := 0.0
var a_was := false
var b_was := false
var up_was := 0
## after playing: the other menus wait until you let go of the buttons
var hush := false
## (self-test and pictures) {"stick": Vector2, "a": bool, "b": bool}
var fake := {}
## (self-test) what was sent
var sent := 0
var sounds := {}


func setup(p_main) -> void:
	main = p_main
	player = main.player
	sfx = main.sfx
	font = main.fonts["bold"]
	for n in SOUNDS:
		sfx.streams[n] = MissingSound.of("res://data/sfx/%s.ogg" % n)
	for i in range(2):
		best[i] = int(main.profile.get_value("tv", "best%d" % i, 0))
	ps = [TVWorlds.fresh(0, false), TVWorlds.fresh(1, false)]
	music = AudioStreamPlayer.new()
	music.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	music.stream = Sfx.looped(sfx.streams["tv_music"])
	music.volume_db = -60.0
	add_child(music)


## Are the stick and buttons the TV's right now? (Then no other menu hears them.)
func blocks() -> bool:
	return me >= 0 or hush


func _slot() -> int:
	return main.net.my_slot if main.net != null and main.net.in_room() else 0


## Holding it, in the vents, near the TV?
func near_tv() -> bool:
	var v: Vents = main.vents
	return v.inside and v.tv_screen != null and v.item == Pad64.ITEM and v.pad_ok() \
		and player.head.distance_to(v.tv_screen.global_position) < NEAR


# ===================================================================== buttons

## Past the dead zone, from 0 to 1 (so a worn stick that never quite comes
## back to the middle doesn't move you).
static func dead(v: Vector2) -> Vector2:
	var l := v.length()
	if l < DEAD:
		return Vector2.ZERO
	return v / l * clampf((l - DEAD) / (FULL - DEAD), 0.0, 1.0)


func _read() -> Dictionary:
	if not fake.is_empty():
		return {"stick": dead(fake.get("stick", Vector2.ZERO)), "a": bool(fake.get("a", false)), "b": bool(fake.get("b", false))}
	if main.mode == "desktop":
		var v := Vector2((1.0 if main._key2(KEY_D, KEY_RIGHT) else 0.0) - (1.0 if main._key2(KEY_A, KEY_LEFT) else 0.0),
			(1.0 if main._key2(KEY_W, KEY_UP) else 0.0) - (1.0 if main._key2(KEY_S, KEY_DOWN) else 0.0))
		return {"stick": v, "a": main._key2(KEY_SPACE, KEY_ENTER), "b": main._key2(KEY_BACKSPACE, KEY_Q)}
	var stick := Vector2.ZERO
	var a := false
	var b := false
	for h in player.hands:
		var c: XRController3D = h.controller
		if c == null:
			continue
		var v := c.get_vector2("primary")
		if v.length() > stick.length():
			stick = v
		if h.side == 1:
			a = a or c.is_button_pressed(&"ax_button")
			b = b or c.is_button_pressed(&"by_button")
	return {"stick": dead(stick), "a": a, "b": b}


# ================================================================= every frame

func update(dt: float, now: float) -> void:
	clock = now
	var v: Vents = main.vents
	if not v.inside or v.tv_screen == null:
		if on or me >= 0:
			stop_mine()
			_off()
		_unhush()
		return
	var inp := _read()
	var a_tap: bool = inp["a"] and not a_was
	var b_tap: bool = inp["b"] and not b_was
	a_was = inp["a"]
	b_was = inp["b"]
	if me < 0:
		if a_tap and not hush and near_tv():
			_start()
	elif not near_tv():
		stop_mine()
	elif me == 0:
		_run(dt, inp["stick"], a_tap, b_tap)
	else:
		_guest(dt, inp["stick"], a_tap, b_tap)
	if on:
		if me != 0 and clock - float(heard[0]) > GONE:
			_first_left()
		elif me == 0 and int(slots[1]) >= 0 and clock - float(heard[1]) > GONE:
			_second_left()
	if on and me != 0:
		gt += dt
	if on:
		_send()
		_draw_step(dt)
	_show_pad(inp)
	_music_step(dt)
	_unhush()


func _unhush() -> void:
	if hush and me < 0:
		var i := _read()
		if not i["a"] and not i["b"]:
			hush = false


## The controller in your hands shows what you press.
func _show_pad(inp: Dictionary) -> void:
	var p := main.vents.held as Pad64
	if p:
		p.push = inp["stick"]
		p.a_down = inp["a"]
		p.b_down = inp["b"]
		p.show_input()


# ================================================================ coming, going

## A, with it in your hands near the TV: player 1, or player 2 of whoever's on.
func _start() -> void:
	for p in [main.console, main.budget, main.testing, main.modmenu]:
		if p != null and p.open:
			p.set_open(false)
	if main.devmenu and main.devmenu.open:
		main.devmenu.set_open(false)
	player.room_mode = true
	player.pinned = false
	player.vel = Vector3.ZERO
	if on and int(slots[0]) >= 0 and int(slots[0]) != _slot():
		me = 1
		if screen != COUNT and screen != PLAY:
			slots[1] = _slot()
		sound("tv_catch", 0.8)
	else:
		me = 0
		on = true
		slots = [_slot(), -1]
		screen = MENU
		winner = -1
		sound("tv_on", 0.9)
	if main.mode == "desktop":
		var d: Vector3 = main.vents.tv_screen.global_position - player.head
		main.desk["yaw"] = atan2(-d.x, -d.z)
		main.desk["pitch"] = atan2(d.y, Vector2(d.x, d.z).length())


## You stop playing (B in the menu, put it away, or you left): you can move
## again. Player 1 leaving turns the TV back to LIVE: SPAWN.
func stop_mine() -> void:
	if me < 0:
		return
	var was := me
	_send_bye()
	me = -1
	hush = true
	player.room_mode = false
	player.pinned = false
	player.vel = Vector3.ZERO
	player.hist_n = 0
	player.reset_hands()
	if was == 0:
		_off()
	else:
		slots[1] = -1


func _off() -> void:
	on = false
	screen = MENU
	slots = [-1, -1]
	winner = -1
	if world != null and is_instance_valid(world):
		world.queue_free()
	world = null
	world_kind = ""
	if vp != null and is_instance_valid(vp):
		vp.queue_free()
	vp = null
	var v: Vents = main.vents
	if v.tv_screen != null and v.tv_view != null:
		v.show_live(true)
	music.stop()


## (Vents) The room's about to go away.
func hall_gone() -> void:
	if on or me >= 0:
		stop_mine()
		_off()


func _first_left() -> void:
	if me == 1:
		me = 0
		stop_mine()
		main.ui.toast("PLAYER 1 LEFT", TVWorlds.COLORS[0])
	_off()


func _second_left() -> void:
	slots[1] = -1
	if two and (screen == PLAY or screen == COUNT):
		_over(0)
	main.ui.toast("PLAYER 2 LEFT", TVWorlds.COLORS[1])


# ==================================================================== player 1

func _run(dt: float, stick: Vector2, a: bool, b: bool) -> void:
	match screen:
		MENU:
			_menu(stick, a, b)
		COUNT, PLAY:
			var was := ceili(-gt)
			gt += dt
			if gt < 0.0 and ceili(-gt) != was:
				sound("tv_blip", 0.7)
			elif gt >= 0.0 and screen == COUNT:
				screen = PLAY
				sound("tv_win", 0.35, 1.5)
			_play_mine(0, stick, a, dt)
			if screen == PLAY:
				if world is TVWorlds.Catch:
					(world as TVWorlds.Catch).land(ps, gt, true)
				var w := world.verdict(ps, gt)
				if w >= 0:
					_over(w)
			if b:
				screen = MENU
				sound("tv_blip", 0.6, 0.7)
		OVER:
			if clock - over_since > 0.8:
				if a:
					_begin()
				elif b:
					screen = MENU
					sound("tv_blip", 0.6, 0.7)


func _menu(stick: Vector2, a: bool, b: bool) -> void:
	var s := signf(stick.x) if absf(stick.x) > 0.5 else 0.0
	if s != 0.0 and s != float(up_was):
		var g := clampi(game + int(s), 0, NAMES.size() - 1)
		if g != game:
			game = g
			sound("tv_blip", 0.6)
	up_was = int(s)
	if a:
		_begin()
	elif b:
		stop_mine()


## 3, 2, 1...
func _begin() -> void:
	seed_now = randi() % 1000000 + 1
	two = int(slots[1]) >= 0
	_round(game, seed_now, two)
	gt = -COUNT_TIME
	screen = COUNT
	sound("tv_blip", 0.7)


func _round(g: int, s: int, t: bool) -> void:
	game = g
	seed_now = s
	two = t
	winner = -1
	new_best = false
	ps = [TVWorlds.fresh(0, t), TVWorlds.fresh(1, t)]
	_set_world(["catch", "hop"][g])
	world.begin(s, t)


func _play_mine(i: int, stick: Vector2, a: bool, dt: float) -> void:
	if world == null:
		return
	world.sim(i, stick, a, dt, gt, ps[i])


func _over(w: int) -> void:
	screen = OVER
	winner = w
	over_since = clock
	new_best = false
	if me >= 0 and not two:
		var s := int(ps[0]["score"])
		if s > int(best[game]):
			best[game] = s
			new_best = true
			main.profile.set_value("tv", "best%d" % game, s)
			main.profile.save(main.profile_path)
	sound("tv_win" if new_best or w == 0 or w == 1 else "tv_over", 0.8)


# ==================================================================== player 2

func _guest(dt: float, stick: Vector2, _a: bool, b: bool) -> void:
	if two and (screen == COUNT or screen == PLAY) and int(slots[1]) == _slot():
		_play_mine(1, stick, _a, dt)
	if b and screen != PLAY:
		stop_mine()


# ==================================================================== the room

## Tells everyone in the vents (through the host).
func _send() -> void:
	if me < 0 or main.net == null or not main.net.in_room() or clock < send_at:
		return
	send_at = clock + (SEND_EVERY if screen == PLAY or screen == COUNT else 0.2)
	sent += 1
	main.net.tv_send(pack(1 + me))


func _send_bye() -> void:
	if main.net != null and main.net.in_room():
		main.net.tv_send(pack(3))
		main.net.tv_send(pack(3))


func pack(kind: int) -> PackedByteArray:
	var p: Dictionary = ps[maxi(me, 0)]
	var got: Array = p["got"]
	var b := PackedByteArray()
	b.resize(HEAD + got.size() * 2)
	b[0] = PKT
	b[1] = clampi(_slot(), 0, 255)
	b[2] = kind
	b[3] = game
	b[4] = screen
	b[5] = clampi(int(p["hearts"]), 0, 9)
	b[6] = (1 if bool(p["alive"]) else 0) | (2 if float(p["stun"]) > 0.0 else 0) | (4 if two else 0) | (8 if bool(p["big"]) else 0)
	b[7] = clampi(int(slots[1]) + 1, 0, 255)
	b.encode_u32(8, seed_now)
	b.encode_float(12, gt)
	b.encode_float(16, float(p["x"]))
	b.encode_float(20, float(p["y"]))
	b.encode_float(24, float(p["vx"]))
	b.encode_u16(28, clampi(int(p["score"]), 0, 65535))
	b[30] = winner + 1
	b[31] = got.size()
	b.encode_float(32, float(p["vy"]))
	for i in range(got.size()):
		b.encode_u16(HEAD + i * 2, int(got[i]) & 0xffff)
	return b


## From someone in the vents (the host checked they may have the controller).
func hear(slot: int, b: PackedByteArray) -> void:
	if b.size() < HEAD or b[0] != PKT or slot == _slot() or main.vents == null or not main.vents.inside:
		return
	var kind := b[2]
	if kind == 3:
		if on and slot == int(slots[0]):
			_first_left()
		elif on and slot == int(slots[1]):
			if me == 0:
				_second_left()
			else:
				slots[1] = -1
		return
	if kind == 1:
		if me == 0:
			# (both started at once: whoever's been in the room longer keeps it)
			if slot > _slot():
				return
			me = 1
			slots[1] = _slot()
		elif on and int(slots[0]) >= 0 and slot != int(slots[0]) and clock - float(heard[0]) < GONE:
			return
		var fresh := not on
		on = true
		slots[0] = slot
		heard[0] = clock
		var second := int(b[7]) - 1
		if me == 1 and second >= 0 and second != _slot():
			# (someone else was quicker)
			stop_mine()
		if me != 1 or second >= 0:
			if second >= 0 and second != int(slots[1]):
				joined_at = clock
			slots[1] = second
		var g := clampi(b[3], 0, 1)
		var s := clampi(b[4], 0, OVER)
		var sd := b.decode_u32(8)
		var t := b.decode_float(12)
		if is_nan(t) or absf(t) > 1e6:
			return
		if s == MENU:
			game = g
		elif s != MENU and (sd != seed_now or g != game or world == null or world_kind == "menu" or fresh):
			_round(g, sd, (b[6] & 4) != 0)
			gt = t
		if absf(t - gt) > 0.35:
			gt = t
		else:
			gt += (t - gt) * 0.15
		if s == OVER and screen != OVER:
			winner = int(b[30]) - 1
			over_since = clock
			sound("tv_win" if winner == 0 or winner == 1 else "tv_over", 0.8)
		if s != screen and s == COUNT:
			sound("tv_blip", 0.7)
		screen = s
		_take(0, b)
	elif kind == 2:
		if me == 0:
			if int(slots[1]) < 0:
				slots[1] = slot
				joined_at = clock
				sound("tv_win", 0.5, 1.2)
			elif int(slots[1]) != slot:
				return
			heard[1] = clock
		if on and slot == int(slots[1]):
			_take(1, b)


## How player i is, as they said.
func _take(i: int, b: PackedByteArray) -> void:
	if screen != MENU and b.decode_u32(8) != seed_now:
		return
	var p: Dictionary = ps[i]
	for k in [["x", 16], ["y", 20], ["vx", 24], ["vy", 32]]:
		var f := b.decode_float(int(k[1]))
		if is_nan(f) or absf(f) > 100.0:
			return
		p[k[0]] = f
	if bool(p["alive"]) and (b[6] & 1) == 0:
		p["sink"] = 0.0
		if on and screen == PLAY:
			sound("tv_over", 0.7)
	p["alive"] = (b[6] & 1) != 0
	p["stun"] = 0.2 if (b[6] & 2) != 0 else 0.0
	p["big"] = (b[6] & 8) != 0
	p["hearts"] = b[5]
	var s := b.decode_u16(28)
	if s > int(p["score"]):
		p["squash"] = 1.0
	p["score"] = s
	var n := mini(int(b[31]), (b.size() - HEAD) / 2)
	var ids := []
	for k in range(n):
		ids.append(b.decode_u16(HEAD + k * 2))
	if world is TVWorlds.Catch and screen != MENU:
		(world as TVWorlds.Catch).took(i, ids)


## Everyone but you glides on between their news.
func _glide(dt: float) -> void:
	for i in range(2):
		if i == me:
			continue
		var p: Dictionary = ps[i]
		if game == 0:
			p["x"] = clampf(float(p["x"]) + float(p["vx"]) * dt, -TVWorlds.Catch.HALF, TVWorlds.Catch.HALF)
			if float(p["y"]) > 0.0 or float(p["vy"]) > 0.0:
				p["vy"] = float(p["vy"]) - 20.0 * dt
				p["y"] = maxf(0.0, float(p["y"]) + float(p["vy"]) * dt)
		elif bool(p["alive"]):
			p["x"] = clampf(float(p["x"]) + float(p["vx"]) * dt, -TVWorlds.Hop.SIDE, TVWorlds.Hop.SIDE)
			# (how high they are goes with the time, the same for everyone)
			if world is TVWorlds.Hop and gt > 0.0:
				var r := int(p["score"])
				var hop := world as TVWorlds.Hop
				var to := r + (2 if bool(p["big"]) else 1)
				var t0 := float(hop.row(r)["t"])
				var f := clampf((gt - t0) / maxf(0.01, float(hop.row(to)["t"]) - t0), 0.0, 1.0)
				p["y"] = 4.0 * (2.3 if bool(p["big"]) else 0.95) * f * (1.0 - f)
		else:
			p["sink"] = float(p["sink"]) + dt


# ==================================================================== the TV

func _set_world(kind: String) -> void:
	if world_kind == kind and world != null:
		return
	_make_view()
	if world:
		world.queue_free()
	world = {"menu": TVWorlds.Menu, "catch": TVWorlds.Catch, "hop": TVWorlds.Hop}[kind].new()
	world_kind = kind
	vp.add_child(world)
	world.setup(self, cam, env)


func _make_view() -> void:
	if vp != null:
		return
	vp = SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.audio_listener_enable_3d = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	main.vents.hall.add_child(vp)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.80, 0.92)
	env.ambient_light_energy = 0.62
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_curve = 1.0
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.55, 0)
	sun.light_energy = 0.95
	vp.add_child(sun)
	cam = Camera3D.new()
	cam.far = 120.0
	vp.add_child(cam)
	cam.current = true
	hud = GameUI.Canvas.new()
	hud.painter = _paint
	hud.size = Vector2(SIZE)
	vp.add_child(hud)
	main.vents.show_live(false, vp.get_texture())


func _draw_step(dt: float) -> void:
	_glide(dt)
	if screen == MENU:
		_set_world("menu")
	if me != 0 and world is TVWorlds.Catch and screen == PLAY:
		(world as TVWorlds.Catch).land(ps, gt, false)
	draw_dt += dt
	if clock < next_draw or world == null:
		return
	next_draw = clock + DRAW_EVERY
	world.pose(ps, gt, draw_dt, me)
	draw_dt = 0.0
	hud.queue_redraw()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _text(c: Control, s: String, at: Vector2, size: int, color: Color, wide := 0.0, line := 5) -> void:
	var al := HORIZONTAL_ALIGNMENT_CENTER if wide > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	c.draw_string_outline(font, at, s, al, wide if wide > 0.0 else -1.0, size, line, Color(0.06, 0.03, 0.12))
	c.draw_string(font, at, s, al, wide if wide > 0.0 else -1.0, size, color)


## The letter on a round button (A blue, B green, like the controller's).
func _key(c: Control, k: String, at: Vector2) -> void:
	c.draw_circle(at, 8.5, Color(0.06, 0.03, 0.12))
	c.draw_circle(at, 7.0, Color("#2f55e0") if k == "A" else Color("#1c9a56"))
	c.draw_string(font, at + Vector2(-8, 4), k, HORIZONTAL_ALIGNMENT_CENTER, 16, 11, Color.WHITE)


func _paint(c: Control) -> void:
	var w := float(SIZE.x)
	var h := float(SIZE.y)
	var p1: Color = (TVWorlds.COLORS[0] as Color).lightened(0.35)
	var p2: Color = (TVWorlds.COLORS[1] as Color).lightened(0.25)
	match screen:
		MENU:
			_text(c, "PICK A GAME", Vector2(0, 27), 21, Color("#ffd43b"), w)
			for i in range(2):
				var x := 8.0 if i == 0 else w * 0.5 + 8.0
				_text(c, NAMES[i], Vector2(x, 146), 17 if i == game else 13, Color.WHITE if i == game else Color("#a78fd6"), w * 0.5 - 16.0)
			_text(c, HOW[game][0], Vector2(0, 160), 10, Color("#d6c8ff"), w, 4)
			_key(c, "A", Vector2(16, 170))
			_text(c, "PLAY", Vector2(28, 174), 11, Color.WHITE)
			_key(c, "B", Vector2(w - 50, 170))
			_text(c, "STOP", Vector2(w - 38, 174), 11, Color.WHITE)
			var blink := fmod(clock, 1.0) < 0.65
			if int(slots[1]) >= 0:
				_text(c, "2 PLAYERS", Vector2(0, 175), 12, p2, w)
			elif blink:
				_text(c, "PLAYER 2: PRESS A", Vector2(0, 175), 10, p2, w)
		_:
			if game == 0:
				_score(c, 0, p1, 6.0)
				if two:
					_score(c, 1, p2, w - 96.0)
				else:
					for k in range(TVWorlds.HEARTS):
						_heart(c, Vector2(w - 16 - k * 20, 16), k < int(ps[0]["hearts"]))
			else:
				_text(c, ("P1  " if two else "") + str(int(ps[0]["score"])), Vector2(8, 24), 22, p1)
				if two:
					_text(c, "P2  " + str(int(ps[1]["score"])), Vector2(w - 78, 24), 22, p2)
				else:
					_text(c, "BEST " + str(best[1]), Vector2(w - 88, 20), 13, Color("#ffd43b"))
	if screen == COUNT:
		_text(c, str(maxi(1, ceili(-gt))), Vector2(0, 112), 74, Color("#ffd43b"), w, 12)
		_text(c, HOW[game][1], Vector2(0, 146), 13, Color.WHITE, w)
		_text(c, "FIRST TO %d WINS" % TVWorlds.GOAL if two and game == 0 else ("FIRST TO FALL LOSES" if two else HOW[game][0]), Vector2(0, 164), 11, Color("#d6c8ff"), w)
	elif screen == PLAY and gt < 0.8:
		_text(c, "GO!", Vector2(0, 108), 58, Color("#8ce99a"), w, 12)
	elif screen == OVER:
		var t := "DRAW!"
		var col := Color.WHITE
		if winner == 0 or winner == 1:
			t = TVWorlds.NAMES[winner] + " WINS!"
			col = p1 if winner == 0 else p2
		elif winner == 3:
			t = "GAME OVER"
			col = Color("#ff8787")
		_text(c, t, Vector2(0, 84), 32, col, w, 9)
		if winner == 3:
			_text(c, "SCORE %d" % int(ps[0]["score"]) + ("   NEW BEST!" if new_best else "   BEST %d" % int(best[game])), Vector2(0, 112), 17, Color("#ffd43b"), w)
		_key(c, "A", Vector2(w * 0.5 - 62, 146))
		_text(c, "AGAIN", Vector2(w * 0.5 - 50, 150), 12, Color.WHITE)
		_key(c, "B", Vector2(w * 0.5 + 22, 146))
		_text(c, "MENU", Vector2(w * 0.5 + 34, 150), 12, Color.WHITE)
	if clock - joined_at < 2.5 and int(slots[1]) >= 0:
		_text(c, "PLAYER 2 JOINED!", Vector2(0, 60), 22, p2, w, 8)


## PICKLE CATCH: a jar and how many are in it.
func _score(c: Control, i: int, col: Color, x: float) -> void:
	var s := int(ps[i]["score"])
	_text(c, "P%d" % (i + 1) if two else "SCORE", Vector2(x, 14), 11, col)
	_text(c, str(s) + ("/%d" % TVWorlds.GOAL if two else ""), Vector2(x, 36), 23, col)


func _heart(c: Control, at: Vector2, full: bool) -> void:
	for q in [[1.35, Color(0.06, 0.03, 0.12)], [1.0, Color("#ff4d6d") if full else Color("#4a2b4f")]]:
		var k: float = q[0]
		c.draw_circle(at + Vector2(-3.4, -2) * k, 4.2 * k, q[1])
		c.draw_circle(at + Vector2(3.4, -2) * k, 4.2 * k, q[1])
		c.draw_colored_polygon(PackedVector2Array([at + Vector2(-7.4, -0.4) * k, at + Vector2(7.4, -0.4) * k, at + Vector2(0, 8.4) * k]), q[1])


# ==================================================================== sounds

func sound(n: String, gain: float, pitch := 1.0) -> void:
	sounds[n] = int(sounds.get(n, 0)) + 1
	var s: MeshInstance3D = main.vents.tv_screen
	if s != null and is_instance_valid(s):
		sfx._play3d(n, s.global_position, gain, pitch)


func _music_step(dt: float) -> void:
	var want := -60.0
	if on and sfx.enabled and main.vents.tv_screen != null:
		want = linear_to_db(maxf(0.001, 0.30 * sfx.near(main.vents.tv_screen.global_position)))
		if screen == OVER:
			want -= 8.0
	if want > -55.0 and not music.playing:
		music.play()
	music.volume_db = lerpf(music.volume_db, want, minf(1.0, dt * 5.0))
	if want <= -55.0 and music.playing and music.volume_db < -45.0:
		music.stop()
