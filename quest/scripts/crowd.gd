class_name Crowd
extends Node3D
## (build 116) The bots the developer adds: Developer menu (B), Admin tab. The
## number in the box is how many more come when the green button is pressed;
## 0 takes them all away. Everyone in the room has the same ones: the host
## runs them (the developer can also add them in someone else's room).
##
## GPU off: they're like the nine regular shrmonks, with move points, each
## worked out ten times a second.
## GPU on: no move points. A bot looks along the ground (CrowdGround), picks
## where it goes next, and the graphics chip does the rest (CrowdLook): it
## moves and draws them all at once. The others in the room only hear where
## each one sets off to, and their graphics chips do the same.

## GPU on: this many at most; GPU off: each one costs a lot of work
const MOST := 200
const MOST_THINKING := 50
const PKT := 10
const MOVE_BYTES := 15
## this many come in a frame
const COME := 8
## GPU off: how often a second each one is worked out
const RATE := 8.0
const PLANS := 24.0
## ...and at most this many in one frame (a slow game doesn't get slower)
const TURNS := 6
## GPU on: this many pick a new way in a frame, at most
const PICKS := 12
const RUN := 4.5
const NAMES := "Acorn Almond Apricot Basil Bean Berry Blossom Bobbin Boba Bonbon Bouncer Bramble Breezy Brioche Bubbles Bumble Button Cactus Candle Caramel Cashew Cedar Chai Cheddar Cherry Chestnut Chip Chowder Churro Cinder Cinnamon Clover Cobbler Coco Comet Cookie Coral Cosmo Cricket Crinkle Crouton Crumble Crumpet Cupcake Custard Daffodil Daisy Dewdrop Dimple Doodle Dumpling Echo Eclair Ember Falafel Fennel Fern Fiddle Fidget Figgy Flapjack Flicker Flurry Freckle Fritter Frosty Fudge Gadget Ginger Gizmo Glimmer Gnocchi Gumbo Gumdrop Hazel Hiccup Honey Hopper Huckle Icicle Iris Jasper Jelly Jiggle Jingle Juniper Kazoo Kiwi Latte Lemon Lentil Lilac Lolly Lotus Macaroon Mango Maple Marble Marigold Mellow Melon Minty Mittens Mocha Mochi Mosaic Muffin Mustard Nacho Nectar Nettle Nibbles Noodle Nougat Nutmeg Oakley Oatmeal Olive Onion Opal Orbit Pancake Panini Papaya Patches Peaches Peanut Pecan Pepper Pesto Petal Pinecone Pixel Pluto Pogo Polka Popcorn Poppy Popsicle Pretzel Pudding Puddle Puffin Pumpkin Quartz Quiche Quill Radish Raisin Ramen Ravioli Ripple Risotto Rocket Rosemary Rusty Saffron Salsa Scone Scooter Scribble Sesame Sherbet Slipper Smores Smudge Snowball Sorbet Soybean Sparky Speckle Spinach Splash Sprinkle Sprout Spud Squash Squiggle Strudel Sundae Sunny Sushi Taco Taffy Tangelo Tater Teacup Thimble Thistle Tiramisu Toast Toffee Tofu Topaz Truffle Tulip Turnip Twiggy Twinkle Umber Vanilla Velvet Wasabi Whisker Widget Wiggle Willow Wobble Wonton Yarrow Yoyo Zest Ziggy Zinnia Zippy Ziti"

static var _names := PackedStringArray()

var main
var game: Game
var level: Level
var net: Net
var look: CrowdLook
var list: Array[CrowdBot] = []
## the ones taken away again (used for the next ones)
var spare: Array[CrowdBot] = []
## how many there should be (they come a few at a time), and if they're GPU ones
var want := 0
var gpu := false
## in someone else's room: theirs
var puppets := false
var clock := 0.0
## who's whose turn: to be worked out, to be looked at
var turn := 0
var due := 0.0
## the next sound one of them may make (or 50 bots drown out everything else)
var hush := 0.0
## GPU off: how many may look for a new way over the move points now (so many a
## second for all of them)
var plans := 0.0
var at := 0
var from := 0
## for the ones who chase and the ones who run
var prey: Array = []
var hunters: Array = []
var survey_at := 0.0
## near you: looked at every frame
var close: Array[CrowdBot] = []
## the square meters they're going to
var taken := {}
## the ones that set off somewhere else since the room last heard
var moved := {}
var all_at := 0.0
var heard_by := 0
var stats := {"picks": 0, "moves_out": 0, "moves_in": 0, "bytes": 0}


