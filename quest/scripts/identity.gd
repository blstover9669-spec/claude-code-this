class_name Identity
extends RefCounted
## Your player ID and your secret stamp.
##
## The first time the game starts, your headset makes a secret key (the
## "secret stamp") that never leaves it, saved next to your save file (build
## 104: a copy only this headset can open goes online with your save, see
## OnlineSave). Your ID
## is made from the stamp's public half: 20 letters and numbers, without the
## look-alikes (no O and 0, no I and 1). When you join a room the host asks
## your game to stamp a random number, and only the real stamp makes a mark
## that matches your ID, so nobody can copy someone else's ID. Role passes and
## bans are stamped the same way, so nobody can fake one either.
##
## Also here: the time on the internet (bans count down in real time, so
## changing your headset's clock doesn't skip one).

const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
const ID_LEN := 20
const KEY_BITS := 2048
## (build 106) Patch 2 couldn't be installed over the old game (its signing key
## was lost), so the owners' headsets made new stamps. They keep their IDs:
## whose a new stamp is, by the fingerprint of the ID it makes by itself (the
## IDs aren't in here). tools/ties.json says the same to the Worker.
const TIED := {"918aefd345f6f9d34017f540c8436a890c2d13946bed09a0711356cd6411de52": "owner",
	"dd51b0021b6f642b86f2620a326e7e65def9d40aa598e1a747a108412f7ee461": "pickles"}
const TIME_URL := "https://www.google.com/generate_204"
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

var key_path := "user://id_key.pem"
var key: CryptoKey
var pub_pem := ""
var id := ""
## the ID your stamp makes by itself (the same, unless it's a TIED one)
var raw := ""
## (self-test) more of them: the ID a stamp makes -> whose
static var test_tied := {}
## true once the stamp is made (a moment after the very first start)
var ready := false
## the web version can't go online: it just gets an ID (no stamp)
var web := false
var crypto := Crypto.new()
var task := -1
var made_key: CryptoKey
## (V2.6.2) making the stamp can go wrong: it tries again (3 times in the
## background, then once more right away); still no stamp: why not
var fails := 0
var problem := ""
## (self-test) the next this-many stamps come out broken
var test_broken := 0
## internet time minus this headset's clock (seconds), once we've asked
var time_offset := 0.0
var time_known := false
## (build 77) the internet's time when it last told us, and this game's own
## clock then (msec): the internet's time now, without the headset's clock
var net_at := 0.0
var net_ticks := 0
## (self-test) pretend the internet's time is this (0: don't)
var test_net_now := 0.0
var http: HTTPRequest


func setup(on_web: bool, path := "") -> void:
	web = on_web
	if path != "":
		key_path = path
	if web:
		_web_id()
		return
	if FileAccess.file_exists(key_path):
		var k := CryptoKey.new()
		if k.load(key_path, false) == OK and _use(k):
			return
		# (a broken stamp file: a new stamp, and with it a new ID)
		push_warning("Identity: the saved stamp couldn't be read, making a new one")
	# first start: make the stamp in the background (it takes a moment)
	_start()


## (P2) Your real one's come back from PlayFab: the new one's not needed.
func drop() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
	task = -1
	made_key = null
	key = null
	ready = false
	id = ""
	raw = ""


func _start() -> void:
	task = WorkerThreadPool.add_task(_make_key, fails > 0)


func _make_key() -> void:
	made_key = null
	if test_broken > 0:
		return
	made_key = Crypto.new().generate_rsa(KEY_BITS)


## Call every frame until ready: picks up the freshly made stamp.
func poll() -> void:
	if ready or task < 0:
		return
	if WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		_got_key()


## Wait for the stamp right now (the self-test, and anything that can't wait).
func finish() -> void:
	while task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		_got_key()


## The stamp just made: use it and keep it, or (it went wrong) try again.
func _got_key() -> void:
	if made_key != null and _use(made_key):
		if made_key.save(key_path, false) != OK:
			push_warning("Identity: couldn't save the stamp (a new ID next start)")
		return
	fails += 1
	if test_broken > 0:
		test_broken -= 1
	push_warning("Identity: making the stamp went wrong (%d), trying again" % fails)
	if fails < 3:
		_start()
		return
	# (not in the background: once more right here; the game waits a moment)
	_make_key()
	if made_key != null and _use(made_key):
		made_key.save(key_path, false)
		return
	problem = "couldn't make your ID"
	push_error("Identity: " + problem)


func _use(k: CryptoKey) -> bool:
	var pem := k.save_to_string(true)
	if pem.strip_edges() == "":
		return false
	key = k
	pub_pem = pem
	id = id_of(pub_pem)
	raw = raw_id(pub_pem)
	ready = true
	problem = ""
	return true


func _web_id() -> void:
	var p := "user://id_web.txt"
	if FileAccess.file_exists(p):
		var f := FileAccess.open(p, FileAccess.READ)
		id = f.get_as_text().strip_edges()
	if id.length() != ID_LEN:
		var b := Crypto.new().generate_random_bytes(ID_LEN)
		id = ""
		for i in range(ID_LEN):
			id += ALPHABET[b[i] % ALPHABET.length()]
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f:
			f.store_string(id)
	ready = true


