class_name VoiceChat
extends Node3D
## Voice chat in online rooms (V2.5: upgraded).
## Your microphone gets cleaned up first: rumble and hiss filtered out, quiet
## and loud voices evened out (so everyone is about as loud), never clipping.
## Then it's sent at 16,000 sound samples a second (twice the detail it had,
## so S, F and T sounds come through) squeezed to half a byte a sample (ADPCM),
## so it's no bigger than before: 40 ms at a time, to everyone in your room
## through the host. It only sends while you're talking, starting with the bit
## from just before (first words aren't cut off) and fading at both ends (no
## clicks).
## Voices come out of each fuzz's mouth in 3D: you hear where someone is (left,
## right, behind you) and how far away. Each voice waits a moment (0.1 s)
## before it plays, so bumpy internet doesn't make it crackle, and it never
## falls far behind.
## A speaker icon on each player's scoreboard row lights up green while they
## talk (yours too, so you know your mic works); red and crossed out: muted
## (or, on yours, your mic is off).
##   - VOICE on the SERVERS board: VOICE ON -> MIC OFF (you hear everyone,
##     nobody hears you) -> VOICE OFF (no microphone, no voices) -> VOICE ON
##   - MUTE, on someone's scoreboard row, stops hearing just them
## It also listens while the "You're not alone" scare waits for you to talk.

const RATE := 16000
## samples in one voice packet: 40 ms
const CHUNK := 640
## the first byte of a voice packet: PKT2 now; PKT the old one-byte code (8,000
## a second), still understood
const PKT := 5
const PKT2 := 6
## a PKT2 packet: kind, who, number, where the code starts (3 bytes), sound
const HEAD := 6
## quietest that counts as talking (and how far over the room's hum)
const TALK_MIN := 0.015
const TALK_OVER := 3.0
const HANG := 0.35
## evening voices out: how loud a voice is made, and how far it may be turned
## up or down
const AGC_TARGET := 0.12
const AGC_MAX := 3.0
const AGC_MIN := 0.6
## the wait before a voice plays, the most it may fall behind, and how much it
## keeps ready to play
const START_S := 0.1
const MAX_S := 0.45
const AHEAD_S := 0.08
## (V2.7.0) a voice quiet this long starts fresh (any packet number goes)
const FRESH_S := 1.0
## 3D: full loudness within this far, nothing at all past this
const NEAR_M := 3.0
const FAR_M := 40.0
const MUTE_GREY := Color("#adb5bd")
const MUTE_RED := Color("#ff6b6b")
const ICON_IDLE := Color("#adb5bd")
const ICON_TALK := Color("#51cf66")
const ICON_OFF := Color("#ff6b6b")
## ADPCM: the step sizes, and how the step changes after each code
const STEPS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97,
	107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963,
	1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
	7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const STEP_MOVE := [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]
