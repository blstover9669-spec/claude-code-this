class_name RealSound
extends Node3D
## REAL SCRAMBLE's sounds: real recordings that come from where things are.
## The song makes way for the wind: it reaches each tree in turn (the same
## gusts you see in the leaves), birds sing from the trees by day and fly off
## when you get close, crickets, frogs and an owl take over at night, the pond
## laps, ropes creak when you pull on them. Everything you touch sounds like
## what it is (a trunk, a plank, grass, snow, stone, a mushroom...).
## The files: tools/real/make_sounds.py.

const DIR := "res://data/real/snd/"
## each sound and how many different takes of it there are
const SETS := {"tap_grass": 6, "tap_dirt": 6, "tap_leaf": 6, "tap_snow": 6, "tap_stone": 6, "tap_wood": 6, "tap_bark": 6, "tap_cap": 6,
	"tap_crystal": 6, "rope": 8, "grip": 4, "groan": 6, "eat_chew": 3, "eat_tummy": 4, "mine_hit": 6, "mine_fall": 3, "mine_dig": 5,
	"mine_crumble": 3, "water_hand": 8, "water_body": 3, "water_drip": 6, "bird_robin": 3, "bird_lark": 3, "bird_vireo": 2,
	"bird_wren": 2, "bird_tit": 2, "bird_chip": 2, "bird_sparrow": 2, "bird_throat": 2, "bird_raven": 2, "chirp": 6}
const ONES := ["eat_bite", "eat_gulp", "eat_yawn", "bird_wings", "night_owl"]
const LOOPS := ["wind_ear", "wind_leaf0", "wind_leaf1", "wind_leaf2", "wind_far", "wind_fall", "wind_hand", "bird_far", "night_crickets", "night_frogs",
	"water_pond", "water_under", "lava"]
const SUMMER_BIRDS := ["robin", "robin", "lark", "vireo", "wren", "tit", "chip", "sparrow", "throat"]
const WINTER_BIRDS := ["tit", "chip"]
const TREES := 5
const SINGERS := 3

var main
var world
var sfx: Sfx
var phys: Phys
var snowy := false
## (build 86) on an island with nothing on it: no trees, birds or crickets
var bare := false
## the realistic world's around you (and nothing else has taken over the sound)
var on := false
var takes := {}
var last := {}
var rng := RandomNumberGenerator.new()
var clock := 0.0
var cam := Vector3.ZERO
## how closed in it is where you are (0 out in the open, 1 in a tunnel)
var closed := 0.0
var _hits := PackedFloat32Array()
var _ray := 0
var _ray_at := 0.0
var under := false

var ear: AudioStreamPlayer
var far_trees: AudioStreamPlayer
var far_birds: AudioStreamPlayer
var crickets: AudioStreamPlayer
var below: AudioStreamPlayer
var pond: AudioStreamPlayer3D
var frogs: AudioStreamPlayer3D
var lava: AudioStreamPlayer3D
var hands: Array[AudioStreamPlayer3D] = []
var hand_was: Array[Vector3] = [Vector3.INF, Vector3.INF]
var hand_v := [0.0, 0.0]
var hand_wet := [0.0, 0.0]
var hand_drip := [0.0, 0.0]
var trees: Array = []
var crowns: Array = []
var singers: Array = []
var pool: Array[AudioStreamPlayer3D] = []
var pool_i := 0
var pick_at := 0.0
var groan_at := 3.0
var owl_at := 20.0
var raven_at := 15.0
var creak := 0.0
var frogs_hush := 0.0
var fall_loop: AudioStream
var plain_rush: AudioStream
var air_lp: AudioEffectLowPassFilter
var hit_lp: AudioEffectLowPassFilter
var room: AudioEffectReverb
## (tests) the last things played: [name, where, how loud]
var log: Array = []


