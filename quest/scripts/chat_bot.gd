class_name ChatBot
extends Node3D
## (build 108) GUS, the owner's own chatbot: a mushroom standing in the Testing
## place. Only the owner sees him (on the owner's headset, and on the PC he runs
## on), and (build 110) whoever the owner lets (SEE GUS in the role giver); he
## isn't sent to anyone else's game. Everybody has their own talk with him, and
## he knows your name in the game.
##
## His brain, ears and voice are on the owner's PC (GUS.cmd). What your
## microphone hears while you talk goes there; his PC writes down what you said
## ("Hi, how are you?"), thinks of an answer and says it. Over his head you read
## both. There are two ways to him:
##   - the game on that same PC: straight (his program leaves a note, here.json)
##   - anywhere else (build 109): over the servers of the online rooms, locked
##     (chat_way.gd). The key for it comes from our Cloudflare Worker, which only
##     tells it to the owner's sign-in.
## Can't he be reached, his body disappears and a sign stands there: ERROR CANT
## REACH MODEL, and why.

enum { OFF, CHECKING, READY, HEARING, THINKING, TALKING, ERROR }

## where he stands in the room (TestPlace.AT is its middle), and how high his eyes are
const SPOT := Vector3(-4.0, 0, 1.0)
const EYES := 0.86
const COLOR_IDX := 6 # cream, like a mushroom's stem
const RATE := 16000
## what you say: a bit from before you started (40 ms bits), quiet for this long
## and it's over, never longer than this; shorter than that isn't talking
const BEFORE := 12
const QUIET := 0.5
const LONGEST := 14.0
const SHORTEST := 0.32
## looking if he's still there: this often, and this often when he's not
const LOOK_EVERY := 30.0
const RETRY := 8.0
const RED := Color("#ff4d4d")
const SAY := Color("#fff7e6")
const YOU := Color("#b9c3d6")
const ERROR_TITLE := "ERROR CANT REACH MODEL"

var main
var player: VRPlayer
var state := OFF
## why he can't be reached (under ERROR CANT REACH MODEL)
var why := ""
var body: RemoteAvatar
var sign_node: Node3D
var sign_why: Label3D
var say_label: Label3D
var you_label: Label3D
var voice: AudioStreamPlayer3D
## one for asking if he's there, one for talking (they can be at the same time)
var http: HTTPRequest
var http_look: HTTPRequest
## the way from afar, when its key came, and if he was silent there the last time
var far := ChatWay.new()
var far_at := -100000
var far_silent := false
var clock := 0.0
var next_look := 0.0
var since := 0.0
## what he's saying: 16 bit sound, how many a second, when it started
var sound := PackedByteArray()
var sound_rate := 22050.0
var sound_at := 0.0
var sound_len := 0.0
var text_until := 0.0
## (from afar his sound comes squeezed, with how loud he is every 40 ms)
var louds := PackedByteArray()
## what you're saying: on the same PC 16 bit sound, from afar squeezed like the
## voice chat (a quarter as big), with where the squeezing was when you started
var before: Array = []
var said := PackedByteArray()
var said_from := PackedInt32Array([0, 0])
var said_s := 0.0
var squeezing := PackedInt32Array([0, 0])
var quiet := 0.0
var talked := 0.0
var turn := 0.0
var facing := 0.0
var lift := 0.0
## how many times you talked, and what was asked (for the self-test)
var talks := 0
var asked: Array = []
## (self-test) answers instead of the internet: fake.call(path, body, headers) -> {code, json}
var fake := Callable()
static var test_here := ""
var near_is := false
var near_next := 0


func setup(p_main) -> void:
	main = p_main
	player = main.player


# ================================================================ whose he is

## The note his program leaves on the PC it runs on.
static func here_path() -> String:
	if test_here != "":
		return test_here
	if OS.get_name() != "Windows":
		return ""
	return OS.get_environment("APPDATA").path_join("ShroomScrambleGUS").path_join("here.json")


static func here() -> Dictionary:
	var p := here_path()
	if p == "" or not FileAccess.file_exists(p):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	return d if typeof(d) == TYPE_DICTIONARY and str(d.get("token", "")).length() >= 16 else {}


## Yours? The owner's own headsets, the PC he runs on, and whoever the owner
## lets see him.
func mine() -> bool:
	return main.roles.main_owner() or main.roles.gus or not here().is_empty()


