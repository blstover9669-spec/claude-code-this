class_name NotAlone
extends Node3D
## "You're not alone": a scare for anyone alone in a private room. After 5
## minutes on your own, a robotic voice starts saying "You're not alone" from
## somewhere around you, again and again. Say something (the microphone hears
## you) and it screams. 5 seconds later a skin-colored fuzz appears right in
## front of you, standing on its hands with its arms stretched as far as they
## go. Then, in a split second, it lunges at your face, everything goes black,
## and it's gone. Once per game start; someone joining calls it off (before
## the fuzz shows up). Owners: NOT ALONE in the Testing menu starts it now.

const ALONE_FOR := 300.0
const SAY_EVERY := 4.5
## the microphone can't hear you (VOICE off, or not allowed): it screams anyway
const NO_MIC_AFTER := 30.0
const WAIT := 5.0
const STARE := 2.2
const LUNGE := 0.18
const DARK := 1.4
const SKIN := Color("#e8b48f")
## its arms, stretched as far as arms go (as far as yours can reach)
const ARM := VRPlayer.MAX_ARM
const SCREAM_DB := -4.0

var main
var player: VRPlayer
## "", "voice", "scream", "fuzz", "lunge", "dark"
var phase := ""
var alone_t := 0.0
var t0 := 0.0
var next_say := 0.0
var says := 0
var done := false
## started from the Testing menu: runs wherever you are
var forced := false
var voice: AudioStreamPlayer3D
var scream: AudioStreamPlayer
var fuzz: RemoteAvatar
var spot := Vector3.ZERO
var face_dir := Vector3.FORWARD
var clock := 0.0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	voice = AudioStreamPlayer3D.new()
	voice.stream = load("res://data/sfx/not_alone.wav")
	voice.unit_size = 4.0
	voice.max_distance = 40.0
	voice.volume_db = 2.0
	add_child(voice)
	scream = AudioStreamPlayer.new()
	scream.stream = load("res://data/sfx/hollow_scream.mp3")
	# loud, but never more than this
	scream.volume_db = SCREAM_DB
	add_child(scream)


## Alone in your own private room.
func alone_in_private() -> bool:
	var net: Net = main.net
	return net.mode == Net.HOSTING and net.private_room and net.in_room() and net.players.size() <= 1


func update(dt: float, now: float) -> void:
	clock = now
	if phase == "":
		if done:
			return
		alone_t = alone_t + dt if alone_in_private() else 0.0
		if alone_t >= ALONE_FOR:
			start(now, false)
		return
	_step(now)


func start(now: float, p_forced: bool) -> void:
	forced = p_forced
	phase = "voice"
	t0 = now
	next_say = now + 1.0
	says = 0
	main.voice.listen = true


## Called off (someone joined before it showed up): it can come back later.
func stop() -> void:
	phase = ""
	alone_t = 0.0
	voice.stop()
	scream.stop()
	main.voice.listen = false
	if fuzz:
		fuzz.queue_free()
		fuzz = null


func _step(now: float) -> void:
	match phase:
		"voice":
			if not forced and not alone_in_private():
				stop()
				return
			if now >= next_say:
				# from somewhere around you, a little different each time
				next_say = now + SAY_EVERY + randf_range(-0.7, 0.7)
				var a := randf() * TAU
				voice.global_position = player.head + Vector3(cos(a) * 3.0, randf_range(-0.3, 0.4), sin(a) * 3.0)
				voice.pitch_scale = randf_range(0.9, 1.0)
				voice.play()
				says += 1
			var hears: bool = main.voice.mic_ok
			if (hears and main.voice.speaking) or (not hears and now - t0 > NO_MIC_AFTER):
				phase = "scream"
				t0 = now
				voice.stop()
				scream.play()
		"scream":
			if now - t0 >= WAIT:
				_appear(now)
		"fuzz":
			_pose(0.0)
			if now - t0 >= STARE:
				phase = "lunge"
				t0 = now
				main.sfx._play2d("whoosh", 0.7, 1.4)
		"lunge":
			var k := clampf((now - t0) / LUNGE, 0.0, 1.0)
			_pose(k * k)
			if k >= 1.0:
				# everything goes black (and quiet), and it's gone
				phase = "dark"
				t0 = now
				main.dark(DARK)
				scream.stop()
				if fuzz:
					fuzz.queue_free()
					fuzz = null
		"dark":
			if now - t0 >= DARK:
				phase = ""
				done = true
				main.voice.listen = false


## The fuzz pops up 1.4 m in front of you, facing you.
func _appear(now: float) -> void:
	var f := player.head_basis * Vector3(0, 0, -1)
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var at := player.head + f * 1.4
	spot = Vector3(at.x, main.ground_y(at.x, at.z), at.z)
	if spot.y < player.head.y - 4.0 or spot.y > player.head.y + 1.0:
		spot.y = player.head.y - 1.5
	face_dir = -f
	fuzz = RemoteAvatar.new()
	add_child(fuzz)
	fuzz.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
	fuzz.set_profile("", 0, "", "", false)
	fuzz.base_color = SKIN
	fuzz.color = SKIN
	fuzz._apply_colors()
	for l in [fuzz.name_tag, fuzz.role_tag, fuzz.id_tag, fuzz.hp_label]:
		l.visible = false
	main.fx.burst(spot + Vector3(0, ARM, 0), Color("#1a1a1a"), 24, 3.0, 0.6)
	phase = "fuzz"
	t0 = now
	_pose(0.0)


## Upside down on its hands, arms straight and as long as they go, staring at
## you; k (0..1) is how far it has lunged at your face.
func _pose(k: float) -> void:
	if fuzz == null:
		return
	var yaw := Basis(Vector3.UP, atan2(face_dir.x, face_dir.z))
	var flip := yaw * Basis(Vector3(0, 0, 1), PI)
	var body := spot + Vector3(0, 0.06 + ARM + 0.02, 0)
	# the lunge: right up to your face
	var shift := (player.head - face_dir * 0.35 - body) * k
	fuzz.visible = true
	fuzz.body_root.global_transform = Transform3D(flip, body + shift)
	fuzz.body_mesh.scale = Vector3.ONE
	fuzz.eyes.scale.y = 1.0
	var right := yaw * Vector3.RIGHT
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var shoulder := body + right * (0.25 * side) - Vector3(0, 0.02, 0) + shift
		var hand := Vector3(shoulder.x, spot.y + 0.06, shoulder.z) + shift * (1.0 - k * 0.3)
		fuzz.hands[i].visible = true
		fuzz.hands[i].global_transform = Transform3D(yaw, hand)
		fuzz._arm(i, shoulder, hand)