func build(p_world) -> void:
	world = p_world
	main = world.main
	sfx = main.sfx
	phys = world.level.phys
	snowy = world.snowy
	rng.randomize()
	_buses()
	for n in SETS:
		var a := []
		for i in range(int(SETS[n])):
			var s := MissingSound.of(DIR + "%s%d.ogg" % [n, i])
			if s:
				a.append(s)
		takes[n] = a
	for n in ONES:
		takes[n] = [MissingSound.of(DIR + n + ".ogg")]
	ear = _flat("wind_ear")
	far_trees = _flat("wind_far")
	far_birds = _flat("bird_far")
	crickets = _flat("night_crickets")
	below = _flat("water_under")
	below.bus = "RealSfx"
	pond = _spot("water_pond", 1.6, 26.0)
	pond.position = RealWater.AT + Vector3(0, 0.05, 0)
	frogs = _spot("night_frogs", 3.0, 60.0)
	frogs.position = RealWater.AT + Vector3(RealWater.BOWL_L + RealWater.RIM * 0.47, 0.1, RealWater.RIM * 0.51)
	lava = _spot("water_pond" if snowy else "lava", 6.0, 60.0)
	for i in range(2):
		var h := _spot("wind_hand", 0.5, 6.0)
		h.bus = "RealSfx"
		h.pitch_scale = 0.8
		hands.append(h)
	_find_crowns()
	for i in range(TREES):
		var p := _spot("wind_leaf%d" % (i % 3), 3.0, 70.0)
		trees.append({"p": p, "c": null, "k": 0.0})
	for i in range(SINGERS):
		var p := AudioStreamPlayer3D.new()
		_shape(p, 7.0, 90.0)
		p.bus = "RealAir"
		add_child(p)
		singers.append({"p": p, "c": null, "kind": "", "left": 0, "at": rng.randf_range(1.0, 9.0)})
	for i in range(26):
		var p := AudioStreamPlayer3D.new()
		_shape(p, 2.2, 70.0)
		p.bus = "RealSfx"
		add_child(p)
		pool.append(p)
	fall_loop = Sfx.looped(MissingSound.of(DIR + "wind_fall.ogg"))
	plain_rush = sfx.rush.stream
	_hits.resize(8)
	world.water.on_splash = splash
	sfx.real = self


## "RealAir" (the wind, birds...: the MUSIC bar) and "RealSfx" (the SOUNDS
## bar): muffled when your head's under water, echoing in a tunnel. "Hush" is
## where the song goes.
func _buses() -> void:
	for b in [["RealAir", "Music"], ["RealSfx", "Sfx"], ["Hush", "Master"]]:
		if AudioServer.get_bus_index(b[0]) < 0:
			var i := AudioServer.bus_count
			AudioServer.add_bus(i)
			AudioServer.set_bus_name(i, b[0])
			AudioServer.set_bus_send(i, b[1])
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Hush"), true)
	air_lp = AudioEffectLowPassFilter.new()
	hit_lp = AudioEffectLowPassFilter.new()
	for f in [air_lp, hit_lp]:
		f.cutoff_hz = 480.0
		f.db = AudioEffectFilter.FILTER_12DB
	room = AudioEffectReverb.new()
	room.room_size = 0.32
	room.damping = 0.55
	room.spread = 0.9
	room.hipass = 0.12
	room.dry = 1.0
	room.wet = 0.0
	var a := AudioServer.get_bus_index("RealAir")
	var s := AudioServer.get_bus_index("RealSfx")
	AudioServer.add_bus_effect(a, air_lp)
	AudioServer.add_bus_effect(s, hit_lp)
	AudioServer.add_bus_effect(s, room)
	AudioServer.set_bus_effect_enabled(a, 0, false)
	AudioServer.set_bus_effect_enabled(s, 0, false)
	AudioServer.set_bus_effect_enabled(s, 1, false)