## What PlayFab knows you by: the ID your stamp makes by itself (a TIED one's
## account is from before it was tied, and stays the same one).
func account() -> String:
	return raw if raw != "" else id


## (build 111) What you say your ID is when you come into a room. Games up to
## build 110 only let you in when that's the ID they work out themselves, and
## the only tied one they know is the owner's. (Newer rooms don't ask: the stamp
## says who you are, and whoever they don't know yet is a player like others.)
func claim() -> String:
	return id if raw == "" or str(TIED.get(raw.sha256_text(), "")) == "owner" else raw


## The ID that goes with a stamp's public half.
static func id_of(pem: String) -> String:
	return tied(raw_id(pem))


## The ID a stamp makes by itself -> the player's: the same, or an owner's.
static func tied(r: String) -> String:
	match str(TIED.get(r.sha256_text(), test_tied.get(r, ""))):
		"owner":
			return Roles.owner_id()
		"pickles":
			return Roles.pickles_id()
	return r


static func raw_id(pem: String) -> String:
	var h := pem.strip_edges().sha256_buffer()
	var out := ""
	var acc := 0
	var bits := 0
	for byte in h:
		acc = ((acc << 8) | byte) & 0xFFFF
		bits += 8
		while bits >= 5 and out.length() < ID_LEN:
			bits -= 5
			out += ALPHABET[(acc >> bits) & 31]
		if out.length() >= ID_LEN:
			break
	return out


## Looks like an ID (20 of the right letters and numbers).
static func is_id(s: String) -> bool:
	if s.length() != ID_LEN:
		return false
	for ch in s:
		if not ALPHABET.contains(ch):
			return false
	return true


## Stamp a message (hex). Nothing to stamp with on the web.
func sign(text: String) -> String:
	if key == null:
		return ""
	return crypto.sign(HashingContext.HASH_SHA256, text.sha256_buffer(), key).hex_encode()


## Was this message stamped by the stamp whose public half is pem?
static func verify(pem: String, text: String, sig_hex: String) -> bool:
	if pem == "" or sig_hex == "":
		return false
	var k := CryptoKey.new()
	if k.load_from_string(pem, true) != OK:
		return false
	var sig := sig_hex.hex_decode()
	if sig.is_empty():
		return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, text.sha256_buffer(), sig, k)


## The exact text that gets stamped for a dictionary (keys in order). Whole
## numbers are written the same whether they're 7 or 7.0 (a message that
## went over the network comes back with 7.0).
static func canon(d: Dictionary) -> String:
	return JSON.stringify(_norm(d), "", true)


static func _norm(v):
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floor(v) and absf(v) < 9.0e15 else v
		TYPE_DICTIONARY:
			var out := {}
			for k in v:
				out[str(k)] = _norm(v[k])
			return out
		TYPE_ARRAY:
			var out := []
			for x in v:
				out.append(_norm(x))
			return out
	return v


static func nonce() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


# ---------------------------------------------------------- internet time
## Now, by the internet's clock if we know it (else this headset's).
func now_unix() -> float:
	return Time.get_unix_time_from_system() + time_offset


## (build 77) Now by the internet's clock only: what it said last time we
## asked, plus how long this game's own clock says it's been since (changing
## the headset's clock does nothing to it). -1 before the internet has told us.
func net_now() -> float:
	if test_net_now > 0.0:
		return test_net_now
	if not time_known:
		return -1.0
	return net_at + (Time.get_ticks_msec() - net_ticks) * 0.001


## (build 77) Asked more than this long ago (msec of this game's clock)?
func asked_ago() -> int:
	return Time.get_ticks_msec() - net_ticks if time_known else 1 << 30


## Ask a website what time it is (its reply carries the date).
func fetch_time(parent: Node) -> void:
	if web or http != null:
		return
	http = HTTPRequest.new()
	http.timeout = 8.0
	parent.add_child(http)
	http.request_completed.connect(_on_time)
	if http.request(TIME_URL, [], HTTPClient.METHOD_HEAD) != OK:
		http.queue_free()
		http = null


func _on_time(_result: int, _code: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	for h in headers:
		if h.to_lower().begins_with("date:"):
			var t := parse_http_date(h.substr(5).strip_edges())
			if t > 0.0:
				time_offset = t - Time.get_unix_time_from_system()
				time_known = true
				net_at = t
				net_ticks = Time.get_ticks_msec()
	if http:
		http.queue_free()
		http = null


## "Fri, 04 Dec 2026 02:16:42 GMT" -> seconds since 1970 (0 if it isn't one).
static func parse_http_date(s: String) -> float:
	var p := s.replace(",", "").split(" ", false)
	if p.size() < 5:
		return 0.0
	var mon := MONTHS.find(p[2]) + 1
	var hms := p[4].split(":")
	if mon <= 0 or hms.size() != 3:
		return 0.0
	return float(Time.get_unix_time_from_datetime_dict({"year": int(p[3]), "month": mon, "day": int(p[1]),
		"hour": int(hms[0]), "minute": int(hms[1]), "second": int(hms[2])}))
