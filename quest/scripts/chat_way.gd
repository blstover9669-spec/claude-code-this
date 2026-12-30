class_name ChatWay
extends RefCounted
## (build 109) The way to GUS on the owner's PC from anywhere: over the same free
## message servers the online rooms use (net.gd's brokers). Both sides only call
## out: no tunnel, nothing to open on the PC.
##
## Anybody can use those servers, so every letter is locked (AES-256) and signed
## (HMAC-SHA256) with keys made from the owner's key. Our Worker tells it only to
## the owner's own game. (Build 110) Whoever the owner lets see GUS gets a key of
## their own there: nobody can read what someone else says to him. Their mark
## goes in front of their letters, so his PC knows whose key it is.
## The PC's half of this is tools/chatbot/pc/way.py.
##
## A question goes to the server he answered on first; when nobody says "got it",
## to the next one. The same question twice is no problem: he knows its name.

signal answered(name: String, result: Dictionary)

const PREFIX := "shroomscramble/gus/"
## a long letter goes in parts: those servers don't like big ones
const PART := 12000
const MOST_PARTS := 60
## a quick note ("got it"), and what it's about
enum { NOTE, LETTER }
## "are you there?" goes out over all the servers, again after these seconds,
## and that's how long it waits
const HELLO_AGAIN := [1.2, 3.0, 5.5]
const HELLO_LONGEST := 8.0
## nobody said "got it": again over the next server. Got it, but no answer came:
## ask for it again (he says the same once more).
const GOT_IN := 3.0
const ANSWER_IN := 14.0
const MOST_TRIES := 5
## so much may wait in one server's line at once (bytes)
const LINE_FULL := 24000

var brokers: Array = []
var key := PackedByteArray()
var topic := ""
## where the questions go (the owner's: the same place), and whose they are
var to := ""
var mark := PackedByteArray()
var lock_key := PackedByteArray()
var sign_key := PackedByteArray()
## which start of his program this is (he tells): letters from before don't count
var session := ""
## the server he answered on first, the last time
var best := -1
## what's asked and not answered yet, by name
var asking := {}
var out: Array = []
var ears: Array[Callable] = []
var clock := 0.0


# =========================================================== locked and signed

func set_key(way: PackedByteArray) -> void:
	key = way
	topic = PREFIX + _hmac(way, "topic".to_ascii_buffer()).hex_encode().left(32)
	lock_key = _hmac(way, "lock".to_ascii_buffer())
	sign_key = _hmac(way, "sign".to_ascii_buffer())


static func _hmac(k: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, k, b)


## A letter -> its parts, ready to send. Two sides: "q" to GUS, "a" to the game.
func close_letter(side: String, name: PackedByteArray, d: Dictionary, sound := PackedByteArray(), kind := LETTER) -> Array[PackedByteArray]:
	var j := JSON.stringify(d).to_utf8_buffer()
	var whole := PackedByteArray()
	whole.resize(4)
	whole.encode_u32(0, j.size())
	whole.append_array(j)
	whole.append_array(sound)
	var n := maxi(1, ceili(whole.size() / float(PART)))
	var parts: Array[PackedByteArray] = []
	for i in range(n):
		var p := name.duplicate()
		p.append_array(PackedByteArray([kind, i, n]))
		p.append_array(whole.slice(i * PART, (i + 1) * PART))
		var fill := 16 - p.size() % 16
		for _k in range(fill):
			p.append(fill)
		var iv := Crypto.new().generate_random_bytes(16)
		var aes := AESContext.new()
		aes.start(AESContext.MODE_CBC_ENCRYPT, lock_key, iv)
		var c := iv + aes.update(p)
		aes.finish()
		c.append_array(_hmac(sign_key, side.to_ascii_buffer() + c))
		parts.append(c)
	return parts


## One part -> [name, kind, which, of how many, bytes], or [] when it isn't ours.
func open_letter(side: String, b: PackedByteArray) -> Array:
	if b.size() < 64 or b.size() > PART + 200 or b.size() % 16 != 0:
		return []
	var c := b.slice(0, b.size() - 32)
	if not Crypto.new().constant_time_compare(_hmac(sign_key, side.to_ascii_buffer() + c), b.slice(b.size() - 32)):
		return []
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, lock_key, c.slice(0, 16))
	var p := aes.update(c.slice(16))
	aes.finish()
	p.resize(p.size() - clampi(p[p.size() - 1], 1, 16))
	return [p.slice(0, 8), p[8], p[9], p[10], p.slice(11)]


# ================================================================ on the servers

func open(p_brokers: Array, way: PackedByteArray, p_to := "", p_mark := PackedByteArray()) -> void:
	close()
	set_key(way)
	to = topic if p_to == "" else PREFIX + p_to
	mark = p_mark
	brokers = p_brokers
	best = -1
	session = ""
	for i in range(brokers.size()):
		var f := _on_message.bind(i)
		ears.append(f)
		brokers[i].message.connect(f)
		brokers[i].subscribe(topic + "/a")


func close() -> void:
	for i in range(ears.size()):
		brokers[i].message.disconnect(ears[i])
		brokers[i].unsubscribe(topic + "/a")
	ears.clear()
	out.clear()
	for name: String in asking.keys():
		_done(name, {"ok": false, "why": "YOU LEFT"})
	brokers = []


