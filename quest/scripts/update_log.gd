class_name UpdateLog
extends Node
## The UPDATE LOG (V2.6.0), the 2nd tab of the menu (the left ☰ button):
## what's new in each update, the newest at the top. Since V2.6.2 each one
## looks like this:
##   V2.6.2---------------
##
##   Fixed: what got fixed
##
##   Changed: what changed-----
##
##   Removed: Removed nothing yet   (or what got taken out)
##
##   Dec 17, 2026---------
## (an update with only the old "lines" shows them as "• line"s, like V2.6.0.)
## It isn't inside the game (so the game doesn't get any bigger for it): it
## comes from updates.json on the game's GitHub page, and the last copy is
## kept for when there's no internet. It starts at V2.6.0, the update that
## added it, and old updates stay in it.

const URL := "https://raw.githubusercontent.com/blstover9669-spec/claude-code-this/refs/heads/claude/wonderful-brahmagupta-z9wixs/updates.json"
const CACHE := "user://update_log.json"
## opening the tab looks again after this long (seconds)
const STALE := 600.0

var url := URL
var cache_path := CACHE
## [{"version": "V2.6.0", "lines": ["...", ...]}], the newest first
var entries: Array = []
## "" (not asked yet), "loading", "ok" or "failed"
var state := ""
var fetched_at := -1e9
## goes up whenever the log changes (so the menu knows to show it again)
var version := 0
var http: HTTPRequest
## (self-test) the certificates to trust instead of the usual ones
var tls: TLSOptions
## (V2.8.0, build 72) what the file says the game's newest build is and where
## its APK is (UpdateLock), once the internet has said it (not the saved copy)
var newest_build := 0
var apk := ""
var pc := ""
var build_known := false
## (build 113) the invite to the game's Discord server, if the file says one
## (null: it doesn't, the game uses its own; see DiscordButton)
var discord = null


func setup() -> void:
	_load_cache()


func _load_cache() -> void:
	if not FileAccess.file_exists(cache_path):
		return
	var f := FileAccess.open(cache_path, FileAccess.READ)
	if f == null:
		return
	var got = parse(f.get_as_text())
	if got != null:
		entries = got
		version += 1


## The updates in an updates.json, the newest first (null: it isn't one).
static func parse(text: String) -> Variant:
	var data = JSON.parse_string(text)
	if not (data is Dictionary) or not (data.get("updates") is Array):
		return null
	var out: Array = []
	for u in data["updates"]:
		if not (u is Dictionary):
			continue
		var v := str(u.get("version", "")).strip_edges()
		if v == "":
			continue
		var e := {"version": v, "lines": _texts(u.get("lines", []))}
		# (V2.6.2) what got fixed, changed and removed, and when
		if u.has("fixed") or u.has("changed") or u.has("removed"):
			e["fixed"] = _texts(u.get("fixed", []))
			e["changed"] = _texts(u.get("changed", []))
			e["removed"] = _texts(u.get("removed", []))
			e["date"] = str(u.get("date", "")).strip_edges()
		out.append(e)
	out.sort_custom(func(a, b): return newer(a["version"], b["version"]))
	return out


## (V2.8.0, build 72) The game's newest build and its APK, from an
## updates.json: {"build": 0 if it doesn't say, "apk": "" if it doesn't,
## "discord": null if it doesn't}.
static func parse_meta(text: String) -> Dictionary:
	var data = JSON.parse_string(text)
	var out := {"build": 0, "apk": "", "pc": "", "discord": null}
	if data is Dictionary:
		var b = data.get("build", 0)
		if (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT) and float(b) > 0.0 and float(b) < 1e6:
			out["build"] = int(b)
		out["apk"] = str(data.get("apk", "")).strip_edges()
		out["pc"] = str(data.get("pc", "")).strip_edges()
		if data.has("discord"):
			out["discord"] = str(data["discord"]).strip_edges()
	return out


## The bits of text in a list (not a list: none).
static func _texts(ls) -> Array:
	var out: Array = []
	if ls is Array:
		for l in ls:
			var t := str(l).strip_edges()
			if t != "":
				out.append(t)
	return out