static func name_of(i: int) -> String:
	if _names.is_empty():
		_names = NAMES.split(" ")
	return _names[i % _names.size()]


static func color_of(i: int) -> Color:
	return Color.from_hsv(fposmod(i * 0.618034 + 0.03, 1.0), 0.4 + 0.25 * fposmod(i * 0.377, 1.0), 0.9 + 0.1 * fposmod(i * 0.713, 1.0))


func setup(p_main) -> void:
	name = "Crowd"
	main = p_main
	game = main.game
	level = main.level
	net = main.net


func most() -> int:
	return MOST if gpu else MOST_THINKING


# ========================================================== the Admin tab

## The green button: this many more (0: none of them any more). Says what
## happened, for the tab's bottom line.
func ask(n: int) -> String:
	if net != null and net.mode == Net.JOINED:
		# (the host's game runs them, and checks it's really the developer)
		net.send_event_host({"t": "xb", "n": n})
		return "Asked the host's game for %d more" % n if n > 0 else "Asked the host's game: no more bots"
	return add(n)


func ask_gpu(on: bool) -> String:
	if net != null and net.mode == Net.JOINED:
		net.send_event_host({"t": "xb", "g": 1 if on else 0})
		return "Asked the host's game: GPU " + ("on" if on else "off")
	return set_gpu(on)


func add(n: int) -> String:
	if n <= 0:
		var had := want
		clear()
		return "All %d are gone" % had if had > 0 else "There are none"
	var was := want
	want = clampi(want + n, 0, most())
	game._changed()
	if want == was:
		return "%d is the most" % MOST if gpu else "%d is the most without GPU" % MOST_THINKING
	if want - was < n:
		return ("%d more: %d is the most" if gpu else "%d more: %d is the most without GPU") % [want - was, want]
	return "%d more bots: %d now" % [n, want]


func set_gpu(on: bool) -> String:
	if on == gpu:
		return "GPU is " + ("on" if on else "off")
	if not on and want > MOST_THINKING:
		return "Too many for GPU off: %d is the most" % MOST_THINKING
	gpu = on
	for b in list:
		b.turn(on, clock)
		moved[b.slot] = true
	taken.clear()
	survey_at = 0.0
	game._changed()
	return "GPU on: no move points" if on else "GPU off: they use move points"


func clear() -> void:
	want = 0
	_fewer(0)
	game._changed()


## The host's game: the developer, in our room, pressed something on the
## Admin tab (Net checked that it's the developer).
func host_event(ev: Dictionary) -> void:
	if ev.has("g"):
		set_gpu(int(ev["g"]) == 1)
	if ev.has("n"):
		add(clampi(int(ev["n"]), 0, MOST))


## In someone else's room: as many as there, and the same kind.
func follow(n: int, g: bool) -> void:
	if g != gpu:
		gpu = g
		for b in list:
			b.turn(g, clock)
	want = clampi(n, 0, MOST)


# ============================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	if want == 0 and list.is_empty():
		return
	if list.size() != want:
		_more_or_fewer(now)
	if look.tick(now):
		for b in list:
			look.write(b)
	if list.is_empty():
		return
	for b in close:
		if b.active and b.alive and (gpu or puppets):
			b.refresh(now)
	if puppets:
		_copy(now)
	elif gpu:
		_steer(now)
	else:
		_work_out(dt, now)


func _more_or_fewer(now: float) -> void:
	if list.size() > want:
		_fewer(want)
		return
	if look == null:
		look = CrowdLook.new()
		add_child(look)
		look.setup(MOST)
		look.tick(now)
	var fresh := []
	while list.size() < want and fresh.size() < COME:
		var b: CrowdBot = spare.pop_back() if not spare.is_empty() else null
		if b == null:
			b = CrowdBot.new()
			add_child(b)
		b.born(self, list.size())
		b.gpu = gpu
		b.puppet = puppets
		b.active = true
		b.alive = true
		_as_new(b)
		list.append(b)
		main.bots.append(b)
		b.place_at(level.nav.random_good())
		look.paint(b)
		moved[b.slot] = true
		fresh.append(b)
	look.count(list.size())
	if not puppets:
		game.bots_came(fresh)


