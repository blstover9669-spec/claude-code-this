class_name VoiceChat
extends Node3D
## Voice chat in online rooms. Your microphone is squeezed small (8,000 sound
## samples a second, one byte each) and goes to everyone in your room through
## the host; their voices come out of their fuzzes, so you hear where they are.
## It only sends while you're talking.
##   - VOICE on the SERVERS board turns it all off (no microphone, no voices)
##   - MUTE, left of someone's name tag, stops hearing just them
## It also listens while the "You're not alone" scare waits for you to talk.

const RATE := 8000
## samples in one voice packet: 40 ms
const CHUNK := 320
## the first byte of a voice packet
const PKT := 5
## quietest that counts as talking (and how far over the room's hum)
const TALK_MIN := 0.015
const TALK_OVER := 3.0
const HANG := 0.35
const MUTE_GREY := Color("#adb5bd")
const MUTE_RED := Color("#ff6b6b")

var main
var net: Net
var player: VRPlayer
var sfx: Sfx
var font: Font
var btn_shader: Shader
## VOICE on the SERVERS board (saved)
var on := true
## the scare wants to hear you even without a room
var listen := false
## who you muted: their ID (or "slot:N" when it's hidden)
var muted := {}
var mic_player: AudioStreamPlayer
var capture: AudioEffectCapture
var mic_bus := -1
## the microphone really hears something (it's allowed, and it works)
var mic_ok := false
## you're talking right now (loud enough, and a moment after)
var speaking := false
var level := 0.0
var hum := 0.01
var talk_until := 0.0
var out := PackedFloat32Array()
var acc := 0.0
var acc_n := 0
var phase := 0.0
var step := 44100.0 / RATE
var seq := 0
## slot -> {"player": AudioStreamPlayer (2D, louder the closer they are), "pb": playback, "av": their fuzz}
var voices := {}
## MUTE buttons: slot -> {"mesh", "label", "mat", "inside", "cool"}
var mute_btns := {}
## for the self-test: no real microphone; samples (mono, at the mix rate) go
## in fake_mic instead, and hand positions to poke with
var test_mode := false
var fake_mic := PackedFloat32Array()
## asked the headset for the microphone already (it asks the player once)
var asked := false
var fake_hands: Array = []
var sent := 0
var heard := 0
var clock := 0.0
static var _dec := PackedFloat32Array()


func setup(p_main) -> void:
	main = p_main
	net = main.net
	player = main.player
	sfx = main.sfx
	font = main.fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	step = AudioServer.get_mix_rate() / float(RATE)


# ================================================================== the code

## A sound sample (-1..1) -> one byte: loudness on a curve (quiet sounds keep
## more detail), and the top bit for below zero.
static func squeeze(x: float) -> int:
	var s := clampf(x, -1.0, 1.0)
	var q := int(log(1.0 + 255.0 * absf(s)) / log(256.0) * 127.0 + 0.5)
	return (q | 128) if s < 0.0 else q


## One byte back to a sound sample.
static func unsqueeze(b: int) -> float:
	if _dec.is_empty():
		_dec.resize(256)
		for i in range(256):
			var m := (pow(256.0, (i & 127) / 127.0) - 1.0) / 255.0
			_dec[i] = -m if (i & 128) != 0 else m
	return _dec[b & 255]


# ============================================================ the microphone

func _mic_wanted() -> bool:
	return on and (net.in_room() or listen)


func _start_mic() -> void:
	if mic_bus < 0:
		mic_bus = AudioServer.bus_count
		AudioServer.add_bus(mic_bus)
		AudioServer.set_bus_name(mic_bus, "Mic")
		# (muted: you don't hear yourself; the capture still gets it)
		AudioServer.set_bus_mute(mic_bus, true)
		capture = AudioEffectCapture.new()
		capture.buffer_length = 0.5
		AudioServer.add_bus_effect(mic_bus, capture)
	if OS.get_name() == "Android" and not OS.get_granted_permissions().has("android.permission.RECORD_AUDIO"):
		# the headset asks the player first (once); we start once it's allowed
		if asked:
			return
		asked = true
		if not get_tree().on_request_permissions_result.is_connected(_on_permission):
			get_tree().on_request_permissions_result.connect(_on_permission)
		if not OS.request_permission("RECORD_AUDIO"):
			return
	mic_player = AudioStreamPlayer.new()
	mic_player.stream = AudioStreamMicrophone.new()
	mic_player.bus = "Mic"
	add_child(mic_player)
	mic_player.play()