## All around you, wherever you look.
func _flat(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.looped(MissingSound.of(DIR + n + ".ogg"))
	p.volume_db = -80.0
	p.bus = "RealAir"
	add_child(p)
	return p


## From a spot in the world.
func _spot(n: String, unit: float, far: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.looped(MissingSound.of(DIR + n + ".ogg"))
	p.volume_db = -80.0
	p.bus = "RealAir"
	_shape(p, unit, far)
	add_child(p)
	return p


func _shape(p: AudioStreamPlayer3D, unit: float, far: float) -> void:
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = unit
	p.max_distance = far
	p.max_db = 6.0
	p.panning_strength = 1.35
	# (air takes the high part of a sound first)
	p.attenuation_filter_cutoff_hz = 6500.0
	p.attenuation_filter_db = -18.0


static func _db(k: float) -> float:
	return linear_to_db(maxf(k, 0.0001))


## (tests) Writes down everything that's heard for a while: a .wav file.
func record(path: String, seconds: float) -> void:
	var e := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, e)
	e.set_recording_active(true)
	await get_tree().create_timer(seconds).timeout
	e.set_recording_active(false)
	var r := e.get_recording()
	if r:
		r.save_to_wav(path)
	print("HEARD %s %.1f s: %s" % [path, r.get_length() if r else 0.0, JSON.stringify(log.map(func(x) -> String: return "%s %.2f" % [x[0], x[2]]))])
	OS.kill(OS.get_process_id())


## Another take of a sound (never the same one twice in a row).
func take(n: String) -> AudioStream:
	var a: Array = takes.get(n, [])
	if a.is_empty():
		return null
	var i := rng.randi() % a.size()
	if a.size() > 1 and i == int(last.get(n, -1)):
		i = (i + 1) % a.size()
	last[n] = i
	return a[i]


## A sound at a spot, right now.
func at(n: String, p: Vector3, gain: float, pitch := 1.0, unit := 2.2) -> AudioStreamPlayer3D:
	return _put(take(n), n, p, gain, pitch, unit)


func _put(s: AudioStream, n: String, p: Vector3, gain: float, pitch: float, unit: float) -> AudioStreamPlayer3D:
	if s == null or gain <= 0.002 or not sfx.enabled:
		return null
	var a := pool[pool_i]
	pool_i = (pool_i + 1) % pool.size()
	a.stream = s
	a.unit_size = unit
	a.global_position = p
	a.volume_db = _db(gain)
	a.pitch_scale = pitch * rng.randf_range(0.95, 1.05)
	a.play()
	log.append([n, p, gain])
	if log.size() > 60:
		log.pop_front()
	return a


# ============================================================ what you touch

## The game's taps (hands, paws, bodies on things).
func tap(mat: String, s: float, p: Vector3) -> void:
	var k := pow(clampf(s, 0.05, 1.0), 0.8) * 1.5
	if RealWater.in_pond(p) and mat != "rope":
		# (its bed, through the water)
		at("tap_dirt", p, k * 0.35, 0.7)
		return
	match mat:
		"rope":
			at("grip", p, k * 0.9, 1.0)
			at("rope", p, k * 0.35, 1.1)
			return
		"shroom":
			boing(p, s)
			return
		"cloud":
			at("tap_snow", p, k * 0.35, 0.62)
			return
	var n := "tap_" + mat
	if mat == "wood":
		n = "tap_bark" if _is_trunk(p) else "tap_wood"
	elif mat == "grass" and phys.surface_normal(p).y < 0.55:
		n = "tap_dirt"
	if not takes.has(n):
		n = "tap_grass"
	var soft := 0.0
	if snowy and mat != "crystal" and p.y > -4.0 and closed < 0.6 and phys.surface_normal(p).y > 0.5:
		soft = 1.0
	if soft > 0.0:
		at("tap_snow", p, k * 0.95, 1.0)
		if mat != "grass":
			at(n, p, k * 0.45, 0.92)
	else:
		at(n, p, k, 1.0)


## Bark, or a plank? (Trunks and branches are round; planks and boards flat.)
func _is_trunk(p: Vector3) -> bool:
	var best := INF
	var kind := Phys.BOX
	for i in phys.gather(p.x, p.y, p.z, 0.4):
		if phys.cmat[i] != "wood":
			continue
		var d := absf(phys.sdf_one(i, p.x, p.y, p.z))
		if d < best:
			best = d
			kind = phys.ctype[i]
	return kind != Phys.BOX


## A big mushroom's cap throwing you up: a deep, soft thump.
func boing(p: Vector3, s: float) -> void:
	var k := clampf(s, 0.2, 1.0)
	at("tap_cap", p, k * 1.9, 0.62, 3.0)
	at("tap_dirt", p, k * 1.0, 0.55, 3.0)
	at("tap_leaf", p, k * 0.25, 0.8)


## A pickaxe: rock, or earth.
func dig(p: Vector3, gain: float, pitch: float, earth := false) -> void:
	at("mine_dig" if earth else "mine_hit", p, gain * 1.5, pitch, 3.0)
	if rng.randf() < 0.55:
		at("mine_crumble", p - Vector3(0, 0.4, 0), gain * 0.8, rng.randf_range(0.9, 1.1), 2.5)


## Any other sound of the game's, from where it is. (true: played)
func play(n: String, p: Vector3, gain: float, pitch: float) -> bool:
	if n == "chirp":
		at("chirp", p, gain * 1.3, pitch)
		return true
	var s = sfx.streams.get(n)
	if s:
		_put(s, n, p, gain, pitch, 2.5)
	return true


func play2d(n: String, gain: float, pitch: float) -> bool:
	if n == "chomp":
		at("eat_bite", cam + _face() * 0.06 - Vector3(0, 0.07, 0), gain * 1.6, 1.0)
		return true
	return false


func splash(p: Vector3, hard: float) -> void:
	if not on:
		return
	var q := Vector3(p.x, RealWater.WATER_Y + 0.02, p.z)
	if hard <= 0.3:
		# (a fish)
		at("water_drip", q, 1.0, rng.randf_range(0.6, 0.9), 1.6)
		at("water_hand", q, 0.22, 1.25, 1.6)
		return
	at("water_hand", q, clampf(hard * 0.75, 0.25, 1.7), lerpf(1.2, 0.85, clampf(hard / 3.0, 0.0, 1.0)))
	if hard > 1.3:
		at("water_body", q, clampf((hard - 1.0) * 0.7, 0.2, 2.2), rng.randf_range(0.9, 1.1), 3.0)


func _face() -> Vector3:
	var c := get_viewport().get_camera_3d()
	return -c.global_basis.z if c else Vector3.FORWARD


# =============================================================== all around

func set_on(v: bool) -> void:
	on = v
	for p in [ear, far_trees, far_birds, crickets, pond, frogs, lava]:
		if v:
			p.play(rng.randf() * 10.0)
		else:
			p.stop()
	for h in hands:
		if v:
			h.play(rng.randf() * 6.0)
		else:
			h.stop()
	for t in trees:
		if v:
			(t["p"] as AudioStreamPlayer3D).play(rng.randf() * 18.0)
		else:
			(t["p"] as AudioStreamPlayer3D).stop()
	for s in singers:
		(s["p"] as AudioStreamPlayer3D).stop()
	below.stop()
	hand_was = [Vector3.INF, Vector3.INF]
	sfx.rush.stream = fall_loop if v else plain_rush
	sfx.rush.play()
	if not v:
		_under(false)
		AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("RealSfx"), 1, false)


