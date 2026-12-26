class_name PadHolder
extends Node3D
## (build 101) Where the 64 CONTROLLER lives: a stand on the little table by
## the TV in the vents, for whoever has it (Pickles; the owner till the game
## closes). Hold GRIP near it to hold it, let go and it goes back by itself; it
## stays in your hands while you play. After a restart it's in here too.

const AT := Vector3(Vents.TV_X - 0.14, 0.42, -0.14)
## how near your hand has to be, and how long you can let go (s)
const REACH := 0.23
const LET_GO := 0.35
const LEAN := -0.50

var main
var pad: Pad64
var note: Label3D
var was := [false, false]
var free_since := -1.0
## (self-test) the grips: [left, right]
var fake: Array = []


func setup(p_main) -> void:
	main = p_main
	position = AT
	visible = false


## (made the first time it's yours: for everyone else there's nothing here)
func _build() -> void:
	var st := GiftLooks._st()
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	NewBoards.plate(st, 0.30, 0.17, 0.018, Vector3(0, 0.009, 0), 0.035, NewBoards.DARK, flat)
	NewBoards.plate(st, 0.27, 0.14, 0.012, Vector3(0, 0.022, 0), 0.028, NewBoards.WOOD, flat)
	# two arms it leans on, with a lip in front
	var b := Basis(Vector3.RIGHT, LEAN)
	for s in [-1.0, 1.0]:
		GiftLooks.add(st, GiftLooks.box(Vector3(0.018, 0.17, 0.012)), Transform3D(b, Vector3(s * 0.055, 0.105, -0.052)), NewBoards.LIGHT)
		GiftLooks.add(st, GiftLooks.box(Vector3(0.018, 0.012, 0.062)), Transform3D(b, Vector3(s * 0.055, 0.040, 0.004)), NewBoards.LIGHT)
		GiftLooks.add(st, GiftLooks.box(Vector3(0.018, 0.026, 0.010)), Transform3D(b, Vector3(s * 0.055, 0.050, 0.034)), NewBoards.RED)
	NewBoards._put(self, st, NewBoards._mat())
	pad = Pad64.new()
	add_child(pad)
	pad.transform = Transform3D(b, Vector3(0, 0.138, -0.012))
	note = Label3D.new()
	note.font = main.fonts["bold"]
	note.font_size = 48
	note.pixel_size = 0.00042
	note.outline_size = 10
	note.outline_modulate = Color(0.1, 0.06, 0.18, 0.95)
	note.modulate = Color("#ffd43b")
	note.position = Vector3(0, 0.285, -0.03)
	note.text = "HOLD GRIP TO TAKE IT" if main.mode != "desktop" else "HOLD F TO TAKE IT"
	add_child(note)
	# as solid as it looks: the stand, and the controller while it's in it
	var ph: Phys = main.level.phys
	var cols: PackedInt32Array = main.vents.holder_cols
	while cols.size() < 2:
		cols.append(ph.add_box(Vector3(0, -5000, 0), Vector3.ONE * 0.05, Basis.IDENTITY, "wood"))
	main.vents.holder_cols = cols
	ph.set_box(cols[0], Vents.HALL + AT + Vector3(0, 0.014, 0), Vector3(0.15, 0.014, 0.085), Basis.IDENTITY)
	_solid(true)


func _solid(on: bool) -> void:
	var c: int = main.vents.holder_cols[1]
	if on:
		main.level.phys.set_box(c, Vents.HALL + AT + pad.position, Vector3(0.130, 0.088, 0.022), pad.basis.orthonormalized())
	else:
		main.level.phys.park(c)
		main.player.let_go_of(c)


## (Vents) The room goes.
func gone() -> void:
	for c in main.vents.holder_cols:
		main.level.phys.park(c)
		main.player.let_go_of(c)


func held() -> bool:
	return main.vents.item == Pad64.ITEM


func _grip(hi: int) -> bool:
	if not fake.is_empty():
		return bool(fake[hi])
	if main.mode == "desktop":
		return hi == 1 and Input.is_key_pressed(KEY_F)
	var c: XRController3D = main.player.hands[hi].controller
	return c != null and c.get_float(&"grip") > 0.55


func step(now: float) -> void:
	visible = main.gifts.got(Pad64.ITEM)
	if visible and pad == null:
		_build()
	var g := [_grip(0), _grip(1)]
	if not visible:
		if held():
			put_back()
	elif not held():
		for hi in range(2):
			var near: bool = main.player.head.distance_to(pad.global_position) < 1.7 if main.mode == "desktop" and fake.is_empty() \
				else (main.vents._hand(hi) as Vector3).distance_to(pad.global_position) < REACH
			if g[hi] and not was[hi] and near:
				take(hi)
				break
	elif g[0] or g[1] or main.tv_games.me >= 0:
		free_since = -1.0
	elif free_since < 0.0:
		free_since = now
	elif now - free_since > LET_GO:
		put_back()
	was = g
	if pad != null and pad.visible == held():
		pad.visible = not held()
		note.visible = pad.visible
		_solid(pad.visible)


func take(hi: int) -> void:
	free_since = -1.0
	main.vents.set_item(Pad64.ITEM)
	main.player.haptic(main.player.hands[hi], 0.6, 0.06)
	main.sfx._play3d("tv_catch", global_position, 0.6, 1.2)


func put_back() -> void:
	free_since = -1.0
	main.vents.set_item("")
	main.sfx._play3d("tv_blip", global_position, 0.6, 0.7)