static func _as_new(b: CrowdBot) -> void:
	b.it = false
	b.infected = false
	b.ghost = false
	b.score = 0
	b.it_time = 0.0
	b.tags = 0
	b.stun_until = 0.0
	b.immune_until = 0.0
	b.hurt_until = 0.0
	b.out_time = 0.0
	b.out_how = ""
	b.health = Game.MAX_HEALTH
	b.speed_mult = 1.0
	b.looks = ""
	b.armed = false
	b.dizzy = false
	b.swinging = false
	b.intent = "wander"
	b.target = null
	b.see_at = 0.0
	b.heard_at = -1.0
	b.flags = 0


func _fewer(n: int) -> void:
	if list.size() <= n:
		return
	for i in range(list.size() - 1, n - 1, -1):
		var b := list[i]
		b.active = false
		b.target = null
		taken.erase(b.goes_to)
		spare.append(b)
	list.resize(n)
	main.bots.resize(Bot.PROFILES.size() + n)
	close.clear()
	prey.clear()
	hunters.clear()
	survey_at = 0.0
	if look:
		look.count(n)
	for b in main.bots:
		if b.target is CrowdBot and not b.target.active:
			b.target = null
			b.intent = "wander"
	game.bots_left()


## Who's after whom (a few times a second).
func _survey(now: float) -> void:
	if now < survey_at:
		return
	survey_at = now + 0.12
	prey.clear()
	hunters.clear()
	if game.state == "play":
		var all: bool = game.mode()["id"] == "sword"
		for e in game.ents:
			if not e.alive or Game._away(e):
				continue
			if all or not (e.it or e.infected):
				prey.append(e)
			if e.it or e.infected:
				hunters.append(e)
	close.clear()
	var me: Vector3 = main.player.body_pos
	for b in list:
		if absf(b.pos.x - me.x) < 3.5 and absf(b.pos.z - me.z) < 3.5:
			close.append(b)


## GPU off: the ones whose turn it is think, and do the next tenth of a second.
func _work_out(dt: float, now: float) -> void:
	_survey(now)
	var n := list.size()
	due = minf(due + n * RATE * dt, TURNS + 0.99)
	plans = minf(plans + PLANS * dt, 2.0)
	var skill: float = Game.DIFFICULTY[game.difficulty]["skill"] * (1.0 if game.state == "play" else 0.85)
	for i in range(int(due)):
		due -= 1.0
		turn = (turn + 1) % n
		var b := list[turn]
		if not b.active or not b.alive:
			continue
		if now >= b.think_at:
			b.think_at = now + 0.22 + randf() * 0.1
			b.skill = skill
			game._brain(b, now)
		_moods(b, now)
		_apart(b)
		Bot.replans_left = 1 if plans >= 1.0 else 0
		var s: Sfx = main.sfx
		var on := s.enabled
		var i3 := s.i3
		s.enabled = on and _heard(b, now)
		b.live(now, 1.0 / RATE)
		s.enabled = on
		if s.i3 != i3:
			hush = now + 0.1
		if plans >= 1.0 and Bot.replans_left == 0:
			plans -= 1.0
		_touch(b, now)


## Near enough to hear, and not all of them at once.
func _heard(b: CrowdBot, now: float) -> bool:
	return now >= hush and b.pos.distance_squared_to(main.player.body_pos) < 144.0


## Not on top of each other.
func _apart(b: CrowdBot) -> void:
	for o in main.bots:
		if o == b or not o.active or not o.alive:
			continue
		var d: Vector3 = o.pos - b.pos
		if absf(d.x) < 0.72 and absf(d.z) < 0.72 and absf(d.y) < 0.72:
			var l := d.length()
			if l < 0.72 and l > 0.001:
				b.pos -= Vector3(d.x, 0, d.z) / l * (0.72 - l) * 0.5


## Dizzy or not, swinging its sword or not.
func _moods(b: CrowdBot, now: float) -> void:
	var z := now < b.stun_until
	var s := now < b.swing_until
	if z != b.dizzy:
		if not z:
			# (it stays turned the way it was spinning last)
			b.stand(now, 0.05)
			b.see_at = minf(b.see_at, now)
		elif gpu and not puppets and (now >= b.t1 or b.lift < 0.01):
			b.stand(now, maxf(b.stun_until - now, 0.05)) # (not one that's flying: that lands first)
		b.dizzy = z
		moved[b.slot] = true
		b.dress()
	if s != b.swinging:
		b.swinging = s
		b.dress()