func update(dt: float, p_cam: Vector3, want: bool) -> void:
	if want != on:
		set_on(want)
	if not on:
		return
	clock += dt
	cam = p_cam
	var w: RealWind = world.wind_now
	var night: float = world.sky.night
	_closed_in(dt)
	var open := 1.0 - closed * 0.9
	var ease_ := minf(1.0, dt * 6.0)
	# the wind in your ears: more of it the higher you are
	var g := w.gust(cam) * (1.0 + clampf(cam.y / 30.0, -0.2, 0.7)) * open
	_ease(ear, minf(0.035 + 0.32 * pow(g / 1.4, 1.7), 0.55), ease_)
	ear.pitch_scale = 0.86 + 0.16 * minf(g, 2.0)
	_ease(far_trees, 0.0 if bare else (0.05 + 0.17 * w.strength) * open, minf(1.0, dt * 2.0))
	_trees(dt, w, open)
	if bare:
		for q in [far_birds, crickets, frogs]:
			_ease(q, 0.0, minf(1.0, dt * 2.0))
	else:
		_birds(dt, night, w, open)
		_night(dt, night, w, open)
	_pond(dt, w)
	_hands(dt)
	_ropes(dt)
	# lava, or icy water, coming up from below you
	var ly: float = main.game.lava_y
	_ease(lava, (0.9 if ly > -39.5 else 0.0), ease_)
	lava.global_position = Vector3(cam.x, minf(ly, cam.y - 0.3), cam.z)


func _ease(p, k: float, a: float) -> void:
	p.volume_db = _db(lerpf(db_to_linear(p.volume_db), k, a))


