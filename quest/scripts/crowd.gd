class_name Crowd
extends Node3D
## (build 116) The bots the developer adds: Developer menu (B), Admin tab. The
## number in the box is how many more come when the green button is pressed;
## 0 takes them all away. Everyone in the room has the same ones: the host
## runs them (the developer can also add them in someone else's room).
##
## GPU on: no move points. A bot looks along the ground (CrowdGround), picks
## where it goes next, and the graphics chip does the rest (CrowdLook): it
## moves and draws them all at once. The others in the room only hear where
## each one sets off to, and their graphics chips do the same.
## GPU off: they use the move points. The first 30 are like the nine regular
## shrmonks, each worked out eight times a second; the ones after them go from
## move point to move point (CrowdBot.rails), and the graphics chip moves them
## along.
##
## (build 117) There's no limit. So that the game doesn't get slower and
## slower, the work in a frame stays about the same however many there are:
## they take turns (see), a bot nobody had time for goes back and forth until
## it's its turn, and who's near whom is looked up in squares of the map (near)
## instead of asking all of them.

## GPU off: this many with all their physics
const THINKERS := 30
## what the room hears: 10 for the first 200 GPU ones (friends who still have
## build 116 know only those), 11 for all others
const PKT := 10
const PKT2 := 11
const OLD_MOST := 200
const MOVE_BYTES := 15
const MOVE2_BYTES := 19
const MOVES_A_TIME := 260
## new ones come as fast as this many microseconds a frame allow
const COME_US := 2400
## so many pick a new way in a frame, and no longer than this
const PICKS := 24
const PICK_US := 1500
## GPU off: how often a second each of the first 30 is worked out
const RATE := 8.0
const PLANS := 24.0
## ...and at most this many in one frame (a slow game doesn't get slower)
const TURNS := 6
const RUN := 4.5
## the map's squares (near)
const SQUARE := 3.0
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
## GPU off: whose turn it is to be worked out
var turn := 0
var due := 0.0
## the next sound one of them may make (or 50 bots drown out everything else)
var hush := 0.0
## GPU off: how many may look for a new way over the move points now (so many a
## second for all of them)
var plans := 0.0
## whose turn is when (twentieths of a second), and who's waiting: the ones who
## chase or run away, the ones near you, and the others
var wheel := {}
var wheel_at := -1
var lanes := [[], [], []]
var heads := [0, 0, 0]
## which of the three goes first, pick by pick (if there's nobody: another one)
const ORDER := [0, 1, 0, 2]
## the square meters they're going to
var taken := {}
## the map's squares, and who's in each (or on a way through it)
var squares := {}
var marks := 0
## the round's count: in it, with spores, who's IT, dizzy, after someone
var alive_n := 0
var spores_n := 0
var looks := PackedByteArray()
var its := {}
var dazed := {}
var chasing := {}
var chase_i := 0
var sweep_i := 0
## the ones that set off somewhere else since the room last heard
var moved := {}
var heard_by := 0
## someone came in: tell the first 200 again then; who asked for all of them,
## and how far we are; and when to ask the host ourselves
var again := []
var telling := {}
var ask_at := 0.0
## what the host last said about all of them
var said := PackedByteArray()
var stats := {"picks": 0, "moves_out": 0, "moves_in": 0, "bytes": 0}


static func names_count() -> int:
	if _names.is_empty():
		_names = NAMES.split(" ")
	return _names.size()


## (after the last name they start over, with a number)
static func name_of(i: int) -> String:
	var n := names_count()
	return _names[i % n] + ("" if i < n else " %d" % (i / n + 1))


static func color_of(i: int) -> Color:
	return Color.from_hsv(fposmod(i * 0.618034 + 0.03, 1.0), 0.4 + 0.25 * fposmod(i * 0.377, 1.0), 0.9 + 0.1 * fposmod(i * 0.713, 1.0))


func setup(p_main) -> void:
	name = "Crowd"
	main = p_main
	game = main.game
	level = main.level
	net = main.net
	game.crowd = self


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
		var had := list.size()
		clear()
		return "All %d are gone" % had if had > 0 else "There are none"
	want += n
	game._changed()
	return "%d more are coming: %d in all" % [n, want]


func set_gpu(on: bool) -> String:
	if on == gpu:
		return "GPU is " + ("on" if on else "off")
	gpu = on
	_forget_turns()
	for b in list:
		b.turn(on, clock)
		moved[b.slot] = true
	taken.clear()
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
		add(maxi(int(ev["n"]), 0))


## In someone else's room: as many as there, and the same kind.
func follow(n: int, g: bool) -> void:
	if g != gpu:
		gpu = g
		for b in list:
			b.turn(g, clock)
	want = maxi(n, 0)


