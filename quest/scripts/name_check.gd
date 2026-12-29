class_name NameCheck
extends RefCounted
## (P2) Is a name gibberish, like "uagsiscsjg"? Five letters or less are always
## fine. So is a name with a real word or name in it (NameGa), one made of them
## (MoonFox), and one that sounds like a word (namo, Zorvex): how often its
## letters stand next to each other in real words, how long it goes without a
## vowel. That's looked at in each of the game's languages, and one of them is
## enough (Sakura is fine in English, too). Every language has its own .txt of
## 150,000 names and words (data/names, made by tools/names/make_lists.py; the
## tried-out rule's in there too). They're A to Z, so finding one takes a few
## looks, not 150,000.

const DIR := "res://data/names/"
const LANGS := ["en", "es", "ru", "ja"]
const FREE := 5
const ROWS := ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
## numbers that stand for letters (P1CKL3S)
const LEET := {"4": "a", "3": "e", "1": "i", "0": "o", "5": "s", "7": "t", "8": "b"}
## the keyboard's gray for this long while a name's looked at (it takes a
## thousandth of that: nobody would see it)
const LOOKS := 1.0
const WAIT_TEXT := "Give me a second..."
const NO_TEXT := "cannot put gibberish in name"
## (build 108) bad words: the same word roots the lists were cleaned with (their
## letters moved by 13, so nobody reads them by accident)
const RUDE_TEXT := "cannot put bad words in name"
const RUDE_FILE := DIR + "rude.txt"
const GRAY := Color("#85858c")
const RED := Color("#f0261c")

## language -> {common, all (both A to Z), pairs, m, s, w, limit}
static var lists := {}
static var task := -1
static var roots := {}


## All four, in the background, as soon as a name keyboard's open (they take
## about 40 MB then, so forget() them afterwards).
static func read_ahead() -> void:
	if lists.is_empty() and task < 0:
		task = WorkerThreadPool.add_task(_read)


static func _read() -> void:
	var out := {}
	var sounds = JSON.parse_string(FileAccess.get_file_as_string(DIR + "sounds.json")) if FileAccess.file_exists(DIR + "sounds.json") else null
	if typeof(sounds) == TYPE_DICTIONARY:
		for l in ["en", "es", "ru", "ja"]:
			var f: String = DIR + "names_%s.txt" % l
			if not FileAccess.file_exists(f) or not (sounds as Dictionary).has(l):
				continue
			var t := FileAccess.get_file_as_string(f).split("\n", false)
			if t.size() < 2 or not t[0].begins_with("COMMON "):
				continue
			var c := int(t[0].substr(7))
			var q: Dictionary = sounds[l]
			var p := PackedFloat32Array(q["pairs"])
			for i in range(p.size()):
				p[i] *= 0.001
			out[l] = {"common": t.slice(1, 1 + c), "all": t.slice(2 + c), "pairs": p, "m": PackedFloat64Array(q["m"]), "s": PackedFloat64Array(q["s"]),
				"w": PackedFloat64Array(q["w"]), "limit": float(q["limit"])}
	lists = out


## They're read (or being read by nobody).
static func done() -> bool:
	return task < 0 or WorkerThreadPool.is_task_completed(task)


static func forget() -> void:
	ready()
	lists = {}
	roots = {}


static func ready() -> bool:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
	return not lists.is_empty()


static func _has(l: PackedStringArray, s: String) -> bool:
	var i := l.bsearch(s)
	return i < l.size() and l[i] == s


static func letters(s: String) -> String:
	var out := ""
	for c in s:
		if c >= "a" and c <= "z":
			out += c
	return out


static func gibberish(name: String) -> bool:
	if not ready():
		return false # (the lists aren't there: every name's fine)
	var n := name.to_lower()
	var with := ""
	for c in n:
		with += str(LEET.get(c, c))
	var forms := [letters(n)]
	if letters(with) != forms[0]:
		forms.append(letters(with))
	if forms.all(func(s: String) -> bool: return s.length() <= FREE):
		return false
	for s: String in forms:
		if s.length() <= FREE or keys_in_a_row(s) >= 5 or same_in_a_row(s) >= 5:
			continue
		for l in lists:
			if fine_in(s, lists[l]):
				return false
	return true


## (build 108) Is there a bad word in it? Also with numbers for letters, with
## spaces between them, with one letter many times, or stuck to normal words.
## Names made of normal words are fine (GRASSHOPPER), and so are the ones that
## only look like it (PEACOCK, the "=" line).
static func rude(name: String) -> bool:
	if roots.is_empty():
		_read_roots()
	var n := name.to_lower()
	var words := Array(n.split(" ", false)).map(letters)
	if ready() and not words.is_empty() and words.all(_normal):
		return false
	var forms := []
	for one in ["i", "l"]:
		var s := ""
		for c in n:
			s += one if c == "1" else str(LEET.get(c, c))
		for f: String in [letters(n), letters(s), _at_most(letters(s), 1), _at_most(letters(s), 2), letters(s).lstrip("x").rstrip("x")]:
			f = (roots["="] as RegEx).sub(f, "", true)
			if f != "" and not forms.has(f):
				forms.append(f)
	for w: String in forms + words.filter(func(q: String) -> bool: return (roots["="] as RegEx).search(q) == null):
		if not _normal(w) and roots["any"].any(func(r: RegEx) -> bool: return r.search(w) != null):
			return true
	# (stuck to normal words: a whole bad word is what's left of them)
	for f: String in forms:
		for i in range(f.length() - 2):
			if i > 0 and not _normal(f.left(i)):
				continue
			for k in range(3, f.length() - i + 1):
				if (i > 0 or i + k < f.length()) and (i + k == f.length() or _normal(f.substr(i + k))) \
						and roots["words"].any(func(r: RegEx) -> bool: return r.search(f.substr(i, k)) != null):
					return true
	return false


