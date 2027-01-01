class_name RealGate
extends Node3D
## REAL SCRAMBLE's door (the SteamVR copy): the setting on the STEAMVR tab,
## which graphics cards may turn it on (GTX 1080 Ti and up), the BLOCKED
## screen, the warning, and opening the game again in the stronger graphics
## engine it needs (Forward+), and back.
## Saved in the "steamvr" part of the profile: real (1 on), real_try (how many
## times it's been opened without getting going: after 2 it's turned off, so a
## computer that can't do it is never stuck), real_warn (the warning's still
## to be read).
## (build 119) Its files come from the internet the first time (RealPack), with
## a bar that says how far it is.

const W := 0.62
const H := 0.62
const RED := Color("#ff4136")
const GREEN := Color("#2ecc40")
const TEXT := Color("#fff7ec")
const DIM := Color("#cbb8f0")

const WARNING := ["PLEASE READ THIS WARNING", [
	"This version has graphics way better than",
	"normal Shroom Scramble. If you have a bad PC",
	"this may lag BADLY.",
	"",
	"SUPPORTED GPUS:",
	"GTX 1080 Ti",
	"and better",
	"",
	"On a laptop with an NVIDIA card that's not",
	"better than this, it will lag, so we block",
	"people with a GPU under the supported ones."]]
const BLOCKED := ["BLOCKED", [
	"Your system does not support the requirement",
	"(yes, a single requirement) to turn this",
	"setting on.",
	"",
	"SUPPORTED GPUS:",
	"GTX 1080 Ti",
	"and up",
	"",
	"Your graphics card:",
	"%s",
	"",
	"Once you have a better system you will be",
	"able to play this setting."]]

const LOADING := ["REAL SCRAMBLE", [
	"First the game gets its map, pictures and",
	"sounds: %d MB. Only this one time.",
	"",
	"Then it closes and opens again by itself."]]

var main
## its files, while they're coming, and the bar
var pack: RealPack
var bar: MeshInstance3D
var bar_says: Label3D
var panel: Node3D
## the warning still has to be shown
var waiting := false
var kind := ""
var buttons: Array = []
var on_btn := ["", ""]
var cool := 0.0
var ok_at := -1.0
## (self-test) what it would have opened, instead of opening it
var dry := false
var launched: Array = []


func setup(p_main) -> void:
	main = p_main


# ======================================================= the graphics card

## This computer's graphics cards, the one the game's using first.
static func cards(args := PackedStringArray()) -> PackedStringArray:
	for a in args:
		if a.begins_with("--gpu="):
			return PackedStringArray([a.substr(6)])
	var out := PackedStringArray([clean(RenderingServer.get_video_adapter_name())])
	if OS.get_name() == "Windows":
		# (a laptop can have two: the weak one may be drawing right now)
		var lines := []
		OS.execute("reg", ["query", "HKLM\\SYSTEM\\CurrentControlSet\\Control\\Class\\{4d36e968-e325-11ce-bfc1-08002be10318}", "/s", "/v", "DriverDesc"], lines)
		for l in "\n".join(lines).split("\n"):
			var at: int = l.find("REG_SZ")
			if at > 0:
				var n := l.substr(at + 6).strip_edges()
				if n != "" and not out.has(n):
					out.append(n)
	return out


## "ANGLE (NVIDIA, NVIDIA GeForce GTX 1080 Ti (0x..) Direct3D11...)" and
## "NVIDIA GeForce GTX 1080 Ti/PCIe/SSE2" are just its name.
static func clean(n: String) -> String:
	if n.begins_with("ANGLE ("):
		var bits := n.substr(7).split(",")
		if bits.size() > 1:
			n = bits[1].strip_edges()
	for cut in ["/PCI", " (0x", " Direct3D", " OpenGL"]:
		var at := n.find(cut)
		if at > 0:
			n = n.substr(0, at)
	return n.strip_edges()