## Is version a newer than version b ("V2.6.0", "V2.10.1", ...)?
static func newer(a: String, b: String) -> bool:
	var x := a.strip_edges().trim_prefix("V").trim_prefix("v").split(".")
	var y := b.strip_edges().trim_prefix("V").trim_prefix("v").split(".")
	for i in range(maxi(x.size(), y.size())):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false


## Get the log from GitHub (it shows the saved copy until it's here).
func fetch(now: float) -> void:
	if state == "loading":
		return
	if http == null:
		http = HTTPRequest.new()
		http.timeout = 15.0
		add_child(http)
		http.request_completed.connect(_done)
	if tls:
		http.set_tls_options(tls)
	state = "loading"
	fetched_at = now
	# (?t=: a fresh copy, not one kept from before somewhere on the way)
	if http.request(url + "?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		state = "failed"


func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		state = "failed"
		return
	var text := body.get_string_from_utf8()
	var got = parse(text)
	if got == null:
		state = "failed"
		return
	state = "ok"
	entries = got
	version += 1
	var meta := parse_meta(text)
	newest_build = int(meta["build"])
	apk = str(meta["apk"])
	pc = str(meta["pc"])
	build_known = newest_build > 0
	discord = meta["discord"]
	var f := FileAccess.open(cache_path, FileAccess.WRITE)
	if f:
		f.store_string(text)


## The UPDATE LOG tab opened: look again if it's been a while.
func refresh(now: float) -> void:
	if state != "loading" and (state != "ok" or now - fetched_at > STALE):
		fetch(now)


## The log as lines that fit max_w meters wide: [[text, kind], ...] (kind:
## "head" a version's top line, "item" something new in it, "rule" the line
## under it, "note" a message while there's no log).
func lines(font: Font, size: int, px: float, max_w: float) -> Array:
	var out := []
	if entries.is_empty():
		var msg := "Loading the update log..." if state in ["", "loading"] else "Can't get the update log right now. Check your internet and open this tab again!"
		for t in wrap_words(Lang.t(msg), font, size, px, max_w, ""):
			out.append([t, "note"])
		return out
	var dash := font.get_string_size("-", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * px
	var rule := "-".repeat(maxi(3, int(max_w / dash)))
	var dashed := func(t: String) -> String:
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * px
		return t + "-".repeat(maxi(3, int((max_w - w) / dash)))
	for n in range(entries.size()):
		var u: Dictionary = entries[n]
		# (the new look has a gap between everything, between updates too)
		if n > 0 and (u.has("fixed") or (entries[n - 1] as Dictionary).has("fixed")):
			out.append(["", "gap"])
		out.append([dashed.call(str(u["version"])), "head"])
		if not u.has("fixed"):
			# (the first look, V2.6.0: a line each, then a line under them)
			for l in u["lines"]:
				for t in wrap_words("• " + Lang.t(str(l)), font, size, px, max_w, "   "):
					out.append([t, "item"])
			out.append([rule, "rule"])
			continue
		for sec in [["Fixed", "fixed"], ["Changed", "changed"], ["Removed", "removed"]]:
			out.append(["", "gap"])
			var items: Array = u[sec[1]]
			if items.is_empty():
				items = [sec[0] + " nothing yet"]
			var rows := []
			for it in items:
				rows.append_array(wrap_words(Lang.t(sec[0]) + ": " + Lang.t(str(it)), font, size, px, max_w, "   "))
			if sec[1] == "changed":
				# (a line of dashes after what changed)
				var last: String = rows[-1]
				var with_dashes: String = dashed.call(last)
				if font.get_string_size(with_dashes, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * px <= max_w + dash * 0.5:
					rows[-1] = with_dashes
				else:
					rows.append(rule)
			for t in rows:
				out.append([t, "item"])
		out.append(["", "gap"])
		var d := str(u.get("date", ""))
		out.append([dashed.call(Lang.t(d)) if d != "" else rule, "rule"])
	return out


## Words onto lines no wider than max_w meters (later lines start with indent).
static func wrap_words(text: String, font: Font, size: int, px: float, max_w: float, indent: String) -> Array:
	var out := []
	var line := ""
	for word in text.split(" ", false):
		var tried := word if line == "" else line + " " + word
		if line != "" and font.get_string_size(tried, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * px > max_w:
			out.append(line)
			line = indent + word
		else:
			line = tried
	if line != "":
		out.append(line)
	return out
