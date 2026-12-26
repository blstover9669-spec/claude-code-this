class_name Vents
extends Node3D

## the room: far up, out of everyone's sight (only there while you're in it)
const HALL := Vector3(0, 300, 140)
const HALL_LEN := 12.0
const HALL_W := 4.4
const HALL_H := 2.8
## where you come in, facing the MOD BOARD
const ENTRY := Vector3(0, 0.9, -1.0)
const WOOD_WALL := "res://data/wood_wall.png"
const WOOD_FLOOR := "res://data/wood_floor.png"
const METAL_ROOF := "res://data/metal.png"
const COUCH := Color("#3f3470")
const COUCH_SOFT := Color("#5a4a96")
const TABLE := Color("#4a2f1c")
## the TV on the back wall (right of the MOD BOARD) and its picture
const TV_X := 3.3
const TV_Y := 1.5
const TV_SIZE := Vector2(1.6, 0.9)
const TV_PIX := Vector2i(320, 180)
## a new picture this often (seconds)
const TV_EVERY := 0.12
## the camera at the spawn: behind it and up, looking over it at the boards
const TV_CAM_FROM := Vector3(4.5, 3.2, 5.5)
const TV_CAM_AT := Vector3(-0.5, 0.8, -3.0)
## (build 89: up in the mushroom house, over the door side of the spawn)
const TV_NEW_FROM := Vector3(2.2, 1.95, 2.4)
const TV_NEW_AT := Vector3(-0.9, -0.7, -3.6)
const VENT := 0.6
## the Testing place's vent: this far left of EXIT (on the same end wall)
const TEST_Z := 1.2
const BTN_D := 0.03
## DEATH: this close (its head or body to theirs) and they're kicked
const KICK_NEAR := 0.75
## a scythe's blade or the JUMPSCARE hand: this close to their head or body
const HIT_NEAR := 0.42
const HIT_COOL := 3.0
## popping out of the ground (seconds)
const RISE := 0.8
## under the ground: your floor this far below the top, and how fast up is a jump
const UNDER_DEPTH := 1.9
const JUMP_UP := 2.0
const DIRT := Color("#5a3d24")
const MUSIC := "res://data/sfx/death_music.ogg"
const SCARE_HOLD := 0.35
const SCARE_FADE := 1.4
const ITEMS := {"scythe_s": "SCYTHE (SMALL)", "scythe_m": "SCYTHE (MEDIUM)", "scare": "JUMPSCARE", "hammer": "FLING HAMMER"}
## the FLING HAMMER: its head has to be swung at least this fast (m/s), hits
## anything this close to its middle, and the same one only again after a bit;
## nobody flies faster than FLING_MAX
## Pickles' JAR OF PICKLES, on the SPECIAL BOARD in the vents (build 82: it
## was his own PICKLES BOARD): only for the owner and Pickles (their PlayFab
## ID, kept as a hash), mod rank or not
const PICKLES := "pickles"
## spiritB's two bananas (made in Prisma3D), on the SPECIAL BOARD in the
## vents (build 82: it was their own SPIRITB BOARD): only for the owner and
## spiritB (their PlayFab ID, kept as a hash), mod rank or not
const BANANAS := {"banana": "THE BANANA", "banana_smile": "SMILING BANANA"}
const BANANA_YELLOW := Color("#ffd23f")
## (build 82) FIN's SHARK FIN (from his model): a hat, worn from the SPECIAL
## BOARD or the HATS tab; only for the owner and FIN (his in-game ID, or his
## PlayFab ID kept as a hash)
const SHARK_FIN := "sharkfin"
const FIN_BLUE := Color("#8fb3c4")
## (build 82) everyone's special things on one SPECIAL BOARD: [id, name, color]
const SPECIALS := [["pickles", "JAR OF PICKLES", Color("#7ed957")], ["banana", "THE BANANA", BANANA_YELLOW],
	["banana_smile", "SMILING BANANA", BANANA_YELLOW], ["sharkfin", "SHARK FIN", FIN_BLUE],
	# (build 84) from their Christmas presents: PICKLES', and FIN's
	["pad64", "64 CONTROLLER", Color("#c5c8ce")], ["gift_box", "GIFT BOX", Color("#4dabf7")]]
## the owner's SIGNED IN board: rows a page, and its size
const SI_ROWS := 8
const SI_SIZE := Vector2(2.5, 1.55)
## (V2.7.0) the owner's SERVERS board: every room, public and private;
## WATCH goes in without being seen (beside the SIGNED IN board)
const SV_SIZE := Vector2(1.9, 1.3)
const SV_X := 3.45
const SV_ROWS := 6
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const SWING_MIN := 2.5
const HAMMER_R := 0.2
const FLING_COOL := 0.8
const FLING_MAX := 18.0
const METAL := Color("#8d939b")
const MOD_PURPLE := Color("#c59bff")
const DARK_METAL := Color("#565b63")
const INK := Color("#2a1640")
## the climbing cube by the spawn, and which way its free side faces
const CUBE := Vector3(6.2, 1.15, 12.2)

var main
var player: VRPlayer
var net: Net
var roles: Roles
var sfx: Sfx
var font: Font
var btn_shader: Shader
var vent_tex: Texture2D
## you're in the vents / you're DEATH / what's in your right hand
var inside := false
var death := false
var item := ""
var hall: Node3D
## the room's walls, couches and things (made once; moved far away while
## nobody's in there)
var hall_cols := PackedInt32Array()
## the TV: its picture (a camera at the spawn), and when it's next updated
var tv_view: SubViewport
var tv_cam: Camera3D
var tv_screen: MeshInstance3D
var tv_next := 0.0
## (build 84) what it says over the TV, and is it the camera at the spawn
## (or a game: TVGames)?
var tv_label: Label3D
var tv_live := true
## the SPECIAL BOARD
var special_board: Node3D
## no snow falling indoors (or underground): it's put back as it was outside
var snow_hidden := false
var snow_was := true
## popping out of the ground: rising from under it to standing on it
var rising := false
var rise_t := 0.0
var rise_from := Vector3.ZERO
var rise_to := Vector3.ZERO
var pop_spot := Vector3.ZERO
## the DEATH music box (looping)
var music: AudioStream
## under the ground: its floor (one wall, moved along under you), the dirt you
## see, the last spot that had ground above it
var under := false
var under_col := -1
var under_floor_y := 0.0
var under_root: Node3D
var under_floor: MeshInstance3D
var tint: MeshInstance3D
var last_good := Vector3.ZERO
## the MODMENU from the MOD BOARD: equipped (X opens the Modmenu) or not
var modmenu_on := false
## the OWNER rank's KICKABLE switch (on the MOD BOARD): on, mods can kick and
## fling you too (DEATH, the scythes, the FLING HAMMER); off, you're safe
var kickable := false
## the FLING HAMMER's head last frame; flings (bots here, and for the
## self-test what was sent: [what, which, how fast])
var hammer_prev := Vector3.ZERO
var hammer_has_prev := false
var flings := 0
var sent_flings: Array = []
## the owner's SIGNED IN board (on the wall behind where you come in): its
## rows, the list's version it shows, its page, and (for the self-test) the
## IDs shown
var si_board: Node3D
## (V2.7.0) the owner's SERVERS board, its rows, its page and what it shows
var sv_board: Node3D
var sv_rows: Node3D
var sv_page := 0
var sv_sig := ""
var sv_at := 0.0
var si_rows: Node3D
var si_ver := -1
var si_page := 0
var si_shown: Array = []
## Pickles' PlayFab ID, hashed (a var: the self-test swaps it)
var pickles_pf := "a5a979faea3a9d27469c2489fabdf4fcf1ab7e2ace208d585324363407b97a1c"
## spiritB's PlayFab ID and in-game ID, hashed (vars: the self-test swaps them)
var spirit_pf := "78f59adeaa6923b9c0d47ffff94383d60a2cb46e9e8628a49c760b6866cee96a"
var spirit_id := "7e9af11dd885543d8b6787264d4d8ca6cfc78eccffcd138297a8ebcf74fd39af"
## (build 82) FIN's PlayFab ID, hashed (his in-game ID: Roles.is_fin_id)
var fin_pf := "be9b69c217f923ff1dfd426741e638734067b825c3cd3a4a06cb5cf4693862fd"
## GHOSTFUZZ: on from the Modmenu (ghost_on), or (V2.8.0) the Developer
## menu, then A hides you (ghost)
var ghost_on := false
var ghost := false
## your hand meshes (mitt, thumb) and the blue balls you see instead while a ghost
var hand_meshes: Array = []
var balls: Array = []
## the A button: pressed alone (not with X or Y, those are menus) toggles
var a_was := false
var a_combo := false
var g_was := false
## for the self-test: {"a": A held, "x": X held, "y": Y held}
var fake_buttons := {}
var door: Node3D
var door_normal := Vector3.LEFT
var buttons := {}
var cool_all := 0.0
var my_death: Node3D
var held: Node3D
## DEATH's claws on your own hands
var my_claws: Array = []
var hit_cool := {}
var scare_quad: MeshInstance3D
var scare_mat: StandardMaterial3D
var scare_back_mat: StandardMaterial3D
var scare_back: MeshInstance3D
var scare_t := -1.0
var boom: AudioStreamPlayer
var kicked := false
var clock := 0.0
var presses := 0
## for the self-test: hits sent [slot, kind, stamped hit], hands to poke with
var sent_hits: Array = []
var fake_hands: Array = []


