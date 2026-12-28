class_name Lang
extends Translation
## (P2) The game in English, Spanish, Russian and Japanese. Inside, every text
## stays English (what a room's host sends, too); it's swapped where it's shown,
## so in a room everyone reads their own language. Godot asks _get_message()
## for everything a Label3D, Label or Button shows, and what's drawn on a
## board goes through write(). The texts are in data/lang/texts.txt; one with
## a name or a number in it is found by its pattern ("{n} is IT now").
##
## A translation is never wider than there's room: every Label3D is measured
## when its text changes (again()): as wide as the English one was, or as wide
## as its button (the meta "room", in meters).

const FILE := "res://data/lang/texts.txt"
const LANGS := ["en", "es", "ru", "ja"]
const NAMES := {"en": "English", "es": "Español", "ru": "Русский", "ja": "にほんご"}
## how much wider than in English a text may be where there's no "room" set
const LOOSE := 1.12
const UNITS := {"es": {"mo": "mes", "d": "d", "h": "h", "m": "min", "s": "s"}, "ru": {"mo": " мес", "d": " д", "h": " ч", "m": " мин", "s": " с"},
	"ja": {"mo": "かげつ", "d": "にち", "h": "じかん", "m": "ふん", "s": "びょう"}}
const MONTHS := {"es": "ene feb mar abr may jun jul ago sep oct nov dic", "ru": "янв фев мар апр мая июн июл авг сен окт ноя дек"}
const SEPS := ["\n", "  ·  ", " · "]

static var now := "en"
static var server: Lang
static var exact := {}
## first letter ("" for the ones that start with a name) -> [pattern, ...]
static var patterns := {}
static var known := {}
## (self-test) texts nothing was found for
static var missing := {}
static var letters: RegEx
static var times: RegEx
static var dates: RegEx
static var tree: SceneTree
static var stale := false
static var labels: Array[Label3D] = []
static var texts := PackedStringArray()
static var base := PackedFloat32Array()
static var given := PackedFloat32Array()
static var wide := PackedFloat32Array()
static var given_w := PackedFloat32Array()


## At the start: the language you picked, or the headset's.
static func start(t_tree: SceneTree, picked: String) -> void:
	tree = t_tree
	set_to(picked if picked in LANGS else own())


## The headset's language, if it's one of ours.
static func own() -> String:
	var l := OS.get_locale_language()
	return l if l in LANGS else "en"


## The game closes (Godot still has our texts after its scripts are gone, and
## that crashes).
static func stop() -> void:
	if server != null:
		TranslationServer.remove_translation(server)
		server = null
	_let_go()


static func set_to(l: String) -> void:
	stop()
	now = l if l in LANGS else "en"
	exact = {}
	patterns = {}
	known = {}
	if now != "en":
		_read()
		server = Lang.new()
		server.locale = now
		TranslationServer.add_translation(server)
	if TranslationServer.get_locale() == now:
		# (the same as Godot's own: it wouldn't tell the labels)
		if tree != null:
			tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	else:
		TranslationServer.set_locale(now)
	if now != "en" and tree != null:
		for n in tree.root.find_children("*", "Label3D", true, false):
			_take(n)
		tree.node_added.connect(_on_node)
		again()