# ============================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	if want == 0 and list.is_empty():
		return
	if list.size() != want:
		_more_or_fewer(now)
	if list.is_empty():
		return
	if look.tick(now):
		for b in list:
			look.write(b)
	look.sort(self, main.camera.global_position, now)
	if game.state == "play":
		for b: CrowdBot in its.values():
			if b.alive:
				b.it_time += dt
	_moods(now)
	if puppets:
		_ask(now)
		return
	if not gpu:
		_work_out(dt, now)
	_steer(now)
	_chases(now)
	_sweep(now)


func _more_or_fewer(now: float) -> void:
	if list.size() > want:
		_fewer(want)
		return
	if look == null:
		look = CrowdLook.new()
		add_child(look)
		look.setup()
		look.tick(now)
	var fresh := []
	var stop := Time.get_ticks_usec() + COME_US
	while list.size() < want and (fresh.is_empty() or Time.get_ticks_usec() < stop):
		var b: CrowdBot = spare.pop_back() if not spare.is_empty() else null
		if b == null:
			b = CrowdBot.new()
			add_child(b)
		b.born(self, list.size())
		b.gpu = gpu
		b.puppet = puppets
		_as_new(b)
		list.append(b)
		looks.append(0)
		b.active = true
		b.alive = true
		main.bots.append(b)
		b.place_at(level.nav.random_good())
		look.put(b, 1)
		moved[b.slot] = true
		fresh.append(b)
		if not puppets:
			# (off right away, not when it's its turn: that can take a while)
			if gpu:
				_quick(b, now)
			elif b.rails():
				_pick(b, now)
	if puppets:
		ask_at = now + 0.3
	else:
		game.bots_came(fresh)


static func _as_new(b: CrowdBot) -> void:
	b.counts = 0
	b.squares.clear()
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
	b.orb = -1
	b.node = -1
	b.node_was = -1
	b.see_at = 0.0
	b.heard_at = -1.0
	b.fresh_at = -1.0
	b.flags = 0


func _fewer(n: int) -> void:
	if list.size() <= n:
		return
	for i in range(list.size() - 1, n - 1, -1):
		var b := list[i]
		b.active = false
		b.target = null
		_unfile(b)
		if n > 0:
			look.take(b)
			taken.erase(b.goes_to)
			its.erase(i)
			dazed.erase(i)
			chasing.erase(i)
			count(b)
		if spare.size() < 300:
			spare.append(b)
		else:
			b.queue_free()
	list.resize(n)
	looks.resize(n)
	main.bots.resize(Bot.PROFILES.size() + n)
	if n == 0:
		_forget_turns()
		for d in [taken, squares, its, dazed, chasing, moved]:
			d.clear()
		alive_n = 0
		spores_n = 0
		said.clear()
		if look:
			look.empty()
	for b in main.bots:
		if b is CrowdBot and b.slot >= 300:
			break
		if b.target is CrowdBot and not b.target.active:
			b.target = null
			b.intent = "wander"
	game.bots_left()


## What the round did to one of them: IT, spores, out, dizzy.
func count(b: CrowdBot) -> void:
	var a := b.active and b.alive
	var c := (1 if a else 0) | (2 if a and b.infected else 0)
	if c != b.counts:
		alive_n += (c & 1) - (b.counts & 1)
		spores_n += (c >> 1) - (b.counts >> 1)
		b.counts = c
	var f := (1 if b.it else 0) | (2 if b.infected else 0) | (4 if b.alive else 0)
	if looks[b.slot] != f:
		looks[b.slot] = f
		if b.it:
			its[b.slot] = b
		else:
			its.erase(b.slot)
	if b.stun_until > clock:
		dazed[b.slot] = b


# =========================================================== who's near whom

static func _sq(ix: int, iz: int) -> int:
	return (ix + 4096) * 8192 + iz + 4096


func _unfile(b: CrowdBot) -> void:
	for k in b.squares:
		var l = squares.get(k)
		if l != null:
			l.erase(b.slot)
	b.squares.clear()


## The squares its way goes through.
func file(b: CrowdBot) -> void:
	_unfile(b)
	var d := b.to_p - b.from_p
	var n := ceili(maxf(absf(d.x), absf(d.z)) / (SQUARE * 0.9))
	var last := -1
	for i in range(n + 1):
		var t := float(i) / maxi(n, 1)
		var k := _sq(floori((b.from_p.x + d.x * t) / SQUARE), floori((b.from_p.z + d.z * t) / SQUARE))
		if k == last:
			continue
		last = k
		b.squares.append(k)
		var l = squares.get(k)
		if l == null:
			squares[k] = [b.slot]
		else:
			l.append(b.slot)


## Everyone in the nine squares around a place, or on a way through them (some
## of them more than once).
func in_squares(p: Vector3) -> Array:
	var out := []
	var ci := floori(p.x / SQUARE)
	var cj := floori(p.z / SQUARE)
	for ix in range(ci - 1, ci + 2):
		for iz in range(cj - 1, cj + 2):
			var l = squares.get(_sq(ix, iz))
			if l != null:
				out.append_array(l)
	return out