func setup(p_main) -> void:
	main = p_main
	player = main.player
	net = main.net
	roles = main.roles
	sfx = main.sfx
	font = main.fonts["bold"]
	btn_shader = Shader.new()
	btn_shader.code = GameUI.BTN_SHADER
	vent_tex = MissingTexture.of("res://data/vent.jpg")
	music = Sfx.looped(MissingSound.of(MUSIC))
	_build_door()
	_build_scare()
	# your hands as they are (before anything goes in them), and the blue balls
	for h in player.hands:
		for c in h.node.get_children():
			if c is MeshInstance3D:
				hand_meshes.append(c)
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.11
		b.mesh = sm
		b.material_override = Level.unshaded(Color("#2f8bff"))
		b.visible = false
		h.node.add_child(b)
		balls.append(b)


# ==================================================================== build

func _vent_quad(size: Vector2) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var m := Level.unshaded(Color.WHITE)
	m.albedo_texture = vent_tex
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	return mi


func _label(parent: Node3D, text: String, pix: float, pos: Vector3, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.pixel_size = pix
	l.text = text
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0.08, 0.05, 0.12, 0.9)
	l.position = pos
	parent.add_child(l)
	return l


## (build 89) The new map: the VENTS button's on another wall.
func map_changed() -> void:
	if door:
		door.queue_free()
	_build_door()


## The VENTS button: on the free side of the climbing cube, facing the spawn.
func _build_door() -> void:
	var ph: Phys = main.level.phys
	var lst := ph.gather(CUBE.x, CUBE.y, CUBE.z, 4.0)
	var p := CUBE + Vector3(-3.0, 0, 0)
	var hit := false
	for i in range(600):
		var d := ph.sdf(p.x, p.y, p.z, lst)
		if d < 0.003:
			hit = true
			break
		p.x += maxf(d * 0.9, 0.003)
	var at := p
	if hit:
		var e := 0.01
		var n := Vector3(ph.sdf(p.x + e, p.y, p.z, lst) - ph.sdf(p.x - e, p.y, p.z, lst), 0.0,
			ph.sdf(p.x, p.y, p.z + e, lst) - ph.sdf(p.x, p.y, p.z - e, lst))
		door_normal = n.normalized() if n.length() > 1e-6 else Vector3.LEFT
	else:
		# (no cube here: stand it by the spawn instead)
		at = main.level.spawn + Vector3(-2.5, -0.35, -1.0)
		door_normal = (main.level.spawn - at) * Vector3(1, 0, 1)
		door_normal = door_normal.normalized()
	if main.level.map == "new":
		# (build 89: on the wall of the house you spawn in)
		var w: Transform3D = main.level.place("vents")
		at = w * Vector3(0, 1.55, 0)
		door_normal = w.basis.z
	door = Node3D.new()
	door.top_level = true
	add_child(door)
	door.global_transform = Transform3D(Basis.looking_at(-door_normal, Vector3.UP), at + door_normal * 0.015 + Vector3(0, -0.1, 0))
	door.add_child(_vent_quad(Vector2(VENT, VENT)))
	_label(door, "VENTS", 0.0024, Vector3(0, VENT * 0.5 + 0.12, 0.005), Color("#ffb347"))
	door.visible = false


## A wood (or metal) look that tiles across any size of wall.
static func _tex_mat(path: String, per_m: float) -> StandardMaterial3D:
	var m := Level.lambert(Color.WHITE)
	m.albedo_texture = MissingTexture.of(path)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * per_m
	return m


## A couch facing `face` (along x or z), `w` wide: base, seat cushion, back
## and arms, all solid. [center, size, look, what it sounds like] each.
static func _couch(at: Vector3, face: Vector3, w: float, frame: Material, soft: Material) -> Array:
	var rot := Basis(Vector3.UP, atan2(-face.x, -face.z))
	var d := 0.9
	var out := []
	var add := func(c: Vector3, sz: Vector3, mat: Material) -> void:
		out.append([at + rot * c, (rot * sz).abs(), mat, "cap"])
	add.call(Vector3(0, 0.2, 0), Vector3(w, 0.4, d), frame)
	add.call(Vector3(0, 0.45, -0.1), Vector3(w - 0.42, 0.1, d - 0.26), soft)
	add.call(Vector3(0, 0.47, d * 0.5 - 0.12), Vector3(w, 0.94, 0.24), frame)
	add.call(Vector3(0, 0.62, d * 0.5 - 0.27), Vector3(w - 0.42, 0.3, 0.1), soft)
	for sx in [-1.0, 1.0]:
		add.call(Vector3(sx * (w * 0.5 - 0.1), 0.32, 0), Vector3(0.2, 0.64, d), frame)
	return out


## The mod vents (built when you go in, and only for those allowed in):
## wooden walls and floor, a metal roof with vents and lights, the MOD BOARD in
## the middle of the back wall, the TV right of it with two couches in front,
## EXIT at one end and the UNDERGROUND vent at the other.
var new_look := false


## (build 101) the 64 CONTROLLER's stand, on the table by the TV
var holder: PadHolder
var holder_cols := PackedInt32Array()


func _load_hall() -> void:
	if hall != null:
		return
	# anyone else who somehow gets here: nothing (no room, no walls, no buttons)
	if not may_enter():
		return
	var mod := mod_ok()
	hall = Node3D.new()
	hall.top_level = true
	add_child(hall)
	hall.global_position = HALL
	var wall := _tex_mat(WOOD_WALL, 0.8)
	var floor_m := _tex_mat(WOOD_FLOOR, 0.8)
	var roof := _tex_mat(METAL_ROOF, 0.6)
	var frame := Level.lambert(COUCH)
	var soft := Level.lambert(COUCH_SOFT)
	var wood := Level.lambert(TABLE)
	var black := Level.lambert(Color("#141418"))
	var hl := HALL_LEN * 0.5
	var hw := HALL_W * 0.5
	var parts := [
		[Vector3(0, -0.1, 0), Vector3(HALL_LEN + 0.4, 0.2, HALL_W + 0.4), floor_m, "wood"],
		[Vector3(0, HALL_H + 0.1, 0), Vector3(HALL_LEN + 0.4, 0.2, HALL_W + 0.4), roof, "stone"],
		[Vector3(0, HALL_H * 0.5, -hw - 0.1), Vector3(HALL_LEN + 0.4, HALL_H, 0.2), wall, "wood"],
		[Vector3(0, HALL_H * 0.5, hw + 0.1), Vector3(HALL_LEN + 0.4, HALL_H, 0.2), wall, "wood"],
		[Vector3(-hl - 0.1, HALL_H * 0.5, 0), Vector3(0.2, HALL_H, HALL_W + 0.4), wall, "wood"],
		[Vector3(hl + 0.1, HALL_H * 0.5, 0), Vector3(0.2, HALL_H, HALL_W + 0.4), wall, "wood"],
		# the TV's stand, and a little table in front of the couches
		[Vector3(TV_X, 0.25, -hw + 0.22), Vector3(1.9, 0.5, 0.44), wood, "wood"],
		[Vector3(TV_X, 0.21, -0.2), Vector3(1.0, 0.42, 0.55), wood, "wood"],
		# the TV itself
		[Vector3(TV_X, TV_Y, -hw + 0.045), Vector3(TV_SIZE.x + 0.12, TV_SIZE.y + 0.12, 0.09), black, "stone"],
	]
	# a couch facing the TV, and one along its side (an L)
	parts += _couch(Vector3(TV_X, 0, 1.25), Vector3(0, 0, -1), 2.2, frame, soft)
	parts += _couch(Vector3(TV_X - 1.75, 0, 0.0), Vector3(1, 0, 0), 1.8, frame, soft)
	var ph: Phys = main.level.phys
	# (build 89) on the new map the same room looks like a cellar (NewLounge)
	new_look = main.level.map == "new"
	if new_look:
		# (build 90: its beams, lamps and mushrooms are solid too)
		parts += NewLounge.solids()
	for i in range(parts.size()):
		var pt: Array = parts[i]
		if (not new_look or pt[2] == black) and pt[2] != null:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = pt[1]
			mi.mesh = bm
			mi.material_override = pt[2]
			mi.position = pt[0]
			hall.add_child(mi)
		# the walls and things: made the first time, put back every time after
		var turn: Basis = pt[4] if pt.size() > 4 else Basis.IDENTITY
		var round: float = pt[5] if pt.size() > 5 else 0.02
		if i >= hall_cols.size():
			hall_cols.append(ph.add_box(HALL + (pt[0] as Vector3), (pt[1] as Vector3) * 0.5, turn, pt[3], round))
		else:
			ph.set_box(hall_cols[i], HALL + (pt[0] as Vector3), (pt[1] as Vector3) * 0.5, turn, round)
	# a rug under the couches
	if new_look:
		NewLounge.build(hall)
	else:
		var rug := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(3.9, 0.012, 2.9)
		rug.mesh = rm
		rug.material_override = Level.lambert(Color("#7a3443"))
		rug.position = Vector3(TV_X - 0.35, 0.006, 0.15)
		hall.add_child(rug)
	# vents in the walls and the roof, lights in the roof, orange strips along the top
	var glow := Level.unshaded(DeathLook.EMBER)
	var lamp := Level.unshaded(Color("#fff1d6"))
	for x in [-4.6, -2.4]:
		for side in [-1.0, 1.0]:
			var v := _vent_quad(Vector2(0.55, 0.55))
			v.position = Vector3(x, 1.55, side * (hw - 0.005))
			v.basis = Basis.looking_at(Vector3(0, 0, side), Vector3.UP)
			hall.add_child(v)
	for x in ([] if new_look else [-4.5, -1.5, 1.5, 4.5]):
		var c := _vent_quad(Vector2(0.6, 0.6))
		c.position = Vector3(x, HALL_H - 0.005, 0.9)
		c.basis = Basis(Vector3.RIGHT, PI * 0.5)
		hall.add_child(c)
		var l := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.9, 0.03, 0.3)
		l.mesh = lm
		l.material_override = lamp
		l.position = Vector3(x, HALL_H - 0.015, -0.9)
		hall.add_child(l)
	for side in ([] if new_look else [-1.0, 1.0]):
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(HALL_LEN - 0.2, 0.04, 0.04)
		strip.mesh = sm
		strip.material_override = glow
		strip.position = Vector3(0, HALL_H - 0.06, side * (hw - 0.05))
		hall.add_child(strip)
	# (build 82) the SPECIAL BOARD: everyone's special things on one board (it
	# was the PICKLES BOARD and the SPIRITB BOARD), each only for whoever it's
	# for: Pickles' jar, spiritB's bananas, FIN's SHARK FIN; the owner (their
	# own headsets) gets them all. Left of the MOD BOARD (between the two wall
	# vents), or in its place without a mod rank.
	_build_special(hw)
	_build_tv(hw)
	if main.gifts:
		main.gifts.load_into(hall)
		holder = PadHolder.new()
		hall.add_child(holder)
		holder.setup(main)
	# (everything else in here is the mods')
	if not mod:
		_add_exit(hl)
		_paint_buttons()
		return
	# the MOD BOARD: ENTITIES on the left, COSMETICS on the right
	var board := _board(Vector3(0, 1.4, -hw + 0.02), "MOD BOARD", Vector2(1.56, 0.98))
	_label(board, "ENTITIES", 0.0011, Vector3(-0.39, 0.25, 0.02), Color("#ff8a1f"))
	_label(board, "COSMETICS", 0.0011, Vector3(0.39, 0.25, 0.02), Color("#f1e8ff"))
	var div := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.012, 0.66, 0.01)
	div.mesh = dm
	div.material_override = glow
	div.position = Vector3(0, -0.1, 0.02)
	board.add_child(div)
	_btn(board, "death", "Entity 1 - DEATH", Vector2(-0.39, 0.1), Vector2(0.66, 0.14), Color("#ff8a1f"))
	# MODS (under ENTITIES): the MODMENU, to equip and take off
	_label(board, "MODS", 0.0011, Vector3(-0.39, -0.06, 0.02), MOD_PURPLE)
	_btn(board, "modmenu", "MODMENU", Vector2(-0.39, -0.2), Vector2(0.66, 0.12), MOD_PURPLE)
	# (only the OWNER rank sees it) KICKABLE: let mods kick and fling you too
	_btn(board, "kickable", "KICKABLE: OFF", Vector2(-0.39, -0.36), Vector2(0.66, 0.12), Color("#ff6b6b"))
	var y := 0.1
	for id in ITEMS:
		_btn(board, id, ITEMS[id], Vector2(0.39, y), Vector2(0.66, 0.12), Color("#f1e8ff"))
		y -= 0.16
	# the other end: under the grass and snow
	var down := Node3D.new()
	hall.add_child(down)
	down.position = Vector3(-hl + 0.005, 0.9, 0)
	down.basis = Basis.looking_at(Vector3(-1, 0, 0), Vector3.UP)
	down.add_child(_vent_quad(Vector2(VENT, VENT)))
	_label(down, "UNDERGROUND", 0.0016, Vector3(0, VENT * 0.5 + 0.11, 0.005), Color("#ffb347"))
	buttons["under"] = {"frame": down, "x": 0.0, "y": 0.0, "w": VENT, "h": VENT, "mesh": null, "mat": null,
		"label": null, "inside": [false, false], "cool": 0.0, "depth": 0.06}
	# (only the owner, and V2.9.0 the DEVELOPERs and CO-DEVELOPERs) every
	# player who's signed in, on the wall behind you, and every room (the
	# SERVERS board) beside it
	if roles.owner_things():
		_build_signed_in(hw)
		_build_servers(hw)
	_add_exit(hl)
	_paint_buttons()


