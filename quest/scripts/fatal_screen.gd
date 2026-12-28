class_name FatalScreen
extends Node
## (P2) The FATAL_ERR_SCREEN: one of the services didn't load (Services), so
## instead of the game there's this: which one and why, TRY AGAIN, and PLAY
## OFFLINE. Nothing takes you out of here but those two buttons.

const ROOM := Vector3(0, 300, -360)
const TITLE := "FATAL_ERR"
const RED := Color("#ff2d2d")
const BTN := Vector3(0.36, 0.095, 0.045)
## where your eyes are (within reach of the buttons)
const STAND := Vector3(0, 1.42, 0.06)
const BUTTONS := {"again": [Vector3(-0.205, 1.055, -0.5), "TRY AGAIN", Color("#fff7ec"), Color("#a01212")], "offline": [Vector3(0.205, 1.055, -0.5), "PLAY OFFLINE", Color("#3a3f4c"), Color("#fff7ec")]}

var main
var player: VRPlayer
var inside := false
var room: Node3D
var title: Label3D
var ghost: Label3D
var lines: Label3D
var buttons := {}
var touching := {}
var cool := 0.0
var clock := 0.0
var trying := false
## (self-test and pictures) hands to poke with
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player


func enter() -> void:
	_build()
	inside = true
	trying = false
	room.visible = true
	cool = clock + 0.8
	_write()
	_put()
	main.sfx._play2d("fatal", 0.8)
	print("FATAL_ERR: " + ", ".join(main.services.failed()))


func leave() -> void:
	inside = false
	if room:
		room.visible = false
	player.room_mode = false
	player.needs_spawn = true


func _put() -> void:
	main.vents._move_to(ROOM + STAND, Vector3(0, 0, -1))
	player.room_mode = true


## What broke, and why.
func _write() -> void:
	if trying:
		lines.text = tr("Trying again...")
		return
	var out := PackedStringArray()
	for k in main.services.failed():
		out.append(tr("%s didn't load") % tr(Services.NAMES[k]).to_upper())
		out.append(tr("Why: %s") % main.services.why[k])
	lines.text = "\n".join(out)


func update(_dt: float, now: float) -> void:
	clock = now
	if not inside:
		return
	if player.head.distance_to(ROOM + STAND) > 3.0:
		_put()
	# (it's broken: the title jumps about now and then)
	var j := fmod(now * 1.7, 1.0) < 0.16
	ghost.visible = j
	ghost.position = title.position + Vector3(randf_range(-0.018, 0.018), randf_range(-0.007, 0.007), -0.002)
	if trying:
		return
	for id in buttons:
		var inv: Transform3D = (buttons[id]["box"] as Node3D).global_transform.affine_inverse()
		for hi in range(2):
			var p: Vector3 = fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos
			var lp: Vector3 = inv * p
			var hit := absf(lp.x) < BTN.x * 0.5 + 0.02 and absf(lp.y) < BTN.y * 0.5 + 0.02 and lp.z < BTN.z * 0.5 + 0.07 and lp.z > -0.1
			var was: bool = touching.get([id, hi], true)
			touching[[id, hi]] = hit
			if hit and not was and now >= cool:
				cool = now + 1.0
				player.haptic(player.hands[hi], 0.6, 0.05)
				press(id)
				return


## TRY AGAIN, or PLAY OFFLINE (the game keeps trying by itself after that).
func press(id: String) -> void:
	if trying or not inside:
		return
	main.sfx.click((buttons[id]["box"] as Node3D).global_position)
	if id == "offline":
		print("FATAL_ERR: playing offline")
		main.after_services()
		leave()
		return
	trying = true
	_gray(true)
	_write()
	await main.online.retry()
	await main.services.run()
	trying = false
	_gray(false)
	if main.services.failed().is_empty():
		main.after_services()
		leave()
	else:
		cool = clock + 0.6
		_write()
		main.sfx.no()


func _gray(on: bool) -> void:
	for id in buttons:
		(buttons[id]["mat"] as StandardMaterial3D).albedo_color = Color("#2a2a2e") if on else BUTTONS[id][2]


func _label(text: String, pix: float, pos: Vector3, col: Color) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	room.add_child(l)
	return l


func _build() -> void:
	if room:
		return
	room = Node3D.new()
	room.name = "FATAL_ERR_SCREEN"
	room.top_level = true
	add_child(room)
	room.global_position = ROOM
	var walls := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(7, 4, 7)
	walls.mesh = bm
	var wm := Level.unshaded(Color("#050507"))
	wm.cull_mode = BaseMaterial3D.CULL_FRONT
	walls.material_override = wm
	walls.position = Vector3(0, 2.0, 0)
	room.add_child(walls)
	for part in [[Vector3(1.0, 0.80, 0.03), Vector3(0, 1.30, -0.575), RED], [Vector3(0.982, 0.782, 0.036), Vector3(0, 1.30, -0.573), Color("#0b0b10")]]:
		var box := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = part[0]
		box.mesh = b
		box.position = part[1]
		box.material_override = Level.unshaded(part[2])
		room.add_child(box)
	ghost = _label(TITLE, 0.0021, Vector3(0, 1.575, -0.553), Color(0.2, 0.95, 1.0, 0.75))
	title = _label(TITLE, 0.0021, Vector3(0, 1.575, -0.55), RED)
	lines = _label("", 0.00064, Vector3(0, 1.325, -0.55), Color("#fff7ec"))
	lines.width = 1420
	lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.line_spacing = 10
	for l in [title, ghost, lines]:
		(l as Label3D).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for id in BUTTONS:
		var q: Array = BUTTONS[id]
		var box := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = BTN
		box.mesh = bb
		box.position = q[0]
		var mat := Level.unshaded(q[2])
		box.material_override = mat
		room.add_child(box)
		_label(q[1], 0.00072, (q[0] as Vector3) + Vector3(0, 0, BTN.z * 0.5 + 0.004), q[3])
		buttons[id] = {"box": box, "mat": mat}