static func _read() -> void:
	var col := LANGS.find(now)
	var esc := RegEx.create_from_string("[.*+?^${}()|\\[\\]\\\\]")
	var args := RegEx.create_from_string("\\\\\\{([ntd])\\\\\\}")
	var block := PackedStringArray()
	for line in (FileAccess.get_file_as_string(FILE) + "\n").split("\n"):
		if line.begins_with("# ") or line == "#":
			continue
		if line != "":
			block.append(line)
			continue
		if block.size() == LANGS.size():
			var en := block[0].replace("\\n", "\n")
			var to := block[col].replace("\\n", "\n")
			if not en.contains("{"):
				exact[en] = to
			else:
				var kinds := ""
				for q in ["{n}", "{t}", "{d}"]:
					kinds += q if en.contains(q) else ""
				var rx := esc.sub(en, "\\$0", true)
				var order := PackedStringArray()
				for m in args.search_all(rx):
					order.append(m.get_string(1))
				rx = rx.replace("\\{n\\}", "(.+?)").replace("\\{t\\}", "(.+?)").replace("\\{d\\}", "([-+]?[0-9][0-9:.,]*)")
				# (its longest piece: a text without it can't be this one)
				var piece := ""
				for p in en.replace("{n}", "\t").replace("{t}", "\t").replace("{d}", "\t").split("\t"):
					if p.length() > piece.length():
						piece = p
				var first := "" if en[0] == "{" else en[0]
				if not patterns.has(first):
					patterns[first] = []
				patterns[first].append([RegEx.create_from_string("(?s)^" + rx + "$"), piece, order, to, en.length()])
		block = PackedStringArray()
	for k in patterns:
		(patterns[k] as Array).sort_custom(func(a: Array, b: Array) -> bool: return a[4] > b[4])


## Godot asks this for everything it shows.
func _get_message(src: StringName, _context: StringName) -> StringName:
	var s := str(src)
	var to := t(s)
	if to != s or not labels.is_empty():
		again()
	return StringName(to)


## Something changed (a text, or the game set a label's size): they're all
## measured before this frame's drawn.
static func again() -> void:
	if now == "en" or stale:
		return
	stale = true
	(func() -> void: Lang.step()).call_deferred()


## A text in your language (as it is, if there's none).
static func t(s: String) -> String:
	if now == "en" or s == "":
		return s
	var k = known.get(s)
	if k != null:
		return k
	if known.size() > 4000:
		known.clear()
	var to := _find(s)
	known[s] = to
	return to


## " (host) (you)", each one by itself.
static func tags(s: String) -> String:
	var out := ""
	for q in s.replace(") (", ")\t(").strip_edges().split("\t", false):
		out += " " + t(q)
	return out


static func _find(s: String) -> String:
	if exact.has(s):
		return exact[s]
	if letters == null:
		letters = RegEx.create_from_string("[A-Za-z]")
	if letters.search(s) == null:
		return s
	for first in [s[0], ""]:
		for p: Array in patterns.get(first, []):
			if not s.contains(p[1]):
				continue
			var m: RegExMatch = (p[0] as RegEx).search(s)
			if m == null:
				continue
			var to: String = p[3]
			var kinds: PackedStringArray = p[2]
			for i in range(kinds.size()):
				var a := m.get_string(i + 1)
				to = to.replace("{%d}" % (i + 1), t(a) if kinds[i] == "t" else a)
			return to
	if times == null:
		times = RegEx.create_from_string("^[0-9]+(mo|d|h|m|s)( [0-9]+(mo|d|h|m|s))*$")
	if times.search(s) != null:
		# (how long: "2d 5m")
		var words := PackedStringArray()
		for q in s.split(" "):
			var u := q.lstrip("0123456789")
			words.append(q.substr(0, q.length() - u.length()) + str(UNITS[now][u]))
		return " ".join(words)
	if dates == null:
		dates = RegEx.create_from_string("^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) ([0-9]+), ([0-9]{4})$")
	var dm := dates.search(s)
	if dm != null:
		var mo := "JanFebMarAprMayJunJulAugSepOctNovDec".find(dm.get_string(1)) / 3
		if now == "ja":
			return "%sねん %dがつ %sにち" % [dm.get_string(3), mo + 1, dm.get_string(2)]
		return "%s %s %s" % [dm.get_string(2), str(MONTHS[now]).split(" ")[mo], dm.get_string(3)]
	for sep: String in SEPS:
		if s.contains(sep):
			return sep.join(Array(s.split(sep)).map(func(q: String) -> String: return t(q)))
	var bare := s.strip_edges()
	if bare != s:
		return s.substr(0, s.find(bare)) + t(bare) + s.substr(s.find(bare) + bare.length())
	var c := s.find(": ")
	if c > 0 and exact.has(s.substr(0, c)):
		return exact[s.substr(0, c)] + ": " + t(s.substr(c + 2))
	var dots := s.length() - s.rstrip(".").length()
	if dots > 0 and exact.has(s.left(-dots)):
		return exact[s.left(-dots)] + ".".repeat(dots)
	missing[s] = true
	return s