## The ones within r meters of a place right now (looked at closely, so it's
## exactly where they are; at most this many).
func near(p: Vector3, r: float, most := 40) -> Array:
	var out := []
	marks += 1
	var r2 := r * r
	for ix in range(floori((p.x - r) / SQUARE), floori((p.x + r) / SQUARE) + 1):
		for iz in range(floori((p.z - r) / SQUARE), floori((p.z + r) / SQUARE) + 1):
			var l = squares.get(_sq(ix, iz))
			if l == null or l.is_empty():
				continue
			var n: int = l.size()
			var o := randi() % n if n > 80 else 0
			for i in range(mini(n, 80)):
				var b := list[l[(o + i) % n]]
				if b.mark == marks:
					continue
				b.mark = marks
				if b.active and b.alive and b.where(clock).distance_squared_to(p) < r2:
					b.refresh(clock)
					out.append(b)
					if out.size() >= most:
						return out
	return out


## The nearest one to chase (it has no spores and isn't IT), or to run from.
func _nearest(b: CrowdBot, hunter: bool, now: float, far: float):
	var best = null
	var bd := far * far
	var p := b.pos
	var all: bool = game.mode()["id"] == "sword" # (everyone against everyone)
	for e in game.firsts():
		if not e.alive or now < e.immune_until or Game._away(e) or (not all and (e.it or e.infected) != hunter):
			continue
		var d := _how_far(p, e.body_pos)
		if d < bd:
			bd = d
			best = e
	marks += 1
	b.mark = marks
	var ci := floori(p.x / SQUARE)
	var cj := floori(p.z / SQUARE)
	var looked := 0
	for r in range(5):
		if (r - 1) * SQUARE > far or (r > 1 and bd < (r - 1) * SQUARE * (r - 1) * SQUARE) or looked > 70:
			break
		for ix in range(ci - r, ci + r + 1):
			for iz in (range(cj - r, cj + r + 1) if absi(ix - ci) == r else [cj - r, cj + r]):
				var l = squares.get(_sq(ix, iz))
				if l == null or l.is_empty():
					continue
				var n: int = l.size()
				var o := randi() % n if n > 24 else 0
				for i in range(mini(n, 24)):
					var e := list[l[(o + i) % n]]
					if e.mark == marks:
						continue
					e.mark = marks
					if not e.active or not e.alive or now < e.immune_until or (not all and (e.it or e.infected) != hunter):
						continue
					looked += 1
					var d := _how_far(p, e.where(now))
					if d < bd:
						bd = d
						best = e
	if best == null and not hunter and far > 20.0:
		# (nobody around: someone anywhere)
		for i in range(16):
			var e := list[randi() % list.size()]
			if e != b and e.active and e.alive and now >= e.immune_until and (all or not (e.it or e.infected)):
				var d := _how_far(p, e.where(now))
				if d < bd:
					bd = d
					best = e
	return best


static func _how_far(p: Vector3, q: Vector3) -> float:
	# (up a tree: only if there's nobody else)
	return (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z) + (900.0 if absf(q.y - p.y) > 1.7 else 0.0)


# ============================================================ GPU off: the first 30

func _work_out(dt: float, now: float) -> void:
	var n := mini(list.size(), THINKERS)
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
			if b.intent == "chase":
				chasing[b.slot] = b
		_apart(b)
		# (the ones who chase are a little faster)
		b.speed_mult = 1.12 if b.it or b.infected else 1.0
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
		_orbs(b, now)


## Near enough to hear, and not all of them at once.
func _heard(b: CrowdBot, now: float) -> bool:
	return now >= hush and b.pos.distance_squared_to(main.player.body_pos) < 144.0


## Not on top of each other.
func _apart(b: CrowdBot) -> void:
	for o in main.bots:
		if o is CrowdBot and o.slot >= THINKERS:
			break
		if o == b or not o.active or not o.alive:
			continue
		var d: Vector3 = o.pos - b.pos
		if absf(d.x) < 0.72 and absf(d.z) < 0.72 and absf(d.y) < 0.72:
			var l := d.length()
			if l < 0.72 and l > 0.001:
				b.pos -= Vector3(d.x, 0, d.z) / l * (0.72 - l) * 0.5


# ================================================================ the rounds

## Dizzy or not, swinging its sword or not.
func _moods(now: float) -> void:
	if dazed.is_empty():
		return
	for b: CrowdBot in dazed.values():
		var z := now < b.stun_until
		var s := now < b.swing_until
		if z != b.dizzy:
			if not z:
				# (it stays turned the way it was spinning last)
				b.stand(now, 0.05)
				see(b, now)
			elif not puppets and (gpu or b.rails()) and (now >= b.t1 or b.lift < 0.01):
				b.stand(now, maxf(b.stun_until - now, 0.05)) # (not one that's flying: that lands first)
			b.dizzy = z
			moved[b.slot] = true
			b.dress()
		if s != b.swinging:
			b.swinging = s
			b.dress()
		if not z and not s:
			dazed.erase(b.slot)


