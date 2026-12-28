class_name Sfx
extends Node
## The game's sound handler. Every sound (.ogg) plays in 2D now: no left/right
## 3D effect, but a sound far from you is still quieter (near() works it out
## from where you are). Pooled players, plus the wind (or the music) and the
## rush of going fast.

const NAMES := ["tap_grass", "tap_wood", "tap_stone", "tap_cap", "tap_leaf", "tap_crystal", "tap_cloud",
	"boing", "chirp", "tag_made", "tag_got", "tag_other", "orb", "sizzle", "click", "beep", "beep_go",
	"horn", "fanfare_win", "fanfare_lose", "whoosh", "whoosh_up", "bird0", "bird1", "bird2", "loop_wind", "loop_rush",
	"splash", "splash_big", "swish", "loop_under", "clink", "dig_earth", "sword", "chomp", "fatal"]
## (P2) most sounds have a few versions (name.ogg, name_1.ogg...: made by
## tools/make_p2_audio.py, each out of several layers): how many
const VERSIONS := {"sizzle": 4, "tap_grass": 4, "tap_wood": 4, "tap_stone": 4, "tap_cap": 4, "tap_leaf": 4, "tap_crystal": 4, "tap_cloud": 3, "boing": 4, "chirp": 4,
	"tag_made": 3, "tag_got": 3, "tag_other": 3, "orb": 4, "click": 4, "horn": 2, "whoosh": 3, "whoosh_up": 2, "splash": 4, "splash_big": 3, "swish": 3,
	"clink": 4, "dig_earth": 3, "sword": 4, "chomp": 3}

## full volume this close to a sound (meters), and silent past FAR
const UNIT := 2.5
const FAR := 70.0

var streams := {}
## name -> all its versions, and the one that played last
var kinds := {}
var last := {}
## where you are (your head), for how loud things around you are
var listener := Vector3.ZERO
var pool3d: Array[AudioStreamPlayer] = []
var pool2d: Array[AudioStreamPlayer] = []
var i3 := 0
var i2 := 0
var wind: AudioStreamPlayer
var rush: AudioStreamPlayer
var next_bird := 4.0
var clock := 0.0
var enabled := true
## (V2.5) every sound and button goes through the "Sfx" bus, which can echo
## (HORROR); the ambience can be swapped for HORROR's; taps are passed on
## (HORROR's blind monster sees them): on_tap.call(where, how hard)
var sfx_bus := -1
var echo_on := false
var horror_on := false
var horror_saved: AudioStream
var horror_saved_db := 0.0
var on_tap: Callable
## (REAL SCRAMBLE, the SteamVR copy) its sounds take over while it's `on` (see
## real/real_sound.gd): real ones, from where things are, and the wind in
## place of the song (`plain`: it's the ordinary song that's on)
var real = null
var plain := true


func _is_real() -> bool:
	return real != null and real.on


func setup() -> void:
	for n in NAMES:
		var s := MissingSound.of("res://data/sfx/%s.ogg" % n)
		if s:
			streams[n] = s
			kinds[n] = [s]
			for i in range(1, int(VERSIONS.get(n, 1))):
				kinds[n].append(MissingSound.of("res://data/sfx/%s_%d.ogg" % [n, i]))
	# (V2.5.2) the "Music" bus: the music and the background sounds (the
	# SETTINGS MUSIC bar sets how loud it is)
	if AudioServer.get_bus_index("Music") < 0:
		var mb := AudioServer.bus_count
		AudioServer.add_bus(mb)
		AudioServer.set_bus_name(mb, "Music")
		AudioServer.set_bus_send(mb, "Master")
	# (V2.7.0) the "Voice" bus: everyone's voices in voice chat (the SETTINGS
	# VOICES bar sets how loud they are)
	if AudioServer.get_bus_index("Voice") < 0:
		var vb := AudioServer.bus_count
		AudioServer.add_bus(vb)
		AudioServer.set_bus_name(vb, "Voice")
		AudioServer.set_bus_send(vb, "Master")
	# the "Sfx" bus: its echo is off until HORROR turns it on (the SETTINGS
	# SOUNDS bar sets how loud it is)
	sfx_bus = AudioServer.bus_count
	AudioServer.add_bus(sfx_bus)
	AudioServer.set_bus_name(sfx_bus, "Sfx")
	AudioServer.set_bus_send(sfx_bus, "Master")
	var echo := AudioEffectDelay.new()
	echo.dry = 1.0
	echo.tap1_active = true
	echo.tap1_delay_ms = 290.0
	echo.tap1_level_db = -7.0
	echo.tap1_pan = -0.25
	echo.tap2_active = true
	echo.tap2_delay_ms = 580.0
	echo.tap2_level_db = -12.0
	echo.tap2_pan = 0.25
	echo.feedback_active = true
	echo.feedback_delay_ms = 290.0
	echo.feedback_level_db = -11.0
	echo.feedback_lowpass = 2600.0
	AudioServer.add_bus_effect(sfx_bus, echo)
	AudioServer.set_bus_effect_enabled(sfx_bus, 0, false)
	# (build 93) with your head under water everything's dull (off till then)
	for b in [sfx_bus, AudioServer.get_bus_index("Music")]:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 620.0
		lp.db = AudioEffectFilter.FILTER_12DB
		dull.append([AudioServer.get_bus_name(b), AudioServer.get_bus_effect_count(b)])
		AudioServer.add_bus_effect(b, lp)
		AudioServer.set_bus_effect_enabled(b, AudioServer.get_bus_effect_count(b) - 1, false)
	for i in range(28):
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		pool3d.append(p)
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		pool2d.append(p)
	wind = _looper("loop_wind", -21.0)
	wind.bus = "Music"
	rush = _looper("loop_rush", -80.0)
	rush.bus = "Sfx"
	deep = _looper("loop_under", -9.0)
	deep.stop()
	if MissingSound.none:
		_no_sounds()