## Is this card a GTX 1080 Ti or better? (Anything it doesn't know: no.)
static func good(card: String) -> bool:
	var n := card.to_upper().replace("(TM)", "").replace("(R)", "").replace("NVIDIA", "").replace("GEFORCE", "").replace("  ", " ").strip_edges()
	var laptop := n.contains("LAPTOP") or n.contains("MAX-Q") or n.contains("MOBILE") or n.contains("NOTEBOOK")
	var re := RegEx.new()
	var is_amd := n.contains("RADEON") or n.contains("AMD")
	if n.contains("ARC"):
		re.compile("([AB])(\\d{3})")
		var m := re.search(n)
		return m != null and (m.get_string(1) == "B" or int(m.get_string(2)) >= 750) and not n.contains("M ")
	if is_amd:
		if n.contains("RADEON VII"):
			return true
		re.compile("RX ?(\\d{4})(M|S)? ?(XTX|XT|GRE)?")
		var m := re.search(n)
		if m == null:
			return false
		var num := int(m.get_string(1))
		var small := m.get_string(2) != ""
		var xt := m.get_string(3) != ""
		var gen := num / 1000
		var tier := num % 1000
		if gen == 5:
			return tier >= 700 and xt and not small
		if gen == 6:
			return (tier >= 700 if small else (tier >= 650 or (tier == 600 and xt)))
		if gen == 7:
			return (tier >= 700 if small else tier >= 600)
		return gen == 9 and tier >= 60 and not small
	# NVIDIA
	if n.contains("TITAN"):
		return n.contains("TITAN X (PASCAL)") or n.contains("TITAN XP") or n.contains("TITAN V") or n.contains("TITAN RTX")
	re.compile("GTX ?(\\d{3,4}) ?(TI)?")
	var g := re.search(n)
	if g != null:
		return int(g.get_string(1)) == 1080 and g.get_string(2) == "TI"
	re.compile("RTX ?A?(\\d{4}) ?(TI)? ?(SUPER)?")
	var r := re.search(n)
	if r == null:
		return false
	var num := int(r.get_string(1))
	var ti := r.get_string(2) != ""
	var sup := r.get_string(3) != ""
	if n.contains("RTX A") or n.contains("RTX PRO") or num % 1000 == 0:
		return num >= 4000
	var gen := num / 1000
	var tier := num % 100
	if gen == 2:
		if laptop:
			return tier >= 80 and not n.contains("MAX-Q")
		return tier >= 70
	if gen == 3:
		return tier >= (70 if laptop else 60) and not (laptop and n.contains("MAX-Q"))
	if gen == 4:
		return tier >= 60
	return gen >= 5 and (tier >= 50 or ti or sup)


static func check(args := PackedStringArray()) -> Dictionary:
	var c := cards(args)
	for n in c:
		if good(n):
			return {"ok": true, "name": n}
	return {"ok": false, "name": c[0] if c.size() == 1 else ", ".join(c)}


# ====================================================== on, off, and restart

func value() -> bool:
	return int(main.profile.get_value("steamvr", "real", 0)) == 1


func _save(k: String, v: int) -> void:
	main.profile.set_value("steamvr", k, v)
	main.profile.save(main.profile_path)


## The setting's button: on (if the graphics card's good enough) or off.
func press() -> void:
	if value() or main.real != null:
		_save("real", 0)
		_save("real_try", 0)
		if main.real != null:
			_restart(false)
		return
	var c := check(main.args)
	if not c["ok"]:
		show_panel("blocked", str(c["name"]))
		return
	if not RealPack.have():
		get_files()
		return
	_turn_on()


func _turn_on() -> void:
	_save("real", 1)
	_save("real_try", 0)
	_save("real_warn", 1)
	_restart(true)


## (build 119) Its files first; when they're here it goes on by itself.
func get_files() -> void:
	if main.settings.open:
		main.settings.toggle()
	if pack == null:
		pack = RealPack.new()
		add_child(pack)
	show_panel("load")
	pack.begin()
	_show_load()


func _show_load() -> void:
	if kind != "load" or bar == null:
		return
	var k := pack.done() if pack.state in ["load", "unpack", "ok"] else 0.0
	bar.scale.x = maxf(k, 0.002)
	bar.position.x = -0.24 + 0.24 * k
	var t := "%d%%" % roundi(k * 100.0)
	match pack.state:
		"unpack", "ok":
			t = "Almost there..."
		"offline":
			t = "That didn't work. Is there internet?"
		"broken":
			t = "That didn't work. Is the disk full?"
	var failed := pack.state in ["offline", "broken"]
	if bar_says.text != t:
		bar_says.text = t
		bar_says.modulate = RED if failed else Color.WHITE
		if failed != (buttons.size() == 2):
			# (TRY AGAIN shows up)
			show_panel("load")
			_show_load()


## Opens the game again, in the engine REAL SCRAMBLE needs (or the normal
## one), and closes this one.
func _restart(real: bool) -> void:
	if main.settings.open:
		main.settings.toggle()
	if dry:
		open_again(main, real, true, launched)
		return
	main._show_loading(real)
	await get_tree().create_timer(0.35).timeout
	if not open_again(main, real):
		# (it couldn't: nothing changes)
		_save("real", 0 if real else 1)
		main.loading_fade = 0.0
		main.ui.toast("Couldn't open the game again: close it and open it yourself", Color("#ffd43b"), true, 5.0)