func _on_permission(perm: String, granted: bool) -> void:
	if granted and perm.contains("RECORD_AUDIO") and mic_player == null and _mic_wanted():
		_start_mic()


func _stop_mic() -> void:
	if mic_player:
		mic_player.stop()
		mic_player.queue_free()
		mic_player = null
	if capture:
		capture.clear_buffer()
	speaking = false
	out.clear()


## What the microphone heard since last time: down to 8,000 samples a second,
## then 40 ms at a time: how loud, and (while you talk) off to the room.
func _read_mic(now: float) -> void:
	var frames := PackedFloat32Array()
	if test_mode:
		frames = fake_mic
		fake_mic = PackedFloat32Array()
	elif capture:
		var n := capture.get_frames_available()
		if n <= 0:
			return
		for f in capture.get_buffer(n):
			frames.append((f.x + f.y) * 0.5)
	for s in frames:
		if not mic_ok and absf(s) > 1e-5:
			mic_ok = true
		acc += s
		acc_n += 1
		phase += 1.0
		if phase >= step:
			phase -= step
			out.append(acc / acc_n)
			acc = 0.0
			acc_n = 0
	while out.size() >= CHUNK:
		var chunk := out.slice(0, CHUNK)
		out = out.slice(CHUNK)
		var sum := 0.0
		for x in chunk:
			sum += x * x
		hear_level(sqrt(sum / CHUNK), now)
		if speaking and net.in_room():
			_send(chunk)


## How loud you are: talking is well over the room's hum (which it follows
## slowly), and keeps going a moment after.
## How wide a mouth opens for this loudness (0 quiet .. 1 loud).
static func talk_open_of(rms: float) -> float:
	return clampf((rms - TALK_MIN) / (TALK_MIN * 4.0), 0.0, 1.0)


## Yours, while you talk (for your mirror self's mouth).
func talk_open() -> float:
	return talk_open_of(level) if speaking else 0.0


func hear_level(rms: float, now: float) -> void:
	level = rms
	hum = lerpf(hum, rms, 0.25 if rms < hum else 0.004)
	if rms > maxf(TALK_MIN, hum * TALK_OVER):
		talk_until = now + HANG
	speaking = now < talk_until


func _send(chunk: PackedFloat32Array) -> void:
	var b := PackedByteArray()
	b.resize(3 + chunk.size())
	b[0] = PKT
	b[1] = maxi(net.my_slot, 0)
	b[2] = seq & 255
	seq += 1
	for i in range(chunk.size()):
		b[3 + i] = squeeze(chunk[i])
	net.send_voice(b)
	sent += 1


# ================================================================ the voices

func _key(s: int) -> String:
	var pid := str(net.players.get(s, {}).get("pid", ""))
	return pid if pid != "" else "slot:%d" % s


func is_muted(s: int) -> bool:
	return muted.has(_key(s))


func toggle_mute(s: int) -> void:
	var k := _key(s)
	if muted.has(k):
		muted.erase(k)
	else:
		muted[k] = true
	main.ui.toast(("Muted " if muted.has(k) else "Unmuted ") + str(net.players.get(s, {}).get("name", "?")), Color("#cbb8f0"))


## A voice packet from someone in the room: out of their fuzz.
func hear(s: int, pkt: PackedByteArray) -> void:
	heard += 1
	if not on or is_muted(s) or s == net.my_slot or pkt.size() <= 3:
		return
	# the vents: only the people in there hear each other
	if bool(net.players.get(s, {}).get("vents", false)) != (main.vents != null and main.vents.hidden()):
		return
	var v := _voice_for(s)
	if v.is_empty():
		return
	var pb: AudioStreamGeneratorPlayback = v["pb"]
	var n := pkt.size() - 3
	if pb.get_frames_available() < n:
		return # we're behind: skip a bit
	var frames := PackedVector2Array()
	frames.resize(n)
	var sq := 0.0
	for i in range(n):
		var x := unsqueeze(pkt[3 + i])
		frames[i] = Vector2(x, x)
		sq += x * x
	pb.push_buffer(frames)
	# their fuzz's mouth opens with how loud this bit was
	var a = v.get("av")
	if a != null and is_instance_valid(a) and a.has_method("set_talk"):
		a.set_talk(talk_open_of(sqrt(sq / maxf(n, 1))), clock)