## Tags, spores and orbs: what it touches right now.
func _touch(b: CrowdBot, now: float) -> void:
	if game.state != "play":
		return
	var t = b.target
	if b.intent == "chase" and t != null and is_instance_valid(t) and t.alive and now >= b.stun_until and game._touching(b, t):
		game._touch_pair(b, t, now)
	if game.has_orbs():
		for i in range(Game.ORB_COUNT):
			if game.orb_active[i] == 1 and game.orb_pos[i].distance_squared_to(b.pos) < 0.49:
				game._collect(i, b, now)


# ========================================================== GPU: no move points

func _steer(now: float) -> void:
	_survey(now)
	var n := list.size()
	var left := PICKS
	from = (from + 1) % n
	for i in range(n):
		var b := list[(from + i) % n]
		if not b.active or not b.alive:
			continue
		if now < b.stun_until or b.dizzy or b.armed:
			_moods(b, now)
			if b.dizzy:
				continue
		if now >= b.see_at and left > 0:
			left -= 1
			_pick(b, now)
	for i in range(ceili(n / 6.0)):
		at = (at + 1) % n
		var b := list[at]
		if b.active and b.alive:
			b.refresh(now)
			_touch(b, now)


## Where to next? It looks at the ground around it.
func _pick(b: CrowdBot, now: float) -> void:
	stats["picks"] += 1
	b.refresh(now)
	b.skill = Game.DIFFICULTY[game.difficulty]["skill"] * (1.0 if game.state == "play" else 0.85)
	if not CrowdGround.can(b.pos.x, b.pos.z) and CrowdGround.free_way(b.pos.x, b.pos.z, sin(b.facing), cos(b.facing), 0.6) < 0.3:
		# (something put it where it can't stand: back onto the ground)
		var s := CrowdGround.near_spot(b.pos.x, b.pos.z)
		_send(b, s.x, s.z, now, maxf(0.15, Vector2(s.x - b.pos.x, s.z - b.pos.z).length() / RUN), 0, 0.25)
		b.see_at = b.t1
		return
	_mind(b, now)
	var run := RUN * b.skill * b.speed_mult * b.personal
	match b.intent:
		"chase":
			var tp: Vector3 = b.target.body_pos
			var tv: Vector3 = b.target.vel
			_toward(b, now, tp.x + tv.x * 0.25, tp.z + tv.z * 0.25, run, 0.34, true)
		"orb":
			var o: Vector3 = game.orb_pos[b.orb]
			_toward(b, now, o.x, o.z, run, 0.6, false)
		"flee":
			_from(b, now, b.target.body_pos, run)
		"up":
			_up(b, now, run)
		_:
			# (still on its way, and nothing's wrong: keep going)
			if now < b.t1 - 0.05 and b.lift < 0.01:
				b.see_at = minf(b.t1, now + 0.4)
			else:
				_stroll(b, now, run * 0.72)
				b.see_at = b.t1 if game.state != "play" else minf(b.t1, now + 0.4)


## What it wants right now, by the round's rules.
func _mind(b: CrowdBot, now: float) -> void:
	b.intent = "wander"
	b.target = null
	b.orb = -1
	if game.state != "play":
		return
	var m: String = game.mode()["id"]
	if m == "lava" or (m == "combined" and game.dry_time(b.pos.y) < 20.0):
		b.intent = "up"
		return
	if m == "sword" or b.it or b.infected:
		var t = _nearest(b, prey, now, 60.0)
		if t != null:
			b.intent = "chase"
			b.target = t
			return
	elif m != "orbs":
		var t = _nearest(b, hunters, now, 6.0)
		if t != null:
			b.intent = "flee"
			b.target = t
			return
	if game.has_orbs():
		var bd := 1e9
		for i in range(Game.ORB_COUNT):
			if game.orb_active[i] == 0:
				continue
			var o: Vector3 = game.orb_pos[i]
			var d := Vector2(o.x - b.pos.x, o.z - b.pos.z).length_squared()
			# (only the ones it can reach from the ground; not all of them after one)
			if d < bd and o.y - CrowdGround.height(o.x, o.z) < 1.0 and CrowdGround.can(o.x, o.z) and (b.slot + i) % 3 != 0:
				bd = d
				b.orb = i
		if b.orb >= 0:
			b.intent = "orb"


