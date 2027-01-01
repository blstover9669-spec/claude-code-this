class_name CrowdBot
extends Bot
## (build 116) One of the bots the developer adds on the Admin tab (Crowd runs
## them, CrowdLook draws them). It plays like the nine regular shrmonks (it's
## a Bot for the rounds), but it has no models of its own: only the numbers
## the graphics chip needs to draw it on its way from one place to the next.
##
## Without GPU the first 50 think like the regular ones: move points (Nav),
## jumping, climbing; only eight times a second instead of every frame. That's
## a lot of work, so (build 117: there's no limit any more) the ones after them
## go from move point to move point without working out every step: they walk,
## leap and climb along the same ways.
## With GPU it has no move points: it looks along the ground (CrowdGround) to
## see how far the way is free, picks where to go, and the graphics chip moves
## it there.

var crowd: Crowd
## which one it is (0: the first one added); its place in the graphics chip's list
var slot := 0
var gpu := false
## its way: from, to, when it set off, when it's there (see CrowdLook)
var from_p := Vector3.ZERO
var to_p := Vector3.ZERO
var t0 := 0.0
var t1 := 0.0
var face0 := 0.0
var cycle0 := 0.0
var lift := 0.0
var flags := 0
## this way's own flags (leaping, setting off, stopping...)
var way := 0
var looks := ""
var armed := false
var dizzy := false
var swinging := false
## (build 117) which pile of models it's on, and where (CrowdLook)
var pile := -1
var pile_at := 0
## the squares of the map its way goes through (Crowd.near)
var squares := PackedInt32Array()
var mark := 0
## when it was last looked at; its turn to pick a new way (Crowd._see)
var fresh_at := -1.0
var ticket := 0
## along the move points: the one it's going to, and the one before
var node := -1
var node_was := -1
## what Crowd counted it as
var counts := 0
## without GPU: worked out up to here
var sim_until := 0.0
var shadow_in := 0
## with GPU: when it looks again; which way round things; the orb it's after
var see_at := 0.0
var side := 1.0
var orb := -1
## the square meter it's going to (so two don't go to the same)
var goes_to := Vector2i(9999, 9999)
## in someone else's room: the last place we heard of
var heard_at := -1.0


func born(p_crowd: Crowd, i: int) -> void:
	crowd = p_crowd
	slot = i
	var main = crowd.main
	phys = main.level.phys
	nav = main.level.nav
	sfx = main.sfx
	fx = main.fx
	pname = Crowd.name_of(i)
	color = Crowd.color_of(i)
	hat = CrowdLook.HATS[i % CrowdLook.HATS.size()]
	personal = randf_range(0.92, 1.08)
	facing = randf() * TAU
	side = 1.0 if i % 2 == 0 else -1.0
	on_fell = crowd.game.on_fell


# ================================================================= its looks

## Along the move points, without every step worked out.
func rails() -> bool:
	return not gpu and slot >= Crowd.THINKERS


func set_active(on: bool) -> void:
	active = on
	_turned()
	dress()


## IT, spores, out, dizzy...: whatever the round did to it, the crowd keeps
## count (nobody has time to look at all of them every frame).
func _turned() -> void:
	if crowd != null and slot < crowd.list.size() and crowd.list[slot] == self:
		crowd.count(self)


func set_alive(a: bool) -> void:
	alive = a
	dress()


func _set_visible(_v: bool) -> void:
	dress()


func set_status_look(kind: String) -> void:
	looks = kind
	dress()


func arm(on: bool) -> void:
	armed = on
	dress()


func wear_christmas(_h: Mesh, _m: Mesh) -> void:
	pass


## (DEATH's dream hides every bot, and shows them again)
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and crowd != null and is_inside_tree():
		dress()


func _flags() -> int:
	var f := way
	# (in someone else's room: not before we've heard where it is)
	if active and alive and visible and (heard_at >= 0.0 or not puppet):
		f |= CrowdLook.F_SHOWN
	if looks == "it":
		f |= CrowdLook.F_IT
	elif looks == "infected":
		f |= CrowdLook.F_SPORES
	elif looks == "monster":
		f |= CrowdLook.F_MONSTER
	if dizzy:
		f |= CrowdLook.F_DIZZY
	if armed:
		f |= CrowdLook.F_SWORD
	if swinging:
		f |= CrowdLook.F_SWING
	return f


## Its looks changed (its way didn't).
func dress() -> void:
	var f := _flags()
	if f != flags and crowd != null and crowd.look != null:
		flags = f
		crowd.look.write(self)


# ============================================================== where it is

## How far along its way it is: the time on it, and 0 to 1; on its way back?
## (When nobody has told it where to next, it goes back and forth.)
var _c := 0.0
var _k := 0.0
var _back := false
var _late := false


func _along(now: float) -> void:
	var dt := maxf(t1 - t0, 0.001)
	_c = maxf(now - t0, 0.0)
	_back = false
	_late = false
	if _c > dt and (way & CrowdLook.F_BEAT) != 0:
		_late = true
		_c = fmod(_c, 2.0 * (dt + CrowdLook.REST))
		if _c >= dt + CrowdLook.REST:
			_c -= dt + CrowdLook.REST
			_back = true
	_k = minf(_c / dt, 1.0)