func online() -> bool:
	return brokers.any(func(c) -> bool: return c.connected)


## Asks him something and waits: {ok, json, sound} or {ok: false, why}.
func ask(d: Dictionary, sound: PackedByteArray, seconds: float) -> Dictionary:
	var id := Crypto.new().generate_random_bytes(8)
	var name := id.hex_encode()
	asking[name] = {"id": id, "d": d, "sound": sound, "t0": clock, "sent": -100.0, "tries": 0, "got": -1.0, "last": -1, "parts": {}, "seconds": seconds}
	_send(asking[name])
	while true:
		var r: Array = await answered
		if r[0] == name:
			return r[1]
	return {}


func _done(name: String, r: Dictionary) -> void:
	if asking.erase(name):
		answered.emit(name, r)


## Out it goes: "hello" over every server, a question over one of them.
func _send(q: Dictionary) -> void:
	var d: Dictionary = q["d"]
	var to: Array = []
	if d["t"] == "hello":
		for i in range(brokers.size()):
			if brokers[i].connected:
				to.append(i)
	else:
		d["s"] = session
		var spots: Array = []
		for i in range(brokers.size()):
			if brokers[i].connected:
				spots.append(i)
		# (his best one first; the next time the one after the last)
		if int(q["last"]) < 0 and best in spots:
			to = [best]
		elif not spots.is_empty():
			var after := spots.filter(func(i: int) -> bool: return i > int(q["last"]))
			to = [after[0] if not after.is_empty() else spots[0]]
		if not to.is_empty():
			q["last"] = to[0]
	q["sent"] = clock
	if to.is_empty():
		return
	q["tries"] += 1
	var parts := close_letter("q", q["id"], d, q["sound"])
	for i: int in to:
		for p in parts:
			out.append([i, p])
	_pump()


## What's waiting goes out, never too much at once.
func _pump() -> void:
	var k := 0
	while k < out.size():
		var c = brokers[out[k][0]]
		if not c.connected:
			out.remove_at(k)
		elif c.ws != null and c.ws.get_current_outbound_buffered_amount() > LINE_FULL:
			k += 1
		else:
			c.publish(to + "/q", mark + out[k][1])
			out.remove_at(k)


func poll(now: float) -> void:
	clock = now
	if not out.is_empty():
		_pump()
	for name: String in asking.keys():
		if not asking.has(name):
			continue
		var q: Dictionary = asking[name]
		var t := now - float(q["t0"])
		var nobody := "THE ROOM SERVERS DON'T ANSWER" if int(q["tries"]) == 0 else "NO ANSWER FROM GUS.CMD"
		if q["d"]["t"] == "hello":
			if t > HELLO_LONGEST:
				_done(name, {"ok": false, "why": nobody, "silent": true})
			else:
				for a: float in HELLO_AGAIN:
					if t >= a and float(q["sent"]) < float(q["t0"]) + a:
						_send(q)
						break
			continue
		if t > float(q["seconds"]):
			_done(name, {"ok": false, "why": nobody if float(q["got"]) < 0.0 else "GUS TAKES TOO LONG", "silent": float(q["got"]) < 0.0})
		elif now - maxf(float(q["sent"]), float(q["got"])) > (GOT_IN if float(q["got"]) < float(q["sent"]) else ANSWER_IN):
			if int(q["tries"]) >= MOST_TRIES:
				_done(name, {"ok": false, "why": "NO ANSWER FROM GUS.CMD", "silent": true})
			else:
				_send(q)


func _on_message(p_topic: String, payload: PackedByteArray, i: int) -> void:
	if p_topic != topic + "/a":
		return
	var o := open_letter("a", payload)
	if o.is_empty():
		return
	var name: String = (o[0] as PackedByteArray).hex_encode()
	if not asking.has(name) or int(o[2]) >= int(o[3]) or int(o[3]) > MOST_PARTS:
		return
	var q: Dictionary = asking[name]
	var whole: PackedByteArray = o[4]
	if int(o[3]) > 1:
		q["parts"][int(o[2])] = o[4]
		whole = PackedByteArray()
		for k in range(int(o[3])):
			if not q["parts"].has(k):
				return
			whole.append_array(q["parts"][k])
	if whole.size() < 4:
		return
	var n := whole.decode_u32(0)
	var j = JSON.parse_string(whole.slice(4, 4 + n).get_string_from_utf8())
	var d: Dictionary = j if typeof(j) == TYPE_DICTIONARY else {}
	match str(d.get("t", "")):
		"hello":
			best = i
			session = str(d.get("s", ""))
			_done(name, {"ok": bool(d.get("on", false)), "why": str(d.get("why", "")), "json": {}})
		"got":
			q["got"] = clock
			best = i
		"old":
			# (his program was started again since the last hello)
			if session != str(d.get("s", "")):
				session = str(d.get("s", ""))
				q["last"] = -1
				best = i
				_send(q)
		"said":
			_done(name, {"ok": true, "json": d, "sound": whole.slice(4 + n)})
		"no":
			_done(name, {"ok": false, "why": str(d.get("why", "GUS GOT CONFUSED"))})