## The ones after someone (or after an orb): are they there? A part of them
## each frame.
func _chases(now: float) -> void:
	if chasing.is_empty():
		return
	if game.state != "play":
		chasing.clear()
		return
	var l := chasing.values()
	for i in range(mini(l.size(), 24)):
		chase_i = (chase_i + 1) % l.size()
		var b: CrowdBot = l[chase_i]
		var t = b.target
		if not b.active or not b.alive or (b.intent != "chase" and b.intent != "orb"):
			chasing.erase(b.slot)
			continue
		if b.intent == "orb":
			_orbs(b, now)
			continue
		if t == null or not is_instance_valid(t) or not t.alive:
			chasing.erase(b.slot)
			if b.gpu or b.rails():
				see(b, now)
			continue
		if now < b.stun_until:
			continue
		b.refresh(now)
		if t is CrowdBot:
			t.refresh(now)
		if b.pos.distance_squared_to(t.body_pos) > 9.0:
			continue
		if game.mode()["id"] == "sword":
			if game.bot_swings(b, now):
				dazed[b.slot] = b
		elif game._touching(b, t):
			game._touch_pair(b, t, now)


func _orbs(b: CrowdBot, now: float) -> void:
	if game.state != "play" or not game.has_orbs():
		return
	var p := b.pos if not (b.gpu or b.rails()) else b.where(now)
	for i in range(Game.ORB_COUNT):
		if game.orb_active[i] == 1 and game.orb_pos[i].distance_squared_to(p) < 0.49:
			game._collect(i, b, now)
			if b.gpu or b.rails():
				see(b, now)


## The lava: has it reached one of them? Some of them each frame.
func _sweep(now: float) -> void:
	if game.state != "play" or not game.has_lava() or game.lava_y < -1.0:
		return
	var n := list.size()
	var melted := 0
	for i in range(mini(n, clampi(n / 20, 12, 80))):
		sweep_i = (sweep_i + 1) % n
		var b := list[sweep_i]
		if not b.active or not b.alive:
			continue
		if (b.pos if not (b.gpu or b.rails()) else b.where(now)).y - 0.12 < game.lava_y:
			b.refresh(now)
			melted += 1
			if melted <= 2:
				game._melt(b)
			else:
				# (not everyone with a splash and a hiss: that's a lot at once)
				game._knock_out(b, "frozen" if level.xmas else "melted")
			if melted >= 8 or game.state != "play":
				return


# ========================================================== whose turn it is

## It picks a new way then (or as soon as there's time after that).
func see(b: CrowdBot, t: float) -> void:
	if puppets or not (b.gpu or b.rails()):
		return # (the host says where, or it thinks for itself: _work_out)
	b.see_at = t
	b.ticket = (b.ticket + 1) & 4095
	if wheel_at < 0:
		wheel_at = int(clock * 20.0)
	var k := maxi(ceili(t * 20.0), wheel_at)
	var a = wheel.get(k)
	if a == null:
		wheel[k] = [b.slot * 4096 + b.ticket]
	else:
		a.append(b.slot * 4096 + b.ticket)


func _forget_turns() -> void:
	wheel.clear()
	wheel_at = -1
	lanes = [[], [], []]
	heads = [0, 0, 0]


func _steer(now: float) -> void:
	if wheel_at < 0:
		return
	var upto := int(now * 20.0)
	var me: Vector3 = main.player.body_pos
	while wheel_at <= upto:
		var a = wheel.get(wheel_at)
		if a != null:
			for e: int in a:
				var i := e >> 12
				if i < list.size() and list[i].ticket == (e & 4095):
					var b := list[i]
					var lane := 2
					if b.intent == "chase" or b.intent == "flee" or b.it or b.infected:
						lane = 0
					elif absf(b.to_p.x - me.x) < 8.0 and absf(b.to_p.z - me.z) < 8.0:
						lane = 1
					(lanes[lane] as Array).append(e)
			wheel.erase(wheel_at)
		wheel_at += 1
	var stop := Time.get_ticks_usec() + PICK_US
	for k in range(PICKS):
		var first: int = ORDER[k % 4]
		var b := _next(first)
		for o in range(3):
			if b == null and o != first:
				b = _next(o)
		if b == null:
			return
		_pick(b, now)
		if Time.get_ticks_usec() > stop:
			return


func _next(lane: int) -> CrowdBot:
	var l: Array = lanes[lane]
	while heads[lane] < l.size():
		var e: int = l[heads[lane]]
		heads[lane] += 1
		var i := e >> 12
		if i < list.size() and list[i].ticket == (e & 4095) and list[i].active and list[i].alive:
			if heads[lane] > 4000:
				lanes[lane] = l.slice(heads[lane])
				heads[lane] = 0
			return list[i]
	l.clear()
	heads[lane] = 0
	return null


