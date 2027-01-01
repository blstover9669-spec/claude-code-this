class_name RealPack
extends Node
## (build 119) REAL SCRAMBLE's map, pictures and sounds. They aren't in the PC
## game that's out for everyone: GitHub takes files up to 100 MB, and they're
## nearly that by themselves. The first time REAL SCRAMBLE is switched on, the
## game gets them from the game's GitHub, checks them, and keeps them next to
## the save; an update of the game doesn't need them again (only if something
## in them has changed: then N goes up).
## tools/build_pc.sh makes the file (releases/RealScramble-N.pack): it's the
## game's own data file (.pck), squeezed in pieces.

const N := 1
## the download: how big, its fingerprint; and how big it is unpacked
const SIZE := 83521334
const SHA := "c16485bc61d7f2b44a90d7f9eb3f282757de99890b6401ee6bb3195ab10d4e53"
const RAW := 127705056
const URL := "https://raw.githubusercontent.com/blstover9669-spec/claude-code-this/claude/wonderful-brahmagupta-z9wixs/releases/RealScramble-%d.pack"
const MAP := "res://data/real/map2.scn"
const DIR := "user://real/"
## nothing new for this long (seconds): the internet's gone
const STALL := 30.0
## (self-test) other ones than these: {"url", "size", "sha", "raw", "dir", "outside"}
static var test := {}

## "", "load", "unpack", "ok"; "offline" (it didn't get here), "broken"
## (something's wrong with it, or the disk's full)
var state := ""
var http: HTTPRequest
var task := -1
var out := [""]
var got := 0
var moved_at := 0


## In this copy anyway (the all-in-one one, or it's been taken in already)?
static func inside() -> bool:
	return not test.get("outside", false) and ResourceLoader.exists(MAP)


static func dir() -> String:
	return test.get("dir", DIR)


static func path() -> String:
	return dir() + "real-%d.pck" % N


static func have() -> bool:
	if inside():
		return true
	if not FileAccess.file_exists(path()):
		return false
	var f := FileAccess.open(path(), FileAccess.READ)
	return f != null and f.get_length() == int(test.get("raw", RAW))


## Before REAL SCRAMBLE is built: its files become part of the game.
static func mount() -> bool:
	if inside():
		return true
	return have() and ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(path()), false) and ResourceLoader.exists(MAP)


static func megabytes() -> int:
	return roundi(int(test.get("size", SIZE)) / 1000000.0)


func part() -> String:
	return dir() + "real-%d.part" % N


func begin() -> void:
	stop()
	DirAccess.make_dir_recursive_absolute(dir())
	state = "load"
	got = 0
	moved_at = Time.get_ticks_msec()
	http = HTTPRequest.new()
	# (not in a thread of its own: CANCEL would wait for the internet then, and
	# the game would stand still)
	http.download_chunk_size = 1 << 20
	http.accept_gzip = false
	http.download_file = part()
	add_child(http)
	http.request_completed.connect(_loaded)
	if http.request(str(test.get("url", URL % N))) != OK:
		_fail("offline")


func stop() -> void:
	if http:
		http.cancel_request()
		http.queue_free()
		http = null
	if state == "load":
		state = ""
		DirAccess.remove_absolute(part())


func _fail(why: String) -> void:
	stop()
	state = why
	if FileAccess.file_exists(part()):
		DirAccess.remove_absolute(part())


## 0 to 1.
func done() -> float:
	return clampf(float(got) / maxf(int(test.get("size", SIZE)), 1.0), 0.0, 1.0)


func _loaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	http.queue_free()
	http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("REAL SCRAMBLE's files: %d, %d" % [result, code])
		_fail("broken" if result in [HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR] else "offline")
		return
	got = int(test.get("size", SIZE))
	state = "unpack"
	out = ["?"]
	task = WorkerThreadPool.add_task(_unpack.bind(part(), path(), str(test.get("sha", SHA)), int(test.get("raw", RAW)), out))


## (in the background) Is it the right one? Then out of its pieces it comes.
static func _unpack(from: String, to: String, sha: String, raw: int, say: Array) -> void:
	if FileAccess.get_sha256(from) != sha:
		say[0] = "broken"
		return
	var f := FileAccess.open(from, FileAccess.READ)
	var w := FileAccess.open(to + ".new", FileAccess.WRITE)
	if f == null or w == null or f.get_buffer(4).get_string_from_ascii() != "SSRP":
		say[0] = "broken"
		return
	var pieces := []
	for i in range(f.get_32()):
		pieces.append([f.get_32(), f.get_32()])
	for p in pieces:
		w.store_buffer(f.get_buffer(p[1]).decompress(p[0], FileAccess.COMPRESSION_ZSTD))
	w.close()
	f.close()
	var n := FileAccess.open(to + ".new", FileAccess.READ)
	var fine := n != null and n.get_length() == raw
	if n:
		n.close()
	if FileAccess.file_exists(to):
		DirAccess.remove_absolute(to)
	if not fine or DirAccess.rename_absolute(to + ".new", to) != OK:
		DirAccess.remove_absolute(to + ".new")
		say[0] = "broken"
		return
	say[0] = "ok"


func _process(_dt: float) -> void:
	if state == "load" and http:
		var now := Time.get_ticks_msec()
		var n := http.get_downloaded_bytes()
		if n != got:
			got = n
			moved_at = now
		elif now - moved_at > STALL * 1000.0:
			_fail("offline")
	elif state == "unpack" and task >= 0 and WorkerThreadPool.is_task_completed(task):
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		if out[0] != "ok":
			_fail("broken")
			return
		state = "ok"
		# (only the newest is kept)
		for f in DirAccess.get_files_at(dir()):
			if f != path().get_file():
				DirAccess.remove_absolute(dir() + f)
		print("REAL SCRAMBLE's files are here")