func _build_special(hw: float) -> void:
	var mine := special_ids()
	if mine.is_empty():
		return
	var n := mine.size()
	special_board = _board(Vector3(-3.5 if mod_ok() else 0.0, 1.4, -hw + 0.02), "SPECIAL BOARD", Vector2(1.0, 0.3 + n * 0.2))
	var by := (n - 1) * 0.1 - 0.05
	for s in SPECIALS:
		if mine.has(s[0]):
			_btn(special_board, s[0], s[1], Vector2(0, by), Vector2(0.78, 0.15), s[2])
			by -= 0.2


## (build 84) A present was opened: what was in it goes on the board.
func rebuild_special() -> void:
	if hall == null:
		return
	for s in SPECIALS:
		buttons.erase(s[0])
	if special_board != null and is_instance_valid(special_board):
		special_board.queue_free()
		special_board = null
	_build_special(HALL_W * 0.5)
	_paint_buttons()


## EXIT: a vent at the end of the room. Left of it (as you face it), another
## vent: the Testing place (TEST).
func _add_exit(hl: float) -> void:
	var exit := Node3D.new()
	hall.add_child(exit)
	exit.position = Vector3(hl - 0.005, 0.9, 0)
	exit.basis = Basis.looking_at(Vector3(1, 0, 0), Vector3.UP)
	exit.add_child(_vent_quad(Vector2(VENT, VENT)))
	_label(exit, "EXIT", 0.0022, Vector3(0, VENT * 0.5 + 0.11, 0.005), Color("#ffb347"))
	buttons["exit"] = {"frame": exit, "x": 0.0, "y": 0.0, "w": VENT, "h": VENT, "mesh": null, "mat": null,
		"label": null, "inside": [false, false], "cool": 0.0, "depth": 0.06}
	var test := Node3D.new()
	hall.add_child(test)
	test.position = Vector3(hl - 0.005, 0.9, -TEST_Z)
	test.basis = exit.basis
	test.add_child(_vent_quad(Vector2(VENT, VENT)))
	_label(test, "Testing place", 0.0016, Vector3(0, VENT * 0.5 + 0.11, 0.005), Color("#9fd8ff"))
	buttons["test"] = {"frame": test, "x": 0.0, "y": 0.0, "w": VENT, "h": VENT, "mesh": null, "mat": null,
		"label": null, "inside": [false, false], "cool": 0.0, "depth": 0.06}


## The TV: a camera at the spawn draws into it (a few times a second, small,
## and only while the room is there).
func _build_tv(hw: float) -> void:
	tv_view = SubViewport.new()
	tv_view.size = TV_PIX
	tv_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	tv_view.audio_listener_enable_3d = false
	hall.add_child(tv_view)
	tv_cam = Camera3D.new()
	tv_cam.fov = 62.0
	tv_cam.far = 120.0
	# what you'd see standing there (no menus or HUD, no one's own body)
	tv_cam.cull_mask = Mirror.ALL_LAYERS & ~Mirror.EYES_ONLY & ~Mirror.BODY_LAYER
	tv_view.add_child(tv_cam)
	var sp: Vector3 = main.level.spawn
	if main.level.map == "new":
		tv_cam.look_at_from_position(sp + TV_NEW_FROM, sp + TV_NEW_AT, Vector3.UP)
	else:
		tv_cam.look_at_from_position(sp + TV_CAM_FROM, sp + TV_CAM_AT, Vector3.UP)
	tv_cam.current = true
	tv_screen = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = TV_SIZE
	tv_screen.mesh = q
	var m := Level.unshaded(Color.WHITE)
	m.albedo_texture = tv_view.get_texture()
	tv_screen.material_override = m
	tv_screen.position = Vector3(TV_X, TV_Y, -hw + 0.092)
	hall.add_child(tv_screen)
	tv_label = _label(hall, "LIVE: SPAWN", 0.0013, Vector3(TV_X, TV_Y + TV_SIZE.y * 0.5 + 0.14, -hw + 0.03), Color("#ff5a5a"))
	tv_next = 0.0
	tv_live = true


## (build 84) The TV shows the spawn, or a game's picture.
func show_live(live: bool, pic: Texture2D = null) -> void:
	tv_live = live
	if tv_screen != null and is_instance_valid(tv_screen):
		(tv_screen.material_override as StandardMaterial3D).albedo_texture = tv_view.get_texture() if live else pic
	tv_next = 0.0


func _tv_words() -> void:
	if tv_label == null or not is_instance_valid(tv_label):
		return
	var t := "LIVE: SPAWN"
	var c := Color("#ff5a5a")
	if not tv_live:
		t = "NOW PLAYING"
		c = Color("#c59bff")
	elif main.tv_games != null and main.tv_games.near_tv():
		t = "PRESS SPACE TO PLAY" if main.mode == "desktop" else "PRESS A TO PLAY"
		c = Color("#8ce99a")
	if tv_label.text != t:
		tv_label.text = t
		tv_label.modulate = c


## A new picture on the TV every so often.
func _tv_step(now: float) -> void:
	if tv_view == null or not is_instance_valid(tv_view):
		return
	_tv_words()
	if now >= tv_next and tv_live:
		tv_next = now + TV_EVERY
		tv_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Gone again when you leave: the room and its buttons and TV, and its walls