func _pick(b: CrowdBot, now: float) -> void:
	stats["picks"] += 1
	if now < b.stun_until:
		see(b, b.stun_until)
		return
	b.refresh(now)
	if b.gpu and game.state != "play" and lanes[2].size() - heads[2] > 150 and now >= b.t1 and CrowdGround.can(b.pos.x, b.pos.z):
		_quick(b, now)
		return
	b.skill = Game.DIFFICULTY[game.difficulty]["skill"] * (1.0 if game.state == "play" else 0.85)
	_mind(b, now)
	if b.intent == "chase" or b.intent == "orb":
		chasing[b.slot] = b
	var run := RUN * b.skill * b.personal * (1.12 if b.it or b.infected else 1.0)
	if not b.gpu:
		_hop(b, now, run)
		return
	if not CrowdGround.can(b.pos.x, b.pos.z) and CrowdGround.free_way(b.pos.x, b.pos.z, sin(b.facing), cos(b.facing), 0.6) < 0.3:
		# (something put it where it can't stand: back onto the ground)
		var s := CrowdGround.near_spot(b.pos.x, b.pos.z)
		_send(b, s.x, s.z, now, maxf(0.15, Vector2(s.x - b.pos.x, s.z - b.pos.z).length() / RUN), 0, 0.25)
		see(b, b.t1)
		return
	match b.intent:
		"chase":
			var tp: Vector3 = b.target.where(now) if b.target is CrowdBot else b.target.body_pos
			var tv: Vector3 = b.target.vel
			_toward(b, now, tp.x + tv.x * 0.25, tp.z + tv.z * 0.25, run, 0.34, true)
		"orb":
			var o: Vector3 = game.orb_pos[b.orb]
			_toward(b, now, o.x, o.z, run, 0.6, false)
		"flee":
			_from(b, now, b.target.where(now) if b.target is CrowdBot else b.target.body_pos, run)
		"up":
			_up(b, now, run)
		_:
			# (still on its way, and nothing's wrong: keep going)
			if now < b.t1 - 0.05 and b.lift < 0.01:
				see(b, minf(b.t1, now + _again()))
			else:
				_stroll(b, now, run * 0.72)
				see(b, b.t1 if game.state != "play" else minf(b.t1, now + _again()))


## In a round: how soon someone who's only walking about looks around again
## (with very many, that would take up everyone's turns).
func _again() -> float:
	return 0.4 * maxf(1.0, list.size() / 250.0)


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
		var t = _nearest(b, false, now, 60.0)
		if t != null:
			b.intent = "chase"
			b.target = t
			return
	elif m != "orbs":
		var t = _nearest(b, true, now, 6.0)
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
			if d < bd and (not b.gpu or (o.y - CrowdGround.height(o.x, o.z) < 1.0 and CrowdGround.can(o.x, o.z))) and (b.slot + i) % 3 != 0:
				bd = d
				b.orb = i
		if b.orb >= 0:
			b.intent = "orb"


# ========================================================== GPU: no move points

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
	_off(b, Vector3(x, 0, z), now, seconds, way | CrowdLook.F_GROUND, lift)


## (a lot of them: it goes back and forth there until it's its turn again)
func _off(b: CrowdBot, to: Vector3, now: float, seconds: float, way: int, lift: float) -> void:
	if now >= b.t1 and b.vel.length_squared() < 0.1:
		way |= CrowdLook.F_SETS_OFF
	if (way & CrowdLook.F_STOPS) == 0:
		way |= CrowdLook.F_BEAT
	b.go(to, now, seconds, way, lift)
	moved[b.slot] = true


func _toward(b: CrowdBot, now: float, x: float, z: float, run: float, again: float, catches: bool) -> void:
	var p := b.pos
	var dx := x - p.x
	var dz := z - p.z
	var d := sqrt(dx * dx + dz * dz)
	if d < 0.08:
		b.stand(now, 0.2)
		moved[b.slot] = true
		see(b, now + 0.2)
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
			see(b, b.t1)
			if _heard(b, now):
				hush = now + 0.15
				b._chirp(now, 1.35)
			return
		var l := clampf(d, 0.1, step)
		_send(b, p.x + dx * l, p.z + dz * l, now, l / run, reach)
		see(b, now + minf(again, l / run))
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
				see(b, now + l / run * 0.8)
				return
	_stroll(b, now, run)
	see(b, b.t1)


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
		see(b, minf(b.t1, now + 0.3))
		return
	var l := minf(maxf(bf - 0.15, 0.3), run * 0.62)
	_send(b, p.x + bx * l, p.z + bz * l, now, l / run)
	see(b, now + minf(0.42, l / run))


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
			see(b, now + 0.6)
			return
		_stroll(b, now, run)
		see(b, b.t1)
		return
	_send(b, p.x + bx, p.z + bz, now, Vector2(bx, bz).length() / run, CrowdLook.F_STOPS)
	see(b, b.t1)