## Where it is now, as you see it (the same as the graphics chip works out,
## without its little hops).
func where(now: float) -> Vector3:
	_along(now)
	var k := 1.0 - _k if _back else _k
	var p := from_p.lerp(to_p, k)
	if (way & CrowdLook.F_GROUND) != 0:
		p.y = CrowdGround.height(p.x, p.z) + BOT_R + 4.0 * lift * k * (1.0 - k)
	elif (way & CrowdLook.F_RAIL) != 0:
		p.y += 4.0 * lift * k * (1.0 - k)
	return p


func face_at(now: float) -> float:
	if dizzy:
		return wrapf(face0 + (now - t0) * 9.0, -PI, PI)
	var dx := to_p.x - from_p.x
	var dz := to_p.z - from_p.z
	if dx * dx + dz * dz < 0.0025:
		return face0
	_along(now)
	var f0 := face0
	var f1 := atan2(dx, dz)
	if _back:
		f0 = f1
		f1 += PI
	elif _late:
		f0 = f1 + PI
	var u := clampf(_c * 4.5, 0.0, 1.0)
	return wrapf(f0 + wrapf(f1 - f0, -PI, PI) * u * u * (3.0 - 2.0 * u), -PI, PI)


func cycle_at(now: float) -> float:
	_along(now)
	return cycle0 + Vector2(to_p.x - from_p.x, to_p.z - from_p.z).length() * _k / 0.3


## Off it goes: to there, in this many seconds (from where you see it now).
func go(to: Vector3, now: float, seconds: float, p_way: int, p_lift := 0.0) -> void:
	var p := where(now)
	face0 = face_at(now)
	cycle0 = fposmod(cycle_at(now), TAU)
	from_p = p
	to_p = to
	t0 = now
	t1 = now + maxf(seconds, 0.02)
	way = p_way
	lift = p_lift
	flags = _flags()
	crowd.look.write(self)
	crowd.file(self)


## It stands there (for this long).
func stand(now: float, seconds: float) -> void:
	var g := CrowdLook.F_GROUND if gpu and ((way & CrowdLook.F_GROUND) != 0 or now >= t1) else (CrowdLook.F_RAIL if rails() else 0)
	go(where(now), now, seconds, g, 0.0 if g != 0 else lift)


## It's there from now on, without going there.
func appear(p: Vector3, now: float, p_way: int) -> void:
	pos = p
	body_pos = p
	from_p = p
	to_p = p
	t0 = now
	t1 = now
	face0 = facing
	way = p_way
	lift = 0.0 if (p_way & (CrowdLook.F_GROUND | CrowdLook.F_RAIL)) != 0 else p.y - BOT_R
	flags = _flags()
	crowd.look.write(self)
	crowd.file(self)


## Where it is, for the rounds (who touches whom).
func refresh(now: float) -> void:
	# (the first 50 without GPU know where they are: they work it out)
	if fresh_at == now or not (gpu or puppet or rails()):
		return
	fresh_at = now
	var was := ground_time
	pos = where(now)
	body_pos = pos
	facing = face_at(now)
	anim_phase = cycle_at(now)
	var going := _c < t1 - t0
	vel = Vector3(to_p.x - from_p.x, 0.0, to_p.z - from_p.z) / maxf(t1 - t0, 0.001) * (-1.0 if _back else 1.0) if going else Vector3.ZERO
	jumping = going and ((way & CrowdLook.F_AIR) != 0 or ((way & (CrowdLook.F_GROUND | CrowdLook.F_RAIL)) != 0 and lift > 0.01))
	ground_time = was if jumping else now
	_hands()


## Its hands, about where they are (for touching, and for a monster's eyes).
func _hands() -> void:
	var ahead := Vector3(sin(facing), 0, cos(facing))
	var across := Vector3(ahead.z, 0, -ahead.x)
	var far := 0.5 if (way & CrowdLook.F_REACH) != 0 else 0.14
	var up := 0.05 if far > 0.3 else -BOT_R + 0.12
	var wide := 0.2 if far > 0.3 else 0.3
	hand_pos[0] = pos + ahead * far - across * wide + Vector3(0, up, 0)
	hand_pos[1] = pos + ahead * far + across * wide + Vector3(0, up, 0)
	sph_pos[0] = pos
	sph_pos[1] = hand_pos[0]
	sph_pos[2] = hand_pos[1]


# ================================================================ the rounds

## (the crowd runs it, not main)
func update(_dt: float, _now: float) -> void:
	pass


func _animate(_dt: float, _now: float) -> void:
	pass


func place_at(at_node: int) -> void:
	var now := crowd.clock
	if gpu:
		appear(CrowdGround.any_spot() + Vector3(0, BOT_R, 0), now, CrowdLook.F_GROUND)
		crowd.see(self, now + randf() * 0.5)
		return
	if rails():
		node = at_node
		node_was = -1
		appear(crowd.spot_at(at_node), now, CrowdLook.F_RAIL)
		crowd.see(self, now + randf() * 0.5)
		return
	super(at_node)
	sim_until = now
	appear(pos, now, 0)


