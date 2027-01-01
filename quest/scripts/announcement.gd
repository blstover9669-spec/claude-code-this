class_name Announcement
extends Node
## (P2) A small white announcement in front of you, with OK on it. It opens
## once, the first time you play patch 2 (that it did is in your save).

const KEY := "told"
const TEXT := "Your save has been reset\ndue to Claude's new computer update.\n\nOur APK key was lost,\nand then we renewed it."
const SIZE := Vector2(0.74, 0.46)
const BTN := Vector2(0.2, 0.075)
const BTN_Y := -0.155
const INK := Color("#16161c")
## how far in front of your eyes, and how much lower
const FAR := 0.72
const LOW := 0.13

var main
var player: VRPlayer
var open := false
var board: Node3D
var ok_key: Node3D
var ok_mat: StandardMaterial3D
var touching := [true, true]
var cool := 0.0
var clock := 0.0
var wait := 0.0
## (self-test and pictures) hands to poke with, and show it whatever's saved
var fake_hands: Array = []
var force := false


func setup(p_main) -> void:
	main = p_main
	player = main.player


## Still to read (nothing else opens before it: the rules, the tutorial).
func waiting() -> bool:
	if force:
		return true
	# (build 119: the PC game for everyone never had the save it's about)
	return not main.nonsaver and not main.web and not Args.is_public() and not bool(main.profile.get_value("p2", KEY, false))


func update(dt: float, now: float) -> void:
	clock = now
	if not open:
		if not waiting() or main.fatal.inside or (main.update_lock and main.update_lock.inside) or player.needs_spawn or player.room_mode:
			wait = 0.0
			return
		wait += dt
		if wait > 0.7:
			_open()
		return
	# (you walked away from it: it's in front of you again)
	if board.global_position.distance_to(player.head) > 2.2:
		_put()
	var inv := ok_key.global_transform.affine_inverse()
	for hi in range(2):
		var p: Vector3 = fake_hands[hi] if fake_hands.size() == 2 else player.hands[hi].pos
		var lp: Vector3 = inv * p
		var hit := absf(lp.x) < BTN.x * 0.5 + 0.02 and absf(lp.y) < BTN.y * 0.5 + 0.02 and lp.z < 0.06 and lp.z > -0.12
		if hit and not touching[hi] and now >= cool:
			player.haptic(player.hands[hi], 0.5, 0.04)
			press()
			return
		touching[hi] = hit


## OK: never again.
func press() -> void:
	if not open:
		return
	open = false
	force = false
	board.visible = false
	main.sfx.click(ok_key.global_position)
	main.profile.set_value("p2", KEY, true)
	main.profile.save(main.profile_path)
	print("Announcement: OK")


func _open() -> void:
	open = true
	cool = clock + 0.4
	touching = [true, true]
	_build()
	board.visible = true
	_put()
	main.sfx._play3d("chirp", board.global_position, 0.6)


func _put() -> void:
	var f := -player.head_basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.05 else Vector3(0, 0, -1)
	board.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP) * Basis(Vector3.RIGHT, -0.12), player.head + f * FAR + Vector3(0, -LOW, 0))


## A flat board with round corners.
static func plate(size: Vector2, r: float, col: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector2Array()
	for c in range(4):
		var at := Vector2(size.x * 0.5 - r, size.y * 0.5 - r) * Vector2(1 if c == 0 or c == 3 else -1, 1 if c < 2 else -1)
		for i in range(9):
			var a := (c + i / 8.0) * PI * 0.5
			pts.append(at + Vector2(cos(a), sin(a)) * r)
	for i in range(pts.size()):
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		for q in [Vector2.ZERO, b, a]:
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(q.x, q.y, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := Level.unshaded(col)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


func _build() -> void:
	if board:
		return
	board = Node3D.new()
	board.name = "Announcement"
	board.top_level = true
	add_child(board)
	var rim := plate(SIZE + Vector2(0.014, 0.014), 0.042, Color("#c9ccd6"))
	rim.position.z = -0.003
	board.add_child(rim)
	board.add_child(plate(SIZE, 0.036, Color.WHITE))
	var l := _label(TEXT, 0.00052, Vector3(0, 0.062, 0.003), INK)
	l.line_spacing = 6
	ok_key = Node3D.new()
	ok_key.position = Vector3(0, BTN_Y, 0.012)
	board.add_child(ok_key)
	var k := plate(BTN, 0.022, Color("#2f7bff"))
	ok_mat = k.material_override
	ok_key.add_child(k)
	var o := _label("OK", 0.00062, Vector3(0, BTN_Y, 0.016), Color.WHITE)
	o.name = "OK"


func _label(text: String, pix: float, pos: Vector3, col: Color) -> Label3D:
	var l := Label3D.new()
	l.font = main.fonts["bold"]
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	board.add_child(l)
	return l