## One look around at a time: is there something over and beside you?
func _closed_in(dt: float) -> void:
	_ray_at -= dt
	if _ray_at <= 0.0:
		_ray_at = 0.09
		const DIRS := [Vector3(0, 1, 0), Vector3(1, 0.25, 0), Vector3(-1, 0.25, 0), Vector3(0, 0.25, 1), Vector3(0, 0.25, -1), Vector3(0.6, 1, 0.4), Vector3(-0.6, 1, -0.4), Vector3(0.3, 1, -0.6)]
		_ray = (_ray + 1) % 8
		var h := phys.ray(cam, DIRS[_ray], 9.0)
		_hits[_ray] = 0.0 if h.is_empty() else 1.0 - (h["p"] as Vector3).distance_to(cam) / 11.0
	var sum := 0.0
	for v in _hits:
		sum += v
	closed = lerpf(closed, clampf((sum / 8.0 - 0.42) / 0.40, 0.0, 1.0), minf(1.0, dt * 3.0))
	room.wet = closed * 0.26
	var s := AudioServer.get_bus_index("RealSfx")
	var wants := closed > 0.03
	if AudioServer.is_bus_effect_enabled(s, 1) != wants:
		AudioServer.set_bus_effect_enabled(s, 1, wants)


func _crown(c: MeshInstance3D) -> AABB:
	return c.global_transform * c.get_aabb()


func _find_crowns() -> void:
	crowns.clear()
	for n in world.meshes:
		if String(n).get_slice("_", 1).begins_with("leaf") and (String(n).begins_with("o") or String(n).begins_with("s")):
			crowns.append(world.meshes[n])


## (build 89) Another map: other trees, and the pond is somewhere else.
func new_trees() -> void:
	_find_crowns()
	for t in trees:
		t["c"] = null
		t["k"] = 0.0
	for q in singers:
		(q["p"] as AudioStreamPlayer3D).stop()
		q["c"] = null
		q["left"] = 0
	pond.position = RealWater.AT + Vector3(0, 0.05, 0)
	frogs.position = RealWater.AT + Vector3(RealWater.BOWL_L + RealWater.RIM * 0.47, 0.1, RealWater.RIM * 0.51)


## The nearest trees rustle, each when the gust gets to it.
func _trees(dt: float, w: RealWind, open: float) -> void:
	pick_at -= dt
	if pick_at <= 0.0:
		pick_at = 0.5
		var best := []
		for c in crowns:
			if (c as MeshInstance3D).visible:
				var b := _crown(c)
				best.append([b.get_center().distance_to(cam) - b.size.length() * 0.35, c])
		best.sort_custom(func(a, b) -> bool: return a[0] < b[0])
		var close := []
		for i in range(mini(TREES + 2, best.size())):
			close.append(best[i][1])
		var used := []
		for t in trees:
			if t["c"] != null and close.has(t["c"]):
				used.append(t["c"])
		for t in trees:
			if t["c"] == null or not close.has(t["c"]):
				t["next"] = null
				for c in close:
					if not used.has(c):
						used.append(c)
						t["next"] = c
						break
			else:
				t.erase("next")
	for t in trees:
		var p: AudioStreamPlayer3D = t["p"]
		if t.has("next"):
			# fade out of one tree, and into the other
			t["k"] = move_toward(t["k"], 0.0, dt * 3.0)
			if t["k"] <= 0.0:
				t["c"] = t["next"]
				t.erase("next")
		else:
			t["k"] = move_toward(t["k"], 1.0 if t["c"] != null else 0.0, dt * 1.6)
		if t["c"] == null or not is_instance_valid(t["c"]):
			p.volume_db = -80.0
			continue
		var b := _crown(t["c"])
		var mid := b.get_center()
		var r := b.size * 0.5
		# (the leaves nearest you; all around you when you're up in them)
		var q := (cam - mid) / r
		var l := q.length()
		p.global_position = mid + (q / maxf(l, 1.0)) * r * 0.6
		var size := clampf(b.size.length() / 11.0, 0.35, 1.5)
		p.unit_size = 1.6 + 2.2 * size
		var g := w.gust(mid)
		p.volume_db = _db((0.03 + 0.62 * pow(g / 1.5, 1.55)) * size * float(t["k"]) * lerpf(0.25, 1.0, open))
		p.pitch_scale = 0.93 + 0.10 * minf(g, 1.6)
		_behind(p)
	# and in a real gust, wood groans
	groan_at -= dt
	if groan_at <= 0.0:
		groan_at = rng.randf_range(1.2, 5.0)
		var t: Dictionary = trees[rng.randi() % trees.size()]
		if t["c"] != null and is_instance_valid(t["c"]):
			var b := _crown(t["c"])
			var g := w.gust(b.get_center())
			if g > 1.0:
				at("groan", b.get_center() - Vector3(0, b.size.y * 0.6, 0), clampf((g - 0.8) * 0.5, 0.1, 0.5) * open, rng.randf_range(0.7, 0.95), 3.0)