func _nearest(b: CrowdBot, from_list: Array, now: float, far: float):
	var best = null
	var bd := far * far
	var p := b.pos
	for e in from_list:
		if e == b or not e.alive or now < e.immune_until:
			continue
		var q: Vector3 = e.body_pos
		var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
		if absf(q.y - p.y) > 1.7:
			d += 900.0 # (up a tree: only if there's nobody else)
		if d < bd:
			bd = d
			best = e
	return best


## On its way to x, z on the ground, and the room hears of it.
func _send(b: CrowdBot, x: float, z: float, now: float, seconds: float, way := 0, lift := 0.0) -> void:
	if not main.devmenu.objects.states.is_empty():
		# (the developer moved things on the map: the ground's picture doesn't
		# know about those, so it feels its way too)
		var a := Vector3(b.pos.x, CrowdGround.height(b.pos.x, b.pos.z) + Bot.BOT_R + 0.06, b.pos.z)
		var c := Vector3(x, CrowdGround.height(x, z) + Bot.BOT_R + 0.06, z)
		var l := a.distance_to(c)
		if l > 0.05:
			var mid := (a + c) * 0.5
			if level.phys.sphere_cast(level.phys.gather(mid.x, mid.y, mid.z, l * 0.5 + 0.5), a, c, 0.3):
				var k := clampf((a.distance_to(level.phys.res_pos) - 0.15) / l, 0.0, 1.0)
				x = lerpf(a.x, c.x, k)
				z = lerpf(a.z, c.z, k)
				seconds = maxf(seconds * k, 0.15)
				b.side = -b.side
	if now >= b.t1 and b.vel.length_squared() < 0.1:
		way |= CrowdLook.F_SETS_OFF
	b.go(Vector3(x, 0, z), now, seconds, way | CrowdLook.F_GROUND, lift)
	moved[b.slot] = true


func _toward(b: CrowdBot, now: float, x: float, z: float, run: float, again: float, catches: bool) -> void:
	var p := b.pos
	var dx := x - p.x
	var dz := z - p.z
	var d := sqrt(dx * dx + dz * dz)
	if d < 0.08:
		b.stand(now, 0.2)
		moved[b.slot] = true
		b.see_at = now + 0.2
		return
	dx /= d
	dz /= d
	var step := run * again * 1.35
	var free := CrowdGround.free_way(p.x, p.z, dx, dz, minf(d, 6.0) + 0.3)
	if free >= minf(d, 6.0) - 0.5:
		var reach := CrowdLook.F_REACH if catches and d < 2.4 else 0
		if catches and d < 2.6 and d > 0.9 and now > b.lunge_at:
			# close enough: it leaps at them
			b.lunge_at = now + 1.1 + randf() * 0.8
			var l := minf(d + 0.3, maxf(free, 0.4))
			_send(b, p.x + dx * l, p.z + dz * l, now, l / (run * 1.45), reach, 0.4)
			b.see_at = b.t1
			if _heard(b, now):
				hush = now + 0.15
				b._chirp(now, 1.35)
			return
		var l := clampf(d, 0.1, step)
		_send(b, p.x + dx * l, p.z + dz * l, now, l / run, reach)
		b.see_at = now + minf(again, l / run)
		return
	# something's in the way: round it, the way it's already going round
	for a: float in [0.45, 0.9, 1.35, 1.8, 2.3]:
		for s: float in [b.side, -b.side]:
			var c := cos(a * s)
			var n := sin(a * s)
			var ex := dx * c - dz * n
			var ez := dx * n + dz * c
			var f := CrowdGround.free_way(p.x, p.z, ex, ez, 2.6)
			if f >= 1.2:
				b.side = s
				var l := minf(f - 0.2, maxf(step, 1.3))
				_send(b, p.x + ex * l, p.z + ez * l, now, l / run)
				b.see_at = now + l / run * 0.8
				return
	_stroll(b, now, run)
	b.see_at = b.t1