## moved far away.
func _unload_hall() -> void:
	# (the controller goes back to its holder)
	if item == Pad64.ITEM:
		set_item("")
	if holder != null:
		holder.gone()
	holder = null
	if hall == null:
		return
	# (build 84) you stop playing on the TV, and the presents go with the room
	if main.tv_games:
		main.tv_games.hall_gone()
	if main.gifts:
		main.gifts.unload()
	special_board = null
	tv_label = null
	hall.queue_free()
	hall = null
	si_board = null
	si_rows = null
	sv_board = null
	sv_rows = null
	net.see_private(false)
	tv_view = null
	tv_cam = null
	tv_screen = null
	buttons.clear()
	var ph: Phys = main.level.phys
	for i in hall_cols:
		ph.set_box(i, Vector3(0, -5000, 0), Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)


## The board shows what you've got on (DEATH, a scythe, the JUMPSCARE, the
## FLING HAMMER, the MODMENU, KICKABLE).
func _paint_buttons() -> void:
	for id in BANANAS:
		if buttons.has(id):
			(buttons[id]["label"] as Label3D).text = BANANAS[id] + (" (ON)" if item == id else "")
			(buttons[id]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if item == id else BANANA_YELLOW)
	if buttons.has("pickles"):
		(buttons["pickles"]["label"] as Label3D).text = "JAR OF PICKLES" + (" (ON)" if item == PICKLES else "")
		(buttons["pickles"]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#ffd166") if item == PICKLES else Color("#7ed957"))
	if buttons.has(SHARK_FIN):
		var on: bool = player.hat == SHARK_FIN
		(buttons[SHARK_FIN]["label"] as Label3D).text = "SHARK FIN" + (" (ON)" if on else "")
		(buttons[SHARK_FIN]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if on else FIN_BLUE)
	if buttons.has(GiftLooks.GIFT_BOX):
		var worn: bool = player.hat == GiftLooks.GIFT_BOX
		(buttons[GiftLooks.GIFT_BOX]["label"] as Label3D).text = "GIFT BOX" + (" (ON)" if worn else "")
		(buttons[GiftLooks.GIFT_BOX]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if worn else Color("#4dabf7"))
	if buttons.has("kickable"):
		var kb: Dictionary = buttons["kickable"]
		(kb["mesh"] as Node3D).visible = owner_rank()
		(kb["label"] as Label3D).text = "KICKABLE: ON" if kickable else "KICKABLE: OFF"
		(kb["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if kickable else Color("#ff6b6b"))
	if buttons.has("modmenu"):
		(buttons["modmenu"]["label"] as Label3D).text = "MODMENU (ON)" if modmenu_on else "MODMENU"
		(buttons["modmenu"]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if modmenu_on else MOD_PURPLE)
	if buttons.has("death"):
		(buttons["death"]["label"] as Label3D).text = "DEATH: ON (poke to stop)" if death else "Entity 1 - DEATH"
		(buttons["death"]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if death else Color("#ff8a1f"))
	for k in ITEMS:
		if buttons.has(k):
			(buttons[k]["mat"] as ShaderMaterial).set_shader_parameter("color", Color("#7bed9f") if k == item else Color("#f1e8ff"))
			(buttons[k]["label"] as Label3D).text = ITEMS[k] + (" (ON)" if k == item else "")


func _board(pos: Vector3, title: String, size: Vector2) -> Node3D:
	var b := Node3D.new()
	hall.add_child(b)
	b.position = pos
	if new_look:
		NewLounge.frame(b, size)
		b.position.z -= signf(pos.z) * 0.03
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.03)
	back.mesh = bm
	back.material_override = Level.unshaded(Color("#1c1034"))
	back.position = Vector3(0, 0, 0.0)
	b.add_child(back)
	var rim := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(size.x + 0.05, size.y + 0.05, 0.02)
	rim.mesh = rm
	rim.material_override = Level.unshaded(DeathLook.EMBER)
	rim.position = Vector3(0, 0, -0.01)
	b.add_child(rim)
	_label(b, title, 0.0019, Vector3(0, size.y * 0.5 - 0.09, 0.02), Color("#ffb347"))
	return b


func _btn(board: Node3D, id: String, text: String, at: Vector2, size: Vector2, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(size.x, size.y, BTN_D)
	mesh.mesh = bx
	var mat := ShaderMaterial.new()
	mat.shader = btn_shader
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("color", color)
	mesh.material_override = mat
	mesh.position = Vector3(at.x, at.y, 0.015 + BTN_D * 0.5)
	board.add_child(mesh)
	var l := Label3D.new()
	l.font = font
	l.font_size = 64
	l.modulate = INK
	l.outline_size = 0
	l.text = text
	l.position = Vector3(0, 0, BTN_D * 0.5 + 0.002)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	l.pixel_size = minf(size.y * 0.42 / 64.0, size.x * 0.86 / maxf(tw, 1.0))
	mesh.add_child(l)
	buttons[id] = {"frame": board, "x": at.x, "y": at.y, "w": size.x, "h": size.y, "mesh": mesh, "mat": mat,
		"label": l, "base": color, "inside": [false, false], "cool": 0.0, "depth": 0.015 + BTN_D}


## The JUMPSCARE as you see it: everything white, "Boo bro you got
## jumpscared" in the middle, then fading away; and the vine boom.
func _build_scare() -> void:
	scare_back_mat = Level.unshaded(Color(1, 1, 1, 0))
	scare_back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	scare_back_mat.no_depth_test = true
	scare_back_mat.render_priority = 119
	scare_back = MeshInstance3D.new()
	var bq := QuadMesh.new()
	bq.size = Vector2(3.0, 3.0)
	scare_back.mesh = bq
	scare_back.material_override = scare_back_mat
	scare_back.position = Vector3(0, 0, -0.34)
	scare_back.visible = false
	main.camera.add_child(scare_back)
	scare_mat = Level.unshaded(Color(1, 1, 1, 0))
	scare_mat.albedo_texture = MissingTexture.of(DeathLook.SCARE_PIC)
	scare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	scare_mat.no_depth_test = true
	scare_mat.render_priority = 120
	scare_quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.33, 0.44)
	scare_quad.mesh = q
	scare_quad.material_override = scare_mat
	scare_quad.position = Vector3(0, 0, -0.32)
	scare_quad.visible = false
	main.camera.add_child(scare_quad)
	boom = AudioStreamPlayer.new()
	boom.bus = "Sfx"
	boom.stream = MissingSound.of("res://data/sfx/vine_boom.ogg")
	boom.volume_db = -1.0
	add_child(boom)


# ============================================================ in and out

func _move_to(head_at: Vector3, face: Vector3) -> void:
	var f := player.head_basis_local * Vector3(0, 0, -1)
	var want := atan2(-face.x, -face.z)
	player.room_mode = false
	player.pinned = false
	player.vel = Vector3.ZERO
	if main.mode == "desktop":
		player.desk_body = head_at - Vector3(0, VRPlayer.DESK_EYE, 0)
		main.desk["yaw"] = want
		main.desk["pitch"] = -0.1
	player.yaw = want - atan2(-f.x, -f.z)
	player.rig_basis = Basis(Vector3.UP, player.yaw)
	player.rig_pos = head_at - player.rig_basis * player.head_local
	player.reset_hands()
	player.hist_n = 0


## Into the mod vents, facing the MOD BOARD.
func enter() -> void:
	if inside or not may_enter():
		return
	inside = true
	_load_hall()
	main.blink()
	sfx._play2d("whoosh", 0.6, 0.8)
	_move_to(HALL + ENTRY, Vector3(0, 0, -1))
	main.ui.toast("THE VENTS", DeathLook.EMBER)


## Out through EXIT: the hallway goes away, and you're back in front of the
## VENTS button.
func leave() -> void:
	if not inside:
		return
	inside = false
	_unload_hall()
	main.blink()
	sfx._play2d("whoosh", 0.6, 1.1)
	var out := door.global_position + door_normal * 0.75 + Vector3(0, 0.3, 0)
	_move_to(out, door_normal)


## The vent left of EXIT: the Testing place (TEST), and the room here goes away.
func go_test() -> void:
	if not inside or main.test_place == null:
		return
	inside = false
	_unload_hall()
	main.test_place.enter()


## In the Testing place (or, build 95, in ShroomCraft, through its button there)?
func in_test() -> bool:
	return main != null and ((main.test_place != null and main.test_place.inside) or (main.shroomcraft != null and main.shroomcraft.inside))


## Is the rest of the room kept from seeing you (the hallway, underground, or
## the Testing place)?
func hidden() -> bool:
	return inside or under or in_test()


## The top of the ground here, from above it (hint: about how high it is).
func _ground_at(x: float, z: float, hint: float) -> float:
	var ph: Phys = main.level.phys
	var lst := ph.gather(x, hint, z, 3.0)
	var i := lst.find(under_col)
	if i >= 0:
		lst.remove_at(i)
	var y := hint + 2.0
	while y > hint - 3.0 and ph.sdf(x, y, z, lst) > 0.02:
		y -= 0.02
	return y


## The top of the ground above you (you're under it), or NAN if there's none.
func _surface_above(x: float, z: float, from_y: float) -> float:
	var ph: Phys = main.level.phys
	var lst := ph.gather(x, from_y + 2.0, z, 3.0)
	var i := lst.find(under_col)
	if i >= 0:
		lst.remove_at(i)
	if ph.sdf(x, from_y, z, lst) >= 0.0:
		return NAN
	var y := from_y
	while y < from_y + 4.0:
		y += 0.03
		if ph.sdf(x, y, z, lst) > 0.0:
			return y
	return NAN


## The vent at the far end: under the grass and snow, below the VENTS
## button. The place down there loads: a dirt floor under you (it follows you
## around) and dirt-brown all around.
func go_under() -> void:
	if not inside:
		return
	inside = false
	_unload_hall()
	main.blink()
	sfx._play2d("whoosh", 0.6, 0.7)
	var at := door.global_position + door_normal * 1.2
	var top := _ground_at(at.x, at.z, door.global_position.y)
	last_good = Vector3(at.x, top, at.z)
	under_floor_y = top - UNDER_DEPTH
	var ph: Phys = main.level.phys
	var c := Vector3(at.x, under_floor_y - 0.1, at.z)
	if under_col < 0:
		under_col = ph.add_box(c, Vector3(4.0, 0.1, 4.0), Basis.IDENTITY, "stone")
	else:
		ph.set_box(under_col, c, Vector3(4.0, 0.1, 4.0), Basis.IDENTITY)
	under = true
	player.phys_only = PackedInt32Array([under_col])
	# what you see down there
	under_root = Node3D.new()
	under_root.top_level = true
	add_child(under_root)
	under_floor = MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(8.0, 0.2, 8.0)
	under_floor.mesh = fm
	under_floor.material_override = Level.lambert(DIRT)
	under_root.add_child(under_floor)
	under_floor.global_position = c
	tint = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3
	sm.height = 0.6
	tint.mesh = sm
	var tm := Level.unshaded(Color(DIRT, 0.35))
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.no_depth_test = true
	tm.render_priority = 110
	tint.material_override = tm
	main.camera.add_child(tint)
	_move_to(Vector3(at.x, under_floor_y + 0.95, at.z), door_normal)
	main.ui.toast("UNDERGROUND: jump to pop up", DIRT.lightened(0.4))


## Down there: the floor keeps under you at the same depth below the top;
## a jump takes you up.
func _under_step() -> void:
	var h := player.head
	var top := _surface_above(h.x, h.z, h.y)
	if not is_nan(top):
		last_good = Vector3(h.x, top, h.z)
		under_floor_y = top - UNDER_DEPTH
		var c := Vector3(h.x, under_floor_y - 0.1, h.z)
		main.level.phys.set_box(under_col, c, Vector3(4.0, 0.1, 4.0), Basis.IDENTITY)
		under_floor.global_position = c
	if player.vel.y > JUMP_UP or h.y < under_floor_y - 3.0:
		pop_up()


## Up on top of the grass or snow, right where you are (or where there was
## still ground above you), and the place under the ground unloads.
func pop_up() -> void:
	if not under:
		return
	var h := player.head
	var top := _surface_above(h.x, h.z, h.y)
	pop_spot = Vector3(h.x, top, h.z) if not is_nan(top) else last_good
	under = false
	player.phys_only = PackedInt32Array()
	main.level.phys.set_box(under_col, Vector3(0, -5000, 0), Vector3(0.01, 0.01, 0.01), Basis.IDENTITY)
	if under_root:
		under_root.queue_free()
		under_root = null
		under_floor = null
	if tint:
		tint.queue_free()
		tint = null
	var face := player.head_basis * Vector3(0, 0, -1)
	face.y = 0.0
	face = face.normalized() if face.length() > 0.01 else Vector3.FORWARD
	rise_from = Vector3(pop_spot.x, minf(h.y, pop_spot.y - 0.3), pop_spot.z)
	rise_to = pop_spot + Vector3(0, 0.95, 0)
	_move_to(rise_from, face)
	player.room_mode = true
	player.pinned = true
	player.pin_at = rise_from
	rising = true
	rise_t = 0.0
	_burst()


## The MODMENU equipped (X opens the Modmenu) or taken off (it closes, and
## everything in it turns off: GHOSTFUZZ too).
func set_modmenu(on: bool) -> void:
	if on == modmenu_on:
		return
	modmenu_on = on
	if not on:
		set_ghost_on(false)
		if main.modmenu:
			main.modmenu._all_off()
	_paint_buttons()
	var key := "press X" if main.mode == "desktop" else "tap X"
	main.ui.toast(("MODMENU on: %s to open it" % key) if on else "MODMENU off", MOD_PURPLE, true)


## GHOSTFUZZ from the Modmenu: then A makes you a ghost (and back).
func set_ghost_on(on: bool) -> void:
	if on == ghost_on:
		return
	ghost_on = on
	if not on:
		set_ghost(false)
	_paint_buttons()
	main.ui.toast("GHOSTFUZZ: press A to hide" if on else "GHOSTFUZZ off", Color("#c59bff"), true)


## A ghost or not: nobody can see you (everyone else's game hides you); you
## see blue balls instead of your hands, and no arms.
func set_ghost(on: bool) -> void:
	if on == ghost:
		return
	ghost = on
	for c in hand_meshes + my_claws:
		(c as Node3D).visible = not on
	for b in balls:
		(b as Node3D).visible = on
	player.body_root.visible = not on
	player.set_monk_hidden(on)
	main.ui.toast("Hidden: nobody can see you" if on else "Visible again", Color("#c59bff"), true)


func _button(key: String, h: int, action: StringName) -> bool:
	if not fake_buttons.is_empty():
		return bool(fake_buttons.get(key, false))
	var c: XRController3D = player.hands[h].controller
	return c != null and c.is_button_pressed(action)


## A alone (not with X or Y: those open menus) toggles the ghost; G on a computer.
func _ghost_keys() -> void:
	var a := _button("a", 1, &"ax_button")
	if a:
		if _button("x", 0, &"ax_button") or _button("y", 0, &"by_button"):
			a_combo = true
	elif a_was:
		if not a_combo and ghost_on:
			set_ghost(not ghost)
		a_combo = false
	a_was = a
	if main.mode == "desktop" and fake_buttons.is_empty():
		var typing: bool = main.flat_giver.visible or (main.wardrobe.active and main.wardrobe.view == "name")
		var g: bool = Input.is_key_pressed(KEY_G) and not typing
		if g and not g_was and ghost_on:
			set_ghost(not ghost)
		g_was = g


## Snow (or grass) flying up where you pop out.
func _burst() -> void:
	var c := Color("#f4f8ff") if main.xmas else Color("#7bd37b")
	main.fx.burst(pop_spot + Vector3(0, 0.12, 0), c, 30, 3.5, 0.8)
	sfx.tap("cloud" if main.xmas else "grass", 1.0, pop_spot)


func _rise_step(dt: float) -> void:
	if not rising:
		return
	rise_t += dt
	var k := clampf(rise_t / RISE, 0.0, 1.0)
	var at := rise_from.lerp(rise_to, 1.0 - (1.0 - k) * (1.0 - k))
	player.pin_at = at
	if main.mode == "desktop":
		player.rig_pos = at - player.rig_basis * player.head_local
	if k >= 1.0:
		rising = false
		player.pinned = false
		player.room_mode = false
		player.vel = Vector3.ZERO
		player.reset_hands()
		sfx.whoosh_up()
		_burst()


# ======================================================== DEATH and items

## DEATH on or off: your fuzz (in the mirror, and for everyone online).
func set_death(on: bool) -> void:
	if on == death:
		return
	death = on
	if on:
		if my_death == null:
			my_death = DeathLook.build(player.body_root, VRPlayer.BODY_LAYER)
			# your hands and arms too: dark, with bone claws
			for h in player.hands:
				var cl := DeathLook.claws(h.node)
				cl.visible = not ghost
				my_claws.append(cl)
		player.death_look = true
		player.set_color(player.color_idx)
	else:
		if my_death:
			my_death.queue_free()
			my_death = null
		for c in my_claws:
			(c as Node).queue_free()
		my_claws.clear()
		player.death_look = false
		player.set_color(player.color_idx)
	_paint_buttons()
	main.ui.toast("You are DEATH" if on else "You're you again", DeathLook.EMBER if on else Color("#cbb8f0"), true)
	net.profile_changed()


## What's in your right hand: a scythe, the JUMPSCARE picture, or nothing.
func set_item(id: String) -> void:
	if id == item:
		return
	item = id
	if held:
		# (out of the hand right away, not at the end of the frame)
		if held.get_parent():
			held.get_parent().remove_child(held)
		held.queue_free()
		held = null
	if id.begins_with("scythe"):
		held = DeathLook.scythe(id)
	elif id == "scare":
		held = DeathLook.scare_card()
	elif id == "hammer":
		held = DeathLook.hammer()
	elif id == PICKLES:
		held = DeathLook.pickle_jar()
	elif BANANAS.has(id):
		held = DeathLook.banana(id)
	elif id == Pad64.ITEM:
		held = Pad64.new()
	hammer_has_prev = false
	if held:
		player.hands[1].node.add_child(held)
	_paint_buttons()
	net.profile_changed()


## (build 84) The 64 CONTROLLER in both your hands (on a computer: in front of
## you).
func _hold_pad(dt: float) -> void:
	var l: Transform3D = player.hands[0].node.global_transform
	var r: Transform3D = player.hands[1].node.global_transform
	if main.mode == "desktop":
		var c: Transform3D = main.camera.global_transform
		l = c * Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(-0.12, -0.25, -0.48))
		r = c * Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0.12, -0.25, -0.48))
	(held as Pad64).hold(l, r, dt)