## A sound from behind you is a little duller (your ears face forward).
func _behind(p: AudioStreamPlayer3D) -> void:
	var d := p.global_position - cam
	var k := d.normalized().dot(_face()) if d.length() > 0.4 else 1.0
	p.attenuation_filter_cutoff_hz = lerpf(3200.0, 8000.0, clampf(k * 0.8 + 0.6, 0.0, 1.0))


## How much the birds feel like singing: a lot at dawn, less at noon, not at
## night, hardly in winter.
func singing(night: float) -> float:
	var t := fposmod(world.sky.clock, RealSky.DAY + RealSky.NIGHT)
	var k := 0.0
	if t < RealSky.DAY:
		k = lerpf(1.0, 0.42, smoothstep(30.0, 200.0, t)) + 0.35 * smoothstep(430.0, 540.0, t)
	k *= clampf(1.0 - night * 1.6, 0.0, 1.0)
	return k * (0.22 if snowy else 1.0)


func _birds(dt: float, night: float, w: RealWind, open: float) -> void:
	var k := singing(night) * clampf(1.25 - w.strength * 0.6, 0.35, 1.0)
	_ease(far_birds, 0.17 * k * open, minf(1.0, dt))
	for s in singers:
		var p: AudioStreamPlayer3D = s["p"]
		s["at"] -= dt * (0.25 + k)
		if s["c"] != null and is_instance_valid(s["c"]):
			var perch: Vector3 = s["perch"]
			# you got too close: off it goes
			if perch.distance_to(cam) < 3.4:
				p.stop()
				at("bird_wings", perch, 0.9, rng.randf_range(1.1, 1.35), 2.0)
				s["c"] = null
				s["at"] = rng.randf_range(6.0, 16.0)
				continue
		if s["at"] > 0.0 or p.playing:
			continue
		if k < 0.05:
			s["at"] = 4.0
			s["c"] = null
			continue
		if s["c"] == null or int(s["left"]) <= 0:
			_perch(s)
			if s["c"] == null:
				s["at"] = 5.0
				continue
		s["left"] -= 1
		s["at"] = rng.randf_range(4.0, 10.0)
		p.stream = take("bird_" + String(s["kind"]))
		p.global_position = s["perch"]
		p.pitch_scale = s["pitch"]
		p.volume_db = _db(0.75 * lerpf(0.3, 1.0, open))
		_behind(p)
		p.play()
		log.append(["bird_" + String(s["kind"]), s["perch"], 0.75])
	# a raven goes over, high up (they stay for the winter)
	raven_at -= dt
	if raven_at <= 0.0:
		raven_at = rng.randf_range(45.0, 130.0)
		if night < 0.3:
			var a := rng.randf() * TAU
			at("bird_raven", cam + Vector3(cos(a) * 34.0, 24.0, sin(a) * 34.0), 1.0, rng.randf_range(0.92, 1.05), 11.0)


func _perch(s: Dictionary) -> void:
	s["c"] = null
	var near := []
	for c in crowns:
		if (c as MeshInstance3D).visible:
			var d := _crown(c).get_center().distance_to(cam)
			if d > 7.0 and d < 55.0:
				near.append(c)
	if near.is_empty():
		return
	var c: MeshInstance3D = near[rng.randi() % near.size()]
	var b := _crown(c)
	s["c"] = c
	s["perch"] = b.get_center() + Vector3(rng.randf_range(-0.3, 0.3) * b.size.x, rng.randf_range(0.1, 0.42) * b.size.y, rng.randf_range(-0.3, 0.3) * b.size.z)
	var kinds: Array = WINTER_BIRDS if snowy else SUMMER_BIRDS
	s["kind"] = kinds[rng.randi() % kinds.size()]
	s["pitch"] = rng.randf_range(0.95, 1.06)
	s["left"] = rng.randi_range(3, 9)


