class_name UnderConstruction
extends Node3D
## Under construction (V2.3): until Monday, December 14th 2026 (by the
## internet's time), everyone but the owner (the owner's ID, and the owner's
## private .exe) is put in a room called "Under construction": dark, with a big
## red box saying UNDER CONSTRUCTION and "Install the old version", and no way
## out. On Monday the box goes away by itself and the game plays as normal.
## V2.5.2: switched off: the game's public again (ON false: nobody's ever put
## in the room; the self-test can still switch it on with force 1).
const ON := false

## until when (your own clock's date and time, from the internet's time)
const UNTIL := {"year": 2026, "month": 12, "day": 14, "hour": 0, "minute": 0, "second": 0}
const ROOM := Vector3(0, 300, -260)
## how long the game waits for the internet's time before it lets you start
const WAIT := 6.0
const RED := Color("#c81414")
const TITLE := "UNDER CONSTRUCTION"
const LINE := "Install the old version"

var main
var player: VRPlayer
var inside := false
var room: Node3D
var waited := 0.0
var check_at := 0.0
## (self-test and pictures) -1: as in the game (but not in tests or pictures),
## 0: never locked, 1: as in the game even then
var force := -1
var fake_now := -1.0
var music_was := false


func setup(p_main) -> void:
	main = p_main
	player = main.player


## The owner plays this version: the owner's ID, or the owner's own .exe.
func bypass() -> bool:
	if force == 0:
		return true
	if force == -1 and ("--selftest" in main.args or main.shot_path != ""):
		return true
	return main.owner_exe or (main.identity.id != "" and main.identity.id == Roles.owner_id())


## Your clock's date and time now (on the internet's time once it's known).
func wall_now() -> float:
	if fake_now >= 0.0:
		return fake_now
	return main.identity.now_unix() + OGStand.local_offset()


static func until_unix() -> float:
	return float(Time.get_unix_time_from_datetime_dict(UNTIL))


func locked() -> bool:
	if not ON and force != 1:
		return false
	return not bypass() and wall_now() < until_unix()


## May the game start (the rules, the tutorial)? Not while it's under
## construction, and not before the internet's time has had a moment to come in.
func allows_play() -> bool:
	if locked():
		return false
	if not ON and force != 1:
		return true
	return bypass() or main.identity.time_known or main.identity.web or waited >= WAIT


func update(dt: float, now: float) -> void:
	waited += dt
	if now < check_at:
		return
	check_at = now + 0.5
	var lock := locked()
	if lock and not inside:
		enter()
	elif not lock and inside:
		leave()


## Into the room, facing the red box.
func enter() -> void:
	inside = true
	_build()
	room.visible = true
	main.vents._move_to(ROOM + Vector3(0, 1.4, 1.6), Vector3(0, 0, -1))
	player.room_mode = true
	var sfx: Sfx = main.sfx
	if sfx.wind:
		music_was = sfx.wind.stream_paused
		sfx.wind.stream_paused = true
	print("Under construction")


## Monday: out to the island, and the game plays as normal.
func leave() -> void:
	inside = false
	if room:
		room.visible = false
	player.room_mode = false
	player.needs_spawn = true
	var sfx: Sfx = main.sfx
	if sfx.wind:
		sfx.wind.stream_paused = music_was


func _label(text: String, pix: float, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = Color.WHITE
	l.outline_size = 12
	l.outline_modulate = Color(0.25, 0, 0, 0.9)
	l.position = pos
	room.add_child(l)
	return l


## The room: dark all around, and the big red box.
func _build() -> void:
	if room:
		return
	room = Node3D.new()
	room.name = "Under construction"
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
	_label(TITLE, 0.0036, Vector3(0, 1.62, -0.535))
	_label(LINE, 0.0021, Vector3(0, 1.22, -0.535))