func press(id: String) -> void:
	presses += 1
	match id:
		"death":
			set_death(not death)
		"exit":
			leave()
		"test":
			go_test()
		"under":
			go_under()
		"modmenu":
			set_modmenu(not modmenu_on)
		"kickable":
			set_kickable(not kickable)
		"pickles":
			if pickles_ok():
				set_item("" if item == PICKLES else PICKLES)
		"banana", "banana_smile":
			if spirit_ok():
				set_item("" if item == id else id)
		GiftLooks.GIFT_BOX:
			# (build 84) FIN's GIFT BOX: on your head, or off again
			if gift_box_ok():
				if not player.owned.has(GiftLooks.GIFT_BOX):
					player.owned.append(GiftLooks.GIFT_BOX)
				player.set_hat("" if player.hat == GiftLooks.GIFT_BOX else GiftLooks.GIFT_BOX)
				main.save_shop()
				_paint_buttons()
		SHARK_FIN:
			# (build 82) FIN's SHARK FIN: on your head (your hat), or off again
			if fin_ok() and player.owned.has(SHARK_FIN):
				player.set_hat("" if player.hat == SHARK_FIN else SHARK_FIN)
				main.save_shop()
				_paint_buttons()
		_:
			if id.begins_with("si_"):
				_press_signed_in(id)
			elif id.begins_with("sv_"):
				_press_servers(id)
			elif ITEMS.has(id):
				set_item("" if item == id else id)