## Your name in the game (he hears it with everything you say).
func your_name() -> String:
	return Net.clean_name(player.pname)


## Is this the PC he runs on? (looked up now and then: it's asked every frame)
func near() -> bool:
	if here_path() == "":
		return false
	var t := Time.get_ticks_msec()
	if t >= near_next:
		near_next = t + 4000
		near_is = not here().is_empty()
	return near_is


## The way to him: {near, url, headers} on the same PC, {near: false, url,
## headers} (where the key for the way from afar is), or {why} when there's none.
func way() -> Dictionary:
	var h := here()
	if not h.is_empty():
		if not bool(h.get("on", false)):
			return {"why": str(h.get("why", "")) if str(h.get("why", "")) != "" else "THE PC IS OFF"}
		return {"url": "http://127.0.0.1:%d" % int(h.get("port", 0)), "headers": ["Authorization: Bearer " + str(h["token"]), "X-Name: " + your_name()], "near": true}
	var pf: PlayFab = main.playfab
	if pf == null or pf.state != "in":
		return {"why": "NOT SIGNED IN TO PLAYFAB"}
	if pf.worker == "":
		return {"why": "NO WORKER"}
	# (not the owner: the Worker wants to see the owner's stamp for it)
	return {"url": pf.worker.trim_suffix("/") + "/bot/way", "headers": ["X-Ticket: " + pf.ticket], "near": false,
		"show": {} if main.roles.main_owner() else {"pass": main.roles.gus_pass()}}


# ============================================================== in and out

## You came into the Testing place.
func enter(room: Node3D) -> void:
	if state != OFF or not mine():
		return
	_build(room)
	_go(CHECKING)
	_look_for_him()


## (build 110) The owner lets you see him, or not any more, while you're there.
func allowed_changed() -> void:
	if state != OFF and not mine():
		leave()
	elif state == OFF and mine() and main.test_place != null and main.test_place.inside and main.test_place.room != null:
		enter(main.test_place.room)


## You left it (the room, and what stood in it, goes away).
func leave() -> void:
	if state == OFF:
		return
	state = OFF
	main.voice.tap = Callable()
	for h in [http, http_look]:
		if h != null and is_instance_valid(h):
			h.cancel_request()
			h.queue_free()
	http = null
	http_look = null
	far.close()
	far.key = PackedByteArray()
	for n in [body, sign_node, say_label, you_label]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	body = null
	sign_node = null
	say_label = null
	you_label = null
	voice = null
	said = PackedByteArray()
	before.clear()


func _build(room: Node3D) -> void:
	body = RemoteAvatar.new()
	room.add_child(body)
	body.setup(main.level.meshes, main.fonts, main.level.phys, main.fx)
	body.set_profile("GUS", COLOR_IDX, "cap", "", false)
	body.set_role("", false, "", Color.WHITE, false)
	body.visible = false
	voice = AudioStreamPlayer3D.new()
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	voice.unit_size = VoiceChat.NEAR_M
	voice.max_distance = VoiceChat.FAR_M
	voice.max_db = 3.0
	voice.volume_db = 2.0
	voice.bus = "Voice"
	voice.position = Vector3(0, -0.06, 0.32)
	body.body_root.add_child(voice)
	say_label = _text(room, 0.0021, SAY)
	say_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	you_label = _text(room, 0.0017, YOU)
	_build_sign(room)
	http = _new_http()
	http_look = _new_http()
	facing = PI * 0.5


func _new_http() -> HTTPRequest:
	var h := HTTPRequest.new()
	h.accept_gzip = false
	# (sending your voice may take a moment: not while the game waits)
	h.use_threads = true
	h.body_size_limit = 4000000
	if main.playfab and main.playfab.proxy_host != "":
		h.set_https_proxy(main.playfab.proxy_host, main.playfab.proxy_port)
	if main.playfab and main.playfab.tls:
		h.set_tls_options(main.playfab.tls)
	add_child(h)
	return h