## draw_string in your language, never wider than there's room (or than w).
static func write(c: CanvasItem, font: Font, at: Vector2, s: String, al: HorizontalAlignment, w: float, size: int, color: Color, room := 0.0) -> void:
	c.draw_string(font, at, t(s), al, w, fit(font, s, size, room if room > 0.0 else w), color)


## The size a text needs to fit into room (as wide as in English, without one).
static func fit(font: Font, s: String, size: int, room := 0.0) -> int:
	var to := t(s)
	if to == s:
		return size
	var most := room if room > 0.0 else font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * LOOSE
	var is_w := font.get_string_size(to, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return size if is_w <= most else maxi(7, int(size * most / is_w))


# ------------------------------------------------------------- the 3D labels
static func _on_node(n: Node) -> void:
	if n is Label3D:
		_take(n)


static func _take(l: Label3D) -> void:
	labels.append(l)
	texts.append("\t")
	base.append(l.pixel_size)
	given.append(l.pixel_size)
	wide.append(l.width)
	given_w.append(l.width)
	again()


## (another language) every label its own size again.
static func _let_go() -> void:
	if tree != null and tree.node_added.is_connected(_on_node):
		tree.node_added.disconnect(_on_node)
	for i in range(labels.size()):
		if is_instance_valid(labels[i]) and labels[i].pixel_size == given[i]:
			labels[i].pixel_size = base[i]
			labels[i].width = wide[i]
	labels.clear()
	texts.clear()
	base.clear()
	given.clear()
	wide.clear()
	given_w.clear()


static func step() -> void:
	if not stale:
		return
	stale = false
	var i := 0
	while i < labels.size():
		var l = labels[i]
		if not is_instance_valid(l):
			# (gone: the last one takes its place)
			var z := labels.size() - 1
			labels[i] = labels[z]
			texts[i] = texts[z]
			base[i] = base[z]
			given[i] = given[z]
			wide[i] = wide[z]
			given_w[i] = given_w[z]
			labels.resize(z)
			texts.resize(z)
			base.resize(z)
			given.resize(z)
			wide.resize(z)
			given_w.resize(z)
			continue
		if l.text != texts[i] or l.pixel_size != given[i]:
			_measure(i, l)
		i += 1


static func _measure(i: int, l: Label3D) -> void:
	texts[i] = l.text
	if l.pixel_size != given[i]:
		base[i] = l.pixel_size # (the game's own size for it)
	if l.width != given_w[i]:
		wide[i] = l.width
	var px: float = base[i]
	var to := t(l.text)
	var k := 1.0
	if to != l.text and l.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
		var f: Font = l.font if l.font != null else ThemeDB.fallback_font
		if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			# (lines that wrap: as high as in English, as wide as it was)
			l.width = wide[i]
			var high := f.get_multiline_string_size(l.text, l.horizontal_alignment, wide[i], l.font_size).y * 1.02
			while k > 0.5 and f.get_multiline_string_size(to, l.horizontal_alignment, wide[i] / k, l.font_size).y * k > high:
				k -= 0.04
			l.width = wide[i] / k
		else:
			var en := f.get_multiline_string_size(l.text, l.horizontal_alignment, -1, l.font_size)
			var it := f.get_multiline_string_size(to, l.horizontal_alignment, -1, l.font_size)
			var room := maxf(en.x * LOOSE, float(l.get_meta("room", 0.0)) / px)
			k = minf(1.0, minf(room / maxf(it.x, 1.0), en.y * 1.02 / maxf(it.y, 1.0)))
	l.pixel_size = px * k
	given[i] = l.pixel_size
	given_w[i] = l.width
