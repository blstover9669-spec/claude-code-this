class_name Hollow
extends Node3D
## The Hollow One's ending. Get too close to the black fuzz in the red room and
## the screen goes black... you wake up at the spawn, but the world is broken:
## black sky, gray islands, red console buttons that only say ERROR, a cracked
## mirror, a creepy hum. The Hollow One comes for you, faster and faster, and
## you hear it screaming as it gets close. When it touches you: "Congrats you
## earned ⌋⌉⌟⌞⌢ badge". The badge is saved, and two seconds later the game
## freezes and closes.

const BLACK_TIME := 2.6
const START_SPEED := 1.6
## it gets this much faster every second, so it always catches you
const SPEED_UP := 0.2
const START_DIST := 21.0
const SCREAM_DIST := 10.0
const TOUCH_DIST := 0.75
const CRASH_AFTER := 2.0
const BADGE_TEXT := "Congrats you earned ⌋⌉⌟⌞⌢ badge"

var main
var player: VRPlayer
var level: Level
var active := false
var phase := ""
var phase_t := 0.0
var switched := false
var speed := START_SPEED
var hop_t := 0.0
var fuzz: MeshInstance3D
var fuzz_pos := Vector3.ZERO
var black: MeshInstance3D
var black_mat: StandardMaterial3D
var text: Label3D
var ambience: AudioStreamPlayer
var scream: AudioStreamPlayer3D
var crashed := false
## what "crashing" does (the self-test swaps it out)
var crash_fn: Callable
## seconds the chase took (for the self-test)
var chase_time := 0.0


func setup(p_main) -> void:
	main = p_main
	player = main.player
	level = main.level
	crash_fn = _crash
	visible = false
	fuzz = MeshInstance3D.new()
	fuzz.mesh = level.meshes["bot_body"]
	fuzz.material_override = Level.unshaded(Color.BLACK)
	add_child(fuzz)
	scream = AudioStreamPlayer3D.new()
	var sc: AudioStreamMP3 = (load("res://data/sfx/hollow_scream.mp3") as AudioStreamMP3).duplicate()
	sc.loop = true
	scream.stream = sc
	scream.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	scream.panning_strength = 1.0
	fuzz.add_child(scream)
	ambience = AudioStreamPlayer.new()
	var amb: AudioStreamWAV = (load("res://data/sfx/hollow_ambience.wav") as AudioStreamWAV).duplicate()
	amb.loop_mode = AudioStreamWAV.LOOP_FORWARD
	amb.loop_begin = 0
	amb.loop_end = int(amb.get_length() * amb.mix_rate)
	ambience.stream = amb
	ambience.volume_db = -6.0
	add_child(ambience)
	# a black bubble around your eyes for the blackout
	black = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	black.mesh = sm
	black_mat = Level.unshaded(Color(0, 0, 0, 0))
	black_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	black_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	black_mat.no_depth_test = true
	black_mat.render_priority = 120
	black.material_override = black_mat
	black.visible = false
	player.camera.add_child(black)
	text = Label3D.new()
	text.text = BADGE_TEXT
	text.font = main.fonts["bold"]
	text.font_size = 80
	text.pixel_size = 0.0011
	text.outline_size = 16
	text.outline_modulate = Color(0, 0, 0, 0.9)
	text.modulate = Color("#fff7ec")
	text.no_depth_test = true
	text.render_priority = 127
	text.position = Vector3(0, 0.05, -1.1)
	text.visible = false
	player.camera.add_child(text)


## Called instead of the old crash when you get too close to the black fuzz.
func begin() -> void:
	if active:
		return
	active = true
	phase = "black"
	phase_t = 0.0
	switched = false
	speed = START_SPEED
	chase_time = 0.0
	black.visible = true
	# hush the game: from here on only the ERROR world's own sounds play
	main.sfx.enabled = false
	for p in [main.sfx.wind, main.sfx.rush]:
		if p:
			p.stop()