func _text(parent: Node3D, pix: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 48
	l.pixel_size = pix
	l.outline_size = 14
	l.outline_modulate = Color(0.08, 0.06, 0.14, 0.95)
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = 1.7 / pix
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	parent.add_child(l)
	return l


## The sign that stands there when he can't be reached.
func _build_sign(room: Node3D) -> void:
	sign_node = Node3D.new()
	room.add_child(sign_node)
	sign_node.position = SPOT
	var to := TestPlace.ARRIVE - SPOT
	sign_node.rotation.y = atan2(to.x, to.z)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.07, 1.0, 0.05)
	post.mesh = pm
	post.position = Vector3(0, 0.5, -0.05)
	post.material_override = Level.lambert(Color("#2b2f3a"))
	sign_node.add_child(post)
	for q in [[Vector3(1.86, 0.62, 0.05), Vector3(0, 1.28, -0.012), RED], [Vector3(1.8, 0.56, 0.05), Vector3(0, 1.28, 0.0), Color("#14161d")]]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[0]
		m.mesh = bm
		m.position = q[1]
		m.material_override = Level.unshaded(q[2])
		sign_node.add_child(m)
	var title := Label3D.new()
	sign_why = Label3D.new()
	for l: Label3D in [title, sign_why]:
		l.font = main.fonts["bold"]
		l.font_size = 64
		l.outline_size = 0
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		sign_node.add_child(l)
	title.text = ERROR_TITLE
	title.pixel_size = 0.0019
	title.modulate = RED
	title.position = Vector3(0, 1.38, 0.028)
	sign_why.pixel_size = 0.0013
	sign_why.modulate = Color("#ffe3e3")
	sign_why.position = Vector3(0, 1.16, 0.028)
	sign_node.visible = false


func _go(to: int) -> void:
	state = to
	since = clock


## He's there: his body shows, and he listens. He isn't: only the sign.
func _there(on: bool, p_why := "") -> void:
	if state == OFF:
		return
	why = p_why
	var had := body.visible
	if not on:
		# (one long reason fits, too)
		sign_why.text = "ERROR: " + why.left(60)
		sign_why.pixel_size = minf(0.0013, 1.7 / maxf(1.0, (main.fonts["bold"] as Font).get_string_size(sign_why.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x))
		voice.stop()
		say_label.text = ""
		you_label.text = ""
		main.voice.tap = Callable()
	if had != on:
		main.fx.burst(TestPlace.AT + SPOT + Vector3(0, 0.6, 0), Color("#fff3bf") if on else RED, 22, 2.6, 0.7)
	body.visible = on
	sign_node.visible = not on
	if on:
		main.voice.tap = hear
		if state == CHECKING or state == ERROR:
			_go(READY)
			if talks == 0:
				# (he hears you on the owner's PC: whoever isn't the owner should know)
				you_label.text = "Talk to GUS!" if main.roles.main_owner() or near() else "Talk to GUS! (What you say goes to his owner's PC)"
				text_until = clock + 12.0
	else:
		_go(ERROR)
	next_look = clock + (LOOK_EVERY if on else RETRY)


# ========================================================= asking and hearing

## One question to his PC: {ok, json, sound} or {ok: false, why}.
func _ask(path: String, sending: PackedByteArray, seconds: float) -> Dictionary:
	var w := way()
	if w.has("why"):
		return {"ok": false, "why": w["why"]}
	asked.append([path, sending.size()])
	if fake.is_valid():
		var f: Dictionary = fake.call(path, sending, w)
		var got := _read(int(f.get("code", 0)), f.get("json", {}), w)
		if f.has("sound"):
			got["sound"] = f["sound"]
		return got
	if bool(w["near"]):
		return await _http(http if path == "/talk" else http_look, w, str(w["url"]) + path, sending, seconds)
	# --- from afar: first the key for it (and once more when he's silent: maybe
	# there's a new one)
	if far.key.is_empty() or (far_silent and Time.get_ticks_msec() - far_at > 20000):
		var show: Dictionary = w["show"]
		var r: Dictionary = await _http(http_look, w, str(w["url"]), PackedByteArray() if show.is_empty() else JSON.stringify(show).to_utf8_buffer(), seconds)
		if not bool(r["ok"]):
			# (we have the owner's stamp, so it's Cloudflare that doesn't know it yet)
			if str(r["why"]) == "ONLY FOR THE OWNER" and not show.is_empty():
				r["why"] = "THE OWNER'S CLOUDFLARE HAS THE OLD CODE"
			return r
		if state == OFF:
			return {"ok": false, "why": "YOU LEFT"}
		far_at = Time.get_ticks_msec()
		var k := Marshalls.base64_to_raw(str(r["json"].get("way", "")))
		if k.size() != 32:
			return {"ok": false, "why": "CLOUDFLARE HAS THE OLD CODE"}
		if k != far.key:
			far.open(main.net.brokers, k, str(r["json"].get("to", "")), str(r["json"].get("mark", "")).hex_decode())
	far.clock = Time.get_ticks_msec() / 1000.0
	var d := {"t": "hello", "n": your_name()} if path == "/hello" else {"t": "talk", "pred": said_from[0], "step": said_from[1], "n": your_name()}
	var a: Dictionary = await far.ask(d, sending, seconds)
	far_silent = bool(a.get("silent", false))
	return a


func _http(h: HTTPRequest, w: Dictionary, url: String, sending: PackedByteArray, seconds: float) -> Dictionary:
	h.timeout = seconds
	var hs := PackedStringArray(w["headers"])
	hs.append("Content-Type: application/octet-stream")
	if h.request_raw(url, hs, HTTPClient.METHOD_POST, sending) != OK:
		return {"ok": false, "why": "COULDN'T ASK"}
	var r: Array = await h.request_completed
	if int(r[0]) == HTTPRequest.RESULT_TIMEOUT:
		return {"ok": false, "why": "GUS TAKES TOO LONG" if bool(w["near"]) else "CLOUDFLARE TAKES TOO LONG"}
	return _read(int(r[1]) if int(r[0]) == HTTPRequest.RESULT_SUCCESS else 0, JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8()), w)