## Away from someone: of all the ways, the one that ends the furthest off.
func _from(b: CrowdBot, now: float, t: Vector3, run: float) -> void:
	var p := b.pos
	var best := -1e9
	var bx := 0.0
	var bz := 0.0
	var bf := 0.0
	var a0 := atan2(p.x - t.x, p.z - t.z)
	for k in range(9):
		var a := a0 + (k - 4) * 0.5
		var ex := sin(a)
		var ez := cos(a)
		var f := CrowdGround.free_way(p.x, p.z, ex, ez, 4.5)
		var qx := p.x + ex * f - t.x
		var qz := p.z + ez * f - t.z
		var s := sqrt(qx * qx + qz * qz) + minf(f, 2.0) * 0.6 - absf(wrapf(a - b.facing, -PI, PI)) * 0.25
		if s > best:
			best = s
			bx = ex
			bz = ez
			bf = f
	if bf < 0.35:
		_stroll(b, now, run)
		b.see_at = minf(b.t1, now + 0.3)
		return
	var l := minf(maxf(bf - 0.15, 0.3), run * 0.62)
	_send(b, p.x + bx * l, p.z + bz * l, now, l / run)
	b.see_at = now + minf(0.42, l / run)


## The lava comes: the highest place it sees.
func _up(b: CrowdBot, now: float, run: float) -> void:
	var p := b.pos
	var best := p.y + 0.12
	var bx := 0.0
	var bz := 0.0
	for k in range(12):
		var a := b.facing + k * TAU / 12.0
		var ex := sin(a)
		var ez := cos(a)
		var f := CrowdGround.free_way(p.x, p.z, ex, ez, 6.0)
		var d := 0.8
		while d <= f:
			var y := CrowdGround.height(p.x + ex * d, p.z + ez * d) + Bot.BOT_R
			if y > best + 0.03:
				best = y
				bx = ex * d
				bz = ez * d
			d += 0.5
	if bx == 0.0 and bz == 0.0:
		if p.y > 0.75:
			b.stand(now, 0.6)
			moved[b.slot] = true
			b.see_at = now + 0.6
			return
		_stroll(b, now, run)
		b.see_at = b.t1
		return
	_send(b, p.x + bx, p.z + bz, now, Vector2(bx, bz).length() / run, CrowdLook.F_STOPS)
	b.see_at = b.t1


## Just walking about: some way ahead that's free, not where another one goes.
func _stroll(b: CrowdBot, now: float, run: float) -> void:
	var p := b.pos
	if game.state != "play" and randf() < 0.13 and now >= b.t1:
		b.stand(now, randf_range(0.7, 2.4))
		moved[b.slot] = true
		return
	var best := 0.0
	var ba := b.facing
	for k in range(5):
		var a := b.facing + randf_range(-0.9, 0.9) * (1.0 + k * 0.6)
		var f := CrowdGround.free_way(p.x, p.z, sin(a), cos(a), randf_range(3.0, 8.5))
		var l := maxf(f - 0.2, 0.0)
		if taken.get(Vector2i(floori(p.x + sin(a) * l), floori(p.z + cos(a) * l)), b.slot) != b.slot:
			f *= 0.4
		if f > best:
			best = f
			ba = a
	if best < 1.3:
		for k in range(8):
			var a := k * TAU / 8.0 + randf() * 0.7
			var f := CrowdGround.free_way(p.x, p.z, sin(a), cos(a), 6.0)
			if f > best:
				best = f
				ba = a
	if best < 0.35:
		b.stand(now, 0.5)
		moved[b.slot] = true
		return
	var l := maxf(best - 0.2, 0.3)
	var x := p.x + sin(ba) * l
	var z := p.z + cos(ba) * l
	taken.erase(b.goes_to)
	b.goes_to = Vector2i(floori(x), floori(z))
	taken[b.goes_to] = b.slot
	_send(b, x, z, now, l / run)


# =============================================================== the room

## Someone else's room: the host runs them, here they only go where it says.
func _copy(now: float) -> void:
	var n := list.size()
	_survey(now)
	for b in list:
		if now < b.stun_until or b.dizzy or b.armed:
			_moods(b, now)
	for i in range(ceili(n / 6.0)):
		at = (at + 1) % n
		var b := list[at]
		if b.active and b.alive:
			b.refresh(now)


