class_name UpdateLock
extends Node3D
## (V2.8.0, build 72) The update detector. The update log's file on GitHub
## (updates.json, see UpdateLog) also says the game's newest build ("build")
## and where its APK is ("apk"). A Quest copy older than that is put in a dark
## room with a big red box saying PLEASE UPDATE YOUR GAME, and one button,
## UPDATE. A game can't install itself on a Quest, so UPDATE opens the new
## APK's download (on GitHub) in the Quest's browser: install it like before,
## over this one (don't uninstall first: your ID is in it). There's no other
## way out: until it's updated, the game stays in the room.
## Only the Quest APK checks, and (build 119) the PC game that's out for
## everyone, which has the same build numbers and its own link ("pc"): not the
## owner's .exe, the web, the NonSaver or the mod build. And only on what the
## internet said this time (never an old saved copy).

## this copy's build: export_presets.cfg's version/code (the self-test checks they match)
const BUILD := 119
## (P2) what it's called: export_presets.cfg's version/name
const VERSION := "P2-V1.0"
## where the newest APK is, if the file doesn't say (only these places are opened)
const APK_URL := "https://github.com/blstover9669-spec/claude-code-this/raw/refs/heads/claude/wonderful-brahmagupta-z9wixs/releases/ShroomScramble-quest.apk"
const PC_URL := "https://github.com/blstover9669-spec/claude-code-this/raw/refs/heads/claude/wonderful-brahmagupta-z9wixs/releases/ShroomScramble-PC.zip"
const SAFE := ["https://github.com/blstover9669-spec/", "https://raw.githubusercontent.com/blstover9669-spec/"]
const ROOM := Vector3(0, 300, -320)
const RED := Color("#c81414")
const TITLE := "PLEASE UPDATE YOUR GAME"
## the UPDATE button, on the front of the red box
## (P2: in front of you, where your hands are; it was on the wall, and you
## stand still in here)
const BTN_AT := Vector3(0, 1.08, 0.66)
const BTN_SIZE := Vector3(0.78, 0.22, 0.08)

var main
var player: VRPlayer
var inside := false
var room: Node3D
var button: MeshInstance3D
var hint: Label3D
var touching := [false, false]
var cool := 0.0
var check_at := 0.0
var clock := 0.0
var presses := 0
## (self-test and pictures) -1: as in the game (the Quest APK only, never in
## tests or pictures), 0: never, 1: checks anywhere
var force := -1
## (self-test) hands to poke with, and what UPDATE calls instead of the browser
var fake_hands: Array = []
var opener: Callable


func setup(p_main) -> void:
	main = p_main
	player = main.player


## Does this copy check for updates? Only the Quest APK and the public PC game.
func checks() -> bool:
	if force != -1:
		return force == 1
	if "--selftest" in main.args or main.shot_path != "":
		return false
	return Args.is_public() or (OS.has_feature("android") and not main.nonsaver and not OS.has_feature("mod"))


## Is a newer build out? (only on what the internet said this time)
func outdated() -> bool:
	var ul: UpdateLog = main.update_log
	return checks() and ul.build_known and ul.newest_build > BUILD


## Where UPDATE goes: the file's APK, if it's on the game's GitHub; else ours.
func url(on_pc := Args.is_public()) -> String:
	var u: String = main.update_log.pc if on_pc else main.update_log.apk
	for s in SAFE:
		if u.begins_with(s):
			return u
	return PC_URL if on_pc else APK_URL


func update(_dt: float, now: float) -> void:
	clock = now
	if now >= check_at:
		check_at = now + 1.0
		if checks():
			# (it looks again every 10 minutes, so a new build is noticed while playing)
			main.update_log.refresh(now)
		var want := outdated()
		if want and not inside:
			enter()
		elif not want and inside:
			leave()
	if not inside:
		return
	# (nothing takes you out of here)
	if player.head.distance_to(ROOM + Vector3(0, 1.4, 1.2)) > 3.0:
		_put()
	_poke(now)


## Into the room, facing the red box (out of any room you're in).
func enter() -> void:
	inside = true
	_build()
	room.visible = true
	if main.net.in_room():
		main.net.leave("")
	_put()
	print("Update needed: build %d is out, this is build %d" % [main.update_log.newest_build, BUILD])


func _put() -> void:
	main.vents._move_to(ROOM + Vector3(0, 1.4, 1.2), Vector3(0, 0, -1))
	player.room_mode = true


## (the file says this is the newest after all) back to the island
func leave() -> void:
	inside = false
	if room:
		room.visible = false
	player.room_mode = false
	player.needs_spawn = true


## A hand on UPDATE: the new APK's download opens.
func _poke(now: float) -> void:
	var inv := button.global_transform.affine_inverse()
	for hi in range(2):
		var p: Vector3 = fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos
		var lp: Vector3 = inv * p
		var on := absf(lp.x) < BTN_SIZE.x * 0.5 + 0.03 and absf(lp.y) < BTN_SIZE.y * 0.5 + 0.03 \
			and lp.z < BTN_SIZE.z * 0.5 + 0.07 and lp.z > -0.1
		if on and not touching[hi] and now >= cool:
			cool = now + 1.5
			press()
			player.haptic(player.hands[hi], 0.6, 0.05)
		touching[hi] = on


func press() -> void:
	presses += 1
	var u := url()
	main.sfx.click(button.global_position)
	if opener.is_valid():
		opener.call(u)
	else:
		OS.shell_open(u)
	hint.text = "The new version is downloading in your browser.\n" \
		+ ("Close this one, and open the new one." if Args.is_public() else "Install it over this one (don't uninstall it).")
	print("Update: opened the download")


func _label(text: String, pix: float, pos: Vector3, col := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = col
	l.outline_size = 12
	l.outline_modulate = Color(0.25, 0, 0, 0.9)
	l.position = pos
	room.add_child(l)
	return l


## The room: dark all around, the big red box, and UPDATE on it.
func _build() -> void:
	if room:
		return
	room = Node3D.new()
	room.name = "Please update"
	room.top_level = true
	add_child(room)
	room.global_position = ROOM
	var walls := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(7, 4, 7)
	walls.mesh = bm
	var wm := Level.unshaded(Color("#07070a"))
	wm.cull_mode = BaseMaterial3D.CULL_FRONT
	walls.material_override = wm
	walls.position = Vector3(0, 2.0, 0)
	room.add_child(walls)
	for part in [[Vector3(2.5, 1.4, 0.1), Vector3(0, 1.45, -0.62), RED.darkened(0.45)], [Vector3(2.4, 1.3, 0.12), Vector3(0, 1.45, -0.6), RED]]:
		var box := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = part[0]
		box.mesh = b
		box.position = part[1]
		box.material_override = Level.unshaded(part[2])
		room.add_child(box)
	_label(TITLE, 0.0025, Vector3(0, 1.72, -0.535))
	button = MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = BTN_SIZE
	button.mesh = bb
	button.position = BTN_AT
	button.material_override = Level.unshaded(Color("#fff7ec"))
	room.add_child(button)
	var bl := _label("UPDATE", 0.0016, BTN_AT + Vector3(0, 0, BTN_SIZE.z * 0.5 + 0.004), RED)
	bl.outline_size = 0
	hint = _label("", 0.0011, Vector3(0, 1.4, -0.535))