## (build 97) The copy with no sounds at all: also the few that are made in
## code are never heard. People talking still are.
func _no_sounds() -> void:
	for b in ["Music", "Sfx"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(b), true)
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, "Quiet")
	AudioServer.set_bus_mute(i, true)
	get_tree().node_added.connect(func(n: Node) -> void:
		if (n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D) and n.bus == &"Master":
			n.bus = &"Quiet")


func _looper(n: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	if streams.has(n):
		p.stream = looped(streams[n])
		p.volume_db = db
		p.play()
	return p


## the music (or wind) the DEATH music box took over, to give back after
var death_saved: AudioStream
var death_saved_db := 0.0
var death_on := false


## The DEATH music box: instead of the music (or the wind) while on; one copy
## however many DEATHs there are.
func death_music(on: bool, stream: AudioStream) -> void:
	if on == death_on or wind == null or stream == null:
		return
	death_on = on
	if on:
		death_saved = wind.stream
		death_saved_db = wind.volume_db
		wind.stream = stream
		wind.volume_db = -6.0
		wind.play()
	else:
		wind.stream = death_saved
		wind.volume_db = death_saved_db
		if wind.stream:
			wind.play()
		death_saved = null


## HORROR: every sound and button echoes.
func set_echo(on: bool) -> void:
	if on == echo_on or sfx_bus < 0:
		return
	echo_on = on
	AudioServer.set_bus_effect_enabled(sfx_bus, 0, on)


## HORROR: no music (and no wind or birds), just its own creepy ambience.
func horror_ambience(on: bool, stream: AudioStream) -> void:
	if on == horror_on or wind == null:
		return
	horror_on = on
	if on:
		horror_saved = wind.stream
		horror_saved_db = wind.volume_db
		if stream:
			wind.stream = looped(stream)
			wind.volume_db = -4.0
			wind.play()
		else:
			wind.stop()
	else:
		wind.stream = horror_saved
		wind.volume_db = horror_saved_db
		if wind.stream:
			wind.play()
		horror_saved = null


## A copy of a sound that plays over and over (.ogg, or a made-up .wav).
static func looped(stream: AudioStream) -> AudioStream:
	var s: AudioStream = stream.duplicate()
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	elif s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	return s


## How loud a sound at this spot is where you are (0..1): full up close,
## quieter farther away, nothing past FAR.
func near(at: Vector3, unit := UNIT, far := FAR) -> float:
	var d := at.distance_to(listener)
	if d >= far:
		return 0.0
	return clampf(unit / maxf(d, unit), 0.0, 1.0) * clampf((far - d) / (far * 0.15), 0.0, 1.0)


## Swap the wind for a looping music track (the Christmas season).
func set_music(stream: AudioStream, db: float, p_plain := true) -> void:
	plain = p_plain
	wind.stream = looped(stream)
	wind.volume_db = db
	wind.play()


## Every sound's file (without .ogg), for loading them ahead.
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for n in NAMES:
		out.append(n)
		for i in range(1, int(VERSIONS.get(n, 1))):
			out.append("%s_%d" % [n, i])
	return out


## One of its versions, never the same twice in a row.
func version(n: String) -> AudioStream:
	var k: Array = kinds.get(n, [])
	if k.size() < 2 or k[0] != streams[n]:
		return streams[n]
	var i := randi() % (k.size() - 1)
	if i >= int(last.get(n, -1)):
		i += 1
	if not last.has(n):
		i = randi() % k.size()
	last[n] = i
	return k[i]


## A sound at a spot in the world: 2D, as loud as it is from where you are.
func _play3d(n: String, at: Vector3, gain: float, pitch := 1.0) -> void:
	if not enabled or not streams.has(n):
		return
	if _is_real() and real.play("clink" if n == "sword" else n, at, gain, pitch):
		return
	var g := gain * near(at)
	if g <= 0.001:
		return
	var p := pool3d[i3]
	i3 = (i3 + 1) % pool3d.size()
	p.stream = version(n)
	p.volume_db = linear_to_db(g)
	p.pitch_scale = pitch
	p.play()


func _play2d(n: String, gain: float, pitch := 1.0) -> void:
	if not enabled or not streams.has(n):
		return
	if _is_real() and real.play2d(n, gain, pitch):
		return
	var p := pool2d[i2]
	i2 = (i2 + 1) % pool2d.size()
	p.stream = version(n)
	p.volume_db = linear_to_db(gain)
	p.pitch_scale = pitch
	p.play()


func _r() -> float:
	return randf_range(0.9, 1.1)


func tap(mat: String, s: float, at: Vector3) -> void:
	if on_tap.is_valid():
		on_tap.call(at, s)
	if mat == "slide":
		mat = "wood"
	if _is_real():
		if enabled:
			real.tap(mat, s, at)
		return
	var n := "tap_" + mat
	if mat == "shroom":
		boing(at, s)
		return
	if not streams.has(n):
		n = "tap_grass"
	_play3d(n, at, clampf(s, 0.08, 1.0) * 0.8, _r())


func boing(at: Vector3, s := 1.0) -> void:
	if _is_real():
		if enabled:
			real.boing(at, s)
		return
	_play3d("boing", at, clampf(s, 0.2, 1.0) * 0.75, randf_range(0.92, 1.08))


## A pickaxe (or a dug-out ball): `earth`: not rock.
func dig(at: Vector3, gain: float, pitch: float, earth := false) -> void:
	if _is_real():
		if enabled:
			real.dig(at, gain, pitch, earth)
		return
	_play3d("dig_earth" if earth else "clink", at, gain, pitch)


func chirp(at: Vector3, pitch := 1.0) -> void:
	_play3d("chirp", at, 0.45, pitch)


func tag(kind: String, at := Vector3.ZERO) -> void:
	if kind == "made":
		_play2d("tag_made", 0.45)
	elif kind == "got":
		_play2d("tag_got", 0.55)
	else:
		_play3d("tag_other", at, 0.6)


func orb(at: Vector3, mine: bool) -> void:
	if mine:
		_play2d("orb", 0.5)
	else:
		_play3d("orb", at, 0.55)


func sizzle(at: Vector3) -> void:
	_play3d("sizzle", at, 0.8)


## (P2) no: it doesn't work.
func no() -> void:
	_play2d("gift_no", 0.8)


func click(at: Vector3) -> void:
	_play3d("click", at, 0.5)


func beep(go: bool) -> void:
	_play2d("beep_go" if go else "beep", 0.35)


func horn() -> void:
	_play2d("horn", 0.35)


func fanfare(win: bool) -> void:
	_play2d("fanfare_win" if win else "fanfare_lose", 0.45)


## (build 93) Into the water, or out of it (hard: how fast).
func splash(at: Vector3, hard: float) -> void:
	if _is_real():
		return
	var big := hard > 1.9
	_play3d("splash_big" if big else "splash", at, clampf(0.16 + hard * (0.13 if big else 0.26), 0.14, 0.95), clampf(1.12 - hard * 0.05, 0.8, 1.1) * _r())


## A hand pulls at the water.
func swish(at: Vector3, hard: float) -> void:
	if _is_real():
		return
	_play3d("swish", at, clampf(hard * 0.045, 0.1, 0.55), clampf(0.86 + hard * 0.02, 0.86, 1.2) * _r())


## Your head's under water (or out again): everything's dull, and a low hum.
## (REAL SCRAMBLE does that itself.)
var dull: Array = []
var is_under := false
var deep: AudioStreamPlayer


func under_water(on: bool) -> void:
	on = on and not _is_real()
	if on == is_under:
		return
	is_under = on
	for d in dull:
		var b := AudioServer.get_bus_index(d[0])
		if b >= 0:
			AudioServer.set_bus_effect_enabled(b, d[1], on)
	if on and enabled:
		deep.play(randf() * 3.0)
	else:
		deep.stop()


func whoosh_up() -> void:
	_play2d("whoosh_up", 0.4)


func update(dt: float, speed: float, at: Vector3) -> void:
	clock += dt
	listener = at
	if real != null and wind:
		var b: StringName = &"Hush" if real.on and plain and not horror_on and not death_on else &"Music"
		if wind.bus != b:
			wind.bus = b
	if rush and rush.stream:
		var k := clampf((speed - 2.5) / 9.0, 0.0, 1.0)
		var target := linear_to_db(maxf(k * 0.32, 0.0001))
		rush.volume_db = lerpf(rush.volume_db, target, 1.0 - exp(-dt / 0.08))
		rush.pitch_scale = 0.8 + k * 0.6
	if clock > next_bird and not horror_on and not _is_real():
		next_bird = clock + randf_range(3.0, 9.0)
		var a := randf() * TAU
		var d := randf_range(18.0, 43.0)
		_play3d("bird%d" % (randi() % 3), listener + Vector3(cos(a) * d, randf_range(6.0, 16.0), sin(a) * d), 0.5, randf_range(0.85, 1.2))