## How loud someone's voice is from where you are: full within 3 m.
func _voice_db(a: RemoteAvatar) -> float:
	var g: float = sfx.near(a.body_root.global_position, 3.0, 30.0) * 1.6
	return linear_to_db(maxf(g, 0.0001))


func _voice_for(s: int) -> Dictionary:
	var v: Dictionary = voices.get(s, {})
	if not v.is_empty() and is_instance_valid(v["player"]):
		return v
	var a: RemoteAvatar = net.avatars.get(s)
	if a == null or not is_instance_valid(a):
		return {}
	var p := AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.5
	p.stream = gen
	p.volume_db = _voice_db(a)
	add_child(p)
	p.play()
	v = {"player": p, "pb": p.get_stream_playback(), "av": a}
	voices[s] = v
	return v


# =================================================================== update

func update(dt: float, now: float) -> void:
	clock = now
	var want := _mic_wanted()
	if want and mic_player == null and not test_mode:
		_start_mic()
	elif not want and mic_player != null:
		_stop_mic()
	if want:
		_read_mic(now)
	for s in voices.keys():
		var v: Dictionary = voices[s]
		if not is_instance_valid(v["player"]) or not net.players.has(s) or not is_instance_valid(v["av"]):
			if is_instance_valid(v["player"]):
				(v["player"] as Node).queue_free()
			voices.erase(s)
		else:
			# 2D, louder the closer they are
			(v["player"] as AudioStreamPlayer).volume_db = _voice_db(v["av"])
	_mute_buttons(now)


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


## MUTE: on other players' rows on the scoreboard (left of BAN).
func _mute_buttons(now: float) -> void:
	var show_them := on and net.in_room()
	for s in mute_btns.keys():
		if not show_them or not net.avatars.has(s):
			(mute_btns[s]["mesh"] as Node).queue_free()
			mute_btns.erase(s)
	if not show_them:
		return
	var ui: GameUI = main.ui
	for s in net.avatars:
		var a: RemoteAvatar = net.avatars[s]
		if not is_instance_valid(a) or a.dissolving >= 0.0:
			continue
		if not mute_btns.has(s):
			mute_btns[s] = _make_btn()
		var mb: Dictionary = mute_btns[s]
		var mesh: MeshInstance3D = mb["mesh"]
		mesh.visible = ui.on_board(a)
		if not mesh.visible:
			continue
		var m := is_muted(s)
		(mb["label"] as Label3D).text = "MUTED" if m else "MUTE"
		(mb["mat"] as ShaderMaterial).set_shader_parameter("color", MUTE_RED if m else MUTE_GREY)
		mesh.global_transform = ui.row_button(a, 1)
		var at := mesh.global_position
		var inv := mesh.global_transform.affine_inverse()
		for hi in range(2):
			var lp: Vector3 = inv * _hand(hi)
			var inside := absf(lp.x) < GameUI.ROW_BTN.x * 0.5 and absf(lp.y) < GameUI.ROW_BTN.y * 0.5 \
				and lp.z < 0.01 + VRPlayer.HAND_R + 0.01 and lp.z > -0.08
			if inside and not mb["inside"][hi] and now > float(mb["cool"]):
				mb["cool"] = now + 0.6
				sfx.click(at)
				toggle_mute(s)
			mb["inside"][hi] = inside


func _make_btn() -> Dictionary:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(GameUI.ROW_BTN.x, GameUI.ROW_BTN.y, 0.02)
	mesh.mesh = bx
	var mat := ShaderMaterial.new()
	mat.shader = btn_shader
	mat.set_shader_parameter("size", GameUI.ROW_BTN)
	mat.set_shader_parameter("color", MUTE_GREY)
	mesh.material_override = mat
	mesh.top_level = true
	add_child(mesh)
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.modulate = Color("#2a1640")
	l.outline_size = 0
	l.text = "MUTE"
	l.pixel_size = 0.0005
	l.position = Vector3(0, 0, 0.012)
	mesh.add_child(l)
	return {"mesh": mesh, "label": l, "mat": mat, "inside": [false, false], "cool": 0.0}