func update(dt: float, _now: float) -> void:
	if not active or crashed:
		return
	phase_t += dt
	match phase:
		"black":
			black_mat.albedo_color.a = clampf(phase_t / 0.25, 0.0, 1.0)
			if phase_t > 0.4 and not switched:
				switched = true
				_enter_error_world()
			if phase_t >= BLACK_TIME:
				phase = "chase"
				phase_t = 0.0
		"chase":
			black_mat.albedo_color.a = clampf(1.0 - phase_t / 1.5, 0.0, 1.0)
			black.visible = black_mat.albedo_color.a > 0.0
			chase_time += dt
			speed += SPEED_UP * dt
			var target := player.body_pos
			var to := target - fuzz_pos
			var d := to.length()
			if d > 0.001:
				fuzz_pos += to / d * minf(speed * dt, d)
			_place_fuzz(dt)
			var dist := fuzz.global_position.distance_to(player.head)
			if dist < SCREAM_DIST:
				if not scream.playing:
					scream.play()
				var k := clampf(1.0 - (dist - TOUCH_DIST) / (SCREAM_DIST - TOUCH_DIST), 0.0, 1.0)
				scream.volume_db = lerpf(-30.0, -8.0, k)
			if dist < TOUCH_DIST or fuzz_pos.distance_to(target) < TOUCH_DIST * 0.6:
				_caught()
		"caught":
			# it stays right in your face, screaming
			var f := -player.head_basis.z
			fuzz.global_position = player.head + f * 0.55 - Vector3(0, 0.15, 0)
			if phase_t >= CRASH_AFTER:
				crashed = true
				crash_fn.call()


## Hop toward you (it goes straight through anything in its way).
func _place_fuzz(dt: float) -> void:
	hop_t += dt * (1.6 + speed * 0.25)
	var hop := absf(sin(hop_t * PI)) * 0.45
	fuzz.global_position = fuzz_pos + Vector3(0, hop, 0)
	var look := player.head - fuzz.global_position
	look.y = 0.0
	if look.length() > 0.01:
		fuzz.global_transform.basis = Basis(Vector3.UP, atan2(look.x, look.z))


func _caught() -> void:
	phase = "caught"
	phase_t = 0.0
	text.visible = true
	scream.volume_db = -6.0
	if not scream.playing:
		scream.play()
	player.haptic(player.hands[0], 1.0, 0.5)
	player.haptic(player.hands[1], 1.0, 0.5)
	# the badge is yours now (saved straight away, before the crash)
	player.badge = true
	main.save_shop()


## Everything that makes the spawn the ERROR world.
func _enter_error_world() -> void:
	visible = true
	var game: Game = main.game
	game.stop_round(true)
	for b in game.bots:
		b.set_active(false)
	main.mining.visible = false
	main.mining.crashed = true
	var gl = main.glowshrooms
	if gl.away:
		gl._go_home()
	gl.visible = false
	if gl.music:
		gl.music.stop()
	level.set_error_world(true)
	main.ui.error_mode = true
	main.ui.labels_dirty = true
	main.ui.dirty = true
	main.spawn_mirror.set_broken()
	# wake up at the spawn, facing the meadow
	player.pinned = false
	player.room_mode = false
	player.yaw = 0.0
	player.rig_basis = Basis.IDENTITY
	player.rig_pos = level.spawn - player.rig_basis * player.head_local
	player.vel = Vector3.ZERO
	player.reset_hands()
	# the Hollow One is waiting far across the meadow
	fuzz_pos = level.spawn + Vector3(0, 0, -START_DIST)
	fuzz_pos.y = 0.36
	_place_fuzz(0.0)
	ambience.play()


## Freeze everything for a moment, then close the game.
func _crash() -> void:
	AudioServer.set_bus_mute(0, true)
	get_tree().paused = true
	get_tree().create_timer(1.0, true).timeout.connect(func() -> void: get_tree().quit())