# =========================================================== every frame

func update(dt: float, now: float) -> void:
	clock = now
	var may := mod_ok()
	if kickable and not owner_rank():
		set_kickable(false)
	# (Pickles, spiritB and the owner come in for their boards, mod rank or not)
	if inside and not may_enter():
		leave()
	if item == PICKLES and not pickles_ok():
		set_item("")
	if BANANAS.has(item) and not spirit_ok():
		set_item("")
	if item == Pad64.ITEM and not pad_ok():
		set_item("")
	if not may:
		if under:
			pop_up()
		if death:
			set_death(false)
		if item != "" and item != PICKLES and not BANANAS.has(item) and item != Pad64.ITEM:
			set_item("")
		# (V2.8.0: the Developer menu's GHOSTFUZZ is the developers' own)
		if ghost_on and not (main.devmenu != null and main.devmenu.allowed()):
			set_ghost_on(false)
		if modmenu_on:
			set_modmenu(false)
	door.visible = may_enter() and not inside and not under and not rising \
		and not (main.death_dream != null and main.death_dream.blocks_world()) and not (main.xmas_end != null and main.xmas_end.active)
	if under:
		_under_step()
	# (playing on the TV: the buttons and your hands are the game's)
	var playing: bool = main.tv_games != null and main.tv_games.blocks()
	if not playing:
		_ghost_keys()
	if ghost:
		# (the game puts your arms back every frame)
		for h in player.hands:
			h.arm.visible = false
		for ma in player.mirror_arms:
			(ma as Node3D).visible = false
	if door.visible:
		_poke_door(now)
	if inside:
		if not playing:
			_poke_boards(now)
		_tv_step(now)
	if inside and holder != null:
		holder.step(now)
	if held is Pad64:
		_hold_pad(dt)
	if my_death:
		DeathLook.animate(my_death, now)
	if net.in_room() and (death or item != ""):
		_hits(now)
	if item == "hammer":
		_hammer(dt, now)
	if si_board and main.playfab.players_ver != si_ver:
		_paint_signed_in()
	if sv_board and now >= sv_at:
		sv_at = now + 0.5
		if _servers_sig() != sv_sig:
			_paint_servers()
	_rise_step(dt)
	_scare_step(dt)
	_snow_step()
	# the music box: while anyone in the room (you too) is DEATH; just once
	sfx.death_music(anyone_death(), music)


## No snow falling in the room or under the ground.
func _snow_step() -> void:
	var sf: MultiMeshInstance3D = main.level.snowfall
	if sf == null:
		return
	if hidden() and not snow_hidden:
		snow_hidden = true
		snow_was = sf.visible
		sf.visible = false
	elif not hidden() and snow_hidden:
		snow_hidden = false
		sf.visible = snow_was


## Is anyone DEATH right now (you, or anyone in your room)?
func anyone_death() -> bool:
	if death:
		return true
	if net.in_room():
		for s in net.players:
			if s != net.my_slot and bool(net.players[s].get("death", false)):
				return true
	return false


func _hand(i: int) -> Vector3:
	return fake_hands[i] if fake_hands.size() == 2 else player.hands[i].pos


func _poke_door(_now: float) -> void:
	var inv := door.global_transform.affine_inverse()
	for hi in range(2):
		var lp: Vector3 = inv * _hand(hi)
		if absf(lp.x) < VENT * 0.5 and absf(lp.y) < VENT * 0.5 and lp.z < VRPlayer.HAND_R + 0.03 and lp.z > -0.15:
			sfx.click(door.global_position)
			enter()
			return


func _poke_boards(now: float) -> void:
	for id in buttons:
		var b: Dictionary = buttons[id]
		var frame: Node3D = b["frame"]
		# (a hidden button can't be pressed: KICKABLE for anyone but the OWNER rank)
		if b["mesh"] != null and not (b["mesh"] as Node3D).visible:
			continue
		var inv := frame.global_transform.affine_inverse()
		for hi in range(2):
			var lp: Vector3 = inv * _hand(hi)
			var inside_now: bool = absf(lp.x - b["x"]) < b["w"] * 0.5 + 0.01 and absf(lp.y - b["y"]) < b["h"] * 0.5 + 0.01 \
				and lp.z < float(b["depth"]) + VRPlayer.HAND_R + 0.01 and lp.z > -0.1
			if inside_now and not b["inside"][hi] and now > float(b["cool"]) and now > cool_all:
				b["cool"] = now + 0.4
				cool_all = now + 0.4
				b["inside"][hi] = true
				sfx.click(frame.global_position)
				press(id)
				return
			b["inside"][hi] = inside_now


## DEATH (very close), a scythe's blade or the JUMPSCARE hand against the
## players you can see: stamped and sent to them. Not the owner (or OWNERs),
## not bots, and once per player every few seconds.
func _hits(now: float) -> void:
	var blade := DeathLook.hit_points(held, player.hands[1].pos) if item.begins_with("scythe") else PackedVector3Array()
	for s in net.avatars:
		var a: RemoteAvatar = net.avatars[s]
		if not is_instance_valid(a) or not a.visible or a.dissolving >= 0.0 or a.away:
			continue
		var p: Dictionary = net.players.get(s, {})
		if now < float(hit_cool.get(s, 0.0)):
			continue
		var safe := _safe(p) or _spares(p)
		var spots := [a.sph_pos[0], a.sph_pos[1]]
		var kind := ""
		if death and not safe:
			for q in spots:
				if (q as Vector3).distance_to(player.head) < KICK_NEAR or (q as Vector3).distance_to(player.body_pos) < KICK_NEAR:
					kind = "kick"
		if kind == "" and not safe:
			for hp in blade:
				for q in spots:
					if hp.distance_to(q) < HIT_NEAR:
						kind = "kick"
		if kind == "" and item == "scare":
			for q in spots:
				if _hand(1).distance_to(q) < HIT_NEAR:
					kind = "scare"
		if kind != "":
			hit_cool[s] = now + HIT_COOL
			_send_hit(s, a, kind)


func _send_hit(s: int, a: RemoteAvatar, kind: String) -> void:
	var p: Dictionary = net.players.get(s, {})
	var hk := roles.make_hit(str(p.get("pid", "")), kind)
	sent_hits.append([s, kind, hk])
	net.send_direct(s, {"t": "hit", "k": hk})
	if kind == "kick":
		main.fx.burst(a.sph_pos[1], DeathLook.EMBER, 40, 4.0, 0.9)
		main.ui.toast("Kicked " + str(p.get("name", "?")), DeathLook.EMBER)
		print(Net.who_line("Player kicked", str(p.get("name", "?")), int(p.get("color", 0)), str(p.get("pid", "")), false))


## A kick or a jumpscare for us (checked: stamped by someone allowed to).
func receive_hit(hk: Dictionary) -> String:
	var body := Roles.check_hit(hk, main.identity.id, main.identity.now_unix())
	if body.is_empty():
		return ""
	var kind := str(body.get("kind", ""))
	if kind == "scare":
		scare()
		return "scare"
	# the owner (and OWNERs) can't be kicked or flung, unless they're KICKABLE
	if owner_rank() and not kickable:
		return ""
	if kind == "fling":
		var f = body.get("f", [])
		if typeof(f) != TYPE_ARRAY or f.size() != 3:
			return ""
		fling_me(Vector3(float(f[0]), float(f[1]), float(f[2])) / 100.0)
		return "fling"
	# a MODERATOR can't kick a CO-OWNER
	if not roles.is_owner and str(roles.role.get("role", "")) == "CO-OWNER" and Roles.hit_role(body) == "MODERATOR":
		return ""
	kicked = true
	print("You were kicked")
	main.ui.toast("KICKED", DeathLook.EMBER, true, 3.0)
	main.fx.burst(player.head + player.head_basis * Vector3(0, -0.2, -0.6), DeathLook.EMBER, 50, 4.0, 1.0)
	# the game closes a moment later (like a ban, but you can come back)
	roles.quit_at = Time.get_ticks_msec() * 0.001 + 1.2
	return "kick"


# ================================================ the owner's SIGNED IN board