func _night(dt: float, night: float, w: RealWind, open: float) -> void:
	var k := clampf(night * 1.4 - 0.2, 0.0, 1.0)
	_ease(crickets, (0.0 if snowy else 0.20) * k * open * clampf(1.15 - w.strength * 0.4, 0.5, 1.0) * (0.0 if cam.y < -4.0 else 1.0), minf(1.0, dt))
	# the frogs stop when you come up to the pond
	var d := cam.distance_to(RealWater.AT)
	frogs_hush = 9.0 if d < 5.0 else maxf(0.0, frogs_hush - dt)
	_ease(frogs, 0.0 if snowy or frogs_hush > 0.0 else 0.55 * k, minf(1.0, dt * (8.0 if frogs_hush > 0.0 else 0.6)))
	owl_at -= dt
	if owl_at <= 0.0:
		owl_at = rng.randf_range(22.0, 70.0)
		if k > 0.5 and not crowns.is_empty():
			var c: MeshInstance3D = crowns[rng.randi() % crowns.size()]
			var p := _crown(c).get_center()
			if p.distance_to(cam) > 12.0:
				at("night_owl", p, 1.2, rng.randf_range(0.94, 1.03), 13.0)


func _pond(dt: float, w: RealWind) -> void:
	_ease(pond, 0.42 + 0.30 * w.strength, minf(1.0, dt * 2.0))
	var u := RealWater.in_pond(cam - Vector3(0, 0.02, 0))
	if u != under:
		_under(u)
	if under and rng.randf() < dt * 0.8:
		at("water_drip", cam + Vector3(rng.randf_range(-0.2, 0.2), -0.1, rng.randf_range(-0.2, 0.2)), 0.8, rng.randf_range(0.4, 0.7))


## Your head goes under: everything's dull and close.
func _under(u: bool) -> void:
	under = u
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("RealAir"), 0, u)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("RealSfx"), 0, u)
	if u:
		below.volume_db = -3.0
		below.play(rng.randf() * 5.0)
	else:
		below.stop()


## Air past quick hands, water off wet ones.
func _hands(dt: float) -> void:
	if main.mode == "freecam" or main.mode == "attract":
		for h in hands:
			h.volume_db = -80.0
		return
	for i in range(2):
		var p: Vector3 = main.player.hands[i].pos
		var v := 0.0
		if hand_was[i] != Vector3.INF:
			v = minf((p - hand_was[i]).length() / maxf(dt, 0.004), 25.0)
		hand_was[i] = p
		hand_v[i] = lerpf(hand_v[i], v, minf(1.0, dt * 14.0))
		var s: float = hand_v[i]
		var wet := RealWater.in_pond(p)
		hands[i].global_position = p
		hands[i].volume_db = _db(0.0 if wet else pow(clampf((s - 2.6) / 8.0, 0.0, 1.0), 1.6) * 0.8)
		hands[i].pitch_scale = 0.72 + 0.07 * minf(s, 12.0)
		if wet:
			hand_wet[i] = 1.0
			hand_drip[i] = 0.08
			if s > 0.7 and rng.randf() < dt * 3.5 * minf(s, 3.0):
				at("water_hand", p, clampf(s * 0.10, 0.05, 0.3), 0.7)
		elif hand_wet[i] > 0.0:
			hand_wet[i] -= dt * 0.33
			hand_drip[i] -= dt
			if hand_drip[i] <= 0.0:
				hand_drip[i] = rng.randf_range(0.10, 0.25) + (1.0 - hand_wet[i]) * 0.5
				world.water.drip(p)
				at("water_drip", p - Vector3(0, 0.3, 0), 0.40 * hand_wet[i] + 0.1, rng.randf_range(0.95, 1.4), 1.2)


## The rope you're on creaks as you swing on it.
func _ropes(dt: float) -> void:
	var r: Ropes = main.ropes
	if r.swing_rope < 0 or not r.visible:
		creak = 0.0
		return
	var turn := r.swing_v.length() / maxf(r.swing_s, 0.5)
	var pull := 1.0
	if world.ropes and r.swing_rope < world.ropes.pull.size():
		pull = world.ropes.pull[r.swing_rope]
	creak += dt * (0.25 + turn * 1.9) * clampf(pull / 9.0, 0.4, 2.2)
	if creak >= 1.0:
		creak = -rng.randf_range(0.0, 0.6)
		var top := r._anchor(r.swing_rope)
		var hand: Vector3 = main.player.hands[maxi(r.swing_hand, 0)].pos
		at("rope", hand.lerp(top, rng.randf_range(0.0, 0.8)), clampf(0.22 + pull * 0.022, 0.2, 0.75), rng.randf_range(0.82, 1.12), 1.8)