## the scoreboard's speaker icon
const ICON_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.68, 0.71, 0.74, 1.0);
uniform float talk = 0.0;
uniform float crossed = 0.0;
float box(vec2 p, vec2 b) { vec2 d = abs(p) - b; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	// a little box with a cone opening to the right
	float b = box(p - vec2(-0.52, 0.0), vec2(0.12, 0.16));
	float t = clamp((p.x + 0.4) / 0.36, 0.0, 1.0);
	float cone = max(abs(p.y) - mix(0.16, 0.44, t), max(-0.4 - p.x, p.x + 0.04));
	float a = 1.0 - smoothstep(0.0, 0.05, min(b, cone));
	// sound waves while talking (two when loud)
	float r = length(p - vec2(-0.12, 0.0));
	float wedge = step(abs(p.y), (p.x + 0.12) * 1.2);
	float w1 = (1.0 - smoothstep(0.0, 0.05, abs(r - 0.38) - 0.06)) * wedge * step(0.02, talk);
	float w2 = (1.0 - smoothstep(0.0, 0.05, abs(r - 0.64) - 0.06)) * wedge * step(0.4, talk);
	a = max(a, max(w1, w2));
	// a red line across: muted (or your mic is off)
	float ln = (1.0 - smoothstep(0.0, 0.05, abs(p.x + p.y) * 0.7071 - 0.08)) * step(length(p), 0.86) * crossed;
	vec3 c = mix(color.rgb, vec3(1.0, 0.27, 0.27), ln);
	a = max(a, ln);
	// on a dark round backing, so it shows on the board
	float bg = 1.0 - smoothstep(0.9, 0.97, length(p));
	ALBEDO = mix(vec3(0.11, 0.07, 0.2), c, a);
	ALPHA = max(bg * 0.9, a);
}
"""


## Someone's voice: where it plays (their fuzz's mouth), what's waiting to
## play, and how loud the bit playing now is.
class Voice:
	var player: AudioStreamPlayer3D
	var pb: AudioStreamGeneratorPlayback
	var av: Node3D
	var q := PackedFloat32Array()
	var playing := false
	var seq := -1
	var got := -1.0
	var cap := 0
	var level := 0.0
	var pushed := 0


var main
var net: Net
var player: VRPlayer
var sfx: Sfx
var font: Font
var btn_shader: Shader
var icon_shader: Shader
## VOICE on the SERVERS board (saved): voice chat at all, and your microphone
var on := true
var mic_on := true
## the scare wants to hear you even without a room
var listen := false
## (build 108) GUS hears you too: tap.call(40 ms of sound, is that you talking?)
var tap := Callable()
## who you muted: their ID (or "slot:N" when it's hidden)
var muted := {}
var mic_player: AudioStreamPlayer
var capture: AudioEffectCapture
var mic_bus := -1
## the microphone really hears something (it's allowed, and it works)
var mic_ok := false
## you're talking right now (loud enough, and a moment after)
var speaking := false
## sending right now (talking, in a room, with your mic on)
var sending := false
var level := 0.0
var hum := 0.01
var talk_until := 0.0
## evening out: how loud your talking is, and how much it's turned up
var speech := AGC_TARGET
var gain := 1.0
var out := PackedFloat32Array()
## the bit before the one being sent (it goes first when you start talking)
var pre := PackedFloat32Array()
var acc := 0.0
var acc_n := 0
var phase := 0.0
var step := 48000.0 / RATE
var seq := 0
## where the ADPCM code is (carried on from packet to packet)
var enc := PackedInt32Array([0, 0])
## slot -> Voice
var voices := {}
## MUTE buttons: slot -> {"mesh", "label", "mat", "inside", "cool"}
var mute_btns := {}
## speaker icons on the scoreboard: slot (-1: yours) -> {"mesh", "mat"}
var icons := {}
## for the self-test: no real microphone; samples (mono, at the mix rate) go
## in fake_mic instead, and hand positions to poke with
var test_mode := false
var fake_mic := PackedFloat32Array()
## asked the headset for the microphone already (it asks the player once)
var asked := false
var fake_hands: Array = []
var sent := 0
## (self-test) the packets sent
var test_sent: Array = []
var heard := 0
var dropped := 0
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
	icon_shader = Shader.new()
	icon_shader.code = ICON_SHADER
	step = AudioServer.get_mix_rate() / float(RATE)


# ================================================================ the codes

## The old code: a sound sample (-1..1) -> one byte: loudness on a curve
## (quiet sounds keep more detail), and the top bit for below zero.
static func squeeze(x: float) -> int:
	var s := clampf(x, -1.0, 1.0)
	var q := int(log(1.0 + 255.0 * absf(s)) / log(256.0) * 127.0 + 0.5)
	return (q | 128) if s < 0.0 else q


## One byte of the old code back to a sound sample.
static func unsqueeze(b: int) -> float:
	if _dec.is_empty():
		_dec.resize(256)
		for i in range(256):
			var m := (pow(256.0, (i & 127) / 127.0) - 1.0) / 255.0
			_dec[i] = -m if (i & 128) != 0 else m
	return _dec[b & 255]


## Sound (-1..1) -> half a byte a sample (IMA ADPCM): each sample is a small
## step up or down from the last one, and the steps grow or shrink to fit how
## loud it is. st = [last sample, step size], carried on from chunk to chunk.
## Written into `b` from byte `at` on (two samples a byte, the first low).
static func adpcm_encode(x: PackedFloat32Array, st: PackedInt32Array, b: PackedByteArray, at: int) -> void:
	var pred := st[0]
	var idx := st[1]
	for i in range(x.size()):
		var s := clampi(int(x[i] * 32767.0), -32768, 32767)
		var stp: int = STEPS[idx]
		var diff := s - pred
		var nib := 0
		if diff < 0:
			nib = 8
			diff = -diff
		var delta := stp >> 3
		if diff >= stp:
			nib |= 4
			diff -= stp
			delta += stp
		stp >>= 1
		if diff >= stp:
			nib |= 2
			diff -= stp
			delta += stp
		stp >>= 1
		if diff >= stp:
			nib |= 1
			delta += stp
		pred = clampi(pred - delta if (nib & 8) != 0 else pred + delta, -32768, 32767)
		idx = clampi(idx + int(STEP_MOVE[nib]), 0, 88)
		var k := at + (i >> 1)
		if (i & 1) == 0:
			b[k] = nib
		else:
			b[k] = b[k] | (nib << 4)
	st[0] = pred
	st[1] = idx


## Half a byte a sample back to sound, added onto `out`.
static func adpcm_decode(b: PackedByteArray, at: int, n: int, pred: int, idx: int, out: PackedFloat32Array) -> void:
	var base := out.size()
	out.resize(base + n)
	for i in range(n):
		var byte := b[at + (i >> 1)]
		var nib := (byte & 15) if (i & 1) == 0 else (byte >> 4)
		var stp: int = STEPS[idx]
		var delta := stp >> 3
		if (nib & 4) != 0:
			delta += stp
		if (nib & 2) != 0:
			delta += stp >> 1
		if (nib & 1) != 0:
			delta += stp >> 2
		pred = clampi(pred - delta if (nib & 8) != 0 else pred + delta, -32768, 32767)
		idx = clampi(idx + int(STEP_MOVE[nib]), 0, 88)
		out[base + i] = pred / 32768.0


## A voice packet: kind, who's talking, its number, where the code starts,
## then the sound.
static func pack(slot: int, number: int, x: PackedFloat32Array, st: PackedInt32Array) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(HEAD + (x.size() + 1) / 2)
	b[0] = PKT2
	b[1] = slot & 255
	b[2] = number & 255
	var p0 := st[0] & 0xffff
	b[3] = p0 & 255
	b[4] = (p0 >> 8) & 255
	b[5] = st[1]
	adpcm_encode(x, st, b, HEAD)
	return b


## The sound in a voice packet (either code), added onto `out` at 16,000 a second.
static func unpack(pkt: PackedByteArray, out: PackedFloat32Array) -> void:
	if pkt.size() > HEAD and pkt[0] == PKT2:
		var pred := pkt[3] | (pkt[4] << 8)
		if pred >= 32768:
			pred -= 65536
		adpcm_decode(pkt, HEAD, (pkt.size() - HEAD) * 2, pred, clampi(pkt[5], 0, 88), out)
	elif pkt.size() > 3 and pkt[0] == PKT:
		# (the old code is 8,000 a second: each sample twice)
		var base := out.size()
		out.resize(base + (pkt.size() - 3) * 2)
		for i in range(3, pkt.size()):
			var x := unsqueeze(pkt[i])
			out[base + (i - 3) * 2] = x
			out[base + (i - 3) * 2 + 1] = x


# ============================================================ the microphone

## (V2.7.0) Once it's on it stays on (with VOICE ON and the mic on), even
## after you leave a room: turning a microphone off and on again could leave
## it silent, so your voice didn't reach anyone in the next room. Nothing is
## sent while you're not in a room.
func _mic_wanted() -> bool:
	return on and mic_on and (net.in_room() or listen or tap.is_valid() or mic_player != null)


func _start_mic() -> void:
	if mic_bus < 0:
		mic_bus = AudioServer.bus_count
		AudioServer.add_bus(mic_bus)
		AudioServer.set_bus_name(mic_bus, "Mic")
		# (muted: you don't hear yourself; the capture still gets it)
		AudioServer.set_bus_mute(mic_bus, true)
		# the clean-up: no rumble or wind, no hiss (nothing over what 16,000 a
		# second can carry), quiet and loud evened out, never clipping
		var hp := AudioEffectHighPassFilter.new()
		hp.cutoff_hz = 100.0
		AudioServer.add_bus_effect(mic_bus, hp)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 7000.0
		AudioServer.add_bus_effect(mic_bus, lp)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -22.0
		comp.ratio = 3.0
		comp.attack_us = 4000.0
		comp.release_ms = 180.0
		comp.gain = 6.0
		AudioServer.add_bus_effect(mic_bus, comp)
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		AudioServer.add_bus_effect(mic_bus, lim)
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
	sending = false
	out.clear()
	pre.clear()


## What the microphone heard since last time: down to 16,000 samples a
## second, then 40 ms at a time: how loud, and (while you talk) off to the room.
func _read_mic(now: float) -> void:
	if test_mode:
		_take(fake_mic)
		fake_mic = PackedFloat32Array()
	elif capture:
		var n := capture.get_frames_available()
		if n <= 0:
			return
		var buf := capture.get_buffer(n)
		var mono := PackedFloat32Array()
		mono.resize(buf.size())
		for i in range(buf.size()):
			mono[i] = (buf[i].x + buf[i].y) * 0.5
		_take(mono)
	while out.size() >= CHUNK:
		var chunk := out.slice(0, CHUNK)
		out = out.slice(CHUNK)
		var sum := 0.0
		for x in chunk:
			sum += x * x
		var rms := sqrt(sum / CHUNK)
		hear_level(rms, now)
		if tap.is_valid():
			tap.call(chunk, speaking)
		var can := net.in_room() and mic_on
		if speaking and can:
			# louder or softer to even it out (following your talking slowly)
			speech = lerpf(speech, maxf(rms, 0.004), 0.08)
			gain = lerpf(gain, clampf(AGC_TARGET / speech, AGC_MIN, AGC_MAX), 0.15)
			if not sending and pre.size() == CHUNK:
				# just started: the bit from just before goes first, fading in
				_send(_shape(pre, 1))
			sending = true
			_send(_shape(chunk, 0))
		elif sending:
			# just stopped: one more bit, fading out
			if can:
				_send(_shape(chunk, -1))
			sending = false
		pre = chunk


## Microphone samples (at the mix rate) down to 16,000 a second.
func _take(frames: PackedFloat32Array) -> void:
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


## A chunk turned up or down (never clipping), and faded in (1) or out (-1).
func _shape(chunk: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(chunk.size())
	var n := chunk.size()
	for i in range(n):
		var x := chunk[i] * gain
		var a := absf(x)
		if a > 0.8:
			x = signf(x) * (0.8 + 0.2 * (1.0 - exp(-(a - 0.8) * 5.0)))
		if fade == 1:
			x *= float(i) / n
		elif fade == -1:
			x *= 1.0 - float(i) / n
		y[i] = x
	return y


## How wide a mouth opens for this loudness (0 quiet .. 1 loud).
static func talk_open_of(rms: float) -> float:
	return clampf((rms - TALK_MIN) / (TALK_MIN * 4.0), 0.0, 1.0)


## Yours, while you talk (for your mirror self's mouth).
func talk_open() -> float:
	return talk_open_of(level) if speaking else 0.0


## How loud you are: talking is well over the room's hum (which it follows
## slowly), and keeps going a moment after.
func hear_level(rms: float, now: float) -> void:
	level = rms
	hum = lerpf(hum, rms, 0.25 if rms < hum else 0.004)
	if rms > maxf(TALK_MIN, hum * TALK_OVER):
		talk_until = now + HANG
	speaking = now < talk_until


func _send(chunk: PackedFloat32Array) -> void:
	var b := pack(maxi(net.my_slot, 0), seq, chunk, enc)
	seq += 1
	net.send_voice(b)
	sent += 1
	if test_mode:
		test_sent.append(b)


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


## A voice packet from someone in the room: it waits its turn, then plays out
## of their fuzz's mouth.
func hear(s: int, pkt: PackedByteArray) -> void:
	heard += 1
	if not on or is_muted(s) or s == net.my_slot or pkt.size() <= 3:
		return
	# the vents: only the people in there hear each other
	if bool(net.players.get(s, {}).get("vents", false)) != (main.vents != null and main.vents.hidden()):
		return
	var v := _voice_for(s)
	if v == null:
		return
	var number := pkt[2]
	# (V2.7.0: after a second of nothing it's a fresh start; their game may
	# have started over, counting from 0 again, and every packet looked late)
	if v.seq >= 0 and clock - v.got < FRESH_S:
		var gap := (number - v.seq) & 255
		if gap == 0 or gap > 200:
			# the same one again, or one that came too late: skip it
			dropped += 1
			return
	v.seq = number
	v.got = clock
	unpack(pkt, v.q)
	if v.q.size() > int(MAX_S * RATE):
		# far behind (a burst after a stall): catch up
		v.q = v.q.slice(v.q.size() - int(START_S * RATE))


func _voice_for(s: int) -> Voice:
	var v: Voice = voices.get(s)
	if v != null and is_instance_valid(v.player):
		return v
	var a: RemoteAvatar = net.avatars.get(s)
	if a == null or not is_instance_valid(a):
		return null
	var p := AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.5
	p.stream = gen
	# out of their mouth, in 3D: louder close, quieter further, where they are
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = NEAR_M
	p.max_distance = FAR_M
	p.max_db = 3.0
	p.volume_db = 3.0
	p.attenuation_filter_cutoff_hz = 20500.0
	# (the SETTINGS VOICES bar)
	p.bus = "Voice"
	p.position = Vector3(0, -0.06, 0.32)
	a.body_root.add_child(p)
	p.play()
	v = Voice.new()
	v.player = p
	v.pb = p.get_stream_playback()
	v.av = a
	v.cap = v.pb.get_frames_available()
	voices[s] = v
	return v


## Keep someone's voice playing smoothly: start once a little has come in,
## keep the player a bit ahead, and their mouth opens with what plays.
func _play(v: Voice) -> void:
	if not v.playing:
		if v.q.size() >= int(START_S * RATE) or (not v.q.is_empty() and clock - v.got > 0.12):
			v.playing = true
		else:
			return
	var filled := v.cap - v.pb.get_frames_available()
	var n := mini(v.q.size(), int(AHEAD_S * RATE) - filled)
	if n > 0:
		var frames := PackedVector2Array()
		frames.resize(n)
		var sq := 0.0
		for i in range(n):
			var x := v.q[i]
			frames[i] = Vector2(x, x)
			sq += x * x
		v.pb.push_buffer(frames)
		v.q = v.q.slice(n)
		v.pushed += n
		v.level = sqrt(sq / n)
		if v.av != null and is_instance_valid(v.av) and v.av.has_method("set_talk"):
			v.av.set_talk(talk_open_of(v.level), clock)
	elif v.q.is_empty() and filled <= 0:
		# it all played: wait for more before starting again
		v.playing = false
		v.level = 0.0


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
	elif sending or speaking:
		sending = false
		speaking = false
	for s in voices.keys():
		var v: Voice = voices[s]
		if not is_instance_valid(v.player) or not net.players.has(s) or not is_instance_valid(v.av):
			if is_instance_valid(v.player):
				v.player.queue_free()
			voices.erase(s)
		else:
			_play(v)
	_mute_buttons(now)
	_icons()


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


## Speaker icons on the scoreboard rows (yours and everyone's in the room).
func _icons() -> void:
	var show_them := on and net.in_room()
	var ui: GameUI = main.ui
	var want := {}
	if show_them:
		for s in net.avatars:
			var a: RemoteAvatar = net.avatars[s]
			if is_instance_valid(a) and a.dissolving < 0.0 and ui.on_board(a):
				want[s] = a
		if ui.on_board(player):
			want[-1] = player
	for s in icons.keys():
		if not want.has(s):
			(icons[s]["mesh"] as Node).queue_free()
			icons.erase(s)
	for s in want:
		if not icons.has(s):
			icons[s] = _make_icon()
		var ic: Dictionary = icons[s]
		var mesh: MeshInstance3D = ic["mesh"]
		mesh.global_transform = ui.row_icon(want[s])
		var talk := 0.0
		var off := false
		if s == -1:
			off = not mic_on
			talk = talk_open() if sending else 0.0
		else:
			off = is_muted(s)
			var v: Voice = voices.get(s)
			if v != null and v.playing and not off:
				talk = maxf(talk_open_of(v.level), 0.05)
		var mat: ShaderMaterial = ic["mat"]
		mat.set_shader_parameter("color", ICON_OFF if off else (ICON_TALK if talk > 0.0 else ICON_IDLE))
		mat.set_shader_parameter("talk", talk)
		mat.set_shader_parameter("crossed", 1.0 if off else 0.0)
		ic["talk"] = talk
		ic["off"] = off


func _make_icon() -> Dictionary:
	var mesh := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(GameUI.ROW_ICON, GameUI.ROW_ICON)
	mesh.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = icon_shader
	mesh.material_override = mat
	mesh.top_level = true
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	return {"mesh": mesh, "mat": mat, "talk": 0.0, "off": false}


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
	# (build 84) bigger too, so MUTED just fits
	l.pixel_size = GameUI.ROW_BTN.x * 0.88 / maxf(1.0, font.get_string_size("MUTED", HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
	l.set_meta("room", GameUI.ROW_BTN.x * 0.9)
	l.position = Vector3(0, 0, 0.012)
	mesh.add_child(l)
	return {"mesh": mesh, "label": l, "mat": mat, "inside": [false, false], "cool": 0.0}