func _read(code: int, j: Variant, w: Dictionary) -> Dictionary:
	if code == 0:
		return {"ok": false, "why": "GUS.CMD IS CLOSED" if bool(w["near"]) else "NO INTERNET"}
	var d: Dictionary = j if typeof(j) == TYPE_DICTIONARY else {}
	if code == 200:
		return {"ok": true, "json": d}
	if str(d.get("error", "")) != "":
		return {"ok": false, "why": str(d["error"]).to_upper()}
	return {"ok": false, "why": "CLOUDFLARE HAS THE OLD CODE" if code == 404 else "CODE %d" % code}


func _look_for_him() -> void:
	next_look = clock + 60.0
	var r: Dictionary = await _ask("/hello", PackedByteArray(), 12.0)
	if state in [CHECKING, READY, ERROR]:
		_there(bool(r["ok"]), str(r.get("why", "")))


## From the microphone, 40 ms at a time: the sound, and if that's you talking.
func hear(chunk: PackedFloat32Array, talking: bool) -> void:
	if state != READY and state != HEARING:
		before.clear()
		return
	var b := PackedByteArray()
	var from := squeezing.duplicate()
	if near():
		b.resize(chunk.size() * 2)
		for i in range(chunk.size()):
			b.encode_s16(i * 2, int(clampf(chunk[i], -1.0, 1.0) * 32767.0))
	else:
		b.resize((chunk.size() + 1) / 2)
		VoiceChat.adpcm_encode(chunk, squeezing, b, 0)
	var s := chunk.size() / float(RATE)
	if state == READY:
		if not talking:
			before.append([b, from])
			if before.size() > BEFORE:
				before.pop_front()
			return
		said = PackedByteArray()
		said_from = from if before.is_empty() else before[0][1]
		said_s = before.size() * s
		for p: Array in before:
			said.append_array(p[0])
		before.clear()
		quiet = 0.0
		talked = 0.0
		_go(HEARING)
	said.append_array(b)
	said_s += s
	quiet = 0.0 if talking else quiet + s
	talked += s if talking else 0.0
	if quiet >= QUIET or said_s >= LONGEST:
		if talked >= SHORTEST:
			_tell_him(said)
		else:
			_go(READY)
		said = PackedByteArray()


## What you said goes to him, and he answers.
func _tell_him(what: PackedByteArray) -> void:
	talks += 1
	_go(THINKING)
	you_label.text = "..."
	var r: Dictionary = await _ask("/talk", what, 30.0)
	if state != THINKING:
		return
	if not bool(r["ok"]):
		_there(false, str(r["why"]))
		return
	var d: Dictionary = r["json"]
	next_look = clock + LOOK_EVERY
	if str(d.get("heard", "")) == "" or str(d.get("say", "")) == "":
		# (a noise, nobody talking)
		you_label.text = ""
		_go(READY)
		return
	you_label.text = your_name() + ": " + str(d["heard"]).left(200)
	say_label.text = str(d["say"]).left(300)
	sound_rate = clampf(float(d.get("rate", 22050)), 8000.0, 48000.0)
	louds = Marshalls.base64_to_raw(str(d.get("loud", "")))
	var squeezed := r.has("sound")
	sound = r["sound"] if squeezed else Marshalls.base64_to_raw(str(d.get("sound", "")))
	sound_len = sound.size() * (2.0 if squeezed else 0.5) / sound_rate
	if sound_len > 0.05:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_IMA_ADPCM if squeezed else AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = int(sound_rate)
		w.data = sound
		voice.stream = w
		voice.play()
	sound_at = clock
	text_until = clock + maxf(sound_len, 1.5) + 5.0
	_go(TALKING)