## Hosting, GPU on: who set off where since the last time (and now and then,
## or for someone new, all of them).
func send_moves(now: float) -> void:
	if not gpu or list.is_empty():
		moved.clear()
		return
	var who := net.players.size() * 100 + net.watchers.size()
	if who != heard_by or now >= all_at:
		heard_by = who
		all_at = now + 4.0
		for b in list:
			moved[b.slot] = true
	if moved.is_empty():
		return
	var pkt := PackedByteArray()
	var n := 0
	pkt.resize(2 + moved.size() * MOVE_BYTES)
	pkt[0] = PKT
	var o := 2
	for i in moved:
		if i >= list.size():
			continue
		var b := list[i]
		if (b.way & CrowdLook.F_GROUND) == 0:
			continue
		pkt[o] = i
		pkt.encode_u16(o + 1, b.way)
		pkt.encode_s16(o + 3, roundi(b.from_p.x * 200.0))
		pkt.encode_s16(o + 5, roundi(b.from_p.z * 200.0))
		pkt.encode_s16(o + 7, roundi(b.to_p.x * 200.0))
		pkt.encode_s16(o + 9, roundi(b.to_p.z * 200.0))
		pkt.encode_u16(o + 11, clampi(roundi((b.t1 - b.t0) * 1000.0), 1, 65535))
		pkt[o + 13] = clampi(roundi((now - b.t0) * 50.0), 0, 255)
		pkt[o + 14] = clampi(roundi(b.lift * 50.0), 0, 255)
		o += MOVE_BYTES
		n += 1
	moved.clear()
	if n == 0:
		return
	pkt[1] = n
	pkt.resize(o)
	stats["moves_out"] += n
	stats["bytes"] += pkt.size()
	net.send_all(pkt, true)


## In someone else's room: where they set off to.
func take_moves(pkt: PackedByteArray, now: float) -> void:
	var o := 2
	for k in range(pkt[1]):
		if o + MOVE_BYTES > pkt.size():
			return
		var i := pkt[o]
		if i < list.size() and gpu:
			stats["moves_in"] += 1
			var b := list[i]
			var fx := pkt.decode_s16(o + 3) / 200.0
			var fz := pkt.decode_s16(o + 5) / 200.0
			var tx := pkt.decode_s16(o + 7) / 200.0
			var tz := pkt.decode_s16(o + 9) / 200.0
			var secs := pkt.decode_u16(o + 11) / 1000.0
			var age := pkt[o + 13] / 50.0
			var w := pkt.decode_u16(o + 1)
			var kk := clampf(age / secs, 0.0, 1.0)
			var here := b.where(now)
			var there := Vector3(lerpf(fx, tx, kk), 0, lerpf(fz, tz, kk))
			if b.heard_at < 0.0 or Vector2(here.x - there.x, here.z - there.z).length() > 2.5:
				b.facing = atan2(tx - fx, tz - fz)
				b.appear(there, now, CrowdLook.F_GROUND)
			b.heard_at = now
			var left := maxf(secs - age, 0.03)
			# (a little further than it goes: the next word of it may come late)
			var d := Vector2(tx - fx, tz - fz)
			if d.length() > 0.3 and pkt[o + 14] == 0 and (w & CrowdLook.F_STOPS) == 0:
				d = d / secs * 0.1
				tx += d.x
				tz += d.y
				left += 0.1
			b.go(Vector3(tx, 0, tz), now, left, w, pkt[o + 14] / 50.0)
		o += MOVE_BYTES


## Into a room, out of one (the added bots stay behind), or hosting one.
func room_changed(joined: bool) -> void:
	want = 0
	_fewer(0)
	gpu = false
	puppets = joined
	moved.clear()
	heard_by = 0


## The snapshot's short word about each: a letter for IT, spores, alive (and
## "-" for one who isn't in the round).
func short() -> String:
	var s := ""
	for b in list:
		s += char(65 + ((1 if b.it else 0) | (2 if b.infected else 0) | (4 if b.alive else 0)))
	return s


func take_short(s: String, horror: bool) -> Array:
	var out := []
	for i in range(mini(s.length(), list.size())):
		var b := list[i]
		var f := s.unicode_at(i) - 65
		var it := (f & 1) != 0
		var inf := (f & 2) != 0
		var alive := (f & 4) != 0
		if it != b.it or inf != b.infected:
			b.it = it
			b.infected = inf
			b.set_status_look("it" if it else (("monster" if horror else "infected") if inf else ""))
		if alive != b.alive:
			b.set_alive(alive)
		out.append(b)
	return out