## Every player who's ever signed in to PlayFab (your Worker keeps the list),
## even if they're not playing now, newest first, 8 a page: their color,
## name, UNBAN (if they're banned; no BAN here since build 73), PlayFab ID
## and when they first signed in. Only the owner has it, on the wall behind
## where you come in.
func _build_signed_in(hw: float) -> void:
	si_board = _board(Vector3(0, 1.45, hw - 0.02), "SIGNED IN", SI_SIZE)
	si_board.rotation.y = PI
	si_page = 0
	si_ver = -1
	var y := 0.56
	for col in [["COLOR", -1.2], ["NAME", -1.0], ["PLAYFAB ID", 0.02], ["FIRST SIGNED IN", 0.68]]:
		var l := _label(si_board, col[0], 0.0008, Vector3(col[1], y, 0.02), Color("#ffd166"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	main.playfab.fetch_players()
	_paint_signed_in()


## (V2.7.0) The owner's SERVERS board: every room going (public and private:
## the owner's game listens for the private ones too). WATCH goes into it
## without being seen: you're not one of its players, nobody's told you came,
## and you're on nobody's scoreboard. LEAVE comes back out.
func _build_servers(hw: float) -> void:
	sv_board = _board(Vector3(SV_X, 1.45, hw - 0.02), "SERVERS", SV_SIZE)
	sv_board.rotation.y = PI
	sv_page = 0
	sv_sig = ""
	net.see_private(true)
	_paint_servers()


## What the board shows, in short (it's painted again when this changes).
func _servers_sig() -> String:
	var parts := ["%d|%s|%s|%d" % [sv_page, net.mode, net.room_name, int(net.watching)]]
	for e in net.all_rooms():
		var r: Dictionary = e[1]
		parts.append("%s:%s:%d:%s:%s:%s" % [e[0], r["name"], int(r["n"]), r["mode"], r["st"], str(r["private"])])
	return ",".join(parts)


func _sv_text(text: String, pix: float, x: float, y: float, color: Color) -> Label3D:
	var l := _label(sv_rows, text, pix, Vector3(x, y, 0.02), color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


func _paint_servers() -> void:
	if sv_board == null:
		return
	sv_sig = _servers_sig()
	if sv_rows:
		sv_rows.queue_free()
	for id in buttons.keys():
		if str(id).begins_with("sv_"):
			buttons.erase(id)
	sv_rows = Node3D.new()
	sv_board.add_child(sv_rows)
	var list := net.all_rooms()
	var pages := maxi(1, ceili(list.size() / float(SV_ROWS)))
	sv_page = clampi(sv_page, 0, pages - 1)
	var white := Color("#fff7ec")
	var dim := Color("#cbb8f0")
	if net.watching and net.mode == Net.JOINED:
		_sv_text("WATCHING: " + net.room_name, 0.0009, -0.86, 0.4, Color("#7bed9f"))
		_sv_text("Nobody can see you, and nothing said you came.", 0.0007, -0.86, 0.3, dim)
		_btn(sv_rows, "sv_leave", "LEAVE", Vector2(0, 0.08), Vector2(0.5, 0.12), Color("#ff6b6b"))
		return
	if list.is_empty():
		var note := _sv_text("No rooms going right now", 0.001, -0.86, 0.3, dim)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for i in range(SV_ROWS):
		var k := sv_page * SV_ROWS + i
		if k >= list.size():
			break
		var id: String = list[k][0]
		var r: Dictionary = list[k][1]
		var y := 0.38 - i * 0.13
		var priv: bool = r["private"]
		_sv_text(str(r["name"]), 0.00085, -0.86, y + 0.02, white)
		var sub := "%s  ·  %d/%d%s" % [str(r["mode"]), int(r["n"]), int(r["max"]), "  ·  playing" if str(r["st"]) != "" else ""]
		if not Net.same_version(r["v"]):
			sub += "  ·  other map" if Net.other_map(r["v"]) else "  ·  other version"
		_sv_text(sub, 0.00062, -0.86, y - 0.035, dim)
		_sv_text("PRIVATE" if priv else "PUBLIC", 0.0007, 0.18, y, Color("#ffa94d") if priv else Color("#74c0fc"))
		_btn(sv_rows, "sv_watch:" + id, "WATCH", Vector2(0.7, y), Vector2(0.3, 0.1), Color("#7bed9f"))
	var fy := -0.53
	_btn(sv_rows, "sv_prev", "<", Vector2(-0.75, fy), Vector2(0.14, 0.09), Color("#b197fc"))
	var pl := _label(sv_rows, "PAGE %d/%d  ·  %d room%s" % [sv_page + 1, pages, list.size(), "" if list.size() == 1 else "s"],
		0.0008, Vector3(-0.2, fy, 0.02), Color("#e9d9ff"))
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn(sv_rows, "sv_next", ">", Vector2(0.35, fy), Vector2(0.14, 0.09), Color("#b197fc"))
	# (a new button under your hand waits for it to come off first)
	for bid in buttons:
		if str(bid).begins_with("sv_"):
			buttons[bid]["inside"] = [true, true]


func _press_servers(id: String) -> void:
	if not roles.owner_things():
		return
	if id == "sv_prev":
		sv_page -= 1
	elif id == "sv_next":
		sv_page += 1
	elif id == "sv_leave":
		net.leave()
	elif id.begins_with("sv_watch:"):
		if net.mode != Net.OFFLINE:
			main.ui.toast("Leave your room first", Color("#ffa94d"), true)
			return
		net.watch_room(id.substr(9))
	_paint_servers()


## "2026-12-06T..." as "Dec 6, 2026".
static func _day(iso: String) -> String:
	if iso.length() < 10:
		return "?"
	return "%s %d, %s" % [MONTHS[clampi(int(iso.substr(5, 2)) - 1, 0, 11)], int(iso.substr(8, 2)), iso.substr(0, 4)]


func _si_text(text: String, pix: float, x: float, y: float, color: Color) -> void:
	var l := _label(si_rows, text, pix, Vector3(x, y, 0.02), color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


## The board's rows, and its bottom line: pages and REFRESH.
func _paint_signed_in() -> void:
	if si_board == null:
		return
	var pf: PlayFab = main.playfab
	si_ver = pf.players_ver
	if si_rows:
		si_rows.queue_free()
	for id in buttons.keys():
		if str(id).begins_with("si_"):
			buttons.erase(id)
	si_rows = Node3D.new()
	si_board.add_child(si_rows)
	si_shown = []
	var list: Array = pf.players_list
	if list.is_empty() or pf.players_state != "ok":
		var note := "No players yet"
		if pf.players_state == "failed":
			note = "Couldn't get the players: " + pf.players_problem
		elif pf.players_state != "ok":
			note = "Getting the players from PlayFab..."
		var nl := _label(si_rows, note, 0.0011, Vector3(0, 0.1, 0.02), Color("#cbb8f0"))
		nl.width = 2000
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pages := maxi(1, ceili(list.size() / float(SI_ROWS)))
	si_page = clampi(si_page, 0, pages - 1)
	var white := Color("#fff7ec")
	var red := Color("#ff6b6b")
	for i in range(SI_ROWS):
		var k := si_page * SI_ROWS + i
		if k >= list.size() or pf.players_state != "ok":
			break
		var e: Dictionary = list[k]
		var y := 0.42 - i * 0.12
		si_shown.append(e["id"])
		var sw := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.08, 0.08, 0.012)
		sw.mesh = sm
		var c := int(e["color"])
		sw.material_override = Level.unshaded(VRPlayer.COLORS[c] if c >= 0 and c < VRPlayer.COLORS.size() else Color("#55505f"))
		sw.position = Vector3(-1.13, y, 0.02)
		si_rows.add_child(sw)
		var banned: bool = e["banned"]
		_si_text(str(e["name"]), 0.0009, -1.0, y, red if banned else white)
		# (V2.8.0, build 73: no BAN button here; someone banned can still be
		# let back in with UNBAN)
		if e["me"]:
			_si_text("YOU", 0.0008, -0.27, y, Color("#9f8cc9"))
		elif banned:
			_btn(si_rows, "si_unban:" + e["id"], "UNBAN", Vector2(-0.18, y), Vector2(0.26, 0.09), Color("#7bed9f"))
		_si_text(str(e["id"]), 0.0008, 0.02, y, Color("#cbb8f0"))
		_si_text(_day(str(e["first"])), 0.0008, 0.68, y, white)
	var fy := -0.63
	_btn(si_rows, "si_prev", "<", Vector2(-1.05, fy), Vector2(0.16, 0.1), Color("#b197fc"))
	var count := "%d player%s" % [list.size(), "" if list.size() == 1 else "s"]
	var pl := _label(si_rows, "PAGE %d/%d  ·  %s" % [si_page + 1, pages, count], 0.0009, Vector3(-0.5, fy, 0.02), Color("#e9d9ff"))
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn(si_rows, "si_next", ">", Vector2(0.05, fy), Vector2(0.16, 0.1), Color("#b197fc"))
	_btn(si_rows, "si_refresh", "REFRESH", Vector2(0.85, fy), Vector2(0.42, 0.1), Color("#74c0fc"))
	# (a new button under your hand waits for it to come off first)
	for id in buttons:
		if str(id).begins_with("si_"):
			buttons[id]["inside"] = [true, true]


func _press_signed_in(id: String) -> void:
	if not roles.owner_things():
		return
	var pf: PlayFab = main.playfab
	if id == "si_prev":
		si_page -= 1
	elif id == "si_next":
		si_page += 1
	elif id == "si_refresh":
		pf.fetch_players()
		return
	elif id.begins_with("si_unban:"):
		pf.ban_player(id.substr(9), 0, true)
		return
	_paint_signed_in()


# ========================================================== the FLING HAMMER

## Pickles' own game: its in-game ID is his (V2.8.0, build 73), or its
## PlayFab ID (known once it's signed in) is.
func is_pickles() -> bool:
	if main.identity != null and main.identity.id != "" and main.identity.id == Roles.pickles_id():
		return true
	var pf: String = main.playfab.playfab_id if main.playfab else ""
	return pf != "" and pf.sha256_text() == pickles_pf


## spiritB's own game: its in-game ID is theirs, or its PlayFab ID (known
## once it's signed in) is.
func is_spirit() -> bool:
	if main.identity != null and is_spirit_pid(str(main.identity.id)):
		return true
	var pf: String = main.playfab.playfab_id if main.playfab else ""
	return pf != "" and pf.sha256_text() == spirit_pf


## Is that someone's checked in-game ID spiritB's? (The host checks everyone's
## ID when they join, so nobody else can say it's them.)
func is_spirit_pid(pid: String) -> bool:
	return pid != "" and pid.sha256_text() == spirit_id


## spiritB's bananas (the SPECIAL BOARD): the owner (your own headsets, not
## other owners) and spiritB only (and the NonSaver, which gets everything in
## the vents). Not DEVELOPERs or CO-DEVELOPERs.
func spirit_ok() -> bool:
	return roles.main_owner() or is_spirit() or free_pass()


## Pickles' jar (the SPECIAL BOARD): the owner (your own headsets) and Pickles
## only (his in-game ID or PlayFab ID). Not DEVELOPERs or CO-DEVELOPERs.
func pickles_ok() -> bool:
	return roles.main_owner() or is_pickles() or free_pass()


## (build 82) FIN's own game: its in-game ID is his, or its PlayFab ID (known
## once it's signed in) is.
func is_fin() -> bool:
	if main.identity != null and Roles.is_fin_id(str(main.identity.id)):
		return true
	var pf: String = main.playfab.playfab_id if main.playfab else ""
	return pf != "" and pf.sha256_text() == fin_pf


## (build 82) The SHARK FIN: the owner (your own headsets) and FIN only (and
## the NonSaver, which gets everything in the vents).
func fin_ok() -> bool:
	return roles.main_owner() or is_fin() or free_pass()


## (build 84) The 64 CONTROLLER: the owner (your own headsets) and Pickles,
## nobody else, not even the NonSaver.
func pad_ok() -> bool:
	return roles.main_owner() or (is_pickles() and not free_pass())


## (build 84) FIN's GIFT BOX: the owner (your own headsets) and FIN, like his
## SHARK FIN.
func gift_box_ok() -> bool:
	return fin_ok()


## (build 82) What's yours on the SPECIAL BOARD (its button IDs, in order).
func special_ids() -> Array:
	var out := []
	if pickles_ok():
		out.append(PICKLES)
	if spirit_ok():
		out.append_array(BANANAS.keys())
	if fin_ok():
		out.append(SHARK_FIN)
	# (build 84) what was in your Christmas presents
	if main.gifts:
		# (build 101: Pickles' controller is in its holder by the TV)
		for id in [GiftLooks.GIFT_BOX]:
			if main.gifts.got(id):
				out.append(id)
	return out


## Into the vents: mod ranks, and Pickles, spiritB and (build 82) FIN for
## their things on the SPECIAL BOARD.
func may_enter() -> bool:
	return mod_ok() or pickles_ok() or spirit_ok() or fin_ok()


## The NonSaver copy: the mod vents and everything on their boards (the JAR
## OF PICKLES too), with no rank, so bans and kicks still get you. (Other
## games only show mod things on real mods: these show on your own screen.)
func free_pass() -> bool:
	return main != null and main.nonsaver


## The MOD BOARD's things: a mod rank, or the NonSaver.
func mod_ok() -> bool:
	return roles.can_vent() or free_pass()


## The OWNER rank: the owner, and OWNERs (by the owner's stamp), and
## (V2.9.0) DEVELOPERs and CO-DEVELOPERs (the developer's).
func owner_rank() -> bool:
	return roles.is_owner or str(roles.role.get("role", "")) == "OWNER" or roles.owner_things()


## Someone kicks and flings can't get: the OWNER rank, unless they're KICKABLE.
static func _safe(p: Dictionary) -> bool:
	return (bool(p.get("owner", false)) or str(p.get("role", "")) in ["OWNER", "DEVELOPER", "CO-DEVELOPER"]) \
		and not bool(p.get("kickable", false))


## Kicks you don't send: as a MODERATOR, not to a CO-OWNER.
func _spares(p: Dictionary) -> bool:
	return not roles.is_owner and str(roles.role.get("role", "")) == "MODERATOR" and str(p.get("role", "")) == "CO-OWNER"


## KICKABLE, the OWNER rank's switch on the MOD BOARD: on, mods can kick and
## fling you with DEATH, the scythes and the FLING HAMMER; off, you're safe.
func set_kickable(on: bool) -> void:
	on = on and owner_rank()
	if on == kickable:
		return
	kickable = on
	_paint_buttons()
	net.profile_changed()
	main.ui.toast("KICKABLE: ON (mods can kick and fling you)" if on else "KICKABLE: OFF (you're safe)", MOD_PURPLE, true)


## How a swing flings: the way you swung (flat), harder swings farther, and up.
static func fling_of(swing: Vector3) -> Vector3:
	var flat := Vector3(swing.x, 0.0, swing.z)
	var dir := flat.normalized() if flat.length() > 0.5 else Vector3.ZERO
	return dir * clampf(swing.length() * 1.6, 7.0, 13.0) + Vector3(0, 6.0, 0)


## A fling as it travels: whole cm/s (so its stamp checks out exactly).
static func fling_cm(v: Vector3) -> Array:
	return [int(round(v.x * 100.0)), int(round(v.y * 100.0)), int(round(v.z * 100.0))]


## The FLING HAMMER: swing its head into a bot or a player and they fly off
## the way you swung. Bots: ours fly right here (offline, or hosting), the
## host's through the host. Players get a stamped fling (so only mods can),
## and not the OWNER rank unless they're KICKABLE.
func _hammer(dt: float, now: float) -> void:
	if held == null or not held.has_meta("head"):
		return
	var head: Vector3 = held.global_transform * (held.get_meta("head") as Vector3)
	var swing := Vector3.ZERO
	# (a jump across the map, like a respawn, isn't a swing)
	if hammer_has_prev and head.distance_to(hammer_prev) < 1.0:
		swing = (head - hammer_prev) / maxf(dt, 1e-4)
	hammer_prev = head
	hammer_has_prev = true
	if swing.length() < SWING_MIN:
		return
	var fv := fling_of(swing)
	var bots: Array = main.bots
	for i in range(bots.size()):
		var b: Bot = bots[i]
		var key := "b%d" % i
		if not b.active or not b.alive or now < float(hit_cool.get(key, 0.0)) or b.pos.distance_to(head) > Bot.BOT_R + HAMMER_R:
			continue
		hit_cool[key] = now + FLING_COOL
		if net.mode == Net.JOINED:
			net.send_host({"t": "fb", "b": i, "f": fling_cm(fv)})
			sent_flings.append(["bot", i, fv])
			main.fx.burst(b.pos, MOD_PURPLE, 18, 3.0, 0.6)
			sfx.boing(b.pos, 0.8)
		else:
			fling_bot(i, fling_cm(fv))
	if not net.in_room():
		return
	for s in net.avatars:
		var a: RemoteAvatar = net.avatars[s]
		if not is_instance_valid(a) or not a.visible or a.dissolving >= 0.0 or a.away:
			continue
		var key := "p%d" % s
		var p: Dictionary = net.players.get(s, {})
		if now < float(hit_cool.get(key, 0.0)) or _safe(p):
			continue
		for q in [a.sph_pos[0], a.sph_pos[1]]:
			if (q as Vector3).distance_to(head) < HIT_NEAR:
				hit_cool[key] = now + FLING_COOL
				var hk := roles.make_hit(str(p.get("pid", "")), "fling", {"f": fling_cm(fv)})
				sent_flings.append(["player", s, fv])
				net.send_direct(s, {"t": "hit", "k": hk})
				main.fx.burst(q, MOD_PURPLE, 18, 3.0, 0.6)
				sfx.boing(q, 0.8)
				break


## A FLING HAMMER hit on one of our bots (we run them: offline, or hosting);
## f: how fast it flies (cm/s).
func fling_bot(i: int, f) -> void:
	var bots: Array = main.bots
	if i < 0 or i >= bots.size() or typeof(f) != TYPE_ARRAY or f.size() != 3:
		return
	var b: Bot = bots[i]
	if not b.active or not b.alive or b.puppet:
		return
	b.vel = (Vector3(float(f[0]), float(f[1]), float(f[2])) / 100.0).limit_length(FLING_MAX)
	b._start_jump(clock, -1)
	b.stun_until = clock + 1.2
	b.replan_at = clock + 1.2
	main.fx.burst(b.pos, MOD_PURPLE, 18, 3.0, 0.6)
	sfx.boing(b.pos, 0.8)
	flings += 1


## A FLING HAMMER got you: off you go (not while the wardrobe or the
## tutorial's elevator holds you).
func fling_me(v: Vector3) -> void:
	if player.room_mode or player.pinned:
		return
	player.fling(v.limit_length(FLING_MAX), clock)
	main.fx.burst(player.body_pos, MOD_PURPLE, 24, 3.5, 0.7)
	sfx.boing(player.body_pos, 1.0)
	main.ui.toast("FLUNG!", MOD_PURPLE)
	flings += 1


## The JUMPSCARE: there at once, gone slowly.
func scare() -> void:
	scare_t = 0.0
	scare_quad.visible = true
	scare_back.visible = true
	scare_mat.albedo_color.a = 1.0
	scare_back_mat.albedo_color.a = 1.0
	boom.play()


func _scare_step(dt: float) -> void:
	if scare_t < 0.0:
		return
	scare_t += dt
	var a := 1.0 if scare_t < SCARE_HOLD else 1.0 - (scare_t - SCARE_HOLD) / SCARE_FADE
	if a <= 0.0:
		scare_t = -1.0
		scare_quad.visible = false
		scare_back.visible = false
		return
	scare_mat.albedo_color.a = a
	scare_back_mat.albedo_color.a = a