## A way to go without looking around much: for the new ones, and for the ones
## just walking about while very many are waiting for their turn.
func _quick(b: CrowdBot, now: float) -> void:
	var p := b.pos
	var a := randf() * TAU
	var f := CrowdGround.free_way(p.x, p.z, sin(a), cos(a), 7.0)
	if f < 1.5:
		var o := a + PI * randf_range(0.6, 1.4)
		var g := CrowdGround.free_way(p.x, p.z, sin(o), cos(o), 7.0)
		if g > f:
			f = g
			a = o
	if f < 0.6:
		b.stand(now, 0.3)
		moved[b.slot] = true
	else:
		f -= 0.2
		_send(b, p.x + sin(a) * f, p.z + cos(a) * f, now, f / (RUN * 0.62 * b.personal))
	see(b, b.t1)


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


# ================================================== GPU off: along the move points

## A place at a move point (not all at the very same one).
func spot_at(i: int) -> Vector3:
	var a := randf() * TAU
	var r := minf(level.nav.nr[i] * 0.5, 0.7) * sqrt(randf())
	return level.nav.pos(i) + Vector3(cos(a) * r, 0, sin(a) * r)


## At a move point: on to one of the next ones, whichever's best for what it
## wants.
func _hop(b: CrowdBot, now: float, run: float) -> void:
	var nav := level.nav
	if b.intent == "wander" and now < b.t1 - 0.05:
		see(b, b.t1)
		return
	var want_p := Vector3.ZERO
	if b.target != null:
		want_p = b.target.where(now) if b.target is CrowdBot else b.target.body_pos
	elif b.orb >= 0:
		want_p = game.orb_pos[b.orb]
	if (b.intent == "chase" or b.intent == "orb") and absf(want_p.y - b.pos.y) < 1.2:
		var d := Vector2(want_p.x - b.pos.x, want_p.z - b.pos.z).length()
		if d < 4.5 and d > 0.05 and b.pos.y < 2.2 and CrowdGround.can(b.pos.x, b.pos.z) and CrowdGround.can(want_p.x, want_p.z) \
				and CrowdGround.free_way(b.pos.x, b.pos.z, (want_p.x - b.pos.x) / d, (want_p.z - b.pos.z) / d, d) >= d - 0.4:
			# nearly there, on the same ground: straight at them
			var l := minf(d, run * 0.45)
			var x := b.pos.x + (want_p.x - b.pos.x) / d * l
			var z := b.pos.z + (want_p.z - b.pos.z) / d * l
			b.node = -1
			_off(b, Vector3(x, CrowdGround.height(x, z) + Bot.BOT_R, z), now, l / run, CrowdLook.F_RAIL | (CrowdLook.F_REACH if d < 2.4 and b.intent == "chase" else 0), 0.0)
			see(b, now + minf(0.34, l / run))
			return
	if b.node < 0:
		# off the ways (flung, or it was after someone): to the nearest move point
		b.node = nav.nearest(b.pos.x, b.pos.y, b.pos.z)
		b.node_was = -1
		var q := spot_at(b.node)
		_off(b, q, now, maxf(b.pos.distance_to(q) / run, 0.05), CrowdLook.F_RAIL, 0.0)
		see(b, b.t1)
		return
	if now < b.t1 - 0.05:
		see(b, b.t1) # (it can only turn round at a move point)
		return
	if b.intent == "wander" and game.state != "play" and randf() < 0.12:
		b.stand(now, randf_range(0.5, 2.0))
		moved[b.slot] = true
		see(b, b.t1)
		return
	var best := -1
	var bs := -1e9
	var ways := range(nav.e_start[b.node], nav.e_start[b.node + 1])
	for i: int in nav.x_out.get(b.node, PackedInt32Array()):
		ways.append(i)
	for i: int in ways:
		var to: int = nav.e_to[i]
		if nav.ngood[to] == 0:
			continue
		var q := nav.pos(to)
		var s := randf() * 0.8
		match b.intent:
			"chase", "orb":
				s -= q.distance_to(want_p)
			"flee":
				s += q.distance_to(want_p)
			"up":
				s += q.y * 2.0
			_:
				s += randf() * 2.0
		if to == b.node_was:
			s -= 1.6
		if game.has_lava() and game.state == "play" and nav.flooded(to, 4.0):
			s -= 50.0
		if s > bs:
			bs = s
			best = i
	if best < 0 or (b.intent == "up" and nav.ny[nav.e_to[best]] <= nav.ny[b.node] + 0.05 and not nav.flooded(b.node, 6.0)):
		# (nowhere to go, or nowhere higher)
		b.stand(now, 0.7)
		moved[b.slot] = true
		see(b, now + 0.7)
		return
	var goal: int = nav.e_to[best]
	var q := spot_at(goal)
	b.node_was = b.node
	b.node = goal
	if nav.e_jump[best] == 1:
		nav.launch(b.pos, q, 14.0, 16.0)
		var t := nav.launch_t if nav.launch_t > 0.0 else clampf(b.pos.distance_to(q) / 6.0, 0.5, 1.8)
		_off(b, q, now, t, CrowdLook.F_RAIL, Bot.G * t * t / 8.0)
	else:
		_off(b, q, now, maxf(b.pos.distance_to(q) / (run * (0.75 if b.intent == "wander" else 1.0)), 0.05), CrowdLook.F_RAIL, 0.0)
	see(b, b.t1)