static func open_again(m, real: bool, dry_run := false, log_to: Array = []) -> bool:
	var a := PackedStringArray()
	if real:
		a.append_array(["--rendering-method", "forward_plus"])
	a.append("--")
	for x in m.args:
		if not x in ["--real", "--real2", "--was-vr"]:
			a.append(x)
	if real:
		a.append("--real")
	# (VR's on here: the next one may have to wait for the headset)
	var xi := XRServer.find_interface("OpenXR")
	if m.xr_on or (xi != null and xi.is_initialized()):
		a.append("--was-vr")
	log_to.append(a)
	if dry_run:
		return true
	var pid := OS.create_process(OS.get_executable_path(), a)
	if pid <= 0:
		return false
	print("REAL SCRAMBLE %s: opening again (%s)" % ["on" if real else "off", " ".join(a)])
	m.get_tree().quit()
	return true


## At the very start: should this game be the other one? (True: it's opening
## again, stop here.)
static func at_start(m) -> bool:
	if "--real" in m.args or m.web:
		return false
	var p := ConfigFile.new()
	if p.load(m.profile_path) != OK or int(p.get_value("steamvr", "real", 0)) != 1:
		return false
	if not RealPack.have():
		# (build 119: its files are new, or gone: they're loaded in the normal game)
		m.real_missing = true
		return false
	var tries := int(p.get_value("steamvr", "real_try", 0))
	if tries >= 2:
		# (it never got going, twice: this computer can't, so it's off)
		p.set_value("steamvr", "real", 0)
		p.set_value("steamvr", "real_try", 0)
		p.save(m.profile_path)
		m.real_failed = true
		return false
	p.set_value("steamvr", "real_try", tries + 1)
	p.save(m.profile_path)
	return open_again(m, true)


## VR was on, and it didn't come back in the game that opened after (this one):
## the headset may still have been busy with the last one. Once more, a
## moment later. (True: it's opening again.)
static func vr_again(m) -> bool:
	if not "--was-vr" in m.args or "--real2" in m.args:
		return false
	OS.delay_msec(2500)
	# (build 119: the normal game too, after it's been switched off, LOG IN or LOG OUT)
	var a := PackedStringArray(["--rendering-method", "forward_plus", "--"] if "--real" in m.args else ["--"])
	a.append_array(m.args)
	a.append("--real2")
	if OS.create_process(OS.get_executable_path(), a) <= 0:
		return false
	print("VR didn't come back, trying once more")
	m.get_tree().quit()
	return true


## It's up and running: it can be trusted from now on; the warning the first
## time.
func all_good() -> void:
	_save("real_try", 0)
	# (the card that's really drawing: a laptop may have picked its weak one)
	var using := clean(RenderingServer.get_video_adapter_name())
	print("REAL SCRAMBLE is on: ", using)
	var pretend := false
	for a in main.args:
		pretend = pretend or a.begins_with("--gpu=")
	if not pretend and not good(using):
		# (off from the next start on)
		_save("real", 0)
		show_panel("blocked", using)
		return
	waiting = int(main.profile.get_value("steamvr", "real_warn", 1)) == 1


## The warning waits its turn: never on top of the Terms of Service, the
## tutorial or the wardrobe.
func _clear_now() -> bool:
	return not main.tos_needed() and not main.wardrobe.active and not main.tutorial.active


# ============================================================== the panels