# ================================================================ every frame

func update(dt: float, now: float) -> void:
	clock = now
	if state == OFF:
		return
	far.poll(Time.get_ticks_msec() / 1000.0)
	if now >= next_look and state in [READY, ERROR]:
		_look_for_him()
	if state == TALKING and now - sound_at > sound_len + 0.35:
		_go(READY)
	if text_until > 0.0 and now > text_until and state != THINKING and state != TALKING:
		text_until = 0.0
		say_label.text = ""
		you_label.text = ""
	if state == READY and text_until == 0.0:
		# (why he doesn't hear you)
		you_label.text = "Your mic is off (VOICE on the SERVERS board)" if not (main.voice.on and main.voice.mic_on) \
			else ("Your microphone is silent" if not main.voice.mic_ok and now - since > 12.0 else "")
	if state == THINKING:
		say_label.text = ".".repeat(1 + int(now * 3.0) % 3)
	if body and body.visible:
		_pose(dt, now)


## How loud he is right now (0..1), for his mouth and hands.
func loud() -> float:
	if state != TALKING or sound.is_empty():
		return 0.0
	if not louds.is_empty():
		var k := int((clock - sound_at) / 0.04)
		return louds[k] / 255.0 if k >= 0 and k < louds.size() else 0.0
	var at := int((clock - sound_at) * sound_rate)
	var n := int(sound_rate * 0.03)
	if at < 0 or (at + n) * 2 > sound.size():
		return 0.0
	var q := 0.0
	for i in range(0, n, 12):
		var x := sound.decode_s16((at + i) * 2) / 32768.0
		q += x * x
	return clampf(sqrt(q / (n / 12.0)) * 4.0, 0.0, 1.0)


## He looks at you, bobs a little, leans in while you talk, and waves a hand
## about while he does.
func _pose(dt: float, now: float) -> void:
	var at := TestPlace.AT + SPOT
	var to := player.head - at
	facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-dt * 4.0))
	var f := Vector3(sin(facing), 0, cos(facing))
	var right := Vector3.UP.cross(f) * -1.0
	var l := loud()
	lift = lerpf(lift, 1.0 if state == TALKING else (0.45 if state == THINKING else 0.0), 1.0 - exp(-dt * 6.0))
	var head := at + Vector3(0, EYES + sin(now * 1.7) * 0.012 + l * 0.03, 0) + f * (0.05 if state == HEARING else 0.0)
	var up := clampf(atan2(player.head.y - head.y, maxf(0.4, Vector2(to.x, to.z).length())), -0.5, 0.6)
	var tip := 0.16 * sin(now * 0.9) if state != HEARING else 0.22
	var look := Basis(Vector3.UP, facing + PI) * Basis(Vector3.RIGHT, up * 0.6) * Basis(Vector3.FORWARD, tip * 0.5)
	var rest_l := at + right * -0.42 + f * 0.16 + Vector3(0, 0.07, 0)
	var rest_r := at + right * 0.42 + f * 0.16 + Vector3(0, 0.07, 0)
	var high := at + right * (0.46 + 0.05 * sin(now * 5.0)) + f * 0.34 + Vector3(0, 0.78 + 0.1 * sin(now * 7.0) * (0.3 + l), 0)
	var hq := Basis(Vector3.UP, facing + PI).get_rotation_quaternion()
	body._show_pose({"h": head, "hq": look.get_rotation_quaternion(), "l": rest_l, "lq": hq, "r": rest_r.lerp(high, lift), "rq": hq}, now)
	if l > 0.0:
		body.set_talk(l, now)
	body.name_tag.global_position = at + Vector3(0, 1.5, 0)
	you_label.global_position = at + Vector3(0, 1.66, 0)
	say_label.global_position = at + Vector3(0, 1.76, 0)