# =============================================================== the room

## Hosting: who set off where since the last time.
func send_moves(now: float) -> void:
	if list.is_empty():
		moved.clear()
		telling.clear()
		return
	var who := net.players.size() * 100 + net.watchers.size()
	if who > heard_by:
		# someone came in (a friend with build 116 doesn't ask where they are:
		# the first 200 once more, when their game has made them)
		again = [now + 0.8, now + 3.0]
	heard_by = who
	if not again.is_empty() and now >= float(again[0]):
		again.pop_front()
		for i in range(mini(list.size(), OLD_MOST)):
			moved[i] = true
	if not moved.is_empty():
		var some := []
		for i: int in moved:
			some.append(i)
			if some.size() >= MOVES_A_TIME:
				break
		for i in some:
			moved.erase(i)
		for pkt in _pack(some):
			net.send_all(pkt, true)
	# someone asked where all of them are: some at a time
	for s: int in telling.keys():
		var i: int = telling[s]
		if i >= list.size() or not net.players.has(s):
			telling.erase(s)
			continue
		for pkt in _pack(range(i, mini(i + MOVES_A_TIME, list.size()))):
			net.send_packet_to(s, pkt)
		telling[s] = i + MOVES_A_TIME


## Hosting: someone's game has made them all now, and wants to know where they
## are.
func asked(s: int) -> void:
	if not telling.has(s):
		telling[s] = 0


## These ones' ways, as packets.
func _pack(some: Array) -> Array:
	var old := PackedByteArray([PKT, 0])
	var new := PackedByteArray([PKT2, 0, 0])
	var n := 0
	var m := 0
	for i: int in some:
		if i >= list.size():
			continue
		var b := list[i]
		if (b.way & (CrowdLook.F_GROUND | CrowdLook.F_RAIL)) == 0:
			continue
		var secs := b.t1 - b.t0
		b._along(clock)
		var age := b._c + (secs + CrowdLook.REST if b._back else 0.0)
		if gpu and i < OLD_MOST and n < 250:
			var o := old.size()
			old.resize(o + MOVE_BYTES)
			old[o] = i
			old.encode_u16(o + 1, b.way)
			old.encode_s16(o + 3, roundi(b.from_p.x * 200.0))
			old.encode_s16(o + 5, roundi(b.from_p.z * 200.0))
			old.encode_s16(o + 7, roundi(b.to_p.x * 200.0))
			old.encode_s16(o + 9, roundi(b.to_p.z * 200.0))
			old.encode_u16(o + 11, clampi(roundi(secs * 1000.0), 1, 65535))
			old[o + 13] = clampi(roundi(age * 50.0), 0, 255)
			old[o + 14] = clampi(roundi(b.lift * 50.0), 0, 255)
			n += 1
		else:
			var o := new.size()
			new.resize(o + MOVE2_BYTES)
			new.encode_u32(o, i)
			new.encode_u16(o + 4, b.way)
			new.encode_s16(o + 6, roundi(b.from_p.x * 200.0))
			new.encode_s16(o + 8, roundi(b.from_p.z * 200.0))
			new.encode_s16(o + 10, roundi(b.to_p.x * 200.0))
			new.encode_s16(o + 12, roundi(b.to_p.z * 200.0))
			new.encode_u16(o + 14, clampi(roundi(secs * 1000.0), 1, 65535))
			new.encode_u16(o + 16, clampi(roundi(age * 1000.0), 0, 65535))
			new[o + 18] = clampi(roundi(b.lift * 50.0), 0, 255)
			if (b.way & CrowdLook.F_RAIL) != 0:
				# (only along move points: how high)
				new.resize(o + MOVE2_BYTES + 4)
				new.encode_s16(o + MOVE2_BYTES, roundi(b.from_p.y * 200.0))
				new.encode_s16(o + MOVE2_BYTES + 2, roundi(b.to_p.y * 200.0))
			m += 1
	var out := []
	if n > 0:
		old[1] = n
		out.append(old)
	if m > 0:
		new.encode_u16(1, m)
		out.append(new)
	for pkt: PackedByteArray in out:
		stats["bytes"] += pkt.size()
	stats["moves_out"] += n + m
	return out


## In someone else's room: all of them are made, but some haven't been heard of:
## ask (not too often).
func _ask(now: float) -> void:
	if now < ask_at or list.size() != want:
		return
	ask_at = now + 2.5
	for b in list:
		if b.heard_at < 0.0 and (gpu or b.slot >= THINKERS):
			net.send_event_host({"t": "xb", "q": 1})
			return