## rude.txt: a language, "*" (all of them) or "+" (only for names), and its word
## roots. "=": innocent words. "any": looked for anywhere; "words": the ones
## that are bad only as a word of their own (^...$), your language's and English.
static func _read_roots() -> void:
	roots = {"any": [], "words": []}
	for line in FileAccess.get_file_as_string(RUDE_FILE).split("\n", false):
		var l := line.left(line.find(" "))
		var t := _by_13(line.substr(line.find(" ") + 1))
		if l == "=":
			roots["="] = RegEx.create_from_string(t)
			continue
		roots["any"].append(RegEx.create_from_string(t))
		if l in ["*", "+", "en", Lang.now]:
			var alone := []
			var from := 0
			var deep := 0
			for i in range(t.length() + 1):
				var c := t[i] if i < t.length() else "|"
				deep += 1 if c in "([{" else (-1 if c in ")]}" else 0)
				if c == "|" and deep == 0:
					var one := t.substr(from, i - from)
					if one.begins_with("^"):
						alone.append(one)
					from = i + 1
			if not alone.is_empty():
				roots["words"].append(RegEx.create_from_string("|".join(alone)))


static func _by_13(s: String) -> String:
	var out := ""
	for c in s:
		var u := c.unicode_at(0)
		if u >= 97 and u <= 122:
			c = char((u - 97 + 13) % 26 + 97)
		out += c
	return out


## fuuuun -> fun (1) or fuun (2)
static func _at_most(s: String, k: int) -> String:
	var out := ""
	for c in s:
		if not out.ends_with(c.repeat(k)):
			out += c
	return out


## A word of your language, or an English one (there are no bad ones in the lists).
static func _normal(w: String) -> bool:
	return w.length() >= 3 and ["en", Lang.now].any(func(l: String) -> bool: return lists.has(l) and _has(lists[l]["all"], w))


## asdfgh, or poiuyt
static func keys_in_a_row(s: String) -> int:
	var best := 1
	for d in [1, -1]:
		var run := 1
		for i in range(s.length() - 1):
			var hit := false
			for r: String in ROWS:
				var k := r.find(s[i])
				if k >= 0 and k + d >= 0 and k + d < r.length() and r[k + d] == s[i + 1]:
					hit = true
			run = run + 1 if hit else 1
			best = maxi(best, run)
	return best


static func same_in_a_row(s: String) -> int:
	var best := 1
	var run := 1
	for i in range(1, s.length()):
		run = run + 1 if s[i] == s[i - 1] else 1
		best = maxi(best, run)
	return best


static func fine_in(s: String, L: Dictionary) -> bool:
	var n := s.length()
	var all: PackedStringArray = L["all"]
	var common: PackedStringArray = L["common"]
	# made of names and words only, put together
	var ok := [true]
	for j in range(1, n + 1):
		var hit := false
		for i in range(0, j - 2):
			if ok[i] and _has(all, s.substr(i, j - i)):
				hit = true
				break
		ok.append(hit)
	if ok[n]:
		return true
	# one of them in it
	for i in range(n):
		for k in range(4, n - i + 1):
			var p := s.substr(i, k)
			if (k >= 5 or k * 2 >= n) and _has(common, p):
				return true
			if k >= 5 and k * 2 >= n and _has(all, p):
				return true
	return sound(s, L) <= float(L["limit"])


static func _vowel(c: String) -> bool:
	return "aeiouy".contains(c)


## How much it sounds like mashing the keyboard (below 0: like a word).
static func sound(s: String, L: Dictionary) -> float:
	var pairs: PackedFloat32Array = L["pairs"]
	var n := s.length()
	var p := PackedFloat64Array()
	var last := 0
	for i in range(n + 1):
		var c := 27 if i == n else s.unicode_at(i) - 96
		p.append(pairs[last * 28 + c])
		last = c
	p.sort()
	var sum := 0.0
	for x in p:
		sum += x
	var low := (p[0] + p[1] + p[2]) / 3.0
	var run := 0
	var most := 0
	var vrun := 0
	var vmost := 0
	var vowels := 0
	for c in s:
		if _vowel(c):
			vowels += 1
			vrun += 1
			run = 0
		else:
			run += 1
			vrun = 0
		most = maxi(most, run)
		vmost = maxi(vmost, vrun)
	var v := float(vowels) / n
	var f := [sum / p.size(), low, minf(most, 6), minf(vmost, 5), v, absf(v - 0.4)]
	var out: float = L["w"][6]
	for i in range(6):
		out += (float(f[i]) - float(L["m"][i])) / float(L["s"][i]) * float(L["w"][i])
	return out