## Knocked away or flung (a sword, a FLING HAMMER): with GPU it flies to where
## it comes down; without, it's a jump like any other.
func _start_jump(now: float, to: int) -> void:
	if not gpu and not rails():
		super(now, to)
		return
	var v := vel
	var t := clampf(2.0 * v.y / G, 0.25, 1.6)
	var flat := Vector2(v.x, v.z)
	var p := where(now)
	var d := flat.length() * t
	if d > 0.05:
		flat = flat.normalized()
		d = minf(d, CrowdGround.free_way(p.x, p.z, flat.x, flat.y, d))
	var x := p.x + flat.x * d
	var z := p.z + flat.y * d
	var up := clampf(v.y * v.y / (2.0 * G), 0.05, 4.0)
	if gpu:
		go(Vector3(x, 0, z), now, t, CrowdLook.F_GROUND, up)
	else:
		# (down from wherever it is, to the ground; then to the nearest move point)
		go(Vector3(x, CrowdGround.height(x, z) + BOT_R, z), now, t, CrowdLook.F_RAIL, up)
		node = -1
	crowd.see(self, t1)
	crowd.moved[slot] = true


## Without GPU: the next moment of its life, worked out in one go (the same
## thinking and the same physics as the regular ones).
func live(now: float, ahead: float) -> void:
	var dt := clampf(now + ahead - sim_until, 0.0, 0.3)
	if dt <= 0.005:
		return
	var at := now + ahead - dt
	var plans := Bot.replans_left
	think(at)
	if Bot.replans_left < plans:
		# (finding a way over the move points is what costs the most: with this
		# many, each keeps its way for longer)
		replan_at += 0.5 if intent == "chase" else 2.2
	# (one big step on the ground, smaller ones in the air and when it's fast)
	var parts := maxi(1, ceili(dt / (0.05 if jumping or absf(vel.y) > 3.5 else 0.13)))
	var h := dt / parts
	for i in range(parts):
		_integrate(h, at + h * (i + 1))
	sim_until = now + ahead
	# its shadow: under its feet where it last stood; only in the air it has to look
	shadow_in -= 1
	if not jumping and ground_time >= at:
		shadow_y = pos.y - BOT_R
	elif jumping and shadow_in <= 0:
		shadow_in = 3
		var lst := phys.gather(pos.x, pos.y - 1.6, pos.z, 2.2)
		if phys.sphere_cast(lst, pos, pos - Vector3(0, 3.6, 0), 0.05):
			shadow_y = phys.res_pos.y - 0.05
	var w := 0
	if jumping and at - ground_time > 0.2:
		w |= CrowdLook.F_AIR
	if target != null and intent == "chase" and pos.distance_to(target.body_pos) < 2.2:
		w |= CrowdLook.F_REACH
	# (a little longer than until the next time, so it never stops in between)
	go(pos, now, ahead * 1.3, w, shadow_y)
	facing = face_at(now + 0.1)
	way = w
	_hands()


## GPU on or off while it's here.
func turn(on: bool, now: float) -> void:
	if on == gpu:
		return
	var p := where(now)
	gpu = on
	intent = "wander"
	target = null
	intent_node = -1
	node = -1
	node_was = -1
	if on:
		# down from wherever it is, to the ground
		jumping = false
		var s := CrowdGround.near_spot(p.x, p.z)
		var down := Vector3(s.x, s.y + BOT_R, s.z)
		go(down, now, clampf(p.distance_to(down) * 0.16, 0.05, 1.2), CrowdLook.F_AIR, s.y)
		crowd.see(self, t1)
	elif rails():
		go(p, now, 0.05, CrowdLook.F_RAIL)
		crowd.see(self, now + randf() * 0.4)
	else:
		pos = p
		vel = Vector3.ZERO
		jumping = false
		has_path = false
		goal = -1
		wander_node = -1
		flee_node = -1
		lava_node = -1
		sim_until = now
		go(p, now, 0.05, 0, p.y - BOT_R)


# ======================================================= someone else's room

## Where the host says it is (without GPU), a few times a second.
func puppet_push(t: float, p: Vector3, _f: float, v: Vector3, fl: int) -> void:
	var first := heard_at < 0.0
	var gap := clampf(t - heard_at, 0.06, 0.4)
	heard_at = t
	if gpu:
		return
	# (a little ahead of what they said, so it isn't behind by the time it's there)
	p += Vector3(v.x, 0.0, v.z) * 0.1
	if first or where(t).distance_to(p) > 4.0:
		facing = atan2(v.x, v.z)
		appear(p, t, 0)
		return
	var w := 0
	if (fl & 2) != 0:
		w |= CrowdLook.F_AIR
	if (fl & 4) != 0:
		w |= CrowdLook.F_REACH
	# (its shadow: on the ground below, if that's near)
	var s := p.y - BOT_R if (fl & 1) != 0 else lift
	go(p, t, gap * 1.25, w, s)


func unpuppet() -> void:
	puppet = false
	heard_at = -1.0