## In someone else's room: where they set off to.
func take_moves(pkt: PackedByteArray, now: float) -> void:
	if pkt[0] == PKT:
		var o := 2
		for k in range(pkt[1]):
			if o + MOVE_BYTES > pkt.size():
				return
			_take(pkt[o], pkt.decode_u16(o + 1), Vector3(pkt.decode_s16(o + 3) / 200.0, 0, pkt.decode_s16(o + 5) / 200.0),
				Vector3(pkt.decode_s16(o + 7) / 200.0, 0, pkt.decode_s16(o + 9) / 200.0), pkt.decode_u16(o + 11) / 1000.0, pkt[o + 13] / 50.0, pkt[o + 14] / 50.0, now)
			o += MOVE_BYTES
		return
	if pkt.size() < 3:
		return
	var o := 3
	for k in range(pkt.decode_u16(1)):
		if o + MOVE2_BYTES > pkt.size():
			return
		var w := pkt.decode_u16(o + 4)
		var a := Vector3(pkt.decode_s16(o + 6) / 200.0, 0, pkt.decode_s16(o + 8) / 200.0)
		var c := Vector3(pkt.decode_s16(o + 10) / 200.0, 0, pkt.decode_s16(o + 12) / 200.0)
		var at := o
		o += MOVE2_BYTES
		if (w & CrowdLook.F_RAIL) != 0:
			if o + 4 > pkt.size():
				return
			a.y = pkt.decode_s16(o) / 200.0
			c.y = pkt.decode_s16(o + 2) / 200.0
			o += 4
		_take(pkt.decode_u32(at), w, a, c, pkt.decode_u16(at + 14) / 1000.0, pkt.decode_u16(at + 16) / 1000.0, pkt[at + 18] / 50.0, now)


func _take(i: int, w: int, a: Vector3, c: Vector3, secs: float, age: float, lift: float, now: float) -> void:
	if i >= list.size() or ((w & CrowdLook.F_GROUND) != 0) != gpu:
		return
	stats["moves_in"] += 1
	var b := list[i]
	if age > minf(secs, 0.35) or b.heard_at < 0.0:
		# it's been on that way for a while (we just came in): the same way, and
		# as far along it
		b.heard_at = now
		b.facing = atan2(c.x - a.x, c.z - a.z)
		b.appear(a, now - age, w & ~CrowdLook.F_BEAT)
		b.go(c, now - age, secs, w, lift)
		return
	b.heard_at = now
	var here := b.where(now)
	var there := a.lerp(c, clampf(age / secs, 0.0, 1.0))
	if Vector2(here.x - there.x, here.z - there.z).length() > 2.5:
		b.facing = atan2(c.x - a.x, c.z - a.z)
		b.appear(there, now, w & ~CrowdLook.F_BEAT)
	var left := maxf(secs - age, 0.03)
	# (a little further than it goes: the next word of it may come late)
	var d := c - a
	if lift == 0.0 and Vector2(d.x, d.z).length() > 0.3 and (w & (CrowdLook.F_STOPS | CrowdLook.F_RAIL)) == 0:
		c += d / secs * 0.1
		left += 0.1
	b.go(c, now, left, w, lift)


## Into a room, out of one (the added bots stay behind), or hosting one.
func room_changed(joined: bool) -> void:
	want = 0
	_fewer(0)
	gpu = false
	puppets = joined
	moved.clear()
	telling.clear()
	again.clear()
	heard_by = 0


## The snapshot's short word about each: a letter for IT, spores, alive (for
## friends who have build 116: about the first 200).
func short() -> String:
	var b := looks.slice(0, OLD_MOST)
	for i in range(b.size()):
		b[i] += 65
	return b.get_string_from_ascii()


## ...and about all of them, packed up small.
func long() -> String:
	return Marshalls.raw_to_base64(looks.compress(FileAccess.COMPRESSION_DEFLATE))


func take_short(s: String, horror: bool) -> void:
	var b := s.to_ascii_buffer()
	for i in range(b.size()):
		b[i] -= 65
	_take_looks(b, horror)


func take_long(s: String, n: int, horror: bool) -> void:
	_take_looks(Marshalls.base64_to_raw(s).decompress(maxi(n, 1), FileAccess.COMPRESSION_DEFLATE), horror)


func _take_looks(b: PackedByteArray, horror: bool) -> void:
	if b == said and looks.size() >= b.size():
		return
	var all := mini(b.size(), list.size())
	for i in range(all):
		var f := b[i]
		if f == looks[i]:
			continue
		var o := list[i]
		o.it = (f & 1) != 0
		o.infected = (f & 2) != 0
		o.set_status_look("it" if o.it else (("monster" if horror else "infected") if o.infected else ""))
		if ((f & 4) != 0) != o.alive:
			o.set_alive((f & 4) != 0)
	if all == b.size():
		said = b