func show_panel(what: String, card := "") -> void:
	close()
	kind = what
	var d: Array = {"warning": WARNING, "load": LOADING}.get(what, BLOCKED)
	panel = Node3D.new()
	panel.name = "RealPanel"
	panel.top_level = true
	add_child(panel)
	var edge: Color = {"warning": Color("#ffd43b"), "load": Color("#7bdff2")}.get(what, RED)
	_box(Vector3(W + 0.018, H + 0.018, 0.008), Vector3(0, 0, -0.014), edge)
	_box(Vector3(W, H, 0.012), Vector3(0, 0, -0.008), Color("#140a24"))
	_label(d[0], {"warning": 0.00078, "load": 0.00104}.get(what, 0.0014), Vector3(0, H * 0.5 - 0.055, 0.002), edge, main.fonts["bold"])
	var y := H * 0.5 - 0.125
	for l: String in d[1]:
		var big := l.begins_with("SUPPORTED") or l.begins_with("GTX") or l.begins_with("and ")
		if l == "":
			y -= 0.014
			continue
		var t := l % card if l.contains("%s") else (l % RealPack.megabytes() if l.contains("%d") else l)
		var px := 0.00046 if big else 0.0004
		var wide := (main.fonts["semibold"] as Font).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		px = minf(px, (W - 0.05) / maxf(wide, 1.0))
		var rl: Label3D = _label(t, px, Vector3(0, y, 0.002), Color("#7bed9f") if big else (Color("#ffd43b") if l.contains("%s") else TEXT), main.fonts["bold" if big else "semibold"])
		rl.set_meta("room", W - 0.05)
		y -= 0.033
	buttons = [["ok", "OK", Vector3(-0.13 if what == "warning" else 0.0, -H * 0.5 + 0.05, 0), GREEN]]
	if what == "warning":
		buttons.append(["off", "TURN IT OFF", Vector3(0.13, -H * 0.5 + 0.05, 0), RED])
	elif what == "load":
		var failed := pack != null and pack.state in ["offline", "broken"]
		buttons = [["stop", "CANCEL", Vector3(0.13 if failed else 0.0, -H * 0.5 + 0.05, 0), RED]]
		if failed:
			buttons.append(["again", "TRY AGAIN", Vector3(-0.13, -H * 0.5 + 0.05, 0), GREEN])
		_box(Vector3(0.5, 0.05, 0.004), Vector3(0, -0.06, 0), Color("#3a2a5c"))
		bar = _box(Vector3(0.48, 0.034, 0.006), Vector3(0, -0.06, 0.002), Color("#7bdff2"))
		bar_says = _label("", 0.0005, Vector3(0, -0.125, 0.002), Color.WHITE, main.fonts["bold"])
	for b in buttons:
		_box(Vector3(0.22, 0.06, 0.014), b[2], b[3])
		_label(b[1], 0.00056, (b[2] as Vector3) + Vector3(0, 0, 0.009), Color.WHITE, main.fonts["bold"])
	var pl: VRPlayer = main.player
	var f := pl.head_basis * Vector3(0, 0, -1)
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)
	panel.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), pl.head + f * 0.62 + Vector3(0, -0.05, 0))
	ok_at = 0.8


func close() -> void:
	if panel:
		panel.queue_free()
		panel = null
	kind = ""
	buttons = []
	bar = null
	bar_says = null


func press_button(id: String) -> void:
	var was := kind
	main.sfx.click(main.player.head)
	if was == "load":
		if id == "again":
			get_files()
		else:
			pack.stop()
			pack.state = ""
			_save("real", 0)
			close()
		return
	if was == "warning":
		_save("real_warn", 0)
	close()
	if id == "off":
		press()


func update(dt: float, _now: float) -> void:
	if waiting and panel == null and _clear_now():
		waiting = false
		show_panel("warning")
	if main.real_missing and panel == null and _clear_now():
		main.real_missing = false
		get_files()
	if kind == "load":
		if pack.state == "ok":
			pack.state = ""
			close()
			_turn_on()
			return
		_show_load()
	if panel == null:
		return
	ok_at -= dt
	cool -= dt
	if panel.global_position.distance_to(main.player.head) > 3.0:
		# (it follows if you've gone somewhere: it's there to be read)
		var k := kind
		if k in ["warning", "load"]:
			show_panel(k)
		else:
			close()
		return
	var inv := panel.global_transform.affine_inverse()
	for hi in range(2):
		var lp: Vector3 = inv * (main.player.hands[hi].pos as Vector3)
		var on := ""
		if lp.z < 0.07 and lp.z > -0.05:
			for b in buttons:
				if absf(lp.x - b[2].x) < 0.12 and absf(lp.y - b[2].y) < 0.042:
					on = b[0]
		if on != "" and on != on_btn[hi] and cool <= 0.0 and ok_at <= 0.0:
			cool = 0.5
			main.player.haptic(main.player.hands[hi], 0.5, 0.04)
			press_button(on)
			return
		on_btn[hi] = on


func _box(size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Level.unshaded(col)
	mi.position = pos
	mi.layers = Mirror.EYES_ONLY | Horror.VISION
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.add_child(mi)
	return mi


func _label(text: String, px: float, pos: Vector3, col: Color, font: Font) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = px
	l.text = text
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.layers = Mirror.EYES_ONLY | Horror.VISION
	panel.add_child(l)
	return l
